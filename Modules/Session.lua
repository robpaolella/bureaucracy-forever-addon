-- Session: the loot session's transport, prefix BFSESS1 (ADDON-SPEC.md 10.3, 10.6 to 10.9, 10.14;
-- #224). Each kind registers its codec, its sender rule, what it does once accepted (its revision
-- rule) and its key in 10.6's held-and-replaced table; Session.Send queues a kind through Hub's one
-- queue, giving its stamps as it leaves and cutting a long one into K chunks; Session.Receive takes
-- BFSESS1 in officer and members' mode alike (the officers list plays no part, 10.9), rebuilds K
-- chunks from the game-named loot master and hands each whole message, decoded, to its kind's
-- sender rule with the sender and channel the game reports. The transport sends nothing by itself
-- and never touches award records: awards travel as operations (Hub). The loot session below keeps
-- its sessions, stamps and Passes through /reload and logout and runs the catch-up (#316).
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

-- Session.OnChange(fn): fn runs after what this copy holds changes: a listing, call or result kept, a
-- session ended or forgotten, a Pass made (#232: the members' requests redraw on it).
local changeHooks = {}
function Session.OnChange(fn) changeHooks[#changeHooks + 1] = fn end
function Session.Changed()
  for _, fn in ipairs(changeHooks) do fn() end
end

-- Registers kind (one capital letter, never K, which is the transport's own) and its definition.
function Session.Register(kind, def)
  assert(type(kind) == "string" and kind:find("^%u$") and kind ~= "K", "Session: bad kind " .. tostring(kind))
  assert(def.encode and def.decode and def.allow, "Session: kind " .. kind .. " needs encode, decode, allow")
  kinds[kind] = def
end

-- A registered kind's definition, or nil: #242 and #225 encode and decode with it.
function Session.Kind(kind)
  return kinds[kind]
end

-- BureaucracyForeverDB.session, the loot session's saved data (10.14): read at ADDON_LOADED, and put
-- into the saved data only once something is kept in it (Session.Keep), so a copy that never sees a
-- session saves nothing. Session, SessionStore and Rolls each keep their own fields in it.
Session.saved = {}

function Session.Keep()
  if ns.db and ns.db.session ~= Session.saved then ns.db.session = Session.saved end
end

ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name then return end
  Session.saved = type(ns.db.session) == "table" and ns.db.session or {}
end)

-- Stamps (spec 10.7): Unix seconds, strictly increasing within a sequence, given when a message
-- leaves the queue. A sequence is named by its key (such as one item copy's, or a player's per call);
-- last holds each one's last stamp, saved (the loot session's, below, binds it to the saved data).
local last = {}

function Session.LastStamp(seq)
  return last[seq]
end

-- Restores a sequence's last stamp from saved data; never moves one back.
function Session.SetLastStamp(seq, stamp)
  Session.Keep()
  if not last[seq] or stamp > last[seq] then last[seq] = stamp end
end

-- The stamp seq would give now: the larger of the clock and one more than its last stamp. A
-- sequence with no last stamp gives the clock plus 2, later than any it gave before its data was
-- lost; that start is pinned at the first look, so waiting for it lets the clock catch up.
function Session.NextStamp(seq)
  Session.Keep()
  if not last[seq] then last[seq] = time() + 1 end
  return math.max(time(), last[seq] + 1)
end

-- The stamps a message carries, by field: a sequence key gives a new stamp, a number is a stamp
-- kept (a re-send keeps the stamp it was first sent with), and a function gives either as the
-- message leaves (a session's at: new for its first B, kept for the rest). Nil, and nothing given,
-- while any new one would be more than 1 second ahead of the clock: the message waits at the head
-- of the queue.
local function stampsFor(given)
  local stamps, values, now = {}, {}, time()
  for name, spec in pairs(given) do
    if type(spec) == "function" then spec = spec() end
    stamps[name] = spec
  end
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
-- group); options.stamps maps each stamped field to a sequence key, a kept stamp or a function
-- giving either. The fields are encoded as the message leaves the queue, with its stamps; a body
-- longer than 247 bytes goes as K chunks, for the kinds that may be chunked. Held through a boss
-- fight, where a newer message with the same key replaces a waiting one. options.still(), when
-- given, is asked before each try to send it, retries and chunks included: false drops the rest
-- unsent. options.sent(values) is told its stamps once it is built to go, before it is encoded;
-- options.left() is told once the game has taken its last piece.
-- options.unkeyed: it neither replaces nor is replaced while held (a catch-up answer's message,
-- counted until it leaves). Returns true once queued; otherwise logs and returns false and why.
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
    for name, spec in pairs(stamps) do
      if type(spec) == "function" then spec = spec() end
      provisional[name] = type(spec) == "number" and spec or time()
    end
    local body = def.encode(fields, provisional)
    -- What its own kind's decode would refuse, such as a name with a ",", is never sent.
    if not def.decode(body) then
      why = "it is malformed"
    elseif #body > WHOLE then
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
      key = not options.unkeyed and def.key and def.key(fields, to) or nil,
      target = to ~= "GUILD" and to or nil, channel = to == "GUILD" and "GUILD" or nil,
      left = options.left,
      still = options.still and function()
        if options.still() then return true end
        log("dropped a waiting " .. kind .. " message: it is no longer to be sent.")
        return false
      end,
      build = function()
        local values = stampsFor(stamps)
        if not values then return nil end
        if options.sent then options.sent(values) end
        return messagesOf(def.encode(fields, values))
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

-- The session's own kinds (spec 10.8 to 10.10; #308): B drops, L call, R result, X Pass, C
-- catch-up request, E sessions summary and P presence; and the council's (#225): U council, W Want
-- it, A who wants it, V vote and T tally. Each is its codec, its sender rule (10.9, by the sender
-- the game reports, never a name inside the message) and its key in 10.6's table; what an accepted
-- B, L, R, A, T, U, X or W does is the session store's revision rule (SessionStore). Decoded
-- fields carry their kind; a field that breaks 10.8's rules makes the whole message malformed.
local escape, unescape = ns.OpText.Escape, ns.OpText.Unescape

local MAX_NAME = 49   -- bytes: 12 + 1 + 12 two-byte letters (9.1a)
local MAX_BOSS = 64   -- bytes, escaped
local MAX_KEY = 24
local MAX_VERSION = 32
local MAX_SESSIONS = 100
local CATCH_UP_WAIT = 30 -- seconds between two catch-up requests answered from one sender

-- The body's fields, unescaped, when it has exactly count of them; else nil.
local function split(body, count)
  local fields = {}
  for field in (body .. ";"):gmatch("([^;]*);") do
    fields[#fields + 1] = unescape(field)
    if not fields[#fields] then return nil end
  end
  return #fields == count and fields or nil
end

-- Escapes and joins the values; a nil one is an empty field.
local function join(values, count)
  local parts = {}
  for i = 1, count do parts[i] = escape(values[i]) end
  return table.concat(parts, ";")
end

local function sid(text)
  return #text == 6 and not text:find("[^a-z0-9]") and text or nil
end

-- A whole number of at most digits digits, from min to max; nil otherwise.
local function number(text, digits, min, max)
  if not text:find("^%d+$") or #text > digits or text:find("^0%d") then return nil end
  local n = tonumber(text)
  return n >= min and n <= (max or n) and n or nil
end

local function stamp(text) return number(text, 10, 1) end

local function name(text)
  return text ~= "" and #text <= MAX_NAME and not text:find("[,=]") and text or nil
end

-- A character's "First Last": two words of 2 to 12 letters each (the site's rule), accents allowed.
local function characterName(text)
  if not name(text) then return false end
  local first, second = text:match("^([^%s%d%p]+) ([^%s%d%p]+)$")
  if not first then return false end
  for _, word in ipairs({ first, second }) do
    local letters = #word:gsub("[\128-\191]", "")
    if letters < 2 or letters > 12 then return false end
  end
  return true
end

-- A list of names separated by ",": a table, or nil when any is malformed. Empty: no names.
local function names(text)
  local list = {}
  if text == "" then return list end
  for each in (text .. ","):gmatch("([^,]*),") do
    if not name(each) or #list == 40 then return nil end
    list[#list + 1] = each
  end
  return list
end

-- The names as one field. A name with "," or "=" can't be told apart in it, so the list is then
-- written as a lone "=", which no decode accepts: Session.Send refuses it.
local function joinNames(list)
  for _, each in ipairs(list or {}) do
    if each:find("[,=]") then return "=" end
  end
  return table.concat(list or {}, ",")
end

-- The escaped text cut to at most limit bytes, never inside a UTF-8 character or a %XX.
local function cut(text, limit)
  if #text <= limit then return text end
  local stop = limit
  while text:byte(stop + 1) >= 0x80 and text:byte(stop + 1) <= 0xBF do stop = stop - 1 end
  if text:sub(stop, stop) == "%" then stop = stop - 1
  elseif text:sub(stop - 1, stop - 1) == "%" then stop = stop - 2 end
  return text:sub(1, stop)
end

-- A stamped field: the stamp given as it leaves the queue, else the one the fields keep.
local function stamped(f, stamps, field)
  return (stamps and stamps[field]) or f[field]
end

local ANSWERS = { HR = true, SR = true, OPEN = true }
local MODES = { HR = true, SR = true, OPEN = true, LC = true }
local METHODS = { HR = true, SR = true, MAIN_SPEC = true, OFF_SPEC = true, OPEN_ROLL = true,
  DISENCHANT_BANK = true, LOOT_COUNCIL = true }

local codecs = {}

-- B;sid;copy/copies;rev;raid;at;boss;item;answer;names
codecs.B = {
  encode = function(f, stamps)
    local body = join({ "B", f.sid, f.copy .. "/" .. f.copies, stamped(f, stamps, "rev"), f.raid,
      stamped(f, stamps, "at") }, 6)
    return body .. ";" .. cut(escape(f.boss), MAX_BOSS) .. ";"
      .. join({ f.item, f.answer, joinNames(f.names) }, 3)
  end,
  decode = function(body)
    local v = split(body, 10)
    if not v or #escape(v[7]) > MAX_BOSS then return nil end
    local copy, copies = v[3]:match("^(%d+)/(%d+)$")
    local f = { kind = "B", sid = sid(v[2]), copy = copy and number(copy, 2, 1, 40),
      copies = copies and number(copies, 2, 1, 40), rev = stamp(v[4]), at = stamp(v[6]),
      item = number(v[8], 7, 1), answer = ANSWERS[v[9]] and v[9], names = names(v[10]) }
    if not (f.sid and f.copy and f.copies and f.copy <= f.copies and f.rev and f.at and f.item
      and f.answer and f.names) then return nil end
    -- HR and SR name their holders; an open roll names none.
    if (#f.names == 0) ~= (f.answer == "OPEN") then return nil end
    if v[5] ~= "" and not v[5]:find("^[PS]%w%w%w%w%w$") then return nil end
    f.raid = v[5] ~= "" and v[5] or nil
    f.boss = v[7] ~= "" and v[7] or nil
    return f
  end,
}

-- L;sid;copy;rev;mode;round;names
codecs.L = {
  encode = function(f, stamps)
    return join({ "L", f.sid, f.copy, stamped(f, stamps, "rev"), f.mode, f.round,
      joinNames(f.names) }, 7)
  end,
  decode = function(body)
    local v = split(body, 7)
    if not v then return nil end
    local f = { kind = "L", sid = sid(v[2]), copy = number(v[3], 2, 1, 40), rev = stamp(v[4]),
      mode = MODES[v[5]] and v[5], round = number(v[6], 2, 1, 99), names = names(v[7]) }
    return f.sid and f.copy and f.rev and f.mode and f.round and f.names and f or nil
  end,
}

-- R;sid;copy;rev;outcome;method;roll;winner;key: A awarded, or N no result (an undo or a call ended).
-- For disenchant/bank the winner is who the copy is owed to, empty when no one is named.
codecs.R = {
  encode = function(f, stamps)
    return join({ "R", f.sid, f.copy, stamped(f, stamps, "rev"), f.outcome, f.method, f.roll, f.winner,
      f.key }, 9)
  end,
  decode = function(body)
    local v = split(body, 9)
    if not v then return nil end
    local f = { kind = "R", sid = sid(v[2]), copy = number(v[3], 2, 1, 40), rev = stamp(v[4]),
      outcome = v[5] }
    if not (f.sid and f.copy and f.rev) then return nil end
    if f.outcome == "N" then
      return v[6] == "" and v[7] == "" and v[8] == "" and v[9] == "" and f or nil
    end
    if f.outcome ~= "A" or not METHODS[v[6]] or v[9] == "" or #v[9] > MAX_KEY then
      return nil
    end
    f.method, f.key = v[6], v[9]
    if v[7] ~= "" then
      f.roll = number(v[7], 3, 1, 100)
      if not f.roll or f.method == "LOOT_COUNCIL" then return nil end
    elseif f.method == "OPEN_ROLL" then
      return nil
    end
    -- Every method but disenchant/bank has a winner; disenchant/bank names who it is owed to, or no one.
    if v[8] == "" and f.method ~= "DISENCHANT_BANK" then return nil end
    if v[8] ~= "" then
      f.winner = name(v[8])
      if not f.winner then return nil end
    end
    return f
  end,
}

-- X;sid;copy;call;at
codecs.X = {
  encode = function(f, stamps)
    return join({ "X", f.sid, f.copy, f.call, stamped(f, stamps, "at") }, 5)
  end,
  decode = function(body)
    local v = split(body, 5)
    if not v then return nil end
    local f = { kind = "X", sid = sid(v[2]), copy = number(v[3], 2, 1, 40), call = stamp(v[4]),
      at = stamp(v[5]) }
    return f.sid and f.copy and f.call and f.at and f or nil
  end,
}

codecs.C = {
  encode = function() return "C" end,
  decode = function(body) return body == "C" and { kind = "C" } or nil end,
}

-- E;at;council;sessions, sessions as sid:digest separated by ",".
codecs.E = {
  encode = function(f, stamps)
    local list = {}
    for i, entry in ipairs(f.sessions) do list[i] = entry.sid .. ":" .. entry.digest end
    return join({ "E", stamped(f, stamps, "at"), f.council, table.concat(list, ",") }, 4)
  end,
  decode = function(body)
    local v = split(body, 4)
    if not v then return nil end
    local f = { kind = "E", at = stamp(v[2]), council = v[3] ~= "" and stamp(v[3]) or nil, sessions = {} }
    if not f.at or (v[3] ~= "" and not f.council) then return nil end
    if v[4] == "" then return f end
    for entry in (v[4] .. ","):gmatch("([^,]*),") do
      local id, digest = entry:match("^(%w+):(%x+)$")
      if not (id and sid(id) and #digest == 8 and not digest:find("%u")) then return nil end
      f.sessions[#f.sessions + 1] = { sid = id, digest = digest }
      if #f.sessions > MAX_SESSIONS then return nil end
    end
    return f
  end,
}

-- A version 10.11 can read: a dotted number (2.0.0), then nothing or a suffix after "-" or "+"
-- (2.1.0-rc1).
local function readable(version)
  local rest, dots = version:match("^%d+(.*)$"), 0
  while rest and rest:find("^%.%d") do
    rest, dots = rest:gsub("^%.%d+", ""), dots + 1
  end
  return rest ~= nil and dots > 0 and (rest == "" or rest:find("^[%-%+][%w%.%+%-]+$") ~= nil)
end

-- P;reply;version: reply 1 asks for answers, 0 is one (10.11).
codecs.P = {
  encode = function(f) return join({ "P", f.reply, f.version }, 3) end,
  decode = function(body)
    local v = split(body, 3)
    if not v or (v[2] ~= "0" and v[2] ~= "1") then return nil end
    local version = v[3]
    if #version > MAX_VERSION or not readable(version) then return nil end
    return { kind = "P", reply = tonumber(v[2]), version = version }
  end,
}

-- The council's kinds (10.8; #225): U council, W Want it, A who wants it, V vote, T tally.
local MAX_WORN = 100 -- bytes of one worn item's item:... text
local MAX_WON = 20
local CLASSES = { warrior = true, paladin = true, hunter = true, rogue = true, priest = true,
  shaman = true, mage = true, warlock = true, druid = true }
local RELAYED = { W = true, H = true, ["-"] = true }

-- The worn items as one field: up to two item:... texts separated by ",", one past 100 bytes sent as
-- item:<id> alone (10.8).
local function joinWorn(list)
  local parts = {}
  for i, link in ipairs(list or {}) do
    parts[i] = #link > MAX_WORN and (link:match("^item:%d+") or link) or link
  end
  return table.concat(parts, ",")
end

-- A worn field: a list of at most two item:<id>... texts of at most 100 bytes; nil when malformed.
local function worn(text)
  local list = {}
  if text == "" then return list end
  for each in (text .. ","):gmatch("([^,]*),") do
    if #list == 2 or #each > MAX_WORN or not each:find("^item:%d+") then return nil end
    list[#list + 1] = each
  end
  return list
end

-- name=value pairs separated by ",", at most 40, each name once: { { name, value } }, or nil when
-- malformed. value(text) reads the value, nil when malformed.
local function pairsOf(text, value)
  local list, seen = {}, {}
  if text == "" then return list end
  for each in (text .. ","):gmatch("([^,]*),") do
    local left, right = each:match("^([^=]*)=([^=]*)$")
    local got = right and value(right)
    if not (left and name(left) and got) or seen[left] or #list == 40 then return nil end
    seen[left] = true
    list[#list + 1] = { left, got }
  end
  return list
end

local function joinPairs(list, field)
  local parts = {}
  for i, pair in ipairs(list or {}) do
    local value = pair[field]
    if pair.name:find("[,=]") or tostring(value):find("[,=]") then return "=" end
    parts[i] = pair.name .. "=" .. value
  end
  return table.concat(parts, ",")
end

-- U;rev;members, members as name=since, the loot master first. A member with no since is one this
-- U adds: since is its own rev, given as it leaves.
codecs.U = {
  encode = function(f, stamps)
    local rev = stamped(f, stamps, "rev")
    local members = {}
    for i, member in ipairs(f.members or {}) do
      members[i] = { name = member.name, since = member.since or rev }
    end
    return join({ "U", rev, joinPairs(members, "since") }, 3)
  end,
  decode = function(body)
    local v = split(body, 3)
    if not v then return nil end
    local f = { kind = "U", rev = stamp(v[2]), members = {} }
    local list = pairsOf(v[3], stamp)
    if not (f.rev and list) or #list == 0 then return nil end
    for i, pair in ipairs(list) do
      if pair[2] > f.rev then return nil end
      f.members[i] = { name = pair[1], since = pair[2] }
    end
    return f
  end,
}

-- W;sid;copy;call;at;worn
codecs.W = {
  encode = function(f, stamps)
    return join({ "W", f.sid, f.copy, f.call, stamped(f, stamps, "at"), joinWorn(f.worn) }, 6)
  end,
  decode = function(body)
    local v = split(body, 6)
    if not v then return nil end
    local f = { kind = "W", sid = sid(v[2]), copy = number(v[3], 2, 1, 40), call = stamp(v[4]),
      at = stamp(v[5]), worn = worn(v[6]) }
    return f.sid and f.copy and f.call and f.at and f.worn and f or nil
  end,
}

-- A;sid;copy;call;rev;name;answer;class;reserve;worn;won: answer W wants it, H added by hand, -
-- no longer.
codecs.A = {
  encode = function(f, stamps)
    local won = {}
    for i, item in ipairs(f.won or {}) do won[i] = item end
    return join({ "A", f.sid, f.copy, f.call, stamped(f, stamps, "rev"), f.name, f.answer, f.class,
      f.reserve, joinWorn(f.worn), table.concat(won, ",") }, 11)
  end,
  decode = function(body)
    local v = split(body, 11)
    if not v then return nil end
    local f = { kind = "A", sid = sid(v[2]), copy = number(v[3], 2, 1, 40), call = stamp(v[4]),
      rev = stamp(v[5]), name = name(v[6]), answer = RELAYED[v[7]] and v[7], worn = worn(v[10]), won = {} }
    if not (f.sid and f.copy and f.call and f.rev and f.name and f.answer and f.worn) then return nil end
    if v[8] ~= "" and not CLASSES[v[8]] or v[9] ~= "" and v[9] ~= "HR" and v[9] ~= "SR" then return nil end
    -- Someone added by hand has nothing worn that the loot master could know.
    if f.answer == "H" and #f.worn > 0 then return nil end
    f.class = v[8] ~= "" and v[8] or nil
    f.reserve = v[9] ~= "" and v[9] or nil
    if v[11] ~= "" then
      for item in (v[11] .. ","):gmatch("([^,]*),") do
        local id = number(item, 7, 1)
        if not id or #f.won == MAX_WON then return nil end
        f.won[#f.won + 1] = id
      end
    end
    return f
  end,
}

-- V;sid;copy;call;council;at;for: for empty withdraws the vote.
codecs.V = {
  encode = function(f, stamps)
    return join({ "V", f.sid, f.copy, f.call, f.council, stamped(f, stamps, "at"), f["for"] }, 7)
  end,
  decode = function(body)
    local v = split(body, 7)
    if not v then return nil end
    local f = { kind = "V", sid = sid(v[2]), copy = number(v[3], 2, 1, 40), call = stamp(v[4]),
      council = stamp(v[5]), at = stamp(v[6]) }
    if not (f.sid and f.copy and f.call and f.council and f.at) then return nil end
    if v[7] ~= "" then
      f["for"] = name(v[7])
      if not f["for"] then return nil end
    end
    return f
  end,
}

-- T;sid;copy;call;rev;council;passed;waiting;noaddon;votes, votes as voter=person.
codecs.T = {
  encode = function(f, stamps)
    local votes = {}
    for i, vote in ipairs(f.votes or {}) do votes[i] = { name = vote.voter, person = vote.person } end
    return join({ "T", f.sid, f.copy, f.call, stamped(f, stamps, "rev"), f.council, f.passed, f.waiting,
      f.noaddon, joinPairs(votes, "person") }, 10)
  end,
  decode = function(body)
    local v = split(body, 10)
    if not v then return nil end
    local f = { kind = "T", sid = sid(v[2]), copy = number(v[3], 2, 1, 40), call = stamp(v[4]),
      rev = stamp(v[5]), council = stamp(v[6]), passed = number(v[7], 2, 0, 40),
      waiting = number(v[8], 2, 0, 40), noaddon = number(v[9], 2, 0, 40), votes = {} }
    local list = pairsOf(v[10], name)
    if not (f.sid and f.copy and f.call and f.rev and f.council and f.passed and f.waiting and f.noaddon
      and list) or f.noaddon > f.waiting then return nil end
    for i, pair in ipairs(list) do f.votes[i] = { voter = pair[1], person = pair[2] } end
    return f
  end,
}

local function onGroup(channel)
  return channel == "RAID" or channel == "PARTY"
end

-- Sent on the group channel by the game-named loot master (none with master loot off).
local function fromLootMaster(sender, channel)
  if not onGroup(channel) then return false, "it didn't come on the group channel" end
  local master = ns.Roles.LootMaster()
  if not master then return false, "master loot is off" end
  if sender ~= master then return false, "they aren't the loot master" end
  return true
end

-- B, L and R: from the loot master, for a session of theirs that hasn't ended.
local function ownSession(f, sender, channel)
  local ok, why = fromLootMaster(sender, channel)
  if not ok then return false, why end
  if ns.SessionStore.Ended(sender, f.sid) then return false, "session " .. f.sid .. " has ended" end
  return true
end

-- Whispered to this copy while its player is the loot master.
local function toLootMaster(channel)
  if channel ~= "WHISPER" then return false, "it wasn't whispered" end
  if not ns.IsPlayer(ns.Roles.LootMaster()) then return false, "this player isn't the loot master" end
  return true
end

-- X: whispered to the loot master's copy by a group member who may answer the copy's open call.
local function mayAnswer(f, sender, channel)
  local ok, why = toLootMaster(channel)
  if not ok then return false, why end
  if not ns.Hub.InGroup(sender) then return false, "they aren't in the group" end
  local call = ns.SessionStore.OpenCall(ns.Roles.LootMaster(), f.sid, f.copy)
  if not call or call.rev ~= f.call then return false, "call " .. f.call .. " isn't open" end
  if call.mode == "OPEN" or call.mode == "LC" then return true end
  for _, each in ipairs(call.names) do
    if each == sender then return true end
  end
  return false, "they aren't named in the call"
end

-- W: as X, for a council request (an LC call).
local function mayWant(f, sender, channel)
  local ok, why = mayAnswer(f, sender, channel)
  if not ok then return false, why end
  if ns.SessionStore.OpenCall(ns.Roles.LootMaster(), f.sid, f.copy).mode ~= "LC" then
    return false, "call " .. f.call .. " isn't a council request"
  end
  return true
end

-- V: whispered to the loot master's copy by a group member on its council now, under a council (U)
-- at or after the one that last added them, for the copy's open council request, for someone who
-- wants it (an A answer of W or H) or no one (10.9, 10.10). The loot master's own U and A are
-- applied to its own store as they leave.
local function mayVote(f, sender, channel)
  local ok, why = toLootMaster(channel)
  if not ok then return false, why end
  if not ns.Hub.InGroup(sender) then return false, "they aren't in the group" end
  local master = ns.Roles.LootMaster()
  local since
  for _, member in ipairs((ns.SessionStore.Council(master) or {}).members or {}) do
    if member.name == sender then since = member.since end
  end
  if not since then return false, "they aren't on the council" end
  if f.council < since then
    return false, "council " .. f.council .. " is from before they were last added"
  end
  local call = ns.SessionStore.OpenCall(master, f.sid, f.copy)
  if not call or call.rev ~= f.call or call.mode ~= "LC" then
    return false, "call " .. f.call .. " isn't an open council request"
  end
  if f["for"] then
    local relay = ns.SessionStore.Relays(master, f.sid, f.copy, f.call)[f["for"]]
    if not relay or relay.answer == "-" then return false, f["for"] .. " doesn't want it" end
  end
  return true
end

-- When each sender's last catch-up request was accepted.
local asked = {}

local rules = {
  B = ownSession, L = ownSession, R = ownSession, A = ownSession, T = ownSession,
  E = function(_, sender, channel) return fromLootMaster(sender, channel) end,
  U = function(_, sender, channel) return fromLootMaster(sender, channel) end,
  X = mayAnswer, W = mayWant, V = mayVote,
  C = function(_, sender, channel)
    local ok, why = toLootMaster(channel)
    if not ok then return false, why end
    if not ns.Hub.InGroup(sender) then return false, "they aren't in the group" end
    if asked[sender] and GetTime() - asked[sender] < CATCH_UP_WAIT then
      return false, "they asked less than " .. CATCH_UP_WAIT .. " seconds ago"
    end
    return true
  end,
  -- The game delivers GUILD messages only from the player's own guild, which is the check (10.11).
  P = function(_, sender, channel)
    if channel == "GUILD" then return true end
    if not onGroup(channel) then return false, "presence only comes to the group or the guild" end
    if not ns.Hub.InGroup(sender) then return false, "they aren't in the group" end
    return true
  end,
}

-- Marks an accepted Pass in the loot master's roll-off (the loot master's sessions, below).
local passedOn

-- An answer (X or W) the loot master's copy kept, as the player's newest for its call: a Pass marks
-- the roll-off, and Session.onAnswer(fields, name), when set, is told of either (#342: the council's
-- relay).
local function answered(f, who)
  if not ns.SessionStore.Answer(ns.Roles.LootMaster(), f, who) then return end
  if f.kind == "X" then passedOn(f, who) end
  if Session.onAnswer then Session.onAnswer(f, who) end
end

-- What an accepted one does: B, L, R, A, T, U, X and W go to the session store (a new X also to the
-- roll-off, a new X or W to Session.onAnswer); C, E, P and V are handed to Session.onCatchUp(sender),
-- Session.onSummary(fields, sender), Session.onPresence(fields, sender, channel) and
-- Session.onVote(fields, sender) when set (#316, #243, #253).
local function store(f, sender) ns.SessionStore.Apply(sender, f) end
local applies = {
  B = store, L = store, R = store, A = store, T = store, U = store,
  X = answered, W = answered,
  V = function(f, sender) if Session.onVote then Session.onVote(f, sender) end end,
  C = function(_, sender)
    asked[sender] = GetTime()
    if Session.onCatchUp then Session.onCatchUp(sender) end
  end,
  E = function(f, sender) if Session.onSummary then Session.onSummary(f, sender) end end,
  P = function(f, sender, channel) if Session.onPresence then Session.onPresence(f, sender, channel) end end,
}

-- 10.6's keys: the newest listing per item copy, the newest call or result per item copy, the
-- player's newest answer (Pass or Want it) per call, the newest relay per person per item copy, the
-- newest tally per item copy, the newest vote per call, one U, one C, the newest E, the newest P per
-- channel.
local keys = {
  B = function(f) return "listing:" .. f.sid .. ":" .. f.copy end,
  L = function(f) return "stage:" .. f.sid .. ":" .. f.copy end,
  R = function(f) return "stage:" .. f.sid .. ":" .. f.copy end,
  X = function(f) return "answer:" .. f.sid .. ":" .. f.copy .. ":" .. f.call end,
  W = function(f) return "answer:" .. f.sid .. ":" .. f.copy .. ":" .. f.call end,
  A = function(f) return "relay:" .. f.sid .. ":" .. f.copy .. ":" .. f.name end,
  T = function(f) return "tally:" .. f.sid .. ":" .. f.copy end,
  V = function(f) return "vote:" .. f.sid .. ":" .. f.copy .. ":" .. f.call end,
  U = function() return "U" end,
  C = function() return "C" end,
  E = function() return "E" end,
  P = function(_, to) return "P:" .. (to or "group") end,
}

for kind, codec in pairs(codecs) do
  Session.Register(kind, { encode = codec.encode, decode = codec.decode, allow = rules[kind],
    apply = applies[kind], key = keys[kind], guild = kind == "P" })
end

-- The loot session (#242; spec 10.7, 10.10) ---------------------------------------------------------
-- The loot master's copy runs its own sessions from the drop records (Drops) and the roll-offs
-- (Rolls). A session is the held copies of one corpse, numbered in the order they were recorded. It
-- sends each copy's listing (B) once the copy is held and waits for an award, and again when its
-- boss, its answer or its session's count of copies changes; each roll call and re-roll (L) as it is
-- called; each award, undo and reassignment (R) as the owed ledger makes it, and a result of none
-- when a call ends with no award. It runs only while the player is the game-named loot master, in
-- officer mode, in a guild run and out of practice mode: a waiting message that no longer may go is
-- dropped unsent. What it sends is applied to its own store as it leaves, with its stamps, so a Pass
-- is checked against the call as sent. Every copy offers Pass (Session.Pass), shows the sessions it
-- holds (Session.View), and ends the previous loot master's sessions when the game names another.
-- Saved (#316): the loot master's own sessions, the stamps and the player's Passes are kept in
-- BureaucracyForeverDB.session with the session store, so a /reload or logout loses nothing; and the
-- catch-up (10.12): members ask with C, the loot master's copy answers and sends E every 2 minutes.
local MAX_COPIES = 40
local MAX_LIVE = 100
local UPPER = { hr = "HR", sr = "SR", open = "OPEN" }
local ANSWER = { hr = "HR", hrroll = "HR", sr = "SR", srroll = "SR", open = "OPEN" }

-- The loot master's own sessions: sessions[sid] = { sid, corpse, count (its copies), at, order };
-- corpse[corpse] = the sid of that corpse's live session; copies[dropId] = { sid, copy, answer =
-- { answer, names }, listing (what its last B said), stage (what its last L or R said), calls (the
-- roll-off's call number for each L's rev), retired (its session ended), went = { listing, stage }
-- (what its last B and last L or R that left the queue said), council (the number of its council
-- request while one is open, #342) }; opened counts the sessions opened.
local own = { sessions = {}, corpse = {}, copies = {}, opened = 0 }
-- The player's own answers, by owner;sid;copy;call: true for a Pass, { worn } for a Want it (#342).
-- Saved; the add-on can't tell when the game has sent one, so after a /reload or logout each is
-- whispered again while its call is open (a repeat changes nothing on the loot master's copy).
local passes = {}

-- Binds own, passes and the stamps to the saved data. What a copy last queued but never sent is
-- forgotten, so the next look sends it again: a /reload empties the queue.
ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name then return end
  local db = Session.saved
  for _, field in ipairs({ "own", "passes", "stamps" }) do
    if type(db[field]) ~= "table" then db[field] = {} end
  end
  for _, field in ipairs({ "sessions", "corpse", "copies" }) do
    if type(db.own[field]) ~= "table" then db.own[field] = {} end
  end
  db.own.opened = tonumber(db.own.opened) or 0
  own, passes, last = db.own, db.passes, db.stamps
  for _, entry in pairs(own.copies) do
    local went = entry.went or {}
    entry.listing, entry.stage = went.listing, went.stage
  end
end)

local function me() return bare(ns.PlayerName() or "") end

local function running()
  return ns.IsPlayer(ns.Roles.LootMaster()) and ns.Roles.IsOfficerMode() and not ns.Practice()
    and not ns.Selection.IsQuiet()
end
-- Whether this copy runs the loot session, and may send its council's messages (#342).
Session.Running = running

local function live(sessionId)
  return own.sessions[sessionId] ~= nil and not ns.SessionStore.Ended(me(), sessionId)
end

-- Ends one of the loot master's own sessions: nothing more is sent for it. Its copies awarded stay
-- with it; one still waiting for an award joins a new session if the player is loot master again.
local function endOwn(sessionId)
  local session = own.sessions[sessionId]
  if not session then return end
  ns.SessionStore.End(me(), sessionId)
  own.sessions[sessionId] = nil
  if own.corpse[session.corpse] == sessionId then own.corpse[session.corpse] = nil end
  for id, entry in pairs(own.copies) do
    if entry.sid == sessionId then entry.retired = true end
    if entry.sid == sessionId and not (ns.Drops.Get(id) or {}).key then own.copies[id] = nil end
  end
  log("ended session " .. sessionId .. ".")
end

-- A new session for a corpse. At the 101st live one the oldest whose copies are all awarded is
-- retired first, else the oldest (10.7).
local function openSession(corpse)
  local oldest, done
  local count = 0
  for sessionId, session in pairs(own.sessions) do
    count = count + 1
    local awarded = true
    for _, entry in pairs(own.copies) do
      if entry.sid == sessionId and not (entry.stage or ""):find("^A;") then awarded = false end
    end
    if not oldest or session.order < oldest.order then oldest = session end
    if awarded and (not done or session.order < done.order) then done = session end
  end
  if count >= MAX_LIVE then endOwn((done or oldest).sid) end
  local sessionId
  repeat sessionId = ns.Sync.NewMsgId()
  until not own.sessions[sessionId] and not ns.SessionStore.Get(me(), sessionId)
  Session.Keep()
  own.opened = own.opened + 1
  own.sessions[sessionId] = { sid = sessionId, corpse = corpse, count = 0, order = own.opened }
  own.corpse[corpse] = sessionId
  return own.sessions[sessionId]
end

-- A look again after RETRY seconds, once, while sends are refused (a full queue).
local RETRY = 5
local schedule
local retrying = false
local function retryLater()
  if retrying then return end
  retrying = true
  C_Timer.After(RETRY, function()
    retrying = false
    schedule()
  end)
end

-- Sends one of the loot master's own messages about a copy, under the copy's rev sequence. what is
-- what it says (the entry's listing or stage); a message dropped unsent or refused clears it, so the
-- next look sends it again, and a refused one asks for that look in RETRY seconds. sent(values) is
-- told its stamps as it leaves.
local function sendOwn(kind, entry, field, what, fields, stamps, sent)
  local sessionId = entry.sid
  fields.kind, fields.sid, fields.copy = kind, sessionId, entry.copy
  stamps.rev = "copy:" .. sessionId .. ":" .. entry.copy
  entry[field] = what
  local function forget()
    if entry[field] == what then entry[field] = nil end
  end
  local ok, why = Session.Send(kind, fields, { stamps = stamps,
    still = function()
      local still = running() and live(sessionId)
      if not still then forget() end
      return still
    end,
    sent = function(values)
      local applied = {}
      for key, value in pairs(fields) do applied[key] = value end
      for key, value in pairs(values) do applied[key] = value end
      ns.SessionStore.Apply(me(), applied)
      entry.went = entry.went or {}
      entry.went[field] = what
      if sent then sent(values) end
    end })
  if not ok and why ~= "it is malformed" and not why:find("too long") then
    forget()
    retryLater()
  end
end

local function bossName(drop)
  local snapshot = drop.raid and ns.Raids.Get(drop.raid)
  for _, boss in ipairs(snapshot and snapshot.bosses or {}) do
    if boss.id == drop.boss then return boss.name end
  end
end

-- The copy's listing (B): the answer is the loot list's while the copy waits for an award, else the
-- one last sent.
local function listing(drop, entry, row)
  if row then entry.answer = { ANSWER[row.kind], row.kind == "open" and {} or row.names } end
  local session = own.sessions[entry.sid]
  local info = drop.raid and ns.Raids.Info(drop.raid)
  local fields = { copies = session.count, raid = info and info.code, boss = bossName(drop),
    item = drop.item, answer = entry.answer[1], names = entry.answer[2] }
  -- Kept as its CRC-32 and length: saved, and 40 holders' names would pass the helper's 1,000-byte
  -- limit for a saved string (spec 8.3).
  local text = table.concat({ fields.copies, tostring(fields.raid), tostring(fields.boss), fields.item,
    fields.answer, table.concat(fields.names, ",") }, ";")
  local what = ns.Digest.Crc32(text) .. ":" .. #text
  if entry.listing == what then return end
  sendOwn("B", entry, "listing", what, fields, { at = function() return session.at or "sessions" end },
    function(values) session.at = session.at or values.at end)
end

-- The copy's stage: its award (R A), its roll-off's open call (L), its council request (an L of mode
-- LC, #342), or, after any of them, none (R N). An award or a roll-off ends the council request.
local function stage(drop, entry)
  local award = drop.key and ns.Records.Get(drop.key)
  local off = ns.Rolls.Result(drop.id)
  local what, kind, fields
  if award and not award.voided then
    what, kind = "A;" .. drop.key, "R"
    local winner = award.char
    if award.method == "DISENCHANT_BANK" then
      -- Owed to the raid's pick as it was when awarded; a name the codec would refuse goes as no one.
      winner = drop.char
      if winner and not characterName(winner) then
        log("a disenchant/bank recipient that can't be sent is left out: " .. tostring(winner))
        winner = nil
      end
    end
    fields = { outcome = "A", method = award.method, roll = award.roll, winner = winner, key = drop.key }
    entry.council = nil
  elseif off and not off.over then
    local called = {}
    if off.total then
      for i, each in ipairs(off.entries) do called[i] = each.name end
    end
    what, kind = "L;" .. off.call, "L"
    fields = { mode = UPPER[off.kind], round = off.round, names = called }
    entry.council = nil
  elseif entry.council then
    what, kind = "LC;" .. entry.council, "L"
    fields = { mode = "LC", round = 1, names = {} }
  elseif entry.called and entry.stage ~= "N" then
    what, kind, fields = "N", "R", { outcome = "N" }
  end
  if not what or what == entry.stage then return end
  -- Once a call or a result has been queued, members may hold it: a later none must reach them, so
  -- it is tried again (a refused one included) until it goes.
  if kind == "L" or fields.outcome == "A" then entry.called = true end
  local call = off and off.call
  sendOwn(kind, entry, "stage", what, fields, {}, kind == "L" and function(values)
    entry.calls[values.rev] = call
  end or nil)
end

-- Brings the loot master's sessions up to date with the drops and roll-offs.
local function refresh()
  if not running() then return end
  local rows = {}
  for _, row in ipairs(ns.Loot.Rows()) do
    if row.drop then rows[row.drop] = row end
  end
  local drops = ns.Drops.List()
  for _, drop in ipairs(drops) do
    local entry = own.copies[drop.id]
    local waits = rows[drop.id] ~= nil and (drop.state == "held" or drop.state == "unresolved")
      and not drop.key and not drop.practice
    if entry and entry.retired and waits then entry = nil end
    if not entry and waits then
      local corpse = tostring(drop.corpse)
      local session = own.sessions[own.corpse[corpse] or ""]
      if not session or session.count >= MAX_COPIES then session = openSession(corpse) end
      session.count = session.count + 1
      own.copies[drop.id] = { sid = session.sid, copy = session.count, calls = {} }
      -- A new copy's sequence never gave a stamp, so it starts at the clock.
      Session.SetLastStamp("copy:" .. session.sid .. ":" .. session.count, time() - 1)
    end
  end
  for _, drop in ipairs(drops) do
    local entry = own.copies[drop.id]
    if entry and not entry.retired then
      listing(drop, entry, rows[drop.id])
      stage(drop, entry)
    end
  end
end

-- One look after the moves of a click are done: a reassignment is one R, not an undo and an award.
local pending = false
schedule = function()
  if pending then return end
  pending = true
  C_Timer.After(0, function()
    pending = false
    refresh()
  end)
end

passedOn = function(f, sender)
  for id, entry in pairs(own.copies) do
    if entry.sid == f.sid and entry.copy == f.copy and not entry.retired then
      local off = ns.Rolls.Result(id)
      if off and not off.over and entry.calls[f.call] == off.call then
        local ok, why = ns.Rolls.Pass(id, sender)
        if not ok then log("didn't mark " .. sender .. " passed: " .. why .. ".") end
      end
    end
  end
end

local function mayPass(call, who)
  if call.mode == "OPEN" or call.mode == "LC" then return true end
  for _, each in ipairs(call.names) do
    if each == who then return true end
  end
  return false
end

-- The player's answer to a copy's open call in the game-named loot master's session: a Pass (X), or
-- a Want it (W) carrying items, what the player wears. Whispered to the loot master, or on the loot
-- master's own copy applied there and never sent. Returns true (with "already" for the same answer
-- again on the call), or nil and why: "no loot master", "no call" (the copy has no open call), "not
-- in it" (the call doesn't name the player), "not a council request" (a Want it on a roll call) or
-- Session.Send's.
local function respond(kind, sessionId, copy, items)
  local master = ns.Roles.LootMaster()
  if not master then return nil, "no loot master" end
  local call = ns.SessionStore.OpenCall(master, sessionId, copy)
  if not call then return nil, "no call" end
  local player = me()
  if not mayPass(call, player) then return nil, "not in it" end
  if kind == "W" and call.mode ~= "LC" then return nil, "not a council request" end
  local key = table.concat({ master, sessionId, copy, call.rev }, ";")
  local given = passes[key]
  if given ~= nil and (given == true) == (kind == "X") then return true, "already" end
  local fields = { sid = sessionId, copy = copy, call = call.rev, worn = kind == "W" and items or nil }
  if ns.IsPlayer(master) then
    fields.kind, fields.at = kind, Session.NextStamp("answer:" .. key)
    Session.SetLastStamp("answer:" .. key, fields.at)
    answered(fields, player)
  else
    local ok, why = Session.Send(kind, fields, { to = master, stamps = { at = "answer:" .. key } })
    if not ok then return nil, why end
  end
  Session.Keep()
  passes[key] = kind == "X" or { worn = items or {} }
  Session.Changed()
  return true
end

-- The player passes on a copy's open call: respond's X.
function Session.Pass(sessionId, copy)
  return respond("X", sessionId, copy)
end

-- The player wants a copy put to the council (an open LC call), wearing items (up to two item:...
-- texts, #342): respond's W. A Want it after a Pass, or a Pass after a Want it, is the newer answer.
function Session.Want(sessionId, copy, items)
  return respond("W", sessionId, copy, items)
end

-- The loot master puts one of its own listed copies to the council (#342): its stage becomes an LC
-- call, sent as it leaves the queue and applied to its own store then (SessionStore.OpenCall shows
-- it once it has left). Returns true, or nil and why: "not running" (not the loot master, members'
-- mode, practice mode or not a guild run), "not listed" (not a live copy of its own whose listing has
-- left), "awarded" or "rolling" (a roll-off is open on it). A second request opens a new call.
function Session.Request(sessionId, copy)
  if not running() then return nil, "not running" end
  for id, entry in pairs(own.copies) do
    if entry.sid == sessionId and entry.copy == copy and not entry.retired and live(sessionId)
      and entry.went and entry.went.listing then
      local drop = ns.Drops.Get(id)
      if drop and drop.key then return nil, "awarded" end
      local off = ns.Rolls.Result(id)
      if off and not off.over then return nil, "rolling" end
      entry.council = (entry.council or 0) + 1
      schedule()
      return true
    end
  end
  return nil, "not listed"
end

-- Ends the copy's council request with no award: a result of none (R N). Returns true, or nil and
-- "no request".
function Session.EndRequest(sessionId, copy)
  for _, entry in pairs(own.copies) do
    if entry.sid == sessionId and entry.copy == copy and entry.council then
      entry.council = nil
      schedule()
      return true
    end
  end
  return nil, "no request"
end

-- The sessions this copy holds, for the screens (members' view, the loot list, council voting),
-- newest first: { owner, sid, at, ended, copies } each, its copies by number, each listed one as
-- { copy, listing (its B's fields), stage (its newest L or R's fields, or nil), call (its open call's
-- L fields, or nil), canPass (the player may Pass that call), passed (the player passed it), wanted
-- (the player's Want it's worn items, when they want it) }.
function Session.View()
  local list, player = {}, me()
  for _, session in ipairs(ns.SessionStore.List()) do
    local copies = {}
    for copy, held in pairs(session.items) do
      if held.listing then
        local call = ns.SessionStore.OpenCall(session.owner, session.sid, copy)
        local passed = call and passes[table.concat({ session.owner, session.sid, copy, call.rev }, ";")]
        copies[#copies + 1] = { copy = copy, listing = held.listing, stage = held.stage, call = call,
          canPass = call ~= nil and session.owner == ns.Roles.LootMaster() and mayPass(call, player),
          passed = passed == true, wanted = type(passed) == "table" and passed.worn or nil }
      end
    end
    table.sort(copies, function(a, b) return a.copy < b.copy end)
    list[#list + 1] = { owner = session.owner, sid = session.sid, at = session.at,
      ended = session.ended == true, copies = copies }
  end
  return list
end

-- The catch-up (10.12; #316) ---------------------------------------------------------------------------
-- A member's copy asks the game-named loot master with a whispered C, at most once every 30 seconds:
-- at login or /reload in a group, on joining a group, on dropping the loot master's incomplete
-- chunked message, and after a second look 10 seconds on, when it lacks a session's copy or an E's
-- digest or council differs. The loot master's copy answers on the group channel, one answer at a
-- time: its council (U) first, then each held copy of its live sessions (its B, then its newest L or
-- R, and for an open council request each A and the newest T, each with the rev it was last sent
-- with), open calls first, then the rest newest session first, then an E, built as it leaves with
-- its council's rev. It sends an E every 2 minutes too while it holds a live session.
local ASK_EVERY = 30
local SECOND_LOOK = 10
local SUMMARY_EVERY = 120
local ANSWER_WAITING = 50

-- askedAt: when a C was last tried; later: a look waits for the 30 seconds to pass.
local askedAt, later = nil, false

-- Whispers C to the game-named loot master, or once 30 seconds have passed since the last one.
local ask
local function askLater(wait)
  if later then return end
  later = true
  C_Timer.After(wait, function()
    later = false
    ask()
  end)
end

ask = function()
  local lootMaster = ns.Roles.LootMaster()
  -- Practice mode sends no loot session message.
  if not IsInGroup() or not lootMaster or ns.IsPlayer(lootMaster) or ns.Practice() then return end
  local wait = askedAt and askedAt + ASK_EVERY - GetTime() or 0
  if wait > 0 then return askLater(wait) end
  -- Each try counts as the last C, so two never leave less than 30 seconds apart, even after the
  -- queue held one or the game refused it: one whose first try comes too soon (another queued
  -- before it went first) is dropped and asks again once its time comes.
  local tried = false
  local ok, why = Session.Send("C", {}, { to = lootMaster, still = function()
    if ns.Practice() then return false end
    if not tried and askedAt and GetTime() - askedAt < ASK_EVERY then
      askLater(askedAt + ASK_EVERY - GetTime())
      return false
    end
    tried, askedAt = true, GetTime()
    return true
  end })
  -- A full queue drains: it asks again then. Out of the group, joining again asks.
  if not ok and why == "the sending queue is full" then askLater(RETRY) end
end

-- The second look (10.12): 10 seconds after a session or copy was found lacking or an E differed,
-- and once the loot master's messages have stopped arriving for 10 seconds (one may still be on its
-- way), it asks if this copy still differs.
local heardAt, looking = -math.huge, false
local function secondLook(wait)
  if looking then return end
  looking = true
  C_Timer.After(wait or SECOND_LOOK, function()
    looking = false
    local quiet = GetTime() - heardAt
    if quiet < SECOND_LOOK then return secondLook(SECOND_LOOK - quiet) end
    local lootMaster = ns.Roles.LootMaster()
    if lootMaster and ns.SessionStore.Differs(lootMaster) then ask() end
  end)
end

-- An accepted B, L, R, A, T or U from the loot master: a copy it now lacks is looked at again.
local function heard(owner)
  heardAt = GetTime()
  if ns.SessionStore.Lacking(owner) then secondLook() end
end
for _, kind in ipairs({ "B", "L", "R", "A", "T", "U" }) do
  local apply = kinds[kind].apply
  kinds[kind].apply = function(f, sender, channel)
    apply(f, sender, channel)
    heard(sender)
  end
end

Session.onIncomplete = function(sender)
  if sender == ns.Roles.LootMaster() then ask() end
end

Session.onSummary = function(f, owner)
  local ended = ns.SessionStore.Summarize(owner, f)
  if not ended then return end
  if #ended > 0 then
    log("ended " .. owner .. "'s sessions " .. table.concat(ended, ", ") .. ": their E doesn't list them.")
  end
  if ns.SessionStore.Differs(owner) then secondLook() end
end

-- The loot master's live sessions, newest first, that members can hold (their first B has left).
local function liveSessions()
  local list = {}
  for _, session in ipairs(ns.SessionStore.List()) do
    if session.owner == me() and not session.ended and session.at and live(session.sid) then
      list[#list + 1] = session
    end
  end
  return list
end

-- Sends a message of the answer, unkeyed, while the player runs the session (and sessionId, when
-- given, is live); left() is told once, when it has left the queue or been dropped from it.
local function sendAnswer(kind, fields, sessionId, left, stamps)
  local gone = false
  local function once()
    if not gone then
      gone = true
      left()
    end
  end
  return Session.Send(kind, fields, { unkeyed = left ~= nil, stamps = stamps,
    still = function()
      local still = running() and (not sessionId or live(sessionId))
      if not still and left then once() end
      return still
    end,
    sent = function()
      if kind == "E" then
        -- An E is built as it leaves: its council and digests are those of the moment.
        fields.council = (ns.SessionStore.Council(me()) or {}).rev
        for i, session in ipairs(liveSessions()) do
          fields.sessions[i] = { sid = session.sid, digest = ns.SessionStore.Digest(me(), session.sid) }
        end
      end
      if left then once() end
    end })
end

-- An E of the live sessions; keyed, so a newer one replaces it while held, unless it ends an answer.
local function sendSummary(left)
  return sendAnswer("E", { sessions = {} }, nil, left, { at = "sessions" })
end

-- The answer under way: { list = { { kind, fields, sid } }, next, waiting (queued, not yet left) };
-- again: a request came while it was under way; due: one waits to start (held in a boss fight).
local answer, again, due, fighting = nil, false, false, false

-- The answer's messages in 10.12's order, its E last.
local function answerList()
  local calls, rest = {}, {}
  for _, session in ipairs(liveSessions()) do
    local numbers = {}
    for copy, held in pairs(session.items) do
      if held.listing then numbers[#numbers + 1] = copy end
    end
    table.sort(numbers)
    for _, copy in ipairs(numbers) do
      local held = session.items[copy]
      local into = held.stage and held.stage.kind == "L" and calls or rest
      into[#into + 1] = { "B", held.listing, session.sid }
      if held.stage then into[#into + 1] = { held.stage.kind, held.stage, session.sid } end
      -- An open council request's relays and newest tally, after its L.
      ns.SessionStore.EachRelay(me(), session.sid, copy, function(fields)
        into[#into + 1] = { fields.kind, fields, session.sid }
      end)
    end
  end
  -- The council first.
  local list = {}
  local council = ns.SessionStore.Council(me())
  if council then list[1] = { "U", council } end
  for _, item in ipairs(calls) do list[#list + 1] = item end
  for _, item in ipairs(rest) do list[#list + 1] = item end
  list[#list + 1] = { "E" }
  return list
end

local feed
local function feedSoon() C_Timer.After(0, function() feed() end) end

local function start()
  if not due or answer or fighting then return end
  due = false
  answer = { list = answerList(), next = 1, waiting = 0 }
  feed()
end

-- Puts the answer into the queue as room frees, at most 50 of it waiting; once all of it has left,
-- starts the one more asked for while it was sent.
feed = function()
  if answer and not running() then answer, again, due = nil, false, false end
  if not answer or fighting then return end
  local current = answer
  local function left()
    current.waiting = current.waiting - 1
    feedSoon()
  end
  while current.waiting < ANSWER_WAITING and current.next <= #current.list do
    local item = current.list[current.next]
    -- Built once the rest has left, so its digests are what was sent.
    if item[1] == "E" and current.waiting > 0 then return end
    -- Counted before it is queued: the queue may send it at once.
    current.waiting = current.waiting + 1
    local ok, why
    if item[1] == "E" then
      ok, why = sendSummary(left)
    else
      ok, why = sendAnswer(item[1], item[2], item[3], left)
    end
    if ok then
      current.next = current.next + 1
    else
      current.waiting = current.waiting - 1
      if why == "it is malformed" or why:find("too long") then
        current.next = current.next + 1
      else
        return C_Timer.After(RETRY, function() feed() end)
      end
    end
  end
  if current.next > #current.list and current.waiting == 0 then
    answer = nil
    if again then
      again, due = false, true
      start()
    end
  end
end

Session.onCatchUp = function()
  if not running() then return end
  if answer then
    again = true
  else
    due = true
    start()
  end
end

ns.On("ENCOUNTER_START", function() fighting = true end)
ns.On("ENCOUNTER_END", function()
  fighting = false
  start()
  feed()
end)

local function everyTwoMinutes()
  C_Timer.After(SUMMARY_EVERY, function()
    everyTwoMinutes()
    if running() and #liveSessions() > 0 then sendSummary() end
  end)
end

-- The loot master changes (10.10): every copy ends the previous one's sessions (their open calls
-- close, their listings and results stay, the answers held for them go), the previous loot master's
-- own included, and the new one doesn't take them over. Leaving the group forgets every session.
-- Joining one asks for a catch-up.
local master
local grouped = false
local function lootMasterChanged()
  if not IsInGroup() then
    ns.SessionStore.Clear()
    local db = Session.saved
    db.own, db.passes = { sessions = {}, corpse = {}, copies = {}, opened = 0 }, {}
    own, passes = db.own, db.passes
    for seq in pairs(last) do
      if seq ~= "sessions" then last[seq] = nil end
    end
    answer, again, due = nil, false, false
  end
  local now = ns.Roles.LootMaster()
  if master and now ~= master then
    if master == me() then
      for sessionId in pairs(own.sessions) do endOwn(sessionId) end
    end
    if #ns.SessionStore.EndOwner(master) > 0 then
      log("ended " .. master .. "'s sessions: they are no longer the loot master.")
    end
  end
  master = now
  if IsInGroup() and not grouped then ask() end
  grouped = IsInGroup()
  schedule()
end

-- At login or /reload: a loot master change missed while away ends every saved session whose owner
-- isn't the game-named loot master, this player's own included (10.10); then, in a group, it asks.
ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  if (isLogin or isReload) and IsInGroup() then
    local now = ns.Roles.LootMaster()
    if now ~= me() then
      for sessionId in pairs(own.sessions) do endOwn(sessionId) end
    end
    for _, session in ipairs(ns.SessionStore.List()) do
      if session.owner ~= now and not session.ended then
        ns.SessionStore.End(session.owner, session.sid)
        log("ended " .. session.owner .. "'s session " .. session.sid
          .. ": they are no longer the loot master.")
      end
    end
    -- Their councils go with them; the player's own when they aren't the loot master either.
    ns.SessionStore.EndCouncils(now)
    -- A Pass or Want it the /reload may have caught in the queue goes again while its call is open,
    -- out of practice mode (it stays saved for a later /reload).
    for key, given in pairs(ns.Practice() and {} or passes) do
      local owner, sessionId, copy, call = key:match("^(.+);(%w+);(%d+);(%d+)$")
      local open = owner == now and not ns.IsPlayer(now)
        and ns.SessionStore.OpenCall(owner, sessionId, tonumber(copy))
      if open and open.rev == tonumber(call) then
        local want = type(given) == "table"
        Session.Send(want and "W" or "X", { sid = sessionId, copy = open.copy, call = open.rev,
          worn = want and given.worn or nil },
          { to = now, stamps = { at = "answer:" .. key }, still = function() return not ns.Practice() end })
      end
    end
    grouped = false
  end
  lootMasterChanged()
end)
ns.On("PARTY_LOOT_METHOD_CHANGED", lootMasterChanged)
ns.On("GROUP_ROSTER_UPDATE", lootMasterChanged)
ns.Drops.OnChange(schedule)
ns.Raids.OnLoad(schedule)
-- Rolls loads after this file.
ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name then return end
  ns.Rolls.OnChange(schedule)
  everyTwoMinutes()
end)
