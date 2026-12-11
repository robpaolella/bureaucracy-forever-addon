-- luacheck: ignore
-- BF Probe v7, the look test (/bfprobe look): a window of numbered panels, each saying what it tests.
-- It shows, in WoW Forever itself, which drawing pieces the redesigned add-on can use. Robert takes
-- screenshots; the probe logs what it can measure. A step that errors is logged with its error,
-- never raised; a call the game lacks is logged as missing. Part one: 1 fonts, 2 images, 7 window.
-- The other panels (3, 4, 5, 6, 8, 9) are in Panels.lua, added with Look.AddPanel.
local ADDON_NAME, ns = ...
ns = ns or {}
local Look = {}
ns.Look = Look

local MEDIA = "Interface\\AddOns\\BFProbe\\Media\\"
local WIDTH, HEIGHT = 720, 520
local SCALES = { 0.6, 0.8, 1.0, 1.2, 1.4 }
local SIZES = { 11, 13, 16, 24 }
local SYMBOLS = { "▾", "▸", "●", "○", "→", "←", "↑", "↓", "✓", "✕", "×", "·", "…", "–", "—", "«", "»", "•", "★", "⋯", "⏱" }
-- The site's colours (r, g, b).
local COLOURS = {
  { "sand #E4C08A", 0xE4 / 255, 0xC0 / 255, 0x8A / 255 },
  { "teal #6FC8DC", 0x6F / 255, 0xC8 / 255, 0xDC / 255 },
  { "ink #0E1219", 0x0E / 255, 0x12 / 255, 0x19 / 255 },
}
local FONTS = {
  { "Archivo regular", "Archivo-Regular.ttf" },
  { "Archivo medium", "Archivo-Medium.ttf" },
  { "Archivo semibold", "Archivo-SemiBold.ttf" },
  { "Newsreader regular", "Newsreader-Regular.ttf" },
  { "Newsreader semibold", "Newsreader-SemiBold.ttf" },
  { "Cinzel semibold", "Cinzel-SemiBold.ttf" },
  { "Archivo variable (as it is)", "Archivo-Variable.ttf" },
}

local panels = {}
local reportedMissing = {}
local window
local current

local function log(event, detail)
  if ns.log then ns.log(event, detail) end
end

local function say(text)
  if ns.say then ns.say(text) end
end

local function show(value)
  if ns.show then return ns.show(value) end
  return tostring(value)
end

-- Runs one step; an error is logged with the step's name, never raised. Returns ok and the results.
function Look.try(step, fn, ...)
  local result = { pcall(fn, ...) }
  if not result[1] then
    log("LOOK_ERROR", step .. ": " .. show(result[2]))
    return false
  end
  return true, unpack(result, 2)
end

-- Calls object:method(...) when the game has it; a call the game lacks is logged as missing.
function Look.call(step, object, method, ...)
  if type(object) ~= "table" or type(object[method]) ~= "function" then
    -- Once per step and call, so a missing call in a loop doesn't flood the log.
    local key = step .. method
    if not reportedMissing[key] then
      reportedMissing[key] = true
      log("LOOK_MISSING", step .. ": " .. method .. " is missing on this client")
    end
    return false
  end
  return Look.try(step .. " " .. method, object[method], object, ...)
end

-- Calls a game function by its global path ("Settings.OpenToCategory"); one the game lacks is
-- logged as missing once, not as an error.
function Look.callGlobal(step, path, ...)
  local value = _G
  for part in path:gmatch("[^.]+") do
    value = type(value) == "table" and value[part] or nil
  end
  if type(value) ~= "function" then
    local key = step .. path
    if not reportedMissing[key] then
      reportedMissing[key] = true
      log("LOOK_MISSING", step .. ": " .. path .. " is missing on this client")
    end
    return false
  end
  return Look.try(step .. " " .. path, value, ...)
end

function Look.AddPanel(number, name, tests, build)
  panels[#panels + 1] = { number = number, name = name, tests = tests, build = build }
  table.sort(panels, function(a, b) return a.number < b.number end)
end

local function saved()
  BFProbeDB.look = BFProbeDB.look or {}
  return BFProbeDB.look
end

local function text(parent, size, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  Look.call("text", fs, "SetFont", "Fonts\\FRIZQT__.TTF", size, "")
  Look.call("text", fs, "SetTextColor", r or 1, g or 1, b or 1)
  Look.call("text", fs, "SetJustifyH", "LEFT")
  return fs
end

Look.text, Look.MEDIA, Look.WIDTH = text, MEDIA, WIDTH

-- Panel 1: fonts -------------------------------------------------------------------------------

local function buildFonts(content)
  local y = -4
  local sample = "Bureaucracy Forever 0123 Hg"
  for _, entry in ipairs(FONTS) do
    local label, file = entry[1], entry[2]
    local heading = text(content, 12, 0.9, 0.75, 0.54)
    heading:SetPoint("TOPLEFT", 4, y)
    heading:SetText(label .. "  (" .. file .. ")")
    y = y - 16
    local loaded = {}
    for _, size in ipairs(SIZES) do
      local fs = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      local ok, result = Look.call("fonts " .. label, fs, "SetFont", MEDIA .. file, size, "")
      loaded[#loaded + 1] = size .. ":" .. (ok and show(result) or "error")
      Look.call("fonts", fs, "SetJustifyH", "LEFT")
      fs:SetPoint("TOPLEFT", 4, y)
      fs:SetText(("%s (%d px)"):format(sample, size))
      y = y - size - 4
    end
    local row = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Look.call("fonts " .. label, row, "SetFont", MEDIA .. file, 16, "")
    Look.call("fonts", row, "SetJustifyH", "LEFT")
    row:SetPoint("TOPLEFT", 4, y)
    row:SetText(table.concat(SYMBOLS, " "))
    y = y - 24
    -- Each symbol's width in this font: a missing glyph shows as 0 or the width of the
    -- game's placeholder, so the log lists them side by side with the game's own font.
    local widths, own = {}, {}
    local measure = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    for _, symbol in ipairs(SYMBOLS) do
      Look.call("fonts " .. label, measure, "SetFont", MEDIA .. file, 16, "")
      measure:SetText(symbol)
      local _, width = Look.call("fonts " .. label, measure, "GetStringWidth")
      widths[#widths + 1] = symbol .. "=" .. show(width)
      Look.call("fonts", measure, "SetFont", "Fonts\\FRIZQT__.TTF", 16, "")
      measure:SetText(symbol)
      local _, ownWidth = Look.call("fonts", measure, "GetStringWidth")
      own[#own + 1] = show(ownWidth)
    end
    measure:Hide()
    log("LOOK_FONT", ("%s; SetFont by size %s; symbol widths at 16 px: %s; game font %s"):format(label,
      table.concat(loaded, " "), table.concat(widths, " "), table.concat(own, " ")))
    y = y - 10
  end
  content:SetHeight(-y + 10)
end

-- Panel 2: images ------------------------------------------------------------------------------

local function snap(tag, texture)
  Look.call(tag, texture, "SetSnapToPixelGrid", true)
  Look.call(tag, texture, "SetTexelSnappingBias", 0)
end

local function picture(parent, file, width, height, x, y)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetSize(width, height)
  t:SetPoint("TOPLEFT", x, y)
  local ok, result = Look.call("images " .. file, t, "SetTexture", MEDIA .. file)
  local _, back = Look.call("images " .. file, t, "GetTexture")
  log("LOOK_IMAGE", ("%s; SetTexture ok %s %s; GetTexture says %s; drawn at %dx%d"):format(file, show(ok),
    show(result), show(back), width, height))
  return t
end

-- The nine pieces of the 64x64 rounded square: a corner is 16 of 64 source pixels (a quarter).
local function nineSlice(parent, width, height, x, y, r, g, b)
  local corner = 12
  local cuts = { 0, 0.25, 0.75, 1 }
  local cols = { 0, corner, width - corner, width }
  local rows = { 0, corner, height - corner, height }
  for row = 1, 3 do
    for col = 1, 3 do
      local t = parent:CreateTexture(nil, "ARTWORK")
      Look.call("nine", t, "SetTexture", MEDIA .. "RoundedSquare.tga")
      Look.call("nine", t, "SetTexCoord", cuts[col], cuts[col + 1], cuts[row], cuts[row + 1])
      Look.call("nine", t, "SetVertexColor", r, g, b, 1)
      snap("nine", t)
      t:SetSize(cols[col + 1] - cols[col], rows[row + 1] - rows[row])
      t:SetPoint("TOPLEFT", x + cols[col], y - rows[row])
    end
  end
end

local function buildImages(content)
  local y = -4
  local h = text(content, 12, 0.9, 0.75, 0.54)
  h:SetPoint("TOPLEFT", 4, y)
  h:SetText("Wordmark (256x64 TGA) and mark (128x128 TGA) from the site")
  y = y - 18
  picture(content, "Wordmark.tga", 256, 64, 4, y)
  picture(content, "Mark.tga", 64, 64, 280, y)
  picture(content, "Mark.tga", 32, 32, 360, y)
  y = y - 76

  h = text(content, 12, 0.9, 0.75, 0.54)
  h:SetPoint("TOPLEFT", 4, y)
  h:SetText("One white rounded square cut into 9 pieces, stretched to several sizes, tinted sand, teal, ink")
  y = y - 18
  local back = content:CreateTexture(nil, "BACKGROUND")
  back:SetPoint("TOPLEFT", 0, y + 4)
  back:SetSize(WIDTH - 60, 3 * 84 + 4)
  Look.call("nine", back, "SetColorTexture", 0.4, 0.4, 0.4, 1)
  local boxes = { { 24, 24 }, { 48, 32 }, { 96, 48 }, { 160, 64 } }
  for _, colour in ipairs(COLOURS) do
    local x = 8
    for _, box in ipairs(boxes) do
      nineSlice(content, box[1], box[2], x, y, colour[2], colour[3], colour[4])
      x = x + box[1] + 14
    end
    local label = text(content, 11)
    label:SetPoint("TOPLEFT", x + 6, y - 4)
    label:SetText(colour[1])
    y = y - 84
  end
  log("LOOK_NINE", "rounded square cut into 9 pieces at 24x24, 48x32, 96x48, 160x64, in 3 colours")

  h = text(content, 12, 0.9, 0.75, 0.54)
  h:SetPoint("TOPLEFT", 4, y)
  h:SetText("1 px lines (SetColorTexture) at scale 0.6, 1.0 and 1.4, pixel snapping on")
  y = y - 18
  local x = 8
  local measured = {}
  for _, scale in ipairs({ 0.6, 1.0, 1.4 }) do
    local box = CreateFrame("Frame", nil, content)
    box:SetSize(120, 60)
    Look.call("lines", box, "SetScale", scale)
    -- A frame's offsets are in its own scale, so divide to keep the boxes apart on screen.
    box:SetPoint("TOPLEFT", content, "TOPLEFT", x / scale, y / scale)
    local fill = box:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    Look.call("lines", fill, "SetColorTexture", 0.4, 0.4, 0.4, 1)
    local function line(w, hh, px, py)
      local l = box:CreateTexture(nil, "ARTWORK")
      Look.call("lines", l, "SetColorTexture", 1, 1, 1, 1)
      snap("lines", l)
      l:SetSize(w, hh)
      l:SetPoint("TOPLEFT", px, py)
      return l
    end
    local across = line(100, 1, 10, -10)
    line(1, 40, 10, -10)
    line(100, 1, 10, -50)
    line(1, 40, 110, -10)
    line(100, 1, 10, -20)
    line(100, 1, 10, -22)
    local _, effective = Look.call("lines", box, "GetEffectiveScale")
    local _, high = Look.call("lines", across, "GetHeight")
    local label = text(content, 11)
    label:SetPoint("TOPLEFT", x, y - 66)
    label:SetText("scale " .. scale)
    measured[#measured + 1] = ("scale %s: effective scale %s, a 1-unit line is %s screen pixels"):format(scale,
      show(effective), show(type(effective) == "number" and type(high) == "number" and high * effective or nil))
    x = x + 150
  end
  local _, width, screenHeight = Look.callGlobal("lines", "GetPhysicalScreenSize")
  log("LOOK_LINES", table.concat(measured, "; ") .. "; UIParent scale " ..
    show(UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or nil) .. "; screen " ..
    show(width) .. "x" .. show(screenHeight))
  y = y - 80
  content:SetHeight(-y + 10)
end

-- Panel 7: the window ----------------------------------------------------------------------------

local function describePosition()
  local s = saved()
  if not s.point then return "position not moved yet (centre)" end
  return ("position kept: %s %s %.0f, %.0f"):format(s.point, s.relative or "", s.x or 0, s.y or 0)
end

local function setScale(frame, scale)
  Look.call("window", frame, "SetScale", scale)
  saved().scale = scale
  local _, got = Look.call("window", frame, "GetScale")
  local _, effective = Look.call("window", frame, "GetEffectiveScale")
  log("LOOK_WINDOW", ("scale set to %s; GetScale %s; effective %s"):format(scale, show(got), show(effective)))
end

local function buildWindowPanel(content)
  local lines = {
    "Scale: click a number; the whole window grows or shrinks.",
    "Move: drag the title bar (or any empty part of the window). The spot is saved.",
    "Close: press Esc; the window should close.",
    "Reload: type /reload, then /bfprobe look 7; the window should open where you left it, at your scale.",
  }
  local y = -4
  for _, line in ipairs(lines) do
    local fs = text(content, 13)
    fs:SetPoint("TOPLEFT", 4, y)
    fs:SetText(line)
    y = y - 22
  end
  local status = text(content, 13, 0.9, 0.75, 0.54)
  status:SetPoint("TOPLEFT", 4, y - 8)
  content.status = status
  local x = 4
  for _, scale in ipairs(SCALES) do
    local b = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    b:SetSize(60, 24)
    b:SetText(tostring(scale))
    b:SetPoint("TOPLEFT", x, y - 40)
    b:SetScript("OnClick", function()
      setScale(window, scale)
      status:SetText(("scale %s; %s"):format(scale, describePosition()))
    end)
    x = x + 68
  end
  status:SetText(("scale %s; %s"):format(saved().scale or 1, describePosition()))
  content.refresh = function()
    status:SetText(("scale %s; %s"):format(saved().scale or 1, describePosition()))
  end
  log("LOOK_WINDOW", ("panel built; saved scale %s; %s"):format(show(saved().scale), describePosition()))
  content:SetHeight(200)
end

-- The window -------------------------------------------------------------------------------------

local function showPanel(number)
  for _, panel in ipairs(panels) do
    if panel.content then
      if panel.number == number then
        panel.holder:Show()
        window.scroll:SetScrollChild(panel.holder)
        window.heading:SetText(("Panel %d: %s"):format(panel.number, panel.name))
        window.tests:SetText("Testing: " .. panel.tests)
        if panel.content.refresh then panel.content.refresh() end
      else
        panel.holder:Hide()
      end
    end
  end
  current = number
  if window.scroll.SetVerticalScroll then window.scroll:SetVerticalScroll(0) end
end

local function buildPanel(panel)
  panel.holder = CreateFrame("Frame", nil, window.scroll)
  panel.holder:SetSize(WIDTH - 60, 100)
  panel.content = panel.holder
  local ok = Look.try("panel " .. panel.number, panel.build, panel.holder)
  log("LOOK_PANEL", ("panel %d (%s) %s"):format(panel.number, panel.name, ok and "built" or "failed"))
  panel.holder:Hide()
end

local function restorePosition(frame)
  local s = saved()
  frame:ClearAllPoints()
  if s.point then
    frame:SetPoint(s.point, UIParent, s.relative or s.point, s.x or 0, s.y or 0)
  else
    frame:SetPoint("CENTER")
  end
end

local function buildWindow()
  local frame = CreateFrame("Frame", "BFProbeLookWindow", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetFrameStrata("DIALOG")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relative, x, y = self:GetPoint()
    local s = saved()
    s.point, s.relative, s.x, s.y = point, relative, x, y
    log("LOOK_WINDOW", "moved; " .. describePosition())
  end)
  tinsert(UISpecialFrames, "BFProbeLookWindow")
  frame:SetScript("OnHide", function() log("LOOK_WINDOW", "closed") end)

  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetColorTexture(0.05, 0.06, 0.09, 0.95)

  local title = text(frame, 14, 0.9, 0.75, 0.54)
  title:SetPoint("TOPLEFT", 12, -10)
  title:SetText("BF Probe v7: look test")

  -- One button per panel, numbered as in Robert's steps.
  local x = 12
  frame.buttons = {}
  for _, panel in ipairs(panels) do
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    local w = math.floor((WIDTH - 24) / #panels) - 2
    b:SetSize(w, 22)
    b:SetText(("%d %s"):format(panel.number, panel.name))
    b:SetPoint("TOPLEFT", x, -30)
    b:SetScript("OnClick", function() showPanel(panel.number) end)
    x = x + w + 2
  end

  frame.heading = text(frame, 14)
  frame.heading:SetPoint("TOPLEFT", 12, -62)
  frame.tests = text(frame, 12, 0.75, 0.75, 0.75)
  frame.tests:SetPoint("TOPLEFT", 12, -82)
  frame.tests:SetWidth(WIDTH - 24)

  local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
  if not ok then scroll = CreateFrame("ScrollFrame", nil, frame) end
  scroll:SetPoint("TOPLEFT", 12, -112)
  scroll:SetPoint("BOTTOMRIGHT", -34, 44)
  frame.scroll = scroll

  local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  close:SetSize(80, 24)
  close:SetText("Close")
  close:SetPoint("BOTTOMRIGHT", -12, 12)
  close:SetScript("OnClick", function() frame:Hide() end)
  return frame
end

-- /bfprobe look [panel number]
function Look.Open(rest)
  local first = not window
  if first then
    window = buildWindow()
    for _, panel in ipairs(panels) do buildPanel(panel) end
    local s = saved()
    if s.scale then Look.call("window", window, "SetScale", s.scale) end
    restorePosition(window)
  end
  local wanted = tonumber((rest or ""):match("%d+"))
  local found
  for _, panel in ipairs(panels) do
    if panel.number == wanted then found = true end
  end
  if wanted and not found then
    say(("no panel %d yet; panels: %s"):format(wanted, Look.List()))
  end
  window:Show()
  showPanel(found and wanted or current or panels[1].number)
  log("LOOK_OPEN", ("opened on panel %s; scale %s; %s"):format(show(current), show(saved().scale or 1),
    describePosition()))
  say("look test open. Panels: " .. Look.List() .. ". Esc closes it.")
end

function Look.List()
  local names = {}
  for _, panel in ipairs(panels) do names[#names + 1] = ("%d %s"):format(panel.number, panel.name) end
  return table.concat(names, ", ")
end

Look.AddPanel(1, "Fonts", "which of the site's fonts the game can draw, at 11, 13, 16 and 24 px, and which symbols each has",
  buildFonts)
Look.AddPanel(2, "Images", "the site's images as TGA, a rounded square cut in 9 pieces and tinted, and 1 px lines at three scales",
  buildImages)
Look.AddPanel(7, "Window", "scaling the whole window, moving it, closing it with Esc, and keeping its place after /reload",
  buildWindowPanel)
