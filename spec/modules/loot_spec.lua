-- The Loot section's sub-tabs and Drops list (#229), as design B draws them (design/213-loot,
-- revision 1): which copies are listed, each copy's answer from the rules, and the list's states.
local wow = require("spec.support.wow")

local ME, CORWIN, BRANNOC = "Ashla Brightwater", "Corwin Ashdown", "Brannoc Hale"
local MAELIS, SEFA, TESSALY = "Maelis Thornbury", "Sefa Oakhollow", "Tessaly Quill"
local DORAN = "Doran Fairweather"
local WARN = "|cffE9B872"

local function link(id, name)
  return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or ("Item " .. id)) .. "]|h|r"
end

local function holder(char, kind)
  return { user = (char:lower():gsub("%s", "")), char = char, kind = kind, trial = false }
end

local function strip(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- The game runs a frame's OnShow hooks after its script; the stand-in runs only the script (as in
-- window_spec).
local methods, show, hide
local function withHooks(original, script)
  return function(self)
    local was = self.shown
    original(self)
    if was == self.shown then return end
    for _, hook in ipairs((self.hooks or {})[script] or {}) do hook(self) end
  end
end

describe("the loot list", function()
  local ns

  local function tree(fields)
    local t = {
      formatVersion = 1, raid = "raid00001", code = "SHY001", env = "staging", name = "Hyjal Summit",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.1.0", url = "https://example.invalid/addon" },
      officers = { ME, CORWIN },
      bosses = {
        { id = "b_anetheron", name = "Anetheron", trash = false, items = { 1, 2, 3, 4, 5, 6, 7 } },
        { id = "b_kazrogal", name = "Kaz'rogal", trash = false, items = { 8 } },
      },
      reserves = {
        [1] = { holder(CORWIN, "SR") },
        [2] = { holder(MAELIS, "HR"), holder(BRANNOC, "SR") },
        [3] = { holder("Wilhelminaar Thistlewoode", "HR"), holder("Ivo Marchbank", "HR") },
        [4] = { holder(SEFA, "SR"), holder(TESSALY, "SR"), holder(DORAN, "SR") },
        [5] = { holder(ME, "HR") },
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
    methods = getmetatable(UIParent).__index
    show, hide = methods.Show, methods.Hide
    methods.Show, methods.Hide = withHooks(show, "OnShow"), withHooks(hide, "OnHide")
    wow.state.player = ME
    wow.state.group = { ME, CORWIN, MAELIS, BRANNOC, SEFA, TESSALY, DORAN, "Wilhelminaar Thistlewoode",
      "Ivo Marchbank" }
    wow.state.groupIsRaid = true
    wow.state.lootMethod = { "master", 0, 0 }
  end)
  after_each(function()
    methods.Show, methods.Hide = show, hide
  end)

  local slots = 0
  -- A copy the loot master holds: recorded, taken, then found in the bags.
  local function hold(item, corpse, index, trade)
    local id = assert(ns.Drops.Record({ item = item, link = link(item), corpse = corpse or "c1",
      index = index or 1 }))
    assert(ns.Drops.Take(id))
    slots = slots + 1
    wow.setBag(0, slots, { id = item, link = link(item), guid = "g" .. slots, trade = trade })
    wow.advance(1)
    assert.equal("held", ns.Drops.Get(id).state)
    return id
  end

  local function corpse(items)
    for _, it in ipairs(items) do
      it.link = it.link or link(it.id)
      it.quality = it.quality or 4
      it.sourceGuid = it.sourceGuid or "c9"
      it.candidates = it.candidates or wow.state.group
    end
    wow.openLoot(items)
  end

  local function answers()
    local list = {}
    for i, row in ipairs(ns.Loot.Rows()) do list[i] = ns.Loot.Answer(row) end
    return list
  end

  local function open()
    if not ns.Window.frame or not ns.Window.frame:IsShown() then ns.Window.Toggle() end
    wow.advance(1)
    return ns.Window.sections.loot
  end

  local function drawn()
    local list = {}
    for _, row in ipairs(ns.Loot.drawn.rows) do
      if row:IsShown() then list[#list + 1] = row end
    end
    return list
  end

  before_each(function() slots = 0 end)

  describe("each copy's answer", function()
    before_each(function() load() end)

    it("says each kind in design B's words, oldest drop first", function()
      for _, item in ipairs({ 1, 2, 3, 4, 5, 6 }) do hold(item) end
      assert.same({
        "Soft reserve: " .. CORWIN .. ". Award?",
        "Hard reserve: " .. MAELIS .. ". Award?",
        "Hard reserve roll-off: Wilhelminaar Thistlewoode and Ivo Marchbank.",
        "Soft reserve roll-off: " .. SEFA .. ", " .. TESSALY .. " and " .. DORAN .. ".",
        "Hard reserve: " .. ME .. ". Award?",
        "Nobody reserved it. Open roll?",
      }, answers())
      local rows = ns.Loot.Rows()
      assert.same({ "sr", "hr", "hrroll", "srroll", "hr", "open" },
        { rows[1].kind, rows[2].kind, rows[3].kind, rows[4].kind, rows[5].kind, rows[6].kind })
    end)

    it("names winners in their class colours", function()
      local roster = _G.GetRaidRosterInfo
      _G.GetRaidRosterInfo = function(i)
        local name, rank, group, level = roster(i)
        return name, rank, group, level, "", name == CORWIN and "WARRIOR" or "PRIEST"
      end
      hold(1)
      local parts = ns.Loot.AnswerParts(ns.Loot.Rows()[1])
      assert.same({ CORWIN, "|cffc79c6e" }, parts[2])
      _G.GetRaidRosterInfo = roster
    end)

    it("names the first two of more than three soft reserve holders, then how many more", function()
      local seven = {}
      for i = 1, 7 do seven[i] = holder("Holder " .. string.char(64 + i) .. "son", "SR") end
      ns.Raids.Load(assert(ns.Snapshot.Validate(tree({ reserves = { [4] = seven } }), "0.1.0")), "pasted")
      for i = 1, 7 do wow.state.group[#wow.state.group + 1] = seven[i].char end
      hold(4)
      assert.same({ "Soft reserve roll-off: Holder Ason and Holder Bson and 5 more." }, answers())
    end)

    it("gives a later copy of a single holder's item to the next holder, numbering the copies", function()
      hold(2, "c1", 1)
      hold(2, "c1", 2)
      local rows = ns.Loot.Rows()
      assert.same({ "Copy 1 of 2", "Copy 2 of 2" }, { rows[1].copy, rows[2].copy })
      assert.same({ "Hard reserve: " .. MAELIS .. ". Award?", "Soft reserve: " .. BRANNOC .. ". Award?" },
        answers())
    end)

    it("gives the same answers as the pop-up for the same drops at the corpse", function()
      corpse({ { id = 1 }, { id = 2 }, { id = 2 }, { id = 3 }, { id = 4 }, { id = 6 } })
      local model = assert(ns.Popup.Build())
      local rows = ns.Loot.Rows()
      assert.equal(#model.rows, #rows)
      local modes = { hr = "hr", sr = "sr", hrroll = "hr", srroll = "sr", open = "open" }
      for i, row in ipairs(rows) do
        local popup = model.rows[i]
        assert.equal(popup.mode, modes[row.kind])
        assert.same(popup.contenders, row.names)
        assert.equal(popup.copy, row.copy)
        assert.equal(popup.action == "give", row.kind == "hr" or row.kind == "sr")
      end
    end)

    it("counts an award already made, as the pop-up does", function()
      ns.Raids.Load(assert(ns.Snapshot.Validate(tree({ awards = {
        { key = "a1", item = 2, user = "maelisthornbury", char = MAELIS, method = "HR", at = 1791999000,
          boss = "b_anetheron", voided = false },
      } }), "0.1.0")), "pasted")
      hold(2)
      assert.same({ "Soft reserve: " .. BRANNOC .. ". Award?" }, answers())
    end)
  end)

  describe("which copies are listed", function()
    before_each(function() load() end)

    it("lists held copies, and not those awarded, delivered or still on the corpse unseen", function()
      local a = hold(1)
      local b = hold(2)
      hold(4)
      assert(ns.Drops.Award(a, "k1", CORWIN))
      assert.equal(2, #ns.Loot.Rows())
      assert(ns.Drops.Deliver(a))
      assert.same({ b }, { ns.Loot.Rows()[1].drop })
    end)

    it("lists a copy being taken, before the bags show it", function()
      local id = assert(ns.Drops.Record({ item = 1, link = link(1), corpse = "c1", index = 1 }))
      assert.same({}, ns.Loot.Rows())
      assert(ns.Drops.Take(id))
      assert.same({ id }, { ns.Loot.Rows()[1].drop })
    end)

    it("adds the corpse's copies, after the held, while the loot window is open with master loot", function()
      hold(5)
      corpse({ { id = 1 }, { id = 6 }, { id = 8, quality = 1 } })
      local rows = ns.Loot.Rows()
      assert.same({ 5, 1, 6 }, { rows[1].item, rows[2].item, rows[3].item })
      assert.same({ nil, 1, 2 }, { rows[1].slot, rows[2].slot, rows[3].slot })
      wow.closeLoot()
      assert.equal(1, #ns.Loot.Rows())
    end)

    it("lists only held copies with master loot off", function()
      hold(5)
      wow.state.lootMethod = { "group", 0, 0 }
      corpse({ { id = 1 } })
      assert.same({ 5 }, { ns.Loot.Rows()[1].item })
      assert.equal(1, #ns.Loot.Rows())
    end)

    it("leaves out the corpse's copies a Take all failed to take", function()
      corpse({ { id = 1 }, { id = 4 }, { id = 6 } })
      local run = assert(ns.TakeAll.Run())
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.uiError(_G.ERR_INV_FULL)
      wow.uiError(_G.ERR_INV_FULL)
      assert.is_true(run.done)
      -- The window still holds the two it couldn't take; the list has only the one taken.
      wow.state.loot = { wow.state.loot[2], wow.state.loot[3] }
      local rows = ns.Loot.Rows()
      assert.same({ 1 }, { rows[1].item })
      assert.equal(1, #rows)
    end)

    it("lists no corpse copies on a run that isn't a guild run", function()
      ns.Selection.ChooseOff()
      corpse({ { id = 1 } })
      assert.same({}, ns.Loot.Rows())
    end)
  end)

  describe("drawn", function()
    it("shows the sub-tabs with Drops' count over the rows", function()
      load()
      for _, item in ipairs({ 1, 2, 4, 6 }) do hold(item) end
      local section = open()
      local loot = ns.Loot.drawn
      assert.is_true(loot.tabs:IsShown())
      local words = {}
      for i, segment in ipairs(loot.tabs.segments) do words[i] = segment.label:GetText() end
      assert.same({ "Drops", "To trade", "Awards", "Reserves" }, words)
      assert.equal("4", loot.tabs.segments[1].count:GetText())
      assert.is_true(loot.tabs.segments[1].count:IsShown())
      assert.same({ "0", true }, { loot.tabs.segments[2].count:GetText(),
        loot.tabs.segments[2].count:IsShown() })
      assert.is_false(loot.tabs.segments[3].count:IsShown())
      assert.equal("Drops", loot.tabs.selected)
      assert.is_false(section.empty:IsShown())
      assert.is_true(loot.list:IsShown())
      local rows = drawn()
      assert.equal(4, #rows)
      assert.equal("Item 1", strip(rows[1].name:GetText()))
      -- Its link's colour while the game doesn't know the item, then its quality colour (epic).
      assert.equal("|cffa335eeItem 1|r", rows[1].name:GetText())
      wow.state.items[1] = { name = "Dreadlord's Seal", link = link(1, "Dreadlord's Seal") }
      ns.Window.Refresh()
      wow.advance(1)
      assert.equal("|cffb866f5Dreadlord's Seal|r", drawn()[1].name:GetText())
      assert.equal("Soft reserve: " .. CORWIN .. ". Award?", strip(rows[1].answer:GetText()))
      assert.same({ false, true, false },
        { rows[1].hr:IsShown(), rows[1].sr:IsShown(), rows[1].tag:IsShown() })
      assert.same({ true, false }, { rows[2].hr:IsShown(), rows[2].sr:IsShown() })
      assert.same({ false, false }, { rows[4].hr:IsShown(), rows[4].sr:IsShown() })
      assert.same({ false, false, false, false },
        { rows[1].bar:IsShown(), rows[1].group:IsShown(), rows[1].which:IsShown(), rows[1].pick:IsShown() })
      -- Rows 54 apart, a line between them; the list sits 14 under the sub-tabs.
      assert.same({ 0, -54, -108 }, { rows[1].points[1].y, rows[2].points[1].y, rows[3].points[1].y })
      assert.same({ false, true }, { rows[1].line:IsShown(), rows[2].line:IsShown() })
      assert.same({ loot.body, -42 }, { loot.list.points[1].relativeTo, loot.list.points[1].y })
      assert.equal(4 * 54 + 2, loot.list:GetHeight())
      assert.equal(16, rows[1].name.font.size)
    end)

    it("shows the empty state under the sub-tabs, Drops 0, with no drops", function()
      load()
      local section = open()
      assert.is_true(section.empty:IsShown())
      assert.is_false(ns.Loot.drawn.list:IsShown())
      assert.equal("No loot yet tonight", section.empty.title:GetText())
      assert.equal(ns.Window.EMPTY.loot[2], section.empty.sentence:GetText())
      assert.equal("0", ns.Loot.drawn.tabs.segments[1].count:GetText())
    end)

    it("shows Awards and Reserves as empty until their builds", function()
      load()
      hold(1)
      local section = open()
      for _, key in ipairs({ "awards", "reserves" }) do
        local segment = ns.Loot.drawn.tabs.segments[({ awards = 3, reserves = 4 })[key]]
        wow.click(function() segment.scripts.OnClick(segment) end)
        assert.equal(key, ns.Loot.Tab())
        assert.is_true(section.empty:IsShown())
        assert.is_false(ns.Loot.drawn.list:IsShown())
        assert.equal(ns.Loot.EMPTY[key][1], section.empty.title:GetText())
        assert.equal(ns.Loot.EMPTY[key][2], section.empty.sentence:GetText())
        assert.equal("1", ns.Loot.drawn.tabs.segments[1].count:GetText())
      end
      assert.is_false(ns.Loot.SelectTab("nonsense"))
      assert.is_true(ns.Loot.SelectTab("drops"))
      assert.is_true(ns.Loot.drawn.list:IsShown())
    end)

    it("redraws when a drop is recorded, awarded or delivered while the window is open", function()
      load()
      open()
      assert.equal(0, #drawn())
      local a = hold(1)
      assert.equal(1, #drawn())
      hold(2)
      assert.equal(2, #drawn())
      assert(ns.Drops.Award(a, "k1", CORWIN))
      assert.equal(1, #drawn())
      assert.equal("1", ns.Loot.drawn.tabs.segments[1].count:GetText())
      corpse({ { id = 4 } })
      assert.equal(2, #drawn())
      wow.closeLoot()
      assert.equal(1, #drawn())
    end)

    it("in a boss fight, shows design B's note over the list", function()
      load()
      hold(1)
      local section = open()
      wow.bossFight(true)
      wow.advance(1)
      assert.is_true(section.fight:IsShown())
      assert.equal(WARN .. "Boss fight.|r " .. ns.Loot.FIGHT[2], section.fight.text:GetText())
      assert.equal(1, #drawn())
      assert.same({ section.fight, -14 }, { section.body.points[1].relativeTo, section.body.points[1].y })
    end)
  end)

  describe("a copy the add-on can't tell apart (unresolved)", function()
    it("says so, with Which copy? and Pick the copy, whose inset picks the bag copy", function()
      load()
      wow.state.bagsUnread = true
      local pendant = link(2, "Rimeheart Pendant")
      local a = assert(ns.Drops.Record({ item = 2, link = pendant, corpse = "c1", index = 1 }))
      local b = assert(ns.Drops.Record({ item = 2, link = pendant, corpse = "c1", index = 2 }))
      assert(ns.Drops.Take(a))
      assert(ns.Drops.Take(b))
      wow.state.bagsUnread = false
      wow.state.bags[0][4] = { id = 2, link = link(2, "Rimeheart Pendant"), guid = "gA" }
      wow.state.bags[2] = { size = 16, [12] = { id = 2, link = link(2, "Rimeheart Pendant"), guid = "gB" } }
      wow.fire("BAG_UPDATE", 0)
      wow.advance(1)
      assert.equal("unresolved", ns.Drops.Get(a).state)
      assert.same({ "The add-on can't tell the two copies apart. Pick one.",
        "The add-on can't tell the two copies apart. Pick one." }, answers())
      local section = open()
      assert.is_table(section)
      local rows = drawn()
      -- It keeps its reserve's pill (the item is Maelis's hard reserve) beside Which copy?.
      assert.same({ true, true, true, true, false },
        { rows[1].which:IsShown(), rows[1].bar:IsShown(), rows[1].pick:IsShown(), rows[1].hr:IsShown(),
          rows[1].inset:IsShown() })
      assert.equal("Pick the copy", rows[1].pick.label:GetText())
      assert.equal("Which copy?", rows[1].which.text:GetText())
      assert.same({ ns.Kit.Color("warn") }, { unpack(rows[1].bar.color, 1, 3) })
      wow.click(function() rows[1].pick.scripts.OnClick(rows[1].pick) end)
      wow.advance(1)
      local inset = rows[1].inset
      assert.is_true(inset:IsShown())
      assert.equal("Which Rimeheart Pendant is copy 1?", inset.title:GetText())
      assert.same({ "Bag 1, slot 4", "Bag 3, slot 12" },
        { inset.picks[1].label:GetText(), inset.picks[2].label:GetText() })
      assert.equal(("Bag 3, slot 12"):len() * 6 + 20, inset.picks[2]:GetWidth())
      assert.equal("Both are the same item; picking one tells the add-on which copy goes to whom.",
        inset.note:GetText())
      -- The row grows to hold its inset; the next row moves down.
      assert.is_true(rows[1]:GetHeight() > 54)
      assert.equal(-rows[1]:GetHeight(), rows[2].points[1].y)
      wow.click(function() inset.picks[2].scripts.OnClick(inset.picks[2]) end)
      assert.equal("held", ns.Drops.Get(a).state)
      assert.equal("gB", ns.Drops.Get(a).copy)
      -- The other drop is picked by hand too, from the copy left: never by elimination.
      assert.equal("unresolved", ns.Drops.Get(b).state)
      wow.advance(1)
      local second = drawn()[2]
      assert.is_true(second.which:IsShown())
      wow.click(function() second.pick.scripts.OnClick(second.pick) end)
      wow.advance(1)
      assert.equal(1, #second.inset.picks)
      assert.equal("Bag 1, slot 4", second.inset.picks[1].label:GetText())
      wow.click(function() second.inset.picks[1].scripts.OnClick(second.inset.picks[1]) end)
      assert.same({ "held", "gA" }, { ns.Drops.Get(b).state, ns.Drops.Get(b).copy })
      wow.advance(1)
      assert.same({ "Hard reserve: " .. MAELIS .. ". Award?", "Soft reserve: " .. BRANNOC .. ". Award?" },
        answers())
      assert.same({ false, false, false }, { drawn()[1].which:IsShown(), drawn()[2].which:IsShown(),
        drawn()[1].inset:IsShown() })
    end)

    it("leaves the others to pick when more than one copy is still unclaimed", function()
      load()
      wow.state.bagsUnread = true
      local ids = {}
      for i = 1, 3 do
        ids[i] = assert(ns.Drops.Record({ item = 6, link = link(6), corpse = "c1", index = i }))
        assert(ns.Drops.Take(ids[i]))
      end
      wow.state.bagsUnread = false
      for i = 1, 3 do wow.state.bags[0][i] = { id = 6, link = link(6), guid = "g" .. i } end
      wow.fire("BAG_UPDATE", 0)
      wow.advance(1)
      assert.equal("The add-on can't tell the 3 copies apart. Pick one.", answers()[1])
      assert.is_true(ns.Loot.Pick(ids[1], "g2"))
      assert.same({ "held", "unresolved", "unresolved" },
        { ns.Drops.Get(ids[1]).state, ns.Drops.Get(ids[2]).state, ns.Drops.Get(ids[3]).state })
      assert.is_false(ns.Loot.Pick(ids[2], "g2")) -- that copy is taken
    end)

    it("never pairs a leftover copy with another drop by itself", function()
      load()
      local old = hold(6)
      assert(ns.Drops.Award(old, "k1", CORWIN))
      wow.setBag(0, 1, nil) -- the old drop's copy leaves the bags
      wow.advance(1)
      assert.equal("unresolved", ns.Drops.Get(old).state)
      wow.state.bagsUnread = true
      local new = assert(ns.Drops.Record({ item = 6, link = link(6), corpse = "c2", index = 1 }))
      assert(ns.Drops.Take(new))
      wow.state.bagsUnread = false
      wow.state.bags[0][2] = { id = 6, link = link(6), guid = "mine" }
      wow.state.bags[0][3] = { id = 6, link = link(6), guid = "new" }
      wow.fire("BAG_UPDATE", 0)
      wow.advance(1)
      assert.equal("unresolved", ns.Drops.Get(new).state)
      assert.is_true(ns.Loot.Pick(new, "new"))
      assert.same({ "unresolved", "g1" }, { ns.Drops.Get(old).state, ns.Drops.Get(old).copy })
    end)
  end)

  describe("a copy whose group at the kill isn't fully known", function()
    it("carries the pill and the bar, and its inset explains the trade may be refused", function()
      load()
      local group = {}
      for i, name in ipairs(wow.state.group) do group[i] = name end
      group[#group + 1] = wow.secret
      group[#group + 1] = "Unknown"
      local full = wow.state.group
      wow.state.group = group
      wow.fire("ENCOUNTER_END", 1, "Anetheron", 0, 20, 1)
      wow.state.group = full
      wow.state.time = wow.state.time + 60
      local id = hold(1)
      local row = ns.Loot.Rows()[1]
      assert.same({ boss = "Anetheron", recorded = 9, size = 11 }, row.group)
      assert.equal(id, row.drop)
      open()
      local drawnRow = drawn()[1]
      assert.same({ true, true, true },
        { drawnRow.group:IsShown(), drawnRow.bar:IsShown(), drawnRow.sr:IsShown() })
      assert.equal("Group not fully known", drawnRow.group.text:GetText())
      assert.is_false(drawnRow.pick:IsShown())
      assert.is_false(drawnRow.inset:IsShown())
      wow.click(function() drawnRow.scripts.OnClick(drawnRow) end)
      wow.advance(1)
      local inset = drawnRow.inset
      assert.is_true(inset:IsShown())
      assert.equal("The group at Anetheron isn't fully known.", inset.title:GetText())
      assert.equal("The add-on recorded 9 of 11 players at the kill (2 were out of range). The game only lets"
        .. " you trade this to someone who was there. If the trade is refused, award it again to someone"
        .. " else.",
        inset.text:GetText())
      wow.click(function() drawnRow.scripts.OnClick(drawnRow) end)
      assert.is_false(inset:IsShown())
    end)
  end)

  describe("by role", function()
    it("for the loot master with no reserves loaded: the note, and every item an open roll", function()
      wow.state.player = "Masterlooter"
      wow.state.group = { "Masterlooter", CORWIN }
      corpse({ { id = 1 }, { id = 2 } })
      assert.same({ "Nobody reserved it. Open roll?", "Nobody reserved it. Open roll?" }, answers())
      open()
      local loot = ns.Loot.drawn
      assert.is_true(loot.noSnapshot:IsShown())
      assert.equal(ns.Loot.NO_SNAPSHOT, loot.noSnapshot.text:GetText())
      assert.equal("info", loot.noSnapshot.tone)
      assert.is_true(loot.tabs:IsShown())
      assert.equal(2, #drawn())
      assert.same({ false, false }, { drawn()[1].hr:IsShown(), drawn()[1].sr:IsShown() })
      -- The note first in Loot's body, the sub-tabs 14 under it.
      assert.same({ loot.body, 0 }, { loot.noSnapshot.points[1].relativeTo, loot.noSnapshot.points[1].y })
      assert.equal(-(loot.noSnapshot:GetHeight() + 14), loot.tabs.points[1].y)
    end)

    it("for a member who isn't the loot master: Window's empty state alone", function()
      wow.state.lootMethod = { "master", nil, 2 }
      corpse({ { id = 1 } })
      local section = open()
      assert.is_false(ns.Loot.drawn.tabs:IsShown())
      assert.is_false(ns.Loot.drawn.noSnapshot:IsShown())
      assert.is_true(section.empty:IsShown())
      assert.equal(ns.Window.EMPTY.lootMember[2], section.empty.sentence:GetText())
    end)

    it("for another officer: the read-only note naming the loot master", function()
      load()
      wow.state.lootMethod = { "master", nil, 2 }
      corpse({ { id = 1 } })
      open()
      local loot = ns.Loot.drawn
      assert.is_true(loot.viewer:IsShown())
      assert.equal(CORWIN .. " is the loot master; only they can award. The drops they hold show only on"
        .. " their add-on for now.", loot.viewer.text:GetText())
      assert.is_false(loot.notOfficer:IsShown())
      assert.equal(1, #drawn())
    end)

    it("for an officer when the loot master isn't one: the warn note and Nothing to show", function()
      load()
      wow.state.lootMethod = { "master", nil, 4 }
      corpse({ { id = 1 } })
      local section = open()
      local loot = ns.Loot.drawn
      assert.is_true(loot.notOfficer:IsShown())
      assert.is_false(loot.viewer:IsShown())
      assert.equal(WARN .. BRANNOC .. " is the loot master but isn't an officer.|r Their awards aren't"
        .. " recorded or sent to the site. Ask the raid leader to make an officer the loot master.",
        loot.notOfficer.text:GetText())
      assert.is_true(section.empty:IsShown())
      assert.equal("Nothing to show", section.empty.title:GetText())
      assert.equal(BRANNOC .. " isn't an officer, so their drops, awards and trades don't reach your add-on.",
        section.empty.sentence:GetText())
      assert.equal("0", loot.tabs.segments[1].count:GetText())
      assert.equal("Loot master: " .. BRANNOC .. " (not an officer)", strip(section.master:GetText()))
    end)
  end)

  describe("Award and Disenchant/bank (#245)", function()
    local function ops()
      local list = {}
      for _, op in ipairs(ns.Records.Ops("raid00001")) do list[#list + 1] = op end
      return list
    end
    local function lines()
      local list = {}
      for _, m in ipairs(wow.sent) do list[#list + 1] = m.text end
      return list
    end
    -- How many times op went out to the other officers.
    local function sent(op)
      local n = 0
      for _, m in ipairs(wow.addonMessages) do
        local chunk = ns.Sync.ParseChunk(m.text)
        if chunk and chunk.piece == ns.OpText.Encode(op) then n = n + 1 end
      end
      return n
    end
    local function press(button)
      wow.click(function() button.scripts.OnClick(button) end)
      wow.advance(1)
    end
    local function words(row)
      local list = {}
      for _, key in ipairs({ "pick", "award", "db" }) do
        if row[key]:IsShown() then list[#list + 1] = row[key].label:GetText() end
      end
      if row.more:IsShown() then list[#list + 1] = "More" end
      return list
    end
    -- Item 1 drops from both bosses, so a copy of it has no boss.
    local BOTH = { bosses = {
      { id = "b_anetheron", name = "Anetheron", trash = false, items = { 1, 2, 3, 4, 5, 6, 7 } },
      { id = "b_kazrogal", name = "Kaz'rogal", trash = false, items = { 1, 8 } },
    } }

    it("shows Award on one winner, only Disenchant/bank and More on a roll-off, right-aligned 6 apart",
      function()
      load()
      for _, item in ipairs({ 1, 2, 3, 4, 6 }) do hold(item) end
      open()
      local rows = drawn()
      assert.same({ "Award", "Disenchant/bank", "More" }, words(rows[1]))
      assert.same({ "Award", "Disenchant/bank", "More" }, words(rows[2]))
      assert.same({ "Disenchant/bank", "More" }, words(rows[3]))
      assert.same({ "Disenchant/bank", "More" }, words(rows[4]))
      assert.same({ "Disenchant/bank", "More" }, words(rows[5]))
      local award, db, more = rows[1].award, rows[1].db, rows[1].more
      assert.equal("primary", award.kind)
      assert.equal("secondary", db.kind)
      assert.equal("quiet", more.kind)
      assert.is_true(award.small and db.small and more.small)
      assert.same({ "RIGHT", rows[1], "TOPRIGHT", -10 }, { more.points[1].point, more.points[1].relativeTo,
        more.points[1].relativePoint, more.points[1].x })
      assert.equal(28, more:GetWidth())
      assert.equal(-10 - 28 - 6, db.points[1].x)
      assert.equal(("Disenchant/bank"):len() * 6 + 20, db:GetWidth())
      assert.equal(-10 - 28 - 6 - db:GetWidth() - 6, award.points[1].x)
      assert.is_true(award:IsEnabled())
    end)

    it("names the remembered pick in Disenchant/bank's tooltip, and with none needs a name", function()
      load()
      hold(1)
      open()
      local db = drawn()[1].db
      assert.is_true(db:IsEnabled())
      assert.is_nil(db.tip)
      assert.same({ nil, "not ready" }, { ns.Loot.Act(ns.Loot.Rows()[1].key, "db") })
      assert.equal(0, #ops())
      assert(ns.Popup.SetDBPick(DORAN))
      ns.Window.Refresh()
      wow.advance(1)
      assert.is_true(db:IsEnabled())
      assert.is_nil(db.reason)
      assert.equal("Award to the raid's disenchant/bank pick, " .. DORAN .. ".", db.tip)
      db.scripts.OnEnter(db)
      for _, hook in ipairs(db.hooks.OnEnter) do hook(db) end
      assert.is_true(GameTooltip:IsShown())
    end)

    it("awards a held copy: recorded, sent and announced once, and it moves to the owed ledger", function()
      load()
      local id = hold(2)
      hold(6)
      open()
      assert.equal("2", ns.Loot.drawn.tabs.segments[1].count:GetText())
      press(drawn()[1].award)
      local list = ops()
      assert.equal(1, #list)
      assert.same({ "award", MAELIS, "HR", "b_anetheron", 2 }, { list[1].type, list[1].char, list[1].method,
        list[1].boss, list[1].item })
      assert.equal(1, #lines())
      assert.truthy(lines()[1]:find(MAELIS, 1, true))
      assert.same({ "owed", MAELIS }, { ns.Drops.Get(id).state, ns.Drops.Get(id).char })
      assert.same({ id }, { ns.Owed.List()[1].id })
      assert.equal(1, #drawn())
      assert.equal("1", ns.Loot.drawn.tabs.segments[1].count:GetText())
      -- The loot session's listings go first in the one queue, each stamp waiting for the clock.
      for _ = 1, 10 do
        wow.state.time = wow.state.time + 1
        wow.advance(1)
      end
      assert.equal(1, sent(list[1])) -- sent to the other officers
    end)

    it("posts the lines waiting from a boss fight before the award's own", function()
      load()
      hold(2)
      ns.db.waitingLines = { { line = "an earlier line", what = "Award line", at = 1 } }
      open()
      press(drawn()[1].award)
      assert.equal("an earlier line", lines()[1])
      assert.equal(2, #lines())
      assert.same({}, ns.Owed.Waiting())
    end)

    it("asks which boss for a held copy with none, then awards with the boss picked", function()
      load(BOTH)
      local id = hold(1)
      assert.is_nil(ns.Drops.Get(id).boss)
      ns.db.waitingLines = { { line = "an earlier line", what = "Award line", at = 1 } }
      open()
      local award = drawn()[1].award
      press(award)
      assert.equal("an earlier line", lines()[1]) -- the click posted them, before asking
      assert.equal(0, #ops())
      local menu = ns.Loot.bossMenu
      assert.is_true(menu:IsShown())
      assert.equal(award, menu.anchor)
      assert.same({ "Which boss dropped this?", "Anetheron", "Kaz'rogal" },
        { menu.rows[1].text:GetText(), menu.rows[2].text:GetText(), menu.rows[3].text:GetText() })
      assert.equal("disabled", menu.rows[1].state)
      wow.click(function() menu.rows[3].scripts.OnClick(menu.rows[3]) end)
      assert.is_false(menu:IsShown())
      local list = ops()
      assert.same({ 1, "b_kazrogal", CORWIN, "SR" }, { #list, list[1].boss, list[1].char, list[1].method })
      assert.equal("owed", ns.Drops.Get(id).state)
    end)

    it("asks nothing when the boss is known", function()
      load()
      hold(2)
      assert.is_nil(ns.Loot.BossMenu(ns.Loot.Rows()[1].key))
    end)

    it("hands a corpse copy over directly, recorded and announced once", function()
      load()
      corpse({ { id = 2 }, { id = 6 } })
      open()
      local rows = drawn()
      assert.same({ "Award", "Disenchant/bank", "More" }, words(rows[1]))
      press(rows[1].award)
      assert.same({ { slot = 1, candidate = 3 } }, wow.gives)
      local list = ops()
      assert.same({ 1, MAELIS, "b_anetheron" }, { #list, list[1].char, list[1].boss })
      assert.equal(1, #lines())
      assert.equal(1, sent(list[1]))
      assert.equal(1, #drawn()) -- the copy being given leaves the list
      -- The old pop-up can't hand the same copy out again.
      local again
      wow.click(function() again = { ns.Popup.Give(1, 2, MAELIS) } end)
      assert.is_nil(again[1])
      assert.equal(1, #ops())
      assert.equal(1, #wow.gives)
    end)

    it("asks which boss at a corpse whose items point to no one boss, then hands over", function()
      load(BOTH)
      corpse({ { id = 1 } })
      open()
      press(drawn()[1].award)
      assert.equal(0, #wow.gives)
      local menu = ns.Loot.bossMenu
      assert.is_true(menu:IsShown())
      wow.click(function() menu.rows[2].scripts.OnClick(menu.rows[2]) end)
      assert.same({ { slot = 1, candidate = 2 } }, wow.gives)
      assert.same({ "b_anetheron", CORWIN }, { ops()[1].boss, ops()[1].char })
      assert.equal("b_anetheron", ns.Popup.WindowBoss())
    end)

    it("closes the boss list when its corpse goes, and a stale pick hands nothing out", function()
      load(BOTH)
      corpse({ { id = 1, sourceGuid = "cB" } })
      open()
      press(drawn()[1].award)
      local menu = ns.Loot.bossMenu
      assert.is_true(menu:IsShown())
      wow.closeLoot()
      assert.is_false(menu:IsShown())
      corpse({ { id = 1, sourceGuid = "cC" } })
      wow.click(function() menu.rows[2].scripts.OnClick(menu.rows[2]) end)
      assert.same({}, wow.gives)
      assert.equal(0, #ops())
      assert.equal(0, #lines())
    end)

    it("hands nothing out from the boss list when who gets it changed meanwhile", function()
      load(BOTH)
      assert(ns.Popup.SetDBPick(DORAN))
      corpse({ { id = 1 } })
      open()
      press(drawn()[1].award)
      local menu = ns.Loot.bossMenu
      -- Newer reserves name someone else before the boss is picked.
      local fields = { reserves = { [1] = { holder(BRANNOC, "SR") } } }
      for k, v in pairs(BOTH) do fields[k] = v end
      load(fields)
      wow.click(function() menu.rows[2].scripts.OnClick(menu.rows[2]) end)
      assert.same({}, wow.gives)
      assert.equal(0, #ops())
      assert.equal("It couldn't be done.", ns.Loot.Note(ns.Loot.Rows()[1].key))
      -- And Disenchant/bank, when the pick changes.
      press(drawn()[1].db)
      assert(ns.Popup.SetDBPick(SEFA))
      wow.click(function() menu.rows[2].scripts.OnClick(menu.rows[2]) end)
      assert.same({}, wow.gives)
      assert.equal("The disenchant/bank character changed. Check the list and choose again.",
        ns.Loot.Note(ns.Loot.Rows()[1].key))
      -- A fresh click goes ahead.
      press(drawn()[1].award)
      wow.click(function() menu.rows[2].scripts.OnClick(menu.rows[2]) end)
      assert.equal(1, #wow.gives)
      assert.equal(BRANNOC, ops()[1].char)
    end)

    it("hands a corpse copy to the winner its row shows while another copy is held", function()
      load()
      hold(2)
      corpse({ { id = 2 } })
      local rows = ns.Loot.Rows()
      assert.same({ "Soft reserve: " .. BRANNOC .. ". Award?", "Hard reserve: " .. MAELIS .. ". Award?" },
        answers())
      assert.equal(MAELIS, assert(ns.Popup.Build()).rows[1].winner)
      open()
      press(drawn()[2].award)
      assert.same({ { slot = 1, candidate = 3 } }, wow.gives)
      assert.equal(MAELIS, ops()[1].char)
      assert.is_nil(ns.Loot.Note(rows[2].key))
      press(drawn()[1].award)
      assert.same({ 2, BRANNOC }, { #ops(), ops()[2].char })
    end)

    it("gives Disenchant/bank to the remembered pick, from the bags and at the corpse", function()
      load()
      local id = hold(6)
      corpse({ { id = 3 } })
      assert(ns.Popup.SetDBPick(DORAN))
      open()
      press(drawn()[1].db)
      local list = ops()
      assert.same({ "DISENCHANT_BANK", nil, "b_anetheron" }, { list[1].method, list[1].char, list[1].boss })
      assert.same({ "owed", DORAN }, { ns.Drops.Get(id).state, ns.Drops.Get(id).char })
      press(drawn()[1].db)
      assert.same({ { slot = 1, candidate = 7 } }, wow.gives)
      assert.same({ 2, "DISENCHANT_BANK" }, { #ops(), ops()[2].method })
      assert.equal(2, #lines())
      assert.equal(0, #drawn())
    end)

    it("leaves the row and says why when the pick can't be handed the item", function()
      load()
      local others = {}
      for _, name in ipairs(wow.state.group) do
        if name ~= DORAN then others[#others + 1] = name end
      end
      assert(ns.Popup.SetDBPick(DORAN))
      corpse({ { id = 2, candidates = others } })
      open()
      press(drawn()[1].db)
      assert.same({}, wow.gives)
      assert.equal(0, #ops())
      assert.equal(0, #lines())
      local row = drawn()[1]
      assert.is_true(row.note:IsShown())
      assert.equal("The game won't let them receive it now (usually: not nearby when the boss died).",
        row.note:GetText())
      assert.same({ ns.Kit.Color("warn") }, { unpack(row.note.textColor, 1, 3) })
      assert.same({ row, 10, -48 }, { row.note.points[1].relativeTo, row.note.points[1].x,
        row.note.points[1].y })
      assert.equal(48 + 2 * 12 + 8, row:GetHeight()) -- the note wraps to two lines beside the actions
      -- A click that works clears it.
      press(row.award)
      assert.equal(1, #wow.gives)
      assert.is_nil(ns.Loot.Note("slot:1:" .. link(2)))
    end)

    it("in a boss fight, awards a held copy with its line waiting, and leaves the corpse's", function()
      load()
      local id = hold(2)
      corpse({ { id = 1 } })
      open()
      wow.bossFight(true)
      wow.advance(1)
      press(drawn()[1].award)
      assert.equal("owed", ns.Drops.Get(id).state)
      assert.equal(0, #lines())
      assert.equal(1, #ns.Owed.Waiting())
      press(drawn()[1].award)
      assert.same({}, wow.gives)
      assert.equal(1, #ops())
      assert.equal("Chat is locked in the boss fight. Hand it out when the fight ends.",
        drawn()[1].note:GetText())
    end)

    it("says It couldn't be done. for a refusal with no words of its own", function()
      load()
      local id = hold(2)
      local award = ns.Owed.Award
      ns.Owed.Award = function() return nil, "something new" end
      open()
      press(drawn()[1].award)
      ns.Owed.Award = award
      assert.equal("It couldn't be done.", ns.Loot.Note(id))
      assert.equal("It couldn't be done.", drawn()[1].note:GetText())
      assert.equal("held", ns.Drops.Get(id).state)
    end)

    it("greys every button for another officer, with the reason", function()
      load()
      assert(ns.Popup.SetDBPick(DORAN))
      wow.state.lootMethod = { "master", nil, 2 }
      corpse({ { id = 2 } })
      open()
      local row = drawn()[1]
      for _, button in ipairs({ row.award, row.db }) do
        assert.is_false(button:IsEnabled())
        assert.equal("Only the loot master can award.", button.reason)
      end
      assert.same({ nil, "not ready" }, { ns.Loot.Act(ns.Loot.Rows()[1].key, "award") })
      assert.same({}, wow.gives)
    end)

    it("greys an unresolved copy's Disenchant/bank until the copy is picked", function()
      load()
      assert(ns.Popup.SetDBPick(DORAN))
      wow.state.bagsUnread = true
      local a = assert(ns.Drops.Record({ item = 2, link = link(2), corpse = "c1", index = 1 }))
      local b = assert(ns.Drops.Record({ item = 2, link = link(2), corpse = "c1", index = 2 }))
      assert(ns.Drops.Take(a))
      assert(ns.Drops.Take(b))
      wow.state.bagsUnread = false
      wow.state.bags[0][4] = { id = 2, link = link(2), guid = "gA" }
      wow.state.bags[0][5] = { id = 2, link = link(2), guid = "gB" }
      wow.fire("BAG_UPDATE", 0)
      wow.advance(1)
      open()
      local row = drawn()[1]
      assert.same({ "Pick the copy", "Disenchant/bank", "More" }, words(row))
      assert.is_true(row.pick:IsEnabled())
      assert.is_false(row.db:IsEnabled())
      assert.equal("Pick which copy it is first.", row.db.reason)
      assert(ns.Loot.Pick(a, "gA"))
      wow.advance(1)
      row = drawn()[1]
      assert.same({ "Award", "Disenchant/bank", "More" }, words(row))
      assert.is_true(row.db:IsEnabled())
    end)

    it("leaves roll-offs to the old pop-up at the corpse, unchanged", function()
      load()
      corpse({ { id = 3 }, { id = 6 } })
      open()
      assert.same({ "Disenchant/bank", "More" }, words(drawn()[1]))
      local model = assert(ns.Popup.Build())
      assert.same({ "roll", "Call roll (2)", true }, { model.rows[1].buttons[1].action,
        model.rows[1].buttons[1].text, model.rows[1].buttons[1].enabled })
      assert.equal("openroll", model.rows[2].buttons[1].action)
    end)

    describe("More and the award menus (#312)", function()
      local function menuWords(menu)
        local list = {}
        for _, row in ipairs(menu.rows) do
          list[#list + 1] = strip(row.text:GetText()) .. (row.sub and (" | " .. row.sub:GetText()) or "")
        end
        return list
      end
      local function choose(menu, name)
        for _, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == name then
            assert.is_not.equal("disabled", row.state)
            wow.click(function() row.scripts.OnClick(row) end)
            wow.advance(1)
            return
          end
        end
        error("no " .. name)
      end
      -- More, then Award to someone else: the award menu.
      local function someone(row)
        press(row.more)
        choose(ns.Loot.moreMenu, "Award to someone else")
        return ns.Loot.awardMenu
      end
      local atKill
      before_each(function() atKill = ns.Drops.AtKill end)
      after_each(function() ns.Drops.AtKill = atKill end)
      -- Who was at the kill: everyone but those named.
      local function away(...)
        local gone = {}
        for _, name in ipairs({ ... }) do gone[name] = true end
        ns.Drops.AtKill = function(_, name) return not gone[name] end
      end

      it("opens More's menu under the button: Award to someone else, then Leave it for now", function()
        load()
        hold(4)
        ns.db.waitingLines = { { line = "an earlier line", what = "Award line", at = 1 } }
        open()
        local row = drawn()[1]
        assert.is_true(row.more:IsEnabled())
        assert.equal("More choices", row.more.tip)
        assert.equal(ns.Kit.MEDIA .. "Icons\\Caret.tga", row.more.caret.texture)
        press(row.more)
        assert.same({ "an earlier line" }, lines()) -- the click posted them
        local menu = ns.Loot.moreMenu
        assert.is_true(menu:IsShown())
        assert.same({ "Award to someone else", "Leave it for now | stays in Drops" }, menuWords(menu))
        assert.equal(1, #menu.separators)
        assert.equal(240, menu:GetWidth())
        -- From the last two rows a menu opens upward.
        assert.same({ "BOTTOMRIGHT", row.more, "TOPRIGHT", 4 }, { menu.points[1].point,
          menu.points[1].relativeTo, menu.points[1].relativePoint, menu.points[1].y })
        -- Leave it for now closes the menu and changes nothing.
        choose(menu, "Leave it for now")
        assert.is_false(menu:IsShown())
        assert.equal(0, #ops())
        assert.equal(1, #lines())
        assert.equal(1, #drawn())
        assert.equal("held", ns.Drops.Get(ns.Loot.Rows()[1].drop).state)
      end)

      it("opens a menu downward from a row above the last two, and upward from the last two", function()
        load()
        for _, item in ipairs({ 2, 3, 4, 6 }) do hold(item) end
        open()
        local rows = drawn()
        press(rows[2].more)
        local menu = ns.Loot.moreMenu
        assert.same({ "TOPRIGHT", rows[2].more, "BOTTOMRIGHT", -4 }, { menu.points[1].point,
          menu.points[1].relativeTo, menu.points[1].relativePoint, menu.points[1].y })
        menu = someone(rows[3])
        assert.same({ "BOTTOMRIGHT", rows[3].more, "TOPRIGHT" }, { menu.points[1].point,
          menu.points[1].relativeTo, menu.points[1].relativePoint })
        press(rows[1].db)
        assert.same({ "TOPRIGHT", rows[1].db }, { ns.Loot.awardMenu.points[1].point,
          ns.Loot.awardMenu.points[1].relativeTo })
      end)

      it("hands nothing out from a chooser left open while the raid or the pick changed", function()
        load()
        corpse({ { id = 6 } })
        open()
        press(drawn()[1].db)
        local menu = ns.Loot.awardMenu
        -- A disenchant/bank pick is remembered elsewhere before a name is chosen.
        assert(ns.Popup.SetDBPick(CORWIN))
        local row = menu.rows[2] -- the first name, Ashla Brightwater
        wow.click(function() row.scripts.OnClick(row) end)
        wow.advance(1)
        assert.same({}, wow.gives)
        assert.equal(0, #ops())
        assert.equal(CORWIN, ns.Popup.DBPick("raid00001"))
        assert.equal("The disenchant/bank character changed. Check the list and choose again.",
          drawn()[1].note:GetText())
        -- Award to someone else after the raid changed.
        local other = tree({ raid = "raid00002", code = "SHY002" })
        ns.Raids.Load(assert(ns.Snapshot.Validate(other, "0.1.0")), "pasted")
        menu = someone(drawn()[1])
        assert(ns.Selection.ChooseRaid("raid00002"))
        wow.advance(1)
        row = menu.rows[3]
        wow.click(function() row.scripts.OnClick(row) end)
        wow.advance(1)
        assert.same({}, wow.gives)
        assert.equal(0, #ops())
        assert.equal(0, #ns.Records.Ops("raid00002"))
        assert.equal("It couldn't be done.", drawn()[1].note:GetText())
        -- Opened again, the menu acts for the raid now chosen.
        local fresh = someone(drawn()[1])
        assert.are_not.equal(menu, fresh)
        choose(fresh, BRANNOC)
        assert.same({ { slot = 1, candidate = 4 } }, wow.gives)
        assert.same({ 1, BRANNOC }, { #ns.Records.Ops("raid00002"), ns.Records.Ops("raid00002")[1].char })
      end)

      it("acts on the row opened, after the rows move up", function()
        load()
        local a = hold(2)
        local b = hold(4)
        ns.Raids.Load(assert(ns.Snapshot.Validate(tree({ raid = "raid00002", code = "SHY002" }), "0.1.0")),
          "pasted")
        assert(ns.Selection.ChooseRaid("raid00002"))
        hold(6)
        open()
        assert.equal(3, #drawn())
        press(drawn()[2].more) -- b's
        ns.Kit.CloseMenu(ns.Loot.moreMenu)
        press(drawn()[1].award) -- a goes; b moves up to the first row
        assert.equal("owed", ns.Drops.Get(a).state)
        assert.equal(b, drawn()[1].model.drop)
        choose(someone(drawn()[1]), CORWIN)
        assert.same({ "owed", CORWIN }, { ns.Drops.Get(b).state, ns.Drops.Get(b).char })
        assert.is_nil(ns.Loot.Note(b))
      end)

      it("says why when a name chosen can't be given it any more", function()
        load()
        hold(2)
        open()
        local menu = someone(drawn()[1])
        -- Maelis leaves the group while the menu is open.
        local group = {}
        for _, name in ipairs(wow.state.group) do
          if name ~= MAELIS then group[#group + 1] = name end
        end
        wow.state.group = group
        local row
        for _, r in ipairs(menu.rows) do
          if strip(r.text:GetText()) == MAELIS then row = r end
        end
        wow.click(function() row.scripts.OnClick(row) end)
        wow.advance(1)
        assert.equal(0, #ops())
        assert.equal("It couldn't be done.", drawn()[1].note:GetText())
      end)

      it("lists who was at the kill by name, with their reserve, then those who weren't, greyed", function()
        load()
        hold(4)
        away(MAELIS, BRANNOC)
        open()
        local menu = someone(drawn()[1])
        assert.is_true(menu:IsShown())
        assert.is_false(ns.Loot.moreMenu:IsShown())
        assert.same({ "Award to: who was at the kill", ME, CORWIN, DORAN .. " | SR", "Ivo Marchbank",
          SEFA .. " | SR", TESSALY .. " | SR", "Wilhelminaar Thistlewoode",
          BRANNOC .. " | not at the kill", MAELIS .. " | not at the kill" }, menuWords(menu))
        assert.equal(1, #menu.separators)
        assert.equal(280, menu:GetWidth())
        assert.equal("disabled", menu.rows[1].state)
        assert.equal(ns.Window.ClassColour(CORWIN) .. CORWIN .. "|r", menu.rows[3].text:GetText())
        assert.equal("normal", menu.rows[3].state)
        for i = 9, 10 do
          assert.equal("disabled", menu.rows[i].state)
          assert.is_nil(menu.rows[i].text:GetText():find("|c", 1, true)) -- grey, not in class colour
        end
        assert.is_nil(menu.scroll)
        -- A hard reserve is marked HR.
        hold(3)
        wow.advance(1)
        menu = someone(drawn()[2])
        assert.same({ "Ivo Marchbank | HR", "Wilhelminaar Thistlewoode | HR" }, { menuWords(menu)[5],
          menuWords(menu)[8] })
      end)

      it("greys no one when the group at the kill isn't known", function()
        load()
        local id = hold(4)
        assert.is_nil(ns.Drops.AtKill(id, MAELIS))
        open()
        local menu = someone(drawn()[1])
        assert.equal(10, #menuWords(menu)) -- the title and all nine
        assert.equal(0, #menu.separators)
        assert.is_nil(table.concat(menuWords(menu)):find("not at the kill", 1, true))
      end)

      it("scrolls a long group inside the menu", function()
        for i = 1, 20 do wow.state.group[#wow.state.group + 1] = "Raider " .. string.char(64 + i) .. "son" end
        load()
        hold(4)
        open()
        local menu = someone(drawn()[1])
        assert.equal(30, #menu.rows)
        assert.equal(300, menu:GetHeight())
        assert.is_true(menu.content:GetHeight() > menu.scroll:GetHeight())
        assert.is_true(menu.track:IsShown())
      end)

      it("awards a held copy to the name chosen: recorded, sent and announced once, owed to them", function()
        load()
        local sr = hold(4)
        local open2 = hold(2)
        away(MAELIS)
        open()
        choose(someone(drawn()[1]), TESSALY)
        local list = ops()
        assert.same({ 1, TESSALY, "tessalyquill", "SR", "b_anetheron" }, { #list, list[1].char, list[1].user,
          list[1].method, list[1].boss })
        assert.equal(1, #lines())
        assert.truthy(lines()[1]:find(TESSALY, 1, true))
        assert.same({ "owed", TESSALY }, { ns.Drops.Get(sr).state, ns.Drops.Get(sr).char })
        assert.equal(1, #drawn())
        -- Someone with no reserve: the loot master's own choice, Loot council.
        choose(someone(drawn()[1]), CORWIN)
        list = ops()
        assert.same({ 2, CORWIN, "LOOT_COUNCIL" }, { #list, list[2].char, list[2].method })
        assert.is_nil(list[2].user)
        assert.equal("owed", ns.Drops.Get(open2).state)
        assert.equal(2, #lines())
        for _ = 1, 10 do
          wow.state.time = wow.state.time + 1
          wow.advance(1)
        end
        assert.equal(1, sent(list[1]))
        assert.equal(1, sent(list[2]))
      end)

      it("refuses a name not in the menu, or not at the kill, and records nothing", function()
        load()
        hold(2)
        away(MAELIS)
        open()
        local key = ns.Loot.Rows()[1].key
        assert.same({ nil, "not listed" }, { ns.Loot.Act(key, "else", nil, nil, "Nobody Here") })
        assert.same({ nil, "not listed" }, { ns.Loot.Act(key, "else", nil, nil, MAELIS) })
        assert.same({ nil, "not ready" }, { ns.Loot.Act(key, "else") })
        assert.equal(0, #ops())
        assert.equal(0, #lines())
      end)

      it("hands a corpse copy to the name chosen, greying those the game won't let receive it", function()
        load()
        local others = {}
        for _, name in ipairs(wow.state.group) do
          if name ~= DORAN then others[#others + 1] = name end
        end
        corpse({ { id = 2, candidates = others } })
        open()
        local menu = someone(drawn()[1])
        local list = menuWords(menu)
        assert.equal(DORAN .. " | not at the kill", list[#list])
        choose(menu, BRANNOC)
        assert.same({ { slot = 1, candidate = 4 } }, wow.gives)
        local made = ops()
        assert.same({ 1, BRANNOC, "SR", "brannochale", "b_anetheron" }, { #made, made[1].char,
          made[1].method, made[1].user, made[1].boss })
        assert.equal(1, #lines())
        assert.truthy(lines()[1]:find(BRANNOC, 1, true))
        assert.equal(1, sent(made[1]))
        assert.equal(0, #drawn())
      end)

      it("asks which boss first for a copy with none, then awards to the name chosen", function()
        load(BOTH)
        local id = hold(1)
        open()
        choose(someone(drawn()[1]), MAELIS)
        assert.equal(0, #ops())
        local menu = ns.Loot.bossMenu
        assert.is_true(menu:IsShown())
        wow.click(function() menu.rows[3].scripts.OnClick(menu.rows[3]) end)
        local list = ops()
        assert.same({ 1, "b_kazrogal", MAELIS, "LOOT_COUNCIL" }, { #list, list[1].boss, list[1].char,
          list[1].method })
        assert.same({ "owed", MAELIS }, { ns.Drops.Get(id).state, ns.Drops.Get(id).char })
        assert.equal(1, #lines())
      end)

      it("Disenchant/bank with no pick opens the menu; the name chosen gets it and is remembered", function()
        load()
        local id = hold(6)
        corpse({ { id = 3 } })
        away(MAELIS)
        open()
        assert.is_nil(ns.Popup.DBPick("raid00001"))
        press(drawn()[1].db)
        local menu = ns.Loot.awardMenu
        assert.is_true(menu:IsShown())
        assert.same({ "BOTTOMRIGHT", drawn()[1].db, "TOPRIGHT" }, { menu.points[1].point,
          menu.points[1].relativeTo, menu.points[1].relativePoint })
        local list = menuWords(menu)
        assert.equal("Disenchant/bank: choose the character to give to.", list[1])
        assert.equal(MAELIS .. " | not at the kill", list[#list])
        assert.equal(360, menu:GetWidth())
        choose(menu, DORAN)
        local made = ops()
        assert.same({ 1, "DISENCHANT_BANK", nil }, { #made, made[1].method, made[1].char })
        assert.same({ "owed", DORAN }, { ns.Drops.Get(id).state, ns.Drops.Get(id).char })
        assert.equal(DORAN, ns.Popup.DBPick("raid00001"))
        assert.equal(1, #lines())
        -- The pick is remembered: the next Disenchant/bank names it and gives at once.
        local db = drawn()[1].db
        assert.equal("Award to the raid's disenchant/bank pick, " .. DORAN .. ".", db.tip)
        press(db)
        assert.same({ { slot = 1, candidate = 7 } }, wow.gives)
        assert.same({ 2, "DISENCHANT_BANK" }, { #ops(), ops()[2].method })
        assert.equal(2, #lines())
      end)

      it("Disenchant/bank with no pick at the corpse hands it to the name chosen", function()
        load()
        corpse({ { id = 6 } })
        open()
        press(drawn()[1].db)
        choose(ns.Loot.awardMenu, CORWIN)
        assert.same({ { slot = 1, candidate = 2 } }, wow.gives)
        assert.same({ 1, "DISENCHANT_BANK" }, { #ops(), ops()[1].method })
        assert.equal(CORWIN, ns.Popup.DBPick("raid00001"))
        assert.equal(1, #lines())
      end)

      it("on an unresolved copy, greys Award to someone else with its reason; Leave it for now stays",
        function()
        load()
        wow.state.bagsUnread = true
        local a = assert(ns.Drops.Record({ item = 2, link = link(2), corpse = "c1", index = 1 }))
        local b = assert(ns.Drops.Record({ item = 2, link = link(2), corpse = "c1", index = 2 }))
        assert(ns.Drops.Take(a))
        assert(ns.Drops.Take(b))
        wow.state.bagsUnread = false
        wow.state.bags[0][4] = { id = 2, link = link(2), guid = "gA" }
        wow.state.bags[0][5] = { id = 2, link = link(2), guid = "gB" }
        wow.fire("BAG_UPDATE", 0)
        wow.advance(1)
        open()
        local row = drawn()[1]
        assert.is_true(row.more:IsEnabled())
        press(row.more)
        local menu = ns.Loot.moreMenu
        assert.same({ "Award to someone else | Pick which copy it is first.",
          "Leave it for now | stays in Drops" }, menuWords(menu))
        assert.equal("disabled", menu.rows[1].state)
        assert.equal("normal", menu.rows[2].state)
        assert.equal(350, menu:GetWidth())
        assert.same({ nil, "not ready" }, { ns.Loot.Act(row.key, "else", nil, nil, CORWIN) })
        assert.equal(0, #ops())
      end)

      it("greys More for another officer, with the reason, and acts on nothing", function()
        load()
        wow.state.lootMethod = { "master", nil, 2 }
        corpse({ { id = 2 } })
        open()
        local row = drawn()[1]
        assert.is_false(row.more:IsEnabled())
        assert.equal("Only the loot master can award.", row.more.reason)
        assert.equal("tooltip", row.more.reasonIn)
        assert.same({ nil, "not ready" }, { ns.Loot.Act(ns.Loot.Rows()[1].key, "else", nil, nil, CORWIN) })
        assert.same({ nil, "not ready" }, { ns.Loot.Act(ns.Loot.Rows()[1].key, "db", nil, nil, CORWIN) })
        assert.same({}, wow.gives)
        assert.is_nil(ns.Popup.DBPick("raid00001"))
      end)

      it("closes the menus when their copy leaves the list", function()
        load(BOTH)
        corpse({ { id = 2 } })
        open()
        local menu = someone(drawn()[1])
        assert.is_true(menu:IsShown())
        wow.closeLoot()
        wow.advance(1)
        assert.is_false(menu:IsShown())
      end)

      it("leaves a refused award's note in the row", function()
        load()
        hold(2)
        local award = ns.Owed.Award
        ns.Owed.Award = function() return nil, "something new" end
        open()
        choose(someone(drawn()[1]), CORWIN)
        ns.Owed.Award = award
        assert.equal("It couldn't be done.", drawn()[1].note:GetText())
        assert.equal(0, #ops())
      end)
    end)
  end)

  describe("crowded (Onyxia's Lair, 40)", function()
    it("cuts long names and answers to fit beside the actions, and the list scrolls", function()
      local seven = {}
      for i = 1, 7 do seven[i] = holder("Aurelianthe" .. string.char(64 + i) .. " Castellmoore", "SR") end
      load({ reserves = { [4] = seven } })
      for i = 1, 7 do wow.state.group[#wow.state.group + 1] = seven[i].char end
      local long = "Onyxia Hide Backpack of the Brood Matriarch of the Black Dragonflight, Wyrmthalak's Own"
      wow.state.items[7] = { name = long, link = link(7, long) }
      hold(7)
      for i = 1, 3 do hold(4, "c1", i) end
      for i = 1, 6 do hold(6, "c1", i) end
      open()
      local rows = drawn()
      assert.equal(10, #rows)
      local room = 818 - 20 - 330
      for _, row in ipairs(rows) do
        local right = 10 + 18 + 6 + row.name:GetStringWidth()
        for _, pill in ipairs({ row.hr, row.sr, row.tag, row.group, row.which }) do
          if pill:IsShown() then right = right + 8 + pill:GetWidth() end
        end
        assert.is_true(right <= 10 + room)
        assert.is_true(row.answer:GetStringWidth() <= room)
      end
      assert.is_true(rows[1].name.cut)
      assert.equal(long, rows[1].name.whole)
      assert.equal("…", rows[1].name:GetText():match("…$"))
      assert.equal("Copy 1 of 3", rows[2].tag.text:GetText())
      assert.is_true(rows[2].answer.cut)
      -- Hovering a cut row shows its whole words.
      rows[1].scripts.OnEnter(rows[1])
      assert.is_true(ns.Kit.sharedTooltip:IsShown())
      assert.equal(rows[1].name, ns.Kit.sharedTooltip.owner)
      rows[1].scripts.OnLeave(rows[1])
      assert.is_false(ns.Kit.sharedTooltip:IsShown())
      -- The list stops at the window's foot and scrolls the rest.
      local list = ns.Loot.drawn.list
      assert.is_true(list.content:GetHeight() > list:GetHeight())
      assert.is_true(list.track:IsShown())
    end)
  end)

  describe("To trade (#230)", function()
    local TRADE = "You may trade this item with players that were also eligible to loot this item"
      .. " for the next %s."
    local function press(button)
      wow.click(function() button.scripts.OnClick(button) end)
      wow.advance(1)
    end
    -- A copy owed to char: held (its trade line saying `left`; nil for none), then awarded. Returns the
    -- drop's id, its award and its bag slot.
    local function owe(item, char, left, fields)
      local id = hold(item, nil, nil, left and TRADE:format(left) or nil)
      local slot = slots
      local op
      wow.click(function()
        op = assert(ns.Owed.Award(id, fields or { char = char, user = (char:lower():gsub("%s", "")),
          method = "HR" }))
      end)
      return id, op, slot
    end
    local function tradeTab()
      local section = open()
      ns.Loot.SelectTab("trade")
      wow.advance(1)
      return section
    end
    local function tradeRows()
      local list = {}
      for _, row in ipairs(ns.Loot.drawn.tradeRows) do
        if row:IsShown() then list[#list + 1] = row end
      end
      return list
    end
    local function words(row)
      local list = {}
      for _, key in ipairs({ "pick", "done", "undo" }) do
        if row[key]:IsShown() then list[#list + 1] = row[key].label:GetText() end
      end
      return list
    end
    local function lines()
      local list = {}
      for _, m in ipairs(wow.sent) do list[#list + 1] = m.text end
      return list
    end
    local function colour(text) return { ns.Kit.Color(text) } end
    local function textColour(text) return { unpack(text.textColor, 1, 3) } end

    before_each(function() load() end)

    it("lists each owed copy most urgent first, with its time, words and bar", function()
      assert(ns.Popup.SetDBPick(DORAN))
      local held1 = hold(8) -- still held: not in To trade
      local ran, _, ranSlot = owe(2, CORWIN, "1 min")
      local six = owe(3, MAELIS, "6 min")
      local nine = owe(4, SEFA, "9 min", { char = SEFA, user = "sefaoakhollow", method = "SR", roll = 87 })
      local ten = owe(5, ME .. " Jr", "10 min", { method = "DISENCHANT_BANK" })
      local council = owe(6, TESSALY, "29 min", { char = TESSALY, method = "LOOT_COUNCIL" })
      local thirty = owe(7, BRANNOC, "30 min", { char = BRANNOC, method = "OPEN_ROLL", roll = 12 })
      local hour = owe(1, "Ivo Marchbank", "1 hour 5 min")
      wow.state.bags[0][ranSlot].trade = nil -- its line went: it ran out
      assert.equal("held", ns.Drops.Get(held1).state)
      local got = {}
      for i, r in ipairs(ns.Loot.TradeRows()) do
        local why = {}
        for _, part in ipairs(r.parts) do why[#why + 1] = part[1] end
        got[i] = { r.drop, r.char, r.time[1], r.time[2], r.under, r.tone, r.due, table.concat(why) }
      end
      local D = "Disenchant/bank"
      assert.same({
        { ran, CORWIN, "Ran out", "stop", nil, "stop", true,
          "Trade time ran out, so " .. CORWIN .. " can't receive it now." },
        { six, MAELIS, "6 min", "stop", "left", "stop", true, "Hard reserve" },
        { nine, SEFA, "9 min", "stop", "left", "stop", true, "Soft reserve, roll 87" },
        { ten, DORAN, "10 min", "warn", "left", "warn", true, D },
        { council, TESSALY, "29 min", "warn", "left", "warn", true, "Loot council" },
        { thirty, BRANNOC, "30 min", "fg", "left", nil, true, "Open roll, roll 12" },
        { hour, "Ivo Marchbank", "1 h 05 min", "fg", "left", nil, false, "Hard reserve" },
      }, got)
    end)

    it("draws a row as design B does: Trade, the item, to, the winner, why, time left and buttons", function()
      local ran, _, slot = owe(2, CORWIN, "1 min")
      owe(3, MAELIS, "6 min")
      owe(4, SEFA, "24 min", { char = SEFA, user = "sefaoakhollow", method = "SR", roll = 87 })
      owe(5, TESSALY, "2 hours")
      wow.state.bags[0][slot].trade = nil
      local section = tradeTab()
      local loot = ns.Loot.drawn
      assert.is_false(section.empty:IsShown())
      assert.is_true(loot.list:IsShown())
      assert.is_true(loot.hint:IsShown())
      assert.equal(ns.Loot.TRADE_HINT, loot.hint:GetText())
      assert.is_false(loot.rows[1] and loot.rows[1]:IsShown() or false)
      local rows = tradeRows()
      assert.equal(4, #rows)
      local row = rows[1]
      assert.same({ "Trade", "Item 2", CORWIN, "to" }, { row.trade:GetText(), strip(row.name:GetText()),
        strip(row.winner:GetText()), row.to:GetText() })
      assert.equal(16, row.name.font.size)
      assert.equal("Trade time ran out, so " .. CORWIN .. " can't receive it now.",
        strip(row.answer:GetText()))
      assert.same({ "Ran out", false }, { row.time:GetText(), row.under:IsShown() })
      assert.same(colour("stop"), textColour(row.time))
      assert.same({ true, colour("stop") }, { row.bar:IsShown(), { unpack(row.bar.color, 1, 3) } })
      assert.same({ "Handed over", "Undo award" }, words(row))
      assert.is_true(row.more:IsShown())
      assert.equal("quiet", row.done.kind)
      assert.same({ "6 min", true, "left" }, { rows[2].time:GetText(), rows[2].under:IsShown(),
        rows[2].under:GetText() })
      assert.same(colour("stop"), textColour(rows[2].time))
      assert.same({ "Handed over", "Undo" }, words(rows[2]))
      assert.same(colour("warn"), textColour(rows[3].time))
      assert.same({ true, colour("warn") }, { rows[3].bar:IsShown(), { unpack(rows[3].bar.color, 1, 3) } })
      assert.equal("Soft reserve, roll 87", strip(rows[3].answer:GetText()))
      assert.same({ "2 h 00 min", false }, { rows[4].time:GetText(), rows[4].bar:IsShown() })
      assert.same(colour("fg"), textColour(rows[4].time))
      -- Rows 54 apart, a line between them; the buttons from the right, 6 apart; More a 28 square.
      assert.same({ 0, -54, -108 }, { rows[1].points[1].y, rows[2].points[1].y, rows[3].points[1].y })
      assert.same({ false, true }, { rows[1].line:IsShown(), rows[2].line:IsShown() })
      assert.same({ "RIGHT", rows[2], "TOPRIGHT", -10 }, { rows[2].more.points[1].point,
        rows[2].more.points[1].relativeTo, rows[2].more.points[1].relativePoint, rows[2].more.points[1].x })
      assert.equal(28, rows[2].more:GetWidth())
      assert.equal(-10 - 28 - 6, rows[2].undo.points[1].x)
      assert.is_true(rows[2].done:IsEnabled())
      assert.equal(ran, rows[1].key)
    end)

    it("shows Unknown, Can't trade and Which copy? as design B words them", function()
      local unknown = owe(2, CORWIN, "soon")
      local none = owe(3, MAELIS, nil)
      local which, _, slot = owe(4, SEFA, "1 hour")
      wow.setBag(0, slot + 1, { id = 4, link = link(4), guid = "g" .. slot })
      wow.advance(1)
      assert.equal("unresolved", ns.Drops.Get(which).state)
      tradeTab()
      local rows = tradeRows()
      assert.same({ which, unknown, none }, { rows[1].key, rows[2].key, rows[3].key })
      assert.same({ "1 h 00 min", "Unknown", "Can't trade" },
        { rows[1].time:GetText(), rows[2].time:GetText(), rows[3].time:GetText() })
      assert.same({ true, false, false }, { rows[1].under:IsShown(), rows[2].under:IsShown(),
        rows[3].under:IsShown() })
      assert.same({ colour("fg-3"), colour("fg-3") }, { textColour(rows[2].time), textColour(rows[3].time) })
      assert.equal("Its trade time couldn't be read from the item. Trade it soon.", rows[2].answer:GetText())
      assert.equal("This copy has no trade time: the game won't let you trade it.", rows[3].answer:GetText())
      assert.same({ "Handed over", "Undo" }, words(rows[2]))
      assert.same({ "Handed over", "Undo award" }, words(rows[3]))
      assert.is_false(rows[2].bar:IsShown())
      -- Which copy?: an amber pill and bar, the count of copies held, and Pick the copy.
      assert.equal("You hold 2 of these. Pick which copy is Sefa's before you trade.",
        strip(rows[1].answer:GetText()))
      assert.is_true(rows[1].which:IsShown())
      assert.same({ true, colour("warn") }, { rows[1].bar:IsShown(), { unpack(rows[1].bar.color, 1, 3) } })
      assert.same({ "Pick the copy", "Handed over", "Undo" }, words(rows[1]))
      assert.equal("secondary", rows[1].pick.kind)
      assert.is_false(rows[1].inset:IsShown())
      press(rows[1].pick)
      assert.is_true(rows[1].inset:IsShown())
      assert.equal("Which Item 4 is this copy?", rows[1].inset.title:GetText())
      local pick = rows[1].inset.picks[1]
      assert.equal("Bag 1, slot " .. slot, pick.label:GetText())
      assert.equal("g" .. slot, pick.guid)
    end)

    it("amber count when something is due, the hint, and the empty state with nothing owed", function()
      local section = tradeTab()
      local control = ns.Loot.drawn.tabs
      assert.same({ "0", true }, { control.segments[2].count:GetText(),
        control.segments[2].count:IsShown() })
      assert.is_true(section.empty:IsShown())
      assert.same({ "Nothing to trade", "Items you award show here until they're traded." },
        { section.empty.title:GetText(), section.empty.sentence:GetText() })
      assert.is_false(ns.Loot.drawn.hint:IsShown())
      assert.is_false(ns.Loot.drawn.list:IsShown())
      local id = owe(2, CORWIN, "2 hours")
      ns.Window.Refresh()
      wow.advance(1)
      assert.same({ "1", colour("teal-text") }, { control.segments[2].count:GetText(),
        { unpack(control.segments[2].count.textColor, 1, 3) } })
      wow.state.bags[0][1].trade = TRADE:format("29 min")
      ns.Window.Refresh()
      wow.advance(1)
      assert.same(colour("warn"), { unpack(control.segments[2].count.textColor, 1, 3) })
      assert.equal(id, tradeRows()[1].key)
    end)

    it("Handed over confirms the award and the row leaves", function()
      local id, op = owe(2, CORWIN, "1 hour")
      tradeTab()
      local before = #lines()
      press(tradeRows()[1].done)
      assert.equal("confirmed", ns.Records.Get(op.id).state)
      assert.equal("delivered", ns.Drops.Get(id).state)
      assert.equal(0, #tradeRows())
      assert.equal(before, #lines()) -- Handed over posts no chat line
      assert.equal("0", ns.Loot.drawn.tabs.segments[2].count:GetText())
    end)

    it("Undo takes the award back with an undo line, and the copy is in Drops again", function()
      local id, op = owe(2, CORWIN, "1 hour")
      tradeTab()
      press(tradeRows()[1].undo)
      assert.is_true(ns.Records.Get(op.id).voided)
      assert.equal("held", ns.Drops.Get(id).state)
      assert.equal(0, #tradeRows())
      assert.equal("Undo: " .. link(2) .. " is no longer awarded to " .. CORWIN,
        lines()[#lines()]:match("^(.-) <BF1"))
      ns.Loot.SelectTab("drops")
      wow.advance(1)
      assert.equal(1, #drawn())
    end)

    it("Undo award on a copy whose time ran out takes the award back the same way", function()
      local id, op, slot = owe(2, CORWIN, "1 min")
      wow.state.bags[0][slot].trade = nil
      tradeTab()
      local row = tradeRows()[1]
      assert.same({ "Handed over", "Undo award" }, words(row))
      press(row.undo)
      assert.same({ true, "held" }, { ns.Records.Get(op.id).voided, ns.Drops.Get(id).state })
    end)

    it("greys every button for another officer, saying so, and acts on nothing", function()
      local id = owe(2, CORWIN, "1 hour")
      wow.state.lootMethod = { "master", nil, 2 }
      tradeTab()
      local row = tradeRows()[1]
      for _, key in ipairs({ "done", "undo", "more" }) do
        assert.is_false(row[key]:IsEnabled())
        assert.equal("Only the loot master can change awards.", row[key].reason)
        assert.equal("tooltip", row[key].reasonIn)
      end
      assert.same({ nil, "not ready" }, { ns.Loot.TradeAct(id, "done") })
      assert.same({ nil, "not ready" }, { ns.Loot.TradeAct(id, "undo") })
      assert.equal("owed", ns.Drops.Get(id).state)
    end)

    it("greys Pick the copy for another officer too", function()
      local which, _, slot = owe(4, SEFA, "1 hour")
      wow.setBag(0, slot + 1, { id = 4, link = link(4), guid = "g" .. slot })
      wow.advance(1)
      assert.equal("unresolved", ns.Drops.Get(which).state)
      wow.state.lootMethod = { "master", nil, 2 }
      tradeTab()
      local row = tradeRows()[1]
      assert.is_false(row.pick:IsEnabled())
      assert.equal("Only the loot master can change awards.", row.pick.reason)
    end)

    it("posts the lines waiting from a boss fight before it acts", function()
      local id, op = owe(2, CORWIN, "1 hour")
      wow.bossFight(true)
      local second = owe(3, MAELIS, "1 hour")
      wow.bossFight(false)
      wow.advance(1)
      assert.equal(1, #lines()) -- the first award's; the second's waits
      assert.equal(1, #ns.Owed.Waiting())
      tradeTab()
      local row
      for _, r in ipairs(tradeRows()) do
        if r.key == id then row = r end
      end
      press(row.done)
      assert.equal(2, #lines())
      assert.equal(0, #ns.Owed.Waiting())
      assert.equal("confirmed", ns.Records.Get(op.id).state)
      assert.equal("owed", ns.Drops.Get(second).state)
    end)

    it("leaves the row with a note when the ledger refuses", function()
      local id, op = owe(2, CORWIN, "1 hour")
      tradeTab()
      assert(ns.Records.Void(op.id)) -- voided elsewhere
      assert.same({ nil, "voided" }, { ns.Loot.TradeAct(id, "done") })
      assert.equal("It couldn't be done.", ns.Loot.Note(id))
      assert.equal("It couldn't be done.", tradeRows()[1].note:GetText())
      assert.same({ nil, "changed" }, { ns.Loot.TradeAct("dr-99", "done") })
    end)

    describe("More: give to someone else", function()
      local function menuWords(menu)
        local list = {}
        for _, row in ipairs(menu.rows) do
          list[#list + 1] = strip(row.text:GetText()) .. (row.sub and (" | " .. row.sub:GetText()) or "")
        end
        return list
      end
      local function pick(menu, name)
        for _, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == name then
            wow.click(function() row.scripts.OnClick(row) end)
            wow.advance(1)
            return
          end
        end
        error("no " .. name)
      end
      local original
      before_each(function()
        original = ns.Rolls.RollOf
        ns.Rolls.RollOf = function(_, name) return ({ [DORAN] = 64, [TESSALY] = 42 })[name] end
      end)
      after_each(function() ns.Rolls.RollOf = original end)

      it("lists those who rolled first with their rolls, the other reserve holders, then everyone", function()
        local id = owe(4, SEFA, "1 hour", { char = SEFA, user = "sefaoakhollow", method = "SR" })
        tradeTab()
        press(tradeRows()[1].more)
        local menu = ns.Loot.elseMenu
        assert.is_true(menu:IsShown())
        assert.same({ "Give to someone else", DORAN .. " | rolled 64", TESSALY .. " | rolled 42",
          "Everyone at the kill…" }, menuWords(menu))
        assert.equal(1, #menu.separators)
        assert.equal("disabled", menu.rows[1].state)
        assert.same({ "TOPRIGHT", tradeRows()[1].more, "BOTTOMRIGHT" }, { menu.points[1].point,
          menu.points[1].relativeTo, menu.points[1].relativePoint })
        assert.equal(id, tradeRows()[1].key)
      end)

      it("gives the copy to a roller: replaced with one correction line, owed to them", function()
        local id, op = owe(4, SEFA, "1 hour", { char = SEFA, user = "sefaoakhollow", method = "SR" })
        tradeTab()
        press(tradeRows()[1].more)
        pick(ns.Loot.elseMenu, DORAN)
        assert.is_true(ns.Records.Get(op.id).voided)
        local drop = ns.Drops.Get(id)
        assert.same({ "owed", DORAN }, { drop.state, drop.char })
        local award = ns.Records.Get(drop.key)
        assert.same({ "SR", 64 }, { award.method, award.roll })
        assert.equal(DORAN, tradeRows()[1].model.char)
        assert.equal(1, #tradeRows())
        assert.is_true(lines()[#lines()]:find("Correction", 1, true) ~= nil)
      end)

      it("lists the other reserve holders without a roll, hard reserves first", function()
        ns.Rolls.RollOf = function() end
        owe(3, "Wilhelminaar Thistlewoode", "1 hour")
        tradeTab()
        press(tradeRows()[1].more)
        assert.same({ "Give to someone else", "Ivo Marchbank", "Everyone at the kill…" },
          menuWords(ns.Loot.elseMenu))
      end)

      it("gives an open-roll roller the open roll, and a reserve holder their reserve", function()
        ns.Rolls.RollOf = function(_, name) return ({ [CORWIN] = 91 })[name] end
        local id = owe(2, MAELIS, "1 hour")
        tradeTab()
        press(tradeRows()[1].more)
        assert.same({ "Give to someone else", CORWIN .. " | rolled 91", BRANNOC, "Everyone at the kill…" },
          menuWords(ns.Loot.elseMenu))
        pick(ns.Loot.elseMenu, CORWIN)
        local award = ns.Records.Get(ns.Drops.Get(id).key)
        assert.same({ "OPEN_ROLL", 91, CORWIN }, { award.method, award.roll, award.char })
        press(tradeRows()[1].more)
        pick(ns.Loot.elseMenu, BRANNOC)
        award = ns.Records.Get(ns.Drops.Get(id).key)
        assert.same({ "SR", BRANNOC }, { award.method, award.char })
      end)

      it("opens Everyone at the kill… as a menu of the rest, ten at a time, and gives to one as the loot "
        .. "master's choice", function()
        for i = 1, 12 do
          local name = "Raider " .. string.char(64 + i) .. "son"
          wow.state.group[#wow.state.group + 1] = name
        end
        local id = owe(2, MAELIS, "1 hour")
        tradeTab()
        press(tradeRows()[1].more)
        pick(ns.Loot.elseMenu, "Everyone at the kill…")
        local words2 = menuWords(ns.Loot.elseMenu)
        assert.equal("Give to someone else", words2[1])
        assert.equal(12, #words2) -- the title, ten names, More names…
        assert.equal("More names…", words2[12])
        pick(ns.Loot.elseMenu, "More names…")
        assert.is_true(#menuWords(ns.Loot.elseMenu) > 2)
        pick(ns.Loot.elseMenu, "More names…") -- past the last page: back to the first
        assert.equal(12, #menuWords(ns.Loot.elseMenu))
        pick(ns.Loot.elseMenu, words2[2])
        local award = ns.Records.Get(ns.Drops.Get(id).key)
        assert.same({ "LOOT_COUNCIL", words2[2] }, { award.method, award.char })
      end)

      it("leaves out the winner and anyone who wasn't at the kill", function()
        local id = owe(4, SEFA, "1 hour", { char = SEFA, user = "sefaoakhollow", method = "SR" })
        local atKill = ns.Drops.AtKill
        ns.Drops.AtKill = function(_, name)
          if name == DORAN then return false end
          return atKill(id, name)
        end
        tradeTab()
        press(tradeRows()[1].more)
        local list = menuWords(ns.Loot.elseMenu)
        assert.is_nil(table.concat(list):find(SEFA, 1, true))
        assert.is_nil(table.concat(list):find(DORAN, 1, true))
        ns.Drops.AtKill = atKill
      end)

      it("keeps a Loot council award Loot council, with no roll", function()
        local id = owe(4, SEFA, "1 hour", { char = SEFA, method = "LOOT_COUNCIL" })
        tradeTab()
        press(tradeRows()[1].more)
        pick(ns.Loot.elseMenu, DORAN)
        local award = ns.Records.Get(ns.Drops.Get(id).key)
        assert.same({ "LOOT_COUNCIL", DORAN, nil }, { award.method, award.char, award.roll })
      end)
    end)
  end)

  describe("the trade pop-up (#230)", function()
    local TRADE = "You may trade this item with players that were also eligible to loot this item"
      .. " for the next %s."
    local function owe(item, char, left)
      local id = hold(item, nil, nil, left and TRADE:format(left) or nil)
      local slot = slots
      wow.click(function()
        assert(ns.Owed.Award(id, { char = char, user = (char:lower():gsub("%s", "")), method = "HR" }))
      end)
      return id, slot
    end
    local function popup()
      wow.advance(1)
      return ns.Loot.tradePopup
    end
    local function itemWords(p)
      local list = {}
      for i, row in ipairs(p.rows) do
        if row:IsShown() then list[i] = { strip(row.name:GetText()), row.right:GetText() } end
      end
      return list
    end
    local function pillOf(p)
      for kind, pill in pairs(p.pills) do
        if pill:IsShown() then return kind, pill.text:GetText() end
      end
    end
    before_each(function() load() end)

    it("puts the owed items in by itself with the add-on's window closed, and says so beside the trade",
      function()
        local id = owe(2, MAELIS, "6 min")
        assert.is_nil(ns.Window.frame)
        wow.openTrade(MAELIS)
        assert.equal(link(2), GetTradePlayerItemLink(1))
        assert.is_nil(ns.Window.frame)
        local p = popup()
        assert.is_true(p:IsShown())
        assert.same({ "placed", "Placed" }, { pillOf(p) })
        assert.equal("Trading with " .. "|cffE8EDF7" .. MAELIS .. "|r", p.title:GetText())
        assert.same({ { "Item 2", "6 min left" } }, itemWords(p))
        assert.equal(ns.Loot.TRADE_WORDS.placed[1], p.text:GetText())
        assert.is_false(p.help:IsShown())
        assert.same({ "ok" }, { p.pills.placed.tone })
        assert.is_true(p:GetHeight() > 60)
        assert.equal(id, p.rows[1].model.id)
        -- It goes with the trade.
        wow.closeTrade(false)
        assert.is_false(p:IsShown())
      end)

    it("sits beside the game's trade window", function()
      _G.TradeFrame = CreateFrame("Frame", "TradeFrame", UIParent)
      owe(2, MAELIS, "6 min")
      wow.openTrade(MAELIS)
      local p = popup()
      assert.same({ "TOPLEFT", _G.TradeFrame, "TOPRIGHT", 8 }, { p.points[1].point, p.points[1].relativeTo,
        p.points[1].relativePoint, p.points[1].x })
      _G.TradeFrame = nil
    end)

    it("lists each copy to place by hand with its bag and slot when the add-on couldn't put it in", function()
      local _, slot = owe(2, MAELIS, "6 min")
      wow.state.tradeRefuses = true
      wow.openTrade(MAELIS)
      assert.is_nil(GetTradePlayerItemLink(1))
      local p = popup()
      assert.same({ "byHand", "Place by hand" }, { pillOf(p) })
      assert.same({ { "Item 2", "Bag 1, slot " .. slot } }, itemWords(p))
      assert.equal("warn", p.rows[1].model.boxed)
      assert.equal(ns.Loot.TRADE_WORDS.byHand[1], p.text:GetText())
      local at = p.rows[1].points[1]
      assert.same({ "TOPLEFT", p, "TOPLEFT", 15 }, { at.point, at.relativeTo, at.relativePoint, at.x })
      assert.equal(36, p.rows[1]:GetHeight())
    end)

    it("warns about an owed copy offered to someone else, and says when they are owed nothing", function()
      local _, slot = owe(2, MAELIS, "6 min")
      wow.openTrade(BRANNOC)
      assert.is_nil(popup())
      wow.tradePut(1, 0, slot)
      local p = popup()
      assert.is_true(p:IsShown())
      assert.same({ "wrong", "Wrong person" }, { pillOf(p) })
      assert.equal("This is owed to " .. MAELIS .. ", not " .. BRANNOC
        .. ". Take it out of the trade, or the award stays open after it.", strip(p.text:GetText()))
      assert.same({ "stop" }, { p.rows[1].model.boxed })
      assert.is_true(p.help:IsShown())
      assert.equal(BRANNOC .. " is owed nothing.", p.help:GetText())
      -- Taking it out clears the warning, and the pop-up goes.
      wow.tradePut(1, nil)
      assert.is_false(popup():IsShown())
    end)

    it("leaves out 'owed nothing' when the partner is owed something, which is placed as well", function()
      local _, slot = owe(2, MAELIS, "6 min")
      owe(3, BRANNOC, "1 hour")
      wow.openTrade(BRANNOC)
      wow.tradePut(2, 0, slot)
      local p = popup()
      assert.same({ "wrong", "Wrong person" }, { pillOf(p) })
      assert.is_false(p.help:IsShown())
      assert.equal(1, #ns.Trade.State().warnings)
    end)

    it("shows no pop-up for a partner owed nothing, and none once the trade is over", function()
      owe(2, MAELIS, "6 min")
      wow.openTrade(BRANNOC)
      assert.is_nil(ns.Loot.tradePopup)
      wow.closeTrade(false)
      assert.is_nil(ns.Loot.tradePopup)
    end)
  end)

  describe("Take all's panel and notes (#297)", function()
    local function panel() return ns.Loot.takePanel end
    local function took(n) for i = 1, n do wow.fire("LOOT_SLOT_CLEARED", i) end end
    local function click(piece) wow.click(function() piece.scripts.OnClick(piece) end) end

    before_each(function() load() end)

    it("shows under the loot window, with the count, while Take all by itself is off", function()
      corpse({ { id = 1 }, { id = 2 }, { id = 3 } })
      local view = ns.Loot.TakeView()
      assert.equal("3 items to your bags", view.caption)
      assert.equal(ns.Loot.TAKE_OFF, view.line)
      assert.is_nil(view.refusal)
      assert.is_true(panel():IsShown())
      assert.equal("3 items to your bags", panel().caption:GetText())
      assert.equal("Take all by itself is off in Settings.", panel().line:GetText())
      assert.equal("Take all", panel().button.label:GetText())
      -- The button calls Take all.
      click(panel().button)
      assert.equal(1, #wow.gives)
      assert.is_false(panel().button:IsEnabled()) -- running: refused with its words
      assert.equal("Take all is already running.", panel().line:GetText())
    end)

    it("is not shown while Take all by itself is on and nothing went wrong", function()
      ns.db.takeAllAuto = true
      corpse({ { id = 1 } })
      assert.is_nil(ns.Loot.TakeView())
      assert.is_true(not panel() or not panel():IsShown())
    end)

    it("shows nothing for a non-loot-master officer, or when nothing qualifies", function()
      wow.state.lootMethod = { "master", 2, 2 }
      corpse({ { id = 1 } })
      assert.is_nil(ns.Loot.TakeView())
      wow.state.lootMethod = { "master", 0, 0 }
      wow.closeLoot()
      corpse({ { id = 1, quality = 1 } })
      assert.is_nil(ns.Loot.TakeView())
    end)

    it("after a failure shows what is left, in the panel, the note and chat (take-all-failed)", function()
      corpse({ { id = 1 }, { id = 2 }, { id = 3 } })
      click(panel().button)
      took(1)
      wow.uiError(_G.ERR_INV_FULL)
      wow.uiError(_G.ERR_INV_FULL)
      local view = ns.Loot.TakeView()
      assert.equal("2 left: bags full", view.caption)
      assert.equal("Your bags are full. Make room, then Take all again.", view.line)
      assert.equal("stop", view.tone)
      assert.is_true(panel().button:IsEnabled())
      local section = open()
      local note = ns.Loot.drawn.takeFailed
      assert.is_true(note:IsShown())
      assert.is_false(ns.Loot.drawn.takeDone:IsShown())
      assert.equal("stop", note.tone)
      assert.equal("Took 1 of 3 items from Anetheron. 2 are still on the corpse: your bags are full."
        .. " Make room, then choose Take all again.", note.text:GetText())
      assert.truthy(table.concat(wow.printed, "\n"):find(
        "Bureaucracy:|r Took 1 of 3 items from Anetheron. 2 are still on the corpse: your bags are full.",
        1, true))
      -- The window opened by itself on Drops, and the two copies left stay out of its list.
      assert.is_true(ns.Window.frame:IsShown())
      assert.equal("loot", ns.Window.Section())
      assert.is_true(section.frame:IsShown())
      for _, row in ipairs(ns.Loot.Rows()) do assert.equal(1, row.item) end
    end)

    it("after Take all ran, opens the window on Drops with the done note; OK dismisses it", function()
      ns.db.takeAllAuto = true
      corpse({ { id = 1 }, { id = 2 } })
      took(2)
      assert.is_true(ns.Window.frame:IsShown())
      assert.equal("drops", ns.Loot.Tab())
      local note = ns.Loot.drawn.takeDone
      assert.is_true(note:IsShown())
      assert.equal("info", note.tone)
      assert.equal("Took 2 items from Anetheron. Award them here, or close this window and award them later.",
        strip(note.text:GetText()))
      assert.equal("OK", note.button.text:GetText())
      assert.truthy(table.concat(wow.printed, "\n"):find(
        "Took 2 items from Anetheron. The window is open to award them.", 1, true))
      click(note.button)
      assert.is_false(note:IsShown())
    end)

    it("leaves the window shut after Take all when that is turned off", function()
      ns.db.takeAllAuto = true
      ns.db.takeAllOpen = false
      corpse({ { id = 1 } })
      took(1)
      assert.is_true(not ns.Window.frame or not ns.Window.frame:IsShown())
      local said = table.concat(wow.printed, "\n")
      assert.truthy(said:find("Took 1 item from Anetheron.", 1, true))
      assert.is_nil(said:find("window is open", 1, true))
      open()
      assert.is_true(ns.Loot.drawn.takeDone:IsShown()) -- the note waits for the window
    end)

    it("says master loot is off, and shows no panel (loot-by-hand)", function()
      wow.state.lootMethod = { "group", 0, 0 }
      corpse({ { id = 1 } })
      assert.is_nil(ns.Loot.TakeView())
      open()
      local note = ns.Loot.drawn.byHand
      assert.is_true(note:IsShown())
      assert.equal("Master loot is off, so Take all can't run. Loot the items yourself: each shows here once"
        .. " it's in your bags, ready to award.", note.text:GetText())
      wow.closeLoot()
      assert.is_false(ns.Loot.drawn.byHand:IsShown())
    end)

    it("says master loot is off even while an earlier success note waits", function()
      ns.db.takeAllAuto = true
      corpse({ { id = 1 } })
      took(1)
      wow.closeLoot()
      wow.state.lootMethod = { "group", 0, 0 }
      corpse({ { id = 2 } })
      open()
      assert.is_true(ns.Loot.drawn.takeDone:IsShown())
      assert.is_true(ns.Loot.drawn.byHand:IsShown())
    end)

    it("shows a boss fight's refusal in the panel and can run once it ends", function()
      corpse({ { id = 1 } })
      wow.bossFight(true)
      local view = ns.Loot.TakeView()
      assert.equal("Take all can't run: a boss fight is on.", view.line)
      assert.equal("A boss fight is on.", view.refusal)
      assert.is_false(panel().button:IsEnabled())
      assert.same({}, wow.gives)
      wow.bossFight(false)
      assert.is_true(panel().button:IsEnabled())
      assert.equal("Take all by itself is off in Settings.", panel().line:GetText())
    end)

    it("keeps the panel for a boss fight even with Take all by itself on, until it is dealt with", function()
      ns.db.takeAllAuto = true
      wow.bossFight(true)
      corpse({ { id = 1 } })
      assert.equal("A boss fight is on.", ns.Loot.TakeView().refusal)
      assert.same({}, wow.gives)
      wow.bossFight(false)
      assert.is_true(panel():IsShown())
      assert.is_true(panel().button:IsEnabled())
      click(panel().button)
      assert.equal(1, #wow.gives)
      wow.closeLoot()
      assert.is_false(panel():IsShown())
      corpse({ { id = 2 } }) -- a later corpse runs by itself, so the panel is not kept for it
      assert.equal(2, #wow.gives)
      assert.is_false(panel():IsShown())
    end)

    it("redraws the panel when the setting or the run's selection changes", function()
      corpse({ { id = 1 } })
      assert.is_true(panel():IsShown())
      ns.TakeAll.SetAuto(true)
      assert.is_false(panel():IsShown())
      ns.TakeAll.SetAuto(false)
      assert.is_true(panel():IsShown())
      assert(ns.Selection.ChooseOff())
      ns.UI.RefreshSync()
      assert.is_false(panel():IsShown())
    end)

    it("wraps a long reason in the panel, which hangs under the game's loot window", function()
      _G.LootFrame = CreateFrame("Frame", "LootFrame", UIParent)
      corpse({ { id = 1 } })
      click(panel().button)
      wow.uiError(_G.ERR_ITEM_MAX_COUNT)
      wow.advance(1)
      local p = panel()
      assert.equal("1 left: unique item already held", p.caption:GetText())
      assert.equal(230 - 2 - 20 - p.button:GetWidth() - 8, p.caption:GetWidth())
      assert.same({ "TOPLEFT", "BOTTOMLEFT" }, { p.points[1].point, p.points[1].relativePoint })
      assert.equal(_G.LootFrame, p.points[1].relativeTo)
      _G.LootFrame = nil
    end)

    it("shows no panel and no note when this isn't a guild run", function()
      assert(ns.Selection.ChooseOff())
      corpse({ { id = 1 } })
      assert.is_nil(ns.Loot.TakeView())
      assert.is_false(ns.Loot.State().byHand == true)
    end)
  end)
end)
