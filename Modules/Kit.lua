-- Kit: the shared toolkit's values and drawing helpers (#226), every new screen's foundation. The
-- values are design A's style rules (design/212-addon-look/DESIGN.md: Colours, Type, Shapes, lines
-- and images, Spacing and sizes), held here once; spec/modules/kit_spec.lua fails when they differ.
-- The helpers draw text in the site's fonts, rounded and bordered boxes, 1-unit lines and the
-- add-on's images. The toolkit's pieces (#272, #273, #274) are built from these alone.
-- Assumptions, from BF Probe v7 part one and not yet seen in this form in the game (#227 checks):
-- a font file used once by a hidden text at load is loaded for the session; a corner cut from
-- RoundedSquare.tga's 12-unit curve draws a round corner at any size from 2 to 12.
local _, ns = ...

local Kit = {}
ns.Kit = Kit

Kit.MEDIA = "Interface\\AddOns\\BureaucracyForever\\Media\\"

-- Colours ------------------------------------------------------------------------------------

-- The site's colour tokens (DESIGN.md, Colours; ok, warn and stop from the site's app/tokens.css).
local HEX = {
  ["ink-950"] = "06080B", ["ink-900"] = "0A0D12", ["ink-850"] = "0E1219", ["ink-800"] = "141922",
  ["ink-700"] = "1B222E",
  line = "232B38", ["line-strong"] = "323C4C", ["line-faint"] = "141922",
  fg = "E8EDF7", ["fg-2"] = "A3AFC2", ["fg-3"] = "6F7C90", ["fg-muted"] = "8D97A8",
  sand = "E4C08A", ["sand-dim"] = "8A7350", ["sand-wash"] = "241E14", ["sand-hover"] = "EDD0A5",
  teal = "6FC8DC", ["teal-dim"] = "2A6B7C", ["teal-wash"] = "0E2830", ["teal-line"] = "1B4450",
  ["teal-text"] = "A8DCE8",
  ok = "79D0A0", ["ok-wash"] = "12251C", ["ok-line"] = "2E5C44",
  warn = "E9B872", ["warn-wash"] = "241E14", ["warn-line"] = "6B5530",
  stop = "E08A8A", ["stop-wash"] = "241416", ["stop-line"] = "5A3434",
}

-- Kit.color[name] = { r, g, b, hex = "#RRGGBB" }, r, g and b from 0 to 1.
Kit.color = {}
for name, code in pairs(HEX) do
  local function part(from) return tonumber(code:sub(from, from + 1), 16) / 255 end
  Kit.color[name] = { part(1), part(3), part(5), hex = "#" .. code }
end

-- A colour's r, g and b. An unknown name is an error, so a mistyped token never draws white.
function Kit.Color(name)
  local colour = Kit.color[name]
  if not colour then error("Kit: no colour " .. tostring(name), 2) end
  return colour[1], colour[2], colour[3]
end

-- Type ---------------------------------------------------------------------------------------

-- The six font files in Media/Fonts (BF Probe v7's static files; the variable Archivo draws as
-- semibold, so it isn't shipped).
Kit.fonts = {
  "Archivo-Regular", "Archivo-Medium", "Archivo-SemiBold", "Newsreader-Regular", "Newsreader-SemiBold",
  "Cinzel-SemiBold",
}

-- The type scale (DESIGN.md, Type and Components): each step's file, size and colour; upper is
-- set in capitals. A step with no colour (buttons, pills) takes its piece's colour.
Kit.type = {
  sectionTitle = { file = "Newsreader-Regular", size = 24, color = "fg" },
  noticeTitle = { file = "Newsreader-Regular", size = 20, color = "fg" },
  cardTitle = { file = "Newsreader-SemiBold", size = 16, color = "fg" },
  eyebrow = { file = "Cinzel-SemiBold", size = 10, color = "sand", upper = true },
  headerLink = { file = "Archivo-Medium", size = 14, color = "fg-2" },
  headerLinkSelected = { file = "Archivo-Medium", size = 14, color = "fg" },
  body = { file = "Archivo-Regular", size = 13, color = "fg-2" },
  strong = { file = "Archivo-Medium", size = 13, color = "fg" },
  button = { file = "Archivo-SemiBold", size = 13 },
  buttonSmall = { file = "Archivo-SemiBold", size = 12 },
  help = { file = "Archivo-Regular", size = 12, color = "fg-3" },
  label = { file = "Archivo-SemiBold", size = 11, color = "fg-3", upper = true },
  fieldLabel = { file = "Archivo-SemiBold", size = 11, color = "fg-2", upper = true },
  pill = { file = "Archivo-SemiBold", size = 11 },
  emptyTitle = { file = "Archivo-SemiBold", size = 15, color = "fg" },
  close = { file = "Archivo-Regular", size = 20, color = "fg-2" },
}

local function fontPath(file) return Kit.MEDIA .. "Fonts\\" .. file .. ".ttf" end

-- A font that never loads is drawn with another (#375): WoW Forever drew nothing in Archivo Medium
-- and SemiBold and Newsreader SemiBold (their files carry their family's one name, so the game
-- keeps only the first of each), and text with no font is invisible. Kit.FontFile gives the
-- stand-in once checkFonts has found a file stuck: the sibling weight that did load, else the game's own.
local SIBLING = {
  ["Archivo-Medium"] = "Archivo-Regular", ["Archivo-SemiBold"] = "Archivo-Regular",
  ["Newsreader-SemiBold"] = "Newsreader-Regular",
}
local standIn = {}

function Kit.FontFile(file)
  local use = standIn[file]
  if use == false then return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF" end
  return fontPath(use or file)
end

local function step(name)
  local s = Kit.type[name]
  if not s then error("Kit: no type step " .. tostring(name), 3) end
  return s
end

-- Sets a text's type step: its font file, size and colour (colour names a Kit.color, for a step
-- with none or to override it).
function Kit.SetType(text, name, colour)
  local s = step(name)
  Kit.texts[text] = true
  if text:SetFont(Kit.FontFile(s.file), s.size, "") == false then Kit.unloaded[text] = true end
  text:SetTextColor(Kit.Color(colour or s.color or "fg"))
  text.kitStep = name
  Kit.SetSpacing(text)
end

-- Design A's line pitch (the prototype's .body and .input.area): 1.5 × the type size, 1.4 in the
-- paste box. SetSpacing adds to the font's own line height, taken as 1.2 × the size (not measured
-- in the game), so wrapped lines sit design A's distance apart.
Kit.LINE_PITCH, Kit.AREA_PITCH, Kit.NATURAL_LINE = 1.5, 1.4, 1.2

function Kit.SetSpacing(text, pitch)
  local _, size = text:GetFont()
  text:SetSpacing(math.max((pitch or Kit.LINE_PITCH) - Kit.NATURAL_LINE, 0) * size)
end

-- Texts whose SetFont returned false (the font's first use in a session): the game may leave such
-- a text with no font, measuring 0 wide, so each is given its font again once the fonts have loaded.
Kit.unloaded = {}

-- Every text given a type step, for Kit.Redraw. Weak: a text goes with its frame.
Kit.texts = setmetatable({}, { __mode = "k" })

-- Gives every text its font and words again, and hides and shows a shown one. WoW Forever kept a
-- text drawn blank (the selected Drops sub-tab's label) until the window's scale changed, after
-- fonts had switched underneath it (#375): this is the same nudge, made once the fonts are settled.
function Kit.Redraw()
  local current = {}
  for _, file in ipairs(Kit.fonts) do current[fontPath(file)] = Kit.FontFile(file) end
  for text in pairs(Kit.texts) do
    local file, size, flags
    if text.GetFont then file, size, flags = text:GetFont() end
    local typed = Kit.type[text.kitStep]
    if not file and typed then file, size = Kit.FontFile(typed.file), typed.size end
    if file then
      text:SetFont(current[file] or file, size, flags or "")
      text:SetText(text:GetText() or "")
      if text:IsShown() then
        text:Hide()
        text:Show()
      end
    end
  end
  Kit.redrawDue = false
end

-- A new text in a type step.
function Kit.Text(parent, name, colour, layer)
  local text = parent:CreateFontString(nil, layer or "OVERLAY")
  Kit.SetType(text, name, colour)
  text:SetJustifyH("LEFT")
  return text
end

-- Sets a text's words, in capitals for an upper-case step.
function Kit.SetText(text, words)
  local s = text.kitStep and Kit.type[text.kitStep]
  text:SetText(s and s.upper and words:upper() or words)
end

-- The fonts load the first time each is used in a session: until then SetFont returns false and a
-- width measured is the fallback font's (part one). So each file is used once at load by a hidden
-- text, and text is measured only in Kit.AfterFonts, once SetFont says every file has loaded. It is
-- asked every 0.1 seconds, then, past 2 seconds (logged once), every second until they have.
local fontsReady, measures = false, {}
local warm = CreateFrame("Frame")
warm:Hide()
local warmTexts = {}
for _, file in ipairs(Kit.fonts) do
  local text = warm:CreateFontString(nil, "OVERLAY")
  text:SetFont(Kit.FontFile(file), 12, "")
  text:SetText(file)
  warmTexts[file] = text
end

-- Runs the measures from the first not done on, in the order they were made: a later one reads the
-- sizes an earlier one set, so one that has to be redone redoes those after it. A measure that
-- finds a text of 0 width (not measurable yet) returns false and is tried again, every 0.1 seconds,
-- then every second.
local retrying, firstUndone
local function measure(from, tries)
  local undone
  for i = from, #measures do
    local m = measures[i]
    m.done = m.fn() ~= false
    if not m.done and not undone then undone = i end
  end
  if not undone and not firstUndone() then measures = {} end
  if undone and not retrying then
    retrying = true
    C_Timer.After(tries < 20 and 0.1 or 1, function()
      retrying = false
      measure(undone, tries + 1)
    end)
  end
end

function firstUndone()
  for i, m in ipairs(measures) do
    if not m.done then return i end
  end
end

-- Measures again what could not be measured yet: called when a page is shown.
function Kit.Remeasure()
  if Kit.redrawDue and fontsReady then Kit.Redraw() end
  local from = fontsReady and firstUndone()
  if from then measure(from, 0) end
end

-- The width of a text, rounded up; nil while a text with words measures 0, which isn't a width yet.
function Kit.Width(text)
  local width = text:GetStringWidth()
  if width <= 0 and (text:GetText() or "") ~= "" then return nil end
  return math.ceil(width)
end

local function checkFonts(tries)
  local missing = {}
  for _, file in ipairs(Kit.fonts) do
    if not warmTexts[file]:SetFont(fontPath(file), 12, "") then missing[#missing + 1] = file end
  end
  if #missing > 0 and tries < 20 then
    C_Timer.After(0.1, function() checkFonts(tries + 1) end)
    return
  end
  if #missing > 0 then
    -- Past 2 seconds: draw each stuck font in its sibling, or the game's own if that is stuck too.
    ns.Log("These fonts hadn't loaded after 2 seconds: " .. table.concat(missing, ", ")
      .. ". The window uses another font for them.")
    local stuck = {}
    for _, file in ipairs(missing) do stuck[file] = true end
    for _, file in ipairs(missing) do
      local sibling = SIBLING[file]
      standIn[file] = sibling and not stuck[sibling] and sibling or false
    end
  end
  fontsReady = true
  for text in pairs(Kit.unloaded) do
    Kit.unloaded[text] = nil
    local s = Kit.type[text.kitStep]
    if s then
      text:SetFont(Kit.FontFile(s.file), s.size, "")
      text:SetText(text:GetText() or "")
    end
  end
  measure(1, 0)
  -- What was made before the fonts settled is drawn again now, and again when the window next shows.
  Kit.Redraw()
  Kit.redrawDue = true
end
C_Timer.After(0, function() checkFonts(0) end)

function Kit.FontsReady() return fontsReady end

-- Runs fn once the fonts have loaded: now, if they have. Measure text (widths, cuts) only in here,
-- with Kit.Width; fn returns false when a text isn't measurable yet and is run again.
function Kit.AfterFonts(fn)
  measures[#measures + 1] = { fn = fn }
  if fontsReady then measure(#measures, 0) end
end

-- Spacing, sizes and radii -------------------------------------------------------------------

-- DESIGN.md, Spacing and sizes, in game units at window size 100%.
Kit.space = {
  padTop = 20, padSides = 24,               -- window padding (content)
  group = 4, controls = 8, cards = 12, card = 16, section = 16, -- gaps
}

Kit.size = {
  window = { width = 880, height = 580 },
  scales = { 0.6, 0.8, 1.0, 1.2, 1.4 },
  header = 52, wordmark = 30,
  button = { height = 28, sides = 14 }, buttonSmall = { height = 24, sides = 10 },
  field = { height = 28, sides = 10 }, pasteBox = 56,
  table = { header = 24, row = 32, sides = 10 },
  menuItem = 28,
  toggle = { width = 36, height = 20, knob = 14 },
  checkbox = 16,
  pill = { height = 18, sides = 8, dot = 6 },
  segment = { height = 28, sides = 10, gap = 4 },
  scrollBar = { width = 4, inset = 4 },
  minimap = { button = 32, logo = 30 },
  close = 28,
  notice = 420, popup = 300,
}

-- Corner radii; "full" is half the box's shorter side (pills, toggles, dots).
Kit.radius = { tag = 2, control = 4, card = 8, full = "full" }

-- Images ------------------------------------------------------------------------------------

-- The add-on's images in Media/ (32-bit TGA with alpha, power-of-two sizes).
Kit.images = {
  "Wordmark.tga", "Mark.tga", "Logo.tga", "RoundedSquare.tga", "Circle.tga", "Icons\\Tick.tga",
  "Icons\\Caret.tga",
}

local function snap(texture)
  texture:SetSnapToPixelGrid(true)
  texture:SetTexelSnappingBias(0)
end

-- One of the images, file as in Kit.images, sized and, when colour is given, tinted (the white
-- shapes take their text's colour).
function Kit.Image(parent, file, width, height, colour, layer)
  local texture = parent:CreateTexture(nil, layer or "ARTWORK")
  texture:SetTexture(Kit.MEDIA .. file)
  texture:SetSize(width, height)
  if colour then texture:SetVertexColor(Kit.Color(colour)) end
  return texture
end

-- A square-cornered line or fill (rows, the header's line, the selected link's underline):
-- width and height in units, 1 for a hairline.
function Kit.Line(parent, colour, width, height, layer)
  local texture = parent:CreateTexture(nil, layer or "BORDER")
  texture:SetColorTexture(Kit.Color(colour))
  texture:SetSize(width, height)
  snap(texture)
  return texture
end

-- Boxes -------------------------------------------------------------------------------------

-- RoundedSquare.tga is 64 units with a corner radius of 12: its 9 pieces are cut at the curve, so a
-- corner drawn at r units has a radius of r.
local CUTS = { 0, 12 / 64, 52 / 64, 1 }

-- Places a box's 9 pieces in its frame, inset by box.inset on every side. A piece that would be 0
-- wide or high is hidden, never sized 0: the game draws a 0-sized texture at its image's own size
-- (part one).
local function layoutBox(box)
  local inset = box.inset
  local w, h = math.max(box.frame:GetWidth() - 2 * inset, 0), math.max(box.frame:GetHeight() - 2 * inset, 0)
  local r = box.radius == "full" and math.min(w, h) / 2 or math.min(box.radius, w / 2, h / 2)
  local cols, rows = { 0, r, w - r, w }, { 0, r, h - r, h }
  for row = 1, 3 do
    for col = 1, 3 do
      local piece = box.pieces[(row - 1) * 3 + col]
      local pw, ph = cols[col + 1] - cols[col], rows[row + 1] - rows[row]
      if pw <= 0 or ph <= 0 then
        piece:Hide()
      else
        piece:ClearAllPoints()
        piece:SetSize(pw, ph)
        piece:SetPoint("TOPLEFT", box.frame, "TOPLEFT", inset + cols[col], -(inset + rows[row]))
        piece:Show()
      end
    end
  end
end

-- Tints a rounded box (a bordered box's line or fill too).
function Kit.Tint(box, colour, alpha)
  local r, g, b = Kit.Color(colour)
  for _, piece in ipairs(box.pieces) do piece:SetVertexColor(r, g, b, alpha or 1) end
end

local function newBox(frame, radius, colour, inset, layer, sublevel)
  local box = { frame = frame, radius = radius, inset = inset, pieces = {} }
  for row = 1, 3 do
    for col = 1, 3 do
      local piece = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
      piece:SetTexture(Kit.MEDIA .. "RoundedSquare.tga")
      piece:SetTexCoord(CUTS[col], CUTS[col + 1], CUTS[row], CUTS[row + 1])
      snap(piece)
      box.pieces[#box.pieces + 1] = piece
    end
  end
  Kit.Tint(box, colour)
  frame:HookScript("OnSizeChanged", function() layoutBox(box) end)
  layoutBox(box)
  return box
end

-- A rounded box filling a frame: 9 tinted pieces of RoundedSquare.tga drawn in the frame itself
-- (layer BACKGROUND unless given), so the frame's own text and children draw over it; laid out
-- again whenever the frame's size changes. radius is a number or "full"; colour a Kit.color name.
function Kit.Box(frame, radius, colour, layer, sublevel)
  return newBox(frame, radius, colour, 0, layer, sublevel)
end

-- A bordered box filling a frame: a rounded box in the line's colour, and over it the fill's,
-- inset 1 unit with its radius 1 less so the curves stay even. Returns { line, fill }, each a box
-- to tint. There is no line-only box: a piece with no fill of its own uses the colour of the
-- ground behind it.
function Kit.BorderedBox(frame, radius, line, fill, layer)
  local inner = radius == "full" and "full" or math.max(radius - 1, 0)
  return { line = newBox(frame, radius, line, 0, layer, 0), fill = newBox(frame, inner, fill, 1, layer, 1) }
end
