-- KitControls: the toolkit's controls (#272), from design A's Components
-- (design/212-addon-look/DESIGN.md): buttons, the close mark, toggles, checkboxes, text fields, the
-- segmented control and the header's section links, each built from Kit's values and helpers
-- alone. Every piece keeps its state (piece.state) and what it draws in it (piece.look: fill, line
-- and text colours), and redraws on the mouse unless KitControls.Pin holds it in one state.
-- A disabled button gets OnEnter and OnLeave for its tooltip only through SetMotionScriptsWhileDisabled
-- (the game's default is no hover scripts while disabled, #379; not yet seen on WoW Forever). Assumed,
-- not yet seen in the game (#227 checks): a to-copy field's selected text shows while it hasn't the
-- keyboard.
local _, ns = ...

local Kit = ns.Kit

local KitControls = {}
ns.KitControls = KitControls

-- Each look's colours: fill and line name Kit.color; no fill shows the ground behind the piece (it
-- defaults to the window's), no line is the fill's colour.
KitControls.buttons = {
  primary = { normal = { fill = "sand", text = "ink-950" },
    hover = { fill = "sand-hover", text = "ink-950" } },
  secondary = { normal = { line = "line-strong", text = "fg" },
    hover = { fill = "ink-800", line = "line-strong", text = "fg" } },
  quiet = { normal = { text = "fg-2" }, hover = { fill = "ink-800", text = "fg" } },
  danger = { normal = { line = "stop-line", text = "stop" },
    hover = { fill = "stop-wash", line = "stop-line", text = "stop" } },
}
KitControls.disabledButton = { fill = "ink-700", text = "fg-3" }
KitControls.close = { normal = { text = "fg-2" }, hover = { fill = "ink-800", text = "fg" } }
KitControls.toggle = { off = { fill = "ink-700", line = "line-strong", knob = "fg-3" },
  on = { fill = "teal-dim", knob = "teal" } }
KitControls.checkbox = { off = { fill = "ink-700", line = "line-strong" },
  ticked = { fill = "teal", tick = "ink-950" } }
KitControls.field = {
  normal = { fill = "ink-700", line = "line-strong", text = "fg" },
  typing = { fill = "ink-700", line = "teal", text = "fg" },
  invalid = { fill = "stop-wash", line = "stop", text = "fg" },
  copy = { fill = "ink-800", line = "line", text = "fg", selection = "teal-dim" },
}
KitControls.segment = {
  unselected = { fill = "ink-800", line = "line-strong", text = "fg-2" },
  hover = { fill = "ink-700", line = "line-strong", text = "fg-2" },
  selected = { fill = "teal-wash", line = "teal", text = "fg" },
}
KitControls.link = { normal = { text = "fg-2" }, hover = { text = "fg" },
  selected = { text = "fg", underline = "sand" } }
KitControls.DISABLED_ALPHA = 0.5
KitControls.COPY_HINT = "Press Ctrl+C to copy."

-- Tints a bordered box to a look, on the ground behind it.
local function tintBox(box, look, ground)
  local fill = look.fill or ground
  Kit.Tint(box.fill, fill)
  Kit.Tint(box.line, look.line or fill)
end

-- Holds a piece in one state: the mouse no longer changes it.
function KitControls.Pin(piece, state)
  piece.pinned = state
  piece:kitPaint(state)
end

local function onMouse(piece, state)
  if not piece.pinned and piece:IsEnabled() then piece:kitPaint(state) end
end

-- Sets a piece's width to its text's, plus its sides, once the fonts have loaded.
local function fitText(frame, text, sides)
  Kit.AfterFonts(function()
    local width = Kit.Width(text)
    if not width then return false end
    frame:SetWidth(width + 2 * sides)
  end)
end

-- Buttons ------------------------------------------------------------------------------------

local function paintButton(button, state)
  -- Pressed is the hover look with the label 1 unit down.
  local looks = KitControls.buttons[button.kind]
  local look = button.reason and KitControls.disabledButton or looks[state] or looks.hover
  if button.reason then state = "disabled" end
  button.state, button.look = state, look
  if look.fill or look.line then
    tintBox(button.box, look, button.ground)
  else
    Kit.Tint(button.box.line, "ink-950", 0)
    Kit.Tint(button.box.fill, "ink-950", 0)
  end
  button.label:SetTextColor(Kit.Color(look.text))
  button.label:ClearAllPoints()
  button.label:SetPoint("CENTER", button, "CENTER", 0, state == "pressed" and -1 or 0)
end

-- A button: kind is primary, secondary, quiet or danger. options: small, ground (the colour
-- behind it, for kinds with no fill; the window's ink-950 unless given), onClick(button).
function KitControls.Button(parent, kind, words, options)
  options = options or {}
  if not KitControls.buttons[kind] then error("KitControls: no button kind " .. tostring(kind), 2) end
  local size = options.small and Kit.size.buttonSmall or Kit.size.button
  local button = CreateFrame("Button", nil, parent)
  button.kind, button.small, button.ground = kind, options.small, options.ground or "ink-950"
  button:SetHeight(size.height)
  button.box = Kit.BorderedBox(button, Kit.radius.control, "ink-950", "ink-950")
  button.label = Kit.Text(button, options.small and "buttonSmall" or "button")
  Kit.SetText(button.label, words)
  button.kitPaint = paintButton
  -- Greyed, it still says why on hover.
  if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
  fitText(button, button.label, size.sides)
  button:SetScript("OnEnter", function(self)
    if self.reason and self.reasonIn == "tooltip" then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.label:GetText()) -- its words now: a row's Start roll-off may read Award
      GameTooltip:AddLine(self.reason)
      GameTooltip:Show()
    end
    onMouse(self, "hover")
  end)
  button:SetScript("OnLeave", function(self)
    if self.reason and self.reasonIn == "tooltip" then GameTooltip:Hide() end
    onMouse(self, "normal")
  end)
  button:SetScript("OnMouseDown", function(self) onMouse(self, "pressed") end)
  button:SetScript("OnMouseUp", function(self) onMouse(self, self:IsMouseOver() and "hover" or "normal") end)
  button:SetScript("OnClick", function(self) if options.onClick then options.onClick(self) end end)
  paintButton(button, "normal")
  return button
end

-- Disables a button with its reason, which it always has: in a 12 fg-3 line under it, or with where
-- "tooltip" in its tooltip. A button without a reason is refused.
function KitControls.DisableButton(button, reason, where)
  if type(reason) ~= "string" or not reason:find("%S") then
    error("KitControls: a disabled button needs a reason", 2)
  end
  button:Disable()
  button.reason, button.reasonIn = reason, where == "tooltip" and "tooltip" or "under"
  if button.reasonIn == "under" then
    button.reasonText = button.reasonText or Kit.Text(button:GetParent(), "help")
    button.reasonText:ClearAllPoints()
    button.reasonText:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
    Kit.SetText(button.reasonText, reason)
    button.reasonText:Show()
  end
  paintButton(button, "disabled")
end

function KitControls.EnableButton(button)
  button.reason, button.reasonIn = nil, nil
  if button.reasonText then button.reasonText:Hide() end
  button:Enable()
  paintButton(button, button.pinned or "normal")
end

-- The close mark: × in Archivo 20 in a 28 square; hover an ink-800 fill and fg.
function KitControls.Close(parent, onClick)
  local close = CreateFrame("Button", nil, parent)
  close:SetSize(Kit.size.close, Kit.size.close)
  close.box = Kit.Box(close, Kit.radius.control, "ink-800")
  close.label = Kit.Text(close, "close")
  close.label:SetPoint("CENTER", close, "CENTER", 0, 0)
  Kit.SetText(close.label, "×")
  close.kitPaint = function(self, state)
    self.state, self.look = state, KitControls.close[state]
    Kit.Tint(self.box, "ink-800", self.look.fill and 1 or 0)
    self.label:SetTextColor(Kit.Color(self.look.text))
  end
  close:SetScript("OnEnter", function(self) onMouse(self, "hover") end)
  close:SetScript("OnLeave", function(self) onMouse(self, "normal") end)
  close:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
  close:kitPaint("normal")
  return close
end

-- Toggles and checkboxes ---------------------------------------------------------------------

-- Disables or enables a toggle or checkbox: disabled, it draws at half opacity (a toggle's word
-- stays as it is) and ignores clicks.
function KitControls.SetDisabled(piece, disabled)
  piece:SetEnabled(not disabled)
  piece.disabledLook = disabled or nil
  piece.dim:SetAlpha(disabled and KitControls.DISABLED_ALPHA or 1)
end

local function paintToggle(toggle)
  local look = KitControls.toggle[toggle.on and "on" or "off"]
  toggle.state, toggle.look = toggle.on and "on" or "off", look
  tintBox(toggle.box, look)
  toggle.knob:SetVertexColor(Kit.Color(look.knob))
  toggle.knob:ClearAllPoints()
  local inset = (Kit.size.toggle.height - Kit.size.toggle.knob) / 2
  if toggle.on then
    toggle.knob:SetPoint("RIGHT", toggle.track, "RIGHT", -inset, 0)
  else
    toggle.knob:SetPoint("LEFT", toggle.track, "LEFT", inset, 0)
  end
  Kit.SetText(toggle.word, toggle.on and "On" or "Off")
end

function KitControls.SetToggle(toggle, on)
  toggle.on = on and true or false
  paintToggle(toggle)
end

-- A toggle, 36 × 20 with a 14 knob, and the word On or Off 8 to its right. onChange(on) runs when a
-- click turns it.
function KitControls.Toggle(parent, on, onChange)
  local toggle = CreateFrame("Button", nil, parent)
  local s = Kit.size.toggle
  toggle:SetHeight(s.height)
  toggle.track = CreateFrame("Frame", nil, toggle)
  toggle.track:SetSize(s.width, s.height)
  toggle.track:SetPoint("LEFT", toggle, "LEFT", 0, 0)
  toggle.dim = toggle.track
  toggle.box = Kit.BorderedBox(toggle.track, Kit.radius.full, "line-strong", "ink-700")
  toggle.knob = Kit.Image(toggle.track, "Circle.tga", s.knob, s.knob, nil, "ARTWORK")
  toggle.word = Kit.Text(toggle, "buttonSmall", "fg-2")
  toggle.word:SetPoint("LEFT", toggle.track, "RIGHT", Kit.space.controls, 0)
  toggle.kitPaint = paintToggle
  Kit.AfterFonts(function()
    local width = Kit.Width(toggle.word)
    if not width then return false end
    toggle:SetWidth(s.width + Kit.space.controls + width)
  end)
  toggle:SetScript("OnClick", function(self)
    KitControls.SetToggle(self, not self.on)
    if onChange then onChange(self.on) end
  end)
  KitControls.SetToggle(toggle, on)
  return toggle
end

local function paintCheckbox(box)
  local look = KitControls.checkbox[box.ticked and "ticked" or "off"]
  box.state, box.look = box.ticked and "ticked" or "off", look
  tintBox(box.box, look)
  box.tick:SetShown(box.ticked)
end

function KitControls.SetChecked(box, ticked)
  box.ticked = ticked and true or false
  paintCheckbox(box)
end

-- A checkbox, 16 at radius 2, its words 8 to its right in body type; ticked, the tick image in
-- ink-950 on teal. onChange(ticked) runs when a click turns it.
function KitControls.Checkbox(parent, words, ticked, onChange)
  local check = CreateFrame("Button", nil, parent)
  local s = Kit.size.checkbox
  check:SetHeight(s)
  check.dim = check
  check.square = CreateFrame("Frame", nil, check)
  check.square:SetSize(s, s)
  check.square:SetPoint("LEFT", check, "LEFT", 0, 0)
  check.box = Kit.BorderedBox(check.square, Kit.radius.tag, "line-strong", "ink-700")
  check.tick = Kit.Image(check.square, "Icons\\Tick.tga", 10, 10, KitControls.checkbox.ticked.tick, "ARTWORK")
  check.tick:SetPoint("CENTER", check.square, "CENTER", 0, 0)
  check.label = Kit.Text(check, "body")
  check.label:SetPoint("LEFT", check.square, "RIGHT", Kit.space.controls, 0)
  Kit.SetText(check.label, words)
  Kit.AfterFonts(function()
    local width = Kit.Width(check.label)
    if not width then return false end
    check:SetWidth(s + Kit.space.controls + width)
  end)
  check:SetScript("OnClick", function(self)
    KitControls.SetChecked(self, not self.ticked)
    if onChange then onChange(self.ticked) end
  end)
  KitControls.SetChecked(check, ticked)
  return check
end

-- Text fields --------------------------------------------------------------------------------

local function paintField(field, state)
  state = state or field.pinned or (field.copyText and "copy") or (field.error and "invalid")
    or (field.focused and "typing") or "normal"
  local look = KitControls.field[state]
  field.state, field.look = state, look
  tintBox(field.box, look)
  field:SetTextColor(Kit.Color(look.text))
  field.placeholder:SetShown((field:GetText() or "") == "")
  local note, colour = field.hint, "fg-3"
  if state == "copy" then note = field.copyHint or KitControls.COPY_HINT end
  if state == "invalid" and field.error then note, colour = field.error, "stop" end
  field.note:SetTextColor(Kit.Color(colour))
  Kit.SetText(field.note, note or "")
  field.note:SetShown(note ~= nil)
end

-- A text field width wide, 28 high (a paste box with options.paste: 56). options: label (11
-- upper-case fg-2, 4 above), placeholder (fg-3), hint (12 fg-3 under it; an error replaces it),
-- copy (read-only text to copy, selected, with "Press Ctrl+C to copy." under it, or copyHint) and
-- onEnter(text).
function KitControls.Field(parent, width, options)
  options = options or {}
  local field = CreateFrame("EditBox", nil, parent)
  field:SetSize(width, options.paste and Kit.size.pasteBox or Kit.size.field.height)
  field:SetAutoFocus(false)
  field:SetMultiLine(options.paste and true or false)
  local sides, top = Kit.size.field.sides, options.paste and 6 or 0
  field:SetTextInsets(sides, sides, top, top)
  Kit.SetType(field, "body", "fg")
  if options.paste then
    Kit.SetSpacing(field, Kit.AREA_PITCH)
    -- A multi-line box may size itself to its lines: it keeps its own height.
    field:SetScript("OnSizeChanged", function(self, _, height)
      if height ~= Kit.size.pasteBox then self:SetHeight(Kit.size.pasteBox) end
    end)
  end
  field:SetHighlightColor(Kit.Color(KitControls.field.copy.selection))
  field.box = Kit.BorderedBox(field, Kit.radius.control, "line-strong", "ink-700")
  field.placeholder = Kit.Text(field, "body", "fg-3")
  if options.paste then
    field.placeholder:SetPoint("TOPLEFT", field, "TOPLEFT", sides, -(top + 2))
  else
    field.placeholder:SetPoint("LEFT", field, "LEFT", sides, 0)
  end
  Kit.SetText(field.placeholder, options.placeholder or "")
  if options.label then
    field.label = Kit.Text(parent, "fieldLabel")
    field.label:SetPoint("BOTTOMLEFT", field, "TOPLEFT", 0, 4)
    Kit.SetText(field.label, options.label)
  end
  field.note = Kit.Text(parent, "help")
  field.note:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -4)
  field.hint, field.copyText, field.copyHint = options.hint, options.copy, options.copyHint
  field.kitPaint = paintField
  field:SetScript("OnEditFocusGained", function(self)
    self.focused = true
    if self.copyText then self:HighlightText() end
    paintField(self)
  end)
  field:SetScript("OnEditFocusLost", function(self)
    self.focused = false
    paintField(self)
  end)
  field:SetScript("OnTextChanged", function(self, byUser)
    if self.copyText and byUser then
      self:SetText(self.copyText)
      self:HighlightText()
    end
    self.placeholder:SetShown((self:GetText() or "") == "")
  end)
  field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  field:SetScript("OnEnterPressed", function(self)
    if options.onEnter then options.onEnter(self:GetText()) else self:ClearFocus() end
  end)
  if options.copy then
    field:SetText(options.copy)
    field:HighlightText()
  end
  paintField(field)
  return field
end

-- Marks a field not valid with its error, in stop under it in place of the hint; nil clears it.
function KitControls.SetFieldError(field, text)
  field.error = text
  paintField(field)
end

-- Segmented control --------------------------------------------------------------------------

local function paintSegment(segment, state)
  if segment.control.selected == segment.value then state = "selected" end
  segment.state, segment.look = state, KitControls.segment[state]
  tintBox(segment.box, segment.look)
  segment.label:SetTextColor(Kit.Color(segment.look.text))
end

-- Selects a segment by its words.
function KitControls.SelectSegment(control, value)
  control.selected = value
  for _, segment in ipairs(control.segments) do paintSegment(segment, segment.pinned or "unselected") end
end

-- A segmented control: a button for each of values, 28 high, 10 sides, 4 apart; selected is the
-- one chosen. onSelect(value) runs when a click chooses one.
function KitControls.Segmented(parent, values, selected, onSelect)
  local control = CreateFrame("Frame", nil, parent)
  local s = Kit.size.segment
  control:SetHeight(s.height)
  control.segments = {}
  for i, value in ipairs(values) do
    local segment = CreateFrame("Button", nil, control)
    segment.control, segment.value = control, value
    segment:SetHeight(s.height)
    segment.box = Kit.BorderedBox(segment, Kit.radius.control, "line-strong", "ink-800")
    segment.label = Kit.Text(segment, "buttonSmall")
    segment.label:SetPoint("CENTER", segment, "CENTER", 0, 0)
    Kit.SetText(segment.label, value)
    segment.kitPaint = paintSegment
    fitText(segment, segment.label, s.sides)
    segment:SetScript("OnEnter", function(self) onMouse(self, "hover") end)
    segment:SetScript("OnLeave", function(self) onMouse(self, "unselected") end)
    segment:SetScript("OnClick", function(self)
      KitControls.SelectSegment(control, self.value)
      if onSelect then onSelect(self.value) end
    end)
    control.segments[i] = segment
  end
  Kit.AfterFonts(function()
    local x = 0
    for _, segment in ipairs(control.segments) do
      if segment:GetWidth() <= 2 * s.sides then return false end
      segment:ClearAllPoints()
      segment:SetPoint("TOPLEFT", control, "TOPLEFT", x, 0)
      x = x + segment:GetWidth() + s.gap
    end
    control:SetWidth(math.max(x - s.gap, 0))
  end)
  KitControls.SelectSegment(control, selected)
  return control
end

-- Header section links -----------------------------------------------------------------------

local function paintLink(link, state)
  if link.selected then state = "selected" end
  link.state, link.look = state, KitControls.link[state]
  Kit.SetType(link.text, link.selected and "headerLinkSelected" or "headerLink", link.look.text)
  link.underline:SetShown(link.selected)
end

function KitControls.SelectLink(link, on)
  link.selected = on and true or false
  paintLink(link, link.pinned or "normal")
end

-- A section link in the 52 header: Archivo Medium 14, 12 to each side; hover fg; selected fg with a
-- 2-unit sand line under it. onClick(link) runs on a click.
function KitControls.HeaderLink(parent, words, onClick)
  local link = CreateFrame("Button", nil, parent)
  link:SetHeight(Kit.size.header)
  link.text = Kit.Text(link, "headerLink")
  link.text:SetPoint("CENTER", link, "CENTER", 0, 0)
  Kit.SetText(link.text, words)
  link.underline = Kit.Line(link, KitControls.link.selected.underline, 1, 2, "ARTWORK")
  link.underline:SetPoint("BOTTOMLEFT", link, "BOTTOMLEFT", 0, 0)
  link.underline:SetPoint("BOTTOMRIGHT", link, "BOTTOMRIGHT", 0, 0)
  link.kitPaint = paintLink
  fitText(link, link.text, 12)
  link:SetScript("OnEnter", function(self) onMouse(self, "hover") end)
  link:SetScript("OnLeave", function(self) onMouse(self, "normal") end)
  link:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
  KitControls.SelectLink(link, false)
  return link
end
