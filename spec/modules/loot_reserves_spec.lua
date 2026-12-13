-- The Reserves sub-tab (#247), as design B's `reserves` state draws it (design/213-loot, revision 1):
-- the selected raid's reserves by player, won items marked, with a player filter.
local wow = require("spec.support.wow")

local ME, CORWIN, BRANNOC = "Ashla Brightwater", "Corwin Ashdown", "Brannoc Hale"
local MAELIS, SEFA = "Maelis Thornbury", "Sefa Oakhollow"

local function holder(char, kind, trial)
  return { user = (char:lower():gsub("%s", "")), char = char, kind = kind, trial = trial or false }
end

describe("the Reserves sub-tab", function()
  local ns

  local function tree(fields)
    local t = {
      formatVersion = 1, raid = "raid00001", code = "SHY001", env = "staging", name = "Hyjal Summit",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.1.0", url = "https://example.invalid/addon" },
      officers = { ME, CORWIN },
      bosses = { { id = "b_anetheron", name = "Anetheron", trash = false, items = { 1, 2, 3, 4 } } },
      reserves = {
        [1] = { holder(CORWIN, "SR") },
        [2] = { holder(MAELIS, "HR"), holder(BRANNOC, "SR") },
        [3] = { holder(SEFA, "SR") },
        [4] = { holder(SEFA, "SR") },
      },
      awards = {},
    }
    for k, v in pairs(fields or {}) do t[k] = v end
    return t
  end

  local function load(fields)
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(fields), "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid("raid00001"))
  end

  before_each(function()
    ns = wow.start()
    wow.state.player = ME
    wow.state.group = { ME, CORWIN, MAELIS, BRANNOC, SEFA }
    wow.state.groupIsRaid = true
    wow.state.lootMethod = { "master", 0, 0 }
  end)

  local function open()
    if not ns.Window.frame or not ns.Window.frame:IsShown() then ns.Window.Toggle() end
    ns.Loot.SelectTab("reserves")
    wow.advance(1)
    return ns.Window.sections.loot
  end

  local function rows()
    local list = {}
    for _, piece in ipairs(ns.Loot.drawn.pool) do
      if piece:IsShown() and piece.model then list[#list + 1] = piece end
    end
    return list
  end

  -- What a row's column shows: its chips' pills and words.
  local function chips(row, key)
    local list = {}
    for _, chip in ipairs(row.chips[key]) do
      if chip.pill:IsShown() then list[#list + 1] = chip.pill.text.text .. " " .. chip.text:GetText() end
    end
    return list
  end

  it("says no raid is chosen yet with none chosen", function()
    local section = open()
    assert.same({ empty = "no-raid" }, ns.Loot.ReservesView())
    assert.is_true(section.empty:IsShown())
    assert.is_false(ns.Loot.drawn.list:IsShown())
    assert.is_false(ns.Loot.drawn.filter:IsShown())
    assert.equal("No raid chosen yet", section.empty.title:GetText())
  end)

  it("says nobody has reserved in a raid with no reserves", function()
    load({ reserves = {} })
    local section = open()
    assert.same({ empty = "no-reserves", raid = "Hyjal Summit" }, ns.Loot.ReservesView())
    assert.is_true(section.empty:IsShown())
    assert.equal("No reserves in this raid", section.empty.title:GetText())
    assert.is_truthy(section.empty.sentence:GetText():find("Nobody has reserved an item for Hyjal Summit.", 1,
      true))
  end)

  describe("with reserves", function()
    before_each(function()
      -- The group is the four who reserve; the ones who don't are tested apart.
      wow.state.group = { CORWIN, MAELIS, BRANNOC, SEFA }
      load()
    end)

    it("reads the raid's reserves from the site and when the add-on read them", function()
      open()
      local view = ns.Loot.ReservesView()
      assert.equal("Hyjal Summit", view.raid)
      assert.equal(date("%H:%M", time()), view.at)
      assert.equal("Hyjal Summit's reserves from the site, read at " .. view.at .. ". Won items are marked.",
        ns.Loot.drawn.hint:GetText())
      assert.is_true(ns.Loot.drawn.hint:IsShown())
      assert.is_true(ns.Loot.drawn.filter:IsShown())
      assert.equal("All players", ns.Loot.drawn.filter.text:GetText())
    end)

    it("lists each player once, by name, with their hard and soft reserves and None for neither", function()
      open()
      local list = rows()
      assert.equal(4, #list)
      local by = {}
      for _, row in ipairs(list) do by[row.model.char] = row end
      assert.same({ BRANNOC, CORWIN, MAELIS, SEFA }, ns.Loot.ReservesView().names)
      assert.same({ "HR Item 2" }, chips(by[MAELIS], "hr"))
      assert.same({}, chips(by[MAELIS], "sr"))
      assert.is_false(by[MAELIS].none.hr:IsShown())
      assert.is_true(by[MAELIS].none.sr:IsShown())
      assert.equal("None", by[MAELIS].none.sr:GetText())
      assert.same({ "SR Item 1" }, chips(by[CORWIN], "sr"))
      assert.is_true(by[CORWIN].none.hr:IsShown())
      assert.same({ "SR Item 3", "SR Item 4" }, chips(by[SEFA], "sr"))
      assert.equal(ns.Window.ClassColour(SEFA), ns.Loot.ReservesView().rows[4].colour)
    end)

    it("marks a won item and counts the player's wins tonight", function()
      load({ awards = {
        { key = "a1", item = 2, user = "maelisthornbury", char = MAELIS, method = "HR", at = 1791999000,
          boss = "b_anetheron", voided = false },
        { key = "a2", item = 3, user = "sefaoakhollow", char = SEFA, method = "SR", at = 1791999100,
          boss = "b_anetheron", voided = false },
      } })
      open()
      local by = {}
      for _, row in ipairs(rows()) do by[row.model.char] = row end
      assert.same({ "HR Item 2 (won)" }, chips(by[MAELIS], "hr"))
      assert.same({ "SR Item 3 (won)", "SR Item 4" }, chips(by[SEFA], "sr"))
      assert.equal("1", by[MAELIS].won:GetText())
      assert.equal("1", by[SEFA].won:GetText())
      assert.equal("0", by[CORWIN].won:GetText())
      -- A won item is greyed.
      local text = by[MAELIS].chips.hr[1].text
      assert.same({ ns.Kit.Color("fg-3") }, { unpack(text.textColor, 1, 3) })
    end)

    it("counts an award once when the snapshot and the raid's own records both hold it, and not once voided",
      function()
        local award = { key = "a1", item = 2, user = "maelisthornbury", char = MAELIS, method = "HR",
          at = 1791999000, boss = "b_anetheron", voided = false }
        load({ awards = { award } })
        ns.db.awards = { raid00001 = { { key = "a1", item = 2, user = "maelisthornbury", char = MAELIS,
          method = "HR", at = 1791999000, boss = "b_anetheron", voided = false } } }
        open()
        assert.equal(1, ns.Loot.ReservesView().rows[3].won)
        ns.db.awards.raid00001[1].voided = true
        assert.equal(0, ns.Loot.ReservesView().rows[3].won)
        -- A second, different award still counts.
        ns.db.awards.raid00001[2] = { key = "a2", item = 3, user = "maelisthornbury", char = MAELIS,
          method = "SR", at = 1791999200, boss = "b_anetheron", voided = false }
        assert.equal(1, ns.Loot.ReservesView().rows[3].won)
      end)

    it("counts no win when the snapshot's copy of an award is voided, whatever the records hold", function()
      load({ awards = { { key = "a1", item = 2, user = "maelisthornbury", char = MAELIS, method = "HR",
        at = 1791999000, boss = "b_anetheron", voided = true } } })
      ns.db.awards = { raid00001 = { { key = "a1", item = 2, user = "maelisthornbury", char = MAELIS,
        method = "HR", at = 1791999000, boss = "b_anetheron", voided = false } } }
      open()
      assert.equal(0, ns.Loot.ReservesView().rows[3].won)
    end)

    it("shows a cut row whole when hovered, and nothing for a row that fits", function()
      local many = { bosses = { { id = "b", name = "B", trash = false, items = { 1, 2, 3, 4, 5, 6 } } },
        reserves = {} }
      for item = 1, 6 do many.reserves[item] = { holder(CORWIN, "SR") } end
      many.reserves[7] = { holder(MAELIS, "HR") }
      load(many)
      open()
      local by = {}
      for _, row in ipairs(rows()) do by[row.model.char] = row end
      by[MAELIS].scripts.OnEnter(by[MAELIS])
      assert.is_nil(ns.Kit.sharedTooltip)
      by[CORWIN].scripts.OnEnter(by[CORWIN])
      local lines = {}
      for _, text in ipairs(ns.Kit.sharedTooltip.lines) do
        if text:IsShown() then lines[#lines + 1] = text.text end
      end
      assert.same({ CORWIN, "SR Item 1", "SR Item 2", "SR Item 3", "SR Item 4", "SR Item 5", "SR Item 6" },
        lines)
      by[CORWIN].scripts.OnLeave(by[CORWIN])
      assert.is_false(ns.Kit.sharedTooltip:IsShown())
    end)

    it("lists a group member with no reserves, selectable, with None twice and their wins", function()
      load({ awards = { { key = "a9", item = 9, user = "ivomarchbank", char = "Ivo Marchbank",
        method = "OPEN_ROLL", at = 1791999000, boss = "b_anetheron", voided = false } } })
      wow.state.group = { ME, CORWIN, MAELIS, BRANNOC, SEFA, "Ivo Marchbank" }
      open()
      local view = ns.Loot.ReservesView()
      assert.same({ ME, BRANNOC, CORWIN, "Ivo Marchbank", MAELIS, SEFA }, view.names)
      local ivo
      for _, row in ipairs(rows()) do
        if row.model.char == "Ivo Marchbank" then ivo = row end
      end
      assert.is_not_nil(ivo)
      assert.same({}, chips(ivo, "hr"))
      assert.same({}, chips(ivo, "sr"))
      assert.is_true(ivo.none.hr:IsShown() and ivo.none.sr:IsShown())
      assert.equal("1", ivo.won:GetText())
      ns.Loot.SetReserveFilter("Ivo Marchbank")
      wow.advance(1)
      assert.equal(1, #rows())
    end)

    it("marks a trial reserve", function()
      load({ reserves = { [1] = { holder(CORWIN, "SR", true) } } })
      open()
      for _, row in ipairs(rows()) do
        if row.model.char == CORWIN then assert.same({ "SR Item 1 (trial)" }, chips(row, "sr")) end
      end
    end)

    it("cuts to one player with the filter, and back to all", function()
      open()
      local picker = ns.Loot.drawn.filter
      assert.is_not_nil(picker.menu)
      ns.Loot.SetReserveFilter(SEFA)
      wow.advance(1)
      assert.equal(1, #rows())
      assert.equal(SEFA, rows()[1].model.char)
      assert.equal(SEFA, picker.text:GetText())
      assert.equal(SEFA, ns.Loot.ReservesView().filter)
      ns.Loot.SetReserveFilter(nil)
      wow.advance(1)
      assert.equal(4, #rows())
      assert.equal("All players", picker.text:GetText())
    end)

    it("takes a choice from the filter's menu", function()
      open()
      local picker = ns.Loot.drawn.filter
      picker.scripts.OnClick(picker)
      assert.is_true(picker.menu:IsShown())
      -- All players, then each player by name: the third is Corwin Ashdown.
      local choose = picker.menu.rows[3]
      wow.click(function() choose.scripts.OnClick(choose) end)
      wow.advance(1)
      assert.equal(1, #rows())
    end)

    it("drops a filter whose player has left the group and has no reserves now", function()
      open()
      ns.Loot.SetReserveFilter(SEFA)
      wow.state.group = { CORWIN, MAELIS, BRANNOC }
      load({ reserves = { [1] = { holder(CORWIN, "SR") } } })
      wow.advance(1)
      assert.is_nil(ns.Loot.ReservesView().filter)
      assert.equal(3, #rows())
    end)

    it("cuts a long soft reserve list with … at the column's edge", function()
      local many = { bosses = { { id = "b", name = "B", trash = false, items = { 1, 2, 3, 4, 5, 6 } } },
        reserves = {} }
      for item = 1, 6 do many.reserves[item] = { holder(CORWIN, "SR") } end
      load(many)
      open()
      local row
      for _, r in ipairs(rows()) do
        if r.model.char == CORWIN then row = r end
      end
      local shown = #chips(row, "sr")
      assert.is_true(shown < 6)
      assert.is_true(row.more.sr:IsShown() or row.chips.sr[shown].text.cut)
    end)
  end)
end)
