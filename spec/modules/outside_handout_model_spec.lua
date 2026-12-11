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

  it("gives the lead, the choices, the hint and the buttons for a hard reserve", function()
    ask(1, "Ashla Brightwater", "boss-lucif")
    local q = O.Question()
    assert.are.equal("You gave " .. link(1) .. " to |cffffffffAshla Brightwater|r from the game's loot menu."
      .. " How was it won?", q.lead)
    assert.are.same({ "HR", "SR", "OPEN_ROLL", "DISENCHANT_BANK", "LOOT_COUNCIL" },
      { q.choices[1].method, q.choices[2].method, q.choices[3].method, q.choices[4].method,
        q.choices[5].method })
    assert.are.equal("Hard reserve |cff808080(they hard-reserved it)|r", q.choices[1].label)
    assert.are.equal("Soft reserve", q.choices[2].label)
    assert.are.equal("HR", marked(q))
    assert.is_true(q.rollBox)
    assert.are.equal("", q.roll)
    assert.is_false(q.askBoss)
    assert.is_nil(q.boss)
    assert.is_nil(q.menu)
    assert.are.equal("Recording it posts the award line in raid chat.", q.hint)
    assert.are.same({ label = "Record and announce", enabled = true }, q.record)
    assert.are.same({ label = "Later", enabled = true }, q.later)
  end)

  it("marks Soft reserve for a soft reserve holder", function()
    ask(2, "Doran Vale", "boss-lucif")
    local q = O.Question()
    assert.are.equal("SR", marked(q))
    assert.are.equal("Soft reserve |cff808080(they soft-reserved it)|r", q.choices[2].label)
    assert.are.equal("Hard reserve", q.choices[1].label)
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
    assert.are.equal("   Lucifron", q.menu.menu[1].text)
    O.PickBoss("boss-magma")
    q = O.Question()
    assert.are.same({ id = "boss-magma", name = "Magmadar", label = "Magmadar" }, q.boss)
    assert.is_true(q.record.enabled)
    assert.is_true(q.menu.menu[2].selected)
    assert.is_false(q.menu.menu[1].selected)
    assert.are.equal("> Magmadar", q.menu.menu[2].text)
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
