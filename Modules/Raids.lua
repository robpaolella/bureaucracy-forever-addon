-- Raids: the loaded raids' snapshots, kept between sessions (ADDON-SPEC.md 2, 2.1; #47).
-- Saved as BureaucracyForeverDB.raids[raidId] = { pasted = copy, inbox = copy }, each copy
-- { snapshot, loadedAt }. A raid's two copies are kept apart: a pasted one stays until the
-- officer removes it, the inbox's are replaced on every read. The copy in use is the one with
-- the later `generated`; on a tie the pasted one (same site build, so same content).
-- The selection (activeRaid) is Selection's (#63); the award lists (awards[raidId], noRaid) are #7's.
local _, ns = ...

local Raids = {}
ns.Raids = Raids

-- Hooks for the selection (#63). afterLoad(raidId) runs after a raid's snapshot is stored.
-- beforeRemove(raidId, confirmed) runs before a pasted raid is removed: it returns nil to let
-- it go, or a reason (such as "needs confirmation") to refuse.
Raids.afterLoad = nil
Raids.beforeRemove = nil

-- Others that run after a snapshot is stored, after afterLoad: Raids.OnLoad(hook), hook(raidId).
local loadHooks = {}
function Raids.OnLoad(hook)
  loadHooks[#loadHooks + 1] = hook
end

-- Others that run after a pasted copy is removed: Raids.OnRemove(hook), hook(raidId).
local removeHooks = {}
function Raids.OnRemove(hook)
  removeHooks[#removeHooks + 1] = hook
end

local function afterLoad(raidId)
  if #ns.Records.Ops(raidId) > 0 then Raids.Keep(raidId) end
  if Raids.afterLoad then Raids.afterLoad(raidId) end
  for _, hook in ipairs(loadHooks) do hook(raidId) end
end

local ORIGINS = { pasted = true, inbox = true }

local function store()
  ns.db.raids = ns.db.raids or {}
  return ns.db.raids
end

local function copyInUse(entry)
  local pasted, inbox = entry.pasted, entry.inbox
  if not (pasted and inbox) then return pasted or inbox, pasted and "pasted" or "inbox" end
  if inbox.snapshot.generated > pasted.snapshot.generated then return inbox, "inbox" end
  return pasted, "pasted"
end

local function loadedIds()
  local ids = {}
  for id, entry in pairs(store()) do
    if entry.pasted or entry.inbox then ids[id] = true end
  end
  return ids
end

local function loaded(raidId)
  if not raidId then return nil end
  local entry = store()[raidId]
  if entry and (entry.pasted or entry.inbox) then return entry end
end

-- The ids of the loaded raids, sorted.
function Raids.Ids()
  local ids = {}
  for id in pairs(loadedIds()) do ids[#ids + 1] = id end
  table.sort(ids)
  return ids
end

-- The snapshot in use for a loaded raid, or nil.
function Raids.Get(raidId)
  local entry = loaded(raidId)
  return entry and copyInUse(entry).snapshot
end

-- Stores a snapshot validated by Snapshot.Validate, with its origin ("pasted" or "inbox").
-- A new copy replaces the raid's held copy of the same origin. Returns the raid id.
function Raids.Load(snapshot, origin)
  assert(ORIGINS[origin], "origin must be pasted or inbox")
  local raids = store()
  raids[snapshot.raid] = raids[snapshot.raid] or {}
  raids[snapshot.raid][origin] = { snapshot = snapshot, loadedAt = time() }
  afterLoad(snapshot.raid)
  return snapshot.raid
end

-- Replaces every inbox copy with the given validated snapshots (one per raid); an empty list
-- clears them, and pasted copies stay. Returns two lists of raid ids, sorted: the raids loaded
-- now that weren't before, and the raids no longer loaded at all (a pasted copy keeps a raid).
function Raids.ReplaceInbox(snapshots)
  local before = loadedIds()
  local raids = store()
  for id, entry in pairs(raids) do
    entry.inbox = nil
    if not entry.pasted then raids[id] = nil end
  end
  local now = time()
  for _, snapshot in ipairs(snapshots) do
    raids[snapshot.raid] = raids[snapshot.raid] or {}
    raids[snapshot.raid].inbox = { snapshot = snapshot, loadedAt = now }
  end
  local after = loadedIds()
  local added, left = {}, {}
  for id in pairs(after) do
    if not before[id] then added[#added + 1] = id end
  end
  for id in pairs(before) do
    if not after[id] then left[#left + 1] = id end
  end
  table.sort(added)
  table.sort(left)
  for _, snapshot in ipairs(snapshots) do afterLoad(snapshot.raid) end
  return added, left
end

-- Removes a raid's pasted copy; its inbox copy, if any, stays loaded. confirmed is passed to
-- the beforeRemove hook. Returns true, or nil and why: "not pasted" or the hook's reason.
function Raids.Remove(raidId, confirmed)
  local entry = store()[raidId]
  if not (entry and entry.pasted) then return nil, "not pasted" end
  if Raids.beforeRemove then
    local reason = Raids.beforeRemove(raidId, confirmed)
    if reason then return nil, reason end
  end
  entry.pasted = nil
  if not entry.inbox then store()[raidId] = nil end
  Raids.DropHandouts()
  for _, hook in ipairs(removeHooks) do hook(raidId) end
  return true
end

-- Drops the saved outside hand-outs (BureaucracyForeverDB.outside, #137) of every raid no longer
-- loaded: they can't be recorded there (#143). Run on removing a pasted copy, and at login or
-- /reload once the inbox is read. A question open or waiting for one stays as it is.
function Raids.DropHandouts()
  if type(ns.db.outside) ~= "table" then return end
  for raidId in pairs(ns.db.outside) do
    if not loaded(raidId) then ns.db.outside[raidId] = nil end
  end
end

-- Keeps a loaded raid's details (BureaucracyForeverDB.raidInfo[raidId]: code, env, name,
-- startsAt) so its awards can still be copied out once it leaves the list (#187). Run when an
-- operation is recorded for a loaded raid and when a raid holding operations loads; nothing for a raid
-- not loaded.
function Raids.Keep(raidId)
  local snapshot = Raids.Get(raidId)
  if not snapshot then return end
  ns.db.raidInfo = ns.db.raidInfo or {}
  ns.db.raidInfo[raidId] = { code = snapshot.code, env = snapshot.env, name = snapshot.name,
    startsAt = snapshot.startsAt }
end

-- The kept details of a raid, loaded or not: { code, env, name, startsAt }, or nil.
function Raids.Info(raidId)
  local snapshot = Raids.Get(raidId)
  if snapshot then
    return { code = snapshot.code, env = snapshot.env, name = snapshot.name, startsAt = snapshot.startsAt }
  end
  return raidId and (ns.db.raidInfo or {})[raidId] or nil
end

-- The raids not loaded whose details are kept and that hold operations, for Awards out only (nothing
-- else treats them as loaded): { id, code, env, name, startsAt }, soonest start first.
function Raids.Unloaded()
  local list = {}
  for id, info in pairs(ns.db.raidInfo or {}) do
    if not loaded(id) and #ns.Records.Ops(id) > 0 then
      list[#list + 1] = { id = id, code = info.code, env = info.env, name = info.name,
        startsAt = info.startsAt }
    end
  end
  table.sort(list, function(a, b)
    if a.startsAt ~= b.startsAt then return a.startsAt < b.startsAt end
    return a.id < b.id
  end)
  return list
end

-- The loaded raid with this code (spec 2), as its id and snapshot. A code two loaded raids
-- share gives neither: nil and a notice for the officer.
function Raids.FindByCode(code)
  local found
  code = tostring(code):upper()
  for id in pairs(loadedIds()) do
    if Raids.Get(id).code:upper() == code then
      if found then
        return nil, "Two loaded raids have the code " .. code .. ". Choose the raid in the Sync tab."
      end
      found = id
    end
  end
  if found then return found, Raids.Get(found) end
end

-- The loaded raids for the Sync tab, soonest start first. Each: id, code, name, env, instance
-- (when present), startsAt, durationMin, generated, reservesLockAt (when known) and loadedAt of the
-- copy in use, origin (the copy in use: "pasted" or "inbox"), and pasted and inbox (true for each copy
-- held). Then the selection (Selection.Status) and the helper's inbox read (Inbox.Status).
function Raids.Status()
  local list = {}
  for id in pairs(loadedIds()) do
    local entry = store()[id]
    local copy, origin = copyInUse(entry)
    local s = copy.snapshot
    list[#list + 1] = {
      id = id, code = s.code, name = s.name, env = s.env, instance = s.instance,
      startsAt = s.startsAt, durationMin = s.durationMin, generated = s.generated,
      reservesLockAt = s.reservesLockAt, loadedAt = copy.loadedAt, origin = origin,
      pasted = entry.pasted ~= nil, inbox = entry.inbox ~= nil,
    }
  end
  table.sort(list, function(a, b)
    if a.startsAt ~= b.startsAt then return a.startsAt < b.startsAt end
    return a.id < b.id
  end)
  return list, ns.Selection.Status(), ns.Inbox.Status()
end

-- The environment of the selected raid (activeRaid), or nil with none or one not loaded:
-- awards are then held as no raid (#7).
function Raids.Env()
  local snapshot = Raids.Get(ns.db.activeRaid)
  return snapshot and snapshot.env
end

-- The saved award records of a raid, voided ones included, and the no-raid list. #7 fills them.
function Raids.Awards(raidId)
  return (ns.db.awards or {})[raidId] or {}
end

function Raids.NoRaidAwards()
  return ns.db.noRaid or {}
end

-- The no-raid awards that are real, not practice: what the Sync tab counts, attaches and discards.
function Raids.RealNoRaidAwards()
  local real = {}
  for _, award in ipairs(Raids.NoRaidAwards()) do
    if not award.practice then real[#real + 1] = award end
  end
  return real
end

function Raids.HasAwards(raidId)
  return #Raids.Awards(raidId) > 0
end

-- The raid as one line: the event's name as the site gives it, then " · " and its day, unless the
-- name already holds that day (the site names events like "... — Sat Dec 5"), so it shows once.
local DAY_FORMATS = { "%a %b %d", "%b %d", "%d %b", "%a %d %b", "%A %B %d", "%B %d", "%d %B", "%a %B %d",
  "%d %B %Y", "%Y-%m-%d" }
function Raids.Label(name, startsAt)
  local lowered = name:lower()
  for _, format in ipairs(DAY_FORMATS) do
    local day = date(format, startsAt)
    for _, form in ipairs({ day, (day:gsub("(%s)0(%d)", "%1%2")) }) do
      -- Not followed by another digit, so "Dec 1" isn't found in "Dec 12".
      if lowered:find(form:lower():gsub("%p", "%%%0") .. "%f[%D]") then return name end
    end
  end
  return name .. " · " .. date("%a %d %b", startsAt)
end
