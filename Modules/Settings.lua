-- Settings: the window's Settings section (#244), as design A draws it (design/212-addon-look: the
-- settings-connection, settings-member, settings-paste-error and settings-addon states), built from
-- the toolkit alone. One page that scrolls, its heading included, of cards: Site connection (the
-- helper, or the paste box and Load) and This add-on (practice mode for officers, the minimap button,
-- window size and the version). The Raid sync card, between them in officer mode, is #318's. Loading
-- is Sync's (Sync.Load); its question is asked in a notice. Window builds it into its Settings section
-- (Settings.Page, Settings.Build) and redraws it with the window (Settings.Refresh).
-- Assumed, not seen in the game: the page's ScrollFrame clips the cards.
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local Settings = {}
ns.Settings = Settings

-- Design A's words.
Settings.CONNECTION, Settings.ADDON = "Site connection", "This add-on"
Settings.CONNECTED, Settings.NOT_CONNECTED = "Connected as an officer", "Not connected"
Settings.FOR_OFFICERS = "For officers: run the helper, or paste Copy reserves from the raid page."
Settings.PASTE_LABEL, Settings.ANOTHER = "Reserves from the site", "Add another raid"
Settings.PLACEHOLDER, Settings.LOAD = "Paste Copy reserves here", "Load"
Settings.LOAD_HINT = "Loading reserves turns on officer mode."
Settings.NOT_RESERVES = "This isn't reserves from the site. On the raid page, choose Copy reserves and"
  .. " paste all of it here."
Settings.HELPER = "Through the desktop helper. It read %s when you logged in at %s."
Settings.RELOAD = "New raids on the site show here after a /reload."
Settings.PASTED = "Reserves pasted at %s. "
Settings.NO_HELPER = "The helper isn't running, so copy awards out under Raid sync when the raid ends."
-- A pasted text that needs a newer add-on: where to get it.
Settings.DOWNLOAD = "Download page"
Settings.RELEASES = "https://github.com/robpaolella/bureaucracy-forever-addon/releases/latest"

Settings.ROWS = {
  practice = { "Practice mode", "Made-up reserves from your group, to try the add-on out. Nothing is"
    .. " recorded or sent to the site. /bf practice does the same." },
  minimap = { "Minimap button", "The guild logo by the minimap. Click it to open or close this window." },
  size = { "Window size", "Shrink the window while you raid, or grow it to read." },
  version = { "Version", "Type /bf to open or close this window. Esc closes it." },
}

local WIDTH, HEIGHT, HEAD = Kit.size.window.width, Kit.size.window.height, Kit.size.header
local CONTENT = WIDTH - 2 - 2 * Kit.space.padSides
-- The page fills the window under the header's line; its scroll frame sits 1 in, so the heading is
-- placed 1 short of the window's padding.
local LEFT, TOP, FOOT = Kit.space.padSides - 1, Kit.space.padTop - 1, 24
local PAD = 1 + Kit.space.card           -- a card's line and padding
local INNER = CONTENT - 2 * PAD          -- a card's content width
local TITLE, TITLE_GAP, HELP_GAP, BLOCK = 20, 10, 4, 16
local LABEL, ROW_PAD, ROW_GAP, NOTE_GAP = 16, 10, 2, 14

local clock, plural = ns.Sync.Clock, ns.Sync.Plural

-- What the page holds this session: the paste's error and whether it needs a newer add-on.
local view = {}
local page -- the drawn page: { list, body, connection, addon }

-- Questions ----------------------------------------------------------------------------------

-- Asks question (Sync's: { title, text, yes, no, apply }) in a notice in the middle of the screen;
-- Yes runs apply and redraws. In a boss fight it is held until the fight ends (DESIGN.md, Notice), a
-- later one replacing it. Esc closes it before the window: it sits in a named frame listed in
-- UISpecialFrames.
local holder
local function ask(question)
  if ns.Window.InBossFight() then
    Settings.held = question
    return
  end
  if not holder then
    holder = CreateFrame("Frame", "BureaucracyForeverSettingsQuestion", UIParent)
    holder:SetAllPoints(UIParent)
    holder:SetFrameStrata("DIALOG")
    holder:SetScript("OnHide", function()
      if Settings.question then Settings.question:Hide() end
    end)
    table.insert(UISpecialFrames, "BureaucracyForeverSettingsQuestion")
  end
  if Settings.question then Settings.question:Hide() end
  local notice = Kit.Notice({ title = question.title, text = question.text, actions = {
    { words = question.no },
    { words = question.yes, primary = true, onClick = function()
      question.apply()
      ns.Window.Refresh()
    end },
  } }, holder)
  notice:SetScript("OnHide", function(self)
    if Settings.question == self then
      Settings.question = nil
      holder:Hide()
    end
  end)
  Settings.question = notice
  holder:Show()
end

for _, event in ipairs({ "ENCOUNTER_END", "ADDON_RESTRICTION_STATE_CHANGED" }) do
  ns.On(event, function()
    local question = Settings.held
    if not question or ns.Window.InBossFight() then return end
    Settings.held = nil
    ask(question)
  end)
end

-- Pieces ---------------------------------------------------------------------------------------

-- A card: ink-850 inside a line, radius 8, with its title.
local function newCard(parent, title)
  local card = CreateFrame("Frame", nil, parent)
  card:SetWidth(CONTENT)
  card.box = Kit.BorderedBox(card, Kit.radius.card, "line", "ink-850")
  card.title = Kit.Text(card, "cardTitle")
  card.title:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -PAD)
  Kit.SetText(card.title, title)
  card.pills = {}
  return card
end

-- Shows the card's status pill in tone with words, at its title's right; made once per words.
local function statusPill(card, tone, words)
  local key = tone .. ":" .. words
  for k, pill in pairs(card.pills) do pill:SetShown(k == key) end
  if not card.pills[key] then
    local pill = Kit.StatusPill(card, tone, words)
    pill:SetPoint("TOPRIGHT", card, "TOPRIGHT", -PAD, -(PAD + (TITLE - Kit.size.pill.height) / 2))
    card.pills[key] = pill
  end
  card.pill = card.pills[key]
end

local function newText(card, step, colour)
  local text = Kit.Text(card, step, colour)
  text:SetWordWrap(true)
  return text
end

-- Puts a piece x, y from the card's top left (its content's left by default).
local function put(piece, card, y, x)
  piece:ClearAllPoints()
  piece:SetPoint("TOPLEFT", card, "TOPLEFT", x or PAD, -y)
end

-- Puts a wrapped text width wide; returns its height.
local function putText(text, card, y, width, x)
  text:SetWidth(width or INNER)
  put(text, card, y, x)
  return math.ceil(text:GetStringHeight())
end

-- Site connection ------------------------------------------------------------------------------

-- The error under the paste box for a refused text: design A's words for text that isn't the
-- site's reserves, Sync's for the rest (parts missing, a newer add-on needed, too long).
function Settings.PasteError(result)
  local text = result.text
  if text:find("^This isn't the reserves text")
    or text:find("^The reserves text isn't a raid snapshot") then
    return Settings.NOT_RESERVES
  end
  return text
end

-- Load: loads the pasted text (Sync.Load), asking first when the selected raid has awards. A refused
-- text stays in the box with its error.
function Settings.Load(text)
  local loaded = ns.Sync.Load(text)
  if loaded.raid then
    view.error, view.link = nil, false
    for _, field in ipairs({ page.connection.paste, page.connection.another }) do
      field:SetText("")
      field:ClearFocus()
    end
    if loaded.question then ask(loaded.question) end
  else
    view.error, view.link = Settings.PasteError(loaded.result), loaded.result.link == true
  end
  ns.Window.Refresh()
  return loaded
end

local function buildConnection(body)
  local card = newCard(body, Settings.CONNECTION)
  card.text = newText(card, "body")
  card.small = newText(card, "help")
  local function load(field) return function() Settings.Load(field:GetText()) end end
  card.paste = KitControls.Field(card, INNER, { paste = true, label = Settings.PASTE_LABEL,
    placeholder = Settings.PLACEHOLDER })
  card.another = KitControls.Field(card, INNER, { label = Settings.ANOTHER,
    placeholder = Settings.PLACEHOLDER })
  -- The site's reserves text runs far past the game's default limit; Enter loads it.
  for _, field in ipairs({ card.paste, card.another }) do
    field:SetMaxLetters(0)
    field.onLoad = load(field)
    field:SetScript("OnEnterPressed", field.onLoad)
  end
  card.load = KitControls.Button(card, "secondary", Settings.LOAD, { ground = "ink-850",
    onClick = function() card.field.onLoad() end })
  card.link = KitControls.Field(card, INNER, { label = Settings.DOWNLOAD, copy = Settings.RELEASES })
  return card
end

-- The raids the helper read, and the latest paste's time.
local function sources(raids)
  local inbox, pastedAt = 0, nil
  for _, raid in ipairs(raids) do
    if raid.inbox then inbox = inbox + 1 end
    if raid.origin == "pasted" and raid.loadedAt and (not pastedAt or raid.loadedAt > pastedAt) then
      pastedAt = raid.loadedAt
    end
  end
  return inbox, pastedAt
end

local function fillConnection(card, officer)
  local raids = ns.Raids.Status()
  local helper = ns.Inbox.HelperPresent()
  card.mode = not officer and "member" or helper and "helper" or "pasted"
  if officer then
    statusPill(card, "ok", Settings.CONNECTED)
  else
    statusPill(card, "neutral", Settings.NOT_CONNECTED)
  end
  if card.mode == "member" then
    Kit.SetText(card.text, Settings.FOR_OFFICERS)
  elseif card.mode == "helper" then
    local inbox = sources(raids)
    local readAt = ns.Inbox.Status().readAt
    Kit.SetText(card.text, Settings.HELPER:format(plural(inbox, "raid", "raids"),
      readAt and clock(readAt) or "?"))
    Kit.SetText(card.small, Settings.RELOAD)
  else
    local _, pastedAt = sources(raids)
    Kit.SetText(card.text, (pastedAt and Settings.PASTED:format(clock(pastedAt)) or "") .. Settings.NO_HELPER)
  end
  card.small:SetShown(card.mode == "helper")
  card.field = card.mode == "member" and card.paste or card.another
  for _, field in ipairs({ card.paste, card.another }) do
    local shown = field == card.field and card.mode ~= "helper"
    field:SetShown(shown)
    field.label:SetShown(shown)
    field.note:SetShown(shown)
  end
  card.paste.hint = Settings.LOAD_HINT
  KitControls.SetFieldError(card.field, view.error)
  card.load:SetShown(card.mode ~= "helper")
  local link = view.link and card.mode ~= "helper"
  card.link:SetShown(link)
  card.link.label:SetShown(link)
  card.link.note:SetShown(link)
end

local function layConnection(card)
  local y = PAD + TITLE + TITLE_GAP
  y = y + putText(card.text, card, y)
  if card.mode == "helper" then
    y = y + HELP_GAP
    y = y + putText(card.small, card, y)
    return y + PAD
  end
  local load = card.load:GetWidth()
  if load <= 2 * Kit.size.button.sides then return false end
  y = y + 12 + LABEL + 4
  local field = card.field
  field:SetWidth(INNER - Kit.space.controls - load)
  put(field, card, y)
  card.load:ClearAllPoints()
  card.load:SetPoint("TOPLEFT", field, "TOPRIGHT", Kit.space.controls, 0)
  y = y + field:GetHeight()
  if field.note:IsShown() and (field.note:GetText() or "") ~= "" then
    field.note:SetWidth(INNER)
    y = y + 4 + math.ceil(field.note:GetStringHeight())
  end
  if card.link:IsShown() then
    y = y + 12 + LABEL + 4
    put(card.link, card, y)
    card.link.note:SetWidth(INNER)
    y = y + card.link:GetHeight() + 4 + math.ceil(card.link.note:GetStringHeight())
  end
  return y + PAD
end

-- This add-on ------------------------------------------------------------------------------------

-- Whether the minimap button shows (#275 moves it to ns.Minimap; the later build adjusts this and
-- the toggle's call).
local function minimapShown() return ns.UI.button ~= nil and ns.UI.button:IsShown() end

local function newRow(card, key, control)
  local row = { key = key, control = control }
  row.line = Kit.Line(card, "line-faint", INNER, 1)
  row.label = Kit.Text(card, "strong")
  Kit.SetText(row.label, Settings.ROWS[key][1])
  row.help = newText(card, "help")
  Kit.SetText(row.help, Settings.ROWS[key][2])
  card.rows[key] = row
  return row
end

local function buildAddon(body)
  local card = newCard(body, Settings.ADDON)
  card.rows = {}
  newRow(card, "practice", KitControls.Toggle(card, false, function(on) ns.SetPractice(on) end))
  newRow(card, "minimap", KitControls.Toggle(card, true, function(on)
    ns.UI.ShowMinimapButton(on)
    ns.Window.Refresh()
  end))
  local sizes = {}
  for i, size in ipairs(ns.Window.SIZES) do sizes[i] = size .. "%" end
  newRow(card, "size", KitControls.Segmented(card, sizes, ns.Window.WindowSize() .. "%", function(value)
    ns.Window.SetWindowSize(tonumber(value:match("^(%d+)")))
    ns.Window.Refresh()
  end))
  local version = Kit.Text(card, "strong")
  version.isText = true
  newRow(card, "version", version)
  return card
end

local function fillAddon(card, officer)
  local rows = card.rows
  local practice = rows.practice
  for _, piece in ipairs({ practice.line, practice.label, practice.help, practice.control }) do
    piece:SetShown(officer)
  end
  KitControls.SetToggle(rows.practice.control, ns.Practice())
  KitControls.SetToggle(rows.minimap.control, minimapShown())
  KitControls.SelectSegment(rows.size.control, ns.Window.WindowSize() .. "%")
  Kit.SetText(rows.version.control, tostring(ns.version))
  card.officer = officer
end

local function layAddon(card)
  local y = PAD + TITLE + 4
  local first = true
  for _, key in ipairs({ "practice", "minimap", "size", "version" }) do
    local row = card.rows[key]
    if key ~= "practice" or card.officer then
      row.line:SetShown(not first)
      if not first then put(row.line, card, y) end
      first = false
      local ctl = row.control.isText and Kit.Width(row.control) or row.control:GetWidth()
      if not ctl or ctl <= 0 then return false end
      local top = y + ROW_PAD
      put(row.label, card, top)
      local tall = Kit.type.strong.size + 4 + ROW_GAP
      tall = tall + putText(row.help, card, top + tall, INNER - ctl - BLOCK)
      row.control:ClearAllPoints()
      row.control:SetPoint("RIGHT", card, "TOPRIGHT", -PAD, -(top + tall / 2))
      y = top + tall + ROW_PAD
    end
  end
  return y + PAD - ROW_PAD
end

-- Building and drawing ---------------------------------------------------------------------------

-- The page: a list that scrolls, filling the window under the header's line, without the list's own
-- frame; the section's heading, notes and cards go in its content. Returns the content, and where
-- the heading goes in it.
function Settings.Page(section)
  local list = Kit.ScrollList(section.frame, WIDTH - 2, HEIGHT - HEAD - 2)
  list:SetPoint("TOPLEFT", section.frame, "TOPLEFT", -Kit.space.padSides, Kit.space.padTop)
  Kit.Tint(list.box.line, "ink-950", 0)
  Kit.Tint(list.box.fill, "ink-950", 0)
  -- The list's own scroll frame clips the page; the section's frame would cut it at the padding.
  section.frame:SetClipsChildren(false)
  page = { list = list }
  Settings.page = page
  return list.content, LEFT, TOP
end

-- Builds the cards into section.body, under the heading and notes.
function Settings.Build(section)
  local body = CreateFrame("Frame", nil, page.list.content)
  body:SetSize(CONTENT, 0)
  section.body = body
  page.body = body
  page.connection = buildConnection(body)
  page.addon = buildAddon(body)
end

-- Fills the cards for the role and the moment; lays them out once the fonts have loaded.
function Settings.Refresh(section)
  if not page or not page.body then return end
  local officer = ns.Roles.IsOfficerMode()
  fillConnection(page.connection, officer)
  fillAddon(page.addon, officer)
  local request = {}
  page.request = request
  Kit.AfterFonts(function()
    if page.request ~= request then return end
    return Settings.Lay(section)
  end)
end

local LAYS = { connection = layConnection, addon = layAddon }

-- Lays the cards out top down, 12 apart, and sizes the page: its padding, the heading and notes as
-- Window lays them, the cards and 24 under them.
function Settings.Lay(section)
  local y = 0
  for _, key in ipairs({ "connection", "addon" }) do
    local card = page[key]
    if card:IsShown() then
      local tall = LAYS[key](card)
      if not tall then return false end
      card:SetHeight(tall)
      put(card, page.body, y, 0)
      y = y + tall + Kit.space.cards
    end
  end
  page.body:SetHeight(y - Kit.space.cards)
  local top = TOP + section.head:GetHeight() + Kit.space.section
  for _, note in ipairs({ section.fight, section.practice }) do
    if note:IsShown() then top = top + note:GetHeight() + NOTE_GAP end
  end
  page.list.content:SetHeight(top + page.body:GetHeight() + FOOT)
  Kit.ScrollTo(page.list, page.list.scroll:GetVerticalScroll())
end

-- The session's page state, for the tests: the paste error and whether it links.
function Settings.View() return view end
