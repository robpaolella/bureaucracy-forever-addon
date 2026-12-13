-- Selection: the group's raid selection, which raid awards go to (ADDON-SPEC.md 2.1, 10.4; #63).
-- Saved for the helper: activeRaid (a raid id or nil), activeBy ("none", "chosen" or "off") and
-- chosenBy (the officer's name or nil). Beside them, the add-on's own: selectionCode (the chosen
-- raid's code, kept while it waits for that raid to load), selectionAt and selectionBy (the
-- choice's time and chooser, which order changes that cross: the later (at, by) wins),
-- selectionName and selectionStartsAt (the chosen raid's, for the notice when it leaves the list)
-- and gone (the raid that left the list, until the next choice).
local _, ns = ...

local Selection = {}
ns.Selection = Selection

local NEEDS_CONFIRMATION = "needs confirmation"

local function db() return ns.db end
local goneThisSession = false

local hooks = {}

-- fn() runs after the selection changes: the Group section redraws on it.
function Selection.OnChange(fn) hooks[#hooks + 1] = fn end

local function set(activeBy, raidId, code, at, by)
  local d = db()
  local snapshot = ns.Raids.Get(raidId)
  d.activeBy, d.activeRaid = activeBy, raidId
  d.chosenBy = activeBy ~= "none" and by or nil
  d.selectionCode, d.selectionAt, d.selectionBy = code, at, by
  d.selectionName, d.selectionStartsAt = snapshot and snapshot.name, snapshot and snapshot.startsAt
  d.gone = nil
  for _, fn in ipairs(hooks) do fn() end
end

-- True when name a comes before b byte by byte, whatever the game's locale (spec 2.1, 10.4).
function Selection.NameBefore(a, b)
  for i = 1, math.min(#a, #b) do
    local x, y = a:byte(i), b:byte(i)
    if x ~= y then return x < y end
  end
  return #a < #b
end

-- True when (at, by) is later than the held choice: at first, then by byte by byte.
local function isLater(at, by)
  local d = db()
  if not d.selectionAt then return true end
  if at ~= d.selectionAt then return at > d.selectionAt end
  return Selection.NameBefore(d.selectionBy or "", by)
end

-- Hub sets it to share this officer's own choices with the group (an S message, #62).
local function chosen()
  if Selection.onChoose then Selection.onChoose() end
end

-- This officer's name and a time later than the held choice's, so the change wins everywhere.
local function mine()
  local at = time()
  local held = db().selectionAt
  if held and at <= held then at = held + 1 end
  return at, ns.PlayerName()
end

-- True when moving the selection off the current raid needs the officer's confirmation.
local function leavingAwards(raidId)
  local current = db().activeRaid
  return current ~= nil and current ~= raidId and ns.Raids.HasAwards(current)
end

-- Selects the loaded raid with this code, or holds the code until it loads. A code two loaded
-- raids share selects neither: it is held and the notice returned.
local function applyCode(code, at, by)
  local raidId, notice = ns.Raids.FindByCode(code)
  if raidId then
    set("chosen", raidId, code, at, by)
    return nil
  end
  set("chosen", nil, code, at, by)
  return notice
end

-- activeBy, with no saved choice read as "none".
function Selection.ActiveBy()
  return db().activeBy or "none"
end

-- True on a run that is not a guild run: nothing is recorded, shown or sent (spec 2.1, "No").
function Selection.IsQuiet()
  return Selection.ActiveBy() == "off"
end

-- This officer chooses a loaded raid. Moving off a raid with awards returns nil and
-- "needs confirmation" until confirmed. Choosing the selected raid again changes nothing.
-- Returns true, or nil and why ("not loaded" or "needs confirmation").
function Selection.ChooseRaid(raidId, confirmed)
  local snapshot = ns.Raids.Get(raidId)
  if not snapshot then return nil, "not loaded" end
  if Selection.ActiveBy() == "chosen" and db().activeRaid == raidId then return true end
  if leavingAwards(raidId) and not confirmed then return nil, NEEDS_CONFIRMATION end
  local at, by = mine()
  set("chosen", raidId, snapshot.code:upper(), at, by)
  chosen()
  return true
end

-- This officer chooses "not a guild run". It never asks: awards stay with their raid, and
-- choosing a raid again undoes it.
function Selection.ChooseOff()
  if Selection.ActiveBy() == "off" then return true end
  local at, by = mine()
  set("off", nil, nil, at, by)
  chosen()
  return true
end

-- The site's pasted reserves text (spec 3.2): loads the raid and chooses it. Returns the raid
-- id, the update notice (or nil) and, when choosing needs confirmation, "needs confirmation":
-- the raid stays loaded and ChooseRaid(raidId, true) chooses it. A text that can't be read
-- returns nil and the error.
function Selection.Paste(pasted, confirmed)
  local snapshot, notice = ns.Sync.ReadPasted(pasted)
  if not snapshot then return nil, notice end
  local raidId = ns.Raids.Load(snapshot, "pasted")
  local _, waiting = Selection.ChooseRaid(raidId, confirmed)
  return raidId, notice, waiting
end

-- Applies the group's choice (an S message, spec 10.4): a raid code, or "-" for not a guild
-- run, with the sender's time and chooser. Only a later (at, by) applies; it never asks.
-- Returns true when applied, nil when not, and a notice when the code names two loaded raids.
function Selection.Apply(choice, at, by)
  if not isLater(at, by) then return nil end
  if choice == "-" then
    set("off", nil, nil, at, by)
    return true
  end
  return true, applyCode(choice:upper(), at, by)
end

-- The selected raid is no longer loaded (it left the inbox and isn't pasted): the selection
-- becomes none and its awards stay. Returns the notice for the officer, or nil when raidId
-- wasn't the selected raid or is still loaded.
function Selection.RaidGone(raidId)
  local d = db()
  if raidId == nil or d.activeRaid ~= raidId or ns.Raids.Get(raidId) then return nil end
  local name = d.selectionCode or raidId
  local gone = { raid = raidId, code = d.selectionCode, name = d.selectionName,
    startsAt = d.selectionStartsAt }
  set("none", nil, nil, d.selectionAt, d.selectionBy)
  d.gone, goneThisSession = gone, true
  return "The selected raid (" .. name .. ") is no longer loaded. Choose the raid in the Sync tab."
end

-- The raid that left the list and cleared the selection, until the next choice: raid, code, and
-- name and startsAt when known (nil for a choice saved before they were kept). Then true when it
-- left in this session, so the notice shows once.
function Selection.Gone()
  return db().gone, db().gone ~= nil and goneThisSession
end

-- The instance the player is in: its number (GetInstanceInfo's 8th value, the raid's `instance`)
-- and its name, for people only (spec 2.1). Outside any instance the game gives a continent's.
function Selection.Instance()
  local name, _, _, _, _, _, _, id = GetInstanceInfo()
  return id, name
end

local SUGGEST_AHEAD = 12 * 60 * 60

-- The loaded raid to pre-select in the raid question for an instance number (spec 2.1), or nil.
-- A candidate has that instance and is under way or starts within 12 hours (spec 7.5). One under
-- way beats any not started; two under way give none; among those not started the soonest start
-- wins, and two with that same start give none. It only suggests; it never selects.
function Selection.Suggest(instance)
  if instance == nil then return nil end
  local now = time()
  local underWay, soonest, tied = {}, nil, false
  for _, raid in ipairs(ns.Raids.Status()) do
    if raid.instance == instance and raid.startsAt <= now + SUGGEST_AHEAD
      and now < raid.startsAt + raid.durationMin * 60 then
      if raid.startsAt <= now then
        underWay[#underWay + 1] = raid.id
      elseif not soonest or raid.startsAt < soonest.startsAt then
        soonest, tied = raid, false
      elseif raid.startsAt == soonest.startsAt then
        tied = true
      end
    end
  end
  if #underWay > 0 then return #underWay == 1 and underWay[1] or nil end
  if soonest and not tied then return soonest.id end
end

-- Sets none and forgets the held choice, so any choice from the group applies (leaving the
-- group, or logging in outside one; #62).
function Selection.Clear()
  set("none", nil, nil, nil, nil)
end

-- The selection for the status read: activeRaid, activeBy, chosenBy, at, code, and waiting
-- (true when a chosen raid isn't loaded yet).
function Selection.Status()
  local d = db()
  local activeBy = Selection.ActiveBy()
  return {
    activeRaid = d.activeRaid, activeBy = activeBy, chosenBy = d.chosenBy,
    at = d.selectionAt, code = d.selectionCode,
    waiting = activeBy == "chosen" and d.activeRaid == nil,
  }
end

-- A raid loaded with the chosen code: a choice waiting for it is applied, and a second raid
-- with the selected raid's code leaves neither selected (spec 10.4). A newer copy of the selected
-- raid updates its name and start, kept for the notice when it leaves the list.
ns.Raids.afterLoad = function(raidId)
  local d = db()
  if d.activeRaid == raidId then
    local snapshot = ns.Raids.Get(raidId)
    d.selectionName, d.selectionStartsAt = snapshot.name, snapshot.startsAt
    return
  end
  if Selection.ActiveBy() ~= "chosen" or not d.selectionCode then return end
  if ns.Raids.Get(raidId).code:upper() ~= d.selectionCode then return end
  applyCode(d.selectionCode, d.selectionAt, d.selectionBy)
end

-- Removing a pasted raid with awards asks first, selected or not (design #44); its awards stay.
-- Removing the selected raid's last copy sets none.
ns.Raids.beforeRemove = function(raidId, confirmed)
  if ns.Raids.HasAwards(raidId) and not confirmed then return NEEDS_CONFIRMATION end
  local d = db()
  if d.activeRaid == raidId and not d.raids[raidId].inbox then
    set("none", nil, nil, d.selectionAt, d.selectionBy)
  end
end
