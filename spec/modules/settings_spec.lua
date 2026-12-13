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
  for _, key in ipairs({ "practice", "minimap", "size", "version" }) do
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
      assert.are.equal("Loading reserves turns on officer mode.", box.note:GetText())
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
      assert.are.equal("ok Connected as an officer", pillWords(card))
      assert.are.equal("", card.paste:GetText())
      assert.is_nil(ns.Settings.View().error)
      assert.are.same({ "Practice mode", "Minimap button", "Window size", "Version" }, addonRows(page))
    end)
  end)

  describe("in officer mode", function()
    it("with the helper, says what it read (settings-connection)", function()
      ns = start({ inbox = { formatVersion = 1, written = NOW - 60,
        raids = { inboxRaid("raid00001"), inboxRaid("raid00002") } } })
      local page = openSettings(ns)
      local card = page.connection
      assert.are.equal("ok Connected as an officer", pillWords(card))
      assert.are.equal("Through the desktop helper. It read 2 raids when you logged in at "
        .. date("%H:%M", NOW) .. ".", card.text:GetText())
      assert.is_true(card.small:IsShown())
      assert.are.equal("New raids on the site show here after a /reload.", card.small:GetText())
      for _, piece in ipairs({ card.paste, card.another, card.load, card.link }) do
        assert.is_false(piece:IsShown())
      end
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
      assert.are.equal("ADD ANOTHER RAID", field.label:GetText())
      assert.is_false(field.note:IsShown())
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
      assert.is_false(ns.UI.button:IsShown())
      page = reload()
      toggle = page.addon.rows.minimap.control
      assert.is_false(ns.UI.button:IsShown())
      assert.is_false(toggle.on)
      wow.slash("/bf minimap")
      assert.is_true(ns.UI.button:IsShown())
      assert.is_true(toggle.on)
      click(toggle)
      wow.slash("/bf minimap")
      assert.is_true(toggle.on)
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
    assert.are.equal("ok Connected as an officer", pillWords(page.connection))
    ns.Raids.Remove("raid00001")
    assert.are.equal(0, #ns.Raids.Status())
    wow.advance(1)
    assert.are.equal("neutral Not connected", pillWords(page.connection))
    assert.is_true(page.connection.paste:IsShown())
    assert.are.same({ "Minimap button", "Window size", "Version" }, addonRows(page))
  end)
end)
