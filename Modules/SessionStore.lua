-- SessionStore: the loot sessions this copy holds (ADDON-SPEC.md 10.7, 10.10, 10.12; #308, #316). A
-- session is known by its owner (the loot master who sent it) and its sid, and keeps its at, its
-- copies, whether it has ended and, per item copy, its listing (the newest B) and its stage (the
-- newest L or R), each with its rev; on the loot master's own copy, also each player's answer per
-- call; and each owner's newest E. Session hands it what its sender rules accepted, and the loot
-- master's own messages as they leave (#242); Session ends sessions when the loot master changes, and
-- empties it when the player leaves the group. Saved in BureaucracyForeverDB.session, so it is kept
-- through /reload and logout (10.14: no table deeper than 8 in the saved file, so answers are kept
-- apart from their sessions). Nothing here sends, and nothing becomes an award operation.
local _, ns = ...

local SessionStore = {}
ns.SessionStore = SessionStore

local TWO32 = 2 ^ 32

-- sessions: by owner .. ";" .. sid: { owner, sid, at, copies, ended, items = { [copy] = { listing,
-- stage } } }. answers: by owner;sid;copy;call: { [name] = X fields }. summaries: by owner, their
-- newest E: { at, sessions = { [sid] = digest } }. Replaced by the saved tables at ADDON_LOADED.
local saved = { sessions = {}, answers = {}, summaries = {} }

-- In memory only: a count of every change applied, the count at each session's last change, and
-- the count when each owner's newest E arrived, so a later change shows that E's digest is stale.
local serial, changedAt, summaryAt = 0, {}, {}

ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name then return end
  saved = ns.Session.saved
  for _, field in ipairs({ "sessions", "answers", "summaries" }) do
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

local function touched(owner, sid)
  serial = serial + 1
  changedAt[owner .. ";" .. sid] = serial
end

-- The session, as held (read it, never change it), or nil.
function SessionStore.Get(owner, sid)
  return find(owner, sid)
end

function SessionStore.Ended(owner, sid)
  local session = find(owner, sid)
  return session ~= nil and session.ended == true
end

-- Ends a session: nothing more for it is applied (10.10). Its listings and results stay; the
-- answers held for it are dropped.
function SessionStore.End(owner, sid)
  local session = held(owner, sid)
  session.ended = true
  local prefix = owner .. ";" .. sid .. ";"
  for key in pairs(saved.answers) do
    if key:sub(1, #prefix) == prefix then saved.answers[key] = nil end
  end
end

-- Ends every session the owner holds here (the loot master changed, 10.10). Returns their sids.
function SessionStore.EndOwner(owner)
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
  saved.sessions, saved.answers, saved.summaries = {}, {}, {}
  changedAt, summaryAt = {}, {}
end

-- Whether the owner's newest E (10.12) ends a session opened at at that it doesn't list.
local function summaryEnds(owner, sid, at)
  local summary = saved.summaries[owner]
  return summary ~= nil and at ~= nil and at <= summary.at and not summary.sessions[sid]
end

-- Applies an accepted B, L or R of the owner's by 10.10's revisions. A B replaces the copy's listing
-- only with a higher rev, and never in an ended session; an L or R replaces its stage only with a
-- higher rev, so a late call never reopens a result and a repeat changes nothing. An L or R before
-- its B is kept and takes effect with it. A B of a session opened at or before the owner's newest E
-- that the E doesn't list ends that session instead (10.12). Returns true when it changed what is
-- held.
function SessionStore.Apply(owner, fields)
  if SessionStore.Ended(owner, fields.sid) then return false end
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
  end
  touched(owner, fields.sid)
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
  local key = table.concat({ owner, fields.sid, fields.copy, fields.call }, ";")
  ns.Session.Keep()
  saved.answers[key] = saved.answers[key] or {}
  local earlier = saved.answers[key][name]
  if earlier and fields.at <= earlier.at then return false end
  saved.answers[key][name] = fields
  return true
end

-- The players' answers (X) held for a copy's call, by name, on the loot master's copy (read them,
-- never change them).
function SessionStore.Answers(owner, sid, copy, call)
  return saved.answers[table.concat({ owner, sid, copy, call }, ";")] or {}
end

-- The session's digest (10.12): the sum, modulo 2^32, of the revs of its current state (each
-- listed copy's listing and stage), as eight lower-case hex digits. Nil for a session not held.
function SessionStore.Digest(owner, sid)
  local session = find(owner, sid)
  if not session then return nil end
  local sum = 0
  for _, copy in pairs(session.items) do
    if copy.listing then
      sum = (sum + copy.listing.rev + (copy.stage and copy.stage.rev or 0)) % TWO32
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
  saved.summaries[owner] = { at = fields.at, sessions = listed }
  summaryAt[owner] = serial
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

-- Whether this copy should ask the owner for a catch-up (10.12): it lacks something, or a session
-- the owner's newest E lists has another digest here (one not held counts as different). A session
-- changed since that E arrived is skipped: the E no longer says what it holds, and the next E will.
-- An ended session is skipped too: nothing a catch-up sends could change it.
function SessionStore.Differs(owner)
  if SessionStore.Lacking(owner) then return true end
  local summary = saved.summaries[owner]
  for sid, digest in pairs(summary and summary.sessions or {}) do
    local key = owner .. ";" .. sid
    local stale = (changedAt[key] or 0) > (summaryAt[owner] or 0)
    if not stale and not SessionStore.Ended(owner, sid) and SessionStore.Digest(owner, sid) ~= digest then
      return true
    end
  end
  return false
end
