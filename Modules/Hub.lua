-- Hub: officers' hidden sync messages in and out (ADDON-SPEC.md 10, 10.2 to 10.4; #71, #25).
-- Checks each message's prefix and sender, hands its body to the handler for its type, and
-- rebuilds O messages from their chunks before applying the operation through Records. Sends
-- this add-on's own operations, and Q requests and resends, through one paced queue. Keeps who in
-- the group runs the add-on (P), shares the group's raid selection (S) and names the chooser (#62).
-- Trades what each add-on holds (H) and asks for what differs (C), for catch-up (#20), and answers
-- a C with the operations its sender lacks, applying such replies with the forwarder kept (#114).
-- Takes and sends nothing in members' mode, and in officer mode acts on a message only from a sender
-- the raid it belongs to lists as an officer (spec 10.2a, Roles; #220), checked before a chunk is
-- kept or an answer sent. Its one queue also carries the loot session's BFSESS1 messages (Session,
-- spec 10.6; #224): to the group, as a whisper to any group member, or on the GUILD channel.
local _, ns = ...

local Hub = {}
ns.Hub = Hub

local bare = ns.Rules.Bare
local Sync = ns.Sync

-- The game delivers only registered prefixes: the newer ones are registered so the add-on can
-- tell the officer it needs updating (conductor's call, #71, 2026-10-15).
local NEWEST = 5
local RETRY_EVERY, RETRIES = 10, 3
local MAX_PARTIAL = 4

local handlers = {}
local noticed = {}
-- Whether members' mode was logged as ignoring messages, since the last snapshot loaded.
local memberNoted = false

-- handler(body, sender) for messages whose body starts with "<kind>;"; sender is a bare name.
function Hub.Register(kind, handler)
  handlers[kind] = handler
end

-- Whether the bare name is in the player's group (spec 10: members only).
local function inGroup(name)
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do
      local member = GetRaidRosterInfo(i)
      if member and bare(member) == name then return true end
    end
    return false
  end
  for i = 1, GetNumGroupMembers() - 1 do
    local member = ns.UnitName("party" .. i)
    if member and bare(member) == name then return true end
  end
  return false
end
Hub.InGroup = inGroup

function Hub.Receive(prefix, body, sender)
  local version = tonumber(tostring(prefix):match("^BFLOOT(%d)$"))
  if not version or version < 1 or version > NEWEST then return end
  sender = bare(tostring(sender))
  -- The group channel echoes the add-on's own messages: it holds those already.
  if ns.IsPlayer(sender) then return end
  if not inGroup(sender) then
    ns.Log("Sync: ignored a message from " .. sender .. ", who isn't in the group.")
    return
  end
  if version > 1 then
    if not noticed[version] then
      noticed[version] = true
      ns.Print("an officer's or Raid Lead's add-on in your group is newer than yours (sync version "
        .. version
        .. "): update Bureaucracy Forever to keep awards in sync.")
    end
    return
  end
  if not ns.Roles.IsOfficerMode() then
    if not memberNoted then
      memberNoted = true
      ns.Log("Sync: no raid is loaded, so officers' sync messages are ignored.")
    end
    return
  end
  local kind = tostring(body):match("^(%u);")
  local handler = kind and handlers[kind]
  if handler then return handler(body, sender) end
  ns.Log("Sync: ignored a " .. (kind or "malformed") .. " message from " .. sender .. ".")
end

-- Whether name (the sender when nil) is an officer of the loaded raid raidId (every loaded raid
-- when nil); logs the refusal of sender's message of this kind when not.
local function officer(kind, sender, raidId, name)
  if ns.Roles.IsOfficer(name or sender, raidId) then return true end
  local raid = raidId and ns.Raids.Get(raidId)
  ns.Log("Sync: refused " .. sender .. "'s " .. kind .. " message: " .. (name or sender) .. " isn't "
    .. (raid and ("an officer of raid " .. raid.code) or "an officer of any loaded raid") .. ".")
  return false
end

-- Whether an O (from author) or a C from sender passes the officer checks for raidId: an O's
-- author must be an officer, and so must its forwarder when the sender isn't the author.
local function chunkAllowed(kind, sender, author, raidId)
  if kind == "O" and not officer(kind, sender, raidId, author) then return false end
  if kind == "C" or bare(author) ~= sender then return officer(kind, sender, raidId) end
  return true
end

-- Incomplete O and C messages, by sender, kind and msgid (a C's reqid), and each sender's in the
-- order they started. An entry: { key, kind, sender, msgid, total, raid, author (nil for a C),
-- pieces = { [n] = piece }, count, lastAt (when the last new chunk came) }.
local partials, started = {}, {}

local function forget(entry)
  partials[entry.key] = nil
  local list = started[entry.sender]
  for i, other in ipairs(list) do
    if other == entry then table.remove(list, i) break end
  end
end

local function drop(entry, why)
  forget(entry)
  ns.Log("Sync: dropped " .. entry.sender .. "'s message " .. entry.msgid .. " (" .. why .. ").")
end

local function missing(entry)
  local list = {}
  for n = 1, entry.total do
    if not entry.pieces[n] then list[#list + 1] = n end
  end
  return table.concat(list, ",")
end

-- Every 10 seconds with no new chunk while chunks are missing, asks the sender for them; after
-- three asks, drops it. A new chunk starts the count again: a long C arrives paced over a minute.
-- Its raid must still be loaded and its sender still allowed (the list may have changed since).
local function retry(entry, asked, wait)
  C_Timer.After(wait or RETRY_EVERY, function()
    if partials[entry.key] ~= entry then return end
    local quiet = GetTime() - entry.lastAt
    if quiet < RETRY_EVERY then return retry(entry, 0, RETRY_EVERY - quiet) end
    if asked == RETRIES then return drop(entry, "chunks still missing") end
    local raidId = ns.Raids.FindByCode(entry.raid)
    if not (raidId and chunkAllowed(entry.kind, entry.sender, entry.author, raidId)) then
      return drop(entry, "its sender may no longer send it")
    end
    local body = "Q;" .. entry.msgid .. ";" .. missing(entry)
    Hub.sendRequest(entry.sender, body, raidId)
    retry(entry, asked + 1)
  end)
end

-- The award an operation names, as "Ana Vale's <item>" when held, for the officer.
local function awardName(op)
  local key = op.type == "award" and op.id or op.key
  local award = ns.Records.Get(key) or (op.type == "award" and op) or {}
  local item = award.item and (select(2, ns.GetItemInfo(award.item)) or ("item " .. award.item))
  if award.char and item then return award.char .. "'s " .. item .. " (" .. key .. ")" end
  return "award " .. key
end

-- Applies a whole operation to its raid through Records, with the author as its sender; via is
-- the bare name of whoever forwarded it (a catch-up reply, #114), nil for a direct message.
function Hub.Apply(op, raidId, author, via)
  local Records = ns.Records
  local fields = { id = op.id, at = op.at, practice = op.practice, raid = raidId, via = via,
    author = bare(author) }
  local ok, why
  if op.type == "award" then
    for _, field in ipairs({ "boss", "item", "char", "user", "method", "roll", "note" }) do
      fields[field] = op[field]
    end
    fields.sender = author
    ok, why = Records.Award(fields)
  elseif op.type == "confirm" then
    ok, why = Records.Confirm(op.key, fields)
  elseif op.type == "not-confirmed" then
    ok, why = Records.NotConfirmed(op.key, fields)
  elseif op.type == "void" then
    fields.reason = op.reason
    ok, why = Records.Void(op.key, fields)
  else
    local award = {}
    for field, value in pairs(op.award) do award[field] = value end
    award.sender = author
    ok, why = Records.Replace(op.key, award, fields)
  end
  if ok then return end
  if why == "key-conflict" then
    ns.Print(author .. " sent a different version of " .. awardName(op)
      .. ". The one already recorded is kept.")
  else
    ns.Log("Sync: " .. author .. "'s operation " .. op.id .. " was not recorded (" .. why .. ").")
  end
end

-- The ids of the operations held for a raid, in the order made or received.
local function heldIds(raidId)
  local ids = {}
  for n, op in ipairs(ns.Records.Ops(raidId)) do ids[n] = op.id end
  return ids
end

-- A whole message is forgotten: a late copy of one of its chunks starts a new message, which
-- Records replays once whole (an id held with the same payload changes nothing), so a msgid used
-- again for another operation still arrives.
local function complete(entry, raidId)
  forget(entry)
  local text = table.concat(entry.pieces, "", 1, entry.total)
  local whole = entry.kind == "O" and ns.OpText.Decode(text) or entry.kind == "C" and Sync.ParseIds(text)
  if not whole then
    return ns.Log("Sync: dropped " .. entry.sender .. "'s message " .. entry.msgid .. " (malformed).")
  end
  if entry.kind == "O" then
    -- An author other than the sender came forwarded, in a catch-up reply.
    local via = bare(entry.author) ~= entry.sender and entry.sender or nil
    return Hub.Apply(whole, raidId, entry.author, via)
  end
  local theirs, lacking = {}, {}
  for _, id in ipairs(whole) do theirs[id] = true end
  for _, id in ipairs(heldIds(raidId)) do
    if not theirs[id] then lacking[#lacking + 1] = id end
  end
  Hub.onCatchUp(entry.sender, entry.msgid, raidId, lacking)
end

-- Keeps a chunk of an O or C message (as Sync.ParseChunk or Sync.ParseRequest gives it) from
-- sender, and handles the message once all its chunks have arrived.
local function collect(kind, chunk, sender)
  local raidId, notice = ns.Raids.FindByCode(chunk.raid)
  if not raidId then
    return ns.Log("Sync: ignored " .. sender .. "'s message for raid " .. chunk.raid .. ": "
      .. (notice or "not loaded."))
  end
  if not chunkAllowed(kind, sender, chunk.author, raidId) then return end
  local key = sender .. ";" .. kind .. ";" .. chunk.msgid
  local entry = partials[key]
  if not entry then
    entry = { key = key, kind = kind, sender = sender, msgid = chunk.msgid, total = chunk.total,
      raid = chunk.raid, author = chunk.author, pieces = {}, count = 0 }
    started[sender] = started[sender] or {}
    if #started[sender] == MAX_PARTIAL then drop(started[sender][1], "too many incomplete") end
    partials[key] = entry
    table.insert(started[sender], entry)
    retry(entry, 0)
  elseif chunk.total ~= entry.total or chunk.raid ~= entry.raid or chunk.author ~= entry.author then
    return ns.Log("Sync: dropped a chunk of " .. sender .. "'s message " .. chunk.msgid
      .. " that doesn't match its others.")
  end
  if entry.pieces[chunk.n] then return end
  entry.pieces[chunk.n] = chunk.piece
  entry.count = entry.count + 1
  entry.lastAt = GetTime()
  if entry.count == entry.total then complete(entry, raidId) end
end

Hub.Register("O", function(body, sender)
  local chunk = Sync.ParseChunk(body)
  if not chunk then return ns.Log("Sync: dropped a malformed O message from " .. sender .. ".") end
  collect("O", chunk, sender)
end)

-- A catch-up request (spec 10.4): the ids the sender holds, whispered after an H of ours differed.
Hub.Register("C", function(body, sender)
  local chunk = Sync.ParseRequest(body)
  if not chunk then return ns.Log("Sync: dropped a malformed C message from " .. sender .. ".") end
  collect("C", chunk, sender)
end)

-- The end of a catch-up reply (spec 10.2): "D;reqid;count". Only logged: the operations came
-- before it as O messages. Taken only for a C this add-on sent, from an officer of its raid.
Hub.Register("D", function(body, sender)
  local reqid, count = body:match("^D;([a-z0-9]+);(%d%d?%d?)$")
  if not reqid or #reqid ~= 6 then
    return ns.Log("Sync: dropped a malformed D message from " .. sender .. ".")
  end
  local request = Hub.sent(reqid)
  if not (request and request.kind == "C") then
    return ns.Log("Sync: ignored " .. sender .. "'s D for " .. reqid
      .. ": no catch-up request of ours has it.")
  end
  if not officer("D", sender, request.raid) then return end
  ns.Log("Sync: " .. sender .. " answered catch-up request " .. reqid .. " with " .. tonumber(count)
    .. " operations.")
end)

-- A resend request for a message this add-on sent: "Q;msgid;1,3", from an officer of its raid.
Hub.Register("Q", function(body, sender)
  local msgid, list = body:match("^Q;([a-z0-9][a-z0-9][a-z0-9][a-z0-9][a-z0-9][a-z0-9]);([%d,]+)$")
  local chunks = {}
  for n in ((list or "") .. ","):gmatch("([^,]*),") do
    n = tonumber(n:match("^%d%d?%d?$"))
    if not n or n < 1 then msgid = nil break end
    chunks[#chunks + 1] = n
  end
  if not msgid then return ns.Log("Sync: dropped a malformed Q message from " .. sender .. ".") end
  local message = Hub.sent(msgid)
  if not message then
    return ns.Log("Sync: " .. sender .. " asked again for " .. msgid .. ", which is no longer held.")
  end
  if not officer("Q", sender, message.raid) then return end
  Hub.onRequest(sender, msgid, chunks)
end)

-- Sending (#25): this add-on's own operations go out as O messages, one at a time, paced so the
-- game doesn't throttle them, and held during boss fights. The queue lives only in this session:
-- the records stay in Records, and catch-up covers what was never sent. The pace and sizes are
-- cautious guesses, to check in a real raid (#22).
local PACE = 1          -- seconds between two messages
local FAILED_WAIT = 5   -- seconds before trying a message the game didn't send again
local QUEUE_SIZE = 100  -- messages waiting to be sent
local SENT_KEPT = 100   -- recent operations kept to resend: at least a full queue's worth

-- Each queued message: { body, target (a whisper; nil for the group), raid (the raid id a whisper
-- belongs to; nil for P and S), failed }. A loot session message (Hub.QueueSession) has its prefix
-- and no body: { prefix, build, size, key, target, channel ("GUILD" or nil), bodies, piece, failed }.
local queue, waiting, fighting, nextAt = {}, false, false, 0
local sent, sentOrder = {}, {}

-- The group's add-on channel, or nil when not in a group.
local function groupChannel()
  if IsInRaid() then return "RAID" end
  if GetNumGroupMembers() > 0 then return "PARTY" end
end

local function succeeded(result)
  local results = Enum and Enum.SendAddonMessageResult
  return result == true or result == ((results and results.Success) or 0)
end

-- How many messages wait: a loot session message counts each chunk it has still to send.
local function load()
  local count = 0
  for _, message in ipairs(queue) do
    count = count + (message.bodies and (#message.bodies - message.piece + 1) or message.size or 1)
  end
  return count
end

-- The queue less the messages keep(message) refuses, and how many those were.
local function filterQueue(keep)
  local kept = {}
  for _, message in ipairs(queue) do
    if keep(message) then kept[#kept + 1] = message end
  end
  local dropped = #queue - #kept
  queue = kept
  return dropped
end

-- Out of the group: nothing more is sent to it or as a whisper, and catch-up covers what was
-- waiting; a message on the GUILD channel needs no group, so it stays.
local function dropQueue()
  local dropped = filterQueue(function(message) return message.channel == "GUILD" end)
  if dropped == 0 then return end
  ns.Log("Sync: not in a group, so " .. dropped .. " messages weren't sent; catch-up covers them.")
end

-- Sends the message at the head of the queue, and says how long to wait before the next.
local function sendHead()
  -- A GUILD message the game refused waits its turn: another message goes first, so a guild channel
  -- that has stopped working never holds up the group's (10.11).
  local now = GetTime()
  if queue[1].retryAt and queue[1].retryAt > now then
    for i = 2, #queue do
      if not (queue[i].retryAt and queue[i].retryAt > now) then
        table.insert(queue, 1, table.remove(queue, i))
        break
      end
    end
    if queue[1].retryAt and queue[1].retryAt > now then return queue[1].retryAt - now end
  end
  local message = queue[1]
  message.retryAt = nil
  local channel = message.channel or groupChannel()
  if not channel then
    dropQueue()
    return 0
  end
  -- A BFLOOT1 whisper goes only to an officer still: the raid's list may have changed while it
  -- waited. A loot session whisper goes to anyone still in the group.
  local allowed = not message.target
    or (message.prefix and inGroup(message.target))
    or (not message.prefix and ns.Roles.IsOfficer(message.target, message.raid))
  if not allowed then
    table.remove(queue, 1)
    ns.Log("Sync: didn't send " .. (message.body or message.kind):sub(1, 1) .. " to " .. message.target
      .. ", who may no longer receive it.")
    return 0
  end
  -- A loot session message is built as it first leaves, with its stamps; until they are allowed
  -- (spec 10.7) it waits at the head. Once built it keeps its bodies, and so its stamps, to retry.
  -- One that may no longer go (its session ended, practice mode) is dropped, even mid-retry.
  if message.still and not message.still() then
    table.remove(queue, 1)
    return 0
  end
  if message.build and not message.bodies then
    message.bodies, message.piece = message.build(), 1
    if not message.bodies then return PACE end
  end
  local body = message.bodies and message.bodies[message.piece] or message.body
  local result = C_ChatInfo.SendAddonMessage(message.prefix or Sync.PREFIX, body,
    message.target and "WHISPER" or channel, message.target)
  if succeeded(result) then
    message.failed = nil
    if message.bodies and message.piece < #message.bodies then
      message.piece = message.piece + 1
    else
      table.remove(queue, 1)
      if message.left then message.left() end
    end
    return PACE
  end
  if not message.failed then
    message.failed = true
    ns.Log("Sync: the game didn't send a message (" .. tostring(result) .. "); trying it again.")
  end
  if message.channel == "GUILD" and #queue > 1 then
    message.retryAt = GetTime() + FAILED_WAIT
    return PACE
  end
  return FAILED_WAIT
end

-- True while sendHead runs. A message queued from inside it (a `sent` or `left` callback, or a hook
-- they trigger) must not start another send of the same head: it waits, and the pump that is
-- running goes on to it after the usual pace.
local sending = false

local pump
pump = function()
  if sending then return end
  waiting = false
  if fighting or #queue == 0 then return end
  local wait = nextAt - GetTime()
  if wait <= 0 then
    local head = queue[1]
    sending = true
    local ok, result = pcall(sendHead)
    sending = false
    if not ok then
      -- A callback raised: a message that failed while being built can never be sent, so it goes;
      -- the queue carries on after the usual pace, then the error is passed on.
      if head.build and not head.bodies then
        for i, message in ipairs(queue) do
          if message == head then table.remove(queue, i) break end
        end
      end
      nextAt = GetTime() + PACE
      if #queue > 0 then
        waiting = true
        C_Timer.After(PACE, pump)
      end
      error(result, 0)
    end
    wait = result
    nextAt = GetTime() + wait
    if #queue == 0 then return end
  end
  waiting = true
  C_Timer.After(wait, pump)
end

-- Queues messages (a list of { body, target }), all or none. Returns false and why not: "not in
-- a group" or "the sending queue is full"; uncapped ones are never refused for a full queue.
local function enqueue(messages, uncapped)
  if not groupChannel() then return false, "not in a group" end
  if not uncapped and load() + #messages > QUEUE_SIZE then return false, "the sending queue is full" end
  for _, message in ipairs(messages) do queue[#queue + 1] = message end
  if not waiting then pump() end
  return true
end

-- Queues a loot session message (Session.Send builds it): { prefix, kind, build() (its bodies, or
-- nil while its stamps must wait), still() (asked before each try: false drops it unsent; may be
-- nil), size (its chunks), key (which waiting message it replaces in a boss fight, or nil), target
-- (a whisper to a group member) or channel "GUILD", left() (told once the game has taken its last
-- piece) }. In a boss fight
-- it first drops every waiting message with its key that hasn't begun to leave (spec 10.6), so
-- that one is never sent. Returns false and why not: "not in a group", "not in a guild", the
-- whisper target "isn't in the group" or "the sending queue is full".
function Hub.QueueSession(message)
  if message.channel == "GUILD" then
    if not IsInGuild() then return false, "not in a guild" end
  elseif not groupChannel() then
    return false, "not in a group"
  elseif message.target and not inGroup(message.target) then
    return false, message.target .. " isn't in the group"
  end
  -- What it replaces counts as gone, but is dropped only once the new one fits.
  local function kept(other)
    return not (fighting and message.key) or other.bodies or other.key ~= message.key
  end
  local replaced = 0
  for _, other in ipairs(queue) do
    if not kept(other) then replaced = replaced + (other.size or 1) end
  end
  if load() - replaced + message.size > QUEUE_SIZE then return false, "the sending queue is full" end
  filterQueue(kept)
  queue[#queue + 1] = message
  if not waiting then pump() end
  return true
end

-- Keeps a sent message's bodies, its kind ("O" or "C") and raid id, so a Q for its chunks can be
-- answered and a Q or D checked against its raid's officers.
local function remember(msgid, bodies, kind, raidId)
  sent[msgid] = { bodies = bodies, kind = kind, raid = raidId }
  sentOrder[#sentOrder + 1] = msgid
  if #sentOrder > SENT_KEPT then sent[table.remove(sentOrder, 1)] = nil end
end

-- Sends an operation made on this add-on (as Records returns it) to the group, for its raid id.
-- Returns true once queued; otherwise logs why, and the record waits for catch-up. Never call it
-- for an operation received from another officer: those are never sent again.
function Hub.SendOp(op, raidId)
  local snapshot = raidId and ns.Raids.Get(raidId)
  if not snapshot then
    ns.Log("Sync: " .. op.id .. " has no loaded raid, so it wasn't sent; catch-up covers it.")
    return false
  end
  local msgid = Sync.NewMsgId()
  -- Under the officer who made it, who may be another character of this account (an attached
  -- no-raid award); the receiver then records this one as having forwarded it.
  local bodies = Sync.EncodeOp(op, snapshot.code, ns.Records.Author(op), msgid)
  local messages = {}
  for n, body in ipairs(bodies) do messages[n] = { body = body } end
  local queued, why = enqueue(messages)
  if not queued then
    ns.Log("Sync: " .. why .. ", so " .. op.id .. " wasn't sent; catch-up covers it.")
    return false
  end
  remember(msgid, bodies, "O", raidId)
  return true
end

-- Sends an operation this add-on just made, with the outcome Records returned for it (#98): only a
-- newly saved one ("recorded" or "pending", never "replayed" or a refusal), for its own raid.
-- Practice operations, those made while not a guild run and no-raid ones (Attach sends those) are
-- never sent. Returns true once queued. Every place that makes a local operation calls it.
function Hub.SendOwn(op, outcome)
  if not op or (outcome ~= "recorded" and outcome ~= "pending") then return false end
  if op.practice or not op.raid or ns.Selection.IsQuiet() then return false end
  return Hub.SendOp(op, op.raid)
end

-- Whispers a Q for a message of raidId to target, paced with the rest.
function Hub.sendRequest(target, body, raidId)
  local queued, why = enqueue({ { body = body, target = target, raid = raidId } })
  if not queued then ns.Log("Sync: " .. why .. ", so " .. body .. " to " .. target .. " wasn't sent.") end
end

-- A message this add-on sent and still holds, by its msgid or reqid: { bodies, kind, raid }, or nil.
function Hub.sent(msgid)
  return sent[msgid]
end

-- Re-sends the chunks of msgid that sender asked for again, as whispers.
function Hub.onRequest(sender, msgid, chunks)
  local message = sent[msgid]
  local bodies = message and message.bodies
  if not bodies then
    return ns.Log("Sync: " .. sender .. " asked again for " .. msgid .. ", which is no longer held.")
  end
  local messages = {}
  for _, n in ipairs(chunks) do
    if bodies[n] then
      messages[#messages + 1] = { body = bodies[n], target = sender, raid = message.raid }
    else
      ns.Log("Sync: " .. sender .. " asked for chunk " .. n .. " of " .. msgid .. ", which has none.")
    end
  end
  local queued, why = enqueue(messages)
  if not queued then
    ns.Log("Sync: " .. why .. ", so " .. msgid .. " wasn't sent again to " .. sender .. ".")
  end
end

-- Who runs the add-on (P) and the group's selection (S), spec 2.1 and 10.4 (#62). Neither needs a
-- loaded raid, and both keep flowing while not a guild run. The roster, the bare names seen sending
-- P, lives only in this session.
local roster = {}
-- Whether the player was in a group at the last look; nil until the first PLAYER_ENTERING_WORLD.
local grouped
-- Whether P;1 went to the current group: only in officer mode, so a first snapshot loaded later
-- announces the add-on then.
local announced = false

-- Queues a P, S or H body to the group, or as a whisper to target (for raidId, an H's), paced with
-- the rest. A full queue never refuses one: no catch-up covers a lost selection, and each is a single
-- short message.
local function sendBody(body, target, raidId)
  local queued, why = enqueue({ { body = body, target = target, raid = raidId } }, true)
  if not queued then ns.Log("Sync: " .. why .. ", so " .. body .. " wasn't sent.") end
end

-- What this add-on holds (spec 10.2, #20): an H body ("H;raid;version;count;digest") per loaded
-- raid, sent to the group, or whispered to target, for each raid id given (every loaded one when
-- nil). The ids held count no awards merged from the site: those add no operations.
local function sendHeld(target, raidIds)
  if not raidIds then
    raidIds = {}
    for n, raid in ipairs(ns.Raids.Status()) do raidIds[n] = raid.id end
  end
  for _, raidId in ipairs(raidIds) do
    local ids = heldIds(raidId)
    sendBody(string.format("H;%s;%d;%d;%s", ns.OpText.Escape(ns.Raids.Get(raidId).code), Sync.VERSION,
      #ids, ns.Digest.Of(ids)), target, raidId)
  end
end

-- An H whose digest differs from ours is answered with a C, whispered: every id held, chunked like
-- an O, and kept to resend like one. All or none, as for an O; the next H covers a full queue.
Hub.Register("H", function(body, sender)
  local raid, digest = body:match("^H;([^;]*);%d%d?%d?;%d+;(%x%x%x%x%x%x%x%x)$")
  raid = raid and ns.OpText.Unescape(raid)
  if not (raid and raid ~= "" and digest == digest:lower()) then
    return ns.Log("Sync: dropped a malformed H message from " .. sender .. ".")
  end
  local raidId, notice = ns.Raids.FindByCode(raid)
  if not raidId then
    return ns.Log("Sync: ignored " .. sender .. "'s H for raid " .. raid .. ": " .. (notice or "not loaded."))
  end
  if not officer("H", sender, raidId) then return end
  local ids = heldIds(raidId)
  if ns.Digest.Of(ids) == digest then return end
  local reqid = Sync.NewMsgId()
  local bodies = Sync.EncodeRequest(ids, ns.Raids.Get(raidId).code, reqid)
  local messages = {}
  for n, request in ipairs(bodies) do messages[n] = { body = request, target = sender, raid = raidId } end
  local queued, why = enqueue(messages)
  if not queued then
    return ns.Log("Sync: " .. why .. ", so the catch-up request to " .. sender .. " wasn't sent.")
  end
  remember(reqid, bodies, "C", raidId)
end)

-- A whole catch-up request from sender (spec 10.4): lacking are the ids held for raidId that
-- sender's list doesn't have, in the order made or received. Whispers sender each such operation
-- as O messages with its author, then "D;reqid;count"; nothing at all when it lacks none. Only
-- whole operations that fit the queue, the D counted, go; when some don't, it logs them and
-- whispers an H, queued after the rest, so sender asks again for them once the queue has drained:
-- rounds repeat until both match.
function Hub.onCatchUp(sender, reqid, raidId, lacking)
  ns.Log("Sync: " .. sender .. " asked to catch up (" .. reqid .. ") on raid " .. raidId .. "; they lack "
    .. #lacking .. (#lacking > 0 and (": " .. table.concat(lacking, ", ")) or "") .. ".")
  if #lacking == 0 then return end
  local wanted = {}
  for _, id in ipairs(lacking) do wanted[id] = true end
  local code = ns.Raids.Get(raidId).code
  local room = QUEUE_SIZE - load() - 1
  local messages, replies = {}, {}
  for _, op in ipairs(ns.Records.Ops(raidId)) do
    if wanted[op.id] then
      local msgid = Sync.NewMsgId()
      local bodies = Sync.EncodeOp(op, code, ns.Records.Author(op), msgid)
      if #messages + #bodies > room then break end
      for _, body in ipairs(bodies) do
        messages[#messages + 1] = { body = body, target = sender, raid = raidId }
      end
      replies[#replies + 1] = { msgid, bodies }
    end
  end
  local queued, why = false, "the sending queue is full"
  if #replies > 0 then
    messages[#messages + 1] = { body = "D;" .. reqid .. ";" .. #replies, target = sender, raid = raidId }
    queued, why = enqueue(messages)
  end
  if not queued then
    ns.Log("Sync: " .. why .. ", so the catch-up reply to " .. sender .. " wasn't sent.")
    if not groupChannel() then return end
  else
    for _, reply in ipairs(replies) do remember(reply[1], reply[2], "O", raidId) end
    if #replies == #lacking then return end
    ns.Log("Sync: the sending queue is full, so " .. (#lacking - #replies) .. " of " .. #lacking
      .. " operations weren't sent to " .. sender .. "; they are sent when " .. sender .. " asks again.")
  end
  sendHeld(sender, { raidId })
end

-- The held selection as an S body ("S;choice;at;by"), or nil when it is none.
function Hub.SelectionBody()
  local status = ns.Selection.Status()
  if status.activeBy == "none" then return nil end
  local choice = status.activeBy == "off" and "-" or status.code
  return "S;" .. choice .. ";" .. status.at .. ";" .. ns.OpText.Escape(status.chosenBy)
end

-- This officer's own choice (the question, the Sync tab, a paste) goes to the group; never in
-- members' mode.
ns.Selection.onChoose = function()
  local body = Hub.SelectionBody()
  if body and groupChannel() and ns.Roles.IsOfficerMode() then sendBody(body) end
end

-- Every P;1 is answered, not only one from a name not yet seen: an officer who reloads or logs in
-- again has lost their roster, and a P;0 is never answered, so nothing loops. The answer holds an
-- H per loaded raid: the newcomer's own H only makes the others ask it, so this lets it ask them.
Hub.Register("P", function(body, sender)
  local reply = body:match("^P;([01])$")
  if not reply then return ns.Log("Sync: dropped a malformed P message from " .. sender .. ".") end
  if not officer("P", sender) then return end
  roster[sender] = true
  if reply == "0" then return end
  sendBody("P;0", sender)
  local selection = Hub.SelectionBody()
  if selection then sendBody(selection, sender) end
  sendHeld(sender)
end)

Hub.Register("S", function(body, sender)
  local choice, at, by = body:match("^S;([^;]*);(%d%d?%d?%d?%d?%d?%d?%d?%d?%d?);([^;]+)$")
  by = by and ns.OpText.Unescape(by)
  if not (by and by ~= "" and (choice == "-" or choice:find("^[PS][%u%d][%u%d][%u%d][%u%d][%u%d]$"))) then
    return ns.Log("Sync: dropped a malformed S message from " .. sender .. ".")
  end
  if not officer("S", sender) then return end
  local applied, notice = ns.Selection.Apply(choice, tonumber(at), by)
  if not applied then return end
  if notice then ns.Print(notice) end
  ns.Window.Refresh()
end)

-- Whether the bare name is a group member the game shows offline (the roster's online flag; in a
-- party, UnitIsConnected). The player and anyone not found in the group never count as offline.
local function offline(name)
  if ns.IsPlayer(name) then return false end
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do
      local member, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
      if member and bare(member) == name then return online == false end
    end
    return false
  end
  for i = 1, GetNumGroupMembers() - 1 do
    local member = ns.UnitName("party" .. i)
    if member and bare(member) == name then return not UnitIsConnected("party" .. i) end
  end
  return false
end

-- The bare names of the other group members seen running the add-on and online, sorted. A name
-- that goes offline stays in the roster, so it counts again on coming back.
function Hub.Roster()
  local list = {}
  for name in pairs(roster) do
    if not offline(name) then list[#list + 1] = name end
  end
  table.sort(list, ns.Selection.NameBefore)
  return list
end

-- The group leader's bare name, or nil.
local function leader()
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do
      local name, rank = GetRaidRosterInfo(i)
      if name and rank == 2 then return bare(name) end
    end
    return nil
  end
  if UnitIsGroupLeader("player") then return bare(ns.PlayerName()) end
  for i = 1, GetNumGroupMembers() - 1 do
    local name = ns.UnitName("party" .. i)
    if name and UnitIsGroupLeader("party" .. i) then return bare(name) end
  end
end

-- Who asks the raid question (spec 2.1): the loot master if master loot is on and they run the
-- add-on, else the raid leader if they run it, else the add-on user who comes first by name, byte
-- by byte. An officer who is offline doesn't count. It runs on the online P roster and the game's
-- loot master and leader, so every add-on with the same roster gives the same name. A copy in
-- members' mode is never the chooser and names none (nil): it takes no P, so it can't know (#220).
function Hub.Chooser()
  if not ns.Roles.IsOfficerMode() then return nil end
  local users = { [bare(ns.PlayerName())] = true }
  for _, name in ipairs(Hub.Roster()) do users[name] = true end
  local master, lead = ns.Roles.LootMaster(), leader()
  if master and users[master] then return master end
  if lead and users[lead] then return lead end
  local first
  for name in pairs(users) do
    if not first or ns.Selection.NameBefore(name, first) then first = name end
  end
  return first
end

-- True when this player is the chooser (#53 asks the question then).
function Hub.IsChooser()
  return Hub.Chooser() == bare(ns.PlayerName())
end

-- In officer mode, says the add-on runs (P;1) and what it holds (H) to the group.
local function announce()
  if not ns.Roles.IsOfficerMode() then return end
  announced = true
  sendBody("P;1")
  sendHeld()
end

-- The first PLAYER_ENTERING_WORLD of a session is the login or the /reload: in a group, the
-- add-on says it runs and what it holds; out of one, a login clears the saved selection and a
-- /reload keeps it.
ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin)
  if grouped ~= nil then return end
  grouped = groupChannel() ~= nil
  if grouped then return announce() end
  if isInitialLogin then ns.Selection.Clear() end
end)

-- Joining a group says the add-on runs and what it holds; leaving it clears the roster and the
-- selection, so a new group asks fresh; a name that leaves the group leaves the roster.
ns.On("GROUP_ROSTER_UPDATE", function()
  if grouped == nil then return end
  local now = groupChannel() ~= nil
  if now and not grouped then
    announce()
  elseif now then
    for name in pairs(roster) do
      if not inGroup(name) then roster[name] = nil end
    end
  elseif grouped then
    -- What was queued for the old group, a selection included, never reaches the next one.
    dropQueue()
    roster = {}
    announced = false
    ns.Selection.Clear()
    ns.Window.Refresh()
  end
  grouped = now
end)

-- A snapshot loaded in a group says what is held for it; the first, from members' mode, also says
-- the add-on runs. Before the first PLAYER_ENTERING_WORLD (the inbox, read at load) it waits for
-- that event's H for every raid.
ns.Raids.OnLoad(function(raidId)
  memberNoted = false
  if not (grouped and groupChannel()) then return end
  if not announced then return announce() end
  sendHeld(nil, { raidId })
end)

-- Removing the last snapshot switches to members' mode: the officers' sync messages waiting to go or
-- to be completed are dropped, and the roster with it, so loading one again announces the add-on
-- afresh. Loot session messages stay: every copy sends those.
ns.Raids.OnRemove(function()
  if ns.Roles.IsOfficerMode() then return end
  ns.Log("Sync: no raid is loaded now, so the add-on sends and takes no officers' sync messages.")
  filterQueue(function(message) return message.prefix ~= nil end)
  partials, started, roster, announced = {}, {}, {}, false
end)

ns.On("ENCOUNTER_START", function() fighting = true end)
ns.On("ENCOUNTER_END", function()
  fighting = false
  if not waiting then pump() end
end)

for version = 1, NEWEST do
  C_ChatInfo.RegisterAddonMessagePrefix("BFLOOT" .. version)
end

ns.On("CHAT_MSG_ADDON", function(prefix, body, _, sender)
  Hub.Receive(prefix, body, sender)
end)
