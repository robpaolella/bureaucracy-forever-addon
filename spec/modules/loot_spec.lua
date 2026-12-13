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
  local function hold(item, corpse, index)
    local id = assert(ns.Drops.Record({ item = item, link = link(item), corpse = corpse or "c1",
      index = index or 1 }))
    assert(ns.Drops.Take(id))
    slots = slots + 1
    wow.setBag(0, slots, { id = item, link = link(item), guid = "g" .. slots })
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
      assert.is_false(loot.tabs.segments[2].count:IsShown())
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

    it("shows To trade, Awards and Reserves as empty until their builds", function()
      load()
      hold(1)
      local section = open()
      for _, key in ipairs({ "trade", "awards", "reserves" }) do
        local segment = ns.Loot.drawn.tabs.segments[({ trade = 2, awards = 3, reserves = 4 })[key]]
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
      return list
    end
    -- Item 1 drops from both bosses, so a copy of it has no boss.
    local BOTH = { bosses = {
      { id = "b_anetheron", name = "Anetheron", trash = false, items = { 1, 2, 3, 4, 5, 6, 7 } },
      { id = "b_kazrogal", name = "Kaz'rogal", trash = false, items = { 1, 8 } },
    } }

    it("shows Award on one winner, only Disenchant/bank on a roll-off, right-aligned 6 apart", function()
      load()
      for _, item in ipairs({ 1, 2, 3, 4, 6 }) do hold(item) end
      open()
      local rows = drawn()
      assert.same({ "Award", "Disenchant/bank" }, words(rows[1]))
      assert.same({ "Award", "Disenchant/bank" }, words(rows[2]))
      assert.same({ "Disenchant/bank" }, words(rows[3]))
      assert.same({ "Disenchant/bank" }, words(rows[4]))
      assert.same({ "Disenchant/bank" }, words(rows[5]))
      local award, db = rows[1].award, rows[1].db
      assert.equal("primary", award.kind)
      assert.equal("secondary", db.kind)
      assert.is_true(award.small and db.small)
      assert.same({ "RIGHT", rows[1], "TOPRIGHT", -10 }, { db.points[1].point, db.points[1].relativeTo,
        db.points[1].relativePoint, db.points[1].x })
      assert.equal(("Disenchant/bank"):len() * 6 + 20, db:GetWidth())
      assert.equal(-10 - db:GetWidth() - 6, award.points[1].x)
      assert.is_true(award:IsEnabled())
    end)

    it("greys Disenchant/bank until a pick is remembered, then names the pick in its tooltip", function()
      load()
      hold(1)
      open()
      local db = drawn()[1].db
      assert.is_false(db:IsEnabled())
      assert.equal("Choose who gets disenchant/bank items first.", db.reason)
      assert.equal("tooltip", db.reasonIn)
      assert.same({ ns.Kit.Color("fg-3") }, { unpack(db.label.textColor, 1, 3) })
      assert.same({ nil, "not ready" }, { ns.Loot.Act(ns.Loot.Rows()[1].key, "db") })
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
      assert.same({ "Award", "Disenchant/bank" }, words(rows[1]))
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
      assert.same({ "Pick the copy", "Disenchant/bank" }, words(row))
      assert.is_true(row.pick:IsEnabled())
      assert.is_false(row.db:IsEnabled())
      assert.equal("Pick which copy it is first.", row.db.reason)
      assert(ns.Loot.Pick(a, "gA"))
      wow.advance(1)
      row = drawn()[1]
      assert.same({ "Award", "Disenchant/bank" }, words(row))
      assert.is_true(row.db:IsEnabled())
    end)

    it("leaves roll-offs to the old pop-up at the corpse, unchanged", function()
      load()
      corpse({ { id = 3 }, { id = 6 } })
      open()
      assert.same({ "Disenchant/bank" }, words(drawn()[1]))
      local model = assert(ns.Popup.Build())
      assert.same({ "roll", "Call roll (2)", true }, { model.rows[1].buttons[1].action,
        model.rows[1].buttons[1].text, model.rows[1].buttons[1].enabled })
      assert.equal("openroll", model.rows[2].buttons[1].action)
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
end)
