-- The add-on runs on the game's Lua 5.1.
std = "lua51"
max_line_length = 110
exclude_files = { ".luarocks", "lua_modules" }

-- Globals the add-on creates: its saved data and its slash command.
globals = { "BureaucracyForeverDB", "SLASH_BUREAUCRACYFOREVER1", "SlashCmdList" }

-- Game functions the add-on calls. Add each new one here as it's first used.
read_globals = {
  "C_AddOns", "C_ChatInfo", "C_Item", "C_Timer", "CreateFrame", "GetAddOnMetadata",
  "GetLootSlotInfo", "GetLootSlotLink", "GetLootSourceInfo", "GetLootThreshold",
  "GetMasterLootCandidate", "GetNumLootItems", "GiveMasterLoot", "LoggingChat",
  "SendChatMessage", "UnitIsUnit", "UnitName", "GetUnitName", "UnitFullName", "strtrim", "date", "time", "GetTime",
  "UIParent", "Minimap", "GameTooltip", "UISpecialFrames", "STANDARD_TEXT_FONT", "UIMenus", "GetCursorPosition", "GetInstanceInfo",
  "GetItemInfo", "IsInRaid", "IsInGroup", "IsInGuild", "GetNumGuildMembers", "GetGuildRosterInfo", "C_GuildInfo", "GuildRoster", "GetNumGroupMembers", "GetRaidRosterInfo", "UnitIsConnected", "ItemRefTooltip",
  "TooltipDataProcessor", "UnitIsGroupLeader", "UnitIsGroupAssistant", "issecretvalue", "Enum", "C_PartyInfo", "C_RestrictedActions",
  "IsShiftKeyDown", "C_Container", "ItemLocation", "NUM_BAG_SLOTS", "InCombatLockdown",
  -- The throwaway probe (spec/probe/BFProbe) calls these.
  "RandomRoll", "GetInventoryItemLink", "C_Texture", "C_ClassColor", "ITEM_QUALITY_COLORS", "RAID_CLASS_COLORS",
  "Settings", "CreateColor", "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil",
  "GetPhysicalScreenSize", "GetBuildInfo", "tinsert",
  "LootSlot", "C_TooltipInfo", "BIND_TRADE_TIME_REMAINING",
  "GetTradePlayerItemLink", "GetTradeTargetItemLink", "GetTradePlayerItemInfo", "ClickTradeButton", "TradeFrame", "LootFrame",
  "CursorHasItem", "ClearCursor", "ERR_TRADE_COMPLETE", "ERR_TRADE_NOT_ON_TAPLIST",
  "UnitClass", "ITEM_CLASSES_ALLOWED",
  "ReloadUI", "DEFAULT_CHAT_FRAME", "ChatFrameUtil", "ChatFrame_AddMessageEventFilter",
  "ChatFrame_RemoveMessageEventFilter", "ChatFrame_RemoveChannel", "ChatEdit_GetLastTellTarget",
  "JoinTemporaryChannel", "LeaveChannelByName", "GetChannelName", "NUM_CHAT_WINDOWS",
  -- The desktop helper's inbox (Inbox.lua), read at load.
  "BureaucracyLootInbox",
}

files["spec"] = { std = "+busted" }
-- The stand-in plays the game, so it sets the game's globals.
files["spec/support/wow.lua"] = { globals = { "_G" } }
