-- Core: the add-on's namespace, its log, its event hub, the practice mode switch and the /bf command.
-- Every file listed in the .toc receives the add-on's name and the shared namespace table.
local ADDON_NAME, ns = ...

local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata

ns.name = ADDON_NAME
ns.version = getMetadata(ADDON_NAME, "Version")

-- The client has C_Item.GetItemInfo and, in WoW Forever, no global GetItemInfo.
function ns.GetItemInfo(item)
  if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(item) end
  if GetItemInfo then return GetItemInfo(item) end
end

-- Names. In WoW Forever a character is "First Last" and the raid roster, chat and master loot show
-- it so, but UnitName returns the first name alone and the last name in its second (realm) slot
-- (seen in game, #183). Every use of a unit's name goes through here.
local function spaced(name) return type(name) == "string" and name:find(" ", 1, true) ~= nil end

-- The full name of a unit ("First Last"), or its first name alone when the game gives no more.
function ns.UnitName(unit)
  local first, last = UnitName(unit)
  if not first then return nil end
  if type(last) == "string" and last ~= "" then return first .. " " .. last end
  if spaced(first) then return first end
  local full = GetUnitName and GetUnitName(unit, true)
  if spaced(full) then return full end
  return first
end

-- The player's own full name.
function ns.PlayerName() return ns.UnitName("player") end

-- Whether the name is the player's own: their full name, or (what an old saved record holds) their
-- first name alone.
function ns.IsPlayer(name)
  if not name then return false end
  local mine = ns.PlayerName()
  return name == mine or (not spaced(name) and mine ~= nil and mine:sub(1, #name + 1) == name .. " ")
end

-- The name with the player's first name alone made full: an operation saved before the full name
-- was known holds the first name as its sender or author, which the site refuses.
function ns.FullSelf(name)
  if name and not spaced(name) and ns.IsPlayer(name) then return ns.PlayerName() end
  return name
end

function ns.Print(text)
  print("|cff33ff99Bureaucracy:|r " .. text)
end

-- The log: the last 50 things the add-on noted that need no chat line, kept for this session
-- only and printed by /bf log, oldest first.
local LOG_SIZE = 50
ns.log = {}

function ns.Log(text)
  table.insert(ns.log, { at = time(), text = text })
  if #ns.log > LOG_SIZE then table.remove(ns.log, 1) end
end

local function printLog()
  if #ns.log == 0 then
    ns.Print("nothing has been logged this session.")
    return
  end
  for _, entry in ipairs(ns.log) do
    ns.Print(date("%H:%M:%S", entry.at) .. " " .. entry.text)
  end
end

-- Modules call ns.On(event, handler) to hear a game event; handlers get the event's arguments.
local handlers = {}
local frame = CreateFrame("Frame")

function ns.On(event, handler)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], handler)
end

-- ns.Fire(event, ...) runs the handlers of an event, as the game does; a Test drop (#108) opens and
-- closes its made-up loot window with it.
function ns.Fire(event, ...)
  for _, handler in ipairs(handlers[event] or {}) do
    handler(...)
  end
end

frame:SetScript("OnEvent", function(_, event, ...) ns.Fire(event, ...) end)

ns.On("ADDON_LOADED", function(name)
  if name ~= ADDON_NAME then return end
  BureaucracyForeverDB = BureaucracyForeverDB or {}
  ns.db = BureaucracyForeverDB
end)

-- Practice mode (#17): hand-outs are real, but their awards are marked practice and never reach the
-- guild site. Saved, so a /reload keeps it; every login turns it off, so a practice mode left on
-- can't mark a real raid's awards.
local PRACTICE_ON = "Practice mode on: reserves are made up, and nothing is sent to the guild site."

function ns.Practice()
  return ns.db ~= nil and ns.db.practice == true
end

-- Turns practice mode on or off and says so in chat. It applies to the next hand-out: awards
-- already made keep their mark.
function ns.SetPractice(on)
  ns.db.practice = on and true or nil
  ns.Print(on and PRACTICE_ON or "Practice mode off.")
  if not on then
    ns.OutsideHandout.DropPractice()
    ns.TestDrop.Close() -- a Test drop's awards are practice ones: it ends with practice mode
  end
  ns.Notice.CheckMasterLoot()
  ns.Window.Refresh()
end

ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin)
  if not isInitialLogin then return end
  ns.db.practice = nil
  ns.TestDrop.Close()
  ns.Window.Refresh()
end)

SLASH_BUREAUCRACYFOREVER1 = "/bf"
SlashCmdList.BUREAUCRACYFOREVER = function(input)
  local command = strtrim(input or ""):lower()
  if command == "" then
    ns.Window.Toggle()
  elseif command == "version" then
    ns.Print("version " .. tostring(ns.version) .. ".")
  elseif command == "minimap" then
    ns.Minimap.Show(not ns.Minimap.IsShown())
    ns.Window.Refresh() -- Settings' toggle follows it
  elseif command == "log" then
    printLog()
  elseif command == "practice" then
    ns.SetPractice(not ns.Practice())
  elseif command == "testdrop" then
    -- The made-up drop to practise on. TestDrop.Open says itself when the game's loot window is open.
    local _, why = ns.TestDrop.Open()
    if why == "not practice" then ns.Print("Test drop needs practice mode: type /bf practice first.") end
  else
    ns.Print("type /bf to open or close the window, /bf version for the version,"
      .. " /bf minimap to show or hide the minimap button, /bf log for the add-on's log,"
      .. " /bf practice to turn practice mode on or off,"
      .. " /bf testdrop for a made-up drop to practise on in practice mode.")
  end
end
