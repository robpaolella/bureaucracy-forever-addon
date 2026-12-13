-- CanUse (#325): whether a class can use an item, design C's council-cant-use (brief 4b): a class list,
-- an armour type, a weapon type; and nothing decided while the game doesn't know enough.
local wow = require("spec.support.wow")

describe("CanUse", function()
  local ns, CanUse
  local ITEM = 19000

  local function item(class, subclass, lines)
    wow.state.items[ITEM] = { name = "Test item", class = class, subclass = subclass, lines = lines }
  end

  before_each(function()
    ns = wow.start()
    CanUse = ns.CanUse
  end)

  it("names its WoW Forever source, and holds every class in each table", function()
    local file = assert(io.open("Modules/CanUse.lua")):read("*a")
    assert.truthy(file:find("wago.tools", 1, true))
    assert.truthy(file:find("1.60.1.71346", 1, true))
    for class in pairs(CanUse.ARMOUR) do
      assert.is_table(CanUse.WEAPONS[class])
      assert.is_string(CanUse.PLURALS[class])
    end
  end)

  describe("armour", function()
    it("says a shaman can't wear plate, with the type's words", function()
      item(4, 4)
      local ok, why = CanUse.Check(ITEM, "SHAMAN")
      assert.is_false(ok)
      assert.same({ tag = "Plate", words = "plate" }, why)
      assert.equal("Not for shamans (plate).", CanUse.Words(why, "SHAMAN"))
    end)

    it("knows each class's armour types", function()
      local cases = {
        { "SHAMAN", 3, true }, { "HUNTER", 3, true }, { "ROGUE", 3, false }, { "PRIEST", 2, false },
        { "DRUID", 2, true }, { "WARRIOR", 4, true }, { "PALADIN", 4, true }, { "MAGE", 1, true },
        { "DRUID", 6, false }, { "SHAMAN", 6, true }, { "SHAMAN", 9, true }, { "SHAMAN", 7, false },
        { "PALADIN", 7, true }, { "DRUID", 8, true }, { "WARLOCK", 2, false },
      }
      for _, case in ipairs(cases) do
        item(4, case[2])
        assert.equal(case[3], (CanUse.Check(ITEM, case[1])), case[1] .. " " .. case[2])
      end
    end)

    it("doesn't judge rings, necks and cloaks by type", function()
      item(4, 0)
      assert.is_true(CanUse.Check(ITEM, "PRIEST"))
    end)
  end)

  describe("weapons", function()
    it("knows each class's weapon types, two-handed ones included", function()
      local cases = {
        { "SHAMAN", 8, false, "two-handed swords" }, { "SHAMAN", 1, true }, { "SHAMAN", 5, true },
        { "PRIEST", 8, false, "two-handed swords" }, { "PRIEST", 15, true }, { "PRIEST", 19, true },
        { "WARRIOR", 19, false, "wands" }, { "ROGUE", 6, false, "polearms" }, { "HUNTER", 6, true },
        { "PALADIN", 15, false, "daggers" }, { "MAGE", 7, true }, { "DRUID", 7, false, "one-handed swords" },
        { "DRUID", 5, true }, { "WARLOCK", 10, true },
      }
      for _, case in ipairs(cases) do
        item(2, case[2])
        local ok, why = CanUse.Check(ITEM, case[1])
        assert.equal(case[3], ok, case[1] .. " " .. case[2])
        if case[4] then assert.equal(case[4], why.words) end
      end
    end)

    it("doesn't judge a weapon type it doesn't know", function()
      item(2, 20)
      assert.is_true(CanUse.Check(ITEM, "MAGE"))
    end)
  end)

  describe("a class list", function()
    it("says no to a class it leaves out, naming the classes it lists", function()
      item(4, 0, { "Unique", "Classes: Warrior, Paladin" })
      local ok, why = CanUse.Check(ITEM, "SHAMAN", "Shaman")
      assert.is_false(ok)
      assert.is_nil(why.tag)
      assert.equal("Not for shamans (Warrior, Paladin only).", CanUse.Words(why, "SHAMAN"))
    end)

    it("says yes to a class it lists", function()
      item(4, 0, { "Classes: Shaman, Warlock, Warrior" })
      assert.is_true(CanUse.Check(ITEM, "SHAMAN", "Shaman"))
      assert.is_true(CanUse.Check(ITEM, "WARRIOR"))
    end)
  end)

  describe("when it can't tell", function()
    it("decides nothing for an item the game doesn't know", function()
      assert.is_nil(CanUse.Check(ITEM, "SHAMAN"))
    end)

    it("still knows the armour type the game gives at once, but not a class list before the data", function()
      wow.state.typed = { [ITEM] = { class = 4, subclass = 4 } }
      assert.is_false((CanUse.Check(ITEM, "SHAMAN")))
      wow.state.typed = { [ITEM] = { class = 4, subclass = 1 } }
      assert.is_nil(CanUse.Check(ITEM, "SHAMAN"))
    end)

    it("decides nothing for an unknown class, and reads the player's from the game", function()
      item(4, 4)
      assert.is_nil(CanUse.Check(ITEM))
      assert.is_nil(CanUse.Check(ITEM, "DEATHKNIGHT"))
      wow.state.class = { "Shaman", "SHAMAN" }
      assert.is_false((CanUse.Check(ITEM)))
      wow.state.class = { "Warrior", "WARRIOR" }
      assert.is_true(CanUse.Check(ITEM))
    end)

    it("decides nothing when the tooltip can't be read", function()
      item(4, 0)
      _G.C_TooltipInfo.GetItemByID = function() return nil end
      assert.is_nil(CanUse.Check(ITEM, "SHAMAN"))
    end)
  end)
end)
