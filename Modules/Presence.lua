-- Presence: who has the add-on, and which version (#243; ADDON-SPEC.md 10.11). Every copy, members'
-- and officers', says it runs the add-on with the session's P message (Session): to the group at
-- login or /reload while grouped and on joining a group, answered after 2 to 5 seconds, at most one
-- every 10 seconds; and on the GUILD channel 10 seconds after login or /reload, answered after 5 to
-- 30 seconds, at most one every 60 seconds (kept across a /reload, so repeated ones never send
-- more). One answer covers every ask heard before it goes. Sending on GUILD is `send` below with the
-- guild channel, the one place a failed Forever check removes. Each copy keeps, for this session
-- only, who in the group and who in the guild has the add-on and their version, from the sender the
-- game reports (never a name inside a message). A group name leaves with the group; a guild name
-- leaves when the guild roster shows the person offline or out of the guild. Only online add-on users
-- are seen: online without the add-on looks the same as offline. A member's copy raises the update
-- notice when the game-named loot master's version, heard on the group channel, is newer than its
-- own. The loot list, the council picker and the Group section read the lists; presence never
-- creates an award.
local _, ns = ...

local Presence = {}
ns.Presence = Presence

local bare = ns.Rules.Bare

-- Presence carries no download link: a member's notice points to the Releases page.
Presence.RELEASES = "https://github.com/robpaolella/bureaucracy-forever-addon/releases/latest"

local SETTLE = 2            -- seconds after login or joining before the group ask
local GUILD_LOGIN = 10      -- seconds after login or /reload before the guild ask
local ROSTER_EVERY = 60     -- seconds between looks at the guild roster while someone is listed
local FRESH = 30            -- seconds a name just heard from is kept whatever the roster says

-- Each channel: its limits, who may be sent to (eligible), what waits for its time ({ reply }),
-- the message in the sending queue not yet sent (its fields), when one last left (GetTime), and who
-- has the add-on there ({ [name] = { version, at } }).
local group = { min = 10, from = 2, to = 5, seen = {}, eligible = function() return IsInGroup() end }
local guild = { min = 60, from = 5, to = 30, seen = {}, target = "GUILD",
  eligible = function() return IsInGuild() end }
local RETRY = 5             -- seconds before a presence the queue refused is tried again

local hooks = {}
function Presence.OnChange(fn) hooks[#hooks + 1] = fn end
local function changed()
  for _, fn in ipairs(hooks) do fn() end
end

-- Queues P on a channel. The time it leaves (the game taking it), not the time it was queued, starts
-- the 10 or 60 seconds: a boss fight or a refusal may hold it. One never waits behind another: a later
-- reply of 1 joins the one waiting, or tries again once the one built to go has left. This is the
-- only place presence is sent, GUILD included (the one place a failed Forever check removes).
-- Returns false when the queue refused it. A test sets Presence.muted to count a queue's messages
-- without it.
local function send(channel, reply)
  if Presence.muted then return true end
  if channel.queued then
    -- One already built to go can't take a reply, but it covers a request no stronger than its own;
    -- a stronger one (an ask) waits until it has left.
    if channel.queued.built then return reply <= channel.queued.reply end
    channel.queued.reply = math.max(channel.queued.reply, reply)
    return true
  end
  local fields = { reply = reply, version = ns.version }
  -- Set first: the queue may send it before Session.Send returns.
  channel.queued = fields
  local ok = ns.Session.Send("P", fields, { to = channel.target,
    still = function()
      if channel.eligible() then return true end
      channel.queued = nil
      return false
    end,
    sent = function() fields.built = true end,
    left = function()
      if channel.queued == fields then channel.queued = nil end
      channel.lastAt = GetTime()
      -- Every ask heard before it left is answered by it.
      if channel.waiting and channel.waiting.reply == 0 then channel.waiting = nil end
      if channel == guild and ns.db then ns.db.presenceGuildAt = time() end
    end })
  if not ok and channel.queued == fields then channel.queued = nil end
  return ok
end

-- Asks (reply 1) or answers (reply 0) on a channel after delay seconds, never sooner than its limit
-- allows. A waiting one is joined by a later one: an ask also answers, so a waiting ask stays one.
-- A send the queue refuses is tried again.
local function queue(channel, reply, delay)
  if channel.waiting then
    channel.waiting.reply = math.max(channel.waiting.reply, reply)
    return
  end
  local mine = { reply = reply }
  channel.waiting = mine
  local function go()
    -- A message that left meanwhile covered it.
    if channel.waiting ~= mine then return end
    local wait = channel.lastAt and channel.lastAt + channel.min - GetTime() or 0
    if wait > 0 then return C_Timer.After(wait, go) end
    if not channel.eligible() then
      channel.waiting = nil
      return
    end
    if send(channel, channel.waiting.reply) then
      channel.waiting = nil
    else
      C_Timer.After(RETRY, go)
    end
  end
  C_Timer.After(delay, go)
end

local function between(channel)
  return channel.from + math.random() * (channel.to - channel.from)
end

-- What this copy keeps ------------------------------------------------------------------------------

local function entry(channel, name)
  return channel.seen[name]
end

local function newer(a, b)
  return ns.Snapshot.IsNewer(a, b)
end

-- The loot master's version heard on the group channel, as a member's update notice: once per
-- version (Notice keeps the newest raised). Officers keep the snapshot's notice and link.
local wasMaster = false
local function checkMaster()
  -- Who is out of date is shown only on the loot master's copy, so the lists change with the role.
  local isMaster = ns.IsPlayer(ns.Roles.LootMaster())
  if isMaster ~= wasMaster then
    wasMaster = isMaster
    changed()
  end
  if ns.Roles.IsOfficerMode() then return end
  local master = ns.Roles.LootMaster()
  local seen = master and not ns.IsPlayer(master) and entry(group, bare(master))
  if seen and newer(seen.version, ns.version) then
    ns.Notice.CheckUpdate({ version = seen.version, url = Presence.RELEASES })
  end
end

local rosterWatching = false

local function askRoster()
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    C_GuildInfo.GuildRoster()
  elseif GuildRoster then
    GuildRoster()
  end
end

local function watchRoster()
  if rosterWatching then return end
  rosterWatching = true
  local function look()
    if next(guild.seen) == nil then
      rosterWatching = false
      return
    end
    askRoster()
    C_Timer.After(ROSTER_EVERY, look)
  end
  C_Timer.After(ROSTER_EVERY, look)
end

-- What an accepted P does (Session.onPresence): keeps the sender's version, and answers an ask.
function Presence.Heard(fields, sender, channel)
  local name = bare(sender)
  local onGuild = channel == "GUILD"
  local kept = onGuild and guild or group
  kept.seen[name] = { version = fields.version, at = GetTime() }
  if fields.reply == 1 then
    queue(kept, 0, between(kept))
  end
  if onGuild then
    askRoster()
    watchRoster()
  else
    checkMaster()
  end
  changed()
end

-- The names the guild roster shows online ("First Last"), or nil when it can't be read yet.
local function onlineNames()
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return nil end
  local count = GetNumGuildMembers()
  if not count or count < 1 then return nil end
  local online = {}
  for i = 1, count do
    local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
    if name and isOnline then online[bare(name)] = true end
  end
  return online
end

-- The guild roster changed: who isn't online in the guild any more leaves the list.
local function pruneGuild()
  if next(guild.seen) == nil then return end
  local online = IsInGuild() and onlineNames()
  if IsInGuild() and not online then return end
  local dropped = false
  for name, seen in pairs(guild.seen) do
    if not online or (not online[name] and GetTime() - seen.at >= FRESH) then
      guild.seen[name] = nil
      dropped = true
    end
  end
  if dropped then changed() end
end

-- Whoever left the group leaves its list; leaving the group clears it.
local function pruneGroup()
  local dropped = false
  for name in pairs(group.seen) do
    if not IsInGroup() or not ns.Hub.InGroup(name) then
      group.seen[name] = nil
      dropped = true
    end
  end
  if dropped then changed() end
end

-- What the screens read ------------------------------------------------------------------------------

-- The version a player's add-on runs, as heard (the group first, then the guild), or nil when none
-- was heard. This player's own is always known.
function Presence.Version(name)
  name = bare(name)
  if ns.IsPlayer(name) then return ns.version end
  local seen = entry(group, name) or entry(guild, name)
  return seen and seen.version or nil
end

-- True when that player's add-on is older than this one, false when it isn't, nil when no version was
-- heard, or when this player isn't the loot master (only the loot master's copy shows who is out of
-- date).
function Presence.OutOfDate(name)
  if not ns.IsPlayer(ns.Roles.LootMaster()) then return nil end
  local version = Presence.Version(name)
  if not version then return nil end
  return newer(ns.version, version)
end

local function listOf(channel, member)
  local list = {}
  for name, seen in pairs(channel.seen) do
    if member(name) then list[#list + 1] = { name = name, version = seen.version } end
  end
  list[#list + 1] = { name = bare(ns.PlayerName()), version = ns.version, self = true }
  table.sort(list, function(a, b) return a.name < b.name end)
  for _, each in ipairs(list) do each.outOfDate = Presence.OutOfDate(each.name) end
  return list
end

-- Who in the group has the add-on: { name, version, outOfDate, self }, by name; this player included
-- while grouped.
function Presence.Group()
  if not IsInGroup() then return {} end
  return listOf(group, function(name) return ns.IsPlayer(name) or ns.Hub.InGroup(name) end)
end

-- Who in the guild has the add-on, as heard on the GUILD channel; this player included in a guild.
function Presence.Guild()
  if not IsInGuild() then return {} end
  return listOf(guild, function() return true end)
end

-- Events ------------------------------------------------------------------------------------------------

local grouped

ns.Session.onPresence = Presence.Heard

ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name or not ns.db then return end
  -- A /reload doesn't make the 60 seconds start again.
  local at = ns.db.presenceGuildAt
  if type(at) == "number" and at <= time() and time() - at < guild.min then
    guild.lastAt = GetTime() - (time() - at)
  end
end)

ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  if not (isLogin or isReload) then return end
  grouped = IsInGroup()
  if grouped then queue(group, 1, SETTLE) end
  if IsInGuild() then queue(guild, 1, GUILD_LOGIN) end
end)

ns.On("GROUP_ROSTER_UPDATE", function()
  if grouped == nil then return end
  local now = IsInGroup()
  if now and not grouped then queue(group, 1, SETTLE) end
  if not now then group.queued = nil end
  -- This player's own row comes and goes with the group.
  if now ~= grouped then changed() end
  grouped = now
  pruneGroup()
  checkMaster()
end)

ns.On("PARTY_LOOT_METHOD_CHANGED", checkMaster)
ns.On("GUILD_ROSTER_UPDATE", pruneGuild)
