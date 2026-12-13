-- Minimap: the minimap button (#275), as design A draws it (design/212-addon-look, DESIGN.md
-- Components: Minimap button), with the toolkit's look (Kit.MinimapButton). A click opens or closes
-- the add-on's window (Window.Toggle); a drag moves it round the minimap. Its place and whether it
-- shows are kept in db.ui.minimap (angle, hidden), where the old button kept them. Kept from the old
-- button (#228's Decided for Robert): a count badge of hand-outs not confirmed and requests waiting
-- unseen, and the tooltip lines naming the selected raid and them; design B's trades owed replace
-- them later (#247).
local _, ns = ...

local Kit = ns.Kit

local Minimap = {}
ns.Minimap = Minimap

local DEFAULT_ANGLE = math.rad(225) -- lower left of the minimap
local BADGE = 14

local button

-- The saved part of BureaucracyForeverDB, made on the first write, so a session that changes
-- nothing saves nothing.
local function saved()
  ns.db.ui = ns.db.ui or {}
  ns.db.ui.minimap = ns.db.ui.minimap or {}
  return ns.db.ui.minimap
end
local function read() return ns.db.ui and ns.db.ui.minimap or {} end

local function isNumber(value)
  return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- What waits for the player's answer, when the roll pop-up isn't showing it (#232).
local function unseen() return ns.RollPopup and ns.RollPopup.Unseen() or 0 end

-- The tooltip's lines: design A's three, the raid line, then what waits and the hand-outs not
-- confirmed.
function Minimap.TooltipLines()
  local lines = { Kit.MINIMAP_TIP[1], Kit.MINIMAP_TIP[2], Kit.MINIMAP_TIP[3], ns.Sync.RaidLine() }
  local waiting = unseen()
  if waiting > 0 then lines[#lines + 1] = waiting .. " waiting for your answer." end
  local count = #ns.Tracking.Pending()
  if count > 0 then
    lines[#lines + 1] = count .. (count == 1 and " hand-out" or " hand-outs") .. " not confirmed"
  end
  return lines
end

-- The badge shows the count of hand-outs not confirmed and requests waiting unseen; hidden at none.
function Minimap.RefreshBadge()
  if not button then return end
  local count = #ns.Tracking.Pending() + unseen()
  button.badge.text:SetText(count)
  if count > 0 then button.badge:Show() else button.badge:Hide() end
end

local function place(angle)
  local radius = _G.Minimap:GetWidth() / 2 + 5
  button:ClearAllPoints()
  button:SetPoint("CENTER", _G.Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function followCursor()
  local cursorX, cursorY = GetCursorPosition()
  local scale = _G.Minimap:GetEffectiveScale()
  local centerX, centerY = _G.Minimap:GetCenter()
  local angle = math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)
  saved().angle = angle
  place(angle)
end

-- Shows or hides the button, kept between sessions (/bf minimap and Settings' toggle).
function Minimap.Show(show)
  saved().hidden = not show
  button:SetShown(show)
end

function Minimap.IsShown() return button ~= nil and button:IsShown() end

local function build()
  button = Kit.MinimapButton(_G.Minimap, "BureaucracyForeverMinimapButton")
  Minimap.button = button
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp")
  button:RegisterForDrag("LeftButton")

  -- The badge: a stop-coloured dot at the top right with the count in ink-950.
  local badge = CreateFrame("Frame", nil, button)
  button.badge = badge
  badge:SetSize(BADGE, BADGE)
  badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", 3, 3)
  badge:SetFrameLevel(button:GetFrameLevel() + 3)
  badge.dot = Kit.Image(badge, "Circle.tga", BADGE, BADGE, "stop", "BACKGROUND")
  badge.dot:SetPoint("CENTER", badge, "CENTER", 0, 0)
  badge.text = Kit.Text(badge, "pill", "ink-950")
  badge.text:SetPoint("CENTER", badge, "CENTER", 0, 0)

  button:SetScript("OnClick", function() ns.Window.Toggle() end)
  button:SetScript("OnEnter", function(self)
    Minimap.RefreshBadge()
    Kit.MinimapState(self, "hover")
    Kit.ShowTooltip(self, Minimap.TooltipLines())
  end)
  button:SetScript("OnLeave", function(self)
    Kit.MinimapState(self, "normal")
    Kit.HideTooltip()
  end)
  button:SetScript("OnDragStart", function(self)
    Kit.HideTooltip()
    self:SetScript("OnUpdate", followCursor)
  end)
  button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    followCursor()
  end)

  local angle = read().angle
  place(isNumber(angle) and angle or DEFAULT_ANGLE)
  button:SetShown(not read().hidden)
  Minimap.RefreshBadge()
end

ns.On("ADDON_LOADED", function(name)
  if name == ns.name then build() end
end)

for _, event in ipairs({ "confirmed", "unconfirmed", "late" }) do
  ns.Tracking.On(event, Minimap.RefreshBadge)
end
