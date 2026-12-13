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
      assert.are.equal("", lists[1].rows[1].cells[2])
      assert.are.equal("plain", lists[1].rows[1].state)
    end)

    it("marks who is in the group as a party, following GROUP_ROSTER_UPDATE", function()
      open()
      wow.state.group = { ME, CORWIN, "Gideon Ashford" }
      wow.fire("GROUP_ROSTER_UPDATE")
      local lists = drawn()
      assert.are.equal("In group", lists[1].rows[1].cells[2])
      assert.are.equal("", lists[1].rows[2].cells[2])
      assert.are.equal("In group", lists[4].rows[1].cells[3])
      -- the player counts in their list once grouped
      assert.are.same({ "Tanks 2 · 1 in group", "Healers 2 · 1 in group", "DPS 1 · 0 in group",
        "Stand-by 2 · 1 in group" }, (function()
        local out = {}
        for i, list in ipairs(lists) do out[i] = list.title .. " " .. list.count end
        return out
      end)())
      wow.disband()
      assert.are.equal("", drawn()[1].rows[1].cells[2])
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
      assert.are.equal("", lists[1].rows[2].cells[2])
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
      assert.are.same({ ns.Kit.Color("fg-3") }, lists[3].rows[1].row.cells[3].textColor)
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
