-- Minimap: the minimap button (#275), as design A draws it (design/212-addon-look, DESIGN.md
-- Components: Minimap button), with the toolkit's look (Kit.MinimapButton). A click opens or closes
-- the add-on's window (Window.Toggle); a drag moves it round the minimap. Its place and whether it
-- shows are kept in db.ui.minimap (angle, hidden), where the old button kept them. Its badge is design
-- B's count (#247): the items waiting for an award plus the items waiting to be traded (Loot.Counts),
-- and the requests waiting unseen (design C's popup-closed), hidden at none. The tooltip says both
-- counts, then names the selected raid, the requests waiting unseen and the hand-outs not confirmed,
-- kept from the old button (#228's Decided for Robert).
local _, ns = ...

local Kit = ns.Kit

local Minimap = {}
ns.Minimap = Minimap

local DEFAULT_ANGLE = math.rad(225) -- lower left of the minimap
local BADGE_HEIGHT, BADGE_SIDES = 16, 5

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

-- Design B's line: "2 to award · 4 to trade, the first with 6 min left."
local function countLine(counts)
  local line = counts.drops .. " to award · " .. counts.trade .. " to trade"
  if counts.first then line = line .. ", the first with " .. counts.first .. " left" end
  return line .. "."
end

-- The tooltip's lines: design A's three, design B's count, the raid line, then what waits and the
-- hand-outs not confirmed.
function Minimap.TooltipLines()
  local lines = { Kit.MINIMAP_TIP[1], Kit.MINIMAP_TIP[2], Kit.MINIMAP_TIP[3], countLine(ns.Loot.Counts()),
    ns.Sync.RaidLine() }
  local waiting = unseen()
  if waiting > 0 then lines[#lines + 1] = waiting .. " waiting for your answer." end
  local count = #ns.Tracking.Pending()
  if count > 0 then
    lines[#lines + 1] = count .. (count == 1 and " hand-out" or " hand-outs") .. " not confirmed"
  end
  return lines
end

-- The badge shows the items waiting for an award plus those waiting to be traded plus the requests
-- waiting unseen (#232; design C's popup-closed), hidden at none.
function Minimap.RefreshBadge()
  if not button then return end
  local counts = ns.Loot.Counts()
  local count = counts.drops + counts.trade + unseen()
  Kit.SetText(button.badge.text, tostring(count))
  if count > 0 then button.badge:Show() else button.badge:Hide() end
  Kit.AfterFonts(function()
    local width = Kit.Width(button.badge.text)
    if not width then return false end
    button.badge:SetWidth(math.max(BADGE_HEIGHT, width + 2 * BADGE_SIDES))
  end)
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

  -- The badge: a sand pill at the top right with the count in ink-950, as wide as its number.
  local badge = CreateFrame("Frame", nil, button)
  button.badge = badge
  badge:SetSize(BADGE_HEIGHT, BADGE_HEIGHT)
  badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", 6, 6)
  badge:SetFrameLevel(button:GetFrameLevel() + 3)
  badge.box = Kit.Box(badge, "full", "sand")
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

-- The count changes with the drops, the owed ledger and the loot window.
ns.Drops.OnChange(Minimap.RefreshBadge)
for _, event in ipairs({ "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED",
  "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED" }) do
  ns.On(event, Minimap.RefreshBadge)
end
