-- KitOverlays: the toolkit's overlays (#274), as design A shows them (design/212-addon-look,
-- DESIGN.md Components and its kit-overlays state): the picker and its menu, the tooltip, the
-- minimap button's look, the notice and the small pop-up outside the window, each built from Kit's
-- values and helpers alone, and the kit-overlays page of /bf toolkit drawing each in its states.
-- The minimap button (Minimap) is drawn with these. The notice also takes a wider size, a body, a
-- small line, a red note, an address to copy and actions disabled with their reason (#231), and the
-- radio option rows are here; Notice and OutsideHandout draw with them.
-- Assumptions, not yet seen in WoW Forever (#227 checks): Esc closes a frame named in UIMenus
-- before any in UISpecialFrames, as the game's own menus close (UISpecialFrames where there is no
-- UIMenus); a frame covering the screen under an open menu takes the click outside it; with no
-- additive blending (Limits), the minimap button's logo is drawn at 90% and at full brightness on hover.
local _, ns = ...

local Kit = ns.Kit

local FLOAT_FILL, FLOAT_LINE = "ink-800", "line-strong" -- every floating part (DESIGN.md, Limits)
local MENU_PAD, MENU_WIDTH, SEPARATOR_HEIGHT, MENU_BAR_ROOM = 4, 220, 9, 10
local TIP_PAD_Y, TIP_PAD_X, TIP_WIDTH = 8, 10, 260
local NOTICE_PAD, POPUP_PAD_Y, POPUP_PAD_X = 20, 12, 14
local LOGO_DIM = 0.9

-- The separator in a menu's list of items.
Kit.SEPARATOR = "-"

-- The minimap button's tooltip (DESIGN.md, Components: Minimap button).
Kit.MINIMAP_TIP = { "Bureaucracy Forever", "Click to open or close the window.", "Drag to move this button." }

-- Buttons and × in the overlays, drawn from the foundations (the controls page's pieces are #272's).
-- kind: primary, secondary or disabled; pressed moves the label down 1.
local BUTTON = {
  primary = { fill = "sand", hover = "sand-hover", text = "ink-950" },
  secondary = { fill = FLOAT_FILL, line = "line-strong", hover = "ink-800", text = "fg" },
  disabled = { fill = "ink-700", text = "fg-3" },
}

local function pressable(frame, text)
  local function place(y)
    text:ClearAllPoints()
    text:SetPoint("CENTER", frame, "CENTER", 0, y)
  end
  frame:SetScript("OnMouseDown", function() place(-1) end)
  frame:SetScript("OnMouseUp", function() place(0) end)
end

local function newButton(parent, words, kind, onClick)
  local look = BUTTON[kind]
  local button = CreateFrame("Button", nil, parent)
  button:SetHeight(Kit.size.button.height)
  if look.line then
    button.box = Kit.BorderedBox(button, Kit.radius.control, look.line, look.fill)
  else
    button.box = Kit.Box(button, Kit.radius.control, look.fill)
  end
  local fill = button.box.fill or button.box
  button.text = Kit.Text(button, "button", look.text)
  button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
  Kit.SetText(button.text, words)
  if kind == "disabled" then
    button:Disable()
  else
    button:SetScript("OnEnter", function() Kit.Tint(fill, look.hover) end)
    button:SetScript("OnLeave", function() Kit.Tint(fill, look.fill) end)
    button:SetScript("OnClick", onClick)
    pressable(button, button.text)
  end
  Kit.AfterFonts(function()
    local width = Kit.Width(button.text)
    if not width then return false end
    button:SetWidth(width + 2 * Kit.size.button.sides)
  end)
  return button
end

-- × in a square: the close step in 28 (the notice), or Archivo 16 in 20 (the pop-up).
local function newClose(parent, size, onClick)
  local close = CreateFrame("Button", nil, parent)
  close:SetSize(size, size)
  close.fill = Kit.Box(close, Kit.radius.control, "ink-800")
  Kit.Tint(close.fill, "ink-800", 0)
  close.text = Kit.Text(close, "close")
  if size < Kit.size.close then close.text:SetFont(Kit.FontFile("Archivo-Regular"), 16, "") end
  close.text:SetPoint("CENTER", close, "CENTER", 0, 0)
  Kit.SetText(close.text, "×")
  close:SetScript("OnEnter", function()
    Kit.Tint(close.fill, "ink-800")
    close.text:SetTextColor(Kit.Color("fg"))
  end)
  close:SetScript("OnLeave", function()
    Kit.Tint(close.fill, "ink-800", 0)
    close.text:SetTextColor(Kit.Color("fg-2"))
  end)
  close:SetScript("OnClick", onClick)
  return close
end

-- Lays out a row of buttons from the right edge of frame, 8 apart, top at y.
local function placeActions(frame, actions, right, y)
  for i = #actions, 1, -1 do
    local button = actions[i]
    button:ClearAllPoints()
    if i == #actions then
      button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -right, y)
    else
      button:SetPoint("TOPRIGHT", actions[i + 1], "TOPLEFT", -Kit.space.controls, 0)
    end
  end
end

local function newActions(frame, view)
  local list = {}
  for i, action in ipairs(view.actions or {}) do
    list[i] = newButton(frame, action.words, action.primary and "primary" or "secondary", function()
      if action.onClick then action.onClick(frame) end
      frame:Hide()
    end)
  end
  return list
end

-- Picker and menu -------------------------------------------------------------------------------

-- A picker: a field with the caret image, width wide, showing words. Clicking it opens its menu
-- (picker.menu), if it has one.
function Kit.Picker(parent, width, words)
  local picker = CreateFrame("Button", nil, parent)
  picker:SetSize(width, Kit.size.field.height)
  picker.box = Kit.BorderedBox(picker, Kit.radius.control, "line-strong", "ink-700")
  picker.text = Kit.Text(picker, "body", "fg")
  picker.text:SetPoint("LEFT", picker, "LEFT", Kit.size.field.sides, 0)
  Kit.SetText(picker.text, words)
  picker.caret = Kit.Image(picker, "Icons\\Caret.tga", 8, 8, "fg")
  picker.caret:SetPoint("RIGHT", picker, "RIGHT", -Kit.size.field.sides, 0)
  picker:SetScript("OnClick", function(self)
    if self.menu then Kit.OpenMenu(self.menu, self) end
  end)
  Kit.PickerState(picker, "closed")
  return picker
end

-- A picker's state: closed (a line-strong line) or open (teal).
function Kit.PickerState(picker, state)
  Kit.Tint(picker.box.line, state == "open" and "teal" or "line-strong")
  picker.state = state
end

local ROW = {
  normal = { text = "fg-2" },
  hover = { fill = "ink-700", text = "fg" },
  selected = { fill = "teal-wash", text = "fg" },
  disabled = { text = "fg-3" },
}

-- A menu item's state: normal, hover, selected (teal wash and the tick) or disabled (not available).
function Kit.MenuItemState(row, state)
  local look = ROW[state]
  Kit.Tint(row.fill, look.fill or "ink-700", look.fill and 1 or 0)
  row.text:SetTextColor(Kit.Color(look.text))
  row.tick:SetShown(state == "selected")
  row.state = state
end

local menus, catcher = 0, nil

-- The frame under an open menu that takes a click outside it, made the first time a menu opens.
local function getCatcher()
  if catcher then return catcher end
  catcher = CreateFrame("Frame", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:SetFrameLevel(1)
  catcher:EnableMouse(true)
  catcher:SetScript("OnMouseDown", function(self)
    if self.menu then Kit.CloseMenu(self.menu) end
  end)
  catcher:Hide()
  Kit.catcher = catcher
  return catcher
end

local function newRow(menu, item, y, width, onPick, holder, x)
  local row = CreateFrame("Button", nil, holder)
  row:SetSize(width, Kit.size.menuItem)
  row:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
  row.fill = Kit.Box(row, Kit.radius.tag, "ink-700")
  row.tick = Kit.Image(row, "Icons\\Tick.tga", 10, 10, "fg")
  row.tick:SetPoint("LEFT", row, "LEFT", 9, 0)
  row.text = Kit.Text(row, "body")
  row.text:SetPoint("LEFT", row, "LEFT", 28, 0)
  Kit.SetText(row.text, item.words)
  if item.sub then
    row.sub = Kit.Text(row, "help")
    row.sub:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    Kit.SetText(row.sub, item.sub)
  end
  row.item = item
  local rest = item.disabled and "disabled" or item.selected and "selected" or "normal"
  Kit.MenuItemState(row, rest)
  if not item.disabled then
    row:SetScript("OnEnter", function() if not item.selected then Kit.MenuItemState(row, "hover") end end)
    row:SetScript("OnLeave", function() Kit.MenuItemState(row, rest) end)
    row:SetScript("OnClick", function()
      Kit.CloseMenu(menu)
      if onPick then onPick(item) end
    end)
  end
  return row
end

-- A menu taller than its most scrolls its items inside it, with Kit.ScrollList's thumb on no track (design
-- B's award menu): the items go in menu.content, under menu.scroll, 10 short of the right.
local function scrolling(menu, width, tall, most)
  local bar = Kit.size.scrollBar
  local view = most - 2 - 2 * MENU_PAD
  menu.scroll = CreateFrame("ScrollFrame", nil, menu)
  menu.scroll:SetPoint("TOPLEFT", menu, "TOPLEFT", 1, -(1 + MENU_PAD))
  menu.scroll:SetSize(width - 2, view)
  menu.content = CreateFrame("Frame", nil, menu.scroll)
  menu.content:SetSize(width - 2 - MENU_BAR_ROOM, tall)
  menu.scroll:SetScrollChild(menu.content)
  menu.scroll:EnableMouseWheel(true)
  menu.scroll:SetScript("OnMouseWheel", function(self, delta)
    Kit.ScrollTo(menu, self:GetVerticalScroll() - delta * Kit.size.menuItem)
  end)
  menu.track = CreateFrame("Frame", nil, menu)
  menu.track:SetSize(bar.width, view)
  menu.track:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -bar.inset, -(1 + MENU_PAD))
  menu.thumb = CreateFrame("Frame", nil, menu.track)
  menu.thumb:SetWidth(bar.width)
  menu.thumb.box = Kit.Box(menu.thumb, Kit.radius.full, "line-strong", "OVERLAY")
  return most
end

-- A menu of items, each { words, sub, selected, disabled } or Kit.SEPARATOR; onPick(item) runs when
-- one is clicked, after the menu closes. Hidden until Kit.OpenMenu; Esc or a click outside closes it.
-- most: the menu's greatest height; a longer list scrolls inside it.
function Kit.Menu(parent, items, onPick, width, most)
  menus = menus + 1
  local name = "BureaucracyForeverMenu" .. menus
  local menu = CreateFrame("Frame", name, parent)
  width = width or MENU_WIDTH
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetFrameLevel(10)
  menu:EnableMouse(true)
  menu.box = Kit.BorderedBox(menu, Kit.radius.control, FLOAT_LINE, FLOAT_FILL)
  menu.rows, menu.separators = {}, {}
  local tall = 0
  for _, item in ipairs(items) do
    tall = tall + (item == Kit.SEPARATOR and SEPARATOR_HEIGHT or Kit.size.menuItem)
  end
  local holder, x, y, inner, height = menu, 1 + MENU_PAD, 1 + MENU_PAD, width - 2 - 2 * MENU_PAD, nil
  if most and tall + 2 * (1 + MENU_PAD) > most then
    height = scrolling(menu, width, tall, most)
    holder, x, y, inner = menu.content, MENU_PAD, 0, width - 2 - MENU_PAD - MENU_BAR_ROOM
  end
  for _, item in ipairs(items) do
    if item == Kit.SEPARATOR then
      local line = Kit.Line(holder, "line", inner, 1, "ARTWORK")
      line:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -(y + 4))
      menu.separators[#menu.separators + 1] = line
      y = y + SEPARATOR_HEIGHT
    else
      menu.rows[#menu.rows + 1] = newRow(menu, item, y, inner, onPick, holder, x)
      y = y + Kit.size.menuItem
    end
  end
  menu:SetSize(width, height or (y + MENU_PAD + 1))
  if menu.scroll then Kit.ScrollTo(menu, 0) end
  menu:SetScript("OnHide", function(self)
    if catcher and catcher.menu == self then
      catcher.menu = nil
      catcher:Hide()
    end
    if self.anchor and self.anchor.state then Kit.PickerState(self.anchor, "closed") end
  end)
  menu:Hide()
  table.insert(UIMenus or UISpecialFrames, name)
  return menu
end

-- Opens a menu 4 under anchor (a picker turns open), closing any other menu open.
function Kit.OpenMenu(menu, anchor)
  local under = getCatcher()
  if under.menu and under.menu ~= menu then Kit.CloseMenu(under.menu) end
  menu.anchor = anchor
  if anchor then
    anchor.menu = menu
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -Kit.space.group)
    if anchor.state then Kit.PickerState(anchor, "open") end
  end
  under.menu = menu
  under:Show()
  menu:Show()
end

function Kit.CloseMenu(menu) menu:Hide() end

-- Tooltip ---------------------------------------------------------------------------------------

local TIP_LINES = { { "button", "fg" }, { "help", "fg-2" } }
local TIP_REST = { "help", "fg-3" }

-- Lays a tooltip's lines out, no wider than 260: the first 13 semibold fg, the second 12 fg-2 (2
-- under it), any others 12 fg-3.
function Kit.SetTooltipLines(tip, lines)
  for _, text in ipairs(tip.lines) do text:Hide() end
  for i, words in ipairs(lines) do
    local text = tip.lines[i]
    if not text then
      local look = TIP_LINES[i] or TIP_REST
      text = Kit.Text(tip, look[1], look[2])
      text:SetWordWrap(true)
      tip.lines[i] = text
    end
    Kit.SetText(text, words)
    text:Show()
  end
  local count = #lines
  Kit.AfterFonts(function()
    local inner = 0
    for i = 1, count do
      tip.lines[i]:SetWidth(0)
      local width = Kit.Width(tip.lines[i])
      if not width then return false end
      inner = math.max(inner, width)
    end
    inner = math.min(math.ceil(inner), TIP_WIDTH - 2 - 2 * TIP_PAD_X)
    local y = 1 + TIP_PAD_Y
    for i = 1, count do
      local text = tip.lines[i]
      if i == 2 then y = y + 2 end
      text:SetWidth(inner)
      text:ClearAllPoints()
      text:SetPoint("TOPLEFT", tip, "TOPLEFT", 1 + TIP_PAD_X, -y)
      y = y + text:GetStringHeight()
    end
    tip:SetSize(inner + 2 + 2 * TIP_PAD_X, y + TIP_PAD_Y + 1)
  end)
end

-- A tooltip box with lines (a list of strings), placed by its caller.
function Kit.Tooltip(parent, lines)
  local tip = CreateFrame("Frame", nil, parent)
  tip.box = Kit.BorderedBox(tip, Kit.radius.control, FLOAT_LINE, FLOAT_FILL)
  tip.lines = {}
  Kit.SetTooltipLines(tip, lines)
  return tip
end

local shared

-- Shows the shared tooltip under owner, kept on the screen; Kit.HideTooltip hides it.
function Kit.ShowTooltip(owner, lines)
  if not shared then
    shared = Kit.Tooltip(UIParent, {})
    shared:SetFrameStrata("TOOLTIP")
    shared:SetClampedToScreen(true)
    Kit.sharedTooltip = shared
  end
  Kit.SetTooltipLines(shared, lines)
  shared.owner = owner
  shared:ClearAllPoints()
  shared:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT", 0, -Kit.space.group)
  shared:Show()
end

function Kit.HideTooltip()
  if shared then shared:Hide() end
end

-- Minimap button --------------------------------------------------------------------------------

-- The minimap button's look: the round logo at 30 in a 32 circle with a line-strong ring. Hover
-- shows its tooltip. Placing, clicking and dragging it are the real button's (Minimap, #275), which
-- passes its frame name.
function Kit.MinimapButton(parent, name)
  local size, logo = Kit.size.minimap.button, Kit.size.minimap.logo
  local button = CreateFrame("Button", name, parent)
  button:SetSize(size, size)
  button.ring = Kit.Image(button, "Circle.tga", size, size, "line-strong", "BACKGROUND")
  button.ring:SetPoint("CENTER", button, "CENTER", 0, 0)
  button.fill = Kit.Image(button, "Circle.tga", logo, logo, "ink-900", "BORDER")
  button.fill:SetPoint("CENTER", button, "CENTER", 0, 0)
  button.logo = Kit.Image(button, "Logo.tga", logo, logo)
  button.logo:SetPoint("CENTER", button, "CENTER", 0, 0)
  button:SetScript("OnEnter", function(self)
    Kit.MinimapState(self, "hover")
    Kit.ShowTooltip(self, Kit.MINIMAP_TIP)
  end)
  button:SetScript("OnLeave", function(self)
    Kit.MinimapState(self, "normal")
    Kit.HideTooltip()
  end)
  Kit.MinimapState(button, "normal")
  return button
end

-- The minimap button's state: normal, or hover (a sand-dim ring and a brighter logo).
function Kit.MinimapState(button, state)
  local hover = state == "hover"
  button.ring:SetVertexColor(Kit.Color(hover and "sand-dim" or "line-strong"))
  local light = hover and 1 or LOGO_DIM
  button.logo:SetVertexColor(light, light, light)
  button.state = state
end

-- Notice ----------------------------------------------------------------------------------------

-- The wider notice (design B, decisions.md, New kinds of element 5): the start question, the council
-- picker and the hand-out question.
Kit.NOTICE_WIDE = 640

-- A notice action's state: enabled (reason nil) in its own look, or disabled with its reason, which
-- it always has and shows in the shared tooltip on hover (DESIGN.md, Buttons).
function Kit.NoticeActionState(button, reason)
  if reason ~= nil and (type(reason) ~= "string" or not reason:find("%S")) then
    error("Kit.NoticeActionState: a disabled action needs a reason", 2)
  end
  button.reason = reason
  local look = BUTTON[reason and "disabled" or button.kind]
  local fill = button.box.fill or button.box
  Kit.Tint(fill, look.fill)
  if button.box.line then Kit.Tint(button.box.line, reason and look.fill or look.line) end
  button.text:SetTextColor(Kit.Color(look.text))
  if reason then button:Disable() else button:Enable() end
end

local function newAction(frame, action)
  local kind = action.primary and "primary" or "secondary"
  local button = newButton(frame, action.words, kind, function()
    if not action.keep then frame:Hide() end
    if action.onClick then action.onClick(frame) end
  end)
  button.kind = kind
  local look = BUTTON[kind]
  local fill = button.box.fill or button.box
  button:SetScript("OnEnter", function(self)
    if self.reason then
      Kit.ShowTooltip(self, { action.words, self.reason })
    else
      Kit.Tint(fill, look.hover)
    end
  end)
  button:SetScript("OnLeave", function(self)
    if self.reason then Kit.HideTooltip() else Kit.Tint(fill, look.fill) end
  end)
  if action.disabled then Kit.NoticeActionState(button, action.disabled) end
  return button
end

-- A notice: 420 wide (view.width, Kit.NOTICE_WIDE for the wider one), in the middle of parent (the
-- screen unless given); top to bottom a 20 Newsreader title, its text (the lead), view.body (a
-- function(notice, width) returning a frame it made, placed 12 under the text with its own height),
-- view.small (a 12 fg-3 line), view.note (a red note bar), view.copy ({ label (optional), text, hint }: an
-- address to copy, selected) and view.actions ({ words, primary, onClick, disabled = reason, keep }) on the
-- right, Later or OK first and the main one primary last; × at the top right. An action hides it
-- unless it keeps it; × runs view.onClose.
function Kit.Notice(view, parent)
  local width = view.width or Kit.size.notice
  local notice = CreateFrame("Frame", nil, parent or UIParent)
  notice:SetWidth(width)
  notice:SetPoint("CENTER", parent or UIParent, "CENTER", 0, 0)
  notice:SetFrameStrata("DIALOG")
  notice:EnableMouse(true)
  notice.box = Kit.BorderedBox(notice, Kit.radius.card, FLOAT_LINE, FLOAT_FILL)
  local inner = width - 2 * NOTICE_PAD
  notice.close = newClose(notice, Kit.size.close, function()
    notice:Hide()
    if view.onClose then view.onClose() end
  end)
  notice.close:SetPoint("TOPRIGHT", notice, "TOPRIGHT", -10, -10)
  notice.title = Kit.Text(notice, "noticeTitle")
  notice.title:SetWidth(inner - Kit.size.close - 8)
  notice.title:SetPoint("TOPLEFT", notice, "TOPLEFT", NOTICE_PAD, -NOTICE_PAD)
  Kit.SetText(notice.title, view.title)
  notice.text = Kit.Text(notice, "body")
  notice.text:SetWidth(inner)
  Kit.SetText(notice.text, view.text)
  if view.body then notice.body = view.body(notice, inner) end
  if view.small then
    notice.small = Kit.Text(notice, "help")
    notice.small:SetWidth(inner)
    Kit.SetText(notice.small, view.small)
  end
  if view.note then notice.note = Kit.NoteBar(notice, "stop", inner, view.note) end
  if view.copy then
    notice.copy = ns.KitControls.Field(notice, inner, { label = view.copy.label, copy = view.copy.text,
      copyHint = view.copy.hint })
  end
  notice.actions = {}
  for i, action in ipairs(view.actions or {}) do notice.actions[i] = newAction(notice, action) end
  Kit.AfterFonts(function()
    if not Kit.Width(notice.text) or not Kit.Width(notice.title) then return false end
    local y = NOTICE_PAD + notice.title:GetStringHeight() + 8
    notice.text:SetPoint("TOPLEFT", notice, "TOPLEFT", NOTICE_PAD, -y)
    y = y + notice.text:GetStringHeight()
    local function stack(piece, gap, tall)
      piece:ClearAllPoints()
      piece:SetPoint("TOPLEFT", notice, "TOPLEFT", NOTICE_PAD, -(y + gap))
      y = y + gap + tall
    end
    if notice.body then stack(notice.body, 12, notice.body:GetHeight()) end
    if notice.small then stack(notice.small, 12, notice.small:GetStringHeight()) end
    if notice.note then stack(notice.note, 12, notice.note:GetHeight()) end
    if notice.copy then
      -- Its label, when it has one, sits 4 above it; its hint 4 under.
      local label = notice.copy.label and notice.copy.label:GetStringHeight() + 4 or 0
      stack(notice.copy, 12 + label, notice.copy:GetHeight())
      y = y + 4 + notice.copy.note:GetStringHeight()
    end
    y = y + 16
    placeActions(notice, notice.actions, NOTICE_PAD, -y)
    notice:SetHeight(y + Kit.size.button.height + NOTICE_PAD)
  end)
  return notice
end

-- The radio option rows (design B, decisions.md, New kinds of element 5): a row 40 high, its radio
-- and words at the left and a quiet line at the right; selected, a teal line and wash and the radio's
-- teal dot. One of a list is chosen; onClick(row) runs on a click.
Kit.option = {
  normal = { fill = "ink-850", line = "line-strong", ring = "line-strong" },
  selected = { fill = "teal-wash", line = "teal", ring = "teal" },
}
Kit.OPTION_HEIGHT, Kit.OPTION_GAP = 40, 6

function Kit.OptionState(row, selected)
  local look = Kit.option[selected and "selected" or "normal"]
  Kit.Tint(row.box.fill, look.fill)
  Kit.Tint(row.box.line, look.line)
  row.ring:SetVertexColor(Kit.Color(look.ring))
  row.dot:SetShown(selected and true or false)
  row.selected = selected and true or false
end

function Kit.OptionRow(parent, width, words, sub, selected, onClick)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(width, Kit.OPTION_HEIGHT)
  row.box = Kit.BorderedBox(row, Kit.radius.control, "line-strong", "ink-850")
  row.ring = Kit.Image(row, "Circle.tga", 14, 14, "line-strong", "BORDER")
  row.ring:SetPoint("LEFT", row, "LEFT", 10, 0)
  row.hole = Kit.Image(row, "Circle.tga", 12, 12, "ink-700", "ARTWORK")
  row.hole:SetPoint("CENTER", row.ring, "CENTER", 0, 0)
  row.dot = Kit.Image(row, "Circle.tga", 6, 6, "teal", "OVERLAY")
  row.dot:SetPoint("CENTER", row.ring, "CENTER", 0, 0)
  row.text = Kit.Text(row, "strong")
  row.text:SetPoint("LEFT", row, "LEFT", 34, 0)
  Kit.SetText(row.text, words)
  if sub then
    row.sub = Kit.Text(row, "help")
    row.sub:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    Kit.SetText(row.sub, sub)
  end
  row:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
  Kit.OptionState(row, selected)
  return row
end

-- Small pop-up ----------------------------------------------------------------------------------

local function isNumber(value)
  return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- A pop-up's saved place: its centre's offset from the screen's, in the screen's units. One that
-- leaves any of it off the screen is ignored.
local function savedPlace(popup, key)
  local places = ns.db and ns.db.popups
  local spot = places and places[key]
  if type(spot) ~= "table" or not isNumber(spot.x) or not isNumber(spot.y) then return end
  if math.abs(spot.x) + popup:GetWidth() / 2 > UIParent:GetWidth() / 2
    or math.abs(spot.y) + popup:GetHeight() / 2 > UIParent:GetHeight() / 2 then
    return
  end
  return spot
end

local function savePlace(popup, key)
  local x, y = popup:GetCenter()
  if not x or not ns.db then return end
  local s = popup:GetEffectiveScale() / UIParent:GetEffectiveScale()
  ns.db.popups = ns.db.popups or {}
  ns.db.popups[key] = { x = x * s - UIParent:GetWidth() / 2, y = y * s - UIParent:GetHeight() / 2 }
end

-- Puts a pop-up where it was last dragged (if view.place names it and the place is on the screen).
-- Returns whether it did.
function Kit.PlacePopup(popup)
  local spot = popup.place and savedPlace(popup, popup.place)
  if not spot then return false end
  local s = popup:GetEffectiveScale() / UIParent:GetEffectiveScale()
  popup:ClearAllPoints()
  popup:SetPoint("CENTER", UIParent, "CENTER", spot.x / s, spot.y / s)
  return true
end

-- A small pop-up outside the window: 300 wide; view.eyebrow, view.item ({ name, icon, color =
-- { r, g, b } }), view.text, and view.actions on the right; × at the top right. Movable: its place
-- is kept by view.place, through /reload. An action or × hides it (× runs view.onClose).
function Kit.Popup(view, parent)
  local popup = CreateFrame("Frame", nil, parent or UIParent)
  local width = Kit.size.popup
  local inner = width - 2 - 2 * POPUP_PAD_X
  popup:SetWidth(width)
  popup:SetPoint("CENTER", parent or UIParent, "CENTER", 0, 0)
  popup:SetFrameStrata("DIALOG")
  popup:SetClampedToScreen(true)
  popup:SetMovable(true)
  popup:EnableMouse(true)
  popup:RegisterForDrag("LeftButton")
  popup.place = view.place
  popup:SetScript("OnDragStart", popup.StartMoving)
  popup:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if self.place then savePlace(self, self.place) end
  end)
  popup.box = Kit.BorderedBox(popup, Kit.radius.card, FLOAT_LINE, FLOAT_FILL)
  local left, top = 1 + POPUP_PAD_X, 1 + POPUP_PAD_Y
  popup.eyebrow = Kit.Text(popup, "eyebrow")
  popup.eyebrow:SetPoint("LEFT", popup, "TOPLEFT", left, -(top + 10))
  Kit.SetText(popup.eyebrow, view.eyebrow)
  popup.close = newClose(popup, 20, function()
    popup:Hide()
    if view.onClose then view.onClose() end
  end)
  popup.close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -left, -top)
  local item = view.item
  popup.icon = popup:CreateTexture(nil, "ARTWORK")
  popup.icon:SetTexture(item.icon)
  popup.icon:SetSize(18, 18)
  popup.icon:SetPoint("TOPLEFT", popup, "TOPLEFT", left, -(top + 26))
  popup.item = Kit.Text(popup, "strong")
  popup.item:SetPoint("LEFT", popup.icon, "RIGHT", 6, 0)
  if item.color then popup.item:SetTextColor(item.color[1], item.color[2], item.color[3]) end
  Kit.SetText(popup.item, item.name)
  popup.text = Kit.Text(popup, "body")
  popup.text:SetWidth(inner)
  popup.text:SetPoint("TOPLEFT", popup, "TOPLEFT", left, -(top + 26 + 18 + 6))
  Kit.SetText(popup.text, view.text)
  popup.actions = newActions(popup, view)
  Kit.AfterFonts(function()
    if not Kit.Width(popup.text) then return false end
    local y = top + 26 + 18 + 6 + popup.text:GetStringHeight() + 12
    placeActions(popup, popup.actions, left, -y)
    popup:SetHeight(y + Kit.size.button.height + POPUP_PAD_Y + 1)
    Kit.PlacePopup(popup)
  end)
  return popup
end

-- The kit-overlays page ---------------------------------------------------------------------------

local GAP_X, GAP_Y, CARD_PAD_Y, CARD_PAD_X = 20, 16, 14, 16
local EPIC = { 0xB8 / 255, 0x66 / 255, 0xF5 / 255 } -- the site's epic quality on ink (sample only)
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local RAID = "Onyxia's Lair"

-- A card on the page: ink-850 with a line, radius 8, its eyebrow at the top; caption, when given,
-- along its bottom.
local function card(page, x, y, width, height, eyebrow, caption)
  local frame = CreateFrame("Frame", nil, page)
  frame:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
  frame:SetSize(width, height)
  Kit.BorderedBox(frame, Kit.radius.card, "line", "ink-850")
  frame.eyebrow = Kit.Text(frame, "eyebrow")
  frame.eyebrow:SetPoint("TOPLEFT", frame, "TOPLEFT", CARD_PAD_X, -CARD_PAD_Y)
  Kit.SetText(frame.eyebrow, eyebrow)
  if caption then
    frame.caption = Kit.Text(frame, "help")
    frame.caption:SetWidth(width - 2 * CARD_PAD_X)
    frame.caption:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", CARD_PAD_X, 12)
    Kit.SetText(frame.caption, caption)
  end
  return frame
end

local function build(page)
  local col = math.floor((page:GetWidth() - 2 * GAP_X) / 3)
  local top = CARD_PAD_Y + 22
  local pieces = {}
  local function add(...) for _, p in ipairs({ ... }) do pieces[#pieces + 1] = p end end

  local menuCard = card(page, 0, 0, col, 290, "Menu and picker",
    "Selected: teal wash and a tick (image). Hover: brighter fill. Not available: caption text.")
  local picker = Kit.Picker(menuCard, 200, RAID)
  picker:SetPoint("TOPLEFT", menuCard, "TOPLEFT", CARD_PAD_X, -top)
  local menu = Kit.Menu(menuCard, {
    { words = RAID, sub = "Thu 20:00", selected = true }, { words = "Hyjal Summit", sub = "Fri 19:30" },
    { words = "Barrow Deeps", sub = "Ended", disabled = true }, Kit.SEPARATOR, { words = "Not a guild run" },
  }, function(item) Kit.SetText(picker.text, item.words) end)
  Kit.OpenMenu(menu, picker)
  Kit.MenuItemState(menu.rows[2], "hover")
  page.picker, page.menu = picker, menu
  add("picker:open", "menu:selected", "menu:hover", "menu:not-available", "menu:separator", "menu:normal")

  local tipCard = card(page, col + GAP_X, 0, col, 290, "Tooltip")
  local award = newButton(tipCard, "Award", "disabled")
  award:SetPoint("TOPLEFT", tipCard, "TOPLEFT", CARD_PAD_X, -top)
  local tip = Kit.Tooltip(tipCard,
    { "Award", "Only the loot master can award.", "The loot master is Ashla Brightwater." })
  tip:SetPoint("TOPLEFT", award, "TOPRIGHT", 10, 0)
  page.tooltip = tip
  add("tooltip:default")

  local mapCard = card(page, 2 * (col + GAP_X), 0, col, 290, "Minimap button")
  local normal = Kit.MinimapButton(mapCard)
  normal:SetPoint("TOPLEFT", mapCard, "TOPLEFT", CARD_PAD_X, -(top + 8))
  local hover = Kit.MinimapButton(mapCard)
  hover:SetPoint("TOPLEFT", normal, "TOPRIGHT", 24, 0)
  Kit.MinimapState(hover, "hover")
  local words = Kit.Text(mapCard, "help", "fg-2")
  words:SetPoint("LEFT", hover, "RIGHT", 24, 0)
  Kit.SetText(words, "Normal · hover: sand line, brighter")
  local mapTip = Kit.Tooltip(mapCard, Kit.MINIMAP_TIP)
  mapTip:SetPoint("TOPLEFT", normal, "BOTTOMLEFT", 0, -16)
  page.minimap, page.minimapHover, page.minimapTip = normal, hover, mapTip
  add("minimap:normal", "minimap:hover", "minimap:tooltip")

  local noticeCard = card(page, 0, 290 + GAP_Y, 2 * col + GAP_X, 250,
    "Notice: in the middle of the screen, held until a boss fight ends")
  local notice = Kit.Notice({
    title = "Switch to Hyjal Summit?",
    text = "You have 12 awards for Onyxia's Lair. They stay with that raid and are still sent to the site.",
    actions = { { words = "Keep Onyxia's Lair" }, { words = "Switch", primary = true } },
  }, noticeCard)
  notice:ClearAllPoints()
  notice:SetPoint("TOPLEFT", noticeCard, "TOPLEFT", CARD_PAD_X, -(top + 4))
  notice:SetFrameStrata("HIGH")
  page.notice = notice
  add("notice:default")

  local popupCard = card(page, 2 * (col + GAP_X), 290 + GAP_Y, col, 250, "Small pop-up: outside the window",
    "Its content is designed in design C; this is its frame.")
  local popup = Kit.Popup({
    eyebrow = "Roll-off", item = { name = "Emberwake Mantle", icon = QUESTION_MARK, color = EPIC },
    text = "You soft-reserved this. Roll 1 to 100, or pass.",
    actions = { { words = "Pass" }, { words = "Roll", primary = true } }, place = "kit-sample",
  }, popupCard)
  popup:ClearAllPoints()
  popup:SetPoint("TOPLEFT", popupCard, "TOPLEFT", CARD_PAD_X, -top)
  popup:SetFrameStrata("HIGH")
  Kit.AfterFonts(function() Kit.PlacePopup(popup) end)
  page.popup = popup
  add("popup:default")
  return pieces
end

Kit.AddPage("kit-overlays", "Overlays", build)
