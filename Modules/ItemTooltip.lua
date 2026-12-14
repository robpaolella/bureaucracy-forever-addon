-- ItemTooltip: the selected raid's reserves on item tooltips anywhere in the game (#15, moved out of
-- the old window's UI.lua by #249). For an item somebody reserved it adds "Bureaucracy reserves" and
-- the hard and soft reserve names: grey when not in the group, ticked once received, "(trial)".
-- Nothing is added for any other item, for a tooltip that isn't an item, or with no raid selected.
local _, ns = ...

local ItemTooltip = {}
ns.ItemTooltip = ItemTooltip

local TICK = "|TInterface\\Buttons\\UI-CheckBox-Check:12|t"
local GREY = "|cff808080%s|r"

local bare = ns.Rules.Bare

-- The characters in the group, by bare name. Out of a group it is the player alone.
local function rosterSet()
  local set = {}
  local function add(name)
    if name then set[bare(name)] = true end
  end
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do add((GetRaidRosterInfo(i))) end
  else
    add(ns.PlayerName())
    for i = 1, GetNumGroupMembers() - 1 do add(ns.UnitName("party" .. i)) end
  end
  return set
end

-- The snapshot's baseline awards and the raid's own, as Rules reads them.
local function allAwards(raidId, snapshot)
  local awards = {}
  for _, a in ipairs(snapshot.awards) do awards[#awards + 1] = a end
  for _, a in ipairs(ns.Raids.Awards(raidId)) do awards[#awards + 1] = a end
  return awards
end

local function holderKey(h)
  return h.user .. "/" .. h.char .. "/" .. h.kind
end

-- An item's holders, as { name, received, absent, trial }, split into hard and soft reserves.
local function holderLists(snapshot, item, awards, roster)
  local received = {}
  local resolved = ns.Rules.Resolve({ item = item, reserves = snapshot.reserves, awards = awards })
  for _, skipped in ipairs(resolved.skipped) do
    if skipped.reason == ns.Rules.RECEIVED then received[holderKey(skipped)] = true end
  end
  local lists = { HR = {}, SR = {} }
  for _, h in ipairs(snapshot.reserves[item] or {}) do
    table.insert(lists[h.kind], {
      name = h.char, trial = h.trial, received = received[holderKey(h)] or false,
      absent = not roster[bare(h.char)],
    })
  end
  return lists.HR, lists.SR
end

-- One name, marked: grey when not in the raid, a tick once the item is received, "(trial)".
local function nameText(holder)
  local text = (holder.name:gsub("|", "||"))
  if holder.absent then text = GREY:format(text) end
  if holder.received then text = text .. " " .. TICK end
  if holder.trial then text = text .. " " .. GREY:format("(trial)") end
  return text
end

-- The names in a list, or the grey word for nobody.
local function namesText(holders, nobody)
  local parts = {}
  for i, holder in ipairs(holders) do parts[i] = nameText(holder) end
  return #parts > 0 and table.concat(parts, ", ") or GREY:format(nobody)
end

local function addReserveLines(tooltip, item)
  local raidId = ns.Selection.Status().activeRaid
  local snapshot = ns.Raids.Get(raidId)
  if not (snapshot and item and snapshot.reserves[item] and #snapshot.reserves[item] > 0) then return end
  local hr, sr = holderLists(snapshot, item, allAwards(raidId, snapshot), rosterSet())
  tooltip:AddLine(" ")
  tooltip:AddLine("Bureaucracy reserves", 1, 0.82, 0)
  tooltip:AddLine("Hard: " .. namesText(hr, "none"), 1, 1, 1, true)
  tooltip:AddLine("Soft: " .. namesText(sr, "none"), 1, 1, 1, true)
  tooltip:Show()
end

-- The client's newer tooltip hook when it has one, else the older item script. Either way
-- a line is added once for each time the tooltip is filled.
local function hookTooltips()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      addReserveLines(tooltip, data and data.id)
    end)
    return
  end
  for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
    tooltip:HookScript("OnTooltipCleared", function(self) self.reservesAdded = nil end)
    tooltip:HookScript("OnTooltipSetItem", function(self)
      if self.reservesAdded then return end
      self.reservesAdded = true
      local _, link = self:GetItem()
      addReserveLines(self, link and tonumber(link:match("item:(%d+)")))
    end)
  end
end

ns.On("ADDON_LOADED", function(name)
  if name ~= ns.name then return end
  hookTooltips()
end)
