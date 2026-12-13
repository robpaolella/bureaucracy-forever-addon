-- SessionStore: the loot sessions this copy holds, in memory (ADDON-SPEC.md 10.7, 10.10, 10.12;
-- #308). A session is known by its owner (the loot master who sent it) and its sid, and keeps its
-- at, its copies, whether it has ended and, per item copy, its listing (the newest B) and its stage
-- (the newest L or R), each with its rev; on the loot master's own copy, also each player's answer
-- per call. Session hands it what its sender rules accepted, and the loot master's own messages as
-- they leave (#242); Session ends sessions when the loot master changes, and empties it when the
-- player leaves the group. Saving it is #316's. Nothing here sends, and nothing becomes an award
-- operation.
local _, ns = ...

local SessionStore = {}
ns.SessionStore = SessionStore

local TWO32 = 2 ^ 32

-- By owner .. ";" .. sid: { owner, sid, at, copies, ended, items = { [copy] = { listing, stage,
-- answers = { [call] = { [name] = X fields } } } } }.
local sessions = {}

local function find(owner, sid)
  return sessions[owner .. ";" .. sid]
end

-- The session, made when it isn't held yet.
local function held(owner, sid)
  local key = owner .. ";" .. sid
  sessions[key] = sessions[key] or { owner = owner, sid = sid, items = {} }
  return sessions[key]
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
  for _, copy in pairs(session.items) do copy.answers = {} end
end

-- Ends every session the owner holds here (the loot master changed, 10.10). Returns their sids.
function SessionStore.EndOwner(owner)
  local ended = {}
  for _, session in pairs(sessions) do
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
  for _, session in pairs(sessions) do list[#list + 1] = session end
  table.sort(list, function(a, b)
    if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
    return a.owner .. a.sid < b.owner .. b.sid
  end)
  return list
end

-- Forgets every session: the player left the group (10.7).
function SessionStore.Clear()
  sessions = {}
end

-- Applies an accepted B, L or R of the owner's by 10.10's revisions. A B replaces the copy's listing
-- only with a higher rev, and never in an ended session; an L or R replaces its stage only with a
-- higher rev, so a late call never reopens a result and a repeat changes nothing. An L or R before
-- its B is kept and takes effect with it. Returns true when it changed what is held.
function SessionStore.Apply(owner, fields)
  if SessionStore.Ended(owner, fields.sid) then return false end
  local session = held(owner, fields.sid)
  session.items[fields.copy] = session.items[fields.copy] or { answers = {} }
  local copy = session.items[fields.copy]
  if fields.kind == "B" then
    if copy.listing and fields.rev <= copy.listing.rev then return false end
    copy.listing = fields
    session.at, session.copies = fields.at, fields.copies
    return true
  end
  if copy.stage and fields.rev <= copy.stage.rev then return false end
  copy.stage = fields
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
  local answers = find(owner, fields.sid).items[fields.copy].answers
  answers[fields.call] = answers[fields.call] or {}
  local earlier = answers[fields.call][name]
  if earlier and fields.at <= earlier.at then return false end
  answers[fields.call][name] = fields
  return true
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
