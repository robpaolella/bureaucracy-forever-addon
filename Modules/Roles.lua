-- Roles: officer mode and members' mode, who is an officer of each loaded raid, and the loot master
-- (ADDON-SPEC.md 10.2a; #220). The matrix of what each role sees, sends and accepts: docs/roles.md.
-- Officer mode: the add-on holds at least one loaded snapshot (only officers can get one). Members'
-- mode: it holds none. A raid's officers are its snapshot's `officers` list; a snapshot with no list
-- (absent or empty) trusts any group member for its raid, as before the list existed.
local _, ns = ...

local Roles = {}
ns.Roles = Roles

local bare = ns.Rules.Bare

-- The raids already logged as having no officer list, this session.
local unlisted = {}

-- "officer" when a snapshot is loaded, else "member".
function Roles.Mode()
  return #ns.Raids.Ids() > 0 and "officer" or "member"
end

function Roles.IsOfficerMode()
  return Roles.Mode() == "officer"
end

-- The loaded raid's officers as a set of bare names, or nil when its snapshot has no list (logged
-- once per raid). false when the raid isn't loaded.
local function officers(raidId)
  local snapshot = ns.Raids.Get(raidId)
  if not snapshot then return false end
  if not snapshot.officers or #snapshot.officers == 0 then
    if not unlisted[raidId] then
      unlisted[raidId] = true
      ns.Log("Roles: raid " .. snapshot.code .. " has no officer list, so any group member's sync"
        .. " messages are accepted for it.")
    end
    return nil
  end
  local set = {}
  for _, name in ipairs(snapshot.officers) do set[bare(name)] = true end
  return set
end

-- Whether the name may act as an officer for a loaded raid: it is on the raid's list, or the raid
-- has no list. With no raidId, every loaded raid applies (the rule for P and S, which carry none):
-- when any has no list the name passes, else it must be on at least one. False with none loaded.
function Roles.IsOfficer(name, raidId)
  if not name then return false end
  name = bare(name)
  if raidId then
    local set = officers(raidId)
    if set == nil then return true end
    return set ~= false and set[name] == true
  end
  local found = false
  for _, id in ipairs(ns.Raids.Ids()) do
    local set = officers(id)
    if set == nil then return true end
    found = found or set[name] == true
  end
  return found
end

-- The loot master's bare name, or nil when master loot is off.
function Roles.LootMaster()
  local name = ns.Sync.LootMaster()
  return name and bare(name) or nil
end

-- The loot master's bare name when officer mode is on and they aren't an officer of the selected
-- raid (of every loaded raid, by IsOfficer's rule, when none is selected), else nil. The officers'
-- window can show it.
function Roles.LootMasterNotOfficer()
  if not Roles.IsOfficerMode() then return nil end
  local master = Roles.LootMaster()
  if not master then return nil end
  local raidId = ns.Raids.Get(ns.db.activeRaid) and ns.db.activeRaid or nil
  if Roles.IsOfficer(master, raidId) then return nil end
  return master
end

-- Logs a loot master who isn't an officer once each time one becomes it.
local logged
local function checkLootMaster()
  local master = Roles.LootMasterNotOfficer()
  if master and master ~= logged then
    ns.Log("Roles: the loot master, " .. master .. ", isn't on the raid's officer list.")
  end
  logged = master
end

ns.On("PARTY_LOOT_METHOD_CHANGED", checkLootMaster)
ns.On("GROUP_ROSTER_UPDATE", checkLootMaster)
ns.Raids.OnLoad(checkLootMaster)
