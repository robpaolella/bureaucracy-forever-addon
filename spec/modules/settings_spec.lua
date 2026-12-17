-- The window's Settings section (#244): design A's page (design/212-addon-look) with its Site
-- connection and This add-on cards, by role, in the settings-connection, settings-member,
-- settings-paste-error and settings-addon states; pasting reserves; and the add-on's own settings
-- matching their /bf commands through /reload.
local wow = require("spec.support.wow")

local ME = "Ashla Brightwater"
local NOW = 1792000000 -- the stand-in's clock at start

-- The game runs a frame's OnShow and OnHide hooks after its script; the stand-in runs only the
-- script (as in window_spec).
local methods, show, hide
local function withHooks(original, script)
  return function(self)
    local was = self.shown
    original(self)
    if was == self.shown then return end
    for _, hook in ipairs((self.hooks or {})[script] or {}) do hook(self) end
  end
end

local function start(options)
  local ns = wow.start(options)
  methods = getmetatable(UIParent).__index
  show, hide = methods.Show, methods.Hide
  methods.Show, methods.Hide = withHooks(show, "OnShow"), withHooks(hide, "OnHide")
  wow.state.player = ME
  return ns
end

local function stop()
  if methods then methods.Show, methods.Hide = show, hide end
  methods = nil
end

-- A raid snapshot's text as the site's Copy reserves gives it.
local function pasted(id, code, name)
  return "BFSNAP1:1/1:{ formatVersion = 1, raid = \"" .. id .. "\", code = \"" .. code .. "\", "
    .. "env = \"staging\", name = \"" .. name .. "\", startsAt = 1792000000, durationMin = 120, "
    .. "generated = 1791990000, addon = { version = \"0.0.1\", url = \"u\" }, bosses = {}, "
    .. "reserves = {}, awards = {} }"
end

-- A raid as the helper writes it into its inbox.
local function inboxRaid(id)
  return { snapshot = { formatVersion = 1, raid = id, code = "S" .. id:sub(-5):upper(), env = "staging",
    name = "Molten Core", startsAt = NOW, durationMin = 240, instance = 409, generated = NOW - 600,
    addon = { version = "0.0.0", url = "https://example.invalid/addon" }, bosses = {}, reserves = {},
    awards = {} } }
end

-- Opens the window on Settings and lets the fonts load, so the page is laid out.
local function openSettings(ns)
  if not ns.Window.frame or not ns.Window.frame:IsShown() then ns.Window.Toggle() end
  assert.is_true(ns.Window.Select("settings"))
  wow.advance(1)
  return ns.Settings.page
end

local function click(piece) piece.scripts.OnClick(piece) end

local function pillWords(card)
  return card.pill:IsShown() and card.pill.tone .. " " .. card.pill.text:GetText()
end

-- The rows of This add-on that show, top down.
local function addonRows(page)
  local list = {}
  for _, key in ipairs({ "practice", "takeAuto", "takeOpen", "minimap", "size", "version" }) do
    local row = page.addon.rows[key]
    if row.label:IsShown() and row.control:IsShown() then list[#list + 1] = row.label:GetText() end
  end
  return list
end

-- The game writes saved data to disk and reads it back: a copy, not the same table.
local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[copy(k)] = copy(v) end
  return out
end

describe("Settings", function()
  local ns
  after_each(stop)

  describe("in members' mode (settings-member)", function()
    before_each(function() ns = start() end)

    it("draws the page's heading, Site connection with the paste box, and This add-on", function()
      local page = openSettings(ns)
      local section = ns.Window.sections.settings
      assert.are.equal("Settings", section.title:GetText())
      assert.is_false(section.eyebrow:IsShown())
      assert.is_nil(section.empty)
      assert.are.equal(section.body, page.body)
      local card = page.connection
      assert.are.equal("Site connection", card.title:GetText())
      assert.are.equal("neutral Not connected", pillWords(card))
      assert.are.equal(ns.Settings.FOR_OFFICERS, card.text:GetText())
      assert.is_false(card.small:IsShown())
      -- The paste box: 56 high under its label, Load at its right, the hint under it.
      local box = card.paste
      assert.is_true(box:IsShown())
      assert.are.equal(56, box:GetHeight())
      assert.are.equal("RESERVES FROM THE SITE", box.label:GetText())
      assert.are.equal("Paste Copy reserves here", box.placeholder:GetText())
      assert.are.equal("Loading reserves turns on the officer view for officers and Raid Leads.",
        box.note:GetText())
      assert.is_true(box.note:IsShown())
      assert.are.equal(0, box.maxLetters)
      assert.is_false(card.another:IsShown())
      assert.is_true(card.load:IsShown())
      assert.are.equal("Load", card.load.label:GetText())
      assert.are.equal(box, card.load.points[1].relativeTo)
      assert.are.equal(830 - 34, box:GetWidth() + 8 + card.load:GetWidth())
      assert.is_false(card.link:IsShown())
      -- No practice mode for members.
      assert.are.equal("This add-on", page.addon.title:GetText())
      assert.are.same({ "Minimap button", "Window size", "Version" }, addonRows(page))
    end)

    it("draws design A's look: ink-850 cards in a line, 16 in, 12 apart, on a page that scrolls", function()
      local page = openSettings(ns)
      local K = ns.Kit
      local card = page.connection
      assert.are.same({ K.Color("line") }, { unpack(card.box.line.pieces[5].vertexColor, 1, 3) })
      assert.are.same({ K.Color("ink-850") }, { unpack(card.box.fill.pieces[5].vertexColor, 1, 3) })
      assert.are.equal(830, card:GetWidth())
      assert.are.same({ "TOPLEFT", 17, -17 }, { card.title.points[1].point, card.title.points[1].x,
        card.title.points[1].y })
      assert.are.equal("Newsreader-SemiBold", card.title.font.file:match("([^\\]+)%.ttf$"))
      local addon = page.addon
      assert.are.equal(-(card:GetHeight() + 12), addon.points[1].y)
      -- The page fills the window under the header's line, its heading at the window's padding.
      local list = page.list
      assert.are.same({ 878, 526 }, { list:GetWidth(), list:GetHeight() })
      assert.are.same({ -24, 20 }, { list.points[1].x, list.points[1].y })
      local head = ns.Window.sections.settings.head
      assert.are.equal(list.content, head.points[1].relativeTo)
      assert.are.same({ 23, -19 }, { head.points[1].x, head.points[1].y })
      assert.is_false(ns.Window.sections.settings.frame.clips)
      assert.are.equal(19 + head:GetHeight() + 16 + page.body:GetHeight() + 24, list.content:GetHeight())
      assert.are.equal(card:GetHeight() + 12 + addon:GetHeight(), page.body:GetHeight())
    end)

    it("refuses text that isn't the site's reserves, keeping it in the box (settings-paste-error)", function()
      local page = openSettings(ns)
      local card = page.connection
      card.paste:SetText("Onyxia 20:00 Ashla HR ring, Corwin SR")
      click(card.load)
      wow.advance(1)
      assert.are.equal("Onyxia 20:00 Ashla HR ring, Corwin SR", card.paste:GetText())
      assert.are.equal("invalid", card.paste.state)
      assert.are.equal(ns.Settings.NOT_RESERVES, card.paste.note:GetText())
      assert.are.same({ ns.Kit.Color("stop") }, card.paste.note.textColor)
      assert.is_false(ns.Roles.IsOfficerMode())
      assert.are.equal("neutral Not connected", pillWords(card))
      -- Sync's own words for the rest: here, a part still missing.
      card.paste:SetText("BFSNAP1:1/2:{ formatVersion = 1")
      card.paste.scripts.OnEnterPressed(card.paste)
      assert.are.equal("Still waiting for part 2 of 2. Paste the rest to load the raid. Nothing was loaded;"
        .. " your raids are unchanged.", card.paste.note:GetText())
      assert.is_false(card.link:IsShown())
    end)

    it("links to the download page when the text needs a newer add-on", function()
      local page = openSettings(ns)
      local card = page.connection
      card.paste:SetText(pasted("raid00001", "SON001", "Onyxia's Lair"):gsub("formatVersion = 1",
        "formatVersion = 2"))
      click(card.load)
      wow.advance(1)
      assert.is_true(card.link:IsShown())
      assert.are.equal(ns.Settings.RELEASES, card.link:GetText())
      assert.are.equal("copy", card.link.state)
      assert.are.equal("DOWNLOAD PAGE", card.link.label:GetText())
      assert.is_truthy(card.paste.note:GetText():find("newer version of the add-on", 1, true))
    end)

    it("loads the reserves, which turns on officer mode", function()
      local page = openSettings(ns)
      local card = page.connection
      card.paste:SetText("bad")
      click(card.load)
      card.paste:SetText(pasted("raid00001", "SON001", "Onyxia's Lair"))
      click(card.load)
      wow.advance(1)
      assert.is_true(ns.Roles.IsOfficerMode())
      assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
      assert.is_true(ns.Window.pills.officer:IsShown())
      assert.is_true(ns.Window.links.group:IsShown())
      assert.are.equal("settings", ns.Window.Section())
      assert.are.equal("ok Connected as an officer or Raid Lead", pillWords(card))
      assert.are.equal("", card.paste:GetText())
      assert.is_nil(ns.Settings.View().error)
      assert.are.same({ "Practice mode", "Take all when I open a corpse", "Open this window after Take all",
        "Minimap button", "Window size", "Version" }, addonRows(page))
    end)
  end)

  describe("in officer mode", function()
    it("with the helper, says what it read (settings-connection)", function()
      ns = start({ inbox = { formatVersion = 1, written = NOW - 60,
        raids = { inboxRaid("raid00001"), inboxRaid("raid00002") } } })
      local page = openSettings(ns)
      local card = page.connection
      assert.are.equal("ok Connected as an officer or Raid Lead", pillWords(card))
      assert.are.equal("Through the desktop helper. It read 2 raids when you logged in at "
        .. date("%H:%M", NOW) .. ".", card.text:GetText())
      assert.is_true(card.small:IsShown())
      assert.are.equal("Reload for the newest reserves and raids from the site.", card.small:GetText())
      assert.is_true(card.reload:IsShown())
      assert.is_false(card.reloadNote:IsShown())
      for _, piece in ipairs({ card.paste, card.another, card.load, card.link }) do
        assert.is_false(piece:IsShown())
      end
    end)

    it("reloads from the card's Reload when safe", function()
      ns = start({ inbox = { formatVersion = 1, written = NOW - 60, raids = { inboxRaid("raid00001") } } })
      local card = openSettings(ns).connection
      wow.click(function() click(card.reload) end)
      assert.are.equal(1, wow.reloads)
    end)

    it("reloads nothing at an unsafe moment and says why in red", function()
      ns = start({ inbox = { formatVersion = 1, written = NOW - 60, raids = { inboxRaid("raid00001") } } })
      local card = openSettings(ns).connection
      wow.combat(true)
      wow.click(function() click(card.reload) end)
      assert.are.equal(0, wow.reloads)
      assert.is_true(card.reloadNote:IsShown())
      assert.are.equal("Not reloaded: you're in combat. Reload once it ends.", card.reloadNote:GetText())
      wow.combat(false)
      ns.Window.Refresh()
      assert.is_false(card.reloadNote:IsShown())
    end)

    it("asks to type /reload, with no button, when a click can't reload", function()
      ns = start({ inbox = { formatVersion = 1, written = NOW - 60, raids = { inboxRaid("raid00001") } } })
      ns.Reload.button = false
      local card = openSettings(ns).connection
      assert.are.equal("Type /reload for the newest reserves and raids from the site.", card.small:GetText())
      assert.is_false(card.reload:IsShown())
    end)

    it("without the helper, says when reserves were pasted and offers another paste", function()
      ns = start()
      ns.Selection.Paste(pasted("raid00001", "SON001", "Onyxia's Lair"))
      wow.advance(60)
      local page = openSettings(ns)
      local card = page.connection
      assert.are.equal("Reserves pasted at " .. date("%H:%M", NOW) .. ". The helper isn't running, so copy"
        .. " awards out under Raid sync when the raid ends.", card.text:GetText())
      assert.is_false(card.paste:IsShown())
      local field = card.another
      assert.is_true(field:IsShown())
      assert.are.equal(28, field:GetHeight())
      assert.are.equal("PASTE RESERVES", field.label:GetText())
      assert.is_true(field.note:IsShown())
      assert.are.equal("A newer Copy reserves replaces that raid's reserves. Another raid is added.",
        field.note:GetText())
      assert.is_false(card.reload:IsShown())
      field:SetText(pasted("raid00002", "SHY002", "Hyjal Summit"))
      click(card.load)
      assert.are.equal(2, #ns.Raids.Status())
      assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
      assert.are.equal("", field:GetText())
    end)

    it("asks before switching from a raid with awards, as the old Sync tab did", function()
      ns = start()
      ns.Selection.Paste(pasted("raid00001", "SON001", "Onyxia's Lair"))
      ns.db.awards = { raid00001 = { { key = "a1" } } }
      local page = openSettings(ns)
      local card = page.connection
      card.another:SetText(pasted("raid00002", "SHY002", "Hyjal Summit"))
      click(card.load)
      assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
      local notice = ns.Settings.question
      assert.is_true(notice:IsShown())
      assert.is_true(_G.BureaucracyForeverSettingsQuestion:IsShown())
      assert.is_truthy(notice.title:GetText():find("Switch the raid to", 1, true))
      assert.are.same({ "Keep Onyxia's Lair", "Switch" },
        { notice.actions[1].text:GetText(), notice.actions[2].text:GetText() })
      click(notice.actions[2])
      assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
      assert.is_false(notice:IsShown())
      assert.is_false(_G.BureaucracyForeverSettingsQuestion:IsShown())
      assert.is_nil(ns.Settings.question)
    end)

    it("holds that question through a boss fight and asks it when the fight ends", function()
      ns = start()
      ns.Selection.Paste(pasted("raid00001", "SON001", "Onyxia's Lair"))
      ns.db.awards = { raid00001 = { { key = "a1" } } }
      local page = openSettings(ns)
      wow.bossFight(true)
      page.connection.another:SetText(pasted("raid00002", "SHY002", "Hyjal Summit"))
      click(page.connection.load)
      assert.is_nil(ns.Settings.question)
      assert.is_not_nil(ns.Settings.held)
      assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
      wow.bossFight(false)
      assert.is_nil(ns.Settings.held)
      assert.is_true(ns.Settings.question:IsShown())
      click(ns.Settings.question.actions[2])
      assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
    end)
  end)

  describe("This add-on (settings-addon)", function()
    local function reload()
      stop()
      ns = start({ saved = { BureaucracyForeverDB = copy(ns.db) } })
      return openSettings(ns)
    end

    before_each(function()
      ns = start()
      ns.Selection.Paste(pasted("raid00001", "SON001", "Onyxia's Lair"))
    end)

    it("draws each row: its name, its help and its control at the right", function()
      local page = openSettings(ns)
      local rows = page.addon.rows
      for key, words in pairs(ns.Settings.ROWS) do
        assert.are.equal(words[1], rows[key].label:GetText())
        assert.are.equal(words[2], rows[key].help:GetText())
        assert.are.equal("RIGHT", rows[key].control.points[1].point)
        assert.are.equal(-17, rows[key].control.points[1].x)
      end
      assert.are.equal("Off", rows.practice.control.word:GetText())
      assert.are.equal("On", rows.minimap.control.word:GetText())
      assert.are.equal("100%", rows.size.control.selected)
      local values = {}
      for i, segment in ipairs(rows.size.control.segments) do values[i] = segment.value end
      assert.are.same({ "60%", "80%", "100%", "120%", "140%" }, values)
      assert.are.equal("0.0.0-dev", rows.version.control:GetText())
      -- Lines between the rows, none over the first.
      assert.is_false(rows.practice.line:IsShown())
      assert.is_true(rows.minimap.line:IsShown())
    end)

    it("turns practice mode on and off as /bf practice does, kept through /reload", function()
      local page = openSettings(ns)
      local toggle = page.addon.rows.practice.control
      click(toggle)
      assert.is_true(ns.Practice())
      assert.is_true(ns.Window.pills.practice:IsShown())
      assert.is_true(ns.Window.sections.settings.practice:IsShown())
      page = reload()
      toggle = page.addon.rows.practice.control
      assert.is_true(toggle.on)
      wow.slash("/bf practice")
      assert.is_false(ns.Practice())
      assert.is_false(toggle.on)
      wow.slash("/bf practice")
      assert.is_true(toggle.on)
    end)

    it("shows and hides the minimap button as /bf minimap does, kept through /reload", function()
      local page = openSettings(ns)
      local toggle = page.addon.rows.minimap.control
      click(toggle)
      assert.is_false(ns.Minimap.button:IsShown())
      page = reload()
      toggle = page.addon.rows.minimap.control
      assert.is_false(ns.Minimap.button:IsShown())
      assert.is_false(toggle.on)
      wow.slash("/bf minimap")
      assert.is_true(ns.Minimap.button:IsShown())
      assert.is_true(toggle.on)
      click(toggle)
      wow.slash("/bf minimap")
      assert.is_true(toggle.on)
    end)

    it("shows Take all's two toggles in the officers' words, on until set to false", function()
      local page = openSettings(ns)
      local rows = page.addon.rows
      assert.are.equal("Take all when I open a corpse", rows.takeAuto.label:GetText())
      assert.are.equal("As loot master, every drop at or above the loot threshold goes into your bags at"
        .. " once. Off: a Take all button shows beside the loot window.", rows.takeAuto.help:GetText())
      assert.are.equal("Open this window after Take all", rows.takeOpen.label:GetText())
      assert.are.equal("Shows the drops to award as soon as they're in your bags.",
        rows.takeOpen.help:GetText())
      assert.is_true(rows.takeAuto.control.on)
      assert.is_true(rows.takeOpen.control.on)
      assert.is_nil(ns.db.takeAllAuto) -- unset reads as on
    end)

    it("sets each Take all setting from its toggle, kept through /reload", function()
      local page = openSettings(ns)
      click(page.addon.rows.takeAuto.control)
      click(page.addon.rows.takeOpen.control)
      assert.is_false(ns.TakeAll.Auto())
      assert.is_false(ns.TakeAll.OpenAfter())
      page = reload()
      assert.is_false(page.addon.rows.takeAuto.control.on)
      assert.is_false(page.addon.rows.takeOpen.control.on)
      assert.is_false(ns.TakeAll.Auto())
      click(page.addon.rows.takeAuto.control)
      assert.is_true(ns.TakeAll.Auto())
      assert.is_true(page.addon.rows.takeAuto.control.on)
      assert.is_false(ns.TakeAll.OpenAfter())
    end)

    it("sets the window size, kept through /reload", function()
      local page = openSettings(ns)
      local segments = page.addon.rows.size.control.segments
      click(segments[1])
      assert.are.equal(60, ns.Window.WindowSize())
      assert.are.equal(0.6, ns.Window.frame:GetScale())
      page = reload()
      assert.are.equal(0.6, ns.Window.frame:GetScale())
      assert.are.equal("60%", page.addon.rows.size.control.selected)
      click(page.addon.rows.size.control.segments[5])
      assert.are.equal(1.4, ns.Window.frame:GetScale())
    end)
  end)

  it("redraws when the mode changes: removing the last raid goes back to members' mode", function()
    ns = start()
    ns.Selection.Paste(pasted("raid00001", "SON001", "Onyxia's Lair"))
    local page = openSettings(ns)
    assert.are.equal("ok Connected as an officer or Raid Lead", pillWords(page.connection))
    ns.Raids.Remove("raid00001")
    assert.are.equal(0, #ns.Raids.Status())
    wow.advance(1)
    assert.are.equal("neutral Not connected", pillWords(page.connection))
    assert.is_true(page.connection.paste:IsShown())
    assert.are.same({ "Minimap button", "Window size", "Version" }, addonRows(page))
  end)
end)

-- Raid sync (#318): design A's settings-sync, settings-crowded, settings-not-guild and settings-paste
-- states, and everything the old Sync tab did, through the Sync functions.
describe("Settings' Raid sync", function()
  local ns
  local CORWIN, MAELIS = "Corwin Ashdown", "Maelis Thornbury"
  local LONG = "Barrow Deeps: new raiders' first clear with the Thursday crew"
  after_each(stop)

  -- A raid as the helper writes it, with signed-up players.
  local function helperRaid(id, name, startsAt, signed)
    local raid = inboxRaid(id)
    raid.snapshot.name, raid.snapshot.startsAt, raid.snapshot.roster = name, startsAt, {}
    for i = 1, signed or 0 do
      raid.snapshot.roster[i] = { user = "u" .. i, role = "dps",
        char = "Raider " .. string.char(65 + math.floor((i - 1) / 26), 97 + (i - 1) % 26) }
    end
    return raid
  end

  local function startWithHelper(raids)
    ns = start({ inbox = { formatVersion = 1, written = NOW - 60, raids = raids } })
    return ns
  end

  local function receive(body, sender)
    wow.fire("CHAT_MSG_ADDON", "BFLOOT1", body, "RAID", sender)
  end

  -- An award as the pop-up records it, to the selected raid (or no raid with none chosen).
  local function award(fields)
    local f = { boss = "lb_onyxia", item = 100, char = "Wilhelminaar Thistlewoode", user = "u1",
      method = "HR" }
    for k, v in pairs(fields or {}) do f[k] = v end
    return assert(ns.Records.Award(f))
  end

  local function texts(list)
    local out = {}
    for i, text in ipairs(list) do out[i] = text:GetText() end
    return out
  end

  local function cellTexts(row)
    local out = {}
    for i, cell in ipairs(row.cells) do out[i] = cell.GetText and cell:GetText() or cell.text:GetText() end
    return out
  end

  local function menuWords(menu)
    local out = {}
    for i, row in ipairs(menu.rows) do
      out[i] = row.text:GetText() .. (row.sub and " " .. row.sub:GetText() or "")
        .. (row.state == "selected" and " (selected)" or "")
    end
    return out
  end

  local function pick(menu, words)
    for _, row in ipairs(menu.rows) do
      if row.item.words == words then return click(row) end
    end
    error("no menu item " .. words)
  end

  -- design A's settings-sync: the helper read two raids, Corwin chose Onyxia's Lair, Corwin and
  -- Maelis run the add-on, and the player is in the instance.
  local function syncState()
    startWithHelper({ helperRaid("raid00001", "Onyxia's Lair", NOW, 40),
      helperRaid("raid00002", "Hyjal Summit", NOW + 84600, 20) })
    wow.state.group, wow.state.groupIsRaid = { ME, CORWIN, MAELIS }, true
    wow.fire("GROUP_ROSTER_UPDATE")
    receive("P;0", CORWIN)
    receive("P;0", MAELIS)
    assert.is_true(ns.Selection.Apply(ns.Raids.Get("raid00001").code, NOW + 240, CORWIN))
    wow.state.instance = { name = "Onyxia's Lair", type = "raid", id = 249 }
    return openSettings(ns)
  end

  describe("with a raid chosen (settings-sync)", function()
    it("shows the run, who chose it, where the player is and the officers in sync", function()
      local page = syncState()
      local card = page.sync
      assert.is_true(card:IsShown())
      assert.are.equal("Raid sync", card.title:GetText())
      assert.are.equal("ok In sync with 2 officers or Raid Leads", pillWords(card))
      assert.are.same({ "THIS RUN", "CHOSEN BY", "YOU'RE IN", "OFFICERS AND RAID LEADS" }, texts(card.keys))
      local values = texts(card.values)
      assert.are.equal("|cffE6EBF3Onyxia's Lair|r, " .. date("%a %d %b %H:%M", NOW), values[1]
        :gsub("|cff%x+", "|cffE6EBF3", 1))
      assert.is_truthy(values[2]:find(CORWIN .. "|r at " .. date("%H:%M", NOW + 240)
        .. ". Awards from this group go to this raid.", 1, true))
      assert.are.equal("Onyxia's Lair (instance 249)", values[3])
      assert.is_truthy(values[4]:find(CORWIN .. "|r and ", 1, true))
      assert.is_truthy(values[4]:find(MAELIS .. "|r have the same awards as you.", 1, true))
      assert.is_true(card.change:IsShown())
      assert.are.equal("Change raid", card.change.label:GetText())
      assert.is_true(card.change.caret:IsShown())
      assert.is_true(card.off:IsShown())
      assert.are.equal("quiet", card.off.kind)
      assert.is_false(card.guild:IsShown())
      assert.is_false(card.text:IsShown())
      -- The card sits between Site connection and This add-on, 12 apart.
      assert.are.equal(-(page.connection:GetHeight() + 12), card.points[1].y)
      assert.are.equal(-(page.connection:GetHeight() + 12 + card:GetHeight() + 12), page.addon.points[1].y)
      assert.are.equal(page.connection:GetHeight() + 12 + card:GetHeight() + 12 + page.addon:GetHeight(),
        page.body:GetHeight())
    end)

    it("lists the loaded raids, the selected one marked This run", function()
      local card = syncState().sync
      assert.are.equal("LOADED RAIDS", card.raidsLabel:GetText())
      local tbl = card.raids
      assert.are.same({ "RAID", "STARTS", "SIGNED UP", "AWARDS", "FROM" }, texts(tbl.labels))
      assert.are.equal(2, #tbl.rows)
      assert.are.same({ "Onyxia's Lair", date("%a %d %b %H:%M", NOW), "40", "0", "Helper" },
        cellTexts(tbl.rows[1]))
      assert.are.same({ "Hyjal Summit", date("%a %d %b %H:%M", NOW + 84600), "20", "0", "Helper" },
        cellTexts(tbl.rows[2]))
      assert.are.equal("selected", tbl.rows[1].state)
      assert.are.equal("ok This run", tbl.rows[1].pill.tone .. " " .. tbl.rows[1].pill.text:GetText())
      assert.are.equal("plain", tbl.rows[2].state)
      assert.is_nil(tbl.rows[1].remove)
      assert.is_nil(tbl.rows[2].remove)
    end)

    it("says the helper sends the awards out", function()
      local card = syncState().sync
      assert.are.equal("AWARDS OUT", card.outLabel:GetText())
      assert.are.equal("The helper sends awards to the site when you log out or type /reload.",
        card.outText:GetText())
      assert.is_false(card.copyPicker:IsShown())
      assert.is_false(card.copy:IsShown())
      assert.is_false(card.copyField:IsShown())
      assert.is_false(card.noRaidNote:IsShown())
    end)

    it("changes the raid from its menu, asking first when the raid has awards", function()
      local page = syncState()
      local card = page.sync
      click(card.change)
      local menu = ns.Settings.menus.raid.menu
      assert.is_true(menu:IsShown())
      assert.are.same({ "Onyxia's Lair " .. date("%a %H:%M", NOW) .. " (selected)",
        "Hyjal Summit " .. date("%a %H:%M", NOW + 84600), "Not a guild run" }, menuWords(menu))
      assert.are.equal(1, #menu.separators)
      pick(menu, "Hyjal Summit")
      assert.is_false(menu:IsShown())
      assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
      wow.advance(1)
      assert.are.equal("selected", card.raids.rows[2].state)
      assert.is_truthy(card.values[2]:GetText():find("^You at "))
      -- Leaving a raid with awards asks, as the old Sync tab did.
      award()
      click(card.change)
      pick(ns.Settings.menus.raid.menu, "Onyxia's Lair")
      assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
      local notice = ns.Settings.question
      assert.is_true(notice:IsShown())
      assert.is_truthy(notice.title:GetText():find("Switch the raid to", 1, true))
      click(notice.actions[2])
      assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
    end)

    it("waits for the fight to end in a boss fight", function()
      local card = syncState().sync
      wow.bossFight(true)
      wow.advance(1)
      assert.are.equal("warn Waiting for the fight to end", pillWords(card))
      wow.bossFight(false)
      wow.advance(1)
      assert.are.equal("ok In sync with 2 officers or Raid Leads", pillWords(card))
    end)

    it("says so when no other officer in the group runs the add-on", function()
      startWithHelper({ helperRaid("raid00001", "Onyxia's Lair", NOW, 40) })
      assert.is_true(ns.Selection.ChooseRaid("raid00001"))
      local card = openSettings(ns).sync
      assert.are.equal("neutral No other officers or Raid Leads", pillWords(card))
      assert.are.equal("No other officers or Raid Leads in the group.", card.values[4]:GetText())
      assert.are.equal("Not in an instance", card.values[3]:GetText())
      wow.state.instance = { name = "Onyxia's Lair", type = "raid", id = 249 }
      wow.fire("ZONE_CHANGED_NEW_AREA")
      wow.advance(1)
      assert.are.equal("Onyxia's Lair (instance 249)", card.values[3]:GetText())
      assert.is_truthy(card.values[2]:GetText():find("^You at "))
      -- One officer, seen by their message while the page is open: "has".
      wow.state.group = { ME, CORWIN }
      wow.fire("GROUP_ROSTER_UPDATE")
      receive("P;0", CORWIN)
      wow.advance(1)
      assert.are.equal("ok In sync with 1 officer or Raid Lead", pillWords(card))
      assert.is_truthy(card.values[4]:GetText():find(CORWIN .. "|r has the same awards as you.", 1, true))
    end)
  end)

  describe("not a guild run (settings-not-guild)", function()
    it("turns the add-on off for the group, and back on by choosing a raid", function()
      local page = syncState()
      local card = page.sync
      click(card.off)
      wow.advance(1)
      assert.is_true(ns.Selection.IsQuiet())
      assert.are.equal("neutral Not a guild run", pillWords(card))
      assert.is_true(card.text:IsShown())
      assert.are.equal("The add-on is off for this group until you leave it: nothing is recorded or sent to"
        .. " the site.", card.text:GetText())
      for _, piece in ipairs(card.keys) do assert.is_false(piece:IsShown()) end
      assert.is_false(card.change:IsShown())
      assert.is_false(card.off:IsShown())
      assert.is_true(card.guild:IsShown())
      assert.are.equal("It's a guild run after all", card.guild.label:GetText())
      -- No row is this run.
      for _, row in ipairs(card.raids.rows) do
        assert.are.equal("plain", row.state)
        assert.is_nil(row.pill)
      end
      click(card.guild)
      local menu = ns.Settings.menus.raid.menu
      assert.is_true(menu:IsShown())
      assert.are.equal("Not a guild run (selected)", menuWords(menu)[3])
      pick(menu, "Onyxia's Lair")
      wow.advance(1)
      assert.is_false(ns.Selection.IsQuiet())
      assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
      assert.are.equal("ok In sync with 2 officers or Raid Leads", pillWords(card))
      assert.is_true(card.change:IsShown())
    end)

    it("redraws when another officer chooses for the group", function()
      local card = syncState().sync
      receive("S;-;" .. (NOW + 300) .. ";" .. MAELIS, MAELIS)
      wow.advance(1)
      assert.is_true(ns.Selection.IsQuiet())
      assert.are.equal("neutral Not a guild run", pillWords(card))
    end)

    it("is chosen from the menu too", function()
      local card = syncState().sync
      click(card.change)
      pick(ns.Settings.menus.raid.menu, "Not a guild run")
      assert.is_true(ns.Selection.IsQuiet())
    end)
  end)

  it("with no raid chosen, says so and offers the raids", function()
    startWithHelper({ helperRaid("raid00001", "Onyxia's Lair", NOW, 40) })
    local card = openSettings(ns).sync
    assert.are.equal("warn No raid chosen", pillWords(card))
    assert.is_true(card.text:IsShown())
    assert.are.equal("No raid chosen yet. Awards are held as \"no raid\" until you choose one.",
      card.text:GetText())
    assert.is_true(card.change:IsShown())
    assert.is_true(card.off:IsShown())
    click(card.change)
    pick(ns.Settings.menus.raid.menu, "Onyxia's Lair")
    assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
  end)

  describe("crowded (settings-crowded)", function()
    local function crowded()
      startWithHelper({ helperRaid("raid00001", "Onyxia's Lair", NOW, 40),
        helperRaid("raid00002", "Hyjal Summit", NOW + 84600, 20),
        helperRaid("raid00003", LONG, NOW + 9000, 10) })
      -- Three awards made before a raid was chosen.
      award({ item = 101 })
      award({ item = 102, char = "Sefa Oakhollow", method = "SR", roll = 87 })
      award({ item = 103, char = nil, user = nil, method = "DISENCHANT_BANK" })
      ns.Selection.Paste(pasted("raid00004", "SON004", "Onyxia's Lair: alt run"))
      assert.is_true(ns.Selection.ChooseRaid("raid00001", true))
      wow.state.items[101] = { name = "Band of the Barrow King" }
      return openSettings(ns)
    end

    it("cuts a long raid name, whole in its tooltip, and offers Remove on a pasted raid", function()
      local card = crowded().sync
      local rows = card.raids.rows
      assert.are.equal(4, #rows)
      -- Soonest first: the alt run starts with Onyxia's Lair, then the long name, then Hyjal Summit.
      local long = rows[3].cells[1]
      assert.is_true(long.cut)
      assert.are.equal(LONG, long.whole)
      assert.is_truthy(long:GetText():find("…$"))
      assert.is_true(long:GetStringWidth() <= 220)
      rows[3].scripts.OnEnter(rows[3])
      assert.is_true(ns.Kit.sharedTooltip:IsShown())
      assert.are.equal(LONG, ns.Kit.sharedTooltip.lines[1]:GetText())
      rows[3].scripts.OnLeave(rows[3])
      assert.are.same({ "Onyxia's Lair: alt run", date("%a %d %b %H:%M", NOW), "0", "0",
        "Pasted " .. date("%H:%M", NOW) }, cellTexts(rows[2]))
      for _, i in ipairs({ 1, 3, 4 }) do assert.is_nil(rows[i].remove) end
      assert.are.equal("Remove", rows[2].remove.label:GetText())
      assert.are.equal("quiet", rows[2].remove.kind)
      -- With no awards it is removed at once.
      click(rows[2].remove)
      assert.is_nil(ns.Raids.Get("raid00004"))
      wow.advance(1)
      assert.are.equal(3, #card.raids.rows)
    end)

    it("asks before removing a pasted raid with awards; its awards stay", function()
      local card = crowded().sync
      ns.db.awards = ns.db.awards or {}
      ns.db.awards.raid00004 = { { key = "a1" } }
      ns.Window.Refresh()
      wow.advance(1)
      click(card.raids.rows[2].remove)
      assert.is_not_nil(ns.Raids.Get("raid00004"))
      local notice = ns.Settings.question
      assert.is_truthy(notice.title:GetText():find("Remove", 1, true))
      assert.are.equal("Its 1 award stays saved.", notice.text:GetText())
      click(notice.actions[2])
      assert.is_nil(ns.Raids.Get("raid00004"))
      assert.are.equal(1, #ns.Raids.Awards("raid00004"))
    end)

    it("lists the awards made with no raid, and attaches them to the picked raid", function()
      local card = crowded().sync
      assert.is_true(card.noRaidNote:IsShown())
      local warn = "|cff" .. ns.Kit.color.warn.hex:sub(2)
      assert.are.equal(warn .. "3 awards aren't linked to a raid.|r They were made before a raid was chosen,"
        .. " so they haven't gone to the site.", card.noRaidNote.text:GetText())
      local tbl = card.noRaid
      assert.are.same({ "ITEM", "WINNER", "HOW", "TIME" }, texts(tbl.labels))
      assert.are.equal(3, #tbl.rows)
      assert.are.equal("Band of the Barrow King", tbl.rows[1].cells[1]:GetText())
      assert.are.equal("Item 102", tbl.rows[2].cells[1]:GetText())
      -- Its name arrives later: the table redraws with it.
      wow.state.items[102] = { name = "Emberwake Mantle" }
      wow.fire("GET_ITEM_INFO_RECEIVED", 102, true)
      wow.advance(1)
      tbl = card.noRaid
      assert.are.equal("Emberwake Mantle", tbl.rows[2].cells[1]:GetText())
      assert.is_truthy(tbl.rows[1].cells[2]:GetText():find("Wilhelminaar Thistlewoode", 1, true))
      assert.are.equal("hr", tbl.rows[1].cells[3].pill.tone)
      assert.are.equal("sr", tbl.rows[2].cells[3].pill.tone)
      assert.are.equal("Roll 87", tbl.rows[2].cells[3].text:GetText())
      assert.are.equal("Disenchant/bank", tbl.rows[3].cells[2]:GetText())
      assert.are.equal("–", tbl.rows[3].cells[3].text:GetText())
      assert.are.equal(date("%H:%M", NOW), tbl.rows[1].cells[4]:GetText())
      -- Attach to: the selected raid, until another is picked.
      assert.are.equal("Attach to", card.attachLabel:GetText())
      assert.are.equal("Onyxia's Lair", card.attachPicker.text:GetText())
      assert.are.equal("normal", card.attach.state)
      assert.are.equal("danger", card.discard.kind)
      click(card.attachPicker)
      local menu = ns.Settings.menus.attach.menu
      assert.are.equal(4, #menu.rows)
      pick(menu, "Hyjal Summit")
      wow.advance(1)
      assert.are.equal("Hyjal Summit", card.attachPicker.text:GetText())
      click(card.attach)
      assert.are.equal(0, #ns.Raids.RealNoRaidAwards())
      assert.are.equal(3, #ns.Raids.Awards("raid00002"))
      wow.advance(1)
      assert.is_false(card.noRaidNote:IsShown())
      assert.is_false(card.noRaid:IsShown())
      assert.is_false(card.attach:IsShown())
      assert.is_false(card.discard:IsShown())
    end)

    it("can't attach in a run that isn't a guild run, and says why", function()
      local card = crowded().sync
      click(card.attachPicker)
      pick(ns.Settings.menus.attach.menu, "Onyxia's Lair")
      ns.Selection.ChooseOff()
      ns.Window.Refresh()
      wow.advance(1)
      assert.are.equal("disabled", card.attach.state)
      assert.are.equal("Not a guild run records nothing new.", card.attach.reason)
      click(card.attach)
      assert.are.equal(3, #ns.Raids.RealNoRaidAwards())
    end)

    it("discards them after asking, and asks again when one was added meanwhile", function()
      local card = crowded().sync
      ns.Selection.Clear()
      click(card.discard)
      local notice = ns.Settings.question
      assert.is_truthy(notice.title:GetText():find("3 awards", 1, true))
      assert.are.same({ "Cancel", "Discard" }, { notice.actions[1].text:GetText(),
        notice.actions[2].text:GetText() })
      award({ item = 104 })
      click(notice.actions[2])
      assert.are.equal(4, #ns.Raids.RealNoRaidAwards())
      notice = ns.Settings.question
      assert.is_true(notice:IsShown())
      assert.is_truthy(notice.title:GetText():find("4 awards", 1, true))
      click(notice.actions[2])
      assert.are.equal(0, #ns.Raids.RealNoRaidAwards())
      wow.advance(1)
      assert.is_false(card.noRaidNote:IsShown())
    end)
  end)

  describe("without the helper (settings-paste)", function()
    local function pastedState()
      ns = start()
      ns.Selection.Paste(pasted("raid00001", "SON001", "Onyxia's Lair"))
      ns.Selection.Paste(pasted("raid00002", "SHY002", "Hyjal Summit"))
      assert.is_true(ns.Selection.ChooseRaid("raid00001"))
      award()
      award({ item = 101 })
      return openSettings(ns)
    end

    it("copies a raid's awards, selected for Ctrl+C, with the count", function()
      local card = pastedState().sync
      assert.are.equal("Copy a raid's awards and paste them into Import awards on its raid page.",
        card.outText:GetText())
      assert.is_true(card.copyPicker:IsShown())
      assert.are.equal("Onyxia's Lair", card.copyPicker.text:GetText())
      assert.are.equal("Copy awards", card.copy.label:GetText())
      assert.are.equal("primary", card.copy.kind)
      assert.is_false(card.copyField:IsShown())
      assert.is_false(card.copyField.note:IsShown())
      click(card.copy)
      wow.advance(1)
      local field = card.copyField
      assert.is_true(field:IsShown())
      assert.are.equal(ns.Sync.CopyOut("raid00001"), field:GetText())
      assert.is_true(field.highlighted)
      assert.is_true(field.focused)
      assert.are.equal("copy", field.state)
      assert.are.equal("2 awards and 0 undos, selected. Press Ctrl+C, then paste into Import awards on the"
        .. " raid page. Practice awards are never included.", field.note:GetText())
      assert.is_true(field.note:IsShown())
      -- Typing doesn't change it.
      field:SetText("x")
      field.scripts.OnTextChanged(field, true)
      assert.are.equal(ns.Sync.CopyOut("raid00001"), field:GetText())
      -- The card grows to hold it.
      local y = card:GetHeight()
      assert.is_true(y > field:GetHeight())
    end)

    it("copies another raid when picked, and can't copy one with nothing to send", function()
      local card = pastedState().sync
      click(card.copy)
      click(card.copyPicker)
      local menu = ns.Settings.menus.copy.menu
      -- Only raids with awards to copy are offered.
      assert.are.equal(1, #menu.rows)
      assert.are.equal("Onyxia's Lair", menu.rows[1].item.words)
      ns.Selection.ChooseRaid("raid00002", true)
      ns.Window.Refresh()
      wow.advance(1)
      -- The copied text stays the picked raid's until another is picked.
      assert.are.equal("Onyxia's Lair", card.copyPicker.text:GetText())
      -- A removed raid's awards can still be copied (#187).
      ns.Raids.Remove("raid00001", true)
      wow.advance(1)
      assert.are.equal("Onyxia's Lair", card.copyPicker.text:GetText())
      assert.is_true(card.copyField:IsShown())
    end)

    it("can't copy with no awards to send, and says why", function()
      ns = start()
      ns.Selection.Paste(pasted("raid00001", "SON001", "Onyxia's Lair"))
      local card = openSettings(ns).sync
      assert.are.equal("Choose a raid", card.copyPicker.text:GetText())
      assert.are.equal("disabled", card.copy.state)
      assert.are.equal("Nothing to copy yet.", card.copy.reason)
      click(card.copy)
      assert.is_false(card.copyField:IsShown())
      assert.is_false(card.copyField.note:IsShown())
    end)
  end)

  it("isn't shown in members' mode", function()
    ns = start()
    local page = openSettings(ns)
    assert.is_false(page.sync:IsShown())
    assert.are.equal(page.connection:GetHeight() + 12 + page.addon:GetHeight(), page.body:GetHeight())
  end)
end)
