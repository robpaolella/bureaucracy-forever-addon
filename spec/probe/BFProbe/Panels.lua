-- luacheck: ignore
-- BF Probe v7, the look test's other panels (/bfprobe look): 3 effects, 4 lists, 5 settings page,
-- 6 icons and colours, 8 roll button, 9 what you wear. Panels 1, 2 and 7 are in Look.lua. As
-- there, a step that errors is logged with its error, never raised; a call the game lacks is
-- logged as missing.
local ADDON_NAME, ns = ...
ns = ns or {}
local Look = ns.Look
if not Look then return end

local MEDIA = Look.MEDIA
local text = Look.text
local call, try, callGlobal = Look.call, Look.try, Look.callGlobal
local WIDTH = Look.WIDTH

local function log(event, detail)
  if ns.log then ns.log(event, detail) end
end

local function show(value)
  if ns.show then return ns.show(value) end
  return tostring(value)
end

local function heading(content, y, label)
  local h = text(content, 12, 0.9, 0.75, 0.54)
  h:SetPoint("TOPLEFT", 4, y)
  h:SetText(label)
  return y - 18
end

local function colour(r, g, b, a)
  local ok, c = callGlobal("colour", "CreateColor", r, g, b, a or 1)
  return ok and c or nil
end

-- Panel 3: effects ------------------------------------------------------------------------------

local function buildEffects(content)
  local y = -4
  y = heading(content, y, "Gradient fill (SetGradient): sand to teal, left to right")
  local bar = content:CreateTexture(nil, "ARTWORK")
  bar:SetSize(300, 24)
  bar:SetPoint("TOPLEFT", 4, y)
  bar:SetColorTexture(1, 1, 1, 1)
  local from, to = colour(0.894, 0.753, 0.541, 1), colour(0.435, 0.784, 0.863, 1)
  local gradient = from and to and call("effects gradient", bar, "SetGradient", "HORIZONTAL", from, to)
  log("LOOK_EFFECT", "gradient: SetGradient " .. (gradient and "called" or "not drawn (see missing or error)"))
  y = y - 40

  y = heading(content, y, "Circular mask on an item icon (left: masked, right: the same icon without)")
  local icon = content:CreateTexture(nil, "ARTWORK")
  icon:SetSize(64, 64)
  icon:SetPoint("TOPLEFT", 4, y)
  icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  local _, mask = call("effects mask", content, "CreateMaskTexture")
  local masked = false
  if mask then
    mask:SetAllPoints(icon)
    call("effects mask", mask, "SetTexture", MEDIA .. "Circle.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    masked = call("effects mask", icon, "AddMaskTexture", mask)
  end
  log("LOOK_EFFECT", "mask: " .. (masked and "AddMaskTexture called" or "not applied (see missing or error)"))
  local plain = content:CreateTexture(nil, "ARTWORK")
  plain:SetSize(64, 64)
  plain:SetPoint("TOPLEFT", 90, y)
  plain:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  y = y - 80

  y = heading(content, y, "Clipping: the box should cut the large square off at its edge")
  local box = CreateFrame("Frame", nil, content)
  box:SetSize(100, 40)
  box:SetPoint("TOPLEFT", 4, y)
  local fill = box:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints()
  fill:SetColorTexture(0.2, 0.2, 0.2, 1)
  local clipped = call("effects clip", box, "SetClipsChildren", true)
  local big = box:CreateTexture(nil, "ARTWORK")
  big:SetSize(160, 80)
  big:SetPoint("CENTER")
  big:SetColorTexture(0.894, 0.753, 0.541, 1)
  log("LOOK_EFFECT", "clip: SetClipsChildren " .. (clipped and "called" or "not applied (see missing or error)"))
  y = y - 56

  y = heading(content, y, "Glow: hover the button; a teal glow should fade in (highlight layer, additive)")
  local button = CreateFrame("Button", nil, content)
  button:SetSize(140, 32)
  button:SetPoint("TOPLEFT", 4, y)
  local face = button:CreateTexture(nil, "BACKGROUND")
  face:SetAllPoints()
  face:SetColorTexture(0.1, 0.12, 0.18, 1)
  local glow = button:CreateTexture(nil, "HIGHLIGHT")
  glow:SetAllPoints()
  glow:SetColorTexture(0.435, 0.784, 0.863, 0.5)
  local blended = call("effects glow", glow, "SetBlendMode", "ADD")
  local label = text(button, 12)
  label:SetPoint("CENTER")
  label:SetText("Hover me")
  log("LOOK_EFFECT", "glow: SetBlendMode ADD " .. (blended and "called" or "not applied (see missing or error)"))
  y = y - 50
  content:SetHeight(-y + 10)
end

-- Panel 4: lists --------------------------------------------------------------------------------

local ROWS = 100

local function buildLists(content)
  local y = heading(content, -4, ("A ScrollBox with a MinimalScrollBar and %d rows: scroll by wheel and by dragging the bar"):format(ROWS))
  local holder = CreateFrame("Frame", nil, content)
  holder:SetSize(400, 240)
  holder:SetPoint("TOPLEFT", 4, y)
  local back = holder:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0.1, 0.12, 0.18, 1)
  local steps = {}
  local drawn = 0
  local function step(name, ok) steps[#steps + 1] = name .. (ok and " ok" or " FAILED") end

  local okBox, box = try("lists ScrollBox", CreateFrame, "Frame", nil, holder, "WowScrollBoxList")
  local okBar, bar = try("lists ScrollBar", CreateFrame, "EventFrame", nil, holder, "MinimalScrollBar")
  step("WowScrollBoxList", okBox and box)
  step("MinimalScrollBar", okBar and bar)
  if okBox and okBar then
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetPoint("BOTTOMRIGHT", -16, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", 0, 0)
    local okView, view = callGlobal("lists", "CreateScrollBoxListLinearView")
    step("CreateScrollBoxListLinearView", okView and view)
    if okView and view then
      call("lists view", view, "SetElementInitializer", "Button", function(row, data)
        drawn = drawn + 1
        row:SetSize(380, 20)
        if not row.label then
          row.label = text(row, 12)
          row.label:SetPoint("LEFT", 6, 0)
        end
        row.label:SetText(data.text)
      end)
      local okUtil = callGlobal("lists", "ScrollUtil.InitScrollBoxListWithScrollBar", box, bar, view)
      step("ScrollUtil.InitScrollBoxListWithScrollBar", okUtil)
      local okData, provider = callGlobal("lists", "CreateDataProvider")
      if okData and provider then
        local filled = try("lists data", function()
          for i = 1, ROWS do provider:Insert({ text = ("Row %d of %d"):format(i, ROWS) }) end
        end)
        okData = filled
      end
      step("CreateDataProvider (" .. ROWS .. " rows)", okData and provider)
      if okData and provider then
        step("SetDataProvider", call("lists data", box, "SetDataProvider", provider))
      end
    end
  end
  log("LOOK_LIST", ("%s; rows drawn on first show: %d"):format(table.concat(steps, ", "), drawn))
  content.refresh = function()
    log("LOOK_LIST", ("shown; rows drawn so far: %d"):format(drawn))
  end
  content:SetHeight(260)
end

-- Panel 5: settings page ------------------------------------------------------------------------

local settingsCategory

local function buildSettings(content)
  local y = heading(content, -4, "A page in the game's Options (Esc > Options > AddOns > BF Probe)")
  local lines = {
    "This panel registers the page when the look test opens (once a session).",
    "Pass: close this window, open Options, and BF Probe is in the AddOns list with its page.",
  }
  for _, line in ipairs(lines) do
    local fs = text(content, 13)
    fs:SetPoint("TOPLEFT", 4, y)
    fs:SetText(line)
    y = y - 20
  end
  local status = text(content, 13, 0.9, 0.75, 0.54)
  status:SetPoint("TOPLEFT", 4, y - 6)
  local result = {}
  if not settingsCategory then
    local canvas = CreateFrame("Frame", nil, nil)
    canvas.name = "BF Probe"
    local fs = text(canvas, 16)
    fs:SetPoint("TOPLEFT", 16, -16)
    fs:SetText("BF Probe settings page: it opened from Options.")
    local ok, category = callGlobal("settings", "Settings.RegisterCanvasLayoutCategory", canvas, "BF Probe")
    result[#result + 1] = "RegisterCanvasLayoutCategory " .. (ok and "ok" or "FAILED")
    if ok and category then
      result[#result + 1] = "RegisterAddOnCategory " ..
        (callGlobal("settings", "Settings.RegisterAddOnCategory", category) and "ok" or "FAILED")
      settingsCategory = category
    end
  else
    result[#result + 1] = "already registered this session"
  end
  log("LOOK_SETTINGS", table.concat(result, "; "))
  status:SetText(table.concat(result, "; "))
  local open = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
  open:SetSize(220, 24)
  open:SetText("Open the page from code")
  open:SetPoint("TOPLEFT", 4, y - 40)
  open:SetScript("OnClick", function()
    local id = settingsCategory
    if type(id) == "table" and id.GetID then id = id:GetID() end
    local ok = settingsCategory and callGlobal("settings", "Settings.OpenToCategory", id)
    log("LOOK_SETTINGS", "OpenToCategory from code " .. (ok and "called" or "FAILED"))
  end)
  content:SetHeight(160)
end

-- Panel 6: icons and colours --------------------------------------------------------------------

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local ROLES = { { "tank", "UI-LFG-RoleIcon-Tank" }, { "healer", "UI-LFG-RoleIcon-Healer" },
  { "dps", "UI-LFG-RoleIcon-DPS" } }
local ITEMS = { 6948, 19019, 17182, 12640 }

local function atlasKnown(name)
  if C_Texture and C_Texture.GetAtlasInfo then
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
  end
  return nil
end

local function atlasIcon(content, name, x, y, size)
  local t = content:CreateTexture(nil, "ARTWORK")
  t:SetSize(size, size)
  t:SetPoint("TOPLEFT", x, y)
  local ok = call("icons atlas", t, "SetAtlas", name)
  return t, ok, atlasKnown(name)
end

local function buildIcons(content)
  local y = heading(content, -4, "Class icons (atlas classicon-<class>) and role icons")
  local seen = {}
  local x = 4
  for _, class in ipairs(CLASSES) do
    local _, ok, known = atlasIcon(content, "classicon-" .. class:lower(), x, y, 32)
    seen[#seen + 1] = ("%s %s/%s"):format(class:lower(), ok and "set" or "no", show(known))
    x = x + 40
  end
  y = y - 40
  x = 4
  for _, role in ipairs(ROLES) do
    local _, ok, known = atlasIcon(content, role[2], x, y, 32)
    seen[#seen + 1] = ("%s %s/%s"):format(role[1], ok and "set" or "no", show(known))
    x = x + 40
  end
  log("LOOK_ICONS", "atlases (SetAtlas ok/ GetAtlasInfo known): " .. table.concat(seen, ", "))
  y = y - 48

  y = heading(content, y, "Item icons and quality colours (C_Item)")
  local items = {}
  x = 4
  for _, id in ipairs(ITEMS) do
    local ok, _, _, _, equip, iconId = callGlobal("icons", "C_Item.GetItemInfoInstant", id)
    local qok, quality = callGlobal("icons", "C_Item.GetItemQualityByID", id)
    if not qok then quality = nil end
    local t = content:CreateTexture(nil, "ARTWORK")
    t:SetSize(32, 32)
    t:SetPoint("TOPLEFT", x, y)
    if ok and iconId then t:SetTexture(iconId) end
    local label = text(content, 11)
    label:SetPoint("TOPLEFT", x, y - 36)
    local r, g, b = 1, 1, 1
    if quality then
      local cok, cr, cg, cb = callGlobal("icons", "C_Item.GetItemQualityColor", quality)
      if cok and cr then r, g, b = cr, cg, cb end
    end
    label:SetTextColor(r, g, b)
    label:SetText("q " .. show(quality))
    items[#items + 1] = ("%d: icon %s, equip %s, quality %s"):format(id, show(iconId), show(equip), show(quality))
    x = x + 70
  end
  log("LOOK_ITEMS", table.concat(items, "; "))
  y = y - 60

  y = heading(content, y, "Quality colours 0 to 5 (C_Item.GetItemQualityColor, else ITEM_QUALITY_COLORS)")
  x = 4
  local qualities = {}
  for q = 0, 5 do
    local r, g, b
    local ok, cr, cg, cb = callGlobal("quality", "C_Item.GetItemQualityColor", q)
    if ok then r, g, b = cr, cg, cb end
    local source = "C_Item"
    if not r and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] then
      r, g, b, source = ITEM_QUALITY_COLORS[q].r, ITEM_QUALITY_COLORS[q].g, ITEM_QUALITY_COLORS[q].b, "ITEM_QUALITY_COLORS"
    end
    local label = text(content, 13)
    label:SetPoint("TOPLEFT", x, y)
    label:SetTextColor(r or 1, g or 1, b or 1)
    label:SetText("quality " .. q)
    qualities[#qualities + 1] = ("%d=%s via %s"):format(q, r and ("%.2f,%.2f,%.2f"):format(r, g, b) or "none", source)
    x = x + 100
  end
  log("LOOK_QUALITY", table.concat(qualities, "; "))
  y = y - 28

  y = heading(content, y, "Class colours (C_ClassColor.GetClassColor, else RAID_CLASS_COLORS)")
  local row, shown = {}, {}
  x = 4
  local line = 0
  for i, class in ipairs(CLASSES) do
    local c, source
    local ok, color = callGlobal("class colours", "C_ClassColor.GetClassColor", class)
    if ok and color then c, source = color, "C_ClassColor" end
    if not c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then
      c, source = RAID_CLASS_COLORS[class], "RAID_CLASS_COLORS"
    end
    local label = text(content, 13)
    label:SetPoint("TOPLEFT", x, y - line * 18)
    label:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
    label:SetText(class:sub(1, 1) .. class:sub(2):lower())
    row[#row + 1] = ("%s=%s via %s"):format(class:lower(), c and ("%.2f,%.2f,%.2f"):format(c.r, c.g, c.b) or "none",
      source or "missing")
    x = x + 110
    if i % 5 == 0 then x, line = 4, line + 1 end
  end
  log("LOOK_CLASS_COLOURS", table.concat(row, "; "))
  y = y - 56
  content:SetHeight(-y + 10)
end

-- Panel 8: a Roll button ------------------------------------------------------------------------

local rollWatcher
local rollState = { calls = 0 }

local function buildRoll(content)
  local y = heading(content, -4, "A click calls the game's roll for 1 to 100")
  local lines = {
    "Click Roll. Pass: a line like \"You roll 57 (1-100)\" shows in chat, and the log below it says arrived.",
    "Fallback: if the log says blocked, the add-on tells the loot master to roll by hand.",
  }
  for _, line in ipairs(lines) do
    local fs = text(content, 13)
    fs:SetPoint("TOPLEFT", 4, y)
    fs:SetText(line)
    y = y - 20
  end
  local status = text(content, 13, 0.9, 0.75, 0.54)
  status:SetPoint("TOPLEFT", 4, y - 50)
  status:SetWidth(WIDTH - 80)
  status:SetText("not clicked yet")
  rollState.status = status
  local button = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
  button:SetSize(120, 28)
  button:SetText("Roll 1-100")
  button:SetPoint("TOPLEFT", 4, y - 10)
  button:SetScript("OnClick", function()
    rollState.calls = rollState.calls + 1
    rollState.clickedAt = GetTime and GetTime() or 0
    rollState.waiting = true
    local ok = callGlobal("roll", "RandomRoll", 1, 100)
    log("LOOK_ROLL", ("click %d: RandomRoll(1, 100) call ok %s"):format(rollState.calls, show(ok)))
    if not ok then
      rollState.waiting = false
      status:SetText(("click %d: the roll call was not made (see the log)"):format(rollState.calls))
      return
    end
    status:SetText(("click %d: called; waiting for the roll line..."):format(rollState.calls))
  end)
  if not rollWatcher then
    rollWatcher = CreateFrame("Frame")
    for _, event in ipairs({ "CHAT_MSG_SYSTEM", "ADDON_ACTION_BLOCKED" }) do
      try("roll register " .. event, rollWatcher.RegisterEvent, rollWatcher, event)
    end
    rollWatcher:SetScript("OnEvent", function(_, event, ...)
      if not rollState.waiting then return end
      local since = (GetTime and GetTime() or 0) - rollState.clickedAt
      if event == "ADDON_ACTION_BLOCKED" then
        local addon, fn = ...
        -- Another add-on's blocked action isn't this roll's answer.
        if addon ~= ADDON_NAME or not tostring(fn):find("RandomRoll", 1, true) then return end
        rollState.waiting = false
        log("LOOK_ROLL", ("blocked: ADDON_ACTION_BLOCKED %s %s, %.1fs after the click"):format(show(addon), show(fn), since))
        if rollState.status then rollState.status:SetText("BLOCKED: " .. show(fn)) end
        return
      end
      local message = ...
      -- Only the player's own roll counts, not another player's line.
      local ok, isRoll = pcall(function()
        -- The game's UnitName is the first name alone; the full name tells two players apart.
        local name = GetUnitName and GetUnitName("player", true)
        return message:find("%d+ %(1%-100%)") ~= nil and (not name or message:find(name, 1, true) ~= nil)
      end)
      if ok and isRoll then
        rollState.waiting = false
        log("LOOK_ROLL", ("arrived: roll line, %.1fs after the click: %s"):format(since, show(message)))
        if rollState.status then rollState.status:SetText("arrived: " .. show(message)) end
      elseif not ok then
        rollState.waiting = false
        -- A hidden (secret) message can't be read, but that it arrived is the answer.
        log("LOOK_ROLL", ("arrived hidden: system message %.1fs after the click: %s"):format(since, show(message)))
        if rollState.status then rollState.status:SetText("arrived hidden (secret)") end
      end
    end)
  end
  log("LOOK_ROLL", "panel built; RandomRoll is " .. (RandomRoll and "present" or "missing"))
  content:SetHeight(160)
end

-- Panel 9: what you wear ------------------------------------------------------------------------

local SLOTS = {
  { 1, "Head", "INVTYPE_HEAD" }, { 2, "Neck", "INVTYPE_NECK" }, { 3, "Shoulder", "INVTYPE_SHOULDER" },
  { 4, "Shirt", "INVTYPE_BODY" }, { 5, "Chest", "INVTYPE_CHEST" }, { 6, "Waist", "INVTYPE_WAIST" }, { 7, "Legs", "INVTYPE_LEGS" },
  { 8, "Feet", "INVTYPE_FEET" }, { 9, "Wrist", "INVTYPE_WRIST" }, { 10, "Hands", "INVTYPE_HAND" },
  { 11, "Finger 1", "INVTYPE_FINGER" }, { 12, "Finger 2", "INVTYPE_FINGER" },
  { 13, "Trinket 1", "INVTYPE_TRINKET" }, { 14, "Trinket 2", "INVTYPE_TRINKET" },
  { 15, "Back", "INVTYPE_CLOAK" }, { 16, "Main hand", "INVTYPE_WEAPON" }, { 17, "Off hand", "INVTYPE_SHIELD" },
  { 18, "Ranged", "INVTYPE_RANGED" }, { 19, "Tabard", "INVTYPE_TABARD" },
}

local function buildWorn(content)
  local y = heading(content, -4, "For each slot: the item link the game gives for what you wear, and the slot read from its equip location")
  local found, matched, total = 0, 0, 0
  local entries = {}
  for _, slot in ipairs(SLOTS) do
    local id, label = slot[1], slot[2]
    local okLink, link = callGlobal("worn", "GetInventoryItemLink", "player", id)
    local equip
    if okLink and link then
      local ok, _, _, _, loc = callGlobal("worn", "C_Item.GetItemInfoInstant", link)
      equip = ok and loc or nil
    end
    local line = text(content, 12)
    line:SetPoint("TOPLEFT", 4, y)
    line:SetWidth(WIDTH - 80)
    if okLink and link then
      found = found + 1
      -- Item links carry | codes: the log keeps them as !, the screen draws the link.
      line:SetText(("%d %s: %s  [%s]"):format(id, label, link, show(equip)))
      -- Weapons, shields and ranged items fit slots 16 to 18 under several equip locations.
      local same = equip == slot[3] or (id >= 16 and equip ~= nil)
      total = total + 1
      if same then matched = matched + 1 end
      entries[#entries + 1] = ("%d %s: %s equip %s%s"):format(id, label, (tostring(link):gsub("|", "!")), show(equip),
        same and "" or " (differs from the slot's usual: noted)")
    else
      line:SetText(("%d %s: nothing worn (or no link)"):format(id, label))
      entries[#entries + 1] = ("%d %s: %s"):format(id, label, okLink and "empty" or "call failed")
    end
    y = y - 16
  end
  log("LOOK_WORN", ("%d of %d slots have a link; equip location fits the slot for %d of %d; %s"):format(found, #SLOTS,
    matched, total, table.concat(entries, " / ")))
  content:SetHeight(-y + 10)
end

Look.AddPanel(3, "Effects", "a gradient fill, a circular mask on an icon, a frame that clips its children, and a glow on hover", buildEffects)
Look.AddPanel(4, "Lists", "a ScrollBox with the thin scroll bar and 100 rows, scrolled by wheel and by dragging", buildLists)
Look.AddPanel(5, "Settings", "a page of our own in the game's Options", buildSettings)
Look.AddPanel(6, "Icons", "class and role icons, item icons, quality colours and class colours", buildIcons)
Look.AddPanel(8, "Roll", "a Roll button: does a click's roll go through, and does its line arrive", buildRoll)
Look.AddPanel(9, "Worn", "the item link for each equipment slot you wear, and the slot read from an item's equip location", buildWorn)
