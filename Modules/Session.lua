-- Session: the loot session's transport, prefix BFSESS1 (ADDON-SPEC.md 10.3, 10.6 to 10.9, 10.14;
-- #224). Each kind registers its codec, its sender rule, what it does once accepted (its revision
-- rule) and its key in 10.6's held-and-replaced table; Session.Send queues a kind through Hub's one
-- queue, giving its stamps as it leaves and cutting a long one into K chunks; Session.Receive takes
-- BFSESS1 in officer and members' mode alike (the officers list plays no part, 10.9), rebuilds K
-- chunks from the game-named loot master and hands each whole message, decoded, to its kind's
-- sender rule with the sender and channel the game reports. It sends nothing by itself, keeps
-- nothing across /reload, and never touches award records: awards travel as operations (Hub).
local _, ns = ...

local Session = {}
ns.Session = Session

local bare = ns.Rules.Bare

Session.PREFIX = "BFSESS1"
-- The game delivers only registered prefixes: the newer ones are registered so the add-on can say
-- it needs updating (spec 10.14).
local NEWEST = 5
-- A body longer than this goes as K chunks: 255 bytes less the prefix and its separator.
local WHOLE = 255 - #Session.PREFIX - 1
local MAX_CHUNKS = 40
-- Seconds with no new chunk before an incomplete message is dropped.
local CHUNK_WAIT = 10
-- The kinds that may be sent as K chunks (spec 10.8).
local CHUNKED = { B = true, L = true, A = true, T = true, U = true, E = true }

-- The kinds, by their letter. A kind: { encode(fields, stamps) -> body, decode(body) -> fields or
-- nil, allow(fields, sender, channel) -> true, or false and why (its sender rule, 10.9),
-- apply(fields, sender, channel) (what an accepted one does, by its revision rule, 10.10),
-- key(fields, to) -> the string a newer message with the same key replaces it by while held in a
-- boss fight (10.6; kinds may share keys, as L and R do), or nil, never replaced; guild: it may go
-- on the GUILD channel (only P) }.
local kinds = {}

-- Registers kind (one capital letter, never K, which is the transport's own) and its definition.
function Session.Register(kind, def)
  assert(type(kind) == "string" and kind:find("^%u$") and kind ~= "K", "Session: bad kind " .. tostring(kind))
  assert(def.encode and def.decode and def.allow, "Session: kind " .. kind .. " needs encode, decode, allow")
  kinds[kind] = def
end

-- Stamps (spec 10.7): Unix seconds, strictly increasing within a sequence, given when a message
-- leaves the queue. A sequence is named by its key (such as one item copy's, or a player's per call);
-- last holds each one's last stamp, for #242 to save and restore.
local last = {}

function Session.LastStamp(seq)
  return last[seq]
end

-- Restores a sequence's last stamp from saved data; never moves one back.
function Session.SetLastStamp(seq, stamp)
  if not last[seq] or stamp > last[seq] then last[seq] = stamp end
end

-- The stamp seq would give now: the larger of the clock and one more than its last stamp. A
-- sequence with no last stamp gives the clock plus 2, later than any it gave before its data was
-- lost; that start is pinned at the first look, so waiting for it lets the clock catch up.
function Session.NextStamp(seq)
  if not last[seq] then last[seq] = time() + 1 end
  return math.max(time(), last[seq] + 1)
end

-- The stamps a message carries, by field: a sequence key gives a new stamp, a number is a stamp
-- kept (a re-send keeps the stamp it was first sent with). Nil, and nothing given, while any new one
-- would be more than 1 second ahead of the clock: the message waits at the head of the queue.
local function stampsFor(stamps)
  local values, now = {}, time()
  for name, spec in pairs(stamps) do
    if type(spec) == "number" then
      values[name] = spec
    else
      values[name] = Session.NextStamp(spec)
      if values[name] > now + 1 then return nil end
    end
  end
  for name, spec in pairs(stamps) do
    if type(spec) ~= "number" then last[spec] = values[name] end
  end
  return values
end

-- A body's messages: itself when it fits, else K chunks of at most 160 bytes of it under one new
-- msgid, cut by spec 10.3's rule (never inside a UTF-8 character or a %XX).
local function messagesOf(body)
  if #body <= WHOLE then return { body } end
  local pieces, msgid = ns.Sync.Cut(body), ns.Sync.NewMsgId()
  local bodies = {}
  for n, piece in ipairs(pieces) do
    bodies[n] = string.format("K;%s;%d/%d;%s", msgid, n, #pieces, piece)
  end
  return bodies
end

local function log(text)
  ns.Log("Session: " .. text)
end

-- Sends a registered kind: the only way a loot session message leaves (#242, #243, #225).
-- options.to is a group member's name (a whisper), "GUILD" (a kind registered for it) or nil (the
-- group); options.stamps maps each stamped field to a sequence key or a kept stamp. The fields
-- are encoded as the message leaves the queue, with its stamps; a body longer than 247 bytes goes
-- as K chunks, for the kinds that may be chunked. Held through a boss fight, where a newer message
-- with the same key replaces a waiting one. Returns true once queued; otherwise logs and returns
-- false and why.
function Session.Send(kind, fields, options)
  options = options or {}
  local def = kinds[kind]
  local to = options.to and (options.to == "GUILD" and "GUILD" or bare(options.to))
  local stamps = options.stamps or {}
  local why
  if not def then
    why = "it isn't a kind this add-on knows"
  elseif to == "GUILD" and not def.guild then
    why = "it can't go on the GUILD channel"
  end
  local size = 1
  if not why then
    -- Sized now with the clock as each new stamp: a stamp is always ten digits.
    local provisional = {}
    for name, spec in pairs(stamps) do provisional[name] = type(spec) == "number" and spec or time() end
    local body = def.encode(fields, provisional)
    if #body > WHOLE then
      size = #ns.Sync.Cut(body)
      if not CHUNKED[kind] then
        why = "it is too long"
      elseif size > MAX_CHUNKS then
        why = "it is too long for " .. MAX_CHUNKS .. " chunks"
      end
    end
  end
  if not why then
    local queued
    queued, why = ns.Hub.QueueSession({ prefix = Session.PREFIX, kind = kind, size = size,
      key = def.key and def.key(fields, to),
      target = to ~= "GUILD" and to or nil, channel = to == "GUILD" and "GUILD" or nil,
      build = function()
        local values = stampsFor(stamps)
        return values and messagesOf(def.encode(fields, values))
      end })
    if queued then return true end
  end
  log("didn't send a " .. kind .. " message: " .. why .. ".")
  return false, why
end

-- Hands a whole message to its kind: decoded, then its sender rule, then what it does.
local function deliver(kind, body, sender, channel)
  local def = kinds[kind]
  if not def then
    return log("ignored a " .. kind .. " message from " .. sender .. ": not a kind it knows.")
  end
  local fields = def.decode(body)
  if not fields then return log("dropped a malformed " .. kind .. " message from " .. sender .. ".") end
  local ok, why = def.allow(fields, sender, channel)
  if not ok then
    return log("refused " .. sender .. "'s " .. kind .. " message" .. (why and (": " .. why) or "") .. ".")
  end
  if def.apply then def.apply(fields, sender, channel) end
end

-- Incomplete chunked messages, by sender and msgid: { key, sender, msgid, total, channel,
-- pieces = { [n] = piece }, count, lastAt }.
local partials = {}

-- Drops an incomplete message CHUNK_WAIT seconds after its last new chunk, and tells
-- Session.onIncomplete(sender, msgid), when set (#242 asks for a catch-up then).
local function expire(entry, wait)
  C_Timer.After(wait or CHUNK_WAIT, function()
    if partials[entry.key] ~= entry then return end
    local quiet = GetTime() - entry.lastAt
    if quiet < CHUNK_WAIT then return expire(entry, CHUNK_WAIT - quiet) end
    partials[entry.key] = nil
    log("dropped " .. entry.sender .. "'s message " .. entry.msgid .. " (chunks still missing).")
    if Session.onIncomplete then Session.onIncomplete(entry.sender, entry.msgid) end
  end)
end

-- A K chunk (spec 10.8, 10.9): "K;msgid;n/N;piece", kept only from the game-named loot master. A
-- whole message is a B, L, A, T, U or E, then checked as that kind; a repeated chunk changes nothing.
local function chunk(body, sender, channel)
  if sender ~= ns.Roles.LootMaster() then
    return log("ignored a chunk from " .. sender .. ", who isn't the loot master.")
  end
  local msgid, n, total, piece = body:match("^K;([a-z0-9]+);(%d%d?)/(%d%d?);(.+)$")
  n, total = tonumber(n), tonumber(total)
  if not msgid or #msgid ~= 6 or n < 1 or n > total or total > MAX_CHUNKS then
    return log("dropped a malformed chunk from " .. sender .. ".")
  end
  local key = sender .. ";" .. msgid
  local entry = partials[key]
  if not entry then
    entry = { key = key, sender = sender, msgid = msgid, total = total, channel = channel, pieces = {},
      count = 0, lastAt = GetTime() }
    partials[key] = entry
    expire(entry)
  elseif total ~= entry.total or channel ~= entry.channel then
    return log("dropped a chunk of " .. sender .. "'s message " .. msgid .. " that doesn't match its others.")
  end
  if entry.pieces[n] then return end
  entry.pieces[n], entry.count, entry.lastAt = piece, entry.count + 1, GetTime()
  if entry.count < entry.total then return end
  partials[key] = nil
  local whole = table.concat(entry.pieces, "", 1, total)
  local kind = whole:match("^(%u);")
  if not CHUNKED[kind] then
    return log("dropped " .. sender .. "'s chunked message " .. msgid .. ": not a kind sent in chunks.")
  end
  deliver(kind, whole, sender, channel)
end

local noticed = {}

-- A hidden message the game delivered: prefix, body, the channel and the sender it reports.
function Session.Receive(prefix, body, channel, sender)
  local version = tonumber(tostring(prefix):match("^BFSESS(%d)$"))
  if not version or version < 1 or version > NEWEST then return end
  sender = bare(tostring(sender))
  -- The group and the guild echo the add-on's own messages.
  if ns.IsPlayer(sender) then return end
  -- Only presence on the GUILD channel comes from outside the group (spec 10); its kind checks it.
  if channel ~= "GUILD" and not ns.Hub.InGroup(sender) then
    return log("ignored a message from " .. sender .. ", who isn't in the group.")
  end
  if version > 1 then
    if sender == ns.Roles.LootMaster() and not noticed[version] then
      noticed[version] = true
      ns.Print("the loot master's add-on is newer than yours (loot session version " .. version
        .. "): update Bureaucracy Forever to follow the loot.")
    end
    return
  end
  body = tostring(body)
  local kind = body:match("^(%u)$") or body:match("^(%u);")
  if not kind then return log("dropped a malformed message from " .. sender .. ".") end
  if kind == "K" then return chunk(body, sender, channel) end
  deliver(kind, body, sender, channel)
end

for version = 1, NEWEST do
  C_ChatInfo.RegisterAddonMessagePrefix("BFSESS" .. version)
end

ns.On("CHAT_MSG_ADDON", function(prefix, body, channel, sender)
  Session.Receive(prefix, body, channel, sender)
end)
