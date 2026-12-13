-- RollPopup: the members' pop-up outside the window (#232), as design C draws it
-- (design/214-members-council, revision 1: roll-popup, rolled, open-roll, several and popup-closed; and
-- the loot council's council-popup, wanted, awarded-first and council-popup-council, #325, whose "You
-- wear" line sits in a sunken box as You won's time left does; Vote closes the pop-up).
-- It shows what Requests says waits for the player or has just been answered: one request as design A's
-- small pop-up (eyebrow, item, sentence, "Or type /roll.", its buttons), several as one stacked pop-up
-- "For you" with "N waiting", each with its own buttons, an answered one folded to its item and pill, and
-- "All answered" when none waits. Pass closes a single request's pop-up; Roll leaves it showing "You
-- rolled N, ..." until the item is awarded (then the request is gone and so is the pop-up). The close
-- mark only hides what is showing: the requests still wait, counted by the minimap button, and a request
-- that comes later shows again. Nothing shows in a boss fight; what came during it shows when the fight ends.
-- Placed under the minimap, at its right edge, until dragged; its place is kept in db.popups.rolls.
-- Esc hides it as the close mark does (assumed, not seen in the game: a frame named in UISpecialFrames
-- is hidden by Esc). Drawn from the toolkit alone; each kind's buttons are the request's own.
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local RollPopup = {}
ns.RollPopup = RollPopup

local NAME = "BureaucracyForeverRollPopup"
local PLACE = "rolls"
local PAD_X, PAD_Y, ICON, GAP = 14, 12, 18, 6
local LINE_X, LINE_Y, LINE_ICON = 8, 6, 16 -- the sunken line's sides and top, and its item's icon
local WIDTH = Kit.size.popup
local INNER = WIDTH - 2 - 2 * PAD_X
local QUALITY = { [2] = "uncommon", [3] = "rare", [4] = "epic" }
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

local frame
local dismissed = {} -- request key -> hidden with the close mark
local shown = {}     -- the requests now drawn, in order
local hiding = false -- the add-on's own Hide, not Esc
local looking = false -- a look in a minute is set, for a time left on show

local function isNumber(value)
  return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Where the pop-up was last dragged: its centre's offset from the screen's, kept in db.popups.rolls.
local function savePlace(popup)
  local x, y = popup:GetCenter()
  if not x or not ns.db or not isNumber(x) then return end
  local s = popup:GetEffectiveScale() / UIParent:GetEffectiveScale()
  ns.db.popups = ns.db.popups or {}
  ns.db.popups[PLACE] = { x = x * s - UIParent:GetWidth() / 2, y = y * s - UIParent:GetHeight() / 2 }
end

-- The item's name, colour and icon from what the game knows, else a placeholder until it does.
local function describe(item)
  local name, _, quality, _, _, _, _, _, _, icon = ns.GetItemInfo(item)
  local rgb = QUALITY[quality or -1] and ns.KitData.QUALITY[QUALITY[quality]]
  return name or ("Item " .. item), rgb, icon or QUESTION_MARK
end

-- What is drawn: the requests not hidden with the close mark, unless the only one is a Pass (it closes).
local function visible()
  local list = {}
  for _, request in ipairs(ns.Requests.List()) do
    if not dismissed[request.key] then list[#list + 1] = request end
  end
  if #list == 1 and list[1].answer == "Passed" then return {} end
  return list
end

-- A button of the block's, made once per look and words, shown for the request it now serves.
local function button(block, request, spec, small)
  local look = spec.look or (spec.primary and "primary" or "secondary")
  local id = look .. ":" .. spec.words .. ":" .. tostring(small)
  local b = block.buttons[id]
  if not b then
    b = KitControls.Button(block.frame, look, spec.words, {
      small = small, ground = "ink-800",
      onClick = function(self)
        ns.Requests.Press(self.requestKey, self.buttonId)
        if self.closes then RollPopup.Close() end
      end })
    block.buttons[id] = b
  end
  b.requestKey, b.buttonId, b.closes = request.key, spec.id, spec.closes
  return b
end

local function pillOf(block, spec)
  local id = spec.tone .. ":" .. spec.word .. ":" .. tostring(spec.dot)
  block.pills[id] = block.pills[id] or Kit.Pill(block.frame, spec.tone, spec.word, spec.dot)
  return block.pills[id]
end

local function tagOf(block, words)
  block.tags[words] = block.tags[words] or Kit.Tag(block.frame, words)
  return block.tags[words]
end

local blocks = {}
RollPopup.blocks = blocks
local function newBlock(i)
  local b = blocks[i]
  if b then return b end
  b = { buttons = {}, pills = {}, tags = {} }
  b.frame = CreateFrame("Frame", nil, frame)
  b.frame:SetWidth(INNER)
  b.line = Kit.Line(b.frame, "line", INNER, 1)
  b.icon = b.frame:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(ICON, ICON)
  b.icon:SetPoint("TOPLEFT", b.frame, "TOPLEFT", 0, 0)
  b.name = Kit.Text(b.frame, "strong")
  b.name:SetWordWrap(false)
  b.name:SetPoint("LEFT", b.icon, "RIGHT", GAP, 0)
  b.text = Kit.Text(b.frame, "body")
  b.hint = Kit.Text(b.frame, "help")
  -- A label and a value in a sunken box: "Time left to trade" and the time (You won), or "You wear"
  -- and the item worn (the loot council's).
  b.lineBox = CreateFrame("Frame", nil, b.frame)
  b.lineBox:SetWidth(INNER)
  b.lineBox.box = Kit.BorderedBox(b.lineBox, Kit.radius.control, "line", "ink-850")
  b.timeLabel = Kit.Text(b.lineBox, "help")
  b.timeValue = Kit.Text(b.lineBox, "strong")
  b.timeValue:SetWordWrap(false)
  b.lineIcon = b.lineBox:CreateTexture(nil, "ARTWORK")
  b.lineIcon:SetSize(LINE_ICON, LINE_ICON)
  b.lineIcon:SetPoint("RIGHT", b.timeValue, "LEFT", -GAP, 0)
  blocks[i] = b
  return b
end

-- Puts a request into a block: what it says, set now; where each part sits, once the fonts have loaded.
local function fill(b, request, stacked)
  b.request = request
  local name, rgb, icon = describe(request.item)
  b.icon:SetTexture(icon)
  Kit.SetText(b.name, name)
  if rgb then b.name:SetTextColor(rgb[1], rgb[2], rgb[3]) else b.name:SetTextColor(Kit.Color("fg")) end
  for _, each in pairs(b.pills) do each:Hide() end
  for _, each in pairs(b.tags) do each:Hide() end
  for _, each in pairs(b.buttons) do each:Hide() end
  b.mark = nil
  if request.pill then
    b.mark = pillOf(b, request.pill)
  elseif request.tag then
    b.mark = tagOf(b, request.tag)
  end
  if b.mark then
    b.mark:ClearAllPoints()
    b.mark:SetPoint("LEFT", b.name, "RIGHT", GAP, 0)
    b.mark:Show()
  end
  local folded = stacked and request.answer ~= nil
  Kit.SetType(b.text, stacked and "help" or "body", "fg-2")
  b.text:SetShown(not folded)
  if not folded then b.text:SetText(request.text) end
  -- A hint with the time line stays when stacked: it is that request's own.
  local hinted = request.hint ~= nil and (not stacked or request.time ~= nil)
  b.hint:SetShown(hinted)
  if hinted then Kit.SetText(b.hint, request.hint) end
  local line = request.time or request.wear
  b.lineBox:SetShown(line ~= nil and not folded)
  b.timeLabel:SetShown(line ~= nil)
  b.timeValue:SetShown(line ~= nil)
  if line then
    Kit.SetText(b.timeLabel, line.label)
    Kit.SetText(b.timeValue, line.value)
  end
  b.lineIcon:SetShown(line ~= nil and line.icon ~= nil)
  if line and line.icon then b.lineIcon:SetTexture(line.icon) end
  b.live = {}
  if not folded then
    for _, spec in ipairs(request.buttons) do b.live[#b.live + 1] = button(b, request, spec, stacked) end
  end
  b.folded = folded
  for _, each in ipairs(b.live) do each:Show() end
end

-- Heights and places, once the fonts have loaded (a text's height is the font's).
local function layout(list, stacked)
  local y = PAD_Y + 26
  if stacked then y = y + 6 end
  for i, b in ipairs(list) do
    b.frame:ClearAllPoints()
    b.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", 1 + PAD_X, -y)
    local h = ICON
    -- A long item name gives way to the pill after it, and is cut short.
    b.name:SetWidth(0)
    local room = INNER - ICON - GAP
    if b.mark then room = room - b.mark:GetWidth() - GAP end
    b.name:SetWidth(math.max(math.min(Kit.Width(b.name) or room, room), 1))
    b.line:Hide()
    if stacked and i > 1 then
      b.line:ClearAllPoints()
      b.line:SetPoint("TOPLEFT", b.frame, "TOPLEFT", 0, 8)
      b.line:Show()
    end
    if not b.folded then
      b.text:SetWidth(INNER)
      b.text:ClearAllPoints()
      b.text:SetPoint("TOPLEFT", b.frame, "TOPLEFT", 0, -(h + GAP))
      h = h + GAP + b.text:GetStringHeight()
      if b.lineBox:IsShown() then
        local label, value = b.timeLabel:GetStringHeight(), b.timeValue:GetStringHeight()
        local tall = math.max(label, value, b.lineIcon:IsShown() and LINE_ICON or 0) + 2 * LINE_Y
        b.timeValue:SetWidth(0)
        local fits = INNER - 2 * LINE_X - GAP - (Kit.Width(b.timeLabel) or 0)
          - (b.lineIcon:IsShown() and LINE_ICON + GAP or 0)
        b.timeValue:SetWidth(math.max(math.min(Kit.Width(b.timeValue) or fits, fits), 1))
        -- Both on the line's middle.
        b.timeLabel:ClearAllPoints()
        b.timeLabel:SetPoint("TOPLEFT", b.lineBox, "TOPLEFT", LINE_X, -(tall - label) / 2)
        b.timeValue:ClearAllPoints()
        b.timeValue:SetPoint("TOPRIGHT", b.lineBox, "TOPRIGHT", -LINE_X, -(tall - value) / 2)
        b.lineBox:ClearAllPoints()
        b.lineBox:SetPoint("TOPLEFT", b.frame, "TOPLEFT", 0, -(h + 8))
        b.lineBox:SetHeight(tall)
        h = h + 8 + tall
      end
      if b.hint:IsShown() then
        b.hint:ClearAllPoints()
        b.hint:SetPoint("TOPLEFT", b.frame, "TOPLEFT", 0, -(h + GAP))
        h = h + GAP + b.hint:GetStringHeight()
      end
      if #b.live > 0 then
        h = h + 12
        for k = #b.live, 1, -1 do
          b.live[k]:ClearAllPoints()
          if k == #b.live then
            b.live[k]:SetPoint("TOPRIGHT", b.frame, "TOPLEFT", INNER, -h)
          else
            b.live[k]:SetPoint("TOPRIGHT", b.live[k + 1], "TOPLEFT", -Kit.space.controls, 0)
          end
        end
        h = h + b.live[1]:GetHeight()
      end
    end
    b.frame:SetHeight(h)
    y = y + h + (stacked and 16 or 0)
  end
  if stacked then
    frame.hint:ClearAllPoints()
    frame.hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 1 + PAD_X, -(y - 4))
    if frame.hint:IsShown() then y = y + frame.hint:GetStringHeight() end
  end
  frame:SetHeight(y + PAD_Y + 1)
  Kit.PlacePopup(frame)
end

-- Built on the first request to show, so a player who is never asked has none.
local function build()
  frame = CreateFrame("Frame", NAME, UIParent)
  RollPopup.frame = frame
  frame:SetWidth(WIDTH)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame.place = PLACE
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    savePlace(self)
  end)
  frame.box = Kit.BorderedBox(frame, Kit.radius.card, "line-strong", "ink-800")
  -- Under the minimap at its right edge, until the player moves it.
  frame:SetPoint("TOPRIGHT", Minimap or UIParent, "BOTTOMRIGHT", 0, -30)
  frame.eyebrow = Kit.Text(frame, "eyebrow")
  frame.eyebrow:SetPoint("LEFT", frame, "TOPLEFT", 1 + PAD_X, -(PAD_Y + 11))
  frame.count = Kit.Text(frame, "help")
  frame.close = KitControls.Close(frame, function() RollPopup.Close() end)
  -- 28 square, set so its centre sits on the eyebrow's line, 14 from the edge like the pop-up's text.
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(1 + PAD_X - 4), -(PAD_Y - 4))
  frame.count:SetPoint("RIGHT", frame.close, "LEFT", -GAP, 0)
  frame.hint = Kit.Text(frame, "help")
  frame.hint:SetWidth(INNER)
  frame:SetScript("OnHide", function()
    if not hiding then RollPopup.Close() end
  end)
  frame:Hide()
  table.insert(UISpecialFrames, NAME)
end

local function hide()
  if not frame:IsShown() then return end
  hiding = true
  frame:Hide()
  hiding = false
end

-- Draws what waits, or hides the pop-up: in a boss fight, or when nothing is left to show.
function RollPopup.Refresh()
  shown = {}
  local list = ns.Window.InBossFight() and {} or visible()
  if #list > 0 and not frame then build() end
  if #list == 0 then
    if frame then hide() end
    ns.Minimap.RefreshBadge()
    return
  end
  local stacked = #list > 1
  local waiting, hints, counting = 0, {}, false
  for i, request in ipairs(list) do
    shown[i] = request.key
    if not request.answer and not request.info then waiting = waiting + 1 end
    if request.time then counting = true end
    if request.stackHint and not request.answer and not hints[request.stackHint] then
      hints[request.stackHint] = true
      hints[#hints + 1] = request.stackHint
    end
  end
  -- A time left counts down: look again in a minute.
  if counting and not looking then
    looking = true
    C_Timer.After(60, function()
      looking = false
      RollPopup.Refresh()
    end)
  end
  Kit.SetText(frame.eyebrow, stacked and "For you" or list[1].eyebrow)
  frame.count:SetShown(stacked)
  if stacked then
    Kit.SetText(frame.count, waiting > 0 and (waiting .. " waiting") or "All answered")
  end
  frame.hint:SetShown(stacked and #hints > 0)
  if stacked and #hints > 0 then frame.hint:SetText(table.concat(hints, " ")) end
  local used = {}
  for i, request in ipairs(list) do
    local b = newBlock(i)
    fill(b, request, stacked)
    b.frame:Show()
    used[i] = b
  end
  for i = #list + 1, #blocks do blocks[i].frame:Hide() end
  frame:Show()
  Kit.AfterFonts(function() layout(used, stacked) end)
  ns.Minimap.RefreshBadge()
end

-- The close mark (or Esc): hides what is showing. The requests keep waiting, counted by the minimap
-- button; one that comes later shows.
function RollPopup.Close()
  for _, key in ipairs(shown) do dismissed[key] = true end
  RollPopup.Refresh()
end

-- The keys of the requests drawn now, in order.
function RollPopup.Shown() return shown end

-- Whether the pop-up is on screen.
function RollPopup.IsShown() return frame ~= nil and frame:IsShown() and #shown > 0 end

-- How many requests wait for an answer that the pop-up isn't showing: what the minimap button counts.
function RollPopup.Unseen()
  local on = {}
  for _, key in ipairs(RollPopup.IsShown() and shown or {}) do on[key] = true end
  local count = 0
  for _, request in ipairs(ns.Requests.Waiting()) do
    if not on[request.key] then count = count + 1 end
  end
  return count
end

ns.On("ADDON_LOADED", function(name)
  if name ~= ns.name then return end
  ns.Requests.OnChange(RollPopup.Refresh)
end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED",
  "ENCOUNTER_START", "ENCOUNTER_END", "ADDON_RESTRICTION_STATE_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do
  ns.On(event, RollPopup.Refresh)
end
