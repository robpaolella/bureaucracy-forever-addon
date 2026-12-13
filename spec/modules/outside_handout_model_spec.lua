-- luacheck: max line length 130
local wow = require("spec.support.wow")

local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[Item " .. id .. "]|h|r" end

local function holder(char, kind)
  return { user = char:lower():gsub("%s", ""), char = char, kind = kind, trial = false }
end

local function tree()
  return {
    formatVersion = 1, raid = "raid00001", code = "SMC001", env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = {
      { id = "boss-lucif", name = "Lucifron", trash = false, items = { 1, 2, 3 } },
      { id = "boss-magma", name = "Magmadar", trash = false, items = { 4 } },
    },
    reserves = {
      [1] = { holder("Ashla Brightwater", "HR") },
      [2] = { holder("Doran Vale", "SR") },
    },
    awards = {},
  }
end

-- The data the hand-out question draws from (OutsideHandout.Question), called without reading frames.
describe("the outside hand-out question as data", function()
  local ns, O

  before_each(function()
    ns = wow.start()
    O = ns.OutsideHandout
    wow.state.group = { "Masterlooter", "Ashla Brightwater", "Doran Vale", "Bram Ironvein" }
    wow.state.groupIsRaid = true
    wow.state.lootMethod = { "master", 0, 0 }
    wow.state.instance = { name = "Molten Core", type = "raid", id = 409 }
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(), "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid("raid00001"))
    for _ = 1, 30 do wow.advance(1) end
  end)

  local function ask(item, winner, boss, extra)
    local h = { winner = winner, link = link(item), item = item, quantity = 1, at = time(),
      raid = "raid00001", boss = boss }
    for k, v in pairs(extra or {}) do h[k] = v end
    O.Ask(h)
    return h
  end

  local function marked(q)
    for _, c in ipairs(q.choices) do
      if c.marked then return c.method end
    end
  end

  it("is nil with no question on screen", function()
    assert.is_nil(O.Question())
  end)

  it("gives the title, lead, choices, reserve line, boss, roll, hint and buttons for a hard reserve", function()
    ask(1, "Ashla Brightwater", "boss-lucif")
    local q = O.Question()
    assert.are.equal("How was it won?", q.title)
    assert.are.equal("You gave " .. link(1) .. " to " .. ns.Window.ClassColour("Ashla Brightwater")
      .. "Ashla Brightwater|r from the game's loot menu.", q.lead)
    -- design B's order and words.
    local methods, labels = {}, {}
    for i, c in ipairs(q.choices) do methods[i], labels[i] = c.method, c.label end
    assert.are.same({ "HR", "SR", "OPEN_ROLL", "LOOT_COUNCIL", "DISENCHANT_BANK" }, methods)
    assert.are.same({ "Hard reserve", "Soft reserve", "Open roll", "Loot council", "Disenchant/bank" }, labels)
    assert.are.equal("Hard reserve: Ashla Brightwater reserved it.", q.reserve)
    assert.are.equal("HR", marked(q))
    assert.are.equal("", q.roll)
    assert.is_false(q.rollLive)
    assert.are.equal("For an open roll", q.rollHint)
    assert.is_false(q.askBoss)
    assert.are.same({ id = "boss-lucif", name = "Lucifron", label = "Lucifron" }, q.boss)
    assert.are.equal(2, #q.menu.menu)
    assert.is_true(q.menu.menu[1].selected)
    assert.are.equal("Lucifron", q.menu.menu[1].words)
    assert.are.equal("Recording it posts the award line in raid chat.", q.hint)
    assert.are.same({ label = "Record and announce", enabled = true }, q.record)
    assert.are.same({ label = "Later", enabled = true }, q.later)
  end)

  it("marks Soft reserve for a soft reserve holder", function()
    ask(2, "Doran Vale", "boss-lucif")
    local q = O.Question()
    assert.are.equal("SR", marked(q))
    assert.are.equal("Soft reserve: Doran Vale reserved it.", q.reserve)
  end)

  it("says the winner reserved nothing, and makes the roll box live only for an open roll", function()
    ask(3, "Bram Ironvein", "boss-lucif")
    local q = O.Question()
    assert.are.equal("No reserve: Bram Ironvein didn't reserve it.", q.reserve)
    assert.is_true(q.rollLive)
    assert.is_nil(q.rollHint)
    O.Choose("LOOT_COUNCIL")
    assert.is_false(O.Question().rollLive)
    assert.are.equal("For an open roll", O.Question().rollHint)
  end)

  it("marks each choice the officer makes, and only one", function()
    ask(1, "Ashla Brightwater", "boss-lucif")
    for _, method in ipairs({ "SR", "OPEN_ROLL", "DISENCHANT_BANK", "LOOT_COUNCIL", "HR" }) do
      O.Choose(method)
      local q, count = O.Question(), 0
      for _, c in ipairs(q.choices) do
        if c.marked then count = count + 1 end
      end
      assert.are.equal(method, marked(q))
      assert.are.equal(1, count)
      assert.are.equal(method ~= "OPEN_ROLL", q.record.enabled)
    end
  end)

  it("opens on Open roll with Record disabled and the reason, for a winner with no reserve", function()
    ask(3, "Bram Ironvein", "boss-lucif")
    local q = O.Question()
    assert.are.equal("OPEN_ROLL", marked(q))
    assert.is_false(q.record.enabled)
    assert.are.equal("Type the roll, 1 to 100", q.record.reason)
  end)

  it("enables Record for an open roll only with a whole number from 1 to 100", function()
    ask(3, "Bram Ironvein", "boss-lucif")
    local shown = O.Shown()
    for _, text in ipairs({ "", "0", "101", "1.5", "abc", " ", "-5" }) do
      shown.roll = text
      assert.is_false(O.Question().record.enabled, "enabled for '" .. text .. "'")
    end
    for _, text in ipairs({ "1", "100", "42" }) do
      shown.roll = text
      local q = O.Question()
      assert.is_true(q.record.enabled, "disabled for '" .. text .. "'")
      assert.is_nil(q.record.reason)
      assert.are.equal(text, q.roll)
    end
    -- Another choice needs no roll.
    shown.roll = ""
    O.Choose("DISENCHANT_BANK")
    assert.is_true(O.Question().record.enabled)
  end)

  it("asks for the boss when the hand-out has none: a list, and Record waits for a pick", function()
    ask(1, "Ashla Brightwater", nil)
    local q = O.Question()
    assert.is_true(q.askBoss)
    assert.are.same({ id = nil, name = nil, label = "Choose" }, q.boss)
    assert.is_false(q.record.enabled)
    assert.are.equal("Choose the boss", q.record.reason)
    assert.are.equal(ns.Popup.BossMenu(nil, "raid00001").title, q.menu.title)
    assert.are.equal(2, #q.menu.menu)
    assert.is_false(q.menu.menu[1].selected)
    assert.are.equal("Lucifron", q.menu.menu[1].words)
    O.PickBoss("boss-magma")
    q = O.Question()
    assert.are.same({ id = "boss-magma", name = "Magmadar", label = "Magmadar" }, q.boss)
    assert.is_true(q.record.enabled)
    assert.is_true(q.menu.menu[2].selected)
    assert.is_false(q.menu.menu[1].selected)
    assert.are.equal("Magmadar", q.menu.menu[2].words)
  end)

  it("lets the officer change a boss the loot window gave, and Later keeps the change", function()
    local h = ask(1, "Ashla Brightwater", "boss-lucif")
    O.PickBoss("boss-magma")
    assert.are.equal("Magmadar", O.Question().boss.label)
    O.Later()
    assert.are.same({ "boss-lucif", "boss-magma" }, { h.boss, h.picked })
    O.Ask(h)
    assert.are.equal("Magmadar", O.Question().boss.label)
  end)

  it("shows the Test drop as the boss of a practice hand-out, with no list, and no boss with no raid", function()
    wow.slash("/bf practice")
    O.Ask({ winner = "Ashla Brightwater", link = link(1), item = 1, quantity = 1, at = time(), boss = "testdrop",
      practice = true, kind = "SR", user = "practice-ashla" })
    local q = O.Question()
    assert.are.same({ id = "testdrop", name = "Test drop", label = "Test drop" }, q.boss)
    assert.is_nil(q.menu)
    O.Later()
    O.Ask({ winner = "Bram Ironvein", link = link(3), item = 3, quantity = 1, at = time() })
    q = O.Question()
    assert.is_nil(q.boss)
    assert.is_nil(q.menu)
  end)

  it("gives the roll reason before the boss reason when both are missing", function()
    ask(3, "Bram Ironvein", nil)
    assert.are.equal("Type the roll, 1 to 100", O.Question().record.reason)
    O.Shown().roll = "50"
    assert.are.equal("Choose the boss", O.Question().record.reason)
  end)

  it("names party chat in a party and raid chat in a raid", function()
    ask(1, "Ashla Brightwater", "boss-lucif")
    assert.are.equal("Recording it posts the award line in raid chat.", O.Question().hint)
    wow.state.groupIsRaid = false
    wow.fire("GROUP_ROSTER_UPDATE")
    assert.are.equal("Recording it posts the award line in party chat.", O.Question().hint)
  end)

  it("leads with [Practice] for a practice hand-out", function()
    wow.slash("/bf practice")
    ask(1, "Ashla Brightwater", "testdrop",
      { raid = nil, practice = true, kind = "SR", user = "practice-ashla" })
    local q = O.Question()
    assert.are.equal("[Practice] You gave", q.lead:sub(1, 19))
    assert.are.equal("SR", marked(q))
  end)

  it("is nil while held through a boss fight, and back when it ends", function()
    ask(1, "Ashla Brightwater", "boss-lucif")
    wow.bossFight(true)
    assert.is_nil(O.Question())
    wow.bossFight(false)
    assert.is_not_nil(O.Question())
    wow.bossFight(true)
    ask(2, "Doran Vale", "boss-lucif")
    assert.is_nil(O.Question())
  end)

  it("moves to the next question once one is answered with Later", function()
    ask(1, "Ashla Brightwater", "boss-lucif")
    ask(2, "Doran Vale", "boss-lucif")
    assert.are.equal("HR", marked(O.Question()))
    O.Later()
    assert.are.equal("SR", marked(O.Question()))
  end)
end)
