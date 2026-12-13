local wow = require("spec.support.wow")

local RAID = "cm9xr2k4a0001"
local ZOE, BO, CY = "Zoé Brûlé", "Bo Marsh", "Cy Orchard"

local function snapshot(id)
  return {
    formatVersion = 1, raid = id, code = "S" .. id:sub(-5):upper(), env = "staging",
    name = "Molten Core", startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = {}, reserves = {}, awards = {}, officers = { "Rae Quill" },
  }
end

-- Stand-in kinds, registered as part 2 (#308) registers the real ones. Each received one the sender
-- rule passed is kept in got, with the sender and channel; rule(fields, sender, channel) is the
-- sender rule the test sets (anyone, by default).
local got, rule

local function lootMaster(fields, sender)
  return sender == fields.ns.Roles.LootMaster(), "not the loot master"
end

local function register(ns)
  local Session = ns.Session
  local function apply(kind)
    return function(fields, sender, channel) got[#got + 1] = { kind, fields, sender, channel } end
  end
  local function allow(fields, sender, channel)
    fields.ns = ns
    return rule(fields, sender, channel)
  end
  -- A listing: "B;copy;rev;text", stamped by its copy's sequence, chunked when long.
  Session.Register("B", {
    encode = function(f, stamps) return "B;" .. f.copy .. ";" .. stamps.rev .. ";" .. f.text end,
    decode = function(body)
      local copy, rev, text = body:match("^B;(%d+);(%d+);(.*)$")
      return copy and { copy = tonumber(copy), rev = tonumber(rev), text = text }
    end,
    allow = allow, apply = apply("B"),
    key = function(f) return "listing:" .. f.copy end,
  })
  -- A call and a result share their key, as 10.6 has it: the newest of either per item copy.
  -- "L;copy;rev" or, with names, "L;copy;rev;names".
  for _, kind in ipairs({ "L", "R" }) do
    Session.Register(kind, {
      encode = function(f, stamps)
        return kind .. ";" .. f.copy .. ";" .. stamps.rev .. (f.text and (";" .. f.text) or "")
      end,
      decode = function(body)
        local copy, rev, text = body:match("^" .. kind .. ";(%d+);(%d+);?(.*)$")
        return copy and { copy = tonumber(copy), rev = tonumber(rev), text = text ~= "" and text or nil }
      end,
      allow = allow, apply = apply(kind),
      key = function(f) return "stage:" .. f.copy end,
    })
  end
  -- A Pass, whispered: "X;call;at".
  Session.Register("X", {
    encode = function(f, stamps) return "X;" .. f.call .. ";" .. stamps.at end,
    decode = function(body)
      local call, at = body:match("^X;(%d+);(%d+)$")
      return call and { call = tonumber(call), at = tonumber(at) }
    end,
    allow = allow, apply = apply("X"),
    key = function(f) return "answer:" .. f.call end,
  })
  -- The catch-up request: the bare "C".
  Session.Register("C", {
    encode = function() return "C" end,
    decode = function(body) return body == "C" and {} or nil end,
    allow = allow, apply = apply("C"),
    key = function() return "C" end,
  })
  -- Presence: "P;reply", to the group or on GUILD, the newest per channel.
  Session.Register("P", {
    encode = function(f) return "P;" .. f.reply end,
    decode = function(body)
      local reply = body:match("^P;([01])$")
      return reply and { reply = reply }
    end,
    allow = allow, apply = apply("P"), guild = true,
    key = function(_, to) return "P:" .. (to or "group") end,
  })
  -- The sessions summary: only the newest is kept.
  Session.Register("E", {
    encode = function(f, stamps) return "E;" .. stamps.at .. ";" .. f.text end,
    decode = function(body)
      local at, text = body:match("^E;(%d+);(.*)$")
      return at and { at = tonumber(at), text = text }
    end,
    allow = allow, apply = apply("E"),
    key = function() return "E" end,
  })
  -- The council's kinds, as "<kind>;id;n", each with 10.6's key: a relay per person per copy, a
  -- tally per copy, one council, Want it sharing Pass's key per call, a vote per call; and Y, a
  -- made-up kind with no key, never replaced.
  local keys = {
    A = function(f) return "relay:" .. f.id end, T = function(f) return "tally:" .. f.id end,
    U = function() return "U" end, W = function(f) return "answer:" .. f.id end,
    V = function(f) return "vote:" .. f.id end,
  }
  for _, kind in ipairs({ "A", "T", "U", "W", "V", "Y" }) do
    Session.Register(kind, {
      encode = function(f) return kind .. ";" .. f.id .. ";" .. f.n end,
      decode = function(body)
        local id, n = body:match("^" .. kind .. ";([^;]+);(%d+)$")
        return id and { id = id, n = tonumber(n) }
      end,
      allow = allow, apply = apply(kind), key = keys[kind],
    })
  end
end

describe("Session", function()
  local ns, Session

  local function logged(text)
    for _, entry in ipairs(ns.log) do
      if entry.text:find(text, 1, true) then return true end
    end
    return false
  end

  -- Moves the game's clock and the Unix clock together.
  local function tick(seconds)
    wow.state.time = wow.state.time + seconds
    wow.advance(seconds)
  end

  local function sent()
    local list = {}
    for _, message in ipairs(wow.addonMessages) do list[#list + 1] = message end
    return list
  end

  local function texts()
    local list = {}
    for _, message in ipairs(wow.addonMessages) do list[#list + 1] = message.text end
    return list
  end

  local function receive(body, sender, channel, prefix)
    wow.fire("CHAT_MSG_ADDON", prefix or "BFSESS1", body, channel or "RAID", sender or ZOE)
  end

  -- Zoé is the game-named loot master (raid index 2).
  local function zoeLoots()
    wow.state.lootMethod = { "master", 1, 2 }
  end

  before_each(function()
    ns = wow.start()
    Session = ns.Session
    wow.state.player = "Rae Quill"
    wow.state.group, wow.state.groupIsRaid = { "Rae Quill", ZOE, BO }, true
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    got, rule = {}, function() return true end
    register(ns)
    ns.log = {}
  end)

  it("registers BFSESS1 to BFSESS5 as well as BFLOOT1 to BFLOOT5", function()
    assert.are.same({ "BFLOOT1", "BFLOOT2", "BFLOOT3", "BFLOOT4", "BFLOOT5",
      "BFSESS1", "BFSESS2", "BFSESS3", "BFSESS4", "BFSESS5" }, wow.prefixes)
  end)

  it("refuses to register K or a kind without its codec and sender rule", function()
    local codec = { encode = tostring, decode = tostring, allow = tostring }
    assert.has_error(function() Session.Register("K", codec) end)
    assert.has_error(function() Session.Register("Z", { encode = tostring, decode = tostring }) end)
  end)

  describe("stamps", function()
    it("start a sequence with no last stamp at the clock plus 2, sent once it is 1 second ahead", function()
      local now = wow.state.time
      assert.are.equal(now + 2, Session.NextStamp("copy:1"))
      assert.is_true(Session.Send("B", { copy = 1, text = "x" }, { stamps = { rev = "copy:1" } }))
      assert.are.same({}, sent())
      assert.are.equal(now + 1, Session.LastStamp("copy:1"))
      tick(1)
      assert.are.same({ "B;1;" .. (now + 2) .. ";x" }, texts())
      assert.are.equal(now + 2, Session.LastStamp("copy:1"))
    end)

    it("are strictly increasing within a sequence, given as each leaves, never 1 second ahead", function()
      Session.SetLastStamp("copy:1", wow.state.time - 50)
      for i = 1, 5 do Session.Send("B", { copy = 1, text = tostring(i) }, { stamps = { rev = "copy:1" } }) end
      local base = wow.state.time
      -- The clock stands still: each stamp is one more than the last, and waits once 1 ahead.
      for _ = 1, 10 do wow.advance(1) end
      local revs = {}
      for _, text in ipairs(texts()) do revs[#revs + 1] = tonumber(text:match("^B;1;(%d+);")) end
      assert.are.same({ base, base + 1 }, revs)
      tick(1)
      tick(1)
      revs = {}
      for _, text in ipairs(texts()) do revs[#revs + 1] = tonumber(text:match("^B;1;(%d+);")) end
      assert.are.same({ base, base + 1, base + 2, base + 3 }, revs)
      for _ = 1, 3 do tick(1) end
      assert.are.equal(5, #texts())
      -- Now the clock runs ahead: the stamp follows it.
      tick(100)
      Session.Send("B", { copy = 1, text = "late" }, { stamps = { rev = "copy:1" } })
      assert.are.equal("B;1;" .. wow.state.time .. ";late", texts()[6])
    end)

    it("are given as the message leaves the queue, not when it is sent for", function()
      Session.SetLastStamp("copy:1", wow.state.time - 10)
      wow.bossFight(true)
      Session.Send("B", { copy = 1, text = "x" }, { stamps = { rev = "copy:1" } })
      tick(30)
      wow.bossFight(false)
      assert.are.same({ "B;1;" .. wow.state.time .. ";x" }, texts())
    end)

    it("keep a stamp a re-send names, and give each sequence its own", function()
      Session.SetLastStamp("copy:1", wow.state.time)
      Session.SetLastStamp("copy:2", wow.state.time)
      Session.Send("B", { copy = 1, text = "again" }, { stamps = { rev = 1792000123 } })
      Session.Send("B", { copy = 1, text = "a" }, { stamps = { rev = "copy:1" } })
      Session.Send("B", { copy = 2, text = "b" }, { stamps = { rev = "copy:2" } })
      for _ = 1, 3 do tick(1) end
      local now = wow.state.time
      assert.are.same({ "B;1;1792000123;again", "B;1;" .. (now - 2) .. ";a", "B;2;" .. (now - 1) .. ";b" },
        texts())
    end)

    it("are kept for the retry when the game refuses a send", function()
      Session.SetLastStamp("copy:1", wow.state.time)
      wow.state.sendResult = 3 -- AddonMessageThrottle
      Session.Send("B", { copy = 1, text = "x" }, { stamps = { rev = "copy:1" } })
      local stamp = Session.LastStamp("copy:1")
      tick(5)
      tick(5)
      assert.are.same({}, sent())
      assert.are.equal(stamp, Session.LastStamp("copy:1"))
      wow.state.sendResult = nil
      tick(5)
      assert.are.same({ "B;1;" .. stamp .. ";x" }, texts())
    end)

    it("are never given to a message replaced while it waited", function()
      Session.SetLastStamp("copy:1", wow.state.time - 10)
      wow.bossFight(true)
      Session.Send("B", { copy = 1, text = "old" }, { stamps = { rev = "copy:1" } })
      Session.Send("B", { copy = 1, text = "new" }, { stamps = { rev = "copy:1" } })
      wow.bossFight(false)
      tick(5)
      assert.are.same({ "B;1;" .. (wow.state.time - 5) .. ";new" }, texts())
      assert.are.equal(wow.state.time - 5, Session.LastStamp("copy:1"))
    end)
  end)

  describe("K chunks", function()
    local long = string.rep("Zoé Brûlé,Bo Marsh,", 20) .. "Cy%2COrchard"

    it("carry a long message in pieces of at most 160 bytes, with one stamp, rebuilt in any order", function()
      Session.SetLastStamp("copy:3", wow.state.time - 1)
      assert.is_true(Session.Send("B", { copy = 3, text = long }, { stamps = { rev = "copy:3" } }))
      for _ = 1, 5 do tick(1) end
      local messages = sent()
      assert.are.equal(3, #messages)
      local msgid
      local pieces = {}
      for n, message in ipairs(messages) do
        assert.are.same({ "BFSESS1", "RAID" }, { message.prefix, message.channel })
        local id, i, total, piece = message.text:match("^K;([a-z0-9]+);(%d+)/(%d+);(.+)$")
        assert.are.equal(6, #id)
        msgid = msgid or id
        assert.are.same({ msgid, n, 3 }, { id, tonumber(i), tonumber(total) })
        assert.is_true(#piece <= 160)
        assert.is_true(#"BFSESS1" + 1 + #message.text <= 255)
        -- Never inside a UTF-8 character or a %XX.
        assert.is_falsy(piece:find("%%%x?$"))
        assert.is_falsy(piece:sub(1, 1):byte() >= 0x80 and piece:sub(1, 1):byte() <= 0xBF)
        pieces[n] = piece
      end
      local stamp = wow.state.time - 5
      assert.are.equal("B;3;" .. stamp .. ";" .. long, table.concat(pieces))
      -- A second copy (the loot master's) receives them out of order, one twice.
      zoeLoots()
      receive(messages[3].text)
      receive(messages[1].text)
      receive(messages[1].text)
      assert.are.same({}, got)
      receive(messages[2].text)
      assert.are.equal(1, #got)
      assert.are.same({ "B", 3, stamp, long, ZOE, "RAID" },
        { got[1][1], got[1][2].copy, got[1][2].rev, got[1][2].text, got[1][3], got[1][4] })
      -- A late repeat after the message is whole starts a new one, which never completes.
      receive(messages[2].text)
      tick(10)
      assert.are.equal(1, #got)
    end)

    for _, kind in ipairs({ "L", "E" }) do
      it("carry a long " .. kind .. " too, rebuilt from the last chunk to the first", function()
        local fields = kind == "L" and { copy = 2, text = long } or { text = long }
        local stamps = kind == "L" and { rev = 1792000500 } or { at = 1792000500 }
        Session.Send(kind, fields, { stamps = stamps })
        for _ = 1, 5 do tick(1) end
        local messages = sent()
        assert.are.equal(3, #messages)
        zoeLoots()
        for n = 3, 1, -1 do receive(messages[n].text) end
        assert.are.same({ kind, long, ZOE }, { got[1][1], got[1][2].text, got[1][3] })
      end)
    end

    it("are not used for a body that fits 247 bytes", function()
      local text = string.rep("a", 247 - #"B;1;1792000002;")
      Session.Send("B", { copy = 1, text = text }, { stamps = { rev = 1792000002 } })
      assert.are.same({ "B;1;1792000002;" .. text }, texts())
      Session.Send("B", { copy = 1, text = text .. "a" }, { stamps = { rev = 1792000002 } })
      tick(1)
      tick(1)
      assert.is_truthy(texts()[2]:find("^K;%w+;1/2;B;1;1792000002;"))
    end)

    it("are refused for a kind sent whole, and past 40 chunks", function()
      assert.is_false(Session.Send("X", { call = string.rep("1", 300) }, { stamps = { at = 1 } }))
      assert.is_true(logged("didn't send a X message: it is too long."))
      local huge = string.rep("a", 160 * 41)
      assert.is_false(Session.Send("B", { copy = 1, text = huge }, { stamps = { rev = 1 } }))
      assert.is_true(logged("didn't send a B message: it is too long for 40 chunks."))
      assert.are.same({}, sent())
    end)

    it("are dropped incomplete after 10 seconds with no new chunk, and the drop is told", function()
      zoeLoots()
      local told = {}
      Session.onIncomplete = function(sender, msgid) told[#told + 1] = { sender, msgid } end
      receive("K;abc123;1/3;B;1;1792000000;")
      tick(9)
      receive("K;abc123;2/3;x")
      tick(9)
      assert.are.same({}, told)
      tick(1)
      assert.are.same({ { ZOE, "abc123" } }, told)
      assert.is_true(logged("dropped Zoé Brûlé's message abc123 (chunks still missing)."))
      receive("K;abc123;3/3;y")
      assert.are.same({}, got)
    end)

    it("from anyone but the game-named loot master are ignored before they are kept", function()
      zoeLoots()
      receive("K;abc123;1/2;B;1;1792000000;", BO)
      assert.is_true(logged("ignored a chunk from Bo Marsh, who isn't the loot master."))
      receive("K;abc123;2/2;x")
      tick(10)
      assert.are.same({}, got)
      assert.is_false(logged("dropped Bo Marsh's message"))
      -- With master loot off there is no loot master.
      wow.state.lootMethod = { "group", 0, 0 }
      receive("K;abc124;1/1;B;1;1792000000;x")
      assert.are.same({}, got)
    end)

    it("make a whole message only of a kind sent in chunks, checked then as that kind", function()
      zoeLoots()
      receive("K;abc123;1/1;X;1;2")
      assert.is_true(logged("dropped Zoé Brûlé's chunked message abc123: not a kind sent in chunks."))
      rule = lootMaster
      receive("K;abc124;1/1;E;1792000000;s7k2m4:ab3f1235")
      assert.are.same({ "E", ZOE, "RAID" }, { got[1][1], got[1][3], got[1][4] })
      assert.are.equal("s7k2m4:ab3f1235", got[1][2].text)
    end)

    for _, case in ipairs({
      { "a bad msgid", "K;ABC123;1/1;B;1;1;x" }, { "a short msgid", "K;abc12;1/1;B;1;1;x" },
      { "n of 0", "K;abc123;0/1;B;1;1;x" }, { "n above N", "K;abc123;2/1;B;1;1;x" },
      { "N above 40", "K;abc123;1/41;B;1;1;x" }, { "no piece", "K;abc123;1/1;" },
    }) do
      it("are dropped when malformed: " .. case[1], function()
        zoeLoots()
        receive(case[2])
        assert.is_true(logged("dropped a malformed chunk from Zoé Brûlé."))
        assert.are.same({}, got)
      end)
    end

    it("that don't match their message's others are dropped", function()
      zoeLoots()
      receive("K;abc123;1/2;B;1;1;")
      receive("K;abc123;2/3;x")
      assert.is_true(logged("doesn't match its others"))
      receive("K;abc123;2/2;x", ZOE, "WHISPER")
      receive("K;abc123;2/2;x")
      assert.are.equal(1, #got)
    end)
  end)

  describe("the queue", function()
    it("sends each kind to the group, one a second, with BFLOOT1 messages in the same queue", function()
      ns.Raids.Load(assert(ns.Snapshot.Validate(snapshot(RAID), "0.1.0")), "pasted")
      -- The officers' P;1 has gone; their H waits.
      Session.Send("P", { reply = "1" })
      Session.Send("E", { text = "x" }, { stamps = { at = 1792000000 } })
      tick(1)
      tick(1)
      tick(1)
      local list = {}
      for _, m in ipairs(sent()) do
        list[#list + 1] = m.prefix .. " " .. m.channel .. " " .. m.text:sub(1, 3)
      end
      assert.are.same({ "BFLOOT1 RAID P;1", "BFLOOT1 RAID H;S", "BFSESS1 RAID P;1", "BFSESS1 RAID E;1" },
        list)
    end)

    it("whispers to a loot master who isn't an officer", function()
      ns.Raids.Load(assert(ns.Snapshot.Validate(snapshot(RAID), "0.1.0")), "pasted")
      wow.addonMessages = {}
      zoeLoots()
      assert.is_false(ns.Roles.IsOfficer(ZOE, RAID))
      tick(5)
      wow.addonMessages = {}
      assert.is_true(Session.Send("X", { call = 7 }, { to = ZOE, stamps = { at = 9 } }))
      tick(1)
      local last = wow.addonMessages[#wow.addonMessages]
      assert.are.same({ "BFSESS1", "WHISPER", ZOE, "X;7;9" },
        { last.prefix, last.channel, last.target, last.text })
    end)

    it("doesn't whisper someone who left the group while it waited", function()
      Session.Send("C", {}, { to = BO })
      Session.Send("X", { call = 7 }, { to = ZOE, stamps = { at = 9 } })
      wow.state.group = { "Rae Quill", BO }
      tick(1)
      tick(1)
      assert.are.same({ "C" }, texts())
      assert.is_true(logged("didn't send X to Zoé Brûlé, who may no longer receive it."))
    end)

    it("refuses a whisper to someone outside the group", function()
      assert.is_false(Session.Send("X", { call = 7 }, { to = CY, stamps = { at = 9 } }))
      assert.is_true(logged("didn't send a X message: Cy Orchard isn't in the group."))
    end)

    it("sends a GUILD P out of a group, and only P goes there", function()
      wow.state.group, wow.state.groupIsRaid = nil, false
      assert.is_false(Session.Send("P", { reply = "1" }, { to = "GUILD" }))
      assert.is_true(logged("didn't send a P message: not in a guild."))
      wow.state.inGuild = true
      assert.is_false(Session.Send("P", { reply = "1" }))
      assert.is_true(logged("didn't send a P message: not in a group."))
      assert.is_false(Session.Send("E", { text = "x" }, { to = "GUILD", stamps = { at = 1 } }))
      assert.is_true(logged("it can't go on the GUILD channel"))
      assert.is_true(Session.Send("P", { reply = "1" }, { to = "GUILD" }))
      assert.are.same({ { prefix = "BFSESS1", text = "P;1", channel = "GUILD" } }, sent())
    end)

    it("empties its group and whisper messages on leaving the group, not a waiting GUILD P", function()
      wow.state.inGuild = true
      Session.Send("P", { reply = "1" })
      Session.Send("X", { call = 7 }, { to = ZOE, stamps = { at = 9 } })
      Session.Send("P", { reply = "1" }, { to = "GUILD" })
      Session.Send("C", {}, { to = ZOE })
      assert.are.equal(1, #sent())
      wow.disband()
      tick(1)
      tick(1)
      assert.is_true(logged("not in a group, so 2 messages weren't sent"))
      assert.are.same({ "P;1", "P;1" }, texts())
      assert.are.equal("GUILD", sent()[2].channel)
      tick(5)
      assert.are.equal(2, #sent())
    end)

    it("keeps its loot session messages when the last snapshot is removed", function()
      ns.Raids.Load(assert(ns.Snapshot.Validate(snapshot(RAID), "0.1.0")), "pasted")
      wow.bossFight(true)
      Session.Send("P", { reply = "0" })
      ns.Raids.Remove(RAID)
      wow.bossFight(false)
      for _ = 1, 5 do tick(1) end
      local session, loot = {}, 0
      for _, message in ipairs(sent()) do
        if message.prefix == "BFSESS1" then session[#session + 1] = message.text else loot = loot + 1 end
      end
      assert.are.same({ "P;0" }, session)
      -- The officers' P;1 went before the fight; their H, held, was dropped with the snapshot.
      assert.are.equal(1, loot)
    end)

    it("tries a send the game refuses again after 5 seconds", function()
      wow.state.sendResult = 7 -- AddOnMessageLockdown, after the fight ended
      Session.Send("C", {}, { to = ZOE })
      tick(4)
      assert.are.same({}, sent())
      wow.state.sendResult = nil
      tick(1)
      assert.are.same({ "C" }, texts())
    end)

    it("holds every kind through a boss fight, keeping only the newest per key", function()
      wow.state.inGuild = true
      local stamp = wow.state.time
      wow.bossFight(true)
      Session.Send("B", { copy = 1, text = "old" }, { stamps = { rev = stamp } })
      Session.Send("B", { copy = 2, text = "two" }, { stamps = { rev = stamp } })
      Session.Send("L", { copy = 1 }, { stamps = { rev = stamp } })
      Session.Send("R", { copy = 1 }, { stamps = { rev = stamp + 1 } })
      Session.Send("B", { copy = 1, text = "new" }, { stamps = { rev = stamp } })
      Session.Send("X", { call = 5 }, { to = ZOE, stamps = { at = 1 } })
      Session.Send("X", { call = 6 }, { to = ZOE, stamps = { at = 1 } })
      Session.Send("X", { call = 5 }, { to = ZOE, stamps = { at = 2 } })
      Session.Send("C", {}, { to = ZOE })
      Session.Send("C", {}, { to = ZOE })
      Session.Send("P", { reply = "1" })
      Session.Send("P", { reply = "1" }, { to = "GUILD" })
      Session.Send("P", { reply = "0" })
      Session.Send("P", { reply = "0" }, { to = "GUILD" })
      Session.Send("E", { text = "a" }, { stamps = { at = stamp } })
      Session.Send("E", { text = "b" }, { stamps = { at = stamp } })
      for _ = 1, 30 do tick(1) end
      assert.are.same({}, sent())
      wow.bossFight(false)
      for _ = 1, 30 do tick(1) end
      assert.are.same({ "B;2;" .. stamp .. ";two", "R;1;" .. (stamp + 1), "B;1;" .. stamp .. ";new", "X;6;1",
        "X;5;2", "C", "P;0", "P;0", "E;" .. stamp .. ";b" }, texts())
      assert.are.equal("GUILD", sent()[8].channel)
    end)

    it("keeps only the newest of the council's kinds per their keys in a boss fight", function()
      local function send(kind, id, n) Session.Send(kind, { id = id, n = n }) end
      wow.bossFight(true)
      send("A", "c1:Bo", 1)
      send("A", "c1:Cy", 1)
      send("A", "c1:Bo", 2)
      send("T", "c1", 1)
      send("T", "c1", 2)
      send("T", "c2", 1)
      send("U", "u", 1)
      send("U", "u", 2)
      Session.Send("W", { id = "5", n = 1 }, { to = ZOE })
      Session.Send("X", { call = 5 }, { to = ZOE, stamps = { at = 3 } })
      Session.Send("V", { id = "5", n = 1 }, { to = ZOE })
      Session.Send("V", { id = "5", n = 2 }, { to = ZOE })
      send("Y", "y", 1)
      send("Y", "y", 2)
      wow.bossFight(false)
      for _ = 1, 30 do tick(1) end
      assert.are.same({ "A;c1:Cy;1", "A;c1:Bo;2", "T;c1;2", "T;c2;1", "U;u;2", "X;5;3", "V;5;2", "Y;y;1",
        "Y;y;2" }, texts())
    end)

    it("keeps what a newer message would replace when the newer one doesn't fit", function()
      wow.bossFight(true)
      for copy = 1, 100 do Session.Send("B", { copy = copy, text = "x" }, { stamps = { rev = 5 } }) end
      assert.is_false(Session.Send("B", { copy = 1, text = string.rep("y", 400) }, { stamps = { rev = 6 } }))
      assert.is_true(Session.Send("B", { copy = 1, text = "z" }, { stamps = { rev = 6 } }))
      wow.bossFight(false)
      for _ = 1, 110 do tick(1) end
      local list = texts()
      assert.are.equal(100, #list)
      assert.are.same({ "B;2;5;x", "B;1;6;z" }, { list[1], list[100] })
    end)

    it("keeps a chunked message's chunks together and replaces none out of a fight", function()
      local long = string.rep("x", 400)
      Session.Send("B", { copy = 1, text = long }, { stamps = { rev = 5 } })
      Session.Send("B", { copy = 1, text = "short" }, { stamps = { rev = 6 } })
      Session.Send("E", { text = "e" }, { stamps = { at = 7 } })
      for _ = 1, 10 do tick(1) end
      local list = texts()
      assert.are.equal(5, #list)
      for i = 1, 3 do assert.is_truthy(list[i]:find("^K;%w+;" .. i .. "/3;")) end
      assert.are.same({ "B;1;6;short", "E;7;e" }, { list[4], list[5] })
    end)

    it("doesn't replace a chunked message that has begun to leave when a fight starts", function()
      Session.Send("B", { copy = 1, text = string.rep("x", 400) }, { stamps = { rev = 5 } })
      wow.bossFight(true)
      Session.Send("B", { copy = 1, text = "short" }, { stamps = { rev = 6 } })
      wow.bossFight(false)
      for _ = 1, 10 do tick(1) end
      assert.are.equal(4, #texts())
      assert.are.equal("B;1;6;short", texts()[4])
    end)

    it("counts each chunk against the 100 waiting", function()
      local long = string.rep("x", 160 * 30)
      assert.is_true(Session.Send("B", { copy = 1, text = long }, { stamps = { rev = 5 } }))
      assert.is_true(Session.Send("B", { copy = 2, text = long }, { stamps = { rev = 5 } }))
      assert.is_true(Session.Send("B", { copy = 3, text = long }, { stamps = { rev = 5 } }))
      assert.is_false(Session.Send("B", { copy = 4, text = long }, { stamps = { rev = 5 } }))
      assert.is_true(logged("didn't send a B message: the sending queue is full."))
    end)

    it("refuses an unregistered kind", function()
      assert.is_false(Session.Send("Q", {}))
      assert.is_true(logged("didn't send a Q message: it isn't a kind this add-on knows."))
    end)
  end)

  describe("receiving", function()
    it("hands a registered kind, decoded, to its sender rule with the game's sender and channel", function()
      local seen
      rule = function(fields, sender, channel)
        seen = { fields.call, fields.at, sender, channel }
        return true
      end
      receive("X;5;9", BO, "WHISPER")
      assert.are.same({ 5, 9, BO, "WHISPER" }, seen)
      assert.are.same({ "X", BO, "WHISPER" }, { got[1][1], got[1][3], got[1][4] })
    end)

    it("takes a bare C, and a sender named with a realm", function()
      receive("C", ZOE .. "-Forever", "WHISPER")
      assert.are.same({ "C", ZOE }, { got[1][1], got[1][3] })
    end)

    it("logs and acts on nothing the sender rule refuses", function()
      rule = lootMaster
      receive("B;1;1792000000;x", BO)
      assert.is_true(logged("refused Bo Marsh's B message: not the loot master."))
      assert.are.same({}, got)
    end)

    it("drops and logs an unregistered kind, a malformed body and one its codec can't decode", function()
      receive("Z;1", BO)
      assert.is_true(logged("ignored a Z message from Bo Marsh: not a kind it knows."))
      receive("hello", BO)
      assert.is_true(logged("dropped a malformed message from Bo Marsh."))
      receive("X;five;9", BO)
      assert.is_true(logged("dropped a malformed X message from Bo Marsh."))
      assert.are.same({}, got)
    end)

    it("ignores its own echoed messages, and anyone outside the group but on GUILD", function()
      receive("P;1", "Rae Quill", "GUILD")
      receive("P;1", "Rae", "RAID")
      receive("P;1", CY, "RAID")
      assert.is_true(logged("ignored a message from Cy Orchard, who isn't in the group."))
      receive("P;1", CY, "WHISPER")
      assert.are.same({}, got)
      receive("P;1", CY, "GUILD")
      assert.are.same({ "P", CY, "GUILD" }, { got[1][1], got[1][3], got[1][4] })
    end)

    it("works alike in members' and officer mode, and the officers list plays no part", function()
      assert.is_false(ns.Roles.IsOfficerMode())
      receive("P;1", BO)
      ns.Raids.Load(assert(ns.Snapshot.Validate(snapshot(RAID), "0.1.0")), "pasted")
      assert.is_false(ns.Roles.IsOfficer(BO, RAID))
      receive("P;0", BO)
      assert.are.same({ "1", "0" }, { got[1][2].reply, got[2][2].reply })
    end)

    it("ignores a higher prefix, saying once per number when it comes from the loot master", function()
      zoeLoots()
      receive("P;1;9.0.0", BO, "RAID", "BFSESS2")
      assert.are.same({}, wow.printed)
      receive("P;1;9.0.0", ZOE, "RAID", "BFSESS2")
      receive("B;1;2;x", ZOE, "RAID", "BFSESS2")
      receive("B;1;2;x", ZOE, "RAID", "BFSESS3")
      receive("B;1;2;x", ZOE, "RAID", "BFSESS6")
      assert.are.equal(2, #wow.printed)
      assert.is_truthy(wow.printed[1]:find("loot session version 2", 1, true))
      assert.is_truthy(wow.printed[2]:find("loot session version 3", 1, true))
      assert.are.same({}, got)
    end)

    it("creates no award operation, and the officers' sync still takes BFLOOT1", function()
      ns.Raids.Load(assert(ns.Snapshot.Validate(snapshot(RAID), "0.1.0")), "pasted")
      zoeLoots()
      receive("B;1;1792000000;aw-9d2f6h1j", ZOE)
      receive("K;abc123;1/1;B;2;1792000000;x", ZOE)
      receive("O;k4m8q2;1/1;SA0001;Zoé Brûlé;A;aw-9d2f6h1j;lb_lucifron;16805", ZOE, "RAID", "BFSESS1")
      assert.are.equal(2, #got)
      assert.are.same({}, ns.Records.Ops(RAID))
      assert.are.same({}, ns.db.awards or {})
    end)
  end)
end)
