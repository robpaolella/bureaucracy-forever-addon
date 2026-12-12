-- KitSample: the toolkit sample page, opened and closed by /bf toolkit (#226), for Robert's check
-- in the game (#227) against design A's kit-controls, kit-data and kit-overlays screenshots
-- (design/212-addon-look). The sheet is the design's: a bordered ink frame with the wordmark, its
-- title and ×. Added for the game, where there are no design controls: the three pages' links
-- and the window sizes 60%, 100% and 140%, which scale the whole sheet. Each page shows what its
-- part added with Kit.AddPage, drawn the first time it's shown, and a line saying it's empty
-- until then. The old screens' removal deletes this file (#249).
local _, ns = ...

local Kit = ns.Kit

local KitSample = {}
ns.KitSample = KitSample

local WIDTH, HEIGHT, HEAD = 1300, 820, 44
local SCALES = { 0.6, 1.0, 1.4 }
local TITLE = "Toolkit sample page (/bf toolkit, until the old screens go)"
local NAMES = { ["kit-controls"] = "Controls", ["kit-data"] = "Data", ["kit-overlays"] = "Overlays" }
local EMPTY = "Nothing is on this page yet: its pieces come in a later update."
local LINK_WIDTH, SCALE_WIDTH = 96, 52

KitSample.pages = {}      -- page key -> its frame
KitSample.links = {}      -- page key -> its link in the header
KitSample.scaleLinks = {} -- scale -> its link in the header

local sheet

-- A link in the header: its words in the header links' type, the selected one with a 2-unit sand
-- line under it.
local function newLink(parent, words, width, onClick)
  local link = CreateFrame("Button", nil, parent)
  link:SetSize(width, HEAD - 1)
  link.text = Kit.Text(link, "headerLink")
  link.text:SetPoint("CENTER", link, "CENTER", 0, 0)
  Kit.SetText(link.text, words)
  link.underline = Kit.Line(link, "sand", width - 24, 2, "ARTWORK")
  link.underline:SetPoint("BOTTOM", link, "BOTTOM", 0, 0)
  link.underline:Hide()
  link:SetScript("OnClick", onClick)
  link:SetScript("OnEnter", function(self) self.text:SetTextColor(Kit.Color("fg")) end)
  link:SetScript("OnLeave", function(self)
    if not self.selected then self.text:SetTextColor(Kit.Color("fg-2")) end
  end)
  return link
end

local function mark(link, on)
  link.selected = on
  Kit.SetType(link.text, on and "headerLinkSelected" or "headerLink")
  link.underline:SetShown(on)
end

local function build()
  sheet = CreateFrame("Frame", "BureaucracyForeverToolkit", UIParent)
  sheet:SetSize(WIDTH, HEIGHT)
  sheet:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  sheet:SetFrameStrata("HIGH")
  sheet:SetMovable(true)
  sheet:EnableMouse(true)
  sheet:RegisterForDrag("LeftButton")
  sheet:SetScript("OnDragStart", sheet.StartMoving)
  sheet:SetScript("OnDragStop", sheet.StopMovingOrSizing)
  table.insert(UISpecialFrames, "BureaucracyForeverToolkit")

  sheet.box = Kit.BorderedBox(sheet, Kit.radius.card, "line-strong", "ink-950")

  -- The header: ink-900 inside the border, its top corners round, and a line under it.
  local head = CreateFrame("Frame", nil, sheet)
  head:SetPoint("TOPLEFT", sheet, "TOPLEFT", 1, -1)
  head:SetSize(WIDTH - 2, HEAD - 1)
  Kit.Box(head, Kit.radius.card - 1, "ink-900")
  local square = Kit.Line(head, "ink-900", WIDTH - 2, HEAD - Kit.radius.card)
  square:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -(Kit.radius.card - 1))
  local line = Kit.Line(sheet, "line", WIDTH - 2, 1)
  line:SetPoint("TOPLEFT", sheet, "TOPLEFT", 1, -HEAD)

  local wordmark = Kit.Image(head, "Wordmark.tga", Kit.size.wordmark * 4, Kit.size.wordmark)
  wordmark:SetPoint("LEFT", head, "LEFT", 16, 0)
  local title = Kit.Text(head, "headerLink")
  title:SetPoint("LEFT", head, "LEFT", 16 + Kit.size.wordmark * 4 + 14, 0)
  Kit.SetText(title, TITLE)
  sheet.title = title

  for i, key in ipairs(Kit.pageKeys) do
    local words = Kit.PageTitle(key) or NAMES[key]
    local link = newLink(head, words, LINK_WIDTH, function() KitSample.Show(key) end)
    link:SetPoint("TOPLEFT", head, "TOPLEFT", 600 + (i - 1) * LINK_WIDTH, 0)
    KitSample.links[key] = link
  end

  local close = CreateFrame("Button", nil, head)
  close:SetSize(Kit.size.close, Kit.size.close)
  close:SetPoint("RIGHT", head, "RIGHT", -16, 0)
  close.text = Kit.Text(close, "close")
  close.text:SetPoint("CENTER", close, "CENTER", 0, 0)
  Kit.SetText(close.text, "×")
  close:SetScript("OnClick", function() sheet:Hide() end)
  sheet.close = close

  for i, scale in ipairs(SCALES) do
    local link = newLink(head, math.floor(scale * 100 + 0.5) .. "%", SCALE_WIDTH,
      function() KitSample.SetScale(scale) end)
    link:SetPoint("TOPRIGHT", head, "TOPRIGHT", -(16 + Kit.size.close + 16 + (#SCALES - i) * SCALE_WIDTH), 0)
    KitSample.scaleLinks[scale] = link
  end

  -- The pages, inside the window padding; one shows at a time.
  local body = CreateFrame("Frame", nil, sheet)
  body:SetPoint("TOPLEFT", sheet, "TOPLEFT", 1 + Kit.space.padSides, -(HEAD + Kit.space.padTop))
  body:SetSize(WIDTH - 2 - 2 * Kit.space.padSides, HEIGHT - HEAD - 1 - 2 * Kit.space.padTop)
  body:SetClipsChildren(true)
  for _, key in ipairs(Kit.pageKeys) do
    local page = CreateFrame("Frame", nil, body)
    page:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    page:SetSize(body:GetWidth(), body:GetHeight())
    page:Hide()
    KitSample.pages[key] = page
  end
  KitSample.SetScale(1.0)
end

-- Shows a page: drawn by its part the first time, or the empty line until its part adds it.
function KitSample.Show(key)
  for k, page in pairs(KitSample.pages) do
    page:SetShown(k == key)
    mark(KitSample.links[k], k == key)
  end
  local page = KitSample.pages[key]
  Kit.Remeasure()
  if not Kit.DrawPage(key, page) and not page.empty then
    page.empty = Kit.Text(page, "body")
    page.empty:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    Kit.SetText(page.empty, EMPTY)
  end
  KitSample.current = key
end

-- Scales the whole sheet, as the Window size setting will scale the window.
function KitSample.SetScale(scale)
  sheet:SetScale(scale)
  for s, link in pairs(KitSample.scaleLinks) do mark(link, s == scale) end
end

-- Opens the sample page on its first page, or closes it.
function KitSample.Toggle()
  if not sheet then
    build()
    sheet:Hide()
  end
  if sheet:IsShown() then
    sheet:Hide()
  else
    sheet:Show()
    KitSample.Show(KitSample.current or Kit.pageKeys[1])
  end
end

function KitSample.Frame() return sheet end
