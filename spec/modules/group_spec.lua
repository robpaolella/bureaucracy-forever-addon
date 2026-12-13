-- The Group section's part one (#201): design D's read-only roster and stand-by list
-- (design/215-group): which raid shows, the picker, the "as of" line, the rows in the raid page's
-- order, their marks and add-on column, the counts, and the missing and empty states.
local wow = require("spec.support.wow")

local ME, CORWIN, MAELIS, DORAN, THORN = "Ashla Brightwater", "Corwin Ashdown", "Maelis Thornbury",
  "Doran Fairweather", "Thorn Oakhart"
local NOW = 1792000000
local HOUR = 3600
local WARN = "|cffE9B872"

local function member(name, role, class)
  return { user = "u-" .. name, char = name, role = role, class = class }
end

-- A validated tree for a raid; fields override the rest.
local function tree(id, fields)
  local t = {
    formatVersion = 1, raid = id, code = id:sub(-5):upper() .. "1", env = "staging", name = "Onyxia's Lair",
    startsAt = NOW + 2 * HOUR, durationMin = 240, generated = NOW - 600,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "ony", name = "Onyxia", trash = false, items = { 1 } } },
    reserves = {}, awards = {},
    roster = { member(CORWIN, "tank", "warrior"), member(MAELIS, "tank", "druid"),
      member(DORAN, "healer", "paladin"), member(ME, "healer", "priest"), member(THORN, "dps", "hunter") },
    standby = { member("Gideon Ashford", "tank", "warrior"), member("Liora Fenwick", "healer", "priest") },
  }
  for k, v in pairs(fields or {}) do t[k] = v end
  -- false leaves a field out, as a copy made before rosters existed does.
  for k, v in pairs(t) do
    if v == false then t[k] = nil end
  end
  return t
end

describe("the Group section", function()
  local ns, G

  local function load(id, fields, origin)
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(id, fields), "0.1.0")), origin or "pasted")
    return id
  end

  local function strip(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

  local function open()
    if not ns.Window.frame or not ns.Window.frame:IsShown() then ns.Window.Toggle() end
    ns.Window.Select("group")
    wow.advance(1)
  end

  -- What the lists draw: { title, count, rows = { { name, state, addon, role } } } per list, and
  -- the note bar over them (nil when none).
  local function drawn()
    local lists, note, empty, last = {}, nil, nil, nil
    for _, entry in ipairs(G.Drawn().dyn.pieces) do
      local piece = entry.piece
      if piece.sentence then
        empty = piece
      elseif piece.count then
        last = { title = piece.title:GetText(), count = piece.count:GetText(), rows = {} }
        lists[#lists + 1] = last
      elseif piece.rows then
        for _, row in ipairs(piece.rows) do
          local texts = {}
          for i, cell in ipairs(row.cells) do
            texts[i] = type(cell.text) == "table" and cell.text:GetText() or cell:GetText()
          end
          last.rows[#last.rows + 1] = { cells = texts, row = row, state = row.state }
        end
      elseif piece.tone then
        note = piece
      elseif piece.text then
        last.none = piece.text:GetText()
      end
    end
    return lists, note, empty
  end

  before_each(function()
    ns = wow.start()
    G = ns.Group
    wow.state.player = ME
    wow.state.time = NOW
    -- Officer mode, with the loot master the player.
    wow.state.group = nil
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
  end)

  describe("which raid shows", function()
    local function pre() return G.View() end

    it("shows the group's chosen raid first, even over one the player is on", function()
      load("raidaaaaa", { startsAt = NOW + HOUR })
      load("raidbbbbb", { roster = { member(CORWIN, "tank", "warrior") }, standby = {} })
      assert(ns.Selection.ChooseRaid("raidbbbbb"))
      local view = pre()
      assert.are.equal("raidbbbbb", view.raid.id)
      assert.are.equal("group", view.why)
      assert.is_false(view.other)
    end)

    it("takes the one raid with the player on its roster or stand-by", function()
      load("raidaaaaa", { name = "Barrow Deeps", roster = { member(CORWIN, "tank") }, standby = {} })
      load("raidbbbbb", { name = "Hyjal Summit", startsAt = NOW + 24 * HOUR, roster = {},
        standby = { member(ME, "dps") } })
      local view = pre()
      assert.are.equal("raidbbbbb", view.raid.id)
      assert.are.equal("you", view.why)
    end)

    it("falls to the one under way when several raids have the player, or none do", function()
      load("raidaaaaa", { startsAt = NOW + HOUR })
      load("raidbbbbb", { startsAt = NOW - HOUR, name = "Barrow Deeps" })
      assert.are.equal("raidbbbbb", pre().raid.id)
      assert.are.equal("time", pre().why)
      -- none has the player
      load("raidaaaaa", { startsAt = NOW + HOUR, roster = {}, standby = {} })
      load("raidbbbbb", { startsAt = NOW - HOUR, name = "Barrow Deeps", roster = {}, standby = {} })
      assert.are.equal("raidbbbbb", pre().raid.id)
    end)

    it("takes the one starting soonest when none is under way", function()
      load("raidaaaaa", { startsAt = NOW + 3 * HOUR })
      load("raidbbbbb", { startsAt = NOW + HOUR, name = "Barrow Deeps" })
      load("raidccccc", { startsAt = NOW + 2 * HOUR, name = "Hyjal Summit" })
      assert.are.equal("raidbbbbb", pre().raid.id)
    end)

    it("an ended raid isn't picked: with only ended raids nothing is", function()
      load("raidaaaaa", { startsAt = NOW - 10 * HOUR, roster = {}, standby = {} })
      load("raidbbbbb", { startsAt = NOW - 20 * HOUR, roster = {}, standby = {} })
      local view = pre()
      assert.is_nil(view.raid)
      assert.are.same({ "Choose a raid", G.CHOOSE_NONE }, view.choose)
    end)

    it("picks none when two start together and the player is on neither roster", function()
      load("raidaaaaa", { startsAt = NOW + HOUR, roster = {}, standby = {} })
      load("raidbbbbb", { startsAt = NOW + HOUR, name = "Barrow Deeps", roster = {}, standby = {} })
      local view = pre()
      assert.is_nil(view.raid)
      assert.are.same({ "Choose a raid", "Onyxia's Lair and Barrow Deeps both start at "
        .. date("%H:%M", NOW + HOUR) .. ", and you're on neither roster. Choose whose lists to show." },
        view.choose)
    end)

    it("picks none when two raids with the player start together; and for two under way", function()
      load("raidaaaaa", { startsAt = NOW + HOUR })
      load("raidbbbbb", { startsAt = NOW + HOUR, name = "Barrow Deeps" })
      assert.are.equal("Onyxia's Lair and Barrow Deeps both start at " .. date("%H:%M", NOW + HOUR)
        .. ", and you're on both rosters. Choose whose lists to show.", pre().choose[2])
      load("raidaaaaa", { startsAt = NOW - HOUR, roster = {}, standby = {} })
      load("raidbbbbb", { startsAt = NOW - HOUR, name = "Barrow Deeps", roster = {}, standby = {} })
      assert.are.equal("Onyxia's Lair and Barrow Deeps are both under way, and you're on neither roster."
        .. " Choose whose lists to show.", pre().choose[2])
    end)

    it("passes over a chosen raid that isn't loaded, to the rule for the player's character", function()
      load("raidaaaaa", { name = "Barrow Deeps", roster = { member(CORWIN, "tank") }, standby = {} })
      load("raidbbbbb", { startsAt = NOW + 5 * HOUR })
      assert(ns.Selection.Apply("ZZZZZ1", NOW, CORWIN))
      assert.is_true(ns.Selection.Status().waiting)
      local view = pre()
      assert.are.equal("raidbbbbb", view.raid.id)
      assert.are.equal("you", view.why)
    end)

    it("draws the empty state Choose a raid for a tie, with the picker still there", function()
      load("raidaaaaa", { startsAt = NOW + HOUR, roster = {}, standby = {} })
      load("raidbbbbb", { startsAt = NOW + HOUR, name = "Barrow Deeps", roster = {}, standby = {} })
      open()
      local _, _, empty = drawn()
      assert.are.equal("Choose a raid", empty.title:GetText())
      assert.are.equal("Choose a raid", strip(G.Drawn().picker.text:GetText()))
      assert.is_false(G.Drawn().asOf:IsShown())
      assert.is_true(G.Drawn().group:IsShown())
      assert.are.equal("You're not in a group", G.Drawn().group:GetText())
      assert.is_false(G.Drawn().addons:IsShown())
    end)
  end)

  describe("the picker", function()
    before_each(function()
      load("raidaaaaa", { startsAt = NOW + HOUR })
      load("raidbbbbb", { startsAt = NOW + HOUR, name = "Barrow Deeps",
        roster = { member(CORWIN, "tank", "warrior"), member(ME, "dps", "priest") }, standby = {} })
      load("raidccccc", { startsAt = NOW + 26 * HOUR, name = "Hyjal Summit", roster = {},
        standby = { member(ME, "dps") } })
      assert(ns.Selection.ChooseRaid("raidaaaaa"))
      open()
    end)

    local function itemsOf() return G.Items(G.View()) end

    it("lists the loaded raids with their start and where the player is, then the note", function()
      local items = itemsOf()
      assert.are.equal("Onyxia's Lair", items[1].words)
      assert.are.equal(date("%a %H:%M", NOW + HOUR) .. " · the group's raid · you're on it", items[1].sub)
      assert.are.equal(date("%a %H:%M", NOW + HOUR) .. " · you're on it", items[2].sub)
      assert.are.equal(date("%a %H:%M", NOW + 26 * HOUR) .. " · you're on stand-by", items[3].sub)
      assert.is_true(items[1].selected)
      assert.are.equal("Only changes the lists shown here.", items[5].words)
      assert.are.equal("The group's raid stays as it is.", items[6].words)
      assert.is_true(items[5].disabled and items[6].disabled)
    end)

    it("opens from the field's click, and a pick changes the lists, not the group's raid", function()
      local before = { ns.db.activeRaid, ns.db.activeBy, ns.db.chosenBy, ns.db.selectionAt }
      local sent = #wow.addonMessages
      local chat = #wow.sent
      wow.click(function() G.Drawn().picker.scripts.OnClick(G.Drawn().picker) end)
      local menu = G.menu
      assert.is_true(menu:IsShown())
      local barrow
      for _, row in ipairs(menu.rows) do
        if row.item.words == "Barrow Deeps" then barrow = row end
      end
      wow.click(function() barrow.scripts.OnClick(barrow) end)
      assert.are.equal("raidbbbbb", G.Shown())
      assert.are.same(before, { ns.db.activeRaid, ns.db.activeBy, ns.db.chosenBy, ns.db.selectionAt })
      assert.are.equal("raidaaaaa", ns.Selection.Status().activeRaid)
      assert.are.equal(sent, #wow.addonMessages)
      assert.are.equal(chat, #wow.sent)
      assert.are.equal("Barrow Deeps  " .. date("%a %H:%M", NOW + HOUR),
        strip(G.Drawn().picker.text:GetText()))
    end)

    it("warns when the shown raid isn't the group's, with a button to show the group's raid", function()
      G.Pick("raidbbbbb")
      local _, note = drawn()
      assert.are.equal("warn", note.tone)
      assert.are.equal(WARN .. "Not the group's raid.|r These are Barrow Deeps's lists; the group's raid is "
        .. "Onyxia's Lair. Invites go to the people shown.", note.text:GetText())
      assert.are.equal("Show Onyxia's Lair", note.button.text:GetText())
      wow.click(function() note.button.scripts.OnClick(note.button) end)
      assert.are.equal("raidaaaaa", G.Shown())
      local _, none = drawn()
      assert.is_nil(none)
    end)

    it("shows no warning when the group has no raid", function()
      ns.Selection.Clear()
      G.Pick("raidbbbbb")
      local _, note = drawn()
      assert.is_nil(note)
    end)

    it("clicks the right raid when a removed one is replaced by one that reads the same", function()
      wow.click(function() G.Drawn().picker.scripts.OnClick(G.Drawn().picker) end)
      assert.is_true(ns.Raids.Remove("raidccccc", true))
      load("raidddddd", { startsAt = NOW + 26 * HOUR, name = "Hyjal Summit", roster = {},
        standby = { member(ME, "dps") } })
      wow.click(function() G.Drawn().picker.scripts.OnClick(G.Drawn().picker) end)
      local row
      for _, each in ipairs(G.menu.rows) do
        if each.item.words == "Hyjal Summit" then row = each end
      end
      wow.click(function() row.scripts.OnClick(row) end)
      assert.are.equal("raidddddd", G.Shown())
    end)

    it("falls back to the pre-pick when the picked raid is removed", function()
      G.Pick("raidbbbbb")
      assert.is_true(ns.Raids.Remove("raidbbbbb", true))
      assert.are.equal("raidaaaaa", G.Shown())
    end)
  end)

  describe("the lists", function()
    before_each(function()
      load("raidaaaaa")
      assert(ns.Selection.ChooseRaid("raidaaaaa"))
    end)

    it("draws Tanks, Healers and DPS in the raid page's order, then stand-by, with counts", function()
      open()
      local lists = drawn()
      local titles = {}
      for i, list in ipairs(lists) do titles[i] = list.title .. " " .. list.count end
      assert.are.same({ "Tanks 2 · 0 in group", "Healers 2 · 0 in group", "DPS 1 · 0 in group",
        "Stand-by 2 · 0 in group" }, titles)
      assert.are.equal(CORWIN, lists[1].rows[1].cells[1])
      assert.are.equal(MAELIS, lists[1].rows[2].cells[1])
      assert.are.equal(DORAN, lists[2].rows[1].cells[1])
      assert.are.equal("Gideon Ashford", lists[4].rows[1].cells[1])
      assert.are.equal("Tank", lists[4].rows[1].cells[2])
      assert.are.equal("Healer", lists[4].rows[2].cells[2])
    end)

    it("orders each role as the roster does, whatever the roster's own order", function()
      load("raidaaaaa", { roster = { member("Zed Aaaa", "dps"), member("Hal Bbbb", "healer"),
        member("Tom Cccc", "tank"), member("Amy Dddd", "dps") }, standby = {} })
      open()
      local lists = drawn()
      assert.are.same({ "Tanks", "Healers", "DPS" }, { lists[1].title, lists[2].title, lists[3].title })
      assert.are.same({ "Zed Aaaa", "Amy Dddd" }, { lists[3].rows[1].cells[1], lists[3].rows[2].cells[1] })
    end)

    it("draws names in their class colours, never class icons, and fg without a class", function()
      load("raidaaaaa", { roster = { member(CORWIN, "tank", "warrior"), member(MAELIS, "tank") },
        standby = {} })
      open()
      local rows = drawn()[1].rows
      local cells = rows[1].row.cells
      assert.same({ 0xC7 / 255, 0x9C / 255, 0x6E / 255 }, cells[1].textColor)
      assert.same({ ns.Kit.Color("fg") }, rows[2].row.cells[1].textColor)
      assert.is_nil(cells[1].icon)
    end)

    it("marks the player's own row You and selects it, with no mark on the others", function()
      open()
      local lists = drawn()
      local mine = lists[2].rows[2]
      assert.are.equal(ME, mine.cells[1])
      assert.are.equal("You", mine.cells[2])
      assert.are.equal("selected", mine.state)
      assert.are.equal("Not in group", lists[1].rows[1].cells[2])
      assert.are.equal("plain", lists[1].rows[1].state)
    end)

    it("marks who is in the group as a party, following GROUP_ROSTER_UPDATE", function()
      open()
      wow.state.group = { ME, CORWIN, "Gideon Ashford" }
      wow.fire("GROUP_ROSTER_UPDATE")
      local lists = drawn()
      assert.are.equal("In group", lists[1].rows[1].cells[2])
      assert.are.equal("Not in group", lists[1].rows[2].cells[2])
      assert.are.equal("In group", lists[4].rows[1].cells[3])
      -- the player counts in their list once grouped
      assert.are.same({ "Tanks 2 · 1 in group", "Healers 2 · 1 in group", "DPS 1 · 0 in group",
        "Stand-by 2 · 1 in group" }, (function()
        local out = {}
        for i, list in ipairs(lists) do out[i] = list.title .. " " .. list.count end
        return out
      end)())
      wow.disband()
      assert.are.equal("Not in group", drawn()[1].rows[1].cells[2])
      assert.are.equal("Tanks 2 · 0 in group", drawn()[1].title .. " " .. drawn()[1].count)
    end)

    it("recounts the player's own list when they alone join or leave a group", function()
      load("raidaaaaa", { roster = { member(ME, "healer") }, standby = {} })
      open()
      assert.are.equal("1 · 0 in group", drawn()[1].count)
      wow.state.group = { ME, "Stranger Unlisted" }
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.are.equal("1 · 1 in group", drawn()[1].count)
      wow.disband()
      assert.are.equal("1 · 0 in group", drawn()[1].count)
    end)

    it("marks who is in the group as a raid, and drops them when they leave", function()
      wow.state.group, wow.state.groupIsRaid = { ME, CORWIN, MAELIS, DORAN }, true
      open()
      local lists = drawn()
      assert.are.equal("In group", lists[1].rows[1].cells[2])
      assert.are.equal("In group", lists[1].rows[2].cells[2])
      assert.are.equal("In group", lists[2].rows[1].cells[2])
      wow.state.group = { ME, CORWIN }
      wow.fire("GROUP_ROSTER_UPDATE")
      lists = drawn()
      assert.are.equal("In group", lists[1].rows[1].cells[2])
      assert.are.equal("Not in group", lists[1].rows[2].cells[2])
    end)

    it("draws the add-on column: version, out of date beside an older one, a dash for unseen", function()
      wow.state.group, wow.state.groupIsRaid = { ME, CORWIN, MAELIS }, true
      wow.state.lootMethod = { "master", 0, 0 }
      wow.state.inGuild = true
      ns.version = "2.1.0"
      ns.Presence.Heard({ version = "2.1.0" }, CORWIN, "RAID")
      ns.Presence.Heard({ version = "2.0.0" }, MAELIS, "RAID")
      ns.Presence.Heard({ version = "2.1.0" }, DORAN, "GUILD")
      open()
      local lists = drawn()
      assert.are.equal("2.1.0", lists[1].rows[1].cells[3])
      assert.are.equal("2.0.0, out of date", lists[1].rows[2].cells[3])
      assert.are.same({ ns.Kit.Color("warn") }, lists[1].rows[2].row.cells[3].textColor)
      assert.are.equal("2.1.0", lists[2].rows[1].cells[3])
      assert.are.equal("–", lists[3].rows[1].cells[3])
      assert.are.same({ ns.Kit.Color("fg-3") }, lists[3].rows[1].row.cells[3].text.textColor)
    end)

    it("shows the older version without a mark when this isn't the loot master's copy", function()
      wow.state.group, wow.state.groupIsRaid = { ME, CORWIN }, true
      wow.state.lootMethod = { "master", nil, 2 }
      ns.Presence.Heard({ version = "0.0.1" }, CORWIN, "RAID")
      open()
      assert.are.equal("0.0.1", drawn()[1].rows[1].cells[3])
    end)

    it("redraws when presence changes", function()
      wow.state.inGuild = true
      open()
      assert.are.equal("–", drawn()[1].rows[1].cells[3])
      ns.Presence.Heard({ version = "9.9.9" }, CORWIN, "GUILD")
      assert.are.equal("9.9.9", drawn()[1].rows[1].cells[3])
    end)

    it("redraws when the group's raid is chosen", function()
      load("raidbbbbb", { name = "Barrow Deeps", startsAt = NOW + HOUR,
        roster = { member("Torvald Brightmane", "tank", "warrior") }, standby = {} })
      open()
      assert.are.equal(CORWIN, drawn()[1].rows[1].cells[1])
      assert(ns.Selection.ChooseRaid("raidbbbbb"))
      assert.are.equal("Torvald Brightmane", drawn()[1].rows[1].cells[1])
    end)

    it("counts the group's size and who has the add-on", function()
      wow.state.group, wow.state.groupIsRaid = { ME, CORWIN, MAELIS }, true
      wow.state.lootMethod = { "master", 0, 0 }
      ns.version = "2.1.0"
      ns.Presence.Heard({ version = "2.0.0" }, CORWIN, "RAID")
      open()
      assert.are.equal("Raid group: 3 of 40", G.Drawn().group:GetText())
      assert.are.equal("1 of 6 have the add-on · " .. WARN .. "1 out of date|r", G.Drawn().addons:GetText())
      wow.state.groupIsRaid = false
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.are.equal("Party: 3 of 5", G.Drawn().group:GetText())
      wow.disband()
      assert.are.equal("You're not in a group", G.Drawn().group:GetText())
      assert.are.equal("0 of 6 have the add-on", G.Drawn().addons:GetText())
    end)
  end)

  describe("the as of line", function()
    it("says a helper copy came from the helper", function()
      load("raidaaaaa", nil, "inbox")
      open()
      assert.are.equal("As of " .. date("%H:%M", NOW - 600) .. ", from the helper. Type /reload for the"
        .. " latest.", G.Drawn().asOf:GetText())
    end)

    it("says a pasted copy was pasted, and when", function()
      wow.state.time = NOW + 900
      load("raidaaaaa")
      open()
      assert.are.equal("As of " .. date("%H:%M", NOW - 600) .. ", pasted at " .. date("%H:%M", NOW + 900)
        .. ". Paste it again from the site for the latest.", G.Drawn().asOf:GetText())
    end)
  end)

  describe("a copy with no lists", function()
    it("says a pasted copy was pasted before rosters, with a Go to Settings button", function()
      load("raidaaaaa", { roster = false, standby = false })
      open()
      local _, _, empty = drawn()
      assert.are.equal("This copy of Onyxia's Lair has no roster", empty.title:GetText())
      assert.are.equal("It was pasted before rosters were added. On the raid page, choose Copy reserves and"
        .. " paste it again in Settings.", empty.sentence:GetText())
      assert.are.equal("Go to Settings", empty.go.label:GetText())
      wow.click(function() empty.go.scripts.OnClick(empty.go) end)
      assert.are.equal("settings", ns.Window.Section())
      assert.is_false(G.Drawn().asOf:IsShown())
      assert.is_true(G.Drawn().group:IsShown())
      assert.are.equal("You're not in a group", G.Drawn().group:GetText())
      assert.is_false(G.Drawn().addons:IsShown())
    end)

    it("tells a helper copy to reload, then update the helper, with no button", function()
      load("raidaaaaa", { roster = false, standby = false }, "inbox")
      open()
      local _, _, empty = drawn()
      assert.are.equal("The helper's copy of Onyxia's Lair has no roster", empty.title:GetText())
      assert.are.equal("Type /reload to load it again. If it still has none, update the desktop helper.",
        empty.sentence:GetText())
      assert.is_nil(empty.go)
      assert.are.equal("You're not in a group", G.Drawn().group:GetText())
    end)
  end)

  describe("a picked copy with no lists", function()
    for _, origin in ipairs({ "pasted", "inbox" }) do
      it("keeps the other-raid warning over a " .. origin .. " copy, following the group's raid", function()
        load("raidaaaaa")
        load("raidbbbbb", { name = "Hyjal Summit", startsAt = NOW + 5 * HOUR, roster = false,
          standby = false }, origin)
        assert(ns.Selection.ChooseRaid("raidaaaaa"))
        open()
        G.Pick("raidbbbbb")
        local _, note, empty = drawn()
        assert.are.equal(WARN .. "Not the group's raid.|r These are Hyjal Summit's lists; the group's "
          .. "raid is Onyxia's Lair. Invites go to the people shown.", note.text:GetText())
        assert.is_truthy(empty)
        wow.click(function() note.button.scripts.OnClick(note.button) end)
        local _, none = drawn()
        assert.is_nil(none)
        -- the group's raid changes while the other is shown
        G.Pick("raidbbbbb")
        assert(ns.Selection.ChooseOff())
        local _, gone = drawn()
        assert.is_nil(gone)
      end)
    end
  end)

  describe("an empty list", function()
    it("says so for an empty roster and still shows stand-by", function()
      load("raidaaaaa", { roster = {}, standby = { member("Gideon Ashford", "tank", "warrior") } })
      open()
      local lists = drawn()
      assert.are.equal("Roster", lists[1].title)
      assert.are.equal("0 · 0 in group", lists[1].count)
      assert.are.equal("No one is on the roster yet.", lists[1].none)
      assert.are.equal("Stand-by", lists[2].title)
      assert.are.equal("Gideon Ashford", lists[2].rows[1].cells[1])
    end)

    it("says so for an empty stand-by", function()
      load("raidaaaaa", { standby = {} })
      open()
      local lists = drawn()
      assert.are.equal("Stand-by", lists[#lists].title)
      assert.are.equal("No one is on stand-by.", lists[#lists].none)
    end)

    it("leaves out a role nobody has", function()
      load("raidaaaaa", { roster = { member(CORWIN, "tank") }, standby = {} })
      open()
      local lists = drawn()
      assert.are.same({ "Tanks", "Stand-by" }, { lists[1].title, lists[2].title })
    end)
  end)

  -- The invites (#340) ------------------------------------------------------------------------

  describe("the invites", function()
    local function names(n)
      local out = {}
      for i = 1, n do out[i] = "Member " .. i end
      return out
    end

    -- Loads a raid whose roster is the player and Member 1..n (stand-by: Gideon Ashford), shown.
    local function roster(n, standby)
      local list = { member(ME, "healer", "priest") }
      for _, name in ipairs(names(n)) do list[#list + 1] = member(name, "dps", "mage") end
      load("raidaaaaa", { roster = list,
        standby = standby or { member("Gideon Ashford", "tank", "warrior") } })
      assert(ns.Selection.ChooseRaid("raidaaaaa"))
      open()
    end

    -- Runs a button's own script, then the hooks on it.
    local function hover(piece, script)
      piece.scripts[script](piece)
      for _, fn in ipairs(piece.hooks and piece.hooks[script] or {}) do fn(piece) end
    end

    local function click(piece) wow.click(function() piece.scripts.OnClick(piece) end) end

    local function wait(seconds)
      for _ = 1, seconds * 4 do wow.advance(0.25) end
    end

    -- Every drawn row by name.
    local function byName()
      local out = {}
      for _, list in ipairs((drawn())) do
        for _, row in ipairs(list.rows) do out[row.cells[1]] = row end
      end
      return out
    end

    -- A row's Invite button, or nil.
    local function buttonOf(name)
      local row = byName()[name].row
      local button = row.cells[#row.cells]
      return type(button) == "table" and button.person and button or nil
    end

    local function notes()
      local out = {}
      for _, entry in ipairs(G.Drawn().dyn.pieces) do
        if entry.piece.tone then out[#out + 1] = entry.piece end
      end
      return out
    end

    describe("the State column and the row buttons", function()
      it("draws the engine's word for each state, with Invite or Invite again where it applies", function()
        wow.state.leader = true
        roster(6)
        wow.state.group = { ME, "Member 1" }
        wow.fire("GROUP_ROSTER_UPDATE")
        wow.click(function() ns.Invites.InviteOne("Member 2") end)
        wow.click(function() ns.Invites.InviteOne("Member 3") end)
        wow.click(function() ns.Invites.InviteOne("Member 4") end)
        wow.click(function() ns.Invites.InviteOne("Member 5") end)
        wait(4)
        wow.system("Member 3 declines your group invitation.")
        wow.system("Cannot find player 'Member 4'.")
        wow.system("Member 5 is already in a group.")
        local rows = byName()
        assert.are.equal("You", rows[ME].cells[2])
        assert.are.equal("In group", rows["Member 1"].cells[2])
        assert.are.equal("Invited", rows["Member 2"].cells[2])
        assert.are.equal("Declined", rows["Member 3"].cells[2])
        assert.are.equal("Offline or not found", rows["Member 4"].cells[2])
        assert.are.equal("In another group", rows["Member 5"].cells[2])
        assert.are.equal("Not in group", rows["Member 6"].cells[2])
        assert.are.equal("Not in group", rows["Gideon Ashford"].cells[3])
        assert.is_nil(buttonOf(ME))
        assert.is_nil(buttonOf("Member 1"))
        assert.is_nil(buttonOf("Member 2"))
        assert.are.equal("Invite again", buttonOf("Member 3").label:GetText())
        assert.are.equal("Invite again", buttonOf("Member 4").label:GetText())
        assert.are.equal("Invite again", buttonOf("Member 5").label:GetText())
        assert.are.equal("Invite", buttonOf("Member 6").label:GetText())
        assert.are.equal("Invite", buttonOf("Gideon Ashford").label:GetText())
        wait(70)
        assert.are.equal("No answer", byName()["Member 2"].cells[2])
        assert.are.equal("Invite again", buttonOf("Member 2").label:GetText())
      end)

      it("has a last column for the buttons in both tables, adding up to the table", function()
        roster(2)
        local tables = {}
        for _, entry in ipairs(G.Drawn().dyn.pieces) do
          if entry.piece.rows then tables[#tables + 1] = entry.piece end
        end
        assert.are.equal(4, #tables[1].labels)
        assert.are.equal(5, #tables[#tables].labels)
        assert.are.equal("", tables[1].labels[4]:GetText())
        assert.are.equal("", tables[#tables].labels[5]:GetText())
      end)

      it("sends an invite for a row's button, in the roster and on stand-by", function()
        wow.state.leader = true
        roster(2)
        local button = buttonOf("Member 2")
        click(button)
        assert.same({ "Member 2" }, wow.invites)
        assert.are.equal("Invited", byName()["Member 2"].cells[2])
        assert.is_nil(buttonOf("Member 2"))
        click(buttonOf("Gideon Ashford"))
        wait(2)
        assert.same({ "Member 2", "Gideon Ashford" }, wow.invites)
      end)

      it("greys a row's button with the engine's reason in its tooltip", function()
        roster(2)
        wow.state.group, wow.state.groupIsRaid = { ME, "Member 1" }, true
        wow.state.leader, wow.state.assistant = false, false
        wow.fire("GROUP_ROSTER_UPDATE")
        local button = buttonOf("Member 2")
        assert.is_true(button.disabled)
        assert.are.equal("Only the raid leader or an assistant can invite.", button.reason)
        assert.are.equal("tooltip", button.reasonIn)
        wow.state.leader = true
        wow.fire("GROUP_ROSTER_UPDATE")
        assert.is_falsy(buttonOf("Member 2").disabled)
      end)

      it("greys a party member's buttons, with the party leader's reason", function()
        roster(2)
        wow.state.group, wow.state.groupIsRaid, wow.state.leader = { ME, "Member 1" }, false, false
        wow.fire("GROUP_ROSTER_UPDATE")
        assert.are.equal("Only the party leader can invite.", buttonOf("Member 2").reason)
      end)

      it("shows each state's tooltip, Declined with its extra line, and Not seen on the dash", function()
        wow.state.leader = true
        roster(2)
        click(buttonOf("Member 1"))
        wow.system("Member 1 declines your group invitation.")
        local row = byName()["Member 1"].row
        local state = row.cells[2]
        state.scripts.OnEnter(state)
        local tip = ns.Kit.sharedTooltip
        assert.is_true(tip:IsShown())
        assert.are.equal("Declined", tip.lines[1]:GetText())
        assert.are.equal("They declined the invite.", tip.lines[2]:GetText())
        assert.are.equal("Invite again sends a new invite.", tip.lines[3]:GetText())
        state.scripts.OnLeave(state)
        assert.is_false(tip:IsShown())
        local dash = byName()["Member 2"].row.cells[3]
        assert.are.equal("–", dash.text:GetText())
        dash.scripts.OnEnter(dash)
        assert.are.equal("Not seen", tip.lines[1]:GetText())
        assert.are.equal("They're offline, or don't have the add-on.", tip.lines[2]:GetText())
        dash.scripts.OnLeave(dash)
        -- No tooltip for a plain state.
        local none = byName()[ME].row.cells[2]
        assert.is_nil(none.scripts.OnEnter)
      end)

      it("redraws the lists when a state changes", function()
        wow.state.leader = true
        roster(2)
        local before = G.Drawn().dyn
        wow.click(function() ns.Invites.InviteOne("Member 1") end)
        assert.are_not.equal(before, G.Drawn().dyn)
      end)
    end)

    describe("Invite roster", function()
      local function invite() return G.Drawn().invite end

      it("counts who it would invite and calls the engine with them", function()
        roster(3)
        assert.are.equal("Invite roster (3)", invite().label:GetText())
        assert.is_falsy(invite().disabled)
        click(invite())
        assert.same({ "Member 1" }, wow.invites)
        wait(3)
        assert.same({ "Member 1", "Member 2", "Member 3" }, wow.invites)
        assert.are.equal("Invite roster", invite().label:GetText())
      end)

      it("changes its count with a decline and the Skip people who declined box", function()
        wow.state.leader = true
        roster(3)
        click(invite())
        wait(3)
        wow.system("Member 1 declines your group invitation.")
        wow.join("Member 2")
        wow.join("Member 3")
        assert.are.equal("Invite roster", invite().label:GetText())
        assert.are.equal("Everyone on the roster is in the group or has an invite waiting, except 1 who"
          .. " declined.", invite().reasonText:GetText())
        local skip = G.Drawn().skip
        assert.is_true(skip.ticked)
        click(skip)
        assert.is_false(ns.Invites.SkipDeclined())
        assert.are.equal("Invite roster (1)", invite().label:GetText())
        click(invite())
        wait(1)
        assert.are.equal("Member 1", wow.invites[#wow.invites])
      end)

      it("greys it with the reason under it when no one is on the roster", function()
        load("raidaaaaa", { roster = {}, standby = { member(CORWIN, "tank", "warrior") } })
        assert(ns.Selection.ChooseRaid("raidaaaaa"))
        open()
        assert.is_true(invite().disabled)
        assert.are.equal("No one is on the roster.", invite().reasonText:GetText())
        assert.is_true(invite().reasonText:IsShown())
      end)

      it("says the reason in its tooltip too, only while greyed", function()
        roster(2)
        local button = invite()
        hover(button, "OnEnter")
        assert.is_false(GameTooltip:IsShown())
        wow.state.group, wow.state.groupIsRaid, wow.state.leader = { ME, "Member 1" }, false, false
        wow.fire("GROUP_ROSTER_UPDATE")
        hover(button, "OnEnter")
        assert.is_true(GameTooltip:IsShown())
        assert.same({ "Invite roster", "Only the party leader can invite." }, GameTooltip.lines)
        hover(button, "OnLeave")
        assert.is_false(GameTooltip:IsShown())
      end)

      it("greys it when nothing is left to invite", function()
        wow.state.leader = true
        roster(1)
        wow.join("Member 1")
        wow.join("Gideon Ashford")
        assert.is_true(invite().disabled)
        assert.are.equal("Everyone on the roster is in the group or has an invite waiting.",
          invite().reasonText:GetText())
      end)

      it("greys it for a raid member who isn't leader or assistant, and a party member who isn't leader",
        function()
          roster(2)
          wow.state.group, wow.state.groupIsRaid, wow.state.leader = { ME, "Member 1" }, true, false
          wow.fire("GROUP_ROSTER_UPDATE")
          assert.are.equal("Only the raid leader or an assistant can invite.", invite().reasonText:GetText())
          wow.state.groupIsRaid = false
          wow.fire("GROUP_ROSTER_UPDATE")
          assert.are.equal("Only the party leader can invite.", invite().reasonText:GetText())
          wow.state.leader = true
          wow.fire("GROUP_ROSTER_UPDATE")
          assert.is_falsy(invite().disabled)
          assert.is_false(invite().reasonText:IsShown())
        end)

      it("greys it when the raid is full", function()
        local inGroup = { ME }
        for i = 1, 39 do inGroup[#inGroup + 1] = i <= 3 and ("Member " .. i) or ("Stranger " .. i) end
        wow.state.group, wow.state.groupIsRaid, wow.state.leader = inGroup, true, true
        roster(5)
        assert.are.equal("The raid is full.", invite().reasonText:GetText())
        assert.is_true(invite().disabled)
      end)

      it("says to choose a raid, or that the copy has no roster, with the box off", function()
        load("raidaaaaa", { startsAt = NOW + HOUR, roster = {}, standby = {} })
        load("raidbbbbb", { startsAt = NOW + HOUR, name = "Barrow Deeps", roster = false, standby = false })
        open()
        assert.are.equal("Choose a raid first.", invite().reasonText:GetText())
        G.Pick("raidbbbbb")
        assert.are.equal("This copy of the raid has no roster.", invite().reasonText:GetText())
        assert.is_true(G.Drawn().skip.disabled)
      end)

      it("starts the lists lower while a reason shows", function()
        roster(2)
        local free = G.Drawn().dyn.points[#G.Drawn().dyn.points].y
        wow.state.group, wow.state.groupIsRaid, wow.state.leader = { ME, "Member 1" }, false, false
        wow.fire("GROUP_ROSTER_UPDATE")
        assert.is_true(G.Drawn().dyn.points[#G.Drawn().dyn.points].y < free)
      end)
    end)

    describe("the notes", function()
      it("draws the engine's notes after the other raid's note, each with a Dismiss", function()
        wow.state.leader = true
        roster(7)
        click(G.Drawn().invite)
        wait(5)
        local list = notes()
        assert.are.equal(1, #list)
        assert.are.equal("info", list[1].tone)
        assert.are.equal("Invited 4: a party holds 5. When the first of them joins, the party becomes a raid "
          .. "and the other 3 are invited.", list[1].text:GetText())
        assert.are.equal("Dismiss", list[1].button.text:GetText())
        click(list[1].button)
        assert.are.equal(0, #notes())
        assert.are.equal(0, #ns.Invites.Notes())
      end)

      it("puts them under the Not the group's raid note", function()
        wow.state.leader = true
        load("raidaaaaa", { roster = { member(ME, "dps"), member("Member 1", "dps") }, standby = {} })
        load("raidbbbbb", { name = "Barrow Deeps", startsAt = NOW + 5 * HOUR,
          roster = { member(ME, "dps"), member("Member 2", "dps") }, standby = {} })
        assert(ns.Selection.ChooseRaid("raidaaaaa"))
        open()
        G.Pick("raidbbbbb")
        wow.click(function() ns.Invites.InviteOne("Member 2") end)
        wow.system("Cannot find player 'Thorn'.")
        local list = notes()
        assert.are.equal("warn", list[1].tone)
        assert.are.equal("info", list[2].tone)
        assert.are.equal("The game said \"Cannot find player 'Thorn'.\" It doesn't match anyone on"
          .. " these lists.",
          list[2].text:GetText())
      end)

      it("goes on by itself after the party becomes a raid, and says so", function()
        roster(7)
        click(G.Drawn().invite)
        wait(5)
        assert.are.equal("The other 3 are invited as soon as the party is a raid.",
          G.Drawn().invite.reasonText:GetText())
        assert.is_true(G.Drawn().invite.disabled)
        assert.are.equal("The other 3 are invited as soon as the party is a raid.",
          buttonOf("Member 7").reason)
        wow.join("Member 1")
        wow.advance(0)
        wait(10)
        assert.same(names(7), wow.invites)
        local list = notes()
        assert.are.equal("The party is now a raid. The other 3 have been invited.", list[1].text:GetText())
        assert.are.equal("Invite roster", G.Drawn().invite.label:GetText())
      end)

      it("says why a batch stopped, in a warn note with first words", function()
        roster(7)
        click(G.Drawn().invite)
        wait(5)
        wow.join("Member 1")
        wow.advance(0)
        wow.state.groupIsRaid, wow.state.leader = true, false
        wow.fire("GROUP_ROSTER_UPDATE")
        local list = notes()
        assert.are.equal("warn", list[1].tone)
        assert.are.equal(WARN .. "Invites stopped.|r You're no longer the raid leader or an assistant, so 3"
          .. " people weren't invited.", list[1].text:GetText())
      end)

      it("says in a stop note when the game didn't make the party a raid", function()
        wow.state.convertRefused = true
        roster(7)
        click(G.Drawn().invite)
        wait(5)
        wow.join("Member 1")
        wow.advance(0)
        wait(5)
        local list = notes()
        assert.are.equal("stop", list[1].tone)
        assert.are.equal("The game didn't turn the party into a raid, so the other 3 weren't invited. Make"
          .. " it "
          .. "a raid from the game's party menu, then press Invite roster again.", list[1].text:GetText())
      end)

      it("draws the raid full note and a Raid full state", function()
        local inGroup = { ME }
        for i = 1, 38 do inGroup[#inGroup + 1] = i <= 34 and ("Member " .. i) or ("Stranger " .. i) end
        wow.state.group, wow.state.groupIsRaid, wow.state.leader = inGroup, true, true
        roster(38)
        click(G.Drawn().invite)
        wait(5)
        assert.are.equal("Raid full", byName()["Member 38"].cells[2])
        assert.is_nil(buttonOf("Member 38"))
        assert.are.equal("warn", notes()[1].tone)
      end)

      it("draws the Boss fight note last under the toolbar, and not the window's own", function()
        wow.state.leader = true
        roster(7)
        click(G.Drawn().invite)
        wait(5)
        wow.bossFight(true)
        local list = notes()
        assert.are.equal(2, #list)
        assert.are.equal(WARN .. "Boss fight.|r The game hides answers to invites until it ends. People who "
          .. "join still show at once.", list[2].text:GetText())
        assert.is_false(ns.Window.sections.group.fight:IsShown())
        wow.bossFight(false)
        assert.are.equal(1, #notes())
      end)

      it("keeps the buttons available in a boss fight", function()
        wow.state.leader = true
        roster(2)
        wow.bossFight(true)
        assert.is_falsy(buttonOf("Member 2").disabled)
        assert.is_falsy(G.Drawn().invite.disabled)
      end)

      it("keeps the Boss fight note over the empty states too", function()
        load("raidaaaaa", { startsAt = NOW + HOUR, roster = {}, standby = {} })
        load("raidbbbbb", { startsAt = NOW + HOUR, name = "Barrow Deeps", roster = {}, standby = {} })
        open()
        wow.bossFight(true)
        assert.are.equal(1, #notes())
      end)
    end)

    describe("refreshing", function()
      it("redraws on the engine's changes", function()
        wow.state.leader = true
        roster(2)
        local count = 0
        local refresh = ns.Window.Refresh
        ns.Window.Refresh = function() count = count + 1 return refresh() end
        wow.click(function() ns.Invites.InviteOne("Member 1") end)
        assert.is_true(count > 0)
        ns.Window.Refresh = refresh
      end)

      it("doesn't loop when showing another raid ends a running batch", function()
        wow.state.leader = true
        load("raidbbbbb", { name = "Barrow Deeps", startsAt = NOW + 5 * HOUR,
          roster = { member(ME, "dps"), member("Other One", "dps") }, standby = {} })
        roster(7)
        click(G.Drawn().invite)
        wait(1)
        local count = 0
        local refresh = ns.Window.Refresh
        ns.Window.Refresh = function() count = count + 1 return refresh() end
        G.Pick("raidbbbbb")
        ns.Window.Refresh = refresh
        assert.is_true(count >= 1 and count < 10)
        assert.are.equal("stopped", ns.Invites.Batch().status)
      end)
    end)
  end)

  it("passes the shown raid to the invite engine", function()
    load("raidaaaaa", { roster = { member(ME, "dps"), member(CORWIN, "tank"), member(MAELIS, "tank") },
      standby = {} })
    load("raidbbbbb", { name = "Barrow Deeps", startsAt = NOW + 5 * HOUR,
      roster = { member(ME, "dps"), member(CORWIN, "tank") }, standby = {} })
    assert(ns.Selection.ChooseRaid("raidaaaaa"))
    open()
    assert.are.equal(2, ns.Invites.RosterCount())
    G.Pick("raidbbbbb")
    assert.are.equal(1, ns.Invites.RosterCount())
  end)

  it("draws nothing for members, who have no snapshot and no Group section", function()
    ns = wow.start()
    ns.Window.Toggle()
    assert.is_false(ns.Window.Select("group"))
  end)
end)
