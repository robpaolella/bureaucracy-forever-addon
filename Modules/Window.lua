-- Window: the add-on's window (#228), as design A draws it (design/212-addon-look, the
-- loot-officer, group-officer, loot-member, practice, boss-fight, scale-60 and scale-140 states),
-- built from the toolkit alone. 880 x 580 at window size 100%, scaled whole from 60% to 140%; a 52
-- header with the wordmark, the section links, Boss fight and Practice when on, the role pill and
-- the close mark; no footer. Sections by role: officer mode has Loot, Group and Settings, members'
-- mode Loot and Settings. Loot's and Group's heading names the chosen raid, its start and who chose
-- it, and the loot master. Loot's body is Loot's (#229), or for a member who isn't the loot master
-- MembersLoot's (#323), Settings' is Settings' (#244), a page that
-- scrolls with its heading; Group's is Group's (#201), likewise. /bf and the
-- minimap button call Window.Toggle, which builds it on first use; Settings' Window size calls
-- Window.SetWindowSize.
-- Saved in BureaucracyForeverDB.window: the spot (its centre's offset from the screen's, in screen
-- units), the window size (a percent) and whether it was open, each written on its first change.
-- Assumed, not yet seen in the game: Esc goes through a hidden frame named in UISpecialFrames,
-- shown only while the window is open and none of the add-on's notices, questions or dialogs is,
-- so one Esc closes those and the next the window; the game hides the frames in UISpecialFrames in
-- list order, and this one is listed first.
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local Window = {}
ns.Window = Window

local WIDTH, HEIGHT = Kit.size.window.width, Kit.size.window.height
local HEAD, PAD_TOP, PAD_SIDES = Kit.size.header, Kit.space.padTop, Kit.space.padSides
local CONTENT = WIDTH - 2 - 2 * PAD_SIDES
local BRAND_LEFT, BRAND_GAP, LINK_GAP, RIGHT_PAD, PILL_GAP = 18, 28, 4, 10, 8
local EYEBROW, TITLE_GAP, TITLE, LINE, NOTE_GAP, EMPTY_HEIGHT = 12, 4, 28, 18, 14, 184
local ESC = "BureaucracyForeverWindowEsc"
-- Wordmark.tga holds the site's 1000 x 201 wordmark at 512 x 103, rows 12 to 114 of its 128
-- (spec/media/make-media.sh): those rows, drawn 30 high, are design A's wordmark, 149 wide.
local WORDMARK_TOP, WORDMARK_BOTTOM, WORDMARK_WIDTH = 12 / 128, 115 / 128, 149

-- Window size, as Settings offers it (DESIGN.md, Units and scale).
Window.SIZES = { 60, 80, 100, 120, 140 }
Window.DEFAULT_SIZE = 100

Window.ORDER = { "loot", "group", "settings" }
Window.NAMES = { loot = "Loot", group = "Group", settings = "Settings" }

-- Each section's empty state; Loot's differs by role. Settings and Group have none: they always draw.
Window.EMPTY = {
  loot = { "No loot yet tonight", "Loot a boss and its drops show here, each with who should get it." },
  lootMember = { "No loot yet tonight",
    "When the loot master loots a boss, its drops and who gets them show here." },
}

Window.FIGHT = { "Boss fight.",
  "Messages to other officers and Raid Leads and raid chat lines wait until it ends. Nothing is lost." }
Window.PRACTICE = { "Practice mode.",
  "Reserves are made up from your group. Nothing is recorded, announced or sent to the site." }
Window.NO_MASTER = "No loot master (master loot is off)"

Window.links = {}    -- section key -> its link in the header
Window.sections = {} -- section key -> { frame, head, eyebrow, title, run, master, fight, practice, empty }
Window.pills = {}    -- fight, practice, officer, member: the header's pills

local window, escProxy
local current = "loot"

-- The saved part of BureaucracyForeverDB, made on the first write.
local function saved()
  ns.db.window = ns.db.window or {}
  return ns.db.window
end
local function read() return ns.db.window or {} end

local function isNumber(value)
  return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function validSize(percent)
  for _, size in ipairs(Window.SIZES) do
    if size == percent then return true end
  end
  return false
end

-- The window size, as a percent: the saved one, or 100.
function Window.WindowSize()
  local size = read().size
  return validSize(size) and size or Window.DEFAULT_SIZE
end

-- The saved spot, or nil when there is none or the window at its size would leave the screen
-- there (a smaller resolution than last time, or a larger window size).
local function savedSpot()
  local spot = read().spot
  if type(spot) ~= "table" or not isNumber(spot.x) or not isNumber(spot.y) then return end
  local scale = Window.WindowSize() / 100
  if math.abs(spot.x) + WIDTH * scale / 2 > UIParent:GetWidth() / 2
    or math.abs(spot.y) + HEIGHT * scale / 2 > UIParent:GetHeight() / 2 then
    return
  end
  return spot
end

-- Places the window at its saved spot, or in the middle of the screen. Offsets are in the window's
-- own scaled units, so the screen spot is divided by its scale.
local function place()
  local spot = savedSpot() or { x = 0, y = 0 }
  local scale = window:GetScale()
  window:ClearAllPoints()
  window:SetPoint("CENTER", UIParent, "CENTER", spot.x / scale, spot.y / scale)
end

local function saveSpot()
  local x, y = window:GetCenter()
  if not x then return end
  local scale = window:GetScale()
  saved().spot = { x = x * scale - UIParent:GetWidth() / 2, y = y * scale - UIParent:GetHeight() / 2 }
end

-- Sets the window size from a percent in Window.SIZES, keeping it saved; the window keeps its spot.
-- Returns false, changing nothing, for any other value.
function Window.SetWindowSize(percent)
  if not validSize(percent) then return false end
  saved().size = percent
  if window then
    window:SetScale(percent / 100)
    place()
  end
  return true
end

-- Esc ------------------------------------------------------------------------------------------

-- Whether one of the add-on's other frames that Esc closes is open (a notice, question or dialog).
local function othersOpen()
  for _, name in ipairs(UISpecialFrames) do
    local frame = _G[name]
    if name ~= ESC and frame ~= window and name:find("^BureaucracyForever") and frame and frame:IsShown() then
      return true
    end
  end
  return false
end

local hooked, syncing = {}, false
local syncEsc

-- Shows the Esc frame while the window is open and nothing else of the add-on's is; it follows
-- those frames opening and closing.
function syncEsc()
  if not window then return end
  for _, name in ipairs(UISpecialFrames) do
    local frame = _G[name]
    if frame and not hooked[frame] and name ~= ESC and name:find("^BureaucracyForever") then
      hooked[frame] = true
      frame:HookScript("OnShow", syncEsc)
      frame:HookScript("OnHide", syncEsc)
    end
  end
  syncing = true
  escProxy:SetShown(window:IsShown() and not othersOpen())
  syncing = false
end

-- Listed now, before any other of the add-on's frames, so the game reaches it first.
escProxy = CreateFrame("Frame", ESC, UIParent)
escProxy:Hide()
escProxy:SetScript("OnHide", function()
  if not syncing and window then window:Hide() end
end)
table.insert(UISpecialFrames, ESC)

-- What the window shows ------------------------------------------------------------------------

-- Whether a boss fight is on: the Encounter limit, or the chat lockdown that comes with it.
function Window.InBossFight()
  local active = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
  local types = Enum and Enum.AddOnRestrictionType
  if active and types and types.Encounter ~= nil then
    local ok, on = pcall(active, types.Encounter)
    if ok and on then return true end
  end
  return ns.Popup.ChatLocked()
end

-- The sections the role sees, in order.
function Window.Sections()
  if ns.Roles.IsOfficerMode() then return { "loot", "group", "settings" } end
  return { "loot", "settings" }
end

local function colourHex(name) return "|cff" .. Kit.color[name].hex:sub(2) end
local function rgbHex(rgb)
  return string.format("|cff%02x%02x%02x", rgb[1] * 255 + 0.5, rgb[2] * 255 + 0.5, rgb[3] * 255 + 0.5)
end
local plain = ns.Sync.Plain

-- The colour code of a group member's class colour (text only, DESIGN.md), or fg's when the roster
-- doesn't give it.
function Window.ClassColour(name)
  local bare = ns.Rules.Bare
  for i = 1, GetNumGroupMembers() do
    local member, _, _, _, _, file = GetRaidRosterInfo(i)
    local rgb = member and bare(member) == bare(name) and type(file) == "string"
      and ns.KitData.CLASS[file:lower()]
    if rgb then return rgbHex(rgb) end
  end
  return colourHex("fg")
end

-- A group member's name in their class colour.
local function classColoured(name) return Window.ClassColour(name) .. plain(name) .. "|r" end

-- The heading's lines: { eyebrow, run, master }. The raid's name and its line (start, who chose
-- it) only in officer mode with a loaded raid chosen; the loot master's line always.
function Window.Heading()
  local heading = {}
  local name = ns.Sync.LootMaster()
  if name then
    local notOfficer = ns.Roles.LootMasterNotOfficer()
    heading.master = "Loot master: " .. classColoured(name)
      .. (ns.IsPlayer(name) and " (you)" or notOfficer and notOfficer == ns.Rules.Bare(name)
        and " (not an officer or Raid Lead)" or "")
  else
    heading.master = Window.NO_MASTER
  end
  local status = ns.Selection.Status()
  local raid = ns.Roles.IsOfficerMode() and status.activeBy == "chosen" and ns.Raids.Get(status.activeRaid)
  if raid then
    heading.eyebrow = raid.name
    local by = status.chosenBy
    local who = not by and "an officer or Raid Lead" or ns.IsPlayer(by) and "you" or classColoured(by)
    heading.run = date("%a %d %b %H:%M", raid.startsAt) .. " · chosen by " .. who
  end
  return heading
end

-- Lays a section out from its heading down: the heading, the notes that are on, then its body.
local function lay(section, heading)
  local hasEyebrow = heading.eyebrow ~= nil
  section.eyebrow:SetShown(hasEyebrow)
  if hasEyebrow then Kit.SetText(section.eyebrow, heading.eyebrow) end
  section.title:ClearAllPoints()
  section.title:SetPoint("TOPLEFT", section.head, "TOPLEFT", 0, -((hasEyebrow and EYEBROW or 0) + TITLE_GAP))
  section.head:SetHeight((hasEyebrow and EYEBROW or 0) + TITLE_GAP + TITLE)
  if section.master then
    section.master:SetText(heading.master)
    section.run:SetShown(heading.run ~= nil)
    section.run:SetText(heading.run or "")
  end
  local previous, gap = section.head, Kit.space.section
  -- Loot's body (ns.Loot) holds its notes, sub-tabs, list and empty state.
  for _, piece in ipairs({ section.fight, section.practice, section.body or section.empty }) do
    if piece:IsShown() then
      piece:ClearAllPoints()
      piece:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
      previous, gap = piece, NOTE_GAP
    end
  end
end

-- The header's right side, right to left: the close mark, the role pill, Practice, Boss fight. A
-- member on the loot master's council is Council (design C, #326).
local function layPills(officer, fight, practice)
  local pills = Window.pills
  local council = not officer and ns.Requests.OnCouncil()
  local role = officer and pills.officer or council and pills.council or pills.member
  for _, pill in ipairs({ pills.officer, pills.council, pills.member }) do pill:SetShown(pill == role) end
  pills.practice:SetShown(practice)
  pills.fight:SetShown(fight)
  local previous = Window.close
  for _, pill in ipairs({ role, pills.practice, pills.fight }) do
    if pill:IsShown() then
      pill:ClearAllPoints()
      pill:SetPoint("RIGHT", previous, "LEFT", -PILL_GAP, 0)
      previous = pill
    end
  end
end

-- Draws the window for the role and the moment: links, pills, the selected section and its
-- heading and notes. Does nothing while it is closed; opening it draws it.
function Window.Refresh()
  -- Take all's panel hangs on the game's loot window, whether or not this window is open.
  ns.Loot.RefreshTake()
  if not window or not window:IsShown() then return end
  local officer = ns.Roles.IsOfficerMode()
  local fight, practice = Window.InBossFight(), ns.Practice()
  local shown = Window.Sections()
  local visible = {}
  for _, key in ipairs(shown) do visible[key] = true end
  if not visible[current] then current = "loot" end

  local previous
  for _, key in ipairs(Window.ORDER) do
    local link = Window.links[key]
    link:SetShown(visible[key] == true)
    if visible[key] then
      link:ClearAllPoints()
      if previous then
        link:SetPoint("TOPLEFT", previous, "TOPRIGHT", LINK_GAP, 0)
      else
        link:SetPoint("TOPLEFT", Window.header, "TOPLEFT", BRAND_LEFT + WORDMARK_WIDTH + BRAND_GAP, 0)
      end
      previous = link
    end
    KitControls.SelectLink(link, key == current)
  end
  layPills(officer, fight, practice)

  local empty = officer and Window.EMPTY.loot or Window.EMPTY.lootMember
  local lootEmpty = Window.sections.loot.empty
  Kit.SetText(lootEmpty.title, empty[1])
  Kit.SetText(lootEmpty.sentence, empty[2])

  -- A member who isn't the loot master sees MembersLoot's part of Loot (#323), with its own Boss fight
  -- note; Loot's own part is the officers' and the loot master's.
  local loot = Window.sections.loot
  local member = ns.MembersLoot.Active()
  loot.lootBody:SetShown(not member)
  loot.memberBody:SetShown(member)
  loot.body = member and loot.memberBody or loot.lootBody
  if member then loot.empty:Hide() end

  local heading = Window.Heading()
  for key, section in pairs(Window.sections) do
    section.frame:SetShown(key == current)
    -- Group's Boss fight note is its own, among the invites' notes.
    section.fight:SetShown(fight and not (key == "loot" and member) and key ~= "group")
    section.practice:SetShown(practice)
    lay(section, section.master and heading or {})
  end
  if member then
    ns.MembersLoot.Refresh(loot)
  else
    ns.Loot.Refresh(loot)
  end
  ns.Group.Refresh(Window.sections.group)
  ns.Settings.Refresh(Window.sections.settings)
  syncEsc()
end

-- Shows a section the role sees; returns false for any other.
function Window.Select(key)
  for _, k in ipairs(Window.Sections()) do
    if k == key then
      current = key
      Window.Refresh()
      return true
    end
  end
  return false
end

function Window.Section() return current end

-- Building ---------------------------------------------------------------------------------------

local function newSection(key, withRun)
  local frame = CreateFrame("Frame", nil, window)
  frame:SetPoint("TOPLEFT", window, "TOPLEFT", 1 + PAD_SIDES, -(HEAD + 1 + PAD_TOP))
  frame:SetSize(CONTENT, HEIGHT - HEAD - 1 - PAD_TOP - PAD_SIDES)
  frame:SetClipsChildren(true)
  local section = { frame = frame }
  -- Settings' heading, notes and cards go in its page, which scrolls (Settings.Page).
  local holder, left, top = frame, 0, 0
  if key == "settings" then holder, left, top = ns.Settings.Page(section) end
  -- Group's heading, notes and lists go in its page, which scrolls too (Group.Page).
  if key == "group" then holder, left, top = ns.Group.Page(section) end
  section.head = CreateFrame("Frame", nil, holder)
  section.head:SetPoint("TOPLEFT", holder, "TOPLEFT", left, -top)
  section.head:SetSize(CONTENT, TITLE_GAP + TITLE)
  section.eyebrow = Kit.Text(section.head, "eyebrow")
  section.eyebrow:SetPoint("TOPLEFT", section.head, "TOPLEFT", 0, 0)
  section.title = Kit.Text(section.head, "sectionTitle")
  Kit.SetText(section.title, Window.NAMES[key])
  if withRun then
    -- Two 12 fg-3 lines at the heading's right, 18 apart, the last on the heading's foot.
    section.master = Kit.Text(section.head, "help")
    section.master:SetJustifyH("RIGHT")
    section.master:SetPoint("BOTTOMRIGHT", section.head, "BOTTOMRIGHT", 0, (LINE - Kit.type.help.size) / 2)
    section.run = Kit.Text(section.head, "help")
    section.run:SetJustifyH("RIGHT")
    section.run:SetPoint("BOTTOMRIGHT", section.master, "TOPRIGHT", 0, LINE - Kit.type.help.size)
  end
  -- Loot's Boss fight note says what the fight holds back there (design B).
  local fight = key == "loot" and ns.Loot.FIGHT or Window.FIGHT
  section.fight = Kit.NoteBar(holder, "warn", CONTENT, fight[2], fight[1])
  section.practice = Kit.NoteBar(holder, "warn", CONTENT, Window.PRACTICE[2], Window.PRACTICE[1],
    { "Turn off", function() ns.SetPractice(false) end })
  local empty = Window.EMPTY[key]
  if empty then section.empty = Kit.EmptyState(frame, CONTENT, EMPTY_HEIGHT, empty[1], empty[2]) end
  Window.sections[key] = section
  if key == "loot" then
    ns.Loot.Build(section)
    section.lootBody = section.body
    ns.MembersLoot.Build(section)
  end
  if key == "settings" then ns.Settings.Build(section) end
  if key == "group" then ns.Group.Build(section) end
end

local function build()
  window = CreateFrame("Frame", "BureaucracyForeverWindow", UIParent)
  Window.frame = window
  window:SetSize(WIDTH, HEIGHT)
  window:SetFrameStrata("HIGH")
  window:SetMovable(true)
  window:EnableMouse(true)
  window:SetClampedToScreen(true)
  window.box = Kit.BorderedBox(window, Kit.radius.card, "line-strong", "ink-950")

  -- The header: ink-900 inside the border, its top corners round, a line under it; dragging it
  -- moves the window.
  local header = CreateFrame("Frame", nil, window)
  Window.header = header
  header:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -1)
  header:SetSize(WIDTH - 2, HEAD - 1)
  Kit.Box(header, Kit.radius.card - 1, "ink-900")
  local square = Kit.Line(header, "ink-900", WIDTH - 2, HEAD - Kit.radius.card)
  square:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -(Kit.radius.card - 1))
  Kit.Line(window, "line", WIDTH - 2, 1):SetPoint("TOPLEFT", window, "TOPLEFT", 1, -HEAD)
  header:EnableMouse(true)
  header:RegisterForDrag("LeftButton")
  header:SetScript("OnDragStart", function() window:StartMoving() end)
  header:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    saveSpot()
  end)

  Window.wordmark = Kit.Image(header, "Wordmark.tga", WORDMARK_WIDTH, Kit.size.wordmark)
  Window.wordmark:SetTexCoord(0, 1, WORDMARK_TOP, WORDMARK_BOTTOM)
  Window.wordmark:SetPoint("LEFT", header, "LEFT", BRAND_LEFT, 0)
  for _, key in ipairs(Window.ORDER) do
    Window.links[key] = KitControls.HeaderLink(header, Window.NAMES[key], function() Window.Select(key) end)
  end

  Window.close = KitControls.Close(header, function() window:Hide() end)
  Window.close:SetPoint("RIGHT", header, "RIGHT", -RIGHT_PAD, 0)
  Window.pills.officer = Kit.RolePill(header, "Officer or Raid Lead")
  Window.pills.member = Kit.RolePill(header, "Member")
  Window.pills.council = Kit.RolePill(header, "Council")
  Window.pills.practice = Kit.StatusPill(header, "warn", "Practice")
  Window.pills.fight = Kit.StatusPill(header, "warn", "Boss fight")

  newSection("loot", true)
  newSection("group", true)
  newSection("settings", false)

  window:SetScale(Window.WindowSize() / 100)
  place()
  window:Hide()
  -- Set after the first Hide, which isn't the player closing it.
  window:SetScript("OnShow", function()
    saved().shown = true
    -- Setting the scale again is what made a blank text draw (#375); it costs nothing.
    window:SetScale(Window.WindowSize() / 100)
    Kit.Remeasure()
    Window.Refresh()
  end)
  window:SetScript("OnHide", function()
    saved().shown = false
    syncEsc()
  end)
end

-- Opens the window, or closes it: /bf and the minimap button. It is built the first time it opens.
function Window.Toggle()
  if not window then build() end
  if window:IsShown() then window:Hide() else window:Show() end
end

-- Opens the window, built if need be, on a section (Loot's by default) without closing one that is
-- open already: Take all's.
function Window.Open(key)
  if not window then build() end
  if not window:IsShown() then window:Show() end
  Window.Select(key or "loot")
end

-- Open when the last session ended, it opens again.
ns.On("ADDON_LOADED", function(name)
  if name == ns.name and read().shown then Window.Toggle() end
end)

-- The role, the loot master, the group and a boss fight change what it shows.
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED",
  "ADDON_RESTRICTION_STATE_CHANGED", "ENCOUNTER_START", "ENCOUNTER_END" }) do
  ns.On(event, function() Window.Refresh() end)
end
ns.Raids.OnLoad(function() Window.Refresh() end)
ns.Raids.OnRemove(function() Window.Refresh() end)
