-- A stand-in for the WoW Forever client, so the add-on can be tested outside the game.
-- It fakes only the game calls the add-on uses, as simple recording fakes. Facts it copies
-- from the beta (robpaolella/bureaucracy-forever-addon#3): Lua 5.1, files run in .toc order
-- with (add-on name, namespace), and a chat line sent with no click or typed command behind
-- it (from a timer or an event) is blocked with ADDON_ACTION_BLOCKED.
-- Later tasks extend it as they need more of the game.
local wow = {}

local ADDON_DIR = "."
local TOC = "BureaucracyForever.toc"

-- The .toc's metadata ("## Key: value" lines) and its files, in order.
function wow.readToc()
  local metadata, files = {}, {}
  for line in io.lines(ADDON_DIR .. "/" .. TOC) do
    local key, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
    if key then
      metadata[key] = value
    elseif line:match("%S") and not line:match("^#") then
      files[#files + 1] = (line:gsub("%s+$", ""))
    end
  end
  return metadata, files
end

-- Frame templates the game has shown it has (the officer's error log, #55). Add one only once
-- the game confirms it. The add-on's own frames use none.
wow.knownTemplates = {}

local frames, timers, now, hardwareEvent
local newFrame

local function protected(name, fn)
  return function(...)
    if not hardwareEvent then
      wow.blocked[#wow.blocked + 1] = name
      wow.fire("ADDON_ACTION_BLOCKED", wow.addonName, name)
      return
    end
    return fn(...)
  end
end

-- A frame, region or widget. It keeps what the add-on sets on it (shown, size, anchor, scripts,
-- text, text colour, letter limit); the other calls it makes are quiet no-ops, because the stand-in
-- draws nothing.
-- Fields the game's templates add (such as TitleText) are not faked: the add-on checks for them.
local frameMethods = {}
local frameMeta = { __index = frameMethods }
for _, name in ipairs({
  "SetMovable", "EnableMouse", "SetClampedToScreen", "RegisterForDrag",
  "RegisterForClicks", "SetAllPoints",
  "EnableMouseWheel", "SetMultiLine", "SetAutoFocus", "SetTextInsets",
  -- The toolkit's (#226, design/212-addon-look/DESIGN.md) that tests don't read.
  "SetNonSpaceWrap", "SetHighlightColor", "SetCursorPosition", "SetToplevel", "Raise",
  "EnableKeyboard", "SetPropagateKeyboardInput", "SetHitRectInsets", "SetSnapToPixelGrid",
  "SetTexelSnappingBias", "SetBlendMode",
}) do
  frameMethods[name] = function() end
end

function frameMethods.RegisterEvent(self, event) self.events[event] = true end
function frameMethods.UnregisterEvent(self, event) self.events[event] = nil end
function frameMethods.SetScript(self, name, fn) self.scripts[name] = fn end
function frameMethods.HookScript(self, name, fn)
  self.hooks = self.hooks or {}
  self.hooks[name] = self.hooks[name] or {}
  table.insert(self.hooks[name], fn)
end
-- A line of text is one line high and 6 pixels a character wide; a scroll frame scrolls as far
-- as its child is taller.
-- Text with a width wraps (unless SetWordWrap(false), which cuts it to one line): 6 pixels a
-- character, escapes (colours, links, textures) counted by what they show, 12 pixels a line.
local function shownLength(text)
  text = text:gsub("|T.-|t", "XX"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|H.-|h", ""):gsub("|h", "")
  text = text:gsub("|r", ""):gsub("||", "|")
  return #text
end
-- A text whose SetFont returned false has no font until SetFont is called again (assumed: a width
-- of 0 is what the game showed on the first page drawn), and while wow.state.unmeasurable is set
-- no text measures (a text not drawn yet).
-- A text anchored to a frame other than its own parent, which has no place of its own yet, measures 0
-- (assumed: the game's measure of a text whose anchor can't be resolved; the cause of #301).
function frameMethods.GetStringWidth(self)
  if self.fontMissing or wow.state.unmeasurable then return 0 end
  for _, p in ipairs(self.points or {}) do
    local to = p.relativeTo
    if to and to ~= self.parent and #(to.points or {}) == 0 then return 0 end
  end
  return shownLength(self.text or "") * 6
end
function frameMethods.SetSpacing(self, spacing) self.spacing = spacing end
function frameMethods.GetSpacing(self) return self.spacing or 0 end
function frameMethods.GetStringHeight(self)
  local lines = 0
  for part in ((self.text or "") .. "\n"):gmatch("(.-)\n") do
    local width = self.width
    if self.wordWrap == false or not width or width <= 0 then
      lines = lines + 1
    else
      lines = lines + math.max(1, math.ceil(shownLength(part) * 6 / width))
    end
  end
  return lines * 12
end
function frameMethods.SetWordWrap(self, on) self.wordWrap = on end
function frameMethods.SetMaxLines(self, n) self.maxLines = n end
function frameMethods.SetScrollChild(self, child) self.scrollChild = child end
function frameMethods.SetVerticalScroll(self, offset) self.verticalScroll = offset end
function frameMethods.GetVerticalScroll(self) return self.verticalScroll or 0 end
function frameMethods.GetScript(self, name) return self.scripts[name] end
function frameMethods.SetTexture(self, texture) self.texture = texture end
function frameMethods.SetAtlas(self, atlas) self.atlas = atlas end
function frameMethods.GetParent(self) return self.parent end
function frameMethods.SetID(self, id) self.id = id end
function frameMethods.GetID(self) return self.id end
function frameMethods.SetText(self, text) self.text = text end
function frameMethods.SetTextColor(self, r, g, b) self.textColor = { r, g, b } end
function frameMethods.SetMaxLetters(self, n) self.maxLetters = n end
function frameMethods.GetText(self) return self.text end
-- A change of size runs OnSizeChanged, and then its hooks, with the new size, as in the game.
local function resized(self, w, h)
  local changed = w ~= self.width or h ~= self.height
  self.width, self.height = w, h
  if not changed then return end
  if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end
  for _, hook in ipairs((self.hooks or {}).OnSizeChanged or {}) do hook(self, w, h) end
end
function frameMethods.SetSize(self, w, h) resized(self, w, h) end
function frameMethods.SetWidth(self, w) resized(self, w, self.height) end
function frameMethods.SetHeight(self, h) resized(self, self.width, h) end
function frameMethods.GetWidth(self) return self.width or 0 end
function frameMethods.GetHeight(self) return self.height or 0 end
function frameMethods.GetEffectiveScale() return 1 end
function frameMethods.SetFrameStrata(self, strata) self.strata = strata end
function frameMethods.GetFrameLevel(self) return self.level or 1 end
function frameMethods.SetFrameLevel(self, level) self.level = level end
function frameMethods.ClearAllPoints(self) self.points = {} end
function frameMethods.SetPoint(self, point, relativeTo, relativePoint, x, y)
  if type(relativeTo) == "number" then
    relativeTo, relativePoint, x, y = nil, nil, relativeTo, relativePoint
  end
  if type(relativePoint) == "number" then x, y, relativePoint = relativePoint, x, nil end
  self.points[#self.points + 1] =
    { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x or 0, y = y or 0 }
  -- A frame centred on the screen or a widget keeps a centre the tests can read and move.
  if point == "CENTER" and #self.points == 1 and relativeTo and relativeTo.GetCenter then
    local cx, cy = relativeTo:GetCenter()
    if cx then self.center = { cx + (x or 0), cy + (y or 0) } end
  end
end
function frameMethods.GetCenter(self)
  if self.center then return self.center[1], self.center[2] end
end
function frameMethods.Show(self)
  if self.shown then return end
  self.shown = true
  if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function frameMethods.Hide(self)
  if not self.shown then return end
  self.shown = false
  if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function frameMethods.IsShown(self) return self.shown end
-- Like the game, a font name it doesn't have is an error. The game has confirmed none yet.
local KNOWN_FONTS = {}
function frameMethods.CreateFontString(parent, _, _, font)
  if font and not KNOWN_FONTS[font] then
    error("CreateFontString(): Couldn't find inherited node '" .. font .. "'", 2)
  end
  return newFrame("FontString", nil, parent)
end
function frameMethods.CreateTexture(_, _, layer, _, sublevel)
  local texture = newFrame()
  texture.layer, texture.sublevel = layer, sublevel
  return texture
end
function frameMethods.SetColorTexture(self, r, g, b, a) self.color = { r, g, b, a } end
-- The drawing calls the toolkit makes (#226), each kept for the tests: a texture's tint, the part of
-- its image it shows, its layer and turn; a frame's scale, opacity, clipping and masks.
function frameMethods.SetVertexColor(self, r, g, b, a) self.vertexColor = { r, g, b, a or 1 } end
function frameMethods.SetTexCoord(self, ...) self.texCoord = { ... } end
function frameMethods.SetDrawLayer(self, layer, sublevel) self.layer, self.sublevel = layer, sublevel end
function frameMethods.SetRotation(self, radians) self.rotation = radians end
function frameMethods.SetDesaturated(self, on) self.desaturated = on end
function frameMethods.SetGradient(self, orientation, from, to) self.gradient = { orientation, from, to } end
function frameMethods.SetScale(self, scale) self.scale = scale end
function frameMethods.GetScale(self) return self.scale or 1 end
function frameMethods.SetAlpha(self, alpha) self.alpha = alpha end
function frameMethods.GetAlpha(self) return self.alpha or 1 end
function frameMethods.SetClipsChildren(self, on) self.clips = on end
function frameMethods.CreateMaskTexture(self) return newFrame("MaskTexture", nil, self) end
function frameMethods.AddMaskTexture(self, mask)
  self.masks = self.masks or {}
  self.masks[#self.masks + 1] = mask
end
function frameMethods.RemoveMaskTexture(self, mask)
  for i, m in ipairs(self.masks or {}) do
    if m == mask then table.remove(self.masks, i) break end
  end
end
function frameMethods.SetJustifyH(self, justify) self.justifyH = justify end
function frameMethods.SetJustifyV(self, justify) self.justifyV = justify end
-- The mouse is over a frame while wow.state.mouseOver is that frame.
function frameMethods.IsMouseOver(self) return wow.state.mouseOver == self end
-- A font file the add-on ships loads the first time it's used in a session: that SetFont returns
-- false (BF Probe v7 part one), every later one true (assumed); with wow.state.fontsStuck, never. The
-- game's own fonts are always loaded.
function frameMethods.SetFont(self, file, size, flags)
  self.font = { file = file, size = size, flags = flags }
  self.fontMissing = false
  if not file:find("^Interface\\AddOns\\") then return true end
  if wow.fontsLoaded[file] and not wow.state.fontsStuck then return true end
  wow.fontsLoaded[file] = true
  self.fontMissing = true
  return false
end
function frameMethods.GetFont(self)
  if self.font then return self.font.file, self.font.size, self.font.flags end
end
function frameMethods.SetShown(self, on)
  if on then self:Show() else self:Hide() end
end
function frameMethods.SetEnabled(self, on)
  if on then self:Enable() else self:Disable() end
end
-- A button is enabled until Disable.
function frameMethods.Enable(self) self.disabled = false end
function frameMethods.SetMotionScriptsWhileDisabled(self, on) self.motionWhileDisabled = on end
function frameMethods.Disable(self) self.disabled = true end
function frameMethods.IsEnabled(self) return not self.disabled end
-- An edit box keeps whether it has the keyboard and whether its text is selected.
function frameMethods.SetFocus(self) self.focused = true end
function frameMethods.ClearFocus(self) self.focused, self.highlighted = false, false end
function frameMethods.HighlightText(self) self.highlighted = true end
function frameMethods.StartMoving(self) self.moving = true end
function frameMethods.StopMovingOrSizing(self) self.moving = false end

-- Every frame and text made so far (the tests walk them).
function wow.allFrames() return frames end

newFrame = function(kind, name, parent, template)
  local frame = setmetatable({
    events = {}, scripts = {}, points = {}, shown = true, kind = kind, name = name, parent = parent,
    template = template,
  }, frameMeta)
  if name then _G[name] = frame end
  frames[#frames + 1] = frame
  return frame
end

local function installGlobals(metadata)
  _G.print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    wow.printed[#wow.printed + 1] = table.concat(parts, " ")
  end
  _G.strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
  _G.date = os.date
  _G.time = function() return wow.state.time end
  _G.GetTime = function() return now end
  _G.CreateFrame = function(kind, name, parent, template)
    -- Like the game, a template it doesn't have is an error that stops the add-on loading.
    if template and not wow.knownTemplates[template] then
      error("CreateFrame(): Couldn't find inherited node '" .. template .. "'", 2)
    end
    return newFrame(kind, name, parent, template)
  end
  -- The screen, the minimap and the tooltip: wow.state.screen sets the screen's size.
  _G.UIParent = newFrame("Frame", "UIParent")
  _G.UIParent.GetWidth = function() return wow.state.screen.width end
  _G.UIParent.GetHeight = function() return wow.state.screen.height end
  _G.UIParent.center = { wow.state.screen.width / 2, wow.state.screen.height / 2 }
  _G.Minimap = newFrame("Frame", "Minimap")
  _G.Minimap.width, _G.Minimap.center = 140, { 1300, 800 }
  _G.UISpecialFrames = {}
  _G.UIMenus = {}
  _G.GetCursorPosition = function() return wow.state.cursor[1], wow.state.cursor[2] end
  -- The tooltip records the lines the add-on gave it, and whether it is showing.
  _G.GameTooltip = newFrame("GameTooltip", "GameTooltip")
  _G.GameTooltip.lines, _G.GameTooltip.shown = {}, false
  _G.GameTooltip.SetOwner = function(self, owner) self.owner, self.lines = owner, {} end
  -- The item link tooltip (a clicked link in chat) is a tooltip of the same kind.
  _G.ItemRefTooltip = newFrame("GameTooltip", "ItemRefTooltip")
  for _, tooltip in ipairs({ _G.GameTooltip, _G.ItemRefTooltip }) do
    tooltip.GetItem = function(self) return self.item and "Item", self.item end
  end
  _G.ItemRefTooltip.lines = {}
  -- Showing a link fills the tooltip as the game does: the item scripts run once it holds the item.
  _G.GameTooltip.SetHyperlink = function(self, link)
    self.link, self.item = link, link
    -- The game's first line is the item's whole name (a bare id has none until the game knows it).
    self.lines = { link:match("%[(.-)%]") }
    for _, event in ipairs({ "OnTooltipCleared", "OnTooltipSetItem" }) do
      for _, fn in ipairs(self.hooks and self.hooks[event] or {}) do fn(self) end
    end
  end
  _G.GameTooltip.AddLine = function(self, text) self.lines[#self.lines + 1] = text end
  _G.ItemRefTooltip.AddLine = _G.GameTooltip.AddLine
  _G.SlashCmdList = {}
  _G.C_AddOns = {
    GetAddOnMetadata = function(name, key)
      if name == wow.addonName then return metadata[key] end
    end,
  }

  _G.C_Timer = {
    After = function(seconds, callback)
      timers[#timers + 1] = { at = now + seconds, callback = callback }
    end,
  }

  -- The game's add-on limits, as wow.state.limits[name] = true (names from the beta, #3). The
  -- numbers are the stand-in's own: the add-on must look them up by name. A test may have set
  -- other parts of Enum before the start.
  _G.Enum = _G.Enum or {}
  _G.Enum.AddOnRestrictionType = { Combat = 0, Map = 1, Encounter = 2, Chat = 3 }
  _G.Enum.SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, GeneralError = 9 }
  _G.C_RestrictedActions = {
    IsAddOnRestrictionActive = function(value)
      for name, v in pairs(_G.Enum.AddOnRestrictionType) do
        if v == value then return wow.state.limits[name] or false end
      end
      return false
    end,
  }

  -- Chat: lines the add-on sent, hidden add-on messages, the chat log switch. In chat lockdown
  -- a line is blocked even from a click.
  local function sendChat(text, channel, _, target)
    if wow.state.chatLockdown then
      wow.blocked[#wow.blocked + 1] = "SendChatMessage"
      wow.fire("ADDON_ACTION_BLOCKED", wow.addonName, "SendChatMessage")
      return
    end
    wow.sent[#wow.sent + 1] = { text = text, channel = channel, target = target }
  end
  _G.SendChatMessage = protected("SendChatMessage", sendChat)
  _G.C_ChatInfo = {
    SendChatMessage = protected("SendChatMessage", sendChat),
    -- wow.state.sendResult, when set, is what the game returns instead, and nothing is sent;
    -- wow.state.guildSendResult does so for the GUILD channel alone.
    SendAddonMessage = function(prefix, text, channel, target)
      if wow.state.sendResult then return wow.state.sendResult end
      if channel == "GUILD" and wow.state.guildSendResult then return wow.state.guildSendResult end
      -- Presence (#243) is sent by every copy at login, which the other specs don't look at: the
      -- add-on's own, with its version (0.0.0-dev here), is kept in wow.presenceMessages unless
      -- wow.state.presenceShown is set.
      local own = prefix == "BFSESS1" and text:find("^P;[01];0%.0%.0%-dev$") and not wow.state.presenceShown
      local list = own and wow.presenceMessages or wow.addonMessages
      list[#list + 1] = { prefix = prefix, text = text, channel = channel, target = target }
      return _G.Enum.SendAddonMessageResult.Success
    end,
    RegisterAddonMessagePrefix = function(prefix)
      wow.prefixes[#wow.prefixes + 1] = prefix
      return 0
    end,
    InChatMessagingLockdown = function() return wow.state.chatLockdown end,
  }
  -- The game's chat window and a reload, recorded (wow.reloads counts the reloads
  -- the add-on asked for; a reload from a timer is blocked like any protected call).
  local function addMessage(_, text) wow.printed[#wow.printed + 1] = tostring(text) end
  _G.DEFAULT_CHAT_FRAME = { AddMessage = addMessage }
  wow.reloads = 0
  _G.InCombatLockdown = function() return wow.state.combat == true end
  _G.ReloadUI = protected("ReloadUI", function() wow.reloads = wow.reloads + 1 end)
  _G.LoggingChat = function(on)
    if on ~= nil then wow.state.chatLog = on end
    return wow.state.chatLog
  end

  -- The loot window, as set by wow.openLoot.
  local function slot(i) return wow.state.loot[i] or {} end
  _G.GetNumLootItems = function() return #wow.state.loot end
  _G.GetLootSlotInfo = function(i)
    local s = slot(i)
    return s.texture, s.name, s.quantity or 1, nil, s.quality, s.locked or false
  end
  _G.GetLootSlotLink = function(i) return slot(i).link end
  _G.GetLootSourceInfo = function(i)
    local s = slot(i)
    return s.sourceGuid, s.quantity or 1
  end
  _G.GetMasterLootCandidate = function(i, index)
    return (slot(i).candidates or {})[index]
  end
  _G.GiveMasterLoot = function(i, index)
    wow.gives[#wow.gives + 1] = { slot = i, candidate = index }
  end
  -- The game's named error texts for a failed master-loot give (UI_ERROR_MESSAGE). The stand-in's own
  -- words: the add-on matches the names, never the texts (#222).
  _G.ERR_INV_FULL = "Inventory is full."
  _G.ERR_LOOT_MASTER_INV_FULL = "That player's inventory is full."
  _G.ERR_ITEM_MAX_COUNT = "You can't carry any more of these items."
  _G.ERR_LOOT_MASTER_UNIQUE_ITEM = "That player has too many of that item already."
  _G.ERR_LOOT_CANT_LOOT_THAT_NOW = "You can't loot that now."
  -- Whether two units (a token or a name) are the same character.
  _G.UnitIsUnit = function(a, b)
    local function nameOf(u)
      if u == "player" then return wow.state.player end
      local n = tonumber(tostring(u):match("^raid(%d+)$"))
      return n and (wow.state.group or {})[n] or u
    end
    return nameOf(a) == nameOf(b)
  end
  -- As in WoW Forever (#183), UnitName gives the first name and, as its second value, the last name;
  -- GetUnitName(unit, true) gives them joined by a space; UnitFullName gives the first name alone.
  -- wow.state.player and wow.state.group hold full names, as the roster, chat and master loot show them.
  -- The trade partner ("NPC") is wow.state.trade.partner, as the game gives it.
  local function fullOf(unit)
    if unit == nil or unit == "player" then return wow.state.player end
    if unit == "NPC" then return wow.state.trade and wow.state.trade.partner end
    return (wow.state.group or {})[tonumber(unit:match("^party(%d)$")) + 1]
  end
  local function split(full)
    if not full then return nil end
    local first, last = full:match("^(%S+) (.+)$")
    return first or full, last
  end
  _G.UnitName = function(unit) return split(fullOf(unit)) end
  _G.UnitFullName = function(unit) return (split(fullOf(unit))) end
  _G.GetUnitName = function(unit) return fullOf(unit) end
  -- The group: wow.state.group lists its names, the player first; groupIsRaid says if it is a raid.
  -- wow.inParty(fn) runs fn with every raid group in the tests a party instead.
  _G.IsInRaid = function() return not wow.party and wow.state.groupIsRaid or false end
  -- wow.state.inGuild: the player is in a guild.
  _G.IsInGuild = function() return wow.state.inGuild or false end
  -- The guild roster, as wow.state.guild = { { name = "First Last", online = true } }; asking for it is
  -- counted in wow.guildRosterRequests, and a test fires GUILD_ROSTER_UPDATE for the answer.
  _G.GetNumGuildMembers = function() return #(wow.state.guild or {}) end
  _G.GetGuildRosterInfo = function(i)
    local member = (wow.state.guild or {})[i]
    if not member then return nil end
    return member.name, "Member", 3, 60, "Warrior", "", "", "", member.online or false
  end
  _G.C_GuildInfo = { GuildRoster = function() wow.guildRosterRequests = wow.guildRosterRequests + 1 end }
  -- wow.state.formed: a group formed by an invite sent while not in one (#211), the player alone in it.
  _G.IsInGroup = function()
    return wow.state.groupIsRaid or #(wow.state.group or {}) > 1 or wow.state.formed or false
  end
  -- wow.state.shift: the Shift key is held.
  _G.IsShiftKeyDown = function() return wow.state.shift or false end
  -- Raid rights, as wow.state.leader and wow.state.assistant (the player's own); the group
  -- leader's name, as wow.state.groupLeader, for anyone.
  local function leads(name)
    return name ~= nil and (name == wow.state.groupLeader or (name == wow.state.player and wow.state.leader))
  end
  _G.UnitIsGroupLeader = function(unit) return leads(fullOf(unit)) or false end
  _G.UnitIsGroupAssistant = function() return wow.state.assistant or false end
  -- A hidden value, as the game gives add-ons in a boss fight: pass wow.secret as an event argument.
  wow.secret = {}
  _G.issecretvalue = function(value) return value == wow.secret end
  _G.GetNumGroupMembers = function() return #(wow.state.group or {}) end
  -- A raid member's name, rank (2 for the leader) and, as the 8th value, whether they are online;
  -- wow.state.offline = { name = true } sets a member offline.
  _G.GetRaidRosterInfo = function(i)
    local name = (wow.state.group or {})[i]
    return name, leads(name) and 2 or 0, 1, 60, "", "", "", not (wow.state.offline or {})[name], false
  end
  _G.UnitIsConnected = function(unit)
    return not (wow.state.offline or {})[fullOf(unit)]
  end
  -- Item facts the game knows, as wow.state.items[id] = { name, link, icon, equip, class, subclass,
  -- lines (its tooltip's lines after its name) }; wow.state.typed[id] = { equip, class, subclass } for an
  -- item whose type the game gives at once but whose data it doesn't have yet.
  -- The WoW Forever client has no global GetItemInfo, only C_Item.GetItemInfo.
  _G.C_Item = {
    GetItemInfo = function(id)
      local item = wow.state.items[id]
      if not item then return nil end
      return item.name, item.link, 4, 0, 0, "", "", 1, "", item.icon
    end,
    -- A bag copy's own id, from an item location (as assumed for WoW Forever, #221).
    GetItemGUID = function(location)
      local item = wow.bagItem(location.bag, location.slot)
      return item and item.guid or nil
    end,
    -- An item's id, type, subtype and equip location, from its id or link: the equip location is
    -- wow.state.items[id].equip, nil for an item it doesn't know.
    GetItemInfoInstant = function(item)
      local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
      local known = id and (wow.state.items[id] or (wow.state.typed or {})[id])
      if not known then return nil end
      return id, "", "", known.equip or "", known.icon, known.class, known.subclass
    end,
  }
  -- What the player wears, as wow.state.worn[slot] = an item link (slots 1 to 19).
  _G.GetInventoryItemLink = function(unit, index)
    if unit ~= "player" then return nil end
    return (wow.state.worn or {})[index]
  end

  -- The player's bags, as wow.state.bags[bag] = { size, [slot] = { id, link, guid, trade, lines,
  -- quality } } (bags 0 to NUM_BAG_SLOTS): guid is the copy's id (nil for none), trade the text of its
  -- trade-time tooltip line (nil for none), lines any other tooltip lines, quality the slot's quality;
  -- wow.state.noTooltip makes the tooltip call give nothing. wow.state.bagsUnread makes every bag
  -- read as size 0, as the game's may at login before the bags have loaded.
  _G.NUM_BAG_SLOTS = 4
  _G.C_Container = {
    GetContainerNumSlots = function(bag)
      if wow.state.bagsUnread then return 0 end
      return (wow.state.bags[bag] or {}).size or 0
    end,
    GetContainerItemInfo = function(bag, index)
      local item = wow.bagItem(bag, index)
      if item then
        -- wow.state.noLock: the game gives no lock state (Trade's ASSUMPTION 3 fails).
        local locked = not wow.state.noLock and (item.locked or false) or nil
        return { itemID = item.id, hyperlink = item.link, stackCount = 1, isLocked = locked,
          quality = item.quality }
      end
    end,
    -- Picks the bag item up onto the cursor (wow.state.cursorItem = { bag, slot }).
    PickupContainerItem = function(bag, index)
      if wow.bagItem(bag, index) and not wow.state.cursorItem then
        wow.state.cursorItem = { bag = bag, slot = index }
      end
    end,
  }
  _G.CursorHasItem = function() return wow.state.cursorItem ~= nil end
  _G.ClearCursor = function() wow.state.cursorItem = nil end
  -- The trade window, open while wow.state.trade = { partner, slots = { [i] = { bag, slot } } }:
  -- clicking a trade slot with an item on the cursor puts it there, locked in its bag slot, unless
  -- wow.state.tradeRefuses (the game refuses it: the item stays on the cursor).
  _G.ClickTradeButton = function(i)
    local held = wow.state.cursorItem
    if not (wow.state.trade and held) or wow.state.tradeRefuses then return end
    wow.state.cursorItem = nil
    wow.tradePut(i, held.bag, held.slot)
  end
  _G.GetTradePlayerItemLink = function(i)
    local s = wow.state.trade and wow.state.trade.slots[i]
    local item = s and wow.bagItem(s.bag, s.slot)
    return item and item.link
  end
  _G.GetTradeTargetItemLink = function() return nil end

  _G.BIND_TRADE_TIME_REMAINING =
    "You may trade this item with players that were also eligible to loot this item for the next %s."
  -- The player's class, as wow.state.class = { "Shaman", "SHAMAN" }; nil when unset.
  _G.UnitClass = function(unit)
    local class = unit == "player" and wow.state.class
    if not class then return nil end
    return class[1], class[2]
  end
  _G.ITEM_CLASSES_ALLOWED = "Classes: %s"
  _G.C_TooltipInfo = {
    -- An item's tooltip by its id: its name, then its lines; nothing for an item it doesn't know.
    GetItemByID = function(id)
      local item = wow.state.items[id]
      if not item then return nil end
      local lines = { { leftText = item.name } }
      for _, text in ipairs(item.lines or {}) do lines[#lines + 1] = { leftText = text } end
      return { lines = lines }
    end,
    GetBagItem = function(bag, index)
      local item = wow.bagItem(bag, index)
      if not item or wow.state.noTooltip then return nil end
      local lines = { { leftText = item.link } }
      for _, text in ipairs(item.lines or {}) do lines[#lines + 1] = { leftText = text } end
      if item.trade then lines[#lines + 1] = { leftText = item.trade } end
      return { lines = lines }
    end,
  }
  _G.ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, index) return { bag = bag, slot = index } end,
  }
  _G.GetLootThreshold = function() return wow.state.lootThreshold end
  -- The loot method, as wow.state.lootMethod = { method, partyIndex, raidIndex } (index 0: the player).
  -- Invites (BF Probe v7 part two, #211): each is recorded in wow.invites, from a click, a timer or
  -- an event alike; one sent while not in a group forms the group at once, the player leading it, and
  -- sets Group Loot. Making the party a raid is recorded in wow.converts; 0.3 s later the group is a
  -- raid, with GROUP_ROSTER_UPDATE, unless wow.state.convertRefused (the game refuses it).
  _G.C_PartyInfo = {
    GetLootMethod = function()
      local m = wow.state.lootMethod
      return m[1], m[2], m[3]
    end,
    -- Records the call in wow.lootSets as { method, name }; the game then changes the method and says
    -- so, unless wow.state.lootSetRefused (it does nothing); set it to nil for a game without it.
    SetLootMethod = function(method, name)
      wow.lootSets[#wow.lootSets + 1] = { method, name }
      if wow.state.lootSetRefused then return end
      wow.state.lootMethod = { "master", 0, 0 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
    end,
    InviteUnit = function(name)
      wow.invites[#wow.invites + 1] = name
      if not _G.IsInGroup() then
        wow.state.formed, wow.state.leader = true, true
        wow.state.group = wow.state.group or { wow.state.player }
        wow.state.lootMethod = { "group", 0, 0 }
      end
    end,
    ConvertToRaid = function()
      wow.converts = wow.converts + 1
      if wow.state.convertRefused then return end
      _G.C_Timer.After(0.3, function()
        wow.state.groupIsRaid = true
        wow.fire("GROUP_ROSTER_UPDATE")
      end)
    end,
  }

  -- Where the player is, as set by wow.state.instance: name, type ("none", "party", "raid")
  -- and id, the 8th value.
  _G.GetInstanceInfo = function()
    local i = wow.state.instance
    return i.name, i.type, 0, "", 40, 0, false, i.id
  end
end

-- Starts the game with the add-on installed: runs its files in .toc order, then fires
-- ADDON_LOADED. options.saved holds SavedVariables from an earlier session; options.screen
-- ({ width, height }) sets the screen's size; options.inbox is what the helper's Inbox.lua
-- defines (BureaucracyLootInbox), or the shipped placeholder when absent.
function wow.inParty(fn)
  wow.party = true
  local ok, err = pcall(fn)
  wow.party = false
  if not ok then error(err, 0) end
end

-- The text pieces under root that draw over one another or past their frame's right edge, as
-- strings. Only text pinned by its TOPLEFT or TOPRIGHT to a frame is measured (its width is its
-- set width, or the text's own); text pinned elsewhere is left to the tests that place it.
function wow.overlaps(root)
  local function visible(frame)
    while frame do
      if not frame.shown then return false end
      if frame == root then return true end
      frame = frame.parent
    end
    return false
  end
  local groups, order, found = {}, {}, {}
  for _, frame in ipairs(frames) do
    local point = frame.kind == "FontString" and frame.points[1]
    if point and #frame.points == 1 and (frame.text or "") ~= "" and visible(frame)
      and (point.point == "TOPLEFT" or point.point == "TOPRIGHT") then
      local anchor = point.relativeTo or frame.parent
      local w = (frame.width and frame.width > 0) and frame.width or frame:GetStringWidth()
      local left = point.x
      if point.point == "TOPRIGHT" then left = (anchor.width or 0) + point.x - w end
      local piece = { text = frame.text, left = left, top = -point.y, w = w, h = frame:GetStringHeight() }
      if not groups[anchor] then groups[anchor], order[#order + 1] = {}, anchor end
      table.insert(groups[anchor], piece)
      if anchor.width and anchor.width > 0 and piece.left + w > anchor.width + 0.5 then
        found[#found + 1] = "past the right edge: " .. piece.text
      end
    end
  end
  for _, anchor in ipairs(order) do
    local list = groups[anchor]
    for i = 1, #list do
      for j = i + 1, #list do
        local a, b = list[i], list[j]
        local across = a.left < b.left + b.w and b.left < a.left + a.w
        if across and a.top < b.top + b.h and b.top < a.top + a.h then
          found[#found + 1] = "overlap: " .. a.text .. " | " .. b.text
        end
      end
    end
  end
  return found
end

function wow.start(options)
  options = options or {}
  frames, timers, now, hardwareEvent = {}, {}, 0, false
  wow.printed, wow.sent, wow.addonMessages, wow.gives, wow.blocked = {}, {}, {}, {}, {}
  wow.prefixes, wow.fontsLoaded, wow.invites, wow.converts = {}, {}, {}, 0
  wow.lootSets = {}
  wow.guildRosterRequests, wow.presenceMessages = 0, {}
  wow.state = { loot = {}, lootThreshold = 2, lootMethod = { "group", 0, 0 }, player = "Masterlooter",
    chatLog = false, chatLockdown = false, limits = {},
    items = {}, screen = options.screen or { width = 1920, height = 1080 }, cursor = { 0, 0 },
    time = 1792000000, instance = { name = "Eastern Kingdoms", type = "none", id = 0 },
    bags = { [0] = { size = 16 } } }
  local metadata, files = wow.readToc()
  wow.addonName = TOC:gsub("%.toc$", "")
  installGlobals(metadata)
  -- Each start is a fresh session: only the saved data passed in survives from before.
  for name in (metadata.SavedVariables or ""):gmatch("[^,%s]+") do _G[name] = nil end
  for name, value in pairs(options.saved or {}) do _G[name] = value end
  _G.BureaucracyLootInbox = nil
  wow.ns = {}
  for _, file in ipairs(files) do
    if file == "Inbox.lua" and options.inbox ~= nil then
      _G.BureaucracyLootInbox = options.inbox
    else
      local chunk = assert(loadfile(ADDON_DIR .. "/" .. file:gsub("\\", "/")))
      chunk(wow.addonName, wow.ns)
    end
  end
  wow.fire("ADDON_LOADED", wow.addonName)
  return wow.ns
end

-- The item in a bag slot, or nil.
function wow.bagItem(bag, slot)
  if wow.state.bagsUnread then return nil end
  local item = (wow.state.bags[bag] or {})[slot]
  if type(item) == "table" then return item end
end

-- Puts an item in a bag slot (nil empties it) and fires BAG_UPDATE for the bag.
function wow.setBag(bag, slot, item)
  wow.state.bags[bag] = wow.state.bags[bag] or { size = 16 }
  wow.state.bags[bag][slot] = item
  wow.fire("BAG_UPDATE", bag)
end

function wow.fire(event, ...)
  for _, frame in ipairs(frames) do
    if frame.events[event] and frame.scripts.OnEvent then
      frame.scripts.OnEvent(frame, event, ...)
    end
  end
end

-- A click or key press: the only time protected calls such as chat lines are allowed.
function wow.click(fn)
  hardwareEvent = true
  local ok, err = pcall(fn)
  hardwareEvent = false
  if not ok then error(err, 2) end
end

-- The mouse moves onto (script "OnEnter") or off ("OnLeave") a frame: its script, then its hooks. As in
-- the game, a disabled button runs neither unless SetMotionScriptsWhileDisabled(true) (#379). Returns
-- whether they ran.
function wow.hover(frame, script)
  script = script or "OnEnter"
  if frame.disabled and frame.kind == "Button" and not frame.motionWhileDisabled then return false end
  if frame.scripts[script] then frame.scripts[script](frame) end
  for _, hook in ipairs((frame.hooks or {})[script] or {}) do hook(frame) end
  return true
end

-- The nearest frame above frame that cuts off what it holds at its edges: one clipping its children
-- (SetClipsChildren) or a scroll frame. In the game a frame held in one draws only inside it and takes
-- clicks only there, whatever its strata (#380). The stand-in has no sizes or places, so a test asks
-- this of a frame that floats past its anchor's edges, such as a menu: nil when nothing cuts it.
function wow.clippedBy(frame)
  local above = frame.parent
  while above do
    if above.clips or above.kind == "ScrollFrame" then return above end
    above = above.parent
  end
end

-- Types a slash command, such as "/bf practice".
function wow.slash(input)
  local command, rest = input:match("^(%S+)%s*(.-)$")
  for key, handler in pairs(_G.SlashCmdList) do
    for i = 1, 9 do
      local alias = _G["SLASH_" .. key .. i]
      if alias == nil then break end
      if alias:lower() == command:lower() then
        return wow.click(function() handler(rest) end)
      end
    end
  end
  error("no slash command " .. command)
end

-- The Esc key, as the game's own handles it: it hides the open frames named in UIMenus and stops
-- there; with none open, it hides the open frames named in UISpecialFrames.
function wow.escape()
  for _, list in ipairs({ _G.UIMenus, _G.UISpecialFrames }) do
    local closed = false
    for _, name in ipairs(list) do
      local frame = _G[name]
      if frame and frame:IsShown() then
        frame:Hide()
        closed = true
      end
    end
    if closed then return end
  end
end

-- Moves time forward, running the timers that fall due (never in a hardware event).
function wow.advance(seconds)
  now = now + seconds
  local i = 1
  while i <= #timers do
    if timers[i].at <= now then
      local timer = table.remove(timers, i)
      timer.callback()
    else
      i = i + 1
    end
  end
end

-- Opens a loot window. Each item: { link, name, quality, quantity, candidates = { "First Last" } }.
-- Take all by itself is on unless saved as false (#297). Most specs hand items out themselves, so a
-- corpse opened here turns it off first if the spec hasn't chosen; set wow.state.takeAllDefault to
-- keep the game's default.
function wow.openLoot(items)
  local db = wow.ns and wow.ns.db
  if db and db.takeAllAuto == nil and not wow.state.takeAllDefault then db.takeAllAuto = false end
  wow.state.loot = items
  wow.fire("LOOT_OPENED", false)
end

-- A boss fight starts (true) or ends: like the beta showed, ENCOUNTER_START comes with the
-- Encounter and Chat limits and chat lockdown switching on together, and they switch off the
-- moment the boss dies, with ENCOUNTER_END (a kill of boss 1, "Boss").
function wow.bossFight(on)
  if on then wow.fire("ENCOUNTER_START", 1, "Boss", 0, 5) end
  wow.state.chatLockdown = on
  for _, name in ipairs({ "Encounter", "Chat" }) do
    wow.state.limits[name] = on or nil
    wow.fire("ADDON_RESTRICTION_STATE_CHANGED", _G.Enum.AddOnRestrictionType[name], on and 1 or 0)
  end
  if not on then wow.fire("ENCOUNTER_END", 1, "Boss", 0, 5, 1) end
end

-- Combat starts (true) or ends, with the game's events.
function wow.combat(on)
  wow.state.combat = on
  wow.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

-- The game's error line for a failed action: UI_ERROR_MESSAGE with a code and the text.
function wow.uiError(text)
  wow.fire("UI_ERROR_MESSAGE", 0, text)
end

-- The trade window: a trade with partner opens (as the game gives the name: "First Last", or a first
-- name alone).
function wow.openTrade(partner)
  -- The game's texts, in the stand-in's own words (the add-on matches the names). Set here, not at the
  -- start, so the probe's tests of a client without them still run.
  _G.ERR_TRADE_COMPLETE = "Trade complete."
  _G.ERR_TRADE_NOT_ON_TAPLIST = "You can only trade this item to players who were eligible to loot it."
  wow.state.trade = { partner = partner, slots = {} }
  wow.fire("TRADE_SHOW")
end

-- The player puts a bag item in trade slot i (by hand, or the add-on's click), or takes it out (bag nil).
function wow.tradePut(i, bag, slot)
  local trade = wow.state.trade
  local old = trade.slots[i] and wow.bagItem(trade.slots[i].bag, trade.slots[i].slot)
  if old then old.locked = nil end
  trade.slots[i] = bag and { bag = bag, slot = slot } or nil
  local item = bag and wow.bagItem(bag, slot)
  if item then item.locked = true end
  wow.fire("TRADE_PLAYER_ITEM_CHANGED", i)
end

-- The player (mine) and the partner (theirs) accept, 1, or not, 0.
function wow.tradeAccept(mine, theirs)
  wow.fire("TRADE_ACCEPT_UPDATE", mine, theirs)
end

-- The trade window closes. With traded true, the items in the trade leave the bags first (BAG_UPDATE).
function wow.closeTrade(traded)
  local trade = wow.state.trade
  if traded then
    for _, s in pairs(trade.slots) do wow.setBag(s.bag, s.slot, nil) end
  else
    for _, s in pairs(trade.slots) do
      local item = wow.bagItem(s.bag, s.slot)
      if item then item.locked = nil end
    end
  end
  wow.state.trade = nil
  wow.fire("TRADE_CLOSED")
end

-- Someone joins the group (forming it with the player first, when none), with GROUP_ROSTER_UPDATE.
function wow.join(name)
  wow.state.group = wow.state.group or { wow.state.player }
  table.insert(wow.state.group, name)
  wow.fire("GROUP_ROSTER_UPDATE")
end

-- The group breaks up: the player is alone again, with GROUP_ROSTER_UPDATE.
function wow.disband()
  wow.state.group, wow.state.groupIsRaid, wow.state.formed, wow.state.leader = nil, false, nil, nil
  wow.state.assistant = nil
  wow.fire("GROUP_ROSTER_UPDATE")
end

-- A line from the game in the chat window (CHAT_MSG_SYSTEM), such as a reply to an invite.
function wow.system(text)
  wow.fire("CHAT_MSG_SYSTEM", text)
end

function wow.closeLoot()
  wow.state.loot = {}
  wow.fire("LOOT_CLOSED")
end

return wow
