local wow = require("spec.support.wow")

local RAID = "raid00001"
local ME, ANA = "Rae Quill", "Ana Vale"
local TRADE = "You may trade this item with players that were also eligible to loot this item"
  .. " for the next 1 |4hour:hrs;."

local function link(item)
  return "|cffa335ee|Hitem:" .. item .. "::::::::60:::::|h[Item " .. item .. "]|h|r"
end

local function tree()
  return {
    formatVersion = 1, raid = RAID, code = "SMC001", env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "luc", name = "Lucifron", trash = false, items = { 1, 2, 3 } } },
    reserves = {}, awards = {},
  }
end

describe("Reload", function()
  local ns, R

  local function setup()
    ns = wow.start()
    R = ns.Reload
    wow.state.player = ME
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(), "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid(RAID, true))
    wow.state.group, wow.state.groupIsRaid = { ME, ANA }, true
    wow.state.lootMethod = { "master", 0, 0 }
  end
  before_each(setup)

  local function slot(id)
    return { link = link(id), name = "Item " .. id, quality = 4, sourceGuid = "c1", candidates = { ANA, ME } }
  end

  -- A click on Reload: what it returned.
  local function click()
    local out
    wow.click(function() out = R.Click() end)
    return out
  end

  describe("the check", function()
    it("is safe with nothing going on", function()
      assert.is_nil(R.Check())
    end)

    it("is unsafe in combat", function()
      wow.combat(true)
      assert.equal("you're in combat", R.Check())
      wow.combat(false)
      assert.is_nil(R.Check())
    end)

    it("is unsafe in a boss fight", function()
      wow.bossFight(true)
      assert.equal("a boss fight is on", R.Check())
      wow.bossFight(false)
      assert.is_nil(R.Check())
    end)

    it("is unsafe while Take all runs", function()
      wow.openLoot({ slot(1), slot(2) })
      assert(ns.TakeAll.Run())
      assert.equal("Take all is still running", R.Check())
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("LOOT_SLOT_CLEARED", 2)
      assert.is_false(ns.TakeAll.Running())
      assert.equal("the loot window is open", R.Check())
    end)

    it("is unsafe while a roll-off reads rolls, the loot window closed or not", function()
      wow.openLoot({ slot(1) })
      assert(ns.Popup.PickBoss("luc"))
      wow.click(function() assert(ns.Rolls.Start(1, 1, nil, true)) end)
      assert.equal("a roll-off is reading rolls", R.Check())
      wow.closeLoot()
      assert.equal("a roll-off is reading rolls", R.Check())
      ns.Rolls.End(1, 1)
      assert.is_nil(R.Check())
    end)

    it("is unsafe with the loot window open", function()
      wow.openLoot({ slot(1) })
      assert.equal("the loot window is open", R.Check())
      wow.closeLoot()
      assert.is_nil(R.Check())
    end)

    it("is unsafe with the trade window open", function()
      wow.openTrade(ANA)
      assert.equal("the trade window is open", R.Check())
      wow.closeTrade()
      assert.is_nil(R.Check())
    end)

    it("gives the design's note for each reason", function()
      assert.same({
        "Not reloaded: you're in combat. Reload once it ends.",
        "Not reloaded: a boss fight is on. Reload once it ends.",
        "Not reloaded: Take all is still running. Reload once it's done.",
        "Not reloaded: a roll-off is reading rolls. Award it or end it, then Reload.",
        "Not reloaded: the loot window is open. Close it, then Reload.",
        "Not reloaded: the trade window is open. Close it, then Reload.",
      }, { R.Note(R.COMBAT), R.Note(R.BOSS_FIGHT), R.Note(R.TAKE_ALL), R.Note(R.ROLL_OFF), R.Note(R.LOOT),
        R.Note(R.TRADE) })
    end)
  end)

  describe("run when safe", function()
    local runs
    local function count() runs = runs + 1 end
    before_each(function() runs = 0 end)

    it("runs at once when safe", function()
      R.WhenSafe(count)
      assert.equal(1, runs)
    end)

    -- Each unsafe state: how it starts and how it ends (by the game's event, or none).
    local STATES = {
      { "combat", function() wow.combat(true) end, function() wow.combat(false) end },
      { "a boss fight", function() wow.bossFight(true) end, function() wow.bossFight(false) end },
      { "the loot window", function() wow.openLoot({ slot(1) }) end, function() wow.closeLoot() end },
      { "the trade window", function() wow.openTrade(ANA) end, function() wow.closeTrade() end },
    }
    for _, state in ipairs(STATES) do
      it("runs once, at once, when " .. state[1] .. " ends, and not before", function()
        state[2]()
        R.WhenSafe(count)
        wow.advance(5)
        assert.equal(0, runs)
        state[3]()
        assert.equal(1, runs)
        wow.advance(5)
        assert.equal(1, runs)
      end)
    end

    it("runs within a second of Take all ending, which fires no event", function()
      local running = true
      ns.TakeAll.Running = function() return running end
      R.WhenSafe(count)
      wow.advance(3)
      assert.equal(0, runs)
      running = false
      wow.advance(1)
      assert.equal(1, runs)
      wow.advance(5)
      assert.equal(1, runs)
    end)

    it("runs within a second of a roll-off ending, which fires no event", function()
      wow.openLoot({ slot(1) })
      assert(ns.Popup.PickBoss("luc"))
      wow.click(function() assert(ns.Rolls.Start(1, 1, nil, true)) end)
      wow.closeLoot()
      R.WhenSafe(count)
      wow.advance(3)
      assert.equal(0, runs)
      ns.Rolls.End(1, 1)
      assert.equal(0, runs)
      wow.advance(1)
      assert.equal(1, runs)
    end)

    it("waits for the last unsafe state to end", function()
      wow.combat(true)
      wow.openTrade(ANA)
      R.WhenSafe(count)
      wow.combat(false)
      wow.advance(2)
      assert.equal(0, runs)
      wow.closeTrade()
      assert.equal(1, runs)
    end)

    it("runs two waiting callbacks once each, and a failing one doesn't stop the other", function()
      local other = 0
      wow.combat(true)
      R.WhenSafe(function() error("broken") end)
      R.WhenSafe(count)
      R.WhenSafe(function() other = other + 1 end)
      wow.combat(false)
      wow.advance(5)
      wow.combat(true)
      wow.combat(false)
      assert.same({ 1, 1 }, { runs, other })
    end)

    it("checks again before each waiting callback: one that makes now unsafe holds the next", function()
      wow.combat(true)
      R.WhenSafe(function() wow.openTrade(ANA) end)
      R.WhenSafe(count)
      wow.combat(false)
      wow.advance(3)
      assert.equal(0, runs)
      wow.closeTrade()
      assert.equal(1, runs)
    end)

    it("runs from a timer or an event, so the callback can't reload", function()
      wow.combat(true)
      R.WhenSafe(function() R.Click() end)
      wow.combat(false)
      assert.equal(0, wow.reloads)
    end)
  end)

  describe("the click", function()
    it("reloads when safe", function()
      assert.is_nil(click())
      assert.equal(1, wow.reloads)
    end)

    it("reloads nothing at an unsafe moment and says why", function()
      wow.openLoot({ slot(1) })
      assert.equal("the loot window is open", click())
      wow.closeLoot()
      wow.combat(true)
      assert.equal("you're in combat", click())
      assert.equal(0, wow.reloads)
    end)

    it("has the button on: a click reloads (#287)", function()
      assert.is_true(R.button)
    end)

    it("with the button off, reloads nothing and asks for /reload typed", function()
      R.button = false
      assert.equal(R.TYPE, click())
      assert.equal("type /reload", R.TYPE)
      assert.equal(0, wow.reloads)
    end)

    it("is the add-on's only ReloadUI call", function()
      local _, files = wow.readToc()
      local found = {}
      for _, file in ipairs(files) do
        local path = file:gsub("\\", "/")
        local text = assert(io.open(path)):read("*a")
        for line in text:gmatch("[^\n]+") do
          local code = line:gsub("%-%-.*$", "")
          if code:find("ReloadUI", 1, true) then
            found[#found + 1] = path .. ": " .. line:match("^%s*(.-)%s*$")
          end
        end
      end
      assert.same({ "Modules/Reload.lua: ReloadUI()" }, found)
    end)
  end)

  describe("what a /reload keeps", function()
    it("keeps a held drop, an award and an owed trade", function()
      -- Two drops taken to the bags: one waits for an award, the other is awarded and owed to Ana.
      local ids = {}
      for n = 1, 2 do
        ids[n] = assert(ns.Drops.Record({ item = n, link = link(n), corpse = "c" .. n, boss = "luc" }))
        assert(ns.Drops.Take(ids[n]))
        wow.setBag(0, n, { id = n, link = link(n), guid = "g" .. n, trade = TRADE })
      end
      wow.advance(1)
      local op
      wow.click(function() op = ns.Owed.Award(ids[2], { char = ANA, user = "u_ana", method = "HR" }) end)
      assert(op)

      local bags = wow.state.bags
      ns = wow.start({ saved = { BureaucracyForeverDB = BureaucracyForeverDB } })
      wow.state.player, wow.state.bags = ME, bags
      wow.state.group, wow.state.groupIsRaid = { ME, ANA }, true
      wow.fire("PLAYER_ENTERING_WORLD", false, true)

      assert.equal("held", ns.Drops.Get(ids[1]).state)
      local award = ns.Records.Get(op.key or op.id)
      assert.same({ ANA, 2 }, { award.char, award.item })
      local owed = ns.Owed.List()
      assert.same({ 1, ids[2], ANA }, { #owed, owed[1].id, owed[1].char })
    end)
  end)
end)
