-- The Loot section's sub-tabs and Drops list (#229), as design B draws them (design/213-loot,
-- revision 1): which copies are listed, each copy's answer from the rules, and the list's states.
local wow = require("spec.support.wow")
local OPEN_SUFFIX = ": /roll for main spec, /roll 99 for off spec"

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
    wow.setBag(math.floor((slots - 1) / 16), (slots - 1) % 16 + 1,
      { id = item, link = link(item), guid = "g" .. slots, trade = trade })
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

    it("shows Awards with no awards as empty, and Reserves when no raid is chosen", function()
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

  describe("the council line at the right of the sub-tabs (#248)", function()
    local function tick(seconds)
      for _ = 1, seconds do
        wow.state.time = wow.state.time + 1
        wow.advance(1)
      end
    end

    it("says Council: none, with Change for the loot master, until a council is set", function()
      load()
      local loot = (open() and ns.Loot.drawn)
      assert.same({ "Council: none", true, true }, { loot.council:GetText(), loot.council:IsShown(),
        loot.change:IsShown() })
      assert.same({ text = "Council: none", change = true }, ns.Loot.CouncilLine())
    end)

    it("counts the council held, and Change opens the Loot council window", function()
      load()
      assert.is_true(ns.Council.Set({ CORWIN, MAELIS }))
      tick(6)
      local loot = (open() and ns.Loot.drawn)
      assert.equal("Council: 3", loot.council:GetText())
      -- Change at the right end of the sub-tabs' row, the count to its left.
      local change, tabs = loot.change.points[1], loot.tabs.points[1]
      assert.same({ "TOPRIGHT", loot.body, 0 }, { change.point, change.relativeTo, change.x })
      assert.equal(tabs.y - 2, change.y) -- centred on the 28-high sub-tabs
      local count = loot.council.points[1]
      assert.same({ "RIGHT", loot.body, -(loot.change:GetWidth() + 8), tabs.y - 14 },
        { count.point, count.relativeTo, count.x, count.y })
      assert.is_nil(ns.StartQuestion.Changing())
      wow.click(function() loot.change.scripts.OnClick(loot.change) end)
      assert.is_not_nil(ns.StartQuestion.Changing())
      assert.same({ ME, CORWIN, MAELIS }, ns.Council.Members())
    end)

    it("shows other officers the count without Change", function()
      load()
      ns.Council.Set({ CORWIN })
      tick(6)
      wow.state.lootMethod = { "master", 1, 0 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      local loot = (open() and ns.Loot.drawn)
      assert.same({ true, false }, { loot.council:IsShown(), loot.change:IsShown() })
      assert.is_false(ns.Loot.CouncilLine().change)
    end)

    it("is left out when it is not a guild run, or no raid is loaded", function()
      load()
      ns.Selection.ChooseOff()
      local loot = (open() and ns.Loot.drawn)
      assert.same({ false, false }, { loot.council:IsShown(), loot.change:IsShown() })
      assert.is_nil(ns.Loot.CouncilLine())
    end)
  end)

  describe("Announce loot (#382)", function()
    local function lines()
      local list = {}
      for _, m in ipairs(wow.sent) do list[#list + 1] = m.text end
      return list
    end
    local function press(loot)
      wow.click(function() loot.announce.scripts.OnClick(loot.announce) end)
    end
    local function tick(seconds)
      for _ = 1, seconds do
        wow.state.time = wow.state.time + 1
        wow.advance(1)
      end
    end
    before_each(function() load() end)

    it("posts a header and each copy with its reserves, packed into lines under 255 bytes", function()
      for _, item in ipairs({ 1, 2, 3, 4, 5, 6 }) do hold(item) end
      local loot = (open() and ns.Loot.drawn)
      assert.is_true(loot.announce:IsShown())
      press(loot)
      local expected = link(1) .. " (SR: " .. CORWIN .. "); " .. link(2) .. " (HR: " .. MAELIS .. "); "
        .. link(3) .. " (HR: Wilhelminaar Thistlewoode, Ivo Marchbank); " .. link(4) .. " (SR: " .. SEFA
        .. ", " .. TESSALY .. ", " .. DORAN .. "); " .. link(5) .. " (HR: " .. ME .. "); " .. link(6)
      local sent = lines()
      assert.equal("Loot to hand out (6):", sent[1])
      assert.equal(expected, table.concat(sent, "; ", 2))
      for _, line in ipairs(sent) do assert.is_true(#line <= 255) end
      assert.equal("RAID", wow.sent[1].channel)
    end)

    it("keeps every line within 255 bytes for many copies and long names", function()
      local n = 40
      for item = 1, n do hold(item) end
      for _, line in ipairs(ns.Loot.AnnounceLines()) do assert.is_true(#line <= 255) end
      assert.is_true(#ns.Loot.AnnounceLines() > 2)
    end)

    it("stops at 8 lines with ... and N more on the last", function()
      for item = 1, 60 do hold(item) end
      local out = ns.Loot.AnnounceLines()
      assert.equal(8, #out)
      assert.equal("Loot to hand out (60):", out[1])
      local n = out[8]:match("%.%.%. and (%d+) more$")
      assert.is_truthy(n)
      local shown = 0
      for i = 2, 8 do
        for _ in out[i]:gmatch("|Hitem:") do shown = shown + 1 end
      end
      assert.equal(60, shown + tonumber(n))
      for _, line in ipairs(out) do assert.is_true(#line <= 255) end
    end)

    it("cuts a long soft reserve roll-off list as the row's answer does", function()
      local many = {}
      for i = 1, 7 do many[i] = holder("Player" .. i .. " Name", "SR")
        table.insert(wow.state.group, many[i].char)
      end
      load({ reserves = { [1] = many }, generated = 1791990100 })
      hold(1)
      local out = table.concat(ns.Loot.AnnounceLines(), "; ", 2)
      assert.equal(link(1) .. " (SR: Player1 Name, Player2 Name and 5 more)", out)
    end)

    it("lists a copy of an item once per copy", function()
      hold(7)
      hold(7, "c1", 2)
      local out = ns.Loot.AnnounceLines()
      local count = 0
      for _ in table.concat(out):gmatch("|Hitem:7:") do count = count + 1 end
      assert.equal(2, count)
    end)

    it("starts the lines with [Practice] in practice mode", function()
      hold(1)
      ns.SetPractice(true)
      local out = ns.Loot.AnnounceLines()
      assert.is_true(#out >= 2)
      for _, line in ipairs(out) do
        assert.equal("[Practice] ", line:sub(1, 11))
        assert.is_true(#line <= 255)
      end
    end)

    it("is greyed with its reason when nothing waits, in a boss fight or not a guild run", function()
      local loot = (open() and ns.Loot.drawn)
      assert.equal(ns.Loot.ANNOUNCE_NOTHING, ns.Loot.AnnounceReason())
      assert.is_false(loot.announce:IsEnabled())
      assert.equal(ns.Loot.ANNOUNCE_NOTHING, loot.announce.reason)
      hold(1)
      wow.bossFight(true)
      wow.advance(1)
      assert.equal(ns.Loot.ANNOUNCE_FIGHT, ns.Loot.AnnounceReason())
      press(loot)
      assert.same({}, lines())
      wow.bossFight(false)
      wow.advance(1)
      assert.is_nil(ns.Loot.AnnounceReason())
      ns.Selection.ChooseOff()
      assert.equal(ns.Loot.ANNOUNCE_QUIET, ns.Loot.AnnounceReason())
    end)

    it("is shown on Drops only, and for the loot master only", function()
      hold(1)
      local loot = (open() and ns.Loot.drawn)
      assert.is_true(loot.announce:IsShown())
      ns.Loot.SelectTab("trade")
      wow.advance(1)
      assert.is_false(loot.announce:IsShown())
      ns.Loot.SelectTab("drops")
      wow.advance(1)
      assert.is_true(loot.announce:IsShown())
      wow.state.lootMethod = { "master", 1, 0 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      wow.advance(1)
      assert.is_false(loot.announce:IsShown())
      assert.equal(ns.Loot.ONLY_LM, ns.Loot.AnnounceReason())
    end)

    it("counts a line the game blocks (ADDON_ACTION_BLOCKED) as refused too", function()
      for item = 1, 40 do hold(item) end
      local loot = (open() and ns.Loot.drawn)
      local total = #ns.Loot.AnnounceLines()
      local chat = C_ChatInfo
      local original, calls = chat.SendChatMessage, 0
      rawset(chat, "SendChatMessage", function(...)
        calls = calls + 1
        if calls == 2 then return wow.fire("ADDON_ACTION_BLOCKED", wow.addonName, "SendChatMessage") end
        return original(...)
      end)
      press(loot)
      assert.equal(1, #wow.sent)
      assert.equal(("Posted 1 of %d lines: the game refused the rest."):format(total), ns.Loot.AnnounceNote())
      rawset(chat, "SendChatMessage", original)
      press(loot)
      assert.equal(1 + total, #wow.sent)
    end)

    it("sits left of the council line, and the row still fits", function()
      hold(1)
      ns.Council.Set({ CORWIN, MAELIS })
      tick(6)
      local loot = (open() and ns.Loot.drawn)
      local a, c = loot.announce.points[1], loot.council.points[1]
      assert.same({ "TOPRIGHT", loot.body }, { a.point, a.relativeTo })
      local councilLeft = loot.change:GetWidth() + 8 + loot.council:GetWidth()
      assert.equal(-(councilLeft + 8), a.x)
      assert.same({ "RIGHT", -(loot.change:GetWidth() + 8) }, { c.point, c.x })
      local used = loot.tabs:GetWidth() + councilLeft + 8 + loot.announce:GetWidth()
      assert.is_true(used <= loot.body:GetWidth())
    end)

    it("refuses a second click within 10 seconds, and posts again after", function()
      hold(1)
      local loot = (open() and ns.Loot.drawn)
      press(loot)
      local first = #wow.sent
      assert.is_true(first > 0)
      press(loot)
      assert.equal(first, #wow.sent)
      assert.equal(ns.Loot.ANNOUNCE_AGAIN, ns.Loot.AnnounceNote())
      wow.advance(1)
      assert.is_true(loot.announceNote:IsShown())
      tick(11)
      press(loot)
      assert.equal(first * 2, #wow.sent)
      assert.is_nil(ns.Loot.AnnounceNote())
    end)

    it("stops at a refused line, says so, and doesn't hold the next click back", function()
      for item = 1, 40 do hold(item) end
      local loot = (open() and ns.Loot.drawn)
      local total = #ns.Loot.AnnounceLines()
      local chat = C_ChatInfo
      local original, calls = chat.SendChatMessage, 0
      rawset(chat, "SendChatMessage", function(...)
        calls = calls + 1
        if calls == 3 then error("refused") end
        return original(...)
      end)
      press(loot)
      assert.equal(2, #wow.sent)
      assert.equal(("Posted 2 of %d lines: the game refused the rest."):format(total), ns.Loot.AnnounceNote())
      rawset(chat, "SendChatMessage", original)
      press(loot)
      assert.equal(2 + total, #wow.sent)
    end)
  end)

  describe("Add an item (#386)", function()
    local TRADE = "You may trade this item with players that were also eligible to loot this item"
      .. " for the next %s."
    local function press(button)
      wow.click(function() button.scripts.OnClick(button) end)
      wow.advance(1)
    end
    local function pick(menu, n)
      wow.click(function() menu.rows[n].scripts.OnClick(menu.rows[n]) end)
      wow.advance(1)
    end
    local function texts(menu)
      local list = {}
      for _, row in ipairs(menu.rows) do list[#list + 1] = strip(row.text:GetText()) end
      return list
    end
    -- A copy in the bags no drop holds: epic, tradeable, with its own id.
    local function loose(slot, item, guid, trade)
      wow.setBag(2, slot, { id = item, link = link(item), guid = guid, quality = 4,
        trade = TRADE:format(trade or "1 hour 52 min") })
      wow.advance(1)
    end

    it("sits left of Announce loot on Drops, for the loot master, greyed with its reason", function()
      load()
      local loot = (open() and ns.Loot.drawn)
      assert.is_true(loot.add:IsShown())
      -- Left of Announce loot, on the sub-tabs' row.
      local add, announce = loot.add.points[1], loot.announce.points[1]
      assert.same({ "TOPRIGHT", loot.body, announce.y }, { add.point, add.relativeTo, add.y })
      assert.equal(announce.x - loot.announce:GetWidth() - 8, add.x)
      assert.is_true(loot.add:IsEnabled())
      assert.equal("Add an item", loot.add.label:GetText())
      assert.is_nil(ns.Loot.AddReason())
      wow.bossFight(true)
      wow.advance(1)
      assert.is_false(loot.add:IsEnabled())
      assert.equal(ns.Loot.ADD_FIGHT, loot.add.reason)
      wow.bossFight(false)
      wow.advance(1)
      assert.is_true(loot.add:IsEnabled())
      ns.db.practice = true
      ns.Window.Refresh()
      wow.advance(1)
      assert.equal(ns.Loot.ADD_PRACTICE, loot.add.reason)
      ns.db.practice = nil
      ns.Selection.ChooseOff()
      assert.equal(ns.Loot.ADD_QUIET, ns.Loot.AddReason())
      ns.Loot.SelectTab("trade")
      wow.advance(1)
      assert.is_false(loot.add:IsShown())
      ns.Loot.SelectTab("drops")
      wow.state.lootMethod = { "master", 1, 0 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      wow.advance(1)
      assert.is_false(loot.add:IsShown())
      assert.equal(ns.Loot.ONLY_LM, ns.Loot.AddReason())
    end)

    it("is greyed with no raid chosen", function()
      open()
      assert.equal(ns.Loot.ADD_NO_RAID, ns.Loot.AddReason())
    end)

    it("lists the bag copies with their time left, or one greyed line", function()
      load()
      local loot = (open() and ns.Loot.drawn)
      press(loot.add)
      local menu = ns.Loot.addMenu
      assert.is_true(menu:IsShown())
      assert.same({ "Nothing in your bags to add." }, texts(menu))
      assert.equal("disabled", menu.rows[1].state)
      hold(3) -- a copy a drop holds isn't listed
      loose(1, 2, "b1")
      loose(2, 6, "b2", "25 min")
      press(loot.add)
      menu = ns.Loot.addMenu
      assert.same({ "Item 2", "Item 6" }, texts(menu))
      assert.same({ "1 h 52 min left", "25 min left" },
        { menu.rows[1].sub:GetText(), menu.rows[2].sub:GetText() })
    end)

    it("adds the chosen copy as a held drop, awarded and traded like any other", function()
      load()
      loose(1, 2, "b1")
      local loot = (open() and ns.Loot.drawn)
      press(loot.add)
      pick(ns.Loot.addMenu, 1)
      assert.same({}, ns.Drops.List()) -- the boss is asked first
      pick(ns.Loot.bossMenu, 2)
      local rows = ns.Loot.Rows()
      assert.equal(1, #rows)
      local d = ns.Drops.Get(rows[1].drop)
      assert.same({ "held", "b1", "b_anetheron", "raid00001" }, { d.state, d.copy, d.boss, d.raid })
      assert.same({ "hr", { MAELIS } }, { rows[1].kind, rows[1].names })
      -- Nobody's group at the kill is known: no one is greyed in the award menu.
      assert.same({}, ns.Loot.AwardList(rows[1].key, "else").away)
      press(drawn()[1].award)
      assert.same({ "owed", MAELIS }, { ns.Drops.Get(d.id).state, ns.Drops.Get(d.id).char })
      local trade = ns.Loot.TradeRows()
      assert.same({ 1, d.id, MAELIS }, { #trade, trade[1].drop, trade[1].char })
      press(loot.add)
      assert.same({ "Nothing in your bags to add." }, texts(ns.Loot.addMenu))
    end)

    it("asks which boss first, and adds nothing once it is no longer a guild run", function()
      load()
      loose(1, 1, "b1")
      local loot = (open() and ns.Loot.drawn)
      press(loot.add)
      pick(ns.Loot.addMenu, 1)
      assert.same({}, ns.Drops.List())
      local menu = ns.Loot.bossMenu
      assert.is_true(menu:IsShown())
      assert.same({ "Which boss dropped this?", "Anetheron", "Kaz'rogal" },
        { menu.rows[1].text:GetText(), menu.rows[2].text:GetText(), menu.rows[3].text:GetText() })
      ns.Selection.ChooseOff()
      pick(menu, 3)
      assert.same({}, ns.Drops.List())
      assert.equal(ns.Loot.ADD_QUIET, ns.Loot.AddNote())
      assert(ns.Selection.ChooseRaid("raid00001"))
      wow.advance(1)
      press(loot.add)
      pick(ns.Loot.addMenu, 1)
      pick(ns.Loot.bossMenu, 3)
      local list = ns.Drops.List()
      assert.same({ 1, "b_kazrogal", "held" }, { #list, list[1].boss, list[1].state })
      assert.equal(1, #ns.Loot.Rows())
      assert.is_nil(ns.Loot.AddNote())
    end)

    it("refuses with a note a copy that left the bags, or the same copy twice", function()
      load()
      loose(1, 2, "b1")
      local loot = (open() and ns.Loot.drawn)
      press(loot.add)
      local menu = ns.Loot.addMenu
      wow.setBag(2, 1, nil) -- traded or sold while the menu was open
      wow.advance(1)
      pick(menu, 1)
      assert.same({}, ns.Drops.List())
      assert.equal(ns.Loot.ADD_REFUSALS.gone, ns.Loot.AddNote())
      assert.is_true(loot.addNote:IsShown())
      loose(3, 2, "b1") -- back, in another slot: found again by its id
      assert(ns.Loot.Add("b1", "b_anetheron"))
      assert.is_nil(ns.Loot.AddNote())
      assert.same({ nil, "already" }, { ns.Loot.Add("b1") })
      assert.same({ nil, "already" }, { ns.Loot.Add("b1", "b_anetheron") })
      assert.equal(ns.Loot.ADD_REFUSALS.already, ns.Loot.AddNote())
      assert.equal(1, #ns.Drops.List())
      ns.Loot.SelectTab("trade")
      assert.is_nil(ns.Loot.AddNote())
    end)

    it("says when the bags can't be read", function()
      load()
      wow.state.bagsUnread = true
      assert.same({ items = {}, empty = ns.Loot.ADD_UNREAD }, ns.Loot.AddList())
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

    it("for a member who isn't the loot master: the members' part, not this list", function()
      wow.state.lootMethod = { "master", nil, 2 }
      corpse({ { id = 1 } })
      local section = open()
      assert.is_false(ns.Loot.drawn.body:IsShown())
      assert.is_true(ns.MembersLoot.drawn.body:IsShown())
      assert.is_false(section.empty:IsShown())
    end)

    it("for the loot master in members' mode: Window's empty state under this list", function()
      wow.state.lootMethod = { "master", 0, 0 }
      local section = open()
      assert.is_true(ns.Loot.drawn.body:IsShown())
      assert.is_false(ns.MembersLoot.drawn.body:IsShown())
      assert.is_true(section.empty:IsShown())
      assert.equal(ns.Window.EMPTY.lootMember[2], section.empty.sentence:GetText())
    end)

    describe("for another officer (#310)", function()
      local AT = 1792001100
      local function B(sid, copy, copies, item, answer, names, at)
        return ("B;%s;%d/%d;%d;SHY001;%d;Anetheron;%d;%s;%s"):format(sid, copy, copies, at or AT, at or AT,
          item, answer, names or "")
      end
      local function R(sid, copy, rev, outcome)
        if outcome == "A" then
          return ("R;%s;%d;%d;A;HR;;%s;k%d"):format(sid, copy, rev, MAELIS, rev)
        end
        return ("R;%s;%d;%d;N;;;;"):format(sid, copy, rev)
      end
      local function send(body, sender)
        wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, "RAID", sender or CORWIN)
      end
      local function setup()
        load()
        wow.state.lootMethod = { "master", nil, 2 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
      end

      it("shows the note in design B's words, and the empty state with no session yet", function()
        setup()
        local section = open()
        local loot = ns.Loot.drawn
        assert.is_true(loot.viewer:IsShown())
        assert.equal(CORWIN .. " is the loot master. You see what they see; only they can award.",
          loot.viewer.text:GetText())
        assert.is_false(loot.notOfficer:IsShown())
        assert.equal(0, #drawn())
        assert.is_true(section.empty:IsShown())
      end)

      it("lists the loot master's drops read-only, answered as theirs, every button greyed", function()
        setup()
        send(B("s7k2m4", 1, 1, 2, "HR", MAELIS))
        send(B("s7k2m4", 1, 2, 4, "SR", SEFA .. "," .. TESSALY, AT)) -- same copy number: older rev, ignored
        send(B("s7k2m4", 2, 2, 4, "SR", SEFA .. "," .. TESSALY))
        send(B("s7k2m4", 3, 3, 4, "OPEN"))
        open()
        local rows = ns.Loot.ViewerRows()
        assert.same({ "hr", "srroll", "open" }, { rows[1].kind, rows[2].kind, rows[3].kind })
        assert.same({ "Hard reserve: " .. MAELIS .. ". Award?",
          "Soft reserve roll-off: " .. SEFA .. " and " .. TESSALY .. ".", "Nobody reserved it. Open roll?" },
          { ns.Loot.Answer(rows[1]), ns.Loot.Answer(rows[2]), ns.Loot.Answer(rows[3]) })
        assert.equal("Anetheron", rows[1].boss)
        assert.same({ "Copy 1 of 2", "Copy 2 of 2" }, { rows[2].copy, rows[3].copy })
        local shown = drawn()
        assert.equal(3, #shown)
        for _, row in ipairs(shown) do
          for _, button in ipairs(row.actions) do
            assert.equal(ns.Loot.ONLY_LM, button.reason)
          end
        end
        assert.is_false(ns.Loot.takePanel ~= nil and ns.Loot.takePanel:IsShown())
      end)

      it("drops a copy awarded, brings it back on an undo, and drops an ended session's copies", function()
        setup()
        send(B("s7k2m4", 1, 1, 2, "HR", MAELIS))
        send(B("s7k2m5", 1, 1, 3, "OPEN", nil, AT + 10))
        open()
        assert.equal(2, #drawn())
        send(R("s7k2m4", 1, AT + 5, "A"))
        assert.equal(1, #drawn())
        send(R("s7k2m4", 1, AT + 6, "N"))
        assert.equal(2, #drawn())
        ns.SessionStore.End(CORWIN, "s7k2m5")
        assert.equal(1, #drawn())
      end)

      it("shows nothing from a session of anyone but the game-named loot master", function()
        setup()
        send(B("s7k2m4", 1, 1, 2, "HR", MAELIS), MAELIS)
        open()
        assert.equal(0, #drawn())
        assert.same({}, ns.Loot.ViewerRows())
      end)

      it("changes loot master: the earlier one's rows go", function()
        setup()
        send(B("s7k2m4", 1, 1, 2, "HR", MAELIS))
        open()
        assert.equal(1, #drawn())
        wow.state.lootMethod = { "master", nil, 3 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        assert.equal(0, #ns.Loot.ViewerRows())
      end)
    end)

    it("for an officer when the loot master isn't one: the warn note and Nothing to show", function()
      load()
      wow.state.lootMethod = { "master", nil, 4 }
      corpse({ { id = 1 } })
      local section = open()
      local loot = ns.Loot.drawn
      assert.is_true(loot.notOfficer:IsShown())
      assert.is_false(loot.viewer:IsShown())
      assert.equal(WARN .. BRANNOC .. " is the loot master but isn't an officer or Raid Lead.|r"
        .. " Their awards aren't recorded or sent to the site. Ask the raid leader to make an officer or Raid"
        .. " Lead the loot master.",
        loot.notOfficer.text:GetText())
      assert.is_true(section.empty:IsShown())
      assert.equal("Nothing to show", section.empty.title:GetText())
      assert.equal(BRANNOC .. " isn't an officer or Raid Lead, so their drops, awards and trades don't reach"
        .. " your add-on.",
        section.empty.sentence:GetText())
      assert.equal("0", loot.tabs.segments[1].count:GetText())
      assert.equal("Loot master: " .. BRANNOC .. " (not an officer or Raid Lead)",
        strip(section.master:GetText()))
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
      for _, key in ipairs({ "pick", "award", "council", "db" }) do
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

    it("shows Award on one winner, Loot council, Disenchant/bank and More, right-aligned 6 apart",
      function()
      load()
      for _, item in ipairs({ 1, 2, 3, 4, 6 }) do hold(item) end
      open()
      local rows = drawn()
      assert.same({ "Award", "Loot council", "Disenchant/bank", "More" }, words(rows[1]))
      assert.same({ "Award", "Loot council", "Disenchant/bank", "More" }, words(rows[2]))
      assert.same({ "Loot council", "Disenchant/bank", "More" }, words(rows[3]))
      assert.same({ "Loot council", "Disenchant/bank", "More" }, words(rows[4]))
      assert.same({ "Loot council", "Disenchant/bank", "More" }, words(rows[5]))
      local award, council, db, more = rows[1].award, rows[1].council, rows[1].db, rows[1].more
      assert.equal("secondary", council.kind)
      assert.equal("primary", award.kind)
      assert.equal("secondary", db.kind)
      assert.equal("quiet", more.kind)
      assert.is_true(award.small and db.small and more.small)
      assert.same({ "RIGHT", rows[1], "TOPRIGHT", -10 }, { more.points[1].point, more.points[1].relativeTo,
        more.points[1].relativePoint, more.points[1].x })
      assert.equal(28, more:GetWidth())
      assert.equal(-10 - 28 - 6, db.points[1].x)
      assert.equal(("Disenchant/bank"):len() * 6 + 20, db:GetWidth())
      assert.equal(-10 - 28 - 6 - db:GetWidth() - 6, council.points[1].x)
      assert.equal(-10 - 28 - 6 - db:GetWidth() - 6 - council:GetWidth() - 6, award.points[1].x)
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
      assert.same({ "Award", "Loot council", "Disenchant/bank", "More" }, words(rows[1]))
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
      wow.fire("CHAT_MSG_ADDON", "BFSESS1", ("B;s7k2m4;1/1;%d;SHY001;%d;Anetheron;2;HR;%s"):format(1792001100,
        1792001100, MAELIS), "RAID", CORWIN)
      open()
      local row = drawn()[1]
      for _, button in ipairs({ row.award, row.db }) do
        assert.is_false(button:IsEnabled())
        assert.equal("Only the loot master can award.", button.reason)
      end
      assert.same({ nil, "changed" }, { ns.Loot.Act(ns.Loot.ViewerRows()[1].key, "award") })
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
      assert.same({ "Pick the copy", "Loot council", "Disenchant/bank", "More" }, words(row))
      assert.is_true(row.pick:IsEnabled())
      assert.is_false(row.db:IsEnabled())
      assert.equal("Pick which copy it is first.", row.db.reason)
      assert(ns.Loot.Pick(a, "gA"))
      wow.advance(1)
      row = drawn()[1]
      assert.same({ "Award", "Loot council", "Disenchant/bank", "More" }, words(row))
      assert.is_true(row.db:IsEnabled())
    end)

    it("leaves roll-offs to the old pop-up at the corpse, unchanged", function()
      load()
      corpse({ { id = 3 }, { id = 6 } })
      open()
      assert.same({ "Loot council", "Disenchant/bank", "More" }, words(drawn()[1]))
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
      -- A menu floats past its row's edges, so nothing above it may cut it off (#380).
      local function whole(menu)
        assert.is_nil(wow.clippedBy(menu))
        assert.equal(ns.Window.frame, menu:GetParent())
        assert.same({ "FULLSCREEN_DIALOG", "HIGH" }, { menu.strata, ns.Window.frame.strata })
      end
      local function choose(menu, name)
        whole(menu)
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
        assert.same({ "Award to someone else", "Start an open roll instead",
          "Leave it for now | stays in Drops" }, menuWords(menu))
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

      it("draws the award menu whole on the window from both entry points, and a name acts (#380)", function()
        for i = 1, 20 do wow.state.group[#wow.state.group + 1] = "Raider " .. string.char(64 + i) .. "son" end
        load()
        local first = hold(6)
        local second = hold(4)
        hold(2)
        open()
        -- The list's section cuts off what it holds; the menus are made outside it.
        assert.truthy(wow.clippedBy(drawn()[1].db))
        -- Disenchant/bank with no pick, from the first row: a long, scrolling menu.
        press(drawn()[1].db)
        local menu = ns.Loot.awardMenu
        assert.is_true(menu:IsShown())
        assert.is_not_nil(menu.scroll)
        whole(menu)
        choose(menu, DORAN)
        assert.same({ "owed", DORAN }, { ns.Drops.Get(first).state, ns.Drops.Get(first).char })
        assert.equal(DORAN, ns.Popup.DBPick("raid00001"))
        assert.same({ 1, "DISENCHANT_BANK" }, { #ops(), ops()[1].method })
        -- More, then Award to someone else, from the row now first.
        assert.equal(second, drawn()[1].model.drop)
        press(drawn()[1].more)
        whole(ns.Loot.moreMenu)
        choose(ns.Loot.moreMenu, "Award to someone else")
        menu = ns.Loot.awardMenu
        assert.is_true(menu:IsShown())
        whole(menu)
        choose(menu, CORWIN)
        assert.same({ "owed", CORWIN }, { ns.Drops.Get(second).state, ns.Drops.Get(second).char })
        assert.same({ 2, CORWIN }, { #ops(), ops()[2].char })
        assert.equal(1, #drawn())
      end)

      it("makes the boss menu, Give to someone else's and the Reserves filter on the window too", function()
        load(BOTH)
        hold(1)
        open()
        choose(someone(drawn()[1]), MAELIS)
        whole(ns.Loot.bossMenu)
        wow.click(function() ns.Loot.bossMenu.rows[3].scripts.OnClick(ns.Loot.bossMenu.rows[3]) end)
        wow.advance(1)
        assert.equal(1, #ops())
        ns.Loot.SelectTab("reserves")
        wow.advance(1)
        whole(assert(ns.Loot.drawn.filter.menu))
      end)

      it("acts on the row the menu was opened from last, not the one before (#380)", function()
        load()
        local first = hold(6)
        local second = hold(4)
        open()
        -- Opened on the first row, then closed by a click outside it.
        press(drawn()[1].db)
        local menu = ns.Loot.awardMenu
        ns.Kit.catcher.scripts.OnMouseDown(ns.Kit.catcher)
        assert.is_false(menu:IsShown())
        -- Opened again on the second row, it acts on that row.
        press(drawn()[2].db)
        assert.is_false(menu:IsShown())
        choose(ns.Loot.awardMenu, CORWIN)
        assert.same({ "held", "owed", CORWIN }, { ns.Drops.Get(first).state, ns.Drops.Get(second).state,
          ns.Drops.Get(second).char })
        -- And Award to someone else opened on the first row after the second's.
        local third = hold(2)
        wow.advance(1)
        press(drawn()[2].more)
        ns.Kit.CloseMenu(ns.Loot.moreMenu)
        assert.equal(third, drawn()[2].model.drop)
        choose(someone(drawn()[1]), BRANNOC)
        assert.same({ "owed", BRANNOC, "held" }, { ns.Drops.Get(first).state, ns.Drops.Get(first).char,
          ns.Drops.Get(third).state })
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
          "Start an open roll instead | Pick which copy it is first.",
          "Leave it for now | stays in Drops" }, menuWords(menu))
        assert.equal("disabled", menu.rows[1].state)
        assert.equal("disabled", menu.rows[2].state)
        assert.equal("normal", menu.rows[3].state)
        assert.equal(350, menu:GetWidth())
        assert.same({ nil, "not ready" }, { ns.Loot.Act(row.key, "else", nil, nil, CORWIN) })
        assert.equal(0, #ops())
      end)

      it("greys More for another officer, with the reason, and acts on nothing", function()
        load()
        wow.state.lootMethod = { "master", nil, 2 }
        wow.fire("CHAT_MSG_ADDON", "BFSESS1", ("B;s7k2m4;1/1;%d;SHY001;%d;Anetheron;2;HR;%s"):format(
          1792001100, 1792001100, MAELIS), "RAID", CORWIN)
        open()
        local row = drawn()[1]
        assert.is_false(row.more:IsEnabled())
        assert.equal("Only the loot master can award.", row.more.reason)
        assert.equal("tooltip", row.more.reasonIn)
        local key = ns.Loot.ViewerRows()[1].key
        assert.same({ nil, "changed" }, { ns.Loot.Act(key, "else", nil, nil, CORWIN) })
        assert.same({ nil, "changed" }, { ns.Loot.Act(key, "db", nil, nil, CORWIN) })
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
      -- Hovering a cut row shows the game's item tooltip (its first line is the whole name) and the
      -- answer's whole words under it.
      rows[2].scripts.OnEnter(rows[2])
      assert.is_true(GameTooltip:IsShown())
      assert.equal(rows[2].model.link, GameTooltip.link)
      assert.equal(rows[2].answer.whole, GameTooltip.lines[#GameTooltip.lines])
      rows[2].scripts.OnLeave(rows[2])
      assert.is_false(GameTooltip:IsShown())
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
        lines()[#lines()])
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

  describe("Awards (#246)", function()
    local ONLY = "Only the loot master can change awards."
    before_each(function()
      load()
      for id = 1, 8 do
        wow.state.items[id] = { name = "Item " .. id, link = link(id), icon = id, quality = 4 }
      end
    end)

    -- An award recorded in the selected raid, then given its state: "confirmed" (the default),
    -- "manual", "not-confirmed" or left "announced". Returns its key. Each award is a minute later;
    -- `char = false` or `boss = false` leaves that out.
    local function give(fields, state)
      wow.state.time = wow.state.time + 60
      local f = { boss = "b_anetheron", item = 1, char = CORWIN, method = "HR", user = "corwinashdown" }
      for k, v in pairs(fields or {}) do f[k] = v end
      if f.char == false then f.char, f.user = nil, nil end
      if f.boss == false then f.boss = nil end
      local op = assert(ns.Records.Award(f))
      state = state or "confirmed"
      if state == "confirmed" then assert(ns.Records.Confirm(op.id))
      elseif state == "not-confirmed" then assert(ns.Records.NotConfirmed(op.id))
      elseif state == "manual" then ns.Records.Get(op.id).state = "manual" end
      return op.id
    end

    local function awardsTab()
      local section = open()
      ns.Loot.SelectTab("awards")
      wow.advance(1)
      return section
    end

    local function press(button)
      wow.click(function() button.scripts.OnClick(button) end)
      wow.advance(1)
    end

    -- The drawn pieces of a kind, in order.
    local function drawnPieces(kind)
      local list = {}
      for _, piece in ipairs(ns.Loot.drawn.awardPool[kind]) do
        if piece:IsShown() then list[#list + 1] = piece end
      end
      return list
    end
    local function rowOf(char)
      for _, row in ipairs(drawnPieces("award")) do
        if row.winner:IsShown() and row.winner:GetText() == char then return row end
      end
    end
    local function subOf(key)
      for _, sub in ipairs(drawnPieces("sub")) do
        if sub.key == key then return sub end
      end
    end
    local function statusOf(row)
      for key, pill in pairs(row.pieces) do
        if key:sub(1, 7) == "status-" and pill:IsShown() then return key:sub(8), pill.text:GetText() end
      end
    end
    local function howOf(row)
      for key, piece in pairs(row.pieces) do
        if key:sub(1, 4) == "how-" and piece:IsShown() then
          return key:sub(5), piece.text:GetText()
        end
      end
      if row.howText:IsShown() then return "text", row.howText:GetText() end
    end
    local function y(piece) return -piece.points[1].y end
    local function textColour(text) return { unpack(text.textColor, 1, 3) } end
    local function colour(name)
      if name == "epic" then return ns.KitData.QUALITY.epic end
      return { ns.Kit.Color(name) }
    end
    local function buttonsOf(sub)
      local list = {}
      for _, b in ipairs(sub.choices) do
        if b:IsShown() then list[#list + 1] = b end
      end
      return list
    end

    describe("with nothing to list", function()
      it("explains what will appear, and draws no table", function()
        local section = awardsTab()
        assert.is_true(section.empty:IsShown())
        assert.equal("No awards yet tonight", section.empty.title:GetText())
        assert.equal("Items you award show here with the time, boss, winner and how they won.",
          section.empty.sentence:GetText())
        assert.is_false(ns.Loot.drawn.list:IsShown())
        assert.is_true(ns.Loot.AwardsView().empty)
      end)

      it("explains the same with no raid chosen", function()
        ns.Selection.ChooseRaid(nil)
        local section = awardsTab()
        assert.is_true(section.empty:IsShown())
        assert.is_false(ns.Loot.drawn.list:IsShown())
      end)

      it("is the Awards sub-tab of the strip, shown whichever tab was shown last", function()
        local section = awardsTab()
        assert.equal("awards", ns.Loot.Tab())
        ns.Loot.SelectTab("drops")
        ns.Loot.SelectTab("awards")
        wow.advance(1)
        assert.is_true(section.empty:IsShown())
      end)
    end)

    describe("the list", function()
      it("says design B's line under the tabs, naming the raid", function()
        give()
        awardsTab()
        local hint = ns.Loot.drawn.hint
        assert.is_true(hint:IsShown())
        assert.equal("Every award for Hyjal Summit tonight, sent to the other officers and Raid Leads and,"
          .. " through the helper, to the site.", hint:GetText())
      end)

      it("groups by boss in the order of the kills, whatever order the awards were made in", function()
        local late = give({ boss = "b_kazrogal", item = 8, char = BRANNOC })
        local early = give({ boss = "b_anetheron", item = 1, char = CORWIN })
        local now = time()
        ns.db.drops = ns.db.drops or { next = 1, items = {} }
        ns.db.drops.kills = { raid00001 = { b_anetheron = { at = now - 3600, names = {}, complete = true,
          size = 9 }, b_kazrogal = { at = now - 1800, names = {}, complete = true, size = 9 } } }
        awardsTab()
        local view = ns.Loot.AwardsView()
        assert.same({ "Anetheron", "Kaz'rogal" }, { view.groups[1].heading, view.groups[2].heading })
        assert.same({ early, late }, { view.groups[1].rows[1].key, view.groups[2].rows[1].key })
        assert.same({ "Anetheron", "Kaz'rogal" }, { drawnPieces("head")[1].name:GetText(),
          drawnPieces("head")[2].name:GetText() })
      end)

      it("groups a boss with no kill noted by its first award, each with its name and count",
        function()
          local a = give({ boss = "b_kazrogal", item = 8, char = BRANNOC })
          local b = give({ boss = "b_anetheron", item = 1, char = CORWIN })
          local c = give({ boss = "b_kazrogal", item = 8, char = MAELIS })
          awardsTab()
          local view = ns.Loot.AwardsView()
          assert.same({ "Kaz'rogal", "Anetheron" }, { view.groups[1].heading, view.groups[2].heading })
          assert.same({ "2 awards", "1 award" }, { view.groups[1].count, view.groups[2].count })
          assert.same({ a, c }, { view.groups[1].rows[1].key, view.groups[1].rows[2].key })
          assert.equal(b, view.groups[2].rows[1].key)
          local heads = drawnPieces("head")
          assert.same({ "Kaz'rogal", "Anetheron" }, { heads[1].name:GetText(), heads[2].name:GetText() })
          assert.same({ "2 awards", "1 award" }, { heads[1].count:GetText(), heads[2].count:GetText() })
          assert.equal(2, #drawnPieces("cols"))
          -- Top to bottom: heading, column labels, rows.
          local order = {}
          for _, piece in ipairs(ns.Loot.drawn.pool) do order[#order + 1] = piece.entry.kind end
          assert.same({ "head", "cols", "award", "award", "head", "cols", "award" }, order)
        end)

      it("labels the columns Time, Item, Winner, How, Roll and Status", function()
        give()
        awardsTab()
        local labels = drawnPieces("cols")[1].labels
        local words = {}
        for i, key in ipairs({ "time", "item", "winner", "how", "roll", "status" }) do
          words[i] = labels[key]:GetText()
        end
        assert.same({ "TIME", "ITEM", "WINNER", "HOW", "ROLL", "STATUS" }, words)
      end)

      it("draws a row's time, item, winner, how and roll", function()
        wow.state.items[2] = { name = "Rimeheart Pendant", link = link(2, "Rimeheart Pendant"), icon = 5 }
        local key = give({ item = 2, char = MAELIS, method = "SR", roll = 87 })
        awardsTab()
        local row = rowOf(MAELIS)
        assert.equal(date("%H:%M", ns.Records.Get(key).at), row.time:GetText())
        assert.equal("Rimeheart Pendant", row.name:GetText())
        assert.same({ "sr", "SR" }, { howOf(row) })
        assert.equal("87", row.roll:GetText())
        assert.same(colour("epic"), textColour(row.name))
        assert.same(colour("fg"), textColour(row.winner))
        assert.is_true(row.icon:IsShown())
        assert.is_false(row.note:IsShown())
      end)

      it("says how each award was made: HR, SR, Loot council, Disenchant/bank, Open roll", function()
        give({ char = CORWIN, method = "HR" })
        give({ char = MAELIS, method = "SR" })
        give({ char = SEFA, method = "LOOT_COUNCIL" })
        give({ char = false, method = "DISENCHANT_BANK" })
        give({ char = TESSALY, method = "OPEN_ROLL", roll = 61 })
        awardsTab()
        local got = {}
        for i, row in ipairs(drawnPieces("award")) do
          local kind, words = howOf(row)
          got[i] = { kind, words, row.roll:GetText() }
        end
        assert.same({ { "hr", "HR", "–" }, { "sr", "SR", "–" }, { "council", "Loot council", "–" },
          { "tag", "Disenchant/bank", "–" }, { "text", "Open roll", "61" } }, got)
        local pills = drawnPieces("award")[1].pieces["how-hr"]
        assert.equal("hr", pills.tone)
      end)

      it("lists an award whose boss is on no list under Other", function()
        give({ boss = false })
        awardsTab()
        assert.equal("Other", ns.Loot.AwardsView().groups[1].heading)
      end)

      it("cuts a long winner or item with …, keeping the whole words for the tooltip", function()
        wow.state.items[2] = { name = "Greatcloak of the Unbroken Bureaucratic Oath", icon = 1,
          link = link(2, "Greatcloak of the Unbroken Bureaucratic Oath") }
        give({ item = 2 })
        awardsTab()
        local row = drawnPieces("award")[1]
        assert.is_true(row.name.cut)
        assert.equal("Greatcloak of the Unbroken Bureaucratic Oath", row.name.whole)
      end)
    end)

    describe("each status", function()
      it("To trade: a confirmed award whose copy is still owed, with Undo", function()
        local id = hold(1)
        wow.click(function() assert(ns.Owed.Award(id, { char = CORWIN, user = "corwinashdown",
          method = "HR" })) end)
        awardsTab()
        local row = rowOf(CORWIN)
        assert.same({ "trade", "To trade" }, { statusOf(row) })
        assert.equal("warn", row.pieces["status-trade"].tone)
        assert.equal("Undo", row.buttons.undo.label:GetText())
        assert.is_true(row.buttons.undo:IsEnabled())
        assert.equal("quiet", row.buttons.undo.kind)
      end)

      it("Handed over: a confirmed award no longer owed, with Undo", function()
        give()
        awardsTab()
        local row = rowOf(CORWIN)
        assert.same({ "given", "Handed over" }, { statusOf(row) })
        assert.equal("ok", row.pieces["status-given"].tone)
        assert.is_true(row.buttons.undo:IsShown())
      end)

      it("Handed over also for an award made by hand on the site", function()
        give({}, "manual")
        awardsTab()
        assert.same({ "given", "Handed over" }, { statusOf(rowOf(CORWIN)) })
        assert.is_true(rowOf(CORWIN).buttons.undo:IsShown())
      end)

      it("Not confirmed: the game didn't confirm it, with its line and choices under the row", function()
        local key = give({ char = "Ivo Marchbank", method = "OPEN_ROLL", roll = 71 }, "not-confirmed")
        awardsTab()
        local row = rowOf("Ivo Marchbank")
        assert.same({ "notconf", "Not confirmed" }, { statusOf(row) })
        assert.equal("warn", row.pieces["status-notconf"].tone)
        assert.is_nil(row.buttons.undo and row.buttons.undo:IsShown() and true or nil)
        local sub = subOf(key)
        assert.equal("The game didn't confirm Ivo got it.", sub.text:GetText())
        local words, enabled = {}, {}
        for i, b in ipairs(buttonsOf(sub)) do words[i], enabled[i] = b.label:GetText(), b:IsEnabled() end
        assert.same({ "Try again", "Someone else", "Not handed out" }, words)
        assert.same({ true, true, true }, enabled)
        -- The line and buttons sit directly under their row, in the table's item column.
        assert.is_true(y(sub) > y(row))
      end)

      it("Needs a winner: an award undone after it left the corpse, with Pick winner", function()
        local key = give({ char = SEFA })
        assert(ns.Records.Void(key))
        awardsTab()
        local view = ns.Loot.AwardsView()
        local row = view.groups[1].rows[1]
        assert.equal("winner", row.status)
        local shown = drawnPieces("award")[1]
        assert.same({ "winner", "Needs a winner" }, { statusOf(shown) })
        assert.is_false(shown.winner:IsShown())
        assert.equal("Undone after it left the corpse", shown.note.whole)
        assert.is_nil(howOf(shown))
        assert.equal("–", shown.roll:GetText())
        assert.equal("Pick winner", shown.buttons.pick.label:GetText())
        assert.equal("secondary", shown.buttons.pick.kind)
        assert.is_true(shown.buttons.pick:IsEnabled())
        assert.is_false(shown.buttons.undo and shown.buttons.undo:IsShown() or false)
      end)

      it("Needs a winner also for a confirmed Disenchant/bank award undone", function()
        local key = give({ char = false, method = "DISENCHANT_BANK" })
        assert(ns.Records.Void(key))
        awardsTab()
        assert.equal("winner", ns.Loot.AwardsView().groups[1].rows[1].status)
      end)

      it("does not come for an undone award that was never confirmed, or one replaced", function()
        local nc = give({ char = SEFA }, "not-confirmed")
        assert(ns.Records.Void(nc))
        local replaced = give({ char = TESSALY })
        assert(ns.Records.Void(replaced))
        ns.Records.Get(replaced).replacedBy = "x"
        awardsTab()
        for _, r in ipairs(ns.Loot.AwardsView().groups[1].rows) do
          assert.equal("undone", r.status)
          assert.is_nil(r.pick)
        end
      end)

      it("an undone award shows greyed, Undone, with when or why in a line under it", function()
        local key = give({ char = SEFA }, "not-confirmed")
        assert(ns.Records.Void(key, { reason = "Wrong item" }))
        local other = give({ char = TESSALY }, "not-confirmed")
        assert(ns.Records.Void(other))
        awardsTab()
        local row = rowOf(SEFA)
        assert.same({ "undone", "Undone" }, { statusOf(row) })
        assert.equal("neutral", row.pieces["status-undone"].tone)
        assert.equal("Wrong item", subOf(key).text:GetText())
        assert.equal("Undone " .. date("%H:%M", ns.Records.Get(other).voidedAt), subOf(other).text:GetText())
        assert.is_false(row.buttons.undo and row.buttons.undo:IsShown() or false)
        assert.equal(0, #buttonsOf(subOf(key)))
      end)

      it("an award announced and not yet confirmed waits, with no action", function()
        give({}, "announced")
        awardsTab()
        local row = rowOf(CORWIN)
        assert.same({ "waiting", "Waiting for the game" }, { statusOf(row) })
        assert.equal(0, #row.actions)
      end)

      it("Needs an answer: a hand-out from the game's loot menu put off, with Answer", function()
        local O = ns.OutsideHandout
        wow.click(function()
          O.Ask({ winner = DORAN, link = link(2), item = 2, quantity = 1, at = time(), raid = "raid00001" })
        end)
        wow.click(function() O.frame.later.scripts.OnClick(O.frame.later) end)
        awardsTab()
        local view = ns.Loot.AwardsView()
        local row = view.groups[1].rows[1]
        assert.equal("answer", row.status)
        local shown = rowOf(DORAN)
        assert.same({ "answer", "Needs an answer" }, { statusOf(shown) })
        assert.is_true(shown.note:IsShown())
        assert.equal("· loot menu", shown.note:GetText())
        assert.equal("Answer", shown.buttons.answer.label:GetText())
        assert.is_true(shown.buttons.answer:IsEnabled())
        assert.is_nil(howOf(shown))
        -- Answer asks the hand-out's question again.
        press(shown.buttons.answer)
        assert.is_true(O.frame:IsShown())
      end)

      it("a hand-out made with no raid selected is not listed under this raid", function()
        local O = ns.OutsideHandout
        wow.click(function()
          O.Ask({ winner = DORAN, link = link(2), item = 2, quantity = 1, at = time() })
        end)
        wow.click(function() O.frame.later.scripts.OnClick(O.frame.later) end)
        awardsTab()
        assert.is_true(ns.Loot.AwardsView().empty)
      end)
    end)

    describe("for another officer", function()
      -- Corwin Ashdown, second in the group, is the loot master.
      local function otherMaster()
        wow.state.lootMethod = { "master", nil, 2 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        assert.is_false(ns.Popup.IsLootMaster())
      end

      it("greys every action with why, and they do nothing", function()
        local winner = give({ char = SEFA })
        assert(ns.Records.Void(winner))
        local nc = give({ char = TESSALY }, "not-confirmed")
        give({ char = MAELIS })
        local O = ns.OutsideHandout
        wow.click(function()
          O.Ask({ winner = DORAN, link = link(2), item = 2, quantity = 1, at = time(), raid = "raid00001" })
        end)
        wow.click(function() O.frame.later.scripts.OnClick(O.frame.later) end)
        otherMaster()
        awardsTab()
        local greyed = {}
        for _, row in ipairs(drawnPieces("award")) do
          for _, b in ipairs(row.actions) do
            greyed[#greyed + 1] = { b.label:GetText(), b:IsEnabled(), b.reason }
          end
        end
        assert.same({ { "Pick winner", false, ONLY }, { "Undo", false, ONLY }, { "Answer", false, ONLY } },
          greyed)
        for _, b in ipairs(buttonsOf(subOf(nc))) do
          assert.same({ false, ONLY }, { b:IsEnabled(), b.reason })
        end
        local before = { #wow.sent, #ns.Raids.Awards("raid00001") }
        assert.same({ nil, "not ready" }, { ns.Loot.AwardAct(nc, "tryagain") })
        assert.same({ nil, "not ready" }, { ns.Loot.AwardAct(nc, "undo") })
        assert.same({ nil, "not ready" }, { ns.Loot.TogglePicker(winner) })
        assert.same(before, { #wow.sent, #ns.Raids.Awards("raid00001") })
      end)
    end)

    describe("Undo", function()
      it("voids the award and posts the undo line; the row follows", function()
        local key = give({ char = SEFA })
        awardsTab()
        press(rowOf(SEFA).buttons.undo)
        assert.is_true(ns.Records.Get(key).voided)
        local sent = {}
        for _, m in ipairs(wow.sent) do sent[#sent + 1] = m.text end
        assert.equal(1, #sent)
        assert.is_truthy(sent[1]:find("Item 1", 1, true))
        assert.equal("winner", ns.Loot.AwardsView().groups[1].rows[1].status)
      end)

      it("is greyed in a boss fight with the pop-up's reason, and a click does nothing", function()
        local key = give({ char = SEFA })
        awardsTab()
        wow.bossFight(true)
        wow.advance(1)
        local row = rowOf(SEFA)
        assert.is_false(row.buttons.undo:IsEnabled())
        assert.equal(ns.Popup.UndoButton().tooltip, row.buttons.undo.reason)
        assert.same({ nil, "not ready" }, { ns.Loot.AwardAct(key, "undo") })
        assert.is_false(ns.Records.Get(key).voided or false)
      end)

      it("is refused for an award that went meanwhile", function()
        assert.same({ nil, "changed" }, { ns.Loot.AwardAct("no-such-award", "undo") })
      end)
    end)

    describe("a not confirmed award's choices", function()
      local function notConfirmed(fields)
        local key = give(fields or { char = SEFA }, "not-confirmed")
        awardsTab()
        return key, subOf(key)
      end

      it("Not handed out voids it and posts its line", function()
        local key, sub = notConfirmed()
        press(sub.choices[3])
        assert.is_true(ns.Records.Get(key).voided)
        assert.equal(1, #wow.sent)
      end)

      it("Try again hands the item over again (the loot window must hold it)", function()
        local key, sub = notConfirmed()
        press(sub.choices[1])
        -- Nothing in the loot window now: refused, and said on the row.
        assert.is_not_nil(ns.Popup.Refusal(key))
        assert.equal(ns.Popup.Refusal(key), subOf(key).refusal:GetText())
        assert.is_true(subOf(key).refusal:IsShown())
        assert.equal("not-confirmed", ns.Records.Get(key).state)
      end)

      it("Someone else opens a menu of the people it can go to, and Disenchant/bank", function()
        local key, sub = notConfirmed({ char = SEFA, item = 4, method = "SR" })
        wow.openLoot({ { id = 4, link = link(4), quality = 4, sourceGuid = "c9",
          candidates = wow.state.group } })
        wow.advance(1)
        press(sub.choices[2])
        local menu = ns.Loot.giveMenu
        assert.is_true(menu:IsShown())
        local words = {}
        for i, row in ipairs(menu.rows) do words[i] = strip(row.text:GetText()) end
        assert.is_truthy(words[1]:find("Give", 1, true))
        assert.is_true(#words >= 2)
        assert.equal("Disenchant/bank: choose first", words[#words])
        assert.is_true(menu.rows[#menu.rows].state == "disabled")
        assert.equal(key, subOf(key).key)
      end)

      it("giving to a listed person hands it out and replaces the award", function()
        local key, sub = notConfirmed({ char = SEFA, item = 4, method = "SR" })
        wow.openLoot({ { id = 4, link = link(4), quality = 4, sourceGuid = "c9",
          candidates = wow.state.group } })
        wow.advance(1)
        press(sub.choices[2])
        local menu = ns.Loot.giveMenu
        local pick
        for i, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == TESSALY then pick = i end
        end
        assert.is_not_nil(pick)
        wow.click(function() menu.rows[pick].scripts.OnClick(menu.rows[pick]) end)
        wow.advance(1)
        assert.is_true(ns.Records.Get(key).voided)
        assert.equal(1, #wow.gives)
        assert.equal(6, wow.gives[1].candidate) -- Tessaly Quill, sixth in the group
      end)

      it("greys Someone else and Not handed out in a boss fight, leaving Try again", function()
        local key = notConfirmed()
        wow.bossFight(true)
        wow.advance(1)
        local sub = subOf(key)
        local enabled = {}
        for i, b in ipairs(buttonsOf(sub)) do enabled[i] = b:IsEnabled() end
        assert.same({ true, false, false }, enabled)
        assert.equal(ns.Popup.Choices(key).buttons[2].tooltip, buttonsOf(sub)[2].reason)
        assert.same({ nil, "not ready" }, { ns.Loot.AwardAct(key, "nothandedout") })
      end)

      it("a Disenchant/bank award names no winner in its line", function()
        local key = give({ char = false, method = "DISENCHANT_BANK" }, "not-confirmed")
        awardsTab()
        assert.equal("The game didn't confirm the hand-out.", subOf(key).text:GetText())
      end)

      it("a refusal for a player no longer the loot master still shows, the row greyed", function()
        local key = give({ char = SEFA }, "not-confirmed")
        awardsTab()
        press(subOf(key).choices[1])
        wow.state.lootMethod = { "group", 0, 0 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        wow.advance(1)
        assert.is_true(subOf(key).refusal:IsShown())
        assert.is_false(subOf(key).choices[1]:IsEnabled())
      end)

      it("an award settled meanwhile is refused as changed, and the row redraws as settled", function()
        local key, sub = notConfirmed()
        assert(ns.Records.Confirm(key))
        press(sub.choices[3])
        assert.is_nil(subOf(key))
        assert.same({ "given", "Handed over" }, { statusOf(rowOf(SEFA)) })
      end)
    end)

    describe("Pick winner", function()
      local key
      local function undone(fields)
        key = give(fields or { char = SEFA })
        assert(ns.Records.Void(key))
        return key
      end
      local function opened()
        awardsTab()
        press(drawnPieces("award")[1].buttons.pick)
        return ns.Loot.drawn.awardPool.pick[1]
      end
      local function choose(menu, words)
        for _, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == words then
            wow.click(function() row.scripts.OnClick(row) end)
            wow.advance(1)
            return true
          end
        end
      end
      local function type_(field, text)
        field:SetText(text)
        field.scripts.OnTextChanged(field, true)
        wow.advance(1)
      end

      it("opens the picker under its row with nothing chosen; a second click closes it", function()
        undone()
        local box = opened()
        assert.is_true(box:IsShown())
        assert.equal("Choose who has it now", box.choice.text:GetText())
        assert.is_truthy(box.intro:GetText():find("was undone after " .. SEFA, 1, true))
        assert.equal("Choose who gets it.", box.preview:GetText())
        assert.equal("POSTS IN RAID CHAT", box.headline:GetText())
        assert.is_false(box.post:IsEnabled())
        assert.equal("Choose who gets it.", box.post.reason)
        assert.is_true(box.cancel:IsEnabled())
        assert.equal("Traded by " .. SEFA, box.note:GetText())
        assert.is_true(y(box) > y(drawnPieces("award")[1]))
        press(drawnPieces("award")[1].buttons.pick)
        assert.is_false(box:IsShown())
      end)

      it("is open under one row at a time", function()
        undone({ char = SEFA })
        local other = give({ char = TESSALY, item = 2, method = "HR" })
        assert(ns.Records.Void(other))
        awardsTab()
        local rows = drawnPieces("award")
        press(rows[1].buttons.pick)
        press(rows[2].buttons.pick)
        assert.is_true(ns.Loot.PickerModel().key == other)
        assert.equal(1, #drawnPieces("pick"))
      end)

      it("Cancel closes it and changes nothing", function()
        undone()
        local box = opened()
        press(box.cancel)
        assert.is_false(box:IsShown())
        assert.equal("winner", ns.Loot.AwardsView().groups[1].rows[1].status)
      end)

      it("lists reserve holders, Someone else, Disenchant/bank and the previous winner", function()
        undone({ char = SEFA, item = 4, method = "SR" })
        local box = opened()
        press(box.choice)
        local menu = ns.Loot.pickMenu
        local words = {}
        for i, row in ipairs(menu.rows) do words[i] = strip(row.text:GetText()) end
        assert.same({ "Reserved it", TESSALY, DORAN, "Someone else in the raid", "Disenchant/bank", SEFA },
          { words[1], words[3], words[4], words[#words - 2], words[#words - 1], words[#words] })
      end)

      it("a reserve holder: the line is shown and Post correction posts and records it", function()
        undone({ char = SEFA, item = 4, method = "SR" })
        local box = opened()
        press(box.choice)
        assert.is_true(choose(ns.Loot.pickMenu, TESSALY))
        assert.equal(TESSALY, box.choice.text:GetText())
        assert.is_true(box.post:IsEnabled())
        assert.is_truthy(box.preview:GetText():find(TESSALY, 1, true))
        press(box.post)
        assert.is_true(ns.Records.Get(key).voided)
        assert.is_true(ns.Records.Get(key).replacedBy ~= nil)
        assert.equal(1, #wow.sent)
        assert.is_false(box:IsShown())
        assert.is_nil(ns.Loot.PickerModel())
        local view = ns.Loot.AwardsView()
        assert.equal("undone", view.groups[1].rows[1].status)
        assert.equal("given", view.groups[1].rows[2].status)
        local corrected = view.groups[1].rows[2]
        assert.equal("Corrected " .. date("%H:%M", corrected.at), corrected.sub.text)
      end)

      it("Disenchant/bank: no winner in the line, and it posts", function()
        undone()
        local box = opened()
        press(box.choice)
        assert.is_true(choose(ns.Loot.pickMenu, "Disenchant/bank"))
        assert.equal("Disenchant/bank", box.choice.text:GetText())
        assert.is_true(box.post:IsEnabled())
        press(box.post)
        assert.equal("DISENCHANT_BANK", ns.Raids.Awards("raid00001")[2].method)
      end)

      it("the previous winner after all cancels the undo", function()
        undone()
        local box = opened()
        press(box.choice)
        assert.is_true(choose(ns.Loot.pickMenu, SEFA))
        assert.equal(SEFA, box.choice.text:GetText())
        assert.is_true(box.post:IsEnabled())
      end)

      it("someone else in the raid: a member and a roll, red until the roll is valid", function()
        undone({ char = SEFA, item = 4, method = "SR" })
        local box = opened()
        assert.is_false(box.member:IsShown())
        press(box.choice)
        assert.is_true(choose(ns.Loot.pickMenu, "Someone else in the raid"))
        assert.is_true(box.member:IsShown())
        assert.is_true(box.roll:IsShown())
        assert.equal("Choose a raid member", box.member.text:GetText())
        assert.is_false(box.post:IsEnabled())
        press(box.member)
        local members = ns.Loot.memberMenu
        for _, row in ipairs(members.rows) do assert.are_not.equal(SEFA, strip(row.text:GetText())) end
        assert.is_true(choose(members, BRANNOC))
        assert.equal(BRANNOC, box.member.text:GetText())
        assert.equal("Type their roll, 1 to 100.", box.preview:GetText())
        type_(box.roll, "0")
        assert.equal("A roll is 1 to 100.", box.roll.error)
        assert.equal("invalid", box.roll.state)
        assert.is_false(box.post:IsEnabled())
        type_(box.roll, "64")
        assert.is_nil(box.roll.error)
        assert.is_true(box.post:IsEnabled())
        assert.equal(3, box.roll.maxLetters)
        press(box.post)
        local award = ns.Raids.Awards("raid00001")[2]
        assert.same({ BRANNOC, "OPEN_ROLL", 64 }, { award.char, award.method, award.roll })
      end)

      it("keeps the note typed, and posts it with the correction", function()
        undone({ char = SEFA, item = 4, method = "SR" })
        local box = opened()
        press(box.choice)
        choose(ns.Loot.pickMenu, TESSALY)
        type_(box.note, "Traded after the wipe")
        assert.equal("Traded after the wipe", box.note:GetText())
        assert.equal(1, #drawnPieces("pick"))
        press(box.post)
        assert.equal("Traded after the wipe", ns.Raids.Awards("raid00001")[2].note)
      end)

      it("in a boss fight waits: the choices work, Post correction is greyed with why", function()
        undone({ char = SEFA, item = 4, method = "SR" })
        local box = opened()
        wow.bossFight(true)
        wow.advance(1)
        press(box.choice)
        choose(ns.Loot.pickMenu, TESSALY)
        assert.is_true(box.fight:IsShown())
        assert.is_true(box.locked:IsShown())
        assert.is_false(box.post:IsEnabled())
        assert.is_not_nil(box.post.reason)
      end)

      it("a refused Post correction leaves the picker open, saying why", function()
        undone({ char = SEFA, item = 4, method = "SR" })
        local box = opened()
        press(box.choice)
        choose(ns.Loot.pickMenu, TESSALY)
        wow.state.chatLockdown = true -- a boss fight the window hasn't redrawn for
        local ops, sent = #ns.Records.Ops("raid00001"), #wow.sent
        press(box.post)
        assert.is_truthy(ns.log[#ns.log].text:find("refused: fight", 1, true))
        assert.is_true(box:IsShown())
        assert.equal(ops, #ns.Records.Ops("raid00001"))
        assert.equal(sent, #wow.sent)
        assert.is_nil(ns.Records.Get(key).replacedBy)
        assert.is_true(box.refusal:IsShown())
        assert.equal(ns.Popup.Refusal(key) or box.refusal:GetText(), box.refusal:GetText())
        assert.is_false(box.post:IsEnabled())
      end)

      it("a correction that can't be posted stands, with the window's note", function()
        undone({ char = SEFA, item = 4, method = "SR" })
        local box = opened()
        press(box.choice)
        choose(ns.Loot.pickMenu, TESSALY)
        _G.C_ChatInfo.SendChatMessage = function() error("blocked") end
        local sent = #wow.sent
        press(box.post)
        assert.equal(sent, #wow.sent)
        local new = ns.Records.Get(ns.Records.Get(key).replacedBy)
        assert.same({ TESSALY, "confirmed" }, { new.char, new.state })
        assert.is_false(box:IsShown())
        local note = ns.Loot.drawn.unposted
        assert.is_true(note:IsShown())
        assert.equal("warn", note.tone)
        assert.equal(TESSALY .. " now has " .. link(4) .. " on the record, but the correction line couldn't"
          .. " be posted in raid chat. Tell the raid yourself. Type /bf log for why.", note.text:GetText())
        -- It stays until the next picker opens.
        wow.fire("GROUP_ROSTER_UPDATE")
        wow.advance(1)
        assert.is_true(ns.Loot.drawn.unposted:IsShown())
        local other = give({ char = SEFA, item = 4, method = "SR" })
        assert(ns.Records.Void(other))
        awardsTab()
        press(drawnPieces("award")[3].buttons.pick)
        assert.is_false(ns.Loot.drawn.unposted:IsShown())
      end)

      it("a Disenchant/bank correction that can't be posted says where the item goes now", function()
        undone()
        local box = opened()
        press(box.choice)
        choose(ns.Loot.pickMenu, "Disenchant/bank")
        _G.C_ChatInfo.SendChatMessage = function() error("blocked") end
        press(box.post)
        assert.equal(link(1) .. " now goes to disenchant/bank on the record, but the correction line"
          .. " couldn't be posted in raid chat. Tell the raid yourself. Type /bf log for why.",
          ns.Loot.drawn.unposted.text:GetText())
      end)

      it("a Disenchant/bank correction that can't be posted says where the item goes now (in a party)",
        function()
          wow.inParty(function()
            undone()
            local box = opened()
            press(box.choice)
            choose(ns.Loot.pickMenu, "Disenchant/bank")
            _G.C_ChatInfo.SendChatMessage = function() error("blocked") end
            press(box.post)
            assert.equal(link(1) .. " now goes to disenchant/bank on the record, but the correction line"
              .. " couldn't be posted in party chat. Tell the party yourself. Type /bf log for why.",
              ns.Loot.drawn.unposted.text:GetText())
          end)
        end)

      it("closes when its award no longer needs a winner", function()
        undone()
        local box = opened()
        ns.Records.Get(key).replacedBy = "later"
        wow.fire("GROUP_ROSTER_UPDATE")
        wow.advance(1)
        assert.is_false(box:IsShown())
        assert.is_nil(ns.Loot.PickerModel())
      end)
    end)

    describe("what the old Awards tab did", function()
      local function lootWindow(item, who)
        wow.openLoot({ { id = item, link = link(item), quality = 4, sourceGuid = "c9",
          candidates = who or wow.state.group } })
        wow.advance(1)
      end
      local function undoLine(key, practice)
        local void
        for _, op in ipairs(ns.Records.Ops("raid00001")) do
          if op.type == "void" and op.key == key then void = op end
        end
        return assert(ns.OpText.BuildLine("undo", { raid = "SHY001", id = void.id, key = key, link = link(1),
          winner = ns.Records.Get(key).char, practice = practice }))
      end

      it("lists an award whose item is on no boss's list in its boss group like any other", function()
        give({ item = 99, char = SEFA })
        awardsTab()
        assert.equal("Anetheron", ns.Loot.AwardsView().groups[1].heading)
      end)

      it("greys nothing on a standing award and gives a confirmed one no line under it", function()
        local key = give({ char = SEFA })
        awardsTab()
        local row = rowOf(SEFA)
        assert.same(colour("fg-2"), textColour(row.time))
        assert.is_nil(subOf(key))
        assert.is_nil(ns.Loot.AwardsView().groups[1].rows[1].sub)
      end)

      it("greys the text of an undone award", function()
        local key = give({ char = SEFA }, "not-confirmed")
        assert(ns.Records.Void(key))
        awardsTab()
        assert.same(colour("fg-3"), textColour(rowOf(SEFA).time))
        assert.same(colour("fg-3"), textColour(rowOf(SEFA).winner))
      end)

      it("Try again hands the item to the same winner again, confirmed once the game says so", function()
        local key = give({ char = SEFA }, "not-confirmed")
        awardsTab()
        lootWindow(1)
        local sent = #wow.sent
        press(subOf(key).choices[1])
        assert.same({ { slot = 1, candidate = 5 } }, wow.gives) -- Sefa Oakhollow, fifth in the group
        assert.equal(sent, #wow.sent)
        wow.fire("LOOT_SLOT_CLEARED", 1)
        wow.fire("CHAT_MSG_LOOT", SEFA .. " receives loot: " .. link(1) .. ".")
        wow.advance(1)
        assert.equal("confirmed", ns.Records.Get(key).state)
        assert.same({ "given", "Handed over" }, { statusOf(rowOf(SEFA)) })
        assert.is_nil(subOf(key))
      end)

      it("Try again with the loot window closed says so on the row", function()
        local key = give({ char = SEFA }, "not-confirmed")
        awardsTab()
        local before = { #wow.gives, #wow.sent, #ns.Raids.Awards("raid00001") }
        press(subOf(key).choices[1])
        assert.same(before, { #wow.gives, #wow.sent, #ns.Raids.Awards("raid00001") })
        assert.equal("The loot window is closed. Open it to hand the item out.", subOf(key).refusal:GetText())
        assert.is_true(subOf(key).refusal:IsShown())
        assert.equal("Not confirmed choice tryagain for " .. link(1) .. " refused: window",
          ns.log[#ns.log].text)
        for _, b in ipairs(buttonsOf(subOf(key))) do assert.is_true(b:IsEnabled()) end
      end)

      it("a refusal clears once the loot window closes", function()
        local key = give({ char = SEFA }, "not-confirmed")
        awardsTab()
        lootWindow(1, { ME, CORWIN })
        press(subOf(key).choices[1])
        assert.equal("The game won't let them receive it now (usually: not nearby when the boss died).",
          subOf(key).refusal:GetText())
        wow.closeLoot()
        wow.advance(1)
        assert.is_false(subOf(key).refusal:IsShown())
      end)

      it("while a hand-out still waits for the game, a second choice is refused saying so", function()
        local key = give({ char = SEFA }, "not-confirmed")
        awardsTab()
        lootWindow(1)
        press(subOf(key).choices[1])
        press(subOf(key).choices[3])
        assert.equal("A hand-out of it is still waiting for the game.", subOf(key).refusal:GetText())
        assert.is_false(ns.Records.Get(key).voided or false)
      end)

      it("Someone else with the item gone from the loot window says so", function()
        local key = give({ char = SEFA, item = 4, method = "SR" }, "not-confirmed")
        awardsTab()
        lootWindow(5)
        press(subOf(key).choices[2])
        local menu = ns.Loot.giveMenu
        for _, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == TESSALY then
            wow.click(function() row.scripts.OnClick(row) end)
          end
        end
        wow.advance(1)
        assert.equal("The item isn't in the loot window now.", subOf(key).refusal:GetText())
        assert.equal(0, #wow.gives)
      end)

      it("giving to a listed person posts the one correction line", function()
        local key = give({ char = SEFA, item = 4, method = "SR" }, "not-confirmed")
        awardsTab()
        lootWindow(4)
        local sent = #wow.sent
        press(subOf(key).choices[2])
        local menu = ns.Loot.giveMenu
        for _, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == TESSALY then
            wow.click(function() row.scripts.OnClick(row) end)
          end
        end
        wow.advance(1)
        wow.fire("LOOT_SLOT_CLEARED", 1)
        wow.fire("CHAT_MSG_LOOT", TESSALY .. " receives loot: " .. link(4) .. ".")
        wow.advance(1)
        assert.is_true(ns.Records.Get(key).voided)
        assert.equal(sent + 1, #wow.sent)
        assert.is_truthy(wow.sent[#wow.sent].text:find(TESSALY, 1, true))
        assert.is_false(ns.Loot.giveMenu:IsShown())
      end)

      it("the menu's Disenchant/bank line gives to the raid's pick as Disenchant/bank", function()
        assert(ns.Popup.SetDBPick(DORAN))
        local key = give({ char = SEFA }, "not-confirmed")
        awardsTab()
        lootWindow(1)
        press(subOf(key).choices[2])
        local menu = ns.Loot.giveMenu
        local last = menu.rows[#menu.rows]
        assert.equal("Disenchant/bank", strip(last.text:GetText()))
        assert.equal(DORAN, strip(last.sub:GetText()))
        wow.click(function() last.scripts.OnClick(last) end)
        wow.advance(1)
        assert.same({ { slot = 1, candidate = 7 } }, wow.gives) -- Doran Fairweather, seventh
        assert.is_true(ns.Records.Get(key).voided)
      end)

      it("a not confirmed Disenchant/bank award with no pick refuses Try again, saying so", function()
        local key = give({ char = false, method = "DISENCHANT_BANK" }, "not-confirmed")
        awardsTab()
        lootWindow(1)
        press(subOf(key).choices[1])
        assert.equal("No disenchant/bank character is chosen for this raid. Choose one with D/B first.",
          subOf(key).refusal:GetText())
      end)

      it("closes the menu once its row is settled or gone", function()
        local key = give({ char = SEFA }, "not-confirmed")
        awardsTab()
        press(subOf(key).choices[2])
        assert.is_true(ns.Loot.giveMenu:IsShown())
        assert(ns.Records.Confirm(key))
        wow.fire("GROUP_ROSTER_UPDATE")
        wow.advance(1)
        assert.is_false(ns.Loot.giveMenu:IsShown())
      end)

      it("a not confirmed practice award has the same choices in the practice group", function()
        wow.slash("/bf practice")
        local key = give({ char = SEFA, practice = true }, "not-confirmed")
        awardsTab()
        assert.is_nil(subOf(key))
        press(drawnPieces("head")[1])
        press(subOf(key).choices[3])
        assert.is_true(ns.Records.Get(key).voided)
      end)

      it("is back in the loot master's hands once the player is the loot master again", function()
        local key = give({ char = SEFA }, "not-confirmed")
        wow.state.lootMethod = { "master", nil, 2 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        awardsTab()
        assert.is_false(subOf(key).choices[1]:IsEnabled())
        wow.state.lootMethod = { "master", 0, 0 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        wow.advance(1)
        assert.is_true(subOf(key).choices[1]:IsEnabled())
        assert.is_nil(subOf(key).choices[1].reason)
      end)

      it("Undo posts the undo line OpText builds, and the row shows Undone", function()
        local key = give({ char = SEFA })
        awardsTab()
        press(rowOf(SEFA).buttons.undo)
        assert.same({ text = undoLine(key), channel = "RAID" }, wow.sent[#wow.sent])
        assert.equal("winner", ns.Loot.AwardsView().groups[1].rows[1].status)
      end)

      it("Undo keeps the void when the line can't be posted, and tells the officer", function()
        local key = give({ char = SEFA })
        awardsTab()
        _G.C_ChatInfo.SendChatMessage = function() error("blocked") end
        local printed = #wow.printed
        press(rowOf(SEFA).buttons.undo)
        assert.is_true(ns.Records.Get(key).voided)
        assert.is_truthy(table.concat(wow.printed, "\n", printed + 1):find("raid chat", 1, true))
      end)

      it("Undo keeps the void when the line can't be posted, and says party chat in a party", function()
        wow.inParty(function()
          local key = give({ char = SEFA })
          awardsTab()
          _G.C_ChatInfo.SendChatMessage = function() error("blocked") end
          local printed = #wow.printed
          press(rowOf(SEFA).buttons.undo)
          assert.is_true(ns.Records.Get(key).voided)
          local said = table.concat(wow.printed, "\n", printed + 1)
          assert.is_truthy(said:find("party chat", 1, true))
          assert.is_nil(said:find("raid chat", 1, true))
        end)
      end)

      it("Undo of a practice award puts [Practice] before its line", function()
        wow.slash("/bf practice")
        local key = give({ char = SEFA, practice = true })
        awardsTab()
        press(drawnPieces("head")[1])
        press(rowOf(SEFA).buttons.undo)
        assert.equal(undoLine(key, true), wow.sent[#wow.sent].text)
        assert.is_truthy(wow.sent[#wow.sent].text:find("[Practice]", 1, true))
      end)

      it("Undo in a boss fight the window hasn't redrawn for changes nothing", function()
        local key = give({ char = SEFA })
        awardsTab()
        wow.state.chatLockdown = true
        local sent = #wow.sent
        press(rowOf(SEFA).buttons.undo)
        assert.equal(sent, #wow.sent)
        assert.is_false(ns.Records.Get(key).voided or false)
        assert.equal(ns.Popup.UndoButton().tooltip, rowOf(SEFA).buttons.undo.reason)
      end)

      it("Undo refuses a player who stopped being the loot master before the window redrew", function()
        local key = give({ char = SEFA })
        awardsTab()
        wow.state.lootMethod = { "group", 0, 0 }
        local sent = #wow.sent
        press(rowOf(SEFA).buttons.undo)
        assert.equal(sent, #wow.sent)
        assert.is_false(ns.Records.Get(key).voided or false)
      end)

      it("Undo of a To trade award frees the copy through the ledger and posts one line", function()
        local id = hold(1)
        local op
        wow.click(function()
          op = assert(ns.Owed.Award(id, { char = CORWIN, user = "corwinashdown", method = "HR" }))
        end)
        awardsTab()
        local sent = #wow.sent
        press(rowOf(CORWIN).buttons.undo)
        assert.is_true(ns.Records.Get(op.id).voided)
        assert.equal("held", ns.Drops.Get(id).state)
        assert.equal(sent + 1, #wow.sent)
      end)

      it("Undo is not offered on a voided or not confirmed award", function()
        local a = give({ char = SEFA }, "not-confirmed")
        assert(ns.Records.Void(a))
        give({ char = TESSALY }, "not-confirmed")
        awardsTab()
        for _, row in ipairs(drawnPieces("award")) do assert.equal(0, #row.actions) end
      end)

      it("an award voided by another officer or the site shows its reason, and needs a winner", function()
        local key = give({ char = SEFA })
        assert(ns.Records.Void(key, { reason = "Wrong item" }))
        awardsTab()
        assert.equal("winner", ns.Loot.AwardsView().groups[1].rows[1].status)
        assert.equal("Wrong item", subOf(key).text:GetText())
      end)

      it("a Test drop's undone award needs a winner in the practice group", function()
        wow.slash("/bf practice")
        local key = give({ char = SEFA, practice = true })
        assert(ns.Records.Void(key))
        awardsTab()
        local group = ns.Loot.AwardsView().groups[1]
        assert.same({ true, "winner" }, { group.practice, group.rows[1].status })
      end)

      it("a hand-out put off in practice mode is an Answer row in the practice group, any raid", function()
        wow.slash("/bf practice")
        local O = ns.OutsideHandout
        wow.click(function()
          O.Ask({ winner = DORAN, link = link(2), item = 2, quantity = 1, at = time(), boss = "testdrop",
            practice = true, kind = "SR", user = "practice-doran fairweather" })
        end)
        wow.click(function() O.frame.later.scripts.OnClick(O.frame.later) end)
        awardsTab()
        local view = ns.Loot.AwardsView()
        assert.same({ true, "answer" }, { view.groups[1].practice, view.groups[1].rows[1].status })
        press(drawnPieces("head")[1])
        local row = rowOf(DORAN)
        assert.is_true(row.buttons.answer:IsEnabled())
        ns.Selection.ChooseRaid(nil)
        assert.equal("answer", ns.Loot.AwardsView().groups[1].rows[1].status)
      end)

      it("never lists a real award made with no raid", function()
        give({ char = SEFA, noRaid = true })
        awardsTab()
        assert.is_true(ns.Loot.AwardsView().empty)
      end)

      it("lists a put-off hand-out as soon as it is put off, with the window open", function()
        give({ char = SEFA })
        awardsTab()
        local O = ns.OutsideHandout
        wow.click(function()
          O.Ask({ winner = DORAN, link = link(2), item = 2, quantity = 1, at = time(), raid = "raid00001" })
        end)
        wow.click(function() O.frame.later.scripts.OnClick(O.frame.later) end)
        wow.advance(1)
        assert.is_not_nil(rowOf(DORAN))
      end)
    end)

    describe("Pick winner's choices", function()
      local key
      local function undone(fields)
        key = give(fields or { char = SEFA, item = 4, method = "SR" })
        assert(ns.Records.Void(key))
      end
      local function opened()
        awardsTab()
        press(drawnPieces("award")[1].buttons.pick)
        return ns.Loot.drawn.awardPool.pick[1]
      end
      local function items(menu)
        local list = {}
        for i, row in ipairs(menu.rows) do list[i] = { strip(row.text:GetText()), row.state } end
        return list
      end

      it("greys a holder who isn't in the raid, with why", function()
        ns.Raids.Get("raid00001").reserves[4][#ns.Raids.Get("raid00001").reserves[4] + 1] =
          holder("Cy Dune", "SR")
        undone()
        local box = opened()
        press(box.choice)
        local got = {}
        for _, i in ipairs(items(ns.Loot.pickMenu)) do got[i[1]] = i[2] end
        assert.equal("disabled", got["Cy Dune"])
        assert.equal("normal", got[TESSALY])
      end)

      it("says so when nobody else reserved it, and the other choices work", function()
        undone({ char = SEFA, item = 6 })
        local box = opened()
        press(box.choice)
        assert.equal("Nobody else reserved it", items(ns.Loot.pickMenu)[1][1])
        local menu = ns.Loot.pickMenu
        local db
        for _, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == "Disenchant/bank" then db = row end
        end
        wow.click(function() db.scripts.OnClick(db) end)
        wow.advance(1)
        assert.is_true(box.post:IsEnabled())
      end)

      it("a hard reserve holder reads as one in the line", function()
        undone({ char = SEFA, item = 2, method = "SR" })
        local box = opened()
        press(box.choice)
        local menu = ns.Loot.pickMenu
        assert.equal("Hard reserve", strip(menu.rows[2].sub:GetText()))
        wow.click(function() menu.rows[2].scripts.OnClick(menu.rows[2]) end)
        wow.advance(1)
        assert.is_truthy(box.preview:GetText():find(MAELIS, 1, true))
      end)

      it("the previous winner after all: the note box is empty", function()
        undone()
        local box = opened()
        press(box.choice)
        local menu = ns.Loot.pickMenu
        local last = menu.rows[#menu.rows]
        wow.click(function() last.scripts.OnClick(last) end)
        wow.advance(1)
        assert.equal("", box.note:GetText())
      end)

      it("the Disenchant/bank award undone has no previous winner to choose", function()
        undone({ char = false, method = "DISENCHANT_BANK" })
        local box = opened()
        press(box.choice)
        for _, i in ipairs(items(ns.Loot.pickMenu)) do assert.are_not.equal(SEFA, i[1]) end
        assert.is_truthy(box.intro:GetText():find("went to disenchant/bank", 1, true))
      end)

      it("in practice mode the line carries [Practice] and posts as usual", function()
        wow.slash("/bf practice")
        undone({ char = SEFA, item = 4, method = "SR", practice = true })
        awardsTab()
        press(drawnPieces("head")[1])
        press(drawnPieces("award")[1].buttons.pick)
        local box = ns.Loot.drawn.awardPool.pick[1]
        press(box.choice)
        local menu = ns.Loot.pickMenu
        wow.click(function() menu.rows[2].scripts.OnClick(menu.rows[2]) end)
        wow.advance(1)
        assert.is_truthy(box.preview:GetText():find("[Practice]", 1, true))
        press(box.post)
        assert.is_truthy(wow.sent[#wow.sent].text:find("[Practice]", 1, true))
      end)

      it("a crowded list of members scrolls inside the menu", function()
        undone()
        local box = opened()
        press(box.choice)
        local menu = ns.Loot.pickMenu
        local someone
        for _, row in ipairs(menu.rows) do
          if strip(row.text:GetText()) == "Someone else in the raid" then someone = row end
        end
        wow.click(function() someone.scripts.OnClick(someone) end)
        wow.advance(1)
        press(box.member)
        assert.is_true(ns.Loot.memberMenu:IsShown())
      end)

      it("lays the picker under its row and the rows below it further down", function()
        undone()
        give({ char = TESSALY, item = 2 })
        local box = opened()
        local first, second = drawnPieces("award")[1], drawnPieces("award")[2]
        assert.is_true(y(box) >= y(first) + 32)
        assert.is_true(y(second) >= y(box) + box:GetHeight())
        local withPicker = y(second)
        press(first.buttons.pick)
        assert.is_true(y(second) < withPicker)
      end)
    end)

    describe("the practice group", function()
      before_each(function() wow.slash("/bf practice") end)

      it("sits at the foot, closed until opened, with its own heading", function()
        give({ char = SEFA })
        give({ char = TESSALY, practice = true })
        awardsTab()
        local view = ns.Loot.AwardsView()
        assert.equal(2, #view.groups)
        local last = view.groups[2]
        assert.same({ "Practice awards", true, "1 award · never sent to the guild site" },
          { last.heading, last.practice, last.count })
        local heads = drawnPieces("head")
        assert.equal("Practice awards", heads[2].name:GetText())
        assert.is_nil(rowOf(TESSALY))
        press(heads[2])
        assert.is_not_nil(rowOf(TESSALY))
        press(drawnPieces("head")[2])
        assert.is_nil(rowOf(TESSALY))
      end)

      it("alone still draws the list", function()
        give({ char = TESSALY, practice = true })
        awardsTab()
        assert.is_true(ns.Loot.drawn.list:IsShown())
        assert.equal(1, #drawnPieces("head"))
      end)

      it("lists a Test drop's award (made with no raid) whichever raid is selected, hidden with practice off",
        function()
          give({ char = TESSALY, practice = true, noRaid = true })
          awardsTab()
          assert.equal("Practice awards", ns.Loot.AwardsView().groups[1].heading)
          assert.is_true(ns.Loot.drawn.list:IsShown())
          wow.slash("/bf practice")
          awardsTab()
          assert.is_true(ns.Loot.AwardsView().empty)
        end)

      it("undoes a Test drop's award, though the player isn't the loot master", function()
        local key = give({ char = TESSALY, practice = true, noRaid = true })
        wow.state.lootMethod = { "master", nil, 2 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        assert.is_false(ns.Popup.IsLootMaster())
        awardsTab()
        local row = ns.Loot.AwardsView().groups[1].rows[1]
        assert.is_nil(row.undo.reason)
        assert.is_true(ns.Loot.AwardAct(key, "undo") ~= nil)
        assert.is_true(ns.Records.Get(key).voided)
      end)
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
      ns.Window.Refresh()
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

  describe("roll-offs and practice mode (#298)", function()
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
    local function press(button)
      wow.click(function() button.scripts.OnClick(button) end)
      wow.advance(1)
    end
    local function words(row)
      local list = {}
      for _, key in ipairs({ "pick", "award", "roll", "db" }) do
        if row[key]:IsShown() then list[#list + 1] = row[key].label:GetText() end
      end
      if row.more:IsShown() then list[#list + 1] = "More" end
      return list
    end
    local function rolled(name, n)
      wow.fire("CHAT_MSG_SYSTEM", name .. " rolls " .. n .. " (1-100)")
      wow.advance(1)
    end
    -- The first drawn row's answer, as its text shows it.
    local function said(row) return strip(row.answer.whole or row.answer:GetText()) end
    local function called(id)
      return date("%H:%M", ns.Rolls.Result(id).at)
    end
    -- Item 4 is a soft reserve roll-off between Sefa, Tessaly and Doran; item 6 nobody's.
    local function start(item)
      local id = hold(item)
      open()
      local row = drawn()[#drawn()]
      press(row.roll)
      return id, drawn()[#drawn()]
    end

    before_each(function() load() end)

    it("shows Start roll-off on a roll-off and Start open roll on an open roll, no confirm", function()
      for _, item in ipairs({ 3, 4, 6 }) do hold(item) end
      open()
      local rows = drawn()
      assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(rows[1]))
      assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(rows[2]))
      assert.same({ "Start open roll", "Disenchant/bank", "More" }, words(rows[3]))
      assert.equal("primary", rows[1].roll.kind)
      assert.is_true(rows[1].roll:IsEnabled())
      press(rows[2].roll)
      assert.same({ "Roll for " .. link(4, "Item 4") .. ": " .. SEFA .. ", " .. TESSALY .. " and " .. DORAN
        .. " (soft reserve)" }, lines())
      assert.is_nil(ns.Loot.Note(rows[2].key))
    end)

    it("calls an open roll from Start open roll", function()
      hold(6)
      open()
      press(drawn()[1].roll)
      assert.same({ "Open roll for " .. link(6, "Item 6") .. OPEN_SUFFIX }, lines())
      assert.equal("open", ns.Loot.Roll(ns.Loot.Rows()[1]).result.kind)
    end)

    it("greys Start for anyone but the loot master", function()
      hold(4)
      wow.state.lootMethod = { "master", 2, 2 }
      wow.state.group[2] = ME
      open()
      local actions = ns.Loot.Actions(ns.Loot.Rows()[1], false)
      assert.equal(ns.Loot.ONLY_LM, actions[1].reason)
    end)

    describe("a soft reserve roll-off reading rolls (roll-called)", function()
      local id, row
      before_each(function() id, row = start(4) end)

      it("says how many rolled, with a Rolling pill and the winner so far to award", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        row = drawn()[1]
        local at = called(id)
        assert.equal("Roll-off called at " .. at .. ": 2 of 3 have rolled.", said(row))
        assert.same({ "Award to Sefa", "More" }, words(row))
        assert.is_true(row.rollPills.called:IsShown())
        assert.is_false(row.rollPills.tie:IsShown() or row.rollPills.done:IsShown())
        assert.is_false(row.bar:IsShown())
        assert.is_true(row.inset:IsShown())
        assert.equal("Soft reserve roll-off · called in raid chat at " .. at,
          strip(row.inset.title:GetText()))
        assert.equal(ns.Loot.ROLL_HINTS.called, row.inset.rollPart.hint:GetText())
        assert.is_true(row.inset.rollPart.call:IsShown() and row.inset.rollPart.stop:IsShown())
        -- The inset is laid out under the row's two lines: its header, three rows and the hint.
        local inset = row.inset
        assert.is_true(inset:GetHeight() >= 10 + 13 + 8 + 22 + 1 + 3 * 28 + 10 + 24)
        assert.equal(54 - 1 + inset:GetHeight() + 10 - 0, row:GetHeight())
      end)

      it("lists the players by roll, those yet to roll last, with their reserve and wins tonight", function()
        rolled(TESSALY, 42)
        rolled(SEFA, 87)
        local part = drawn()[1].inset.rollPart
        local list = {}
        for i = 1, part.shown do
          local line = part.lines[i]
          list[i] = { strip(line.name:GetText()), line.roll:GetText(), line.won:GetText(), line.sr:IsShown() }
        end
        assert.same({ { SEFA, "87", "0", true }, { TESSALY, "42", "0", true },
          { DORAN, "Not rolled yet", "0", true } }, list)
        assert.is_true(part.lines[1].fill:IsShown())
        assert.is_false(part.lines[2].fill:IsShown())
        assert.same({ "PLAYER", "RESERVE", "ROLL", "WON TONIGHT" }, { part.cols[1]:GetText(),
          part.cols[2]:GetText(), part.cols[3]:GetText(), part.cols[4]:GetText() })
      end)

      it("keeps the rolls it read before Disenchant/bank and Loot council could show", function()
        local actions = ns.Loot.Actions(ns.Loot.Rows()[1], true)
        for _, a in ipairs(actions) do assert.not_equal("db", a.key) end
        assert.equal("Nobody has rolled yet.", actions[1].reason)
        assert.equal("Award", actions[1].words)
      end)

      it("says Everyone rolled, and the highest, once all have (roll-done)", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        rolled(DORAN, 64)
        row = drawn()[1]
        assert.equal("Everyone rolled. Highest: " .. SEFA .. ", 87.", said(row))
        assert.same({ "Award to Sefa", "More" }, words(row))
        assert.is_true(row.rollPills.done:IsShown())
        assert.is_false(row.rollPills.called:IsShown())
        assert.equal(ns.Loot.ROLL_HINTS.done, row.inset.rollPart.hint:GetText())
      end)

      it("awards the highest once: recorded, sent, announced, with the roll, the copy owed", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        wow.sent = {}
        press(drawn()[1].roll)
        local list = ops()
        assert.equal(1, #list)
        assert.same({ "SR", 87, SEFA }, { list[1].method, list[1].roll, list[1].char })
        assert.equal("sefaoakhollow", list[1].user)
        assert.equal(1, #lines())
        assert.is_truthy(lines()[1]:find("soft reserve", 1, true))
        for _ = 1, 10 do
          wow.state.time = wow.state.time + 1
          wow.advance(1)
        end
        local count = 0
        for _, m in ipairs(wow.addonMessages) do
          local chunk = ns.Sync.ParseChunk(m.text)
          if chunk and chunk.piece == ns.OpText.Encode(list[1]) then count = count + 1 end
        end
        assert.equal(1, count)
        assert.is_not_nil(ns.Drops.Get(id).key)
        assert.is_nil(ns.Rolls.Reading())
        assert.same({}, ns.Loot.Rows())
      end)

      it("awards the name picked in the table instead, and picking it again lets go", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        assert.is_true(ns.Loot.PickRoll(drawn()[1].key, TESSALY))
        row = drawn()[1]
        assert.same({ "Award to Tessaly", "More" }, words(row))
        assert.is_true(ns.Loot.PickRoll(row.key, TESSALY))
        assert.same({ "Award to Sefa", "More" }, words(drawn()[1]))
        assert.is_false(ns.Loot.PickRoll(row.key, DORAN)) -- hasn't rolled
        assert.is_true(ns.Loot.PickRoll(row.key, TESSALY))
        press(drawn()[1].roll)
        assert.same({ TESSALY, 42 }, { ops()[1].char, ops()[1].roll })
      end)

      -- The line in the roll table for a name, after the rows are drawn.
      local function lineOf(name)
        local part = drawn()[1].inset.rollPart
        for i = 1, part.shown do
          if part.lines[i].entry.name == name then return part.lines[i] end
        end
      end

      it("shows Don't count on each rolled line and none on a player yet to roll (#384)", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        assert.equal("Don't count", lineOf(SEFA).void.label:GetText())
        assert.is_true(lineOf(SEFA).void:IsShown() and lineOf(TESSALY).void:IsShown())
        assert.is_false(lineOf(DORAN).void:IsShown())
        assert.is_false(lineOf(SEFA).voidTag:IsShown())
      end)

      it("voids a roll: greyed and tagged, Count it in its place, the winner moves on (#384)", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        press(lineOf(SEFA).void)
        local line = lineOf(SEFA)
        assert.equal("Count it", line.void.label:GetText())
        assert.equal("Not counted by you", line.voidTag:GetText())
        assert.is_true(line.voidTag:IsShown())
        assert.is_true(line.name:GetAlpha() < 1 and line.won:GetAlpha() < 1 and line.roll:GetAlpha() < 1)
        assert.equal(1, lineOf(TESSALY).name:GetAlpha())
        assert.equal(TESSALY, drawn()[1].inset.rollPart.lines[1].entry.name)
        assert.same({ "Award to Tessaly", "More" }, words(drawn()[1]))
        assert.is_false(drawn()[1].inset.rollPart.lines[3].fill:IsShown())
        press(line.void)
        assert.equal("Don't count", lineOf(SEFA).void.label:GetText())
        assert.same({ "Award to Sefa", "More" }, words(drawn()[1]))
      end)

      it("leaves a voided roll out of a done roll-off and a tie (#384)", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        rolled(DORAN, 87)
        assert.equal("tie", ns.Loot.Roll(ns.Loot.Rows()[1]).state)
        press(lineOf(DORAN).void)
        -- Not done: the voided player may roll again.
        assert.equal("called", ns.Loot.Roll(ns.Loot.Rows()[1]).state)
        assert.same({ "Award to Sefa", "More" }, words(drawn()[1]))
        rolled(DORAN, 20)
        assert.equal("done", ns.Loot.Roll(ns.Loot.Rows()[1]).state)
        assert.same({ "Award to Sefa", "More" }, words(drawn()[1]))
      end)

      it("loses a voided player's pick, and can't pick them (#384)", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        assert.is_true(ns.Loot.PickRoll(drawn()[1].key, TESSALY))
        press(lineOf(TESSALY).void)
        assert.is_false(ns.Loot.PickRoll(drawn()[1].key, TESSALY))
        assert.same({ "Award to Sefa", "More" }, words(drawn()[1]))
        press(lineOf(TESSALY).void)
        assert.same({ "Award to Sefa", "More" }, words(drawn()[1]))
      end)

      it("awards the next highest after a void (#384)", function()
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        press(lineOf(SEFA).void)
        press(drawn()[1].roll)
        assert.same({ TESSALY, 42 }, { ops()[1].char, ops()[1].roll })
      end)

      it("says why Count it is refused while they have another counted roll (#384)", function()
        rolled(SEFA, 87)
        press(lineOf(SEFA).void)
        rolled(SEFA, 10)
        assert.equal("Don't count", lineOf(SEFA).void.label:GetText())
        assert.same({ nil, "already counted" }, { ns.Loot.CountRoll(drawn()[1].key, SEFA, true) })
        assert.equal("Already has a counted roll.", ns.Loot.Note(drawn()[1].key))
      end)

      it("greys the button for anyone but the loot master (#384)", function()
        rolled(SEFA, 87)
        assert.is_true(lineOf(SEFA).void:IsEnabled())
        wow.state.lootMethod = { "master", 2, 2 }
        wow.state.group[2] = CORWIN
        assert.is_false(ns.Popup.IsLootMaster())
        assert.same({ nil, "not ready" }, { ns.Loot.CountRoll(ns.Loot.Rows()[1].key, SEFA, false) })
        assert.same({}, ns.Rolls.Result(id).voided)
        -- Another officer's view has no roll table at all, so no button to press.
        open()
        for _, r in ipairs(drawn()) do assert.is_false(r.inset:IsShown() and r.inset.rolling == true) end
      end)

      it("Stop ends it: the row asks to start again, and Call again calls it once more", function()
        rolled(SEFA, 87)
        press(drawn()[1].inset.rollPart.stop)
        row = drawn()[1]
        assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(row))
        assert.is_false(row.inset:IsShown())
        assert.is_nil(ns.Rolls.Reading())
        press(row.roll)
        assert.equal(2, #lines())
        rolled(DORAN, 10)
        assert.equal("Roll-off called at " .. called(id) .. ": 1 of 3 have rolled.", said(drawn()[1]))
        wow.sent = {}
        press(drawn()[1].inset.rollPart.call)
        assert.equal(1, #lines())
        assert.equal("Roll-off called at " .. called(id) .. ": 0 of 3 have rolled.", said(drawn()[1]))
      end)

      it("greys another row's Start roll-off while this one reads, with its reason", function()
        local other = hold(3)
        wow.advance(1)
        open()
        local rows = drawn()
        assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(rows[2]))
        assert.is_false(rows[2].roll:IsEnabled())
        assert.equal(ns.Loot.ROLL_BUSY, rows[2].roll.reason)
        wow.sent = {}
        wow.click(function() assert.same({ nil, "another roll" }, { ns.Loot.Act(rows[2].key, "start") }) end)
        assert.equal(0, #lines())
        assert.equal(ns.Loot.ROLL_BUSY, ns.Loot.Note(rows[2].key))
        -- Once the first is stopped, the other may start.
        press(rows[1].inset.rollPart.stop)
        assert.is_true(drawn()[2].roll:IsEnabled())
        assert.is_not_nil(other)
      end)
    end)

    describe("a roll-off whose copy left the list (#379)", function()
      -- A greyed button says why on hover, and the tooltip goes when the mouse leaves.
      local function saysWhy(button)
        assert.is_true(button:IsShown())
        assert.is_false(button:IsEnabled())
        GameTooltip:Hide()
        assert.is_true(wow.hover(button))
        assert.is_true(GameTooltip:IsShown())
        assert.equal(button, GameTooltip.owner)
        assert.same({ button.label:GetText(), button.reason }, GameTooltip.lines)
        assert.is_true(wow.hover(button, "OnLeave"))
        assert.is_false(GameTooltip:IsShown())
      end

      it("greys no row's Start once the copy it was reading for is gone from the bags", function()
        local id = start(4)
        hold(3)
        hold(6)
        wow.advance(1)
        assert.equal(ns.Loot.ROLL_BUSY, drawn()[2].roll.reason)
        saysWhy(drawn()[2].roll)
        -- Its copy leaves the bags outside the add-on: unresolved, with no copy to pick, so not listed.
        wow.setBag(0, 1, nil)
        wow.advance(1)
        assert.equal("unresolved", ns.Drops.Get(id).state)
        local rows = drawn()
        assert.equal(2, #rows)
        for _, row in ipairs(rows) do
          assert.is_true(row.roll:IsEnabled())
          assert.is_nil(ns.Loot.StartReason(ns.Loot.Rows()[1]))
        end
        assert.is_true(ns.Rolls.Result(id).over)
        press(rows[2].roll)
        assert.equal(rows[2].model.drop, ns.Rolls.Reading())
      end)

      it("says why a greyed Award or Start is greyed, on hover", function()
        start(4)
        -- Nobody has rolled yet: the primary reads Award, greyed.
        saysWhy(drawn()[1].roll)
        assert.equal("Nobody has rolled yet.", drawn()[1].roll.reason)
      end)

      it("says why another officer's Award is greyed, on hover", function()
        wow.state.lootMethod = { "master", nil, 2 }
        wow.fire("CHAT_MSG_ADDON", "BFSESS1", ("B;s7k2m4;1/1;%d;SHY001;%d;Anetheron;2;HR;%s"):format(
          1792001100, 1792001100, MAELIS), "RAID", CORWIN)
        open()
        local award = drawn()[1].award
        assert.equal(ns.Loot.ONLY_LM, award.reason)
        saysWhy(award)
      end)
    end)

    describe("a tie (roll-tie)", function()
      local id, row
      before_each(function()
        id, row = start(4)
        rolled(SEFA, 87)
        rolled(TESSALY, 42)
        rolled(DORAN, 87)
        row = drawn()[1]
      end)

      it("names the tied players, with the amber bar, a Tie pill and Re-roll the tie", function()
        assert.equal("A tie at 87: " .. SEFA .. " and " .. DORAN .. ".", said(row))
        assert.same({ "Re-roll the tie", "More" }, words(row))
        assert.is_true(row.rollPills.tie:IsShown())
        assert.is_true(row.bar:IsShown())
        assert.equal("Soft reserve roll-off · called in raid chat at " .. called(id)
          .. " · tie re-rolls only the tied players", strip(row.inset.title:GetText()))
        local part = row.inset.rollPart
        assert.equal("Re-roll posts a new call for the two tied players only.", part.hint:GetText())
        assert.is_true(part.lines[1].fill:IsShown() and part.lines[2].fill:IsShown())
      end)

      it("re-rolls the two tied players only, posts the call once and counts only their new rolls", function()
        wow.sent = {}
        press(row.roll)
        assert.same({ "Tie for " .. link(4, "Item 4") .. ": " .. SEFA .. " and " .. DORAN .. ", roll again" },
          lines())
        rolled(TESSALY, 99) -- not in the tie
        rolled(SEFA, 10)
        row = drawn()[1]
        assert.equal("Roll-off called at " .. called(id) .. ": 1 of 2 have rolled.", said(row))
        rolled(DORAN, 20)
        assert.equal("Everyone rolled. Highest: " .. DORAN .. ", 20.", said(drawn()[1]))
      end)

      it("greys Re-roll the tie in a boss fight, with the reason", function()
        wow.bossFight(true)
        ns.Window.Refresh()
        wow.advance(1)
        assert.is_false(drawn()[1].roll:IsEnabled())
        assert.equal(ns.Loot.ROLL_FIGHT_AGAIN, drawn()[1].roll.reason)
      end)
    end)

    describe("rolls the game hid (roll-hidden)", function()
      local id, row
      local function hideRolls()
        wow.fire("CHAT_MSG_SYSTEM", wow.secret)
        wow.advance(1)
        row = drawn()[1]
      end
      local function type(name, text)
        for i = 1, row.inset.rollPart.shown do
          local line = row.inset.rollPart.lines[i]
          if line.entry.name == name then
            line.field:SetText(text)
            line.field.scripts.OnTextChanged(line.field, true)
            for _, hook in ipairs(line.field.hooks.OnTextChanged or {}) do hook(line.field, true) end
          end
        end
        wow.advance(1)
        row = drawn()[1]
      end
      before_each(function()
        id = start(4)
        hideRolls()
      end)

      it("asks for the rolls to be typed in, with the amber bar and the pill", function()
        assert.equal(ns.Loot.ROLL_HIDDEN, said(row))
        assert.is_true(row.rollPills.hidden:IsShown())
        assert.is_true(row.bar:IsShown())
        assert.equal("Soft reserve roll-off · called in raid chat at " .. called(id),
          strip(row.inset.title:GetText()))
        local part = row.inset.rollPart
        assert.same({ "PLAYER", "ROLL" }, { part.cols[1]:GetText(), part.cols[2]:GetText() })
        assert.is_false(part.cols[3]:IsShown() or part.cols[4]:IsShown())
        assert.equal(3, part.shown)
        assert.is_true(part.lines[1].field:IsShown())
        assert.is_false(part.lines[1].roll:IsShown())
        assert.equal("Chat showed the rolls as hidden in the fight. Type each one in; the highest is chosen."
          .. " A roll you leave empty counts as not rolled.", part.hint:GetText())
      end)

      it("shows no Don't count button: a typed roll is cleared instead (#384)", function()
        type(SEFA, "50")
        local part = row.inset.rollPart
        for i = 1, part.shown do assert.is_false(part.lines[i].void:IsShown()) end
        assert.same({ nil, "hidden" }, { ns.Loot.CountRoll(row.key, SEFA, false) })
        assert.equal("The rolls are hidden: clear the box instead.", ns.Loot.Note(row.key))
      end)

      it("has nothing to award until a roll is typed in", function()
        assert.same({ "Award", "More" }, words(row))
        assert.is_false(row.roll:IsEnabled())
        assert.equal(ns.Loot.ROLL_NONE_TYPED, row.roll.reason)
      end)

      it("chooses the highest typed roll; a roll left empty counts as not rolled", function()
        type(SEFA, "87")
        type(TESSALY, "42")
        assert.same({ "Award to Sefa", "More" }, words(row))
        type(SEFA, "")
        assert.same({ "Award to Tessaly", "More" }, words(row))
        type(SEFA, "88")
        assert.same({ "Award to Sefa", "More" }, words(row))
      end)

      it("won't choose between equal highest rolls, and refuses a roll that isn't 1 to 100", function()
        type(SEFA, "50")
        type(TESSALY, "50")
        assert.same({ "Award", "More" }, words(row))
        assert.equal(ns.Loot.ROLL_SAME, row.roll.reason)
        type(TESSALY, "500")
        assert.equal(ns.Loot.ROLL_BAD, row.roll.reason)
        type(TESSALY, "abc")
        assert.equal(ns.Loot.ROLL_BAD, row.roll.reason)
        type(TESSALY, "7")
        assert.same({ "Award to Sefa", "More" }, words(row))
      end)

      it("awards the highest typed roll once, with that roll", function()
        type(SEFA, "50")
        type(DORAN, "61")
        press(row.roll)
        assert.equal(1, #ops())
        assert.same({ DORAN, 61, "SR" }, { ops()[1].char, ops()[1].roll, ops()[1].method })
        assert.is_not_nil(ns.Drops.Get(id).key)
      end)

      it("is stopped or called again the same way", function()
        press(row.inset.rollPart.stop)
        assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(drawn()[1]))
      end)
    end)

    it("greys Start roll-off in a boss fight, with the reason", function()
      hold(4)
      wow.bossFight(true)
      open()
      local row = drawn()[1]
      assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(row))
      assert.is_false(row.roll:IsEnabled())
      assert.equal("Rolls are hidden in a boss fight. Start it when the fight ends.", row.roll.reason)
      wow.click(function() assert.same({ nil, "fight" }, { ns.Loot.Act(row.key, "start") }) end)
      assert.equal(0, #lines())
      assert.equal(ns.Loot.FIGHT_REFUSAL, ns.Loot.Note(row.key))
    end)

    it("starts an open roll instead from More, and only on a copy that isn't an open roll", function()
      local id = hold(2)
      hold(6)
      open()
      local rows = drawn()
      local choices = ns.Loot.MoreChoices(rows[1].model)
      assert.equal("open", choices[2].key)
      assert.is_nil(choices[2].reason)
      for _, choice in ipairs(ns.Loot.MoreChoices(rows[2].model)) do assert.not_equal("open", choice.key) end
      press(rows[1].more)
      local menu = ns.Loot.moreMenu
      local picked
      for i, item in ipairs(menu.items or {}) do
        if item.words == "Start an open roll instead" then picked = i end
      end
      assert.is_truthy(picked or menu.rows)
      wow.click(function() assert(ns.Loot.Act(rows[1].key, "open")) end)
      assert.same({ "Open roll for " .. link(2, "Item 2") .. OPEN_SUFFIX }, lines())
      assert.equal("open", ns.Rolls.Result(id).kind)
      -- While a roll-off shows, the row's More menu doesn't offer it again.
      for _, choice in ipairs(ns.Loot.MoreChoices(drawn()[1].model)) do
        assert.not_equal("open", choice.key)
      end
    end)

    it("awards an open roll's highest to Open roll with their roll", function()
      local id = hold(6)
      open()
      press(drawn()[1].roll)
      rolled(CORWIN, 33)
      rolled(DORAN, 71)
      assert.equal("Open roll called at " .. called(id) .. ": 2 have rolled.", said(drawn()[1]))
      press(drawn()[1].roll)
      assert.same({ "OPEN_ROLL", 71, DORAN }, { ops()[1].method, ops()[1].roll, ops()[1].char })
    end)

    it("tags main spec and off spec in an open roll, and awards the main spec (#383)", function()
      local id = hold(6)
      open()
      press(drawn()[1].roll)
      wow.fire("CHAT_MSG_SYSTEM", DORAN .. " rolls 98 (1-99)")
      rolled(CORWIN, 33)
      local view = ns.Loot.Roll(ns.Loot.Rows()[1])
      assert.same({ { CORWIN, "MS" }, { DORAN, "OS" } },
        { { view.entries[1].name, view.entries[1].spec }, { view.entries[2].name, view.entries[2].spec } })
      assert.equal(CORWIN, view.winner.name)
      assert.equal(33, view.best)
      assert.is_nil(view.bestSpec)
      press(drawn()[1].roll)
      assert.same({ "OPEN_ROLL", 33, CORWIN }, { ops()[1].method, ops()[1].roll, ops()[1].char })
      assert.is_not_nil(ns.Drops.Get(id).key)
    end)

    it("highlights only the main spec tie, not an off spec roll of the same number", function()
      hold(6)
      open()
      press(drawn()[1].roll)
      rolled(CORWIN, 50)
      rolled(DORAN, 50)
      wow.fire("CHAT_MSG_SYSTEM", SEFA .. " rolls 50 (1-99)")
      local row = drawn()[1]
      local view = ns.Loot.Roll(ns.Loot.Rows()[1])
      assert.equal("tie", view.state)
      assert.equal(2, #view.top)
      local shown = row.inset.rollPart.lines
      assert.same({ true, true, false },
        { shown[1].fill:IsShown(), shown[2].fill:IsShown(), shown[3].fill:IsShown() })
      assert.equal("OS", view.entries[3].spec)
    end)

    it("awards the highest off spec roll when nobody rolled main spec, saying so", function()
      hold(6)
      open()
      press(drawn()[1].roll)
      wow.fire("CHAT_MSG_SYSTEM", DORAN .. " rolls 40 (1-99)")
      wow.fire("CHAT_MSG_SYSTEM", CORWIN .. " rolls 60 (1-99)")
      local view = ns.Loot.Roll(ns.Loot.Rows()[1])
      assert.equal(CORWIN, view.winner.name)
      assert.equal("OS", view.bestSpec)
      assert.equal("OS", view.entries[1].spec)
    end)

    it("asks for the boss first when the copy has none, then awards", function()
      load({ bosses = { { id = "b_anetheron", name = "Anetheron", trash = false, items = { 4 } },
        { id = "b_kazrogal", name = "Kaz'rogal", trash = false, items = { 4 } } } })
      local id = hold(4)
      open()
      press(drawn()[1].roll)
      rolled(SEFA, 50)
      local _, why, meant = ns.Loot.Act(drawn()[1].key, "rollaward")
      assert.equal("boss", why)
      assert.equal(0, #ops())
      assert(ns.Loot.Act(drawn()[1].key, "rollaward", "b_kazrogal", meant))
      assert.equal(1, #ops())
      assert.is_not_nil(ns.Drops.Get(id).key)
    end)

    it("refuses an award whose answer changed while the boss list was open", function()
      hold(4)
      open()
      press(drawn()[1].roll)
      rolled(SEFA, 50)
      local stale = "raid00001;rollaward;" .. TESSALY .. ";42"
      assert.same({ nil, "answer changed" }, { ns.Loot.Act(drawn()[1].key, "rollaward", nil, stale) })
      assert.equal(0, #ops())
    end)

    it("reads the same rolls as Rolls does, for the same lines", function()
      local id = hold(4)
      open()
      press(drawn()[1].roll)
      rolled(SEFA, 87)
      rolled("Somebody Else", 99)
      rolled(SEFA, 12)
      wow.fire("CHAT_MSG_SYSTEM", TESSALY .. " rolls 500 (1-1000)")
      local view = ns.Loot.Roll(ns.Loot.Rows()[1])
      local result = ns.Rolls.Result(id)
      assert.equal(result.rolled, 1)
      assert.equal(3, #result.ignored)
      assert.equal(87, view.entries[1].roll)
      assert.equal(SEFA, view.winner.name)
    end)

    describe("on the corpse", function()
      before_each(function()
        ns.Popup.PickBoss("b_anetheron")
        corpse({ { id = 4 } })
        open()
      end)

      it("starts, reads and awards a corpse copy as the pop-up did", function()
        local row = drawn()[1]
        assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(row))
        press(row.roll)
        assert.equal(1, #lines())
        rolled(SEFA, 70)
        rolled(DORAN, 20)
        row = drawn()[1]
        assert.same({ "Award to Sefa", "More" }, words(row))
        press(row.roll)
        assert.equal(1, #wow.gives)
        assert.same({ SEFA, 70, "SR" }, { ops()[1].char, ops()[1].roll, ops()[1].method })
        assert.equal(2, #lines()) -- the call, then the award line, once
      end)

      it("starts an open roll instead on a corpse copy", function()
        local row = drawn()[1]
        wow.sent = {}
        wow.click(function() assert(ns.Loot.Act(row.key, "open")) end)
        assert.equal("Open roll for " .. link(4, "Item 4") .. OPEN_SUFFIX, lines()[1])
      end)

      it("awards a hidden roll typed in, by the pop-up's hidden hand-out", function()
        local row = drawn()[1]
        press(row.roll)
        wow.fire("CHAT_MSG_SYSTEM", wow.secret)
        wow.advance(1)
        ns.Loot.TypeRoll(drawn()[1].key, TESSALY, "55")
        wow.advance(1)
        assert.same({ "Award to Tessaly", "More" }, words(drawn()[1]))
        press(drawn()[1].roll)
        assert.same({ TESSALY, 55, "SR" }, { ops()[1].char, ops()[1].roll, ops()[1].method })
      end)
    end)

    describe("practice mode", function()
      before_each(function() wow.slash("/bf practice") end)

      it("shows the practice note with Turn off and a Practice pill, in design B's words", function()
        open()
        local section = ns.Window.sections.loot
        assert.is_true(section.practice:IsShown())
        assert.equal(WARN .. "Practice mode.|r Reserves are made up from your group. Nothing is recorded,"
          .. " announced or sent to the site.", section.practice.text:GetText())
        assert.equal("Turn off", section.practice.button.text:GetText())
        assert.is_true(ns.Window.pills.practice:IsShown())
        press(section.practice.button)
        assert.is_false(ns.Practice())
        assert.is_false(ns.Window.sections.loot.practice:IsShown())
        assert.is_false(ns.Window.pills.practice:IsShown())
      end)

      it("lists a Test drop's made-up copies like a real loot window's", function()
        assert(ns.TestDrop.Open())
        open()
        local rows = ns.Loot.Rows()
        assert.is_true(#rows >= 1)
        assert.equal(ns.TestDrop.ITEM, rows[1].item)
        assert.is_not_nil(rows[1].slot)
        assert.is_true(#drawn() >= 1)
      end)

      it("runs a roll-off and an award on a Test drop's copy as practice, with no raid", function()
        local rows
        for _ = 1, #ns.PracticeReserves.CASES do
          assert(ns.TestDrop.Open())
          rows = ns.Loot.Rows()
          if rows[1].kind == "hrroll" then break end
          ns.TestDrop.Close()
        end
        assert.equal("hrroll", rows[1].kind)
        open()
        local row = drawn()[1]
        assert.same({ "Start roll-off", "Disenchant/bank", "More" }, words(row))
        press(row.roll)
        assert.is_truthy(lines()[1]:find("[Practice] Roll for ", 1, true))
        local names = rows[1].names
        rolled(names[1], 30)
        rolled(names[2], 80)
        row = drawn()[1]
        assert.same({ "Award to " .. names[2]:match("^%S+"), "More" }, words(row))
        press(row.roll)
        local award = ns.Raids.NoRaidAwards()[1]
        assert.same({ names[2], 80, true }, { award.char, award.roll, award.practice })
        assert.equal(0, #ops())
      end)
    end)
  end)

  describe("the item's own tooltip on hover (#381)", function()
    local function enter(row) row.scripts.OnEnter(row) end
    local function leave(row) row.scripts.OnLeave(row) end

    before_each(function()
      load()
      GameTooltip:Hide()
    end)

    it("shows a Drops row's copy link with the reserves lines, and hides when the mouse leaves", function()
      hold(1)
      open()
      local row = drawn()[1]
      enter(row)
      assert.is_true(GameTooltip:IsShown())
      assert.equal(row, GameTooltip.owner)
      assert.equal(link(1), GameTooltip.link)
      assert.equal("Item 1", GameTooltip.lines[1])
      assert.equal("Bureaucracy reserves", GameTooltip.lines[3])
      leave(row)
      assert.is_false(GameTooltip:IsShown())
    end)

    it("adds the whole words of a cut answer under the item name", function()
      hold(1)
      open()
      local row = drawn()[1]
      row.answer.cut, row.answer.whole = true, "A very long answer, whole"
      enter(row)
      assert.equal("A very long answer, whole", GameTooltip.lines[#GameTooltip.lines])
    end)

    it("shows a cut item name whole as the tooltip's first line", function()
      hold(1, nil, nil)
      open()
      local row = drawn()[1]
      row.name.cut, row.name.whole = true, "Item 1"
      enter(row)
      assert.equal(row.name.whole, GameTooltip.lines[1])
    end)

    it("falls back to the cut-text tooltip when the copy has no item to show", function()
      hold(1)
      open()
      local row = drawn()[1]
      row.model = { key = row.key, item = 0 }
      row.name.cut, row.name.whole = true, "Whole name"
      enter(row)
      assert.is_false(GameTooltip:IsShown())
      assert.is_true(ns.Kit.sharedTooltip:IsShown())
      leave(row)
      assert.is_false(ns.Kit.sharedTooltip:IsShown())
    end)

    it("drops the tooltip when the row is drawn for another copy", function()
      hold(1)
      open()
      local row = drawn()[1]
      enter(row)
      row.key = "other"
      ns.Window.Refresh()
      wow.advance(1)
      assert.is_false(GameTooltip:IsShown())
    end)

    it("shows a To trade row's link", function()
      local id = hold(2, nil, nil, "for the next 1 hour.")
      wow.click(function()
        assert(ns.Owed.Award(id, { char = CORWIN, user = "corwinashdown", method = "HR" }))
      end)
      open()
      ns.Loot.SelectTab("trade")
      wow.advance(1)
      local row
      for _, r in ipairs(ns.Loot.drawn.tradeRows) do
        if r:IsShown() then row = r end
      end
      enter(row)
      assert.equal(link(2), GameTooltip.link)
      leave(row)
      assert.is_false(GameTooltip:IsShown())
    end)

    it("shows an Awards row's item by id", function()
      wow.state.items[1] = { name = "Item 1", link = link(1), icon = 1, quality = 4 }
      wow.state.time = wow.state.time + 60
      local op = assert(ns.Records.Award({ boss = "b_anetheron", item = 1, char = CORWIN, method = "HR",
        user = "corwinashdown" }))
      assert(ns.Records.Confirm(op.id))
      open()
      ns.Loot.SelectTab("awards")
      wow.advance(1)
      local row
      for _, piece in ipairs(ns.Loot.drawn.awardPool.award) do
        if piece:IsShown() then row = piece end
      end
      enter(row)
      assert.equal("item:1", GameTooltip.link)
      leave(row)
      assert.is_false(GameTooltip:IsShown())
    end)
  end)
end)
