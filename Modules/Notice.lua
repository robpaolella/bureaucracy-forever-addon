-- Notice: the shared notice (design A's notice, design/212-addon-look; design B's notice-handover and
-- notice-gone, design/213-loot). Notice.Raise(key, view) draws one with the toolkit's Kit.Notice in the
-- middle of the screen. One shows at a time: a notice raised while another shows, during a boss fight
-- or before the add-on has loaded waits its turn, and one with the same key as a shown or waiting one
-- replaces it (in a boss fight the replacement waits, and replaces it when the fight ends). The update
-- notice (#109) is raised when a loaded snapshot's `addon` record names a newer version, or the loot
-- master's version is newer (#324); the handover notice (#110) when the game makes
-- the player the loot master; the master loot reminder (#385) when the group's
-- loot method isn't master loot; the gone notice (#53) at login when the selected raid has left the
-- helper's list. Its decisions are functions that return data and draw nothing: Notice.View(key) (the
-- view to draw for the notice showing or waiting under that key, with an OK when it has no actions;
-- nil for any other key), Notice.Drawable(view) (the same for a raised view) and Notice.State()
-- ({ showing = key, held = key (the next waiting) }, nil for none). Nothing here calls the old window.
local _, ns = ...

local Notice = {}
ns.Notice = Notice

local Kit = ns.Kit

local holder              -- the named frame the notices sit in, so Esc closes them
local shown               -- the notice on screen: { key, view, frame }
local waiting = {}        -- notices waiting their turn, oldest first: { key, view }
local fighting = false
local ready = false       -- the add-on has loaded
local newest              -- the newest version already raised this session

local function plain(text) return (tostring(text):gsub("|", "||")) end

-- The view to draw: as raised, with OK when it has no actions.
function Notice.Drawable(view)
  local drawn = {}
  for k, v in pairs(view) do drawn[k] = v end
  drawn.actions = view.actions or { { words = "OK" } }
  return drawn
end

-- The view to draw for the notice showing or waiting under key.
function Notice.View(key)
  if shown and shown.key == key then return Notice.Drawable(shown.view) end
  for _, notice in ipairs(waiting) do
    if notice.key == key then return Notice.Drawable(notice.view) end
  end
end

-- Which notice is on screen and which waits next (for a fight, the add-on loading or another notice).
function Notice.State()
  return { showing = shown and shown.key or nil, held = waiting[1] and waiting[1].key or nil }
end

local showNext

local function getHolder()
  if holder then return holder end
  holder = CreateFrame("Frame", "BureaucracyForeverNotice", UIParent)
  holder:SetAllPoints(UIParent)
  holder:SetFrameStrata("DIALOG")
  holder:Hide()
  -- Esc hides the holder: the notice on screen closes as its close mark does.
  holder:SetScript("OnHide", function()
    if shown then shown.frame:Hide() end
  end)
  table.insert(UISpecialFrames, "BureaucracyForeverNotice")
  return holder
end

local function draw(notice)
  -- A notice may decline at the moment it would show (view.onShow returns false): it is dropped. It
  -- may give a view made now instead (a table), drawn in place of the one raised.
  local now = notice.view.onShow and notice.view.onShow()
  if now == false then
    shown = nil
    return showNext()
  end
  if type(now) == "table" then notice.view = now end
  local view = Notice.Drawable(notice.view)
  local parent = getHolder()
  shown = notice
  notice.frame = Kit.Notice(view, parent)
  notice.frame:SetScript("OnHide", function(self)
    if shown and shown.frame == self then
      shown = nil
      if holder:IsShown() then holder:Hide() end
      showNext()
    end
  end)
  parent:Show()
  Notice.frame = parent
  Notice.notice = notice.frame
  -- An address to copy has the keyboard, selected, so Ctrl+C copies it at once.
  local copy = notice.frame.copy
  if copy then
    copy:SetFocus()
    copy:HighlightText()
  end
end

-- Shows the next waiting notice, unless one shows, a boss fight is on or the add-on hasn't loaded.
showNext = function()
  if shown or fighting or not ready then return end
  local notice = table.remove(waiting, 1)
  if notice then draw(notice) end
end

-- Shows a notice, or keeps it waiting (see the header). view: Kit.Notice's view ({ title, text, small,
-- note, copy, actions = { { words, primary, onClick } }, width }); with no actions there is an OK. Any
-- action, or the close mark, closes the notice, then runs its onClick. view.onShow, when given, runs
-- just before it is drawn; returning false drops it instead, and a view draws that one instead.
function Notice.Raise(key, view)
  if shown and shown.key == key and not fighting and ready then
    local old = shown
    shown = nil
    old.frame:SetScript("OnHide", nil)
    old.frame:Hide()
    draw({ key = key, view = view })
    return
  end
  for _, notice in ipairs(waiting) do
    if notice.key == key then
      notice.view = view
      return
    end
  end
  waiting[#waiting + 1] = { key = key, view = view }
  showNext()
end

-- Takes down the notice under key, shown or waiting, when its reason has gone (#290).
function Notice.Withdraw(key)
  for i = #waiting, 1, -1 do
    if waiting[i].key == key then table.remove(waiting, i) end
  end
  if shown and shown.key == key then shown.frame:Hide() end
end

-- For the tests: the notice on screen, or the next one waiting.
function Notice.Shown() return shown end
function Notice.Pending() return waiting[1] end

-- The update notice for a version newer than this add-on and than any already raised this session,
-- so it shows once per version. Design A's update-notice; text names whose version it is, and label,
-- when given, shows over the address (design C's, for members).
local function raiseUpdate(version, text, url, label)
  if not ns.Snapshot.IsNewer(version, ns.version) then return end
  if newest and not ns.Snapshot.IsNewer(version, newest) then return end
  newest = version
  local copy = type(url) == "string" and { label = label, text = url,
    hint = "Press Ctrl+C to copy the address." } or nil
  Notice.Raise("update", { title = "A newer version is out",
    text = text .. (copy and " Download it from the page below and install it after the raid."
      or " Install it after the raid."),
    copy = copy, actions = { { words = "OK", primary = true } } })
end

-- A loaded snapshot's addon record names a newer version (design A's words).
function Notice.CheckUpdate(addon)
  if type(addon) ~= "table" or type(addon.version) ~= "string" then return end
  raiseUpdate(addon.version, "Version " .. plain(addon.version) .. " of the add-on is out; you have "
    .. plain(ns.version) .. ".", addon.url)
end

-- The member's update notice, design C's `update-notice` (#324): the loot master's version, heard
-- on the group channel, is newer than this add-on's. The same newest-raised memory as CheckUpdate,
-- so the two never raise a version twice.
function Notice.CheckMasterUpdate(master, version, url)
  if type(version) ~= "string" then return end
  raiseUpdate(version, "The loot master, " .. plain(master) .. ", has version " .. plain(version)
    .. " of the add-on; you have " .. plain(ns.version) .. ".", url, "Download page")
end

-- The handover notice (#110): the loot master this add-on last saw, kept when master loot goes
-- off and forgotten on leaving the group, and the notice when the game hands the role to the player.
local lastMaster -- bare name

local function currentMaster()
  local name = ns.Sync.LootMaster()
  return name and ns.Rules.Bare(name) or nil
end

-- design B's notice-handover: OK, and Open Loot, which opens the window at Loot.
function Notice.Handover(previous)
  local raidId = ns.Selection.Status().activeRaid
  local raid = raidId and ns.Raids.Get(raidId)
  local count = #ns.Raids.Awards(raidId)
  local name = plain(previous)
  local first = name:match("^(%S+)") or name
  Notice.Raise("handover", { title = "You're now the loot master",
    text = name .. "'s " .. count .. (count == 1 and " award" or " awards")
      .. (raid and (" for " .. plain(raid.name)) or "") .. (count == 1 and " is" or " are")
      .. " loaded as history. Your add-on now hands out and records awards, and other "
      .. "officers' and Raid Leads' add-ons follow you. Items "
      .. first .. " still holds stay on their To trade list.",
    actions = { { words = "OK" },
      { words = "Open Loot", primary = true, onClick = function() ns.Window.Open("loot") end } },
  })
end

-- design B's notice-gone: the selected raid has left the helper's list; Choose a raid opens the raid
-- question with the raids still loaded (StartQuestion.AskGone).
function Notice.Gone(gone)
  local n = #ns.Raids.Awards(gone.raid)
  local kept = n == 0 and "It had no awards."
    or n == 1 and "Its 1 award stays saved and is still sent to the site."
    or "Its " .. n .. " awards stay saved and are still sent to the site."
  Notice.Raise("gone", { title = ns.Sync.GoneName(gone) .. " has left the list",
    text = "The raid this group was set to is no longer on the helper's list (it may have been "
      .. "cancelled or moved on the site). " .. kept,
    actions = { { words = "Later" },
      { words = "Choose a raid", primary = true, onClick = function() ns.StartQuestion.AskGone() end } },
  })
end

-- The master loot reminder (#385): in officer mode, a guild run with a raid chosen, out of practice
-- mode and in a group, when the loot method isn't master loot. Raised once per switch away from
-- master loot (`masterOffRaised`), and taken down once master loot is on. The leader gets a button
-- that sets it; another officer is asked to tell the leader. The setter call is not verified for
-- WoW Forever, so it is guarded.
local masterOffRaised = false
local MASTER_FAILED = "The game wouldn't change it. Open the loot settings and set Master Loot."

local function masterLootOn()
  if not (C_PartyInfo and C_PartyInfo.GetLootMethod) then return true end
  local method = C_PartyInfo.GetLootMethod()
  return method == "master" or (Enum and Enum.LootMethod and method == Enum.LootMethod.Masterlooter) or false
end

-- Asks the game to make the player the loot master. Returns false when it can't be called.
local function setMasterLoot()
  local name = ns.PlayerName()
  local method = Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter or "master"
  local setter = C_PartyInfo and C_PartyInfo.SetLootMethod or _G.SetLootMethod
  if type(setter) ~= "function" then return false end
  local ok = pcall(setter, method, name)
  return ok
end

local raiseMasterLoot

local function masterLootView(leader, failed)
  local view = { title = "Master loot is off",
    text = "Turn it on so the add-on can hand out loot." }
  if failed then view.note = MASTER_FAILED end
  if leader then
    view.actions = { { words = "Later" }, { words = "Turn on master loot", primary = true, keep = true,
      onClick = function()
        if not setMasterLoot() then return raiseMasterLoot(true, true) end
        -- The game answers with PARTY_LOOT_METHOD_CHANGED; if it hasn't made master loot by then, say so.
        C_Timer.After(1, function()
          if not masterLootOn() and masterOffRaised then raiseMasterLoot(true, true) end
        end)
      end } }
  else
    view.text = view.text .. " Ask the group leader to turn it on."
    view.actions = { { words = "OK" } }
  end
  return view
end

raiseMasterLoot = function(leader, failed)
  Notice.Raise("masterloot", masterLootView(leader, failed))
end

-- Whether the reminder applies now, and to the leader (true) or another officer (false).
function Notice.MasterLootDue()
  if not ns.Roles.IsOfficerMode() or ns.Practice() or ns.Selection.IsQuiet() then return nil end
  local raidId = ns.Selection.Status().activeRaid
  if not raidId or not IsInGroup() or masterLootOn() then return nil end
  if UnitIsGroupLeader("player") then return true end
  if ns.Roles.IsOfficer(ns.PlayerName(), raidId) then return false end
  return nil
end

-- Raises the reminder when it is due and hasn't been raised for this state; takes it down when
-- master loot is on (or it no longer applies).
function Notice.CheckMasterLoot()
  local leader = Notice.MasterLootDue()
  -- Master loot on, or no longer a state to remind in (a quiet run, practice mode, no raid): down.
  if leader == nil then
    masterOffRaised = false
    Notice.Withdraw("masterloot")
    return
  end
  if masterOffRaised then return end
  masterOffRaised = true
  raiseMasterLoot(leader)
end

ns.Selection.OnChange(function() Notice.CheckMasterLoot() end)

ns.On("ADDON_LOADED", function(name)
  if name ~= ns.name then return end
  ready = true
  Notice.frame = getHolder()
  -- The inbox, read just before, may have taken the selected raid off the list.
  local gone, now = ns.Selection.Gone()
  if now then Notice.Gone(gone) end
  showNext()
end)

ns.On("ENCOUNTER_START", function() fighting = true end)
ns.On("ENCOUNTER_END", function()
  fighting = false
  -- A replacement held through the fight replaces the notice it was raised for.
  for i, notice in ipairs(waiting) do
    if shown and notice.key == shown.key then
      table.remove(waiting, i)
      Notice.Raise(notice.key, notice.view)
      break
    end
  end
  showNext()
end)

-- A snapshot that loads (pasted, or from the inbox) is checked for a newer add-on.
local previous = ns.Raids.afterLoad
ns.Raids.afterLoad = function(raidId)
  if previous then previous(raidId) end
  local snapshot = ns.Raids.Get(raidId)
  if snapshot then Notice.CheckUpdate(snapshot.addon) end
end

ns.On("PLAYER_ENTERING_WORLD", function()
  if lastMaster == nil then lastMaster = currentMaster() end
end)

ns.On("GROUP_ROSTER_UPDATE", function()
  if GetNumGroupMembers() == 0 then
    masterOffRaised = false
    Notice.Withdraw("masterloot")
    lastMaster = nil
  elseif lastMaster == nil then
    lastMaster = currentMaster()
  end
end)

ns.On("PARTY_LOOT_METHOD_CHANGED", function()
  Notice.CheckMasterLoot()
  local now = currentMaster()
  if not now then return end
  local before = lastMaster
  lastMaster = now
  if before and before ~= now and now == ns.Rules.Bare(ns.PlayerName()) then
    Notice.Handover(before)
  end
end)
