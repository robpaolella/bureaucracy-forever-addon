-- SessionStore: the loot sessions this copy holds (ADDON-SPEC.md 10.7, 10.10, 10.12; #308, #316). A
-- session is known by its owner (the loot master who sent it) and its sid, and keeps its at, its
-- copies, whether it has ended and, per item copy, its listing (the newest B) and its stage (the
-- newest L or R), each with its rev; on the loot master's own copy, also each player's answer per
-- call; each owner's newest E; and the council's (#225): each owner's council (the newest U), and
-- per council request each person's relay (the newest A) and the tally (the newest T). Session
-- hands it what its sender rules accepted, and the loot master's own messages as they leave (#242);
-- Session ends sessions when the loot master changes, and
-- empties it when the player leaves the group. Saved in BureaucracyForeverDB.session, so it is kept
-- through /reload and logout (10.14: no table deeper than 8 in the saved file, so answers are kept
-- apart from their sessions). Nothing here sends, and nothing becomes an award operation.
local _, ns = ...

local SessionStore = {}
ns.SessionStore = SessionStore

local TWO32 = 2 ^ 32

-- sessions: by owner .. ";" .. sid: { owner, sid, at, copies, ended, items = { [copy] = { listing,
-- stage } } }. answers: by owner;sid;copy;call: { [name] = X or W fields }. summaries: by owner,
-- their newest E: { at, council, sessions = { [sid] = digest } }. councils: by owner, their newest U.
-- relays: by owner;sid;copy;call: { [name] = A fields }. tallies: by owner;sid;copy;call, the newest
-- T. Replaced by the saved tables at ADDON_LOADED.
local FIELDS = { "sessions", "answers", "summaries", "councils", "relays", "tallies" }
local saved = { sessions = {}, answers = {}, summaries = {}, councils = {}, relays = {}, tallies = {} }

ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name then return end
  saved = ns.Session.saved
  for _, field in ipairs(FIELDS) do
    if type(saved[field]) ~= "table" then saved[field] = {} end
  end
end)

local function find(owner, sid)
  return saved.sessions[owner .. ";" .. sid]
end

-- The session, made when it isn't held yet.
local function held(owner, sid)
  local key = owner .. ";" .. sid
  ns.Session.Keep()
  saved.sessions[key] = saved.sessions[key] or { owner = owner, sid = sid, items = {} }
  return saved.sessions[key]
end

-- The session, as held (read it, never change it), or nil.
function SessionStore.Get(owner, sid)
  return find(owner, sid)
end

function SessionStore.Ended(owner, sid)
  local session = find(owner, sid)
  return session ~= nil and session.ended == true
end

-- Drops the answers, relays and tallies held under the key prefix, for which(call) when given.
local function drop(prefix, which)
  for _, field in ipairs({ "answers", "relays", "tallies" }) do
    for key in pairs(saved[field]) do
      if key:sub(1, #prefix) == prefix and (not which or which(tonumber(key:sub(#prefix + 1)))) then
        saved[field][key] = nil
      end
    end
  end
end

-- Ends a session: nothing more for it is applied (10.10). Its listings and results stay; the
-- answers, relays and tallies held for it are dropped.
function SessionStore.End(owner, sid)
  local session = held(owner, sid)
  session.ended = true
  drop(owner .. ";" .. sid .. ";")
  ns.Session.Changed()
end

-- Forgets every council but keep's (10.10: a council is the loot master's own, cleared when the loot
-- master changes).
function SessionStore.EndCouncils(keep)
  for owner in pairs(saved.councils) do
    if owner ~= keep then
      saved.councils[owner] = nil
      ns.Session.Changed()
    end
  end
end

-- Ends every session the owner holds here and forgets their council (the loot master changed,
-- 10.10). Returns the sids it ended.
function SessionStore.EndOwner(owner)
  if saved.councils[owner] then
    saved.councils[owner] = nil
    ns.Session.Changed()
  end
  local ended = {}
  for _, session in pairs(saved.sessions) do
    if session.owner == owner and not session.ended then
      SessionStore.End(owner, session.sid)
      ended[#ended + 1] = session.sid
    end
  end
  return ended
end

-- Every session held, as held (read them, never change them), newest first (by at; one with no
-- listing yet last).
function SessionStore.List()
  local list = {}
  for _, session in pairs(saved.sessions) do list[#list + 1] = session end
  table.sort(list, function(a, b)
    if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
    return a.owner .. a.sid < b.owner .. b.sid
  end)
  return list
end

-- Forgets every session: the player left the group (10.7).
function SessionStore.Clear()
  for _, field in ipairs(FIELDS) do saved[field] = {} end
  ns.Session.Changed()
end

-- Whether the owner's newest E (10.12) ends a session opened at at that it doesn't list.
local function summaryEnds(owner, sid, at)
  local summary = saved.summaries[owner]
  return summary ~= nil and at ~= nil and at <= summary.at and not summary.sessions[sid]
end

-- The key of a call's answers, relays and tally.
local function callKey(owner, sid, copy, call)
  return table.concat({ owner, sid, copy, call }, ";")
end

-- An accepted U: it replaces the owner's council only with a higher rev.
local function council(owner, fields)
  local earlier = saved.councils[owner]
  if earlier and fields.rev <= earlier.rev then return false end
  ns.Session.Keep()
  saved.councils[owner] = fields
  ns.Session.Changed()
  return true
end

-- An accepted A or T, for its call: applied while the call is the copy's open council request, and
-- kept while its call is later than the copy's stage (its L hasn't arrived yet, and it applies when
-- it does); otherwise ignored. An A replaces that person's relay for the call only with a higher
-- rev, a T the call's tally the same way.
local function relay(owner, fields)
  local session = held(owner, fields.sid)
  session.items[fields.copy] = session.items[fields.copy] or {}
  local stage = session.items[fields.copy].stage
  if stage and not (fields.call > stage.rev or (stage.rev == fields.call and stage.mode == "LC")) then
    return false
  end
  local key = callKey(owner, fields.sid, fields.copy, fields.call)
  local earlier
  if fields.kind == "A" then
    saved.relays[key] = saved.relays[key] or {}
    earlier = saved.relays[key][fields.name]
  else
    earlier = saved.tallies[key]
  end
  if earlier and fields.rev <= earlier.rev then return false end
  if fields.kind == "A" then saved.relays[key][fields.name] = fields else saved.tallies[key] = fields end
  ns.Session.Changed()
  return true
end

-- Applies an accepted B, L, R, A, T or U of the owner's by 10.10's revisions. A B replaces the
-- copy's listing only with a higher rev, and never in an ended session; an L or R replaces its stage
-- only with a higher rev, so a late call never reopens a result and a repeat changes nothing, and
-- drops the answers, relays and tallies of the copy's earlier calls. An L or R before its B is kept
-- and takes effect with it. A B of a session opened at or before the owner's newest E that the E
-- doesn't list ends that session instead, and its A and T are ignored with it (10.12). Returns true
-- when it changed what is held.
function SessionStore.Apply(owner, fields)
  if fields.kind == "U" then return council(owner, fields) end
  if SessionStore.Ended(owner, fields.sid) then return false end
  if fields.kind == "A" or fields.kind == "T" then return relay(owner, fields) end
  if fields.kind == "B" and summaryEnds(owner, fields.sid, fields.at) then
    SessionStore.End(owner, fields.sid)
    return false
  end
  local session = held(owner, fields.sid)
  session.items[fields.copy] = session.items[fields.copy] or {}
  local copy = session.items[fields.copy]
  if fields.kind == "B" then
    if copy.listing and fields.rev <= copy.listing.rev then return false end
    copy.listing = fields
    session.at, session.copies = fields.at, fields.copies
  else
    if copy.stage and fields.rev <= copy.stage.rev then return false end
    copy.stage = fields
    -- A newer call or a result closes the earlier calls: their answers and votes no longer count.
    drop(owner .. ";" .. fields.sid .. ";" .. fields.copy .. ";", function(call) return call < fields.rev end)
  end
  ns.Session.Changed()
  return true
end

-- The copy's open call (its L fields) on the owner's session: it is listed and its stage is an L.
-- Nil when the session has ended, the copy has no listing yet, or an R (an award or an undo) or
-- nothing is its stage.
function SessionStore.OpenCall(owner, sid, copy)
  local session = find(owner, sid)
  local kept = session and not session.ended and session.items[copy]
  local stage = kept and kept.listing and kept.stage
  return stage and stage.kind == "L" and stage or nil
end

-- A player's answer (X) to the copy's open call, on the loot master's copy: it replaces their
-- earlier one for that call only with a higher at. An answer to a call that isn't open is ignored.
-- Returns true when it changed what is held.
function SessionStore.Answer(owner, fields, name)
  local call = SessionStore.OpenCall(owner, fields.sid, fields.copy)
  if not call or call.rev ~= fields.call then return false end
  local key = callKey(owner, fields.sid, fields.copy, fields.call)
  ns.Session.Keep()
  saved.answers[key] = saved.answers[key] or {}
  local earlier = saved.answers[key][name]
  if earlier and fields.at <= earlier.at then return false end
  saved.answers[key][name] = fields
  return true
end

-- The players' answers (X or W) held for a copy's call, by name, on the loot master's copy (read
-- them, never change them).
function SessionStore.Answers(owner, sid, copy, call)
  return saved.answers[callKey(owner, sid, copy, call)] or {}
end

-- The owner's council, its newest U's fields ({ rev, members = { { name, since } } }, the loot
-- master first), or nil (read it, never change it).
function SessionStore.Council(owner)
  return saved.councils[owner]
end

-- Whether call is the copy's open council request: an A or T kept for it before its listing or its
-- call arrived takes effect only then (10.10).
local function councilRequest(owner, sid, copy, call)
  local open = SessionStore.OpenCall(owner, sid, copy)
  return open ~= nil and open.rev == call and open.mode == "LC"
end

-- The relays (A) of a council request, by name, once it is the copy's open one (read them, never
-- change them).
function SessionStore.Relays(owner, sid, copy, call)
  if not councilRequest(owner, sid, copy, call) then return {} end
  return saved.relays[callKey(owner, sid, copy, call)] or {}
end

-- The newest tally (T) of a council request once it is the copy's open one, or nil (read it, never
-- change it).
function SessionStore.Tally(owner, sid, copy, call)
  if not councilRequest(owner, sid, copy, call) then return nil end
  return saved.tallies[callKey(owner, sid, copy, call)]
end

-- The votes a copy shows for a council request (10.10): from its newest T, each vote whose voter is
-- on the owner's newest U with a since at or before the T's council, worked out afresh each time so
-- the order U and T arrive in doesn't matter. A list of { voter, person }, in the T's order.
function SessionStore.Votes(owner, sid, copy, call)
  local tally, members = SessionStore.Tally(owner, sid, copy, call), SessionStore.Council(owner)
  local since, shown = {}, {}
  for _, member in ipairs(members and members.members or {}) do since[member.name] = member.since end
  for _, vote in ipairs(tally and tally.votes or {}) do
    if since[vote.voter] and since[vote.voter] <= tally.council then shown[#shown + 1] = vote end
  end
  return shown
end

-- The copy's open council request's relays and tally, when its stage is an LC call: each in turn
-- given to fn(fields).
local function eachRelay(owner, session, copy, fn)
  local stage = session.items[copy].stage
  if not (stage and stage.kind == "L" and stage.mode == "LC") then return end
  local key = callKey(owner, session.sid, copy, stage.rev)
  for _, fields in pairs(saved.relays[key] or {}) do fn(fields) end
  if saved.tallies[key] then fn(saved.tallies[key]) end
end
function SessionStore.EachRelay(owner, sid, copy, fn)
  local session = find(owner, sid)
  if session and session.items[copy] then eachRelay(owner, session, copy, fn) end
end

-- The session's digest (10.12): the sum, modulo 2^32, of the revs of its current state (each
-- listed copy's listing and stage, and for an open council request each relay and its tally), as
-- eight lower-case hex digits. Nil for a session not held.
function SessionStore.Digest(owner, sid)
  local session = find(owner, sid)
  if not session then return nil end
  local sum = 0
  for number, copy in pairs(session.items) do
    if copy.listing then
      sum = (sum + copy.listing.rev + (copy.stage and copy.stage.rev or 0)) % TWO32
      eachRelay(owner, session, number, function(fields) sum = (sum + fields.rev) % TWO32 end)
    end
  end
  -- Two halves: "%x" of a number past 2^31 depends on the C long, 32 bits on some builds.
  return string.format("%04x%04x", math.floor(sum / 65536), sum % 65536)
end

-- Keeps the owner's E when it is their newest (by at), and ends each of their sessions opened at or
-- before its at that it doesn't list (10.12). Returns the sids it ended, or nil for an older E.
function SessionStore.Summarize(owner, fields)
  local earlier = saved.summaries[owner]
  if earlier and fields.at <= earlier.at then return nil end
  ns.Session.Keep()
  local listed = {}
  for _, entry in ipairs(fields.sessions) do listed[entry.sid] = entry.digest end
  saved.summaries[owner] = { at = fields.at, council = fields.council, sessions = listed }
  local ended = {}
  for _, session in pairs(saved.sessions) do
    if session.owner == owner and not session.ended and summaryEnds(owner, session.sid, session.at) then
      SessionStore.End(owner, session.sid)
      ended[#ended + 1] = session.sid
    end
  end
  table.sort(ended)
  return ended
end

-- Whether a session of the owner's that hasn't ended lacks something (10.10): a copy with a call or
-- result but no listing, or fewer listed copies than its listings' count.
function SessionStore.Lacking(owner)
  for _, session in pairs(saved.sessions) do
    if session.owner == owner and not session.ended then
      local listed = 0
      for _, copy in pairs(session.items) do
        if not copy.listing then return true end
        listed = listed + 1
      end
      if listed < (session.copies or 0) then return true end
    end
  end
  return false
end

-- Whether this copy should ask the owner for a catch-up (10.12): it lacks something, the owner's
-- newest E names another council, or a session it lists has another digest here (one not held
-- counts as different). A session holding a rev later than the E's at is skipped: that message left
-- after the E (a stamp is never more than a second ahead, and the queue sends one a second, so each
-- sent before it has a rev at or before its at), so the E no longer says what it holds, and the next
-- E will. An ended session is skipped too: nothing a catch-up sends could change it.
local function newer(owner, session, at)
  for number, copy in pairs(session.items) do
    if (copy.listing and copy.listing.rev > at) or (copy.stage and copy.stage.rev > at) then
      return true
    end
    local later = false
    if copy.listing then
      eachRelay(owner, session, number, function(fields) later = later or fields.rev > at end)
    end
    if later then return true end
  end
  return false
end

-- The council differs when the E names another than the one held, unless the one held is later than
-- the E (sent after it).
local function councilDiffers(owner, summary)
  local kept = saved.councils[owner]
  if kept and kept.rev > summary.at then return false end
  return (kept and kept.rev) ~= summary.council
end

function SessionStore.Differs(owner)
  if SessionStore.Lacking(owner) then return true end
  local summary = saved.summaries[owner]
  if summary and councilDiffers(owner, summary) then return true end
  for sid, digest in pairs(summary and summary.sessions or {}) do
    local session = find(owner, sid)
    if not session then return true end
    if not session.ended and not newer(owner, session, summary.at)
      and SessionStore.Digest(owner, sid) ~= digest then
      return true
    end
  end
  return false
end
