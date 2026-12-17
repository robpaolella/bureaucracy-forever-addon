local wow = require("spec.support.wow")

local RAID, OTHER = "cm9xr2k4a0001", "cm9xr2k4a0002"
local ZOE, BO, CY = "Zoé Brûlé", "Bo Marsh", "Cy Dunn"

local function snapshot(id, officers)
  return {
    formatVersion = 1, raid = id, code = "S" .. id:sub(-5):upper(), env = "staging",
    name = "Molten Core", startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = {}, reserves = {}, awards = {}, officers = officers,
  }
end

describe("Roles", function()
  local ns, Roles

  local function load(id, officers)
    ns.Raids.Load(assert(ns.Snapshot.Validate(snapshot(id, officers), "0.1.0")), "pasted")
  end

  local function logs(text)
    local n = 0
    for _, entry in ipairs(ns.log) do
      if entry.text:find(text, 1, true) then n = n + 1 end
    end
    return n
  end

  before_each(function()
    ns = wow.start()
    Roles = ns.Roles
    wow.state.player = "Rae Quill"
    wow.state.group, wow.state.groupIsRaid = { "Rae Quill", ZOE, BO, CY }, true
  end)

  describe("the mode", function()
    it("is members' mode with no snapshot, officer mode with one, and members' again once it is removed",
      function()
        assert.are.equal("member", Roles.Mode())
        assert.is_false(Roles.IsOfficerMode())
        load(RAID, { ZOE })
        assert.are.equal("officer", Roles.Mode())
        assert.is_true(Roles.IsOfficerMode())
        load(OTHER)
        assert.is_true(ns.Raids.Remove(RAID, true))
        assert.are.equal("officer", Roles.Mode())
        assert.is_true(ns.Raids.Remove(OTHER, true))
        assert.are.equal("member", Roles.Mode())
      end)
  end)

  describe("IsOfficer", function()
    it("follows the raid's list, by the name the game reports with or without a realm", function()
      load(RAID, { ZOE, BO })
      assert.is_true(Roles.IsOfficer(ZOE, RAID))
      assert.is_true(Roles.IsOfficer(BO .. "-Realm", RAID))
      assert.is_false(Roles.IsOfficer(CY, RAID))
      assert.is_false(Roles.IsOfficer("Bo", RAID))
      assert.is_false(Roles.IsOfficer(nil, RAID))
    end)

    it("treats a Raid Lead on the list like an officer: the list holds both, with no rank (#374)", function()
      -- ADDON-SPEC "Officers": officers and in-guild Raid Leads, every character, in one list.
      load(RAID, { ZOE, BO })
      assert.is_true(Roles.IsOfficerMode())
      assert.is_true(Roles.IsOfficer(BO, RAID))
      assert.is_true(Roles.IsOfficer(ZOE, RAID))
      assert.is_false(Roles.IsOfficer(CY, RAID))
    end)

    it("is false for a raid not loaded, and for any name with no raid loaded", function()
      assert.is_false(Roles.IsOfficer(ZOE, RAID))
      assert.is_false(Roles.IsOfficer(ZOE))
    end)

    for _, case in ipairs({ { "no list", nil }, { "an empty list", {} } }) do
      it("passes every name for a raid with " .. case[1] .. ", and logs it once", function()
        load(RAID, case[2])
        assert.is_true(Roles.IsOfficer(CY, RAID))
        assert.is_true(Roles.IsOfficer(ZOE, RAID))
        assert.is_true(Roles.IsOfficer(CY))
        assert.are.equal(1, logs("raid SA0001 has no officer list"))
      end)
    end

    it("checks each raid against its own list", function()
      load(RAID, { ZOE })
      load(OTHER, { BO })
      assert.is_true(Roles.IsOfficer(ZOE, RAID))
      assert.is_false(Roles.IsOfficer(ZOE, OTHER))
      assert.is_true(Roles.IsOfficer(BO, OTHER))
      assert.is_false(Roles.IsOfficer(BO, RAID))
    end)

    it("with no raid given, needs any loaded list when every raid has one, and passes all when one has none",
      function()
        load(RAID, { ZOE })
        load(OTHER, { BO })
        assert.is_true(Roles.IsOfficer(ZOE))
        assert.is_true(Roles.IsOfficer(BO))
        assert.is_false(Roles.IsOfficer(CY))
        load(OTHER)
        assert.is_true(Roles.IsOfficer(CY))
      end)
  end)

  describe("the loot master", function()
    it("is the game's master looter as a bare name, nil when master loot is off", function()
      assert.is_nil(Roles.LootMaster())
      wow.state.lootMethod = { "master", nil, 3 }
      assert.are.equal(BO, Roles.LootMaster())
      wow.state.lootMethod = { "master", 0, 0 }
      assert.are.equal("Rae Quill", Roles.LootMaster())
    end)

    it("not on the selected raid's list is kept as a status and logged once", function()
      load(RAID, { ZOE, BO })
      load(OTHER, { CY })
      assert.is_true(ns.Selection.ChooseRaid(RAID, true))
      wow.state.lootMethod = { "master", nil, 4 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.are.equal(CY, Roles.LootMasterNotOfficer())
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.are.equal(1, logs("the loot master, Cy Dunn, isn't on the raid's officer list"))
      wow.state.lootMethod = { "master", nil, 3 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.is_nil(Roles.LootMasterNotOfficer())
      wow.state.lootMethod = { "master", nil, 4 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.are.equal(2, logs("the loot master, Cy Dunn, isn't on the raid's officer list"))
    end)

    it("is checked against every loaded raid when none is selected", function()
      load(RAID, { ZOE })
      load(OTHER, { CY })
      wow.state.lootMethod = { "master", nil, 4 }
      assert.is_nil(Roles.LootMasterNotOfficer())
      wow.state.lootMethod = { "master", nil, 3 }
      assert.are.equal(BO, Roles.LootMasterNotOfficer())
    end)

    it("sets no status in members' mode, or for an officer, or with master loot off", function()
      wow.state.lootMethod = { "master", nil, 4 }
      assert.is_nil(Roles.LootMasterNotOfficer())
      load(RAID, { ZOE })
      wow.state.lootMethod = { "master", nil, 2 }
      assert.is_nil(Roles.LootMasterNotOfficer())
      wow.state.lootMethod = { "group", 0, 0 }
      assert.is_nil(Roles.LootMasterNotOfficer())
    end)
  end)
end)
