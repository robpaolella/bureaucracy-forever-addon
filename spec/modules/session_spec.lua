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
  -- Presence: "P;reply", or with the version the add-on's own presence carries (#243), to the group
  -- or on GUILD, the newest per channel.
  Session.Register("P", {
    encode = function(f) return "P;" .. f.reply .. (f.version and (";" .. f.version) or "") end,
    decode = function(body)
      local reply = body:match("^P;([01])$") or body:match("^P;([01]);")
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
    got, rule = {}, function() return true end
    -- The add-on's own presence (#243) sends nothing among a test's messages.
    ns.Presence.muted = true
    register(ns)
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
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
      wow.bossFight(false)
      for _ = 1, 110 do tick(1) end
      local list = texts()
      assert.are.equal(100, #list)
      assert.are.same({ "B;1;5;x", "B;100;5;x" }, { list[1], list[100] })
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

-- The session's own kinds (#308), as registered: ADDON-SPEC 10.8 to 10.10, with 10.13's examples.
describe("Session kinds", function()
  local ns, Session, Store
  local RAE, ANA, DEE = "Rae Quill", "Ana Vale", "Dee Holt"
  local B1 = "B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16805;HR;Ana Vale"
  local B2 = "B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"
  local L2 = "L;s7k2m4;2;1792001130;SR;1;Bo Marsh,Zoé Brûlé"
  local X2 = "X;s7k2m4;2;1792001130;1792001134"
  local R2 = "R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z"

  local function logged(text)
    for _, entry in ipairs(ns.log) do
      if entry.text:find(text, 1, true) then return true end
    end
    return false
  end

  local function texts()
    local list = {}
    for _, message in ipairs(wow.addonMessages) do list[#list + 1] = message.text end
    return list
  end

  local function receive(body, sender, channel)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, channel or "RAID", sender or RAE)
  end

  -- The game names the group member at index i (the player is 1) the loot master.
  local function masterIs(i)
    wow.state.lootMethod = { "master", i == 1 and 0 or 1, i }
  end

  local function stage(owner, copy)
    local session = Store.Get(owner, "s7k2m4")
    local held = session and session.items[copy]
    return held and held.stage and held.stage.rev
  end

  local function listed(owner, copy)
    local session = Store.Get(owner, "s7k2m4")
    return session ~= nil and session.items[copy] ~= nil and session.items[copy].listing ~= nil
  end

  before_each(function()
    ns = wow.start()
    Session, Store = ns.Session, ns.SessionStore
    wow.state.player = DEE
    wow.state.group, wow.state.groupIsRaid = { DEE, RAE, ANA, BO, ZOE, CY }, true
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    masterIs(2)
    ns.log = {}
  end)

  describe("codecs", function()
    -- Each body of 10.13 (the council's aside) and its bytes with the prefix and its tab.
    local examples = {
      { B1, 76 }, { B2, 89 }, { L2, 56 }, { X2, 40 }, { R2, 58 },
      { "R;s7k2m4;1;1792001200;A;HR;;Ana Vale;aw-7f3k2m9q", 56 }, { "R;s7k2m4;2;1792001260;N;;;;", 35 },
      { "C", 9 }, { "E;1792001305;1792000900;s7k2m4:ab3f1235", 47 },
      { "L;p9x3c1;1;1792002010;LC;1;", 35 },
      { "R;p9x3c1;1;1792002060;A;LOOT_COUNCIL;;Bo Marsh;aw-2h6j9z4b", 66 }, { "P;1;2.0.0", 17 },
      -- The council's (#225).
      { "U;1792000900;Rae Quill=1792000900,Ana Vale=1792000900,Dee Holt=1792000900", 81 },
      { "W;p9x3c1;1;1792002010;1792002016;item:16812::::::::60:::::::", 68 },
      { "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;warrior;;item:16812::::::::60:::::::;16800", 94 },
      { "V;p9x3c1;1;1792002010;1792000900;1792002030;Bo Marsh", 60 },
      { "V;p9x3c1;1;1792002010;1792000900;1792002031;Zoé Brûlé", 64 },
      { "T;p9x3c1;1;1792002010;1792002033;1792000900;6;9;2;Ana Vale=Bo Marsh,Dee Holt=Zoé Brûlé", 97 },
      { "U;1792002040;Rae Quill=1792000900,Ana Vale=1792000900", 61 },
      { "T;p9x3c1;1;1792002010;1792002041;1792002040;6;9;2;Ana Vale=Bo Marsh", 75 },
      { "U;1792002050;Rae Quill=1792000900,Ana Vale=1792000900,Dee Holt=1792002050", 81 },
    }
    for _, example in ipairs(examples) do
      it("decode and encode 10.13's " .. example[1], function()
        local kind = example[1]:sub(1, 1)
        local codec = Session.Kind(kind)
        local fields = codec.decode(example[1])
        assert.is_table(fields)
        assert.are.equal(kind, fields.kind)
        assert.are.equal(example[1], codec.encode(fields))
        assert.are.equal(example[2], #"BFSESS1\t" + #example[1])
      end)
    end

    it("read the fields 10.8 names", function()
      assert.are.same({ kind = "B", sid = "s7k2m4", copy = 2, copies = 2, rev = 1792001101, raid = "SA0001",
        at = 1792001100, boss = "Lucifron", item = 16800, answer = "SR", names = { BO, ZOE } },
        Session.Kind("B").decode(B2))
      assert.are.same({ kind = "R", sid = "s7k2m4", copy = 2, rev = 1792001190, outcome = "A", method = "SR",
        roll = 77, winner = BO, key = "aw-6k1m4v8z" }, Session.Kind("R").decode(R2))
      assert.are.same({ kind = "P", reply = 1, version = "2.0.0" }, Session.Kind("P").decode("P;1;2.0.0"))
      assert.are.same({ kind = "U", rev = 1792002040, members = { { name = RAE, since = 1792000900 },
        { name = ANA, since = 1792000900 } } }, Session.Kind("U").decode("U;1792002040;Rae Quill=1792000900,"
        .. "Ana Vale=1792000900"))
      assert.are.same({ kind = "A", sid = "p9x3c1", copy = 1, call = 1792002010, rev = 1792002017, name = BO,
        answer = "W", class = "warrior", worn = { "item:16812::::::::60:::::::" }, won = { 16800 } },
        Session.Kind("A").decode("A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;warrior;;"
          .. "item:16812::::::::60:::::::;16800"))
      assert.are.same({ kind = "V", sid = "p9x3c1", copy = 1, call = 1792002010, council = 1792000900,
        at = 1792002030 }, Session.Kind("V").decode("V;p9x3c1;1;1792002010;1792000900;1792002030;"))
      assert.are.same({ kind = "T", sid = "p9x3c1", copy = 1, call = 1792002010, rev = 1792002041,
        council = 1792002040, passed = 6, waiting = 9, noaddon = 2,
        votes = { { voter = ANA, person = BO } } },
        Session.Kind("T").decode("T;p9x3c1;1;1792002010;1792002041;1792002040;6;9;2;Ana Vale=Bo Marsh"))
    end)

    it("give a U's members added by it its own rev, as it leaves", function()
      local members = { { name = RAE, since = 1792000900 }, { name = ANA } }
      local body = Session.Kind("U").encode({ members = members }, { rev = 1792002050 })
      assert.are.equal("U;1792002050;Rae Quill=1792000900,Ana Vale=1792002050", body)
    end)

    it("send a worn item past 100 bytes as item:<id> alone", function()
      local long = "item:16812:" .. string.rep("1:", 60)
      local body = Session.Kind("W").encode({ sid = "p9x3c1", copy = 1, call = 1792002010, at = 1792002016,
        worn = { long, "item:16813::::::::60:::::::" } })
      assert.are.equal("W;p9x3c1;1;1792002010;1792002016;item:16812,item:16813::::::::60:::::::", body)
      assert.are.same({ "item:16812", "item:16813::::::::60:::::::" }, Session.Kind("W").decode(body).worn)
    end)

    -- 10.8's worst cases for the council: V 102 and W 243 whole; U of 40 and T of 40 votes chunked
    -- within 40 chunks.
    it("fit the council's worst cases: V 102, W 243, and a council or tally of 40 in K chunks", function()
      local longest = string.rep("é", 12) .. " " .. string.rep("ü", 12)
      local item = "item:" .. string.rep("1", 95)
      local whole = {
        V = { { sid = "s7k2m4", copy = 40, call = 1792002010, council = 1792000900, at = 1792002030,
          ["for"] = longest }, 102 },
        W = { { sid = "s7k2m4", copy = 40, call = 1792002010, at = 1792002016, worn = { item, item } }, 243 },
      }
      for kind, case in pairs(whole) do
        local body = Session.Kind(kind).encode(case[1])
        assert.is_table(Session.Kind(kind).decode(body), kind)
        assert.are.equal(case[2], #"BFSESS1\t" + #body, kind)
      end
      -- Forty distinct longest names: 12 + 1 + 12 two-byte letters each.
      local people, members, votes = {}, {}, {}
      local letters = { "à", "á", "â", "ã", "ä", "å", "æ", "ç", "è", "é" }
      for i = 1, 40 do
        people[i] = string.rep("é", 10) .. letters[math.floor((i - 1) / 10) + 1] .. letters[(i - 1) % 10 + 1]
          .. " " .. string.rep("ü", 12)
        members[i] = { name = people[i], since = 1792000900 }
      end
      for i = 1, 40 do votes[i] = { voter = people[i], person = people[41 - i] } end
      masterIs(1)
      for kind, fields in pairs({ U = { rev = 1792002050, members = members },
        T = { sid = "s7k2m4", copy = 40, call = 1792002010, rev = 1792002033, council = 1792000900,
          passed = 40, waiting = 40, noaddon = 40, votes = votes } }) do
        wow.addonMessages = {}
        assert.is_true(Session.Send(kind, fields), kind)
        for _ = 1, 40 do wow.advance(1) end
        local chunks = texts()
        assert.is_true(#chunks > 1 and #chunks <= 40, kind)
        for _, chunk in ipairs(chunks) do assert.is_true(#"BFSESS1\t" + #chunk <= 255) end
      end
    end)

    -- R's 127 counts a 15-character method with a roll and a winner; the longest that may have both
    -- is MAIN_SPEC (or OFF_SPEC), 6 shorter.
    it("fit 255 bytes at the worst cases 10.8 counts: P 44, C 9, X 41, R 127", function()
      local longest = string.rep("é", 12) .. " " .. string.rep("ü", 12)
      assert.are.equal(49, #longest)
      local worst = {
        P = { { reply = 1, version = "1." .. string.rep("9", 30) }, 44 },
        C = { {}, 9 },
        X = { { sid = "s7k2m4", copy = 40, call = 1792001130, at = 1792001134 }, 41 },
        R = { { sid = "s7k2m4", copy = 40, rev = 1792001190, outcome = "A", method = "MAIN_SPEC",
          roll = 100, winner = longest, key = string.rep("k", 24) }, 127 - 6 },
      }
      for kind, case in pairs(worst) do
        local codec = Session.Kind(kind)
        local body = codec.encode(case[1])
        assert.is_table(codec.decode(body), kind)
        assert.are.equal(case[2], #"BFSESS1\t" + #body, kind)
        assert.is_true(#"BFSESS1\t" + #body <= 255)
      end
    end)

    it("R for disenchant/bank round-trips with the recipient and is accepted without one", function()
      local codec = Session.Kind("R")
      local base = { sid = "s7k2m4", copy = 2, rev = 1792001190, outcome = "A", method = "DISENCHANT_BANK",
        key = "aw-6k1m4v8z" }
      for _, winner in ipairs({ "Rae Dunn", false }) do
        local f = codec.decode(codec.encode({ sid = base.sid, copy = 2, rev = base.rev, outcome = "A",
          method = base.method, key = base.key, winner = winner or nil }))
        assert.is_table(f)
        assert.equal(winner or nil, f.winner)
      end
      assert.is_table(codec.decode("R;s7k2m4;2;1792001190;A;DISENCHANT_BANK;;Rae Dunn;aw-4h8k2m6p"))
      assert.is_nil(codec.decode("R;s7k2m4;2;1792001190;A;SR;77;;aw-6k1m4v8z"))
    end)

    it("cut a boss name past 64 bytes, escaped, never inside a letter or a %XX", function()
      local codec = Session.Kind("B")
      local bosses = { "a" .. ("é"):rep(40), string.rep("a", 62) .. "%%%%", string.rep("a", 63) .. ";;" }
      for _, boss in ipairs(bosses) do
        local fields = codec.decode(codec.encode({ sid = "s7k2m4", copy = 1, copies = 1, rev = 1792001100,
          at = 1792001100, boss = boss, item = 16805, answer = "OPEN" }))
        assert.is_table(fields)
        assert.is_true(#ns.OpText.Escape(fields.boss) <= 64)
        assert.are.equal(boss:sub(1, #fields.boss), fields.boss)
      end
    end)

    local malformed = {
      { "a name with =", "B;s7k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;16805;HR;Ana=Vale" },
      { "an empty name", "L;s7k2m4;2;1792001130;SR;1;Bo Marsh,,Zoé Brûlé" },
      { "a name over 49 bytes", "L;s7k2m4;2;1792001130;SR;1;" .. string.rep("a", 50) },
      { "copy 41", "L;s7k2m4;41;1792001130;SR;1;Bo Marsh" },
      { "a copy past its copies", "B;s7k2m4;3/2;1792001100;SA0001;1792001100;Lucifron;16805;HR;Ana Vale" },
      { "a short sid", "L;s7k2m;2;1792001130;SR;1;Bo Marsh" },
      { "an unknown mode", "L;s7k2m4;2;1792001130;NEED;1;Bo Marsh" },
      { "round 100", "L;s7k2m4;2;1792001130;SR;100;Bo Marsh" },
      { "HR naming no one", "B;s7k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;16805;HR;" },
      { "an 8-digit item", "B;s7k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;12345678;OPEN;" },
      { "a bad raid code", "B;s7k2m4;1/1;1792001100;XA0001;1792001100;Lucifron;16805;OPEN;" },
      { "a boss over 64 bytes", "B;s7k2m4;1/1;1792001100;SA0001;1792001100;" .. string.rep("a", 65)
        .. ";16805;OPEN;" },
      { "a key over 24", "R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;" .. string.rep("k", 25) },
      { "an open roll with no roll", "R;s7k2m4;2;1792001190;A;OPEN_ROLL;;Bo Marsh;aw-6k1m4v8z" },
      { "a loot council roll", "R;s7k2m4;2;1792001190;A;LOOT_COUNCIL;7;Bo Marsh;aw-6k1m4v8z" },
      { "an undo with a winner", "R;s7k2m4;2;1792001260;N;;;Bo Marsh;" },
      { "a bad escape", "L;s7k2m4;2;1792001130;SR;1;Bo%G1Marsh" },
      { "a field too many", "R;s7k2m4;2;1792001260;N;;;;;" },
      { "an upper-case digest", "E;1792001305;1792000900;s7k2m4:AB3F1235" },
      { "a P version that can't be read", "P;1;v2.0" },
      { "a P version with an empty number", "P;1;2..0" },
      { "a P version that isn't dotted", "P;1;2" },
      { "a P version with a suffix not after - or +", "P;1;2.0garbage" },
      { "a P version with an empty suffix", "P;1;2.0+" },
      { "a P version over 32 bytes", "P;1;2." .. string.rep("0", 31) },
      { "a P reply of 2", "P;2;2.0.0" },
      { "a U naming no one", "U;1792000900;" },
      { "a U member added after it", "U;1792000900;Rae Quill=1792000901" },
      { "a U naming one twice", "U;1792000900;Rae Quill=1792000900,Rae Quill=1792000900" },
      { "a U member with no since", "U;1792000900;Rae Quill" },
      { "a W with three worn items", "W;p9x3c1;1;1792002010;1792002016;item:1,item:2,item:3" },
      { "a W worn item that isn't an item", "W;p9x3c1;1;1792002010;1792002016;spell:16812" },
      { "a W worn item over 100 bytes", "W;p9x3c1;1;1792002010;1792002016;item:1" .. string.rep(":", 95) },
      { "an A answer that isn't W, H or -", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;X;;;;" },
      { "an A class not of 3.1", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;monk;;;" },
      { "an A reserve that isn't HR or SR", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;LC;;" },
      { "an A added by hand wearing something", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;H;;;item:1;" },
      { "an A with 21 won", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;;;"
        .. string.rep("16800,", 20) .. "16800" },
      { "an A won that isn't an item id", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;;;x" },
      { "an A won with a bad id after a good one", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;;;16800,x" },
      { "an A won with an empty id last", "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;;;16800," },
      { "an A won with an 8-digit id after a good one",
        "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;;;16800,99999999" },
      { "an A won with a bad id in the middle",
        "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;;;16800,x,16801" },
      { "a V for a name with =", "V;p9x3c1;1;1792002010;1792000900;1792002030;Bo=Marsh" },
      { "a T with more without the add-on than waiting",
        "T;p9x3c1;1;1792002010;1792002033;1792000900;6;1;2;" },
      { "a T count of 41", "T;p9x3c1;1;1792002010;1792002033;1792000900;41;9;2;" },
      { "a T voter twice", "T;p9x3c1;1;1792002010;1792002033;1792000900;6;9;2;Ana Vale=Bo Marsh,"
        .. "Ana Vale=Zoé Brûlé" },
    }
    for _, case in ipairs(malformed) do
      it("drop and log a message with " .. case[1], function()
        local summaries = 0
        Session.onSummary = function() summaries = summaries + 1 end
        Session.onPresence = function() summaries = summaries + 1 end
        receive(case[2])
        assert.is_true(logged("dropped a malformed " .. case[2]:sub(1, 1) .. " message from Rae Quill"))
        assert.is_nil(Store.Get(RAE, "s7k2m4"))
        assert.are.equal(0, summaries)
      end)
    end

    it("never send a message their own decode would refuse", function()
      local ok, why = Session.Send("L", { sid = "s7k2m4", copy = 2, mode = "SR", round = 1,
        names = { "Bo,Marsh" } }, { stamps = { rev = "copy:2" } })
      assert.is_false(ok)
      assert.are.equal("it is malformed", why)
      assert.is_true(logged("didn't send a L message: it is malformed."))
    end)
  end)

  describe("whom a copy trusts", function()
    it("takes B, L, R and E on the group channel from the game-named loot master", function()
      local summaries = {}
      Session.onSummary = function(fields, sender) summaries[#summaries + 1] = { fields.at, sender } end
      receive(B2)
      receive(L2)
      receive("E;1792001305;1792000900;s7k2m4:ab3f1235")
      assert.is_true(listed(RAE, 2))
      assert.are.equal(1792001130, stage(RAE, 2))
      assert.are.same({ { 1792001305, RAE } }, summaries)
    end)

    it("ignores B, L, R and E from anyone else, even one naming the loot master inside it", function()
      Session.onSummary = function() error("not from the loot master") end
      receive("B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16800;SR;Rae Quill", BO)
      receive("L;s7k2m4;2;1792001130;SR;1;Rae Quill", BO)
      receive("R;s7k2m4;2;1792001190;A;SR;77;Rae Quill;aw-6k1m4v8z", BO)
      receive("E;1792001305;1792000900;s7k2m4:ab3f1235", BO)
      assert.is_nil(Store.Get(BO, "s7k2m4"))
      assert.is_nil(Store.Get(RAE, "s7k2m4"))
      assert.is_true(logged("refused Bo Marsh's B message: they aren't the loot master."))
      assert.is_true(logged("refused Bo Marsh's E message: they aren't the loot master."))
    end)

    it("ignores the loot master's B, L, R and E as a whisper", function()
      for _, body in ipairs({ B2, L2, R2, "E;1792001305;1792000900;" }) do receive(body, RAE, "WHISPER") end
      assert.is_nil(Store.Get(RAE, "s7k2m4"))
      assert.is_true(logged("refused Rae Quill's R message: it didn't come on the group channel."))
    end)

    it("applies none with master loot off", function()
      wow.state.lootMethod = { "group", 0, 0 }
      for _, body in ipairs({ B2, L2, R2 }) do receive(body) end
      assert.is_nil(Store.Get(RAE, "s7k2m4"))
      assert.is_true(logged("refused Rae Quill's L message: master loot is off."))
    end)

    it("ignores B, L and R for a session that has ended", function()
      receive(B2)
      Store.End(RAE, "s7k2m4")
      receive(L2)
      receive(R2)
      receive("B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16805;HR;Ana Vale")
      assert.is_nil(stage(RAE, 2))
      assert.is_false(listed(RAE, 1))
      assert.is_true(logged("refused Rae Quill's R message: session s7k2m4 has ended."))
    end)

    it("never lets a new loot master touch a session the previous one owns", function()
      receive(B2)
      receive(L2)
      masterIs(4)
      receive("R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z", BO)
      receive(R2)
      assert.are.equal(1792001130, stage(RAE, 2))
      assert.are.equal(1792001190, stage(BO, 2))
      assert.is_false(listed(BO, 2))
    end)

    describe("X, on the loot master's copy", function()
      -- Dee is the loot master, with copy 2 listed and called by the SR mode given.
      local function called(mode, names)
        masterIs(1)
        Store.Apply(DEE, Session.Kind("B").decode(B2))
        Store.Apply(DEE, { kind = "L", sid = "s7k2m4", copy = 2, rev = 1792001130, mode = mode, round = 1,
          names = names })
      end

      local function answered(name)
        return Store.Answers(DEE, "s7k2m4", 2, 1792001130)[name] ~= nil
      end

      it("is taken whispered from a group member the call names", function()
        called("SR", { BO, ZOE })
        receive(X2, ZOE, "WHISPER")
        assert.is_true(answered(ZOE))
      end)

      it("is refused from a group member the call doesn't name, on the group channel, or outside the group",
        function()
          called("SR", { BO, ZOE })
          receive(X2, CY, "WHISPER")
          receive(X2, BO, "RAID")
          wow.state.group[6] = nil
          receive(X2, CY, "WHISPER")
          assert.is_false(answered(CY))
          assert.is_false(answered(BO))
          assert.is_true(logged("refused Cy Orchard's X message: they aren't named in the call."))
          assert.is_true(logged("refused Bo Marsh's X message: it wasn't whispered."))
        end)

      for _, mode in ipairs({ "OPEN", "LC" }) do
        it("is taken from anyone in the group for an " .. mode .. " call", function()
          called(mode, {})
          receive(X2, CY, "WHISPER")
          assert.is_true(answered(CY))
        end)
      end

      it("is refused for a call that isn't the copy's open one, or once a result closed it", function()
        called("SR", { BO, ZOE })
        receive("X;s7k2m4;2;1792001129;1792001134", ZOE, "WHISPER")
        assert.is_true(logged("refused Zoé Brûlé's X message: call 1792001129 isn't open."))
        Store.Apply(DEE, Session.Kind("R").decode(R2))
        receive(X2, ZOE, "WHISPER")
        assert.is_false(answered(ZOE))
      end)

      it("is refused when this copy's player isn't the loot master", function()
        called("SR", { BO, ZOE })
        masterIs(2)
        receive(X2, ZOE, "WHISPER")
        assert.is_false(answered(ZOE))
        assert.is_true(logged("refused Zoé Brûlé's X message: this player isn't the loot master."))
      end)
    end)

    describe("the council's kinds (#225)", function()
      local U = "U;1792000900;Rae Quill=1792000900,Ana Vale=1792000900,Dee Holt=1792000900"
      local BC = "B;p9x3c1;1/1;1792002000;SA0001;1792002000;Magmadar;16796;OPEN;"
      local LC = "L;p9x3c1;1;1792002010;LC;1;"
      local A = "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;warrior;;item:16812::::::::60:::::::;16800"
      local T = "T;p9x3c1;1;1792002010;1792002033;1792000900;6;9;2;Ana Vale=Bo Marsh"
      local W = "W;p9x3c1;1;1792002010;1792002016;item:16812::::::::60:::::::"
      local VOTE = "V;p9x3c1;1;1792002010;1792000900;1792002030;Bo Marsh"

      it("takes U, A and T on the group channel from the game-named loot master only", function()
        for _, body in ipairs({ U, BC, LC, A, T }) do receive(body) end
        assert.are.equal(1792000900, Store.Council(RAE).rev)
        assert.are.equal("W", Store.Relays(RAE, "p9x3c1", 1, 1792002010)[BO].answer)
        assert.are.equal(1792002033, Store.Tally(RAE, "p9x3c1", 1, 1792002010).rev)
        receive("U;1792000950;Bo Marsh=1792000950", BO)
        receive("U;1792000950;Rae Quill=1792000900", RAE, "WHISPER")
        receive("A;p9x3c1;1;1792002010;1792002020;Bo Marsh;-;;;;", ANA)
        receive("T;p9x3c1;1;1792002010;1792002040;1792000900;6;9;2;", ANA)
        assert.is_nil(Store.Council(BO))
        assert.are.equal(1792000900, Store.Council(RAE).rev)
        assert.are.equal("W", Store.Relays(RAE, "p9x3c1", 1, 1792002010)[BO].answer)
        assert.are.equal(1792002033, Store.Tally(RAE, "p9x3c1", 1, 1792002010).rev)
        assert.is_true(logged("refused Bo Marsh's U message: they aren't the loot master."))
        assert.is_true(logged("refused Rae Quill's U message: it didn't come on the group channel."))
        assert.is_true(logged("refused Ana Vale's A message: they aren't the loot master."))
        assert.is_true(logged("refused Ana Vale's T message: they aren't the loot master."))
      end)

      it("ignores A and T for a session that has ended", function()
        receive(BC)
        receive(LC)
        Store.End(RAE, "p9x3c1")
        receive(A)
        receive(T)
        assert.same({}, Store.Relays(RAE, "p9x3c1", 1, 1792002010))
        assert.is_true(logged("refused Rae Quill's A message: session p9x3c1 has ended."))
      end)

      -- On Dee's copy as the loot master: copy 1 of p9x3c1 listed and the call given, Dee's council
      -- the first U above, and Bo relayed as wanting it.
      local function councilRequest(mode)
        masterIs(1)
        local call = mode == "LC" and LC or "L;p9x3c1;1;1792002010;" .. mode .. ";1;Bo Marsh"
        for _, body in ipairs({ U, BC, call, A }) do
          Store.Apply(DEE, Session.Kind(body:sub(1, 1)).decode(body))
        end
      end

      it("takes W whispered to the loot master's copy for its open council request, from anyone in the group",
        function()
          councilRequest("LC")
          receive(W, BO, "WHISPER")
          receive(W, CY, "WHISPER")
          assert.are.equal("W", Store.Answers(DEE, "p9x3c1", 1, 1792002010)[BO].kind)
          assert.are.same({ "item:16812::::::::60:::::::" },
            Store.Answers(DEE, "p9x3c1", 1, 1792002010)[CY].worn)
        end)

      it("refuses W on the group channel, for a call that isn't open, or for a roll call", function()
        councilRequest("LC")
        receive(W, BO, "RAID")
        receive("W;p9x3c1;1;1792002009;1792002016;", BO, "WHISPER")
        assert.same({}, Store.Answers(DEE, "p9x3c1", 1, 1792002010))
        assert.is_true(logged("refused Bo Marsh's W message: it wasn't whispered."))
        assert.is_true(logged("refused Bo Marsh's W message: call 1792002009 isn't open."))
        Store.Apply(DEE, Session.Kind("L").decode("L;p9x3c1;1;1792002020;OPEN;1;"))
        receive("W;p9x3c1;1;1792002020;1792002021;", BO, "WHISPER")
        assert.same({}, Store.Answers(DEE, "p9x3c1", 1, 1792002020))
        assert.is_true(logged("refused Bo Marsh's W message: call 1792002020 isn't a council request."))
      end)

      describe("V", function()
        local votes
        before_each(function()
          votes = {}
          Session.onVote = function(fields, sender) votes[#votes + 1] = { sender, fields["for"] } end
        end)

        it("is taken whispered from a council member in the group, for someone who wants it or no one",
          function()
            councilRequest("LC")
            receive(VOTE, ANA, "WHISPER")
            receive("V;p9x3c1;1;1792002010;1792000900;1792002031;", ANA, "WHISPER")
            assert.same({ { ANA, BO }, { ANA, nil } }, votes)
          end)

        it("is refused from someone not on the council, out of the group, or not whispered", function()
          councilRequest("LC")
          receive(VOTE, CY, "WHISPER")
          receive(VOTE, ANA, "RAID")
          wow.state.group[2] = "Fen Wold"
          receive(VOTE, RAE, "WHISPER")
          assert.same({}, votes)
          assert.is_true(logged("refused Cy Orchard's V message: they aren't on the council."))
          assert.is_true(logged("refused Ana Vale's V message: it wasn't whispered."))
        end)

        it("is refused under a council from before the voter was last added (10.13)", function()
          councilRequest("LC")
          -- Dee is taken off, then put back: a vote naming the first council is from before.
          Store.Apply(DEE, Session.Kind("U").decode("U;1792002040;Dee Holt=1792000900,Ana Vale=1792000900"))
          Store.Apply(DEE, Session.Kind("U").decode("U;1792002050;Dee Holt=1792000900,Ana Vale=1792000900,"
            .. "Zoé Brûlé=1792002050"))
          receive("V;p9x3c1;1;1792002010;1792000900;1792002031;Bo Marsh", ZOE, "WHISPER")
          receive("V;p9x3c1;1;1792002010;1792002050;1792002052;Bo Marsh", ZOE, "WHISPER")
          assert.same({ { ZOE, BO } }, votes)
          assert.is_true(logged("refused Zoé Brûlé's V message: council 1792000900 is from before they were "
            .. "last added."))
        end)

        it("is refused for someone who doesn't want it, or once the request is closed", function()
          councilRequest("LC")
          receive("V;p9x3c1;1;1792002010;1792000900;1792002030;Cy Orchard", ANA, "WHISPER")
          Store.Apply(DEE, Session.Kind("A").decode("A;p9x3c1;1;1792002010;1792002020;Bo Marsh;-;;;;"))
          receive(VOTE, ANA, "WHISPER")
          Store.Apply(DEE, Session.Kind("R").decode("R;p9x3c1;1;1792002060;A;LOOT_COUNCIL;;Bo Marsh;"
            .. "aw-2h6j9z4b"))
          receive("V;p9x3c1;1;1792002010;1792000900;1792002031;", ANA, "WHISPER")
          assert.same({}, votes)
          assert.is_true(logged("refused Ana Vale's V message: Cy Orchard doesn't want it."))
          assert.is_true(logged("refused Ana Vale's V message: Bo Marsh doesn't want it."))
          assert.is_true(logged("refused Ana Vale's V message: call 1792002010 isn't an open council "
            .. "request."))
        end)

        it("is refused for a roll call, and when this player isn't the loot master", function()
          councilRequest("SR")
          receive(VOTE, ANA, "WHISPER")
          assert.is_true(logged("refused Ana Vale's V message: call 1792002010 isn't an open council "
            .. "request."))
          masterIs(2)
          receive(VOTE, ANA, "WHISPER")
          assert.same({}, votes)
          assert.is_true(logged("refused Ana Vale's V message: this player isn't the loot master."))
        end)
      end)
    end)

    it("takes C whispered to the loot master's copy from a group member, once per 30 seconds each", function()
      local asks = {}
      Session.onCatchUp = function(sender) asks[#asks + 1] = sender end
      masterIs(1)
      receive("C", CY, "WHISPER")
      receive("C", CY, "WHISPER")
      receive("C", BO, "WHISPER")
      receive("C", ANA, "RAID")
      wow.advance(29)
      receive("C", CY, "WHISPER")
      wow.advance(1)
      receive("C", CY, "WHISPER")
      masterIs(2)
      receive("C", ANA, "WHISPER")
      assert.are.same({ CY, BO, CY }, asks)
      assert.is_true(logged("refused Cy Orchard's C message: they asked less than 30 seconds ago."))
      assert.is_true(logged("refused Ana Vale's C message: it wasn't whispered."))
      assert.is_true(logged("refused Ana Vale's C message: this player isn't the loot master."))
    end)

    it("takes P from a group member on the group channel and anyone on GUILD, never as a whisper", function()
      local heard = {}
      Session.onPresence = function(fields, sender, channel)
        heard[#heard + 1] = { fields.reply, fields.version, sender, channel }
      end
      receive("P;1;2.0.0", BO, "RAID")
      receive("P;0;2.1.0-rc1", "Fen Wold", "GUILD")
      receive("P;1;2.0.0", "Fen Wold", "RAID")
      receive("P;1;2.0.0", BO, "WHISPER")
      assert.are.same({ { 1, "2.0.0", BO, "RAID" }, { 0, "2.1.0-rc1", "Fen Wold", "GUILD" } }, heard)
      assert.is_true(logged("refused Bo Marsh's P message: presence only comes to the group or the guild."))
    end)

    it("never makes an award operation from any kind", function()
      local function copy(value)
        if type(value) ~= "table" then return value end
        local out = {}
        for key, each in pairs(value) do out[key] = copy(each) end
        return out
      end
      local saved = copy(ns.db)
      masterIs(1)
      Store.Apply(DEE, Session.Kind("B").decode(B2))
      Store.Apply(DEE, Session.Kind("L").decode(L2))
      receive(X2, ZOE, "WHISPER")
      receive("C", ZOE, "WHISPER")
      masterIs(2)
      for _, body in ipairs({ B1, B2, L2, R2, "E;1792001305;1792000900;s7k2m4:ab3f1235", "P;1;2.0.0" }) do
        receive(body)
      end
      assert.are.equal(1792001190, stage(RAE, 2))
      -- Only the session's own saved field changes (spec 10.14): no award, operation or record.
      local now = copy(ns.db)
      now.session = nil
      assert.are.same(saved, now)
    end)
  end)
  it("keeps only the newest waiting message per 10.6's keys in a boss fight", function()
    masterIs(1)
    wow.state.inGuild = true
    local B, L, R = Session.Kind("B").decode(B1), Session.Kind("L").decode(L2), Session.Kind("R").decode(R2)
    B.copy, B.copies = 1, 2
    local function send(kind, fields, to) assert.is_true(Session.Send(kind, fields, { to = to })) end
    wow.bossFight(true)
    send("B", B)
    send("B", Session.Kind("B").decode(B2))
    send("B", (function() local f = Session.Kind("B").decode(B1); f.rev = f.rev + 50; return f end)())
    send("L", L)
    send("R", R)
    send("X", { sid = "s7k2m4", copy = 2, call = 1, at = 1792001134 }, RAE)
    send("X", { sid = "s7k2m4", copy = 2, call = 1, at = 1792001135 }, RAE)
    send("X", { sid = "s7k2m4", copy = 2, call = 2, at = 1792001136 }, RAE)
    send("C", {}, RAE)
    send("C", {}, RAE)
    send("E", { at = 1792001305, sessions = {} })
    send("E", { at = 1792001306, sessions = {} })
    send("P", { reply = 1, version = "2.0.0" })
    send("P", { reply = 0, version = "2.0.0" })
    send("P", { reply = 1, version = "2.0.0" }, "GUILD")
    wow.bossFight(false)
    for _ = 1, 12 do wow.advance(1) end
    assert.are.same({ B2, "B;s7k2m4;1/2;1792001150;SA0001;1792001100;Lucifron;16805;HR;Ana Vale", R2,
      "X;s7k2m4;2;1;1792001135", "X;s7k2m4;2;2;1792001136", "C", "E;1792001306;;", "P;0;2.0.0", "P;1;2.0.0" },
      texts())
  end)

  it("keeps only the newest waiting council message per 10.6's keys in a boss fight (#225)", function()
    masterIs(1)
    local function send(body, to)
      assert.is_true(Session.Send(body:sub(1, 1), Session.Kind(body:sub(1, 1)).decode(body), { to = to }))
    end
    wow.bossFight(true)
    send("U;1792000900;Dee Holt=1792000900")
    send("U;1792000950;Dee Holt=1792000900,Ana Vale=1792000950")
    send("A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;;;;")
    send("A;p9x3c1;1;1792002010;1792002018;Zoé Brûlé;W;;;;")
    send("A;p9x3c1;1;1792002010;1792002019;Bo Marsh;-;;;;")
    send("T;p9x3c1;1;1792002010;1792002033;1792000900;6;9;2;")
    send("T;p9x3c1;1;1792002010;1792002034;1792000900;7;8;2;")
    send("X;p9x3c1;1;1792002010;1792002015", RAE)
    send("W;p9x3c1;1;1792002010;1792002016;", RAE)
    send("V;p9x3c1;1;1792002010;1792000900;1792002030;Bo Marsh", RAE)
    send("V;p9x3c1;1;1792002010;1792000900;1792002031;", RAE)
    wow.bossFight(false)
    for _ = 1, 10 do wow.advance(1) end
    assert.are.same({ "U;1792000950;Dee Holt=1792000900,Ana Vale=1792000950",
      "A;p9x3c1;1;1792002010;1792002018;Zoé Brûlé;W;;;;", "A;p9x3c1;1;1792002010;1792002019;Bo Marsh;-;;;;",
      "T;p9x3c1;1;1792002010;1792002034;1792000900;7;8;2;", "W;p9x3c1;1;1792002010;1792002016;",
      "V;p9x3c1;1;1792002010;1792000900;1792002031;" }, texts())
  end)
end)

describe("The loot session (#242)", function()
  local ns, Session, Store
  local RAID_ID = "raid00001"
  local RAE, ANA = "Rae Quill", "Ana Vale"
  local GROUP = { RAE, ANA, BO, ZOE, CY }
  local HR_ITEM, SR_ITEM, OPEN_ITEM = 16805, 16800, 16801

  local function link(item)
    return "|cffa335ee|Hitem:" .. item .. "::::::::60:::::|h[Item " .. item .. "]|h|r"
  end
  local function holder(char, kind)
    return { user = char:lower():gsub("[^%w]", ""), char = char, kind = kind, trial = false }
  end
  local function tree()
    return {
      formatVersion = 1, raid = RAID_ID, code = "SA0001", env = "staging", name = "Molten Core",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.1.0", url = "https://example.invalid/addon" },
      bosses = { { id = "lb_lucifron", name = "Lucifron", trash = false,
        items = { HR_ITEM, SR_ITEM, OPEN_ITEM } } },
      reserves = { [HR_ITEM] = { holder(ANA, "HR") }, [SR_ITEM] = { holder(BO, "SR"), holder(ZOE, "SR") } },
      awards = {}, officers = { RAE },
    }
  end

  -- Moves the game's clock and the Unix clock together, a second at a time.
  local function tick(seconds)
    for _ = 1, seconds or 1 do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
  end
  -- The loot session's bodies sent, oldest first.
  local function bodies()
    local list = {}
    for _, m in ipairs(wow.addonMessages) do
      if m.prefix == "BFSESS1" then list[#list + 1] = m.text end
    end
    return list
  end
  local function logged(text)
    for _, entry in ipairs(ns.log) do
      if entry.text:find(text, 1, true) then return true end
    end
    return false
  end
  local function click(fn, ...)
    local args, out = { ... }, nil
    wow.click(function() out = { fn(unpack(args)) } end)
    return unpack(out)
  end

  -- Rae, an officer with the raid loaded, is the loot master of a raid group.
  local function asLootMaster()
    ns = wow.start()
    Session, Store = ns.Session, ns.SessionStore
    wow.state.player = RAE
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(), "0.1.0")), "pasted")
    assert.is_true(ns.Selection.ChooseRaid(RAID_ID, true))
    wow.state.group, wow.state.groupIsRaid = GROUP, true
    wow.state.lootMethod = { "master", 0, 1 }
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
  end

  -- The items, taken from one corpse in one Take all and found in the bags together: their drop ids.
  local slots = 0
  local function hold(items, corpse)
    local ids = {}
    for i, item in ipairs(items) do
      ids[i] = assert(ns.Drops.Record({ item = item, link = link(item), corpse = corpse or "c1", index = 1,
        boss = "lb_lucifron" }))
      assert(ns.Drops.Take(ids[i]))
    end
    for _, item in ipairs(items) do
      slots = slots + 1
      wow.state.bags[0][slots] = { id = item, link = link(item), guid = "g" .. slots }
    end
    wow.fire("BAG_UPDATE", 0)
    tick()
    for _, id in ipairs(ids) do assert.equal("held", ns.Drops.Get(id).state) end
    return unpack(ids)
  end

  -- The session's sid, from the first B sent.
  local function sidOf(list) return (list or bodies())[1]:match("^B;(%w+);") end

  before_each(function() slots = 0 end)

  describe("on the loot master's copy", function()
    before_each(asLootMaster)

    it("sends each held copy's listing, numbered in its corpse's session, and keeps it itself", function()
      hold({ HR_ITEM, SR_ITEM, OPEN_ITEM })
      tick(5)
      local list, sid = bodies(), sidOf()
      local at = tonumber(list[1]:match("^B;%w+;1/3;%d+;SA0001;(%d+);"))
      local revs = {}
      for i, body in ipairs(list) do revs[i] = tonumber(body:match("^B;%w+;%d/3;(%d+);")) end
      assert.same({
        ("B;%s;1/3;%d;SA0001;%d;Lucifron;16805;HR;Ana Vale"):format(sid, revs[1], at),
        ("B;%s;2/3;%d;SA0001;%d;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"):format(sid, revs[2], at),
        ("B;%s;3/3;%d;SA0001;%d;Lucifron;16801;OPEN;"):format(sid, revs[3], at),
      }, list)
      assert.equal("RAID", wow.addonMessages[#wow.addonMessages].channel)
      assert.equal(revs[2], Store.Get(RAE, sid).items[2].listing.rev)
      assert.equal(at, Store.Get(RAE, sid).at)
      -- A second corpse is a second session; nothing unchanged is sent again.
      hold({ HR_ITEM }, "c2")
      tick(5)
      assert.equal(4, #bodies())
      assert.truthy(bodies()[4]:find("^B;%w+;1/1;"))
      assert.are_not.equal(sid, sidOf({ bodies()[4] }))
    end)

    it("sends each roll call and re-roll, and a call ended with no award as a result of none", function()
      local _, sr = hold({ HR_ITEM, SR_ITEM })
      tick(5)
      local sid = sidOf()
      wow.addonMessages = {}
      assert.truthy(click(ns.Rolls.StartCopy, sr))
      tick(3)
      local called = bodies()[1]
      assert.truthy(called:find("^L;" .. sid .. ";2;%d+;SR;1;Bo Marsh,Zoé Brûlé$"))
      wow.fire("CHAT_MSG_SYSTEM", BO .. " rolls 50 (1-100)")
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 50 (1-100)")
      assert.truthy(click(ns.Rolls.Reroll, sr))
      tick(3)
      assert.truthy(bodies()[2]:find("^L;" .. sid .. ";2;%d+;SR;2;Bo Marsh,Zoé Brûlé$"))
      ns.Rolls.End(sr)
      tick(3)
      assert.truthy(bodies()[3]:find("^R;" .. sid .. ";2;%d+;N;;;;$"))
      assert.equal(3, #bodies())
      -- An open roll called instead of the reserves' answer.
      assert.truthy(click(ns.Rolls.StartCopy, sr, true))
      tick(3)
      assert.truthy(bodies()[4]:find("^L;" .. sid .. ";2;%d+;OPEN;1;$"))
    end)

    it("sends each award, reassignment and undo as one result each", function()
      local hr = hold({ HR_ITEM })
      tick(5)
      local sid = sidOf()
      wow.addonMessages = {}
      local op = assert(click(ns.Owed.Award, hr, { char = ANA, user = "anavale", method = "HR" }))
      tick(5)
      local function rev(i) return bodies()[i]:match("^R;%w+;1;(%d+);") end
      assert.same({ ("R;%s;1;%s;A;HR;;Ana Vale;%s"):format(sid, rev(1), op.id) }, bodies())
      local replace = assert(click(ns.Owed.GiveElse, hr, { char = BO, user = "bomarsh", method = "OPEN_ROLL",
        roll = 77 }))
      tick(5)
      assert.equal(2, #bodies())
      assert.equal(("R;%s;1;%s;A;OPEN_ROLL;77;Bo Marsh;%s"):format(sid, rev(2), replace.award.id),
        bodies()[2])
      assert(click(ns.Owed.Undo, hr))
      tick(5)
      assert.same({ ("R;%s;1;%s;N;;;;"):format(sid, rev(3)) }, { bodies()[3] })
      assert.is_true(tonumber(rev(1)) < tonumber(rev(2)) and tonumber(rev(2)) < tonumber(rev(3)))
      -- The copy waits for an award again, in the same session.
      assert.equal(1, #Store.Get(RAE, sid).items)
    end)

    it("sends a disenchant/bank award naming the raid's pick, and no one for a pick it can't send", function()
      local hr = hold({ HR_ITEM })
      tick(5)
      local sid = sidOf()
      ns.db.dbPick = { [ns.Drops.Get(hr).raid] = "Rae Dunn" }
      wow.addonMessages = {}
      local op = assert(click(ns.Owed.Award, hr, { user = "raedunn", method = "DISENCHANT_BANK" }))
      tick(5)
      assert.equal(("R;%s;1;%s;A;DISENCHANT_BANK;;Rae Dunn;%s"):format(sid,
        bodies()[1]:match("^R;%w+;1;(%d+);"), op.id), bodies()[1])
      assert(click(ns.Owed.Undo, hr))
      tick(5)
      wow.addonMessages = {}
      ns.db.dbPick = { [ns.Drops.Get(hr).raid] = "Rae,Dunn" }
      local again = assert(click(ns.Owed.Award, hr, { user = "raedunn", method = "DISENCHANT_BANK" }))
      tick(5)
      assert.equal(("R;%s;1;%s;A;DISENCHANT_BANK;;;%s"):format(sid,
        bodies()[1]:match("^R;%w+;1;(%d+);"), again.id), bodies()[1])
      -- One word, three words, a digit, a letter short or long: none is a "First Last"; an accented name is.
      local count = 0
      local function sentFor(pick)
        count = count + 1
        local id = hold({ 16900 + count })
        tick(5)
        wow.addonMessages = {}
        ns.db.dbPick = { [ns.Drops.Get(id).raid] = pick }
        assert(click(ns.Owed.Award, id, { user = "raedunn", method = "DISENCHANT_BANK" }))
        tick(5)
        for _, body in ipairs(bodies()) do
          if body:find("^R;") then return body end
        end
      end
      for _, pick in ipairs({ "Rae", "Rae Mae Dunn", "Rae D", "Rae Dun3", "Raeraeraeraer Dunn" }) do
        assert.is_truthy(sentFor(pick):find(";DISENCHANT_BANK;;;", 1, true), pick)
      end
      assert.is_truthy(sentFor("Zoé Brûlé"):find(";DISENCHANT_BANK;;Zoé Brûlé;", 1, true))
    end)

    it("marks a Pass in its roll-off, ignores one from someone not in it, and still counts a later roll",
      function()
        local _, sr = hold({ HR_ITEM, SR_ITEM })
        tick(5)
        local sid = sidOf()
        click(ns.Rolls.StartCopy, sr)
        tick(3)
        local rev = bodies()[3]:match("^L;%w+;2;(%d+);")
        local x = ("X;%s;2;%s;%d"):format(sid, rev, wow.state.time)
        local before = #ns.Records.Ops(RAID_ID)
        wow.fire("CHAT_MSG_ADDON", "BFSESS1", x, "WHISPER", ZOE)
        wow.fire("CHAT_MSG_ADDON", "BFSESS1", x, "WHISPER", CY)
        local result = ns.Rolls.Result(sr)
        assert.same({ ZOE }, result.passed)
        assert.same({ { name = BO }, { name = ZOE, passed = true } }, result.entries)
        assert.is_true(logged("refused Cy Orchard's X message: they aren't named in the call."))
        wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 90 (1-100)")
        assert.equal(ZOE, ns.Rolls.Result(sr).winner)
        assert.equal(before, #ns.Records.Ops(RAID_ID)) -- a Pass is never an award operation
        -- A Pass for an earlier call doesn't reach the re-roll.
        wow.fire("CHAT_MSG_SYSTEM", BO .. " rolls 90 (1-100)")
        click(ns.Rolls.Reroll, sr)
        local late = ("X;%s;2;%s;%d"):format(sid, rev, wow.state.time + 1)
        wow.fire("CHAT_MSG_ADDON", "BFSESS1", late, "WHISPER", BO)
        assert.same({}, ns.Rolls.Result(sr).passed)
      end)

    it("applies its own player's Pass on its copy and sends nothing", function()
      local open = hold({ OPEN_ITEM })
      tick(5)
      local sid = sidOf()
      click(ns.Rolls.StartCopy, open)
      tick(3)
      local sent = #wow.addonMessages
      assert.same({ true }, { Session.Pass(sid, 1) })
      assert.same({ true, "already" }, { Session.Pass(sid, 1) })
      tick(3)
      assert.equal(sent, #wow.addonMessages)
      assert.same({ RAE }, ns.Rolls.Result(open).passed)
      assert.is_true(Session.View()[1].copies[1].passed)
    end)

    it("sends nothing in practice mode, and drops what waited when it was turned on", function()
      wow.bossFight(true)
      hold({ HR_ITEM })
      wow.slash("/bf practice")
      wow.bossFight(false)
      tick(5)
      hold({ SR_ITEM }, "c2")
      tick(5)
      assert.same({}, bodies())
      assert.is_true(logged("dropped a waiting B message: it is no longer to be sent."))
    end)

    it("drops a listing the game refused once practice mode or another loot master stops it", function()
      for _, stop in ipairs({
        function() wow.slash("/bf practice") end,
        function()
          wow.state.lootMethod = { "master", 1, 2 }
          wow.fire("PARTY_LOOT_METHOD_CHANGED")
        end,
      }) do
        asLootMaster()
        wow.state.sendResult = _G.Enum.SendAddonMessageResult.AddonMessageThrottle
        hold({ HR_ITEM })
        tick(3)
        stop()
        wow.state.sendResult = nil
        tick(10)
        assert.same({}, bodies())
        assert.is_true(logged("dropped a waiting B message: it is no longer to be sent."))
      end
    end)

    it("sends an undo the queue refused once it can, looking again by itself", function()
      local hr = hold({ HR_ITEM })
      tick(5)
      assert(click(ns.Owed.Award, hr, { char = ANA, user = "anavale", method = "HR" }))
      tick(5)
      local queue = ns.Hub.QueueSession
      ns.Hub.QueueSession = function() return false, "the sending queue is full" end
      assert(click(ns.Owed.Undo, hr))
      tick(5)
      assert.equal(2, #bodies())
      ns.Hub.QueueSession = queue
      tick(10) -- it looks again by itself
      assert.equal(3, #bodies())
      assert.truthy(bodies()[3]:find("^R;%w+;1;%d+;N;;;;$"))
      assert.equal("N", Store.Get(RAE, sidOf()).items[1].stage.outcome)
    end)

    it("sends nothing while another is the loot master, or in members' mode", function()
      wow.state.lootMethod = { "master", 1, 2 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      hold({ HR_ITEM })
      tick(5)
      assert.same({}, bodies())
      assert(ns.Raids.Remove(RAID_ID, true))
      assert.equal("member", ns.Roles.Mode())
      wow.state.lootMethod = { "master", 0, 1 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      hold({ SR_ITEM }, "c2")
      tick(5)
      assert.same({}, bodies())
    end)

    it("ends its sessions when another becomes the loot master, and opens new ones for copies still waiting",
      function()
        local hr, sr = hold({ HR_ITEM, SR_ITEM })
        tick(5)
        local sid = sidOf()
        assert(click(ns.Owed.Award, hr, { char = ANA, user = "anavale", method = "HR" }))
        click(ns.Rolls.StartCopy, sr)
        wow.state.lootMethod = { "master", 1, 2 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        tick(5)
        assert.equal(2, #bodies()) -- neither the award nor the call goes
        assert.is_true(Store.Ended(RAE, sid))
        assert.is_nil(Store.OpenCall(RAE, sid, 2))
        assert.is_true(logged("ended session " .. sid .. "."))
        wow.state.lootMethod = { "master", 0, 1 }
        wow.fire("PARTY_LOOT_METHOD_CHANGED")
        tick(5)
        local list = bodies()
        -- The roll-off still reads rolls in chat, so its call goes to the new session too.
        assert.equal(4, #list)
        assert.truthy(list[3]:find("^B;%w+;1/1;%d+;SA0001;%d+;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé$"))
        local new = sidOf({ list[3] })
        assert.are_not.equal(sid, new)
        assert.truthy(list[4]:find("^L;" .. new .. ";1;%d+;SR;1;"))
      end)
  end)

  -- A /reload (or logout and login): a new session of the game with this one's saved data, its bags,
  -- group and clock, then the login event.
  local function reload(change)
    local saved, state = BureaucracyForeverDB, wow.state
    ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
    Session, Store = ns.Session, ns.SessionStore
    for _, field in ipairs({ "bags", "player", "group", "groupIsRaid", "lootMethod", "time" }) do
      wow.state[field] = state[field]
    end
    if change then change() end
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
  end

  -- The messages sent to whom: the group (nil) or a whisper's target.
  local function sentTo()
    local list = {}
    for _, m in ipairs(wow.addonMessages) do
      if m.prefix == "BFSESS1" then list[#list + 1] = { m.text, m.target } end
    end
    return list
  end

  describe("saved, on the loot master's copy (#316)", function()
    before_each(asLootMaster)

    it("rebuilds its sessions and stamps after a /reload, sending nothing again", function()
      local hr = hold({ HR_ITEM, SR_ITEM })
      tick(5)
      local sid = sidOf()
      assert(click(ns.Owed.Award, hr, { char = ANA, user = "anavale", method = "HR" }))
      tick(5)
      local before, digest = #bodies(), Store.Digest(RAE, sid)
      local rev = Store.Get(RAE, sid).items[1].stage.rev
      reload()
      tick(10)
      assert.equal(0, #bodies())
      assert.same({ digest, false }, { Store.Digest(RAE, sid), Store.Ended(RAE, sid) })
      assert.equal(rev, Session.LastStamp("copy:" .. sid .. ":1"))
      -- The next message about a copy goes on in its session with a later rev, even with the clock
      -- turned back.
      wow.state.time = wow.state.time - 30
      assert(click(ns.Owed.Undo, hr))
      tick(40)
      assert.truthy(bodies()[1]:find("^R;" .. sid .. ";1;%d+;N;;;;$"))
      assert.is_true(tonumber(bodies()[1]:match("^R;%w+;1;(%d+);")) > rev)
      assert.equal(3, before)
      assert.equal(1, #bodies())
    end)

    it("saves no string longer than the helper's 1,000 bytes, even with 40 holders", function()
      local many = tree()
      many.reserves[SR_ITEM] = {}
      -- The raid: Rae and 39 holders of 25 bytes each, whose names joined pass 1,000 bytes.
      wow.state.group = { RAE }
      for i = 1, 39 do
        local name = "Aaaaaaaaaa" .. string.char(96 + math.ceil(i / 26), 96 + (i - 1) % 26 + 1)
          .. " Bbbbbbbbbbbb"
        many.reserves[SR_ITEM][i] = holder(name, "SR")
        wow.state.group[i + 1] = name
      end
      wow.state.lootMethod = { "master", 0, 1 }
      local valid, why = ns.Snapshot.Validate(many, "0.1.0")
      assert(valid, why)
      assert(ns.Raids.Load(valid, "pasted"))
      hold({ SR_ITEM })
      tick(30)
      assert.truthy(bodies()[1]:find("^K;"))
      local function longest(value)
        if type(value) == "string" then return #value end
        if type(value) ~= "table" then return 0 end
        local most = 0
        for key, each in pairs(value) do most = math.max(most, longest(key), longest(each)) end
        return most
      end
      assert.is_true(longest(BureaucracyForeverDB.session) <= 1000)
    end)

    it("sends after a /reload what it had queued but not sent", function()
      wow.bossFight(true)
      hold({ HR_ITEM })
      tick(5)
      assert.equal(0, #bodies())
      reload()
      tick(5)
      assert.equal(1, #bodies())
      assert.truthy(bodies()[1]:find("^B;%w+;1/1;"))
    end)

    it("carries on an interrupted roll-off with the rolls counted, and says rolls may be missing", function()
      local _, sr = hold({ HR_ITEM, SR_ITEM })
      tick(5)
      click(ns.Rolls.StartCopy, sr)
      tick(3)
      wow.fire("CHAT_MSG_SYSTEM", BO .. " rolls 40 (1-100)")
      local x = ("X;%s;2;%s;%d"):format(sidOf(), bodies()[3]:match("^L;%w+;2;(%d+);"), wow.state.time)
      wow.fire("CHAT_MSG_ADDON", "BFSESS1", x, "WHISPER", ZOE)
      reload()
      local result = ns.Rolls.Result(sr)
      assert.same({ { name = BO, roll = 40 }, { name = ZOE, passed = true } }, result.entries)
      assert.is_true(result.interrupted)
      local told = wow.printed[#wow.printed]
      assert.truthy(told:find("Rolls made in between may be missing: call it again if anyone's is.", 1, true))
      -- It still reads rolls, and its call isn't sent again.
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 90 (1-100)")
      assert.equal(ZOE, ns.Rolls.Result(sr).winner)
      tick(5)
      assert.same({}, bodies())
      -- The saved file stays within the helper's limits (spec 8.3): no table deeper than 8.
      local function depth(value)
        if type(value) ~= "table" then return 0 end
        local most = 0
        for _, each in pairs(value) do most = math.max(most, depth(each)) end
        return most + 1
      end
      assert.is_true(depth(BureaucracyForeverDB) <= 8)
      -- Calling it again starts afresh.
      assert.truthy(click(ns.Rolls.StartCopy, sr))
      assert.is_false(ns.Rolls.Result(sr).interrupted)
      assert.equal(0, ns.Rolls.Result(sr).rolled)
    end)

    it("ends its own sessions at a /reload once another is the loot master", function()
      hold({ HR_ITEM })
      tick(5)
      local sid = sidOf()
      reload(function() wow.state.lootMethod = { "master", 1, 2 } end)
      assert.is_true(Store.Ended(RAE, sid))
      tick(5)
      assert.same({ { "C", ANA } }, sentTo()) -- it asks the new loot master, and sends nothing of its own
    end)

    describe("answering a catch-up", function()
      local function ask(who)
        wow.fire("CHAT_MSG_ADDON", "BFSESS1", "C", "WHISPER", who)
      end

      it("answers to the group in 10.12's order, every message as it was last sent, then an E", function()
        local hr, sr, open = hold({ HR_ITEM, SR_ITEM, OPEN_ITEM })
        tick(5)
        assert(click(ns.Owed.Award, hr, { char = ANA, user = "anavale", method = "HR" }))
        click(ns.Rolls.StartCopy, sr)
        tick(5)
        local second = hold({ HR_ITEM }, "c2")
        tick(5)
        assert(click(ns.Owed.Award, second, { char = ANA, user = "anavale", method = "HR" }))
        tick(5)
        local first = bodies()
        -- B1 B2 B3, R1, L2, then the second session's B and R.
        assert.equal(7, #first)
        local ops = #ns.Records.Ops(RAID_ID)
        wow.addonMessages = {}
        ask(CY)
        tick(15)
        local answer = bodies()
        local older, newer = sidOf(first), sidOf({ first[6] })
        local digests = ("%s:%s,%s:%s"):format(newer, Store.Digest(RAE, newer), older,
          Store.Digest(RAE, older))
        assert.same({ first[2], first[5], first[6], first[7], first[1], first[4], first[3] },
          { unpack(answer, 1, 7) })
        assert.truthy(answer[8]:find("^E;%d+;;" .. digests:gsub("%p", "%%%0") .. "$"))
        assert.equal(8, #answer)
        for _, m in ipairs(wow.addonMessages) do assert.is_nil(m.target) end
        assert.equal(ops, #ns.Records.Ops(RAID_ID)) -- a catch-up is never an award operation
        assert.truthy(open)
      end)

      it("puts the council first, and an open council request's relays and tally after its L (#225)",
        function()
        local first, second = hold({ OPEN_ITEM, HR_ITEM })
        tick(5)
        local sid = sidOf()
        local listings = bodies()
        -- The council and a council request on copy 1, as the loot master's copy holds them once sent.
        local U = "U;1792000900;Rae Quill=1792000900,Ana Vale=1792000900"
        local L = ("L;%s;1;%d;LC;1;"):format(sid, wow.state.time + 10)
        local A = ("A;%s;1;%d;%d;Bo Marsh;W;;;;"):format(sid, wow.state.time + 10, wow.state.time + 11)
        local T = ("T;%s;1;%d;%d;1792000900;0;3;0;Ana Vale=Bo Marsh"):format(sid, wow.state.time + 10,
          wow.state.time + 12)
        for _, body in ipairs({ U, L, A, T }) do
          Store.Apply(RAE, Session.Kind(body:sub(1, 1)).decode(body))
        end
        wow.addonMessages = {}
        ask(CY)
        tick(15)
        -- The loot master's copy also sends a fresh tally of the request its votes and answers make
        -- (#253): not part of the answer, left out here.
        local answer = {}
        for _, body in ipairs(bodies()) do
          if body:sub(1, 2) ~= "T;" or body == T then answer[#answer + 1] = body end
        end
        assert.same({ U, listings[1], L, A, T, listings[2] }, { unpack(answer, 1, 6) })
        assert.truthy(answer[7]:find("^E;%d+;1792000900;" .. sid .. ":" .. Store.Digest(RAE, sid) .. "$"))
        assert.equal(7, #answer)
        assert.truthy(first and second)
      end)

      it("answers one at a time, at most 50 of it waiting; a request during one queues one more", function()
        wow.state.bags[0].size = 100
        local items = {}
        for i = 1, 60 do items[i] = 200000 + i end
        hold({ unpack(items, 1, 30) })
        hold({ unpack(items, 31, 60) }, "c2")
        tick(70)
        assert.equal(60, #bodies())
        wow.addonMessages = {}
        local queue, waiting, most = ns.Hub.QueueSession, 0, 0
        -- Counts the answer's messages (the unkeyed ones) queued and not yet built to leave.
        ns.Hub.QueueSession = function(message)
          if message.key then return queue(message) end
          local build = message.build
          message.build = function()
            local built = build()
            if built then waiting = waiting - 1 end
            return built
          end
          waiting = waiting + 1
          most = math.max(most, waiting)
          local ok, why = queue(message)
          if not ok then waiting = waiting - 1 end
          return ok, why
        end
        ask(CY)
        tick(5)
        ask(BO)
        ask(ANA) -- covered by the one more Bo's asks for
        tick(200)
        -- Two answers of 60 B and an E each; the E every 2 minutes goes among them.
        local list, others, ends = bodies(), 0, {}
        for _, body in ipairs(list) do
          if body:find("^E;") then ends[#ends + 1] = others else others = others + 1 end
        end
        assert.equal(120, others)
        assert.is_true(ends[#ends] == 120 and list[#list]:find("^E;") ~= nil)
        local closes = false
        for _, at in ipairs(ends) do closes = closes or at == 60 end
        assert.is_true(closes)
        assert.equal(50, most)
      end)

      it("starts an answer asked for in a boss fight once it ends", function()
        hold({ HR_ITEM })
        tick(5)
        wow.addonMessages = {}
        wow.bossFight(true)
        ask(CY)
        tick(5)
        assert.same({}, bodies())
        wow.bossFight(false)
        tick(5)
        assert.equal(2, #bodies())
        assert.truthy(bodies()[2]:find("^E;"))
      end)

      it("sends nothing in practice mode, or while another is the loot master", function()
        hold({ HR_ITEM })
        tick(5)
        wow.addonMessages = {}
        wow.slash("/bf practice")
        ask(CY)
        tick(130)
        assert.same({}, bodies())
      end)
    end)

    it("sends an E every 2 minutes while it holds a live session", function()
      tick(130)
      assert.same({}, bodies())
      hold({ HR_ITEM })
      tick(5)
      local sid = sidOf()
      wow.addonMessages = {}
      tick(120)
      assert.equal(1, #bodies())
      assert.truthy(bodies()[1]:find("^E;%d+;;" .. sid .. ":" .. Store.Digest(RAE, sid) .. "$"))
    end)
  end)

  describe("the catch-up, on a member's copy (#316)", function()
    local B1 = "B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16805;HR;Ana Vale"
    local B2 = "B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"
    local R1 = "R;s7k2m4;1;1792001200;A;HR;;Ana Vale;aw-7f3k2m9q"
    local R2 = "R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z"
    local UNDO2 = "R;s7k2m4;2;1792001260;N;;;;"
    local E = "E;1792001305;;s7k2m4:ab3f1235"

    local function receive(body, sender, channel)
      wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, channel or "RAID", sender or RAE)
    end
    local function asks()
      local n = 0
      for _, m in ipairs(sentTo()) do
        if m[1] == "C" and m[2] == RAE then n = n + 1 end
      end
      return n
    end

    -- Cy, in Rae's raid, Rae the loot master.
    before_each(function()
      ns = wow.start()
      Session, Store = ns.Session, ns.SessionStore
      wow.state.player = CY
      wow.state.group, wow.state.groupIsRaid = GROUP, true
      wow.state.lootMethod = { "master", 1, 1 }
    end)

    it("asks at login in a group, at most once every 30 seconds", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(2)
      assert.same({ { "C", RAE } }, sentTo())
      Session.onIncomplete(RAE, "abc123")
      Session.onIncomplete(RAE, "abc124")
      tick(20)
      assert.equal(1, asks())
      tick(10)
      assert.equal(2, asks())
      tick(60)
      assert.equal(2, asks())
      -- Only the loot master's dropped message asks.
      Session.onIncomplete(ANA, "abc125")
      tick(40)
      assert.equal(2, asks())
    end)

    it("asks on joining a group, and never as the loot master or with none", function()
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(2)
      assert.equal(0, asks())
      wow.state.group = { CY, RAE }
      wow.state.lootMethod = { "master", 1, 0 }
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(2)
      assert.equal(1, asks())
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(40)
      assert.equal(1, asks())
      wow.state.lootMethod = { "group", 0, 0 }
      Session.onIncomplete(RAE, "abc123")
      tick(40)
      assert.equal(1, asks())
    end)

    it("catches up from 10.13's answer, and its sum then matches the E", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(31)
      for _, body in ipairs({ B1, B2, R1, UNDO2, E }) do receive(body) end
      tick(20)
      assert.equal("ab3f1235", Store.Digest(RAE, "s7k2m4"))
      assert.equal(1, asks())
    end)

    -- Whispers of X sent, as { body, target }.
    local function passesSent()
      local x = {}
      for _, m in ipairs(sentTo()) do
        if m[1]:find("^X;") then x[#x + 1] = m end
      end
      return x
    end

    for _, case in ipairs({
      { "held in a boss fight", function() wow.bossFight(true) end, function() wow.bossFight(false) end },
      { "refused by the game", function()
        wow.state.sendResult = _G.Enum.SendAddonMessageResult.AddonMessageThrottle
      end, function() wow.state.sendResult = nil end },
    }) do
      it("whispers a Pass again after a /reload while its call is open: one " .. case[1], function()
        wow.fire("PLAYER_ENTERING_WORLD", true, false)
        receive(B2)
        receive("L;s7k2m4;2;1792001130;SR;1;Bo Marsh,Cy Orchard")
        tick(3)
        case[2]()
        assert.is_true(Session.Pass("s7k2m4", 2))
        tick(3)
        reload(case[3])
        tick(3)
        assert.is_true(Session.View()[1].copies[1].passed)
        assert.equal(1, #passesSent())
        assert.truthy(passesSent()[1][1]:find("^X;s7k2m4;2;1792001130;%d+$"))
        assert.equal(RAE, passesSent()[1][2])
        -- Once the call has closed, nothing goes again.
        receive("R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z")
        reload()
        tick(3)
        assert.same({}, passesSent())
      end)
    end

    it("whispers no saved Pass again in practice mode, keeping it for a later /reload", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      receive(B2)
      receive("L;s7k2m4;2;1792001130;SR;1;Bo Marsh,Cy Orchard")
      assert.is_true(Session.Pass("s7k2m4", 2))
      tick(3)
      wow.slash("/bf practice")
      reload()
      tick(3)
      assert.same({}, passesSent())
      -- One waiting in a boss fight when practice mode is turned on is dropped.
      wow.slash("/bf practice")
      reload(function() wow.bossFight(true) end)
      wow.slash("/bf practice")
      wow.bossFight(false)
      tick(3)
      assert.same({}, passesSent())
      wow.slash("/bf practice")
      reload()
      tick(3)
      assert.equal(1, #passesSent())
    end)

    it("asks again after leaving and rejoining while a C waited in a boss fight", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(40)
      assert.equal(1, asks())
      wow.bossFight(true)
      Session.onIncomplete(RAE, "abc123")
      wow.disband()
      wow.bossFight(false)
      tick(2)
      wow.state.group, wow.state.groupIsRaid = GROUP, true
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(40)
      assert.equal(2, asks())
    end)

    it("asks nothing in practice mode, dropping a request that waited when it was turned on", function()
      wow.bossFight(true)
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.slash("/bf practice")
      wow.bossFight(false)
      tick(5)
      Session.onIncomplete(RAE, "abc123")
      tick(60)
      assert.equal(0, asks())
      wow.slash("/bf practice")
      Session.onIncomplete(RAE, "abc124")
      tick(2)
      assert.equal(1, asks())
    end)

    it("asks once the sending queue has room when it was full", function()
      local queue = ns.Hub.QueueSession
      ns.Hub.QueueSession = function() return false, "the sending queue is full" end
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(12)
      assert.equal(0, asks())
      ns.Hub.QueueSession = queue
      tick(6)
      assert.equal(1, asks())
    end)

    it("never sends two C less than 30 seconds apart, even when the game refused the first", function()
      local times = {}
      wow.state.sendResult = _G.Enum.SendAddonMessageResult.AddonMessageThrottle
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      for second = 1, 120 do
        tick()
        if second == 31 then Session.onIncomplete(RAE, "abc123") end
        if second == 35 then wow.state.sendResult = nil end
        if #sentTo() > #times then times[#times + 1] = second end
      end
      assert.equal(2, #times)
      assert.is_true(times[2] - times[1] >= 30)
    end)

    it("asks after the 10-second second look when an E's digest still differs", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(31)
      for _, body in ipairs({ B1, B2, R1, R2, E }) do receive(body) end -- the undo was lost
      tick(9)
      assert.equal(1, asks())
      tick(2)
      assert.equal(2, asks())
    end)

    it("asks after the second look when an E names a council it doesn't hold, not once the U arrives (#225)",
      function()
        local U = "U;1792000900;Rae Quill=1792000900,Ana Vale=1792000900"
        wow.fire("PLAYER_ENTERING_WORLD", true, false)
        tick(31)
        for _, body in ipairs({ B1, B2, R1, UNDO2, "E;1792001305;1792000900;s7k2m4:ab3f1235" }) do
          receive(body)
        end
        tick(11)
        assert.equal(2, asks())
        receive(U)
        tick(40)
        assert.equal(2, asks())
      end)

    it("doesn't ask when what differed arrives within the second look", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(31)
      for _, body in ipairs({ B1, B2, R1, E }) do receive(body) end
      tick(3)
      receive(UNDO2)
      tick(30)
      assert.equal(1, asks())
    end)

    it("asks once the messages stop when a session lacks a copy", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(31)
      receive(B2)
      tick(5)
      receive(R2)
      tick(9)
      assert.equal(1, asks())
      tick(2)
      assert.equal(2, asks())
    end)

    it("ends the sessions an E doesn't list opened at or before it, and ignores their late B", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      receive(B1)
      receive("B;q2w8e5;1/1;1792001400;SA0001;1792001400;Lucifron;16805;HR;Ana Vale")
      receive(E)
      assert.is_false(Store.Ended(RAE, "s7k2m4"))
      assert.is_false(Store.Ended(RAE, "q2w8e5")) -- opened after the E
      receive("E;1792001500;;q2w8e5:" .. Store.Digest(RAE, "q2w8e5"))
      assert.is_true(Store.Ended(RAE, "s7k2m4"))
      -- A delayed B of a session opened before that E, which it doesn't list, is ignored.
      receive("B;p9x3c1;1/1;1792001000;SA0001;1792001000;Lucifron;16805;HR;Ana Vale")
      assert.is_true(Store.Ended(RAE, "p9x3c1"))
      assert.is_nil(Store.Get(RAE, "p9x3c1").items[1])
      -- An older E changes nothing.
      receive("E;1792001450;;s7k2m4:ab3f1235,q2w8e5:00000000")
      assert.is_false(Store.Ended(RAE, "q2w8e5"))
    end)

    it("keeps its sessions and Passes through a /reload, and ends a previous loot master's", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      receive(B2)
      receive("L;s7k2m4;2;1792001130;SR;1;Bo Marsh,Cy Orchard")
      assert.is_true(Session.Pass("s7k2m4", 2))
      tick(3)
      reload()
      assert.same({ true, "already" }, { Session.Pass("s7k2m4", 2) })
      assert.is_true(Session.View()[1].copies[1].passed)
      assert.is_false(Store.Ended(RAE, "s7k2m4"))
      reload(function() wow.state.lootMethod = { "master", 2, 2 } end)
      assert.is_true(Store.Ended(RAE, "s7k2m4"))
      assert.equal("SR", Session.View()[1].copies[1].listing.answer)
      -- Logged in out of a group, it starts with none.
      reload(function() wow.state.group, wow.state.groupIsRaid = nil, false end)
      assert.same({}, Session.View())
    end)
  end)

  describe("on a member's copy", function()
    local SID = "s7k2m4"
    local B2 = "B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"
    local L2 = "L;s7k2m4;2;1792001130;SR;1;Bo Marsh,Zoé Brûlé"

    local function receive(body, sender, channel)
      wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, channel or "RAID", sender or RAE)
    end

    before_each(function()
      ns = wow.start()
      Session, Store = ns.Session, ns.SessionStore
      wow.state.player = ZOE
      wow.state.group, wow.state.groupIsRaid = GROUP, true
      wow.state.lootMethod = { "master", 1, 1 }
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.addonMessages = {} -- the catch-up asked for at login (#316's tests)
    end)

    it("keeps the loot master's session and shows it, with Pass offered on an open call it is in", function()
      receive(B2)
      local view = Session.View()
      assert.same({ RAE, SID, 1792001100, false }, { view[1].owner, view[1].sid, view[1].at, view[1].ended })
      assert.same({ 2, "SR", false }, { view[1].copies[1].copy, view[1].copies[1].listing.answer,
        view[1].copies[1].canPass })
      receive(L2)
      assert.is_true(Session.View()[1].copies[1].canPass)
      receive("R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z")
      local copy = Session.View()[1].copies[1]
      assert.same({ "R", "Bo Marsh", false }, { copy.stage.kind, copy.stage.winner, copy.canPass })
    end)

    it("whispers a Pass to the loot master for the open call, once", function()
      receive(B2)
      receive(L2)
      assert.same({ true }, { Session.Pass(SID, 2) })
      assert.same({ true, "already" }, { Session.Pass(SID, 2) })
      tick(3)
      local x = wow.addonMessages[#wow.addonMessages]
      assert.same({ "WHISPER", RAE }, { x.channel, x.target })
      assert.truthy(x.text:find("^X;s7k2m4;2;1792001130;%d+$"))
      assert.is_true(Session.View()[1].copies[1].passed)
    end)

    it("refuses a Pass with no open call or on a call that doesn't name the player", function()
      assert.same({ nil, "no call" }, { Session.Pass(SID, 2) })
      receive(B2)
      receive("L;s7k2m4;2;1792001130;HR;1;Bo Marsh,Ana Vale")
      assert.same({ nil, "not in it" }, { Session.Pass(SID, 2) })
      wow.state.lootMethod = { "group", 0, 0 }
      assert.same({ nil, "no loot master" }, { Session.Pass(SID, 2) })
      tick(3)
      assert.same({}, bodies())
    end)

    it("ends the previous loot master's sessions when the game names another, keeping them shown", function()
      receive(B2)
      receive(L2)
      wow.state.lootMethod = { "master", 2, 3 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      local view = Session.View()[1]
      assert.same({ true, "SR" }, { view.ended, view.copies[1].listing.answer })
      assert.same({ false }, { view.copies[1].canPass })
      assert.same({ nil, "no call" }, { Session.Pass(SID, 2) })
      -- Even as loot master again, their old session takes nothing more.
      wow.state.lootMethod = { "master", 1, 1 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      receive("R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z")
      assert.equal("L", Session.View()[1].copies[1].stage.kind)
      assert.is_true(logged("refused Rae Quill's R message: session s7k2m4 has ended."))
    end)

    it("forgets every session on leaving the group", function()
      receive(B2)
      wow.disband()
      assert.same({}, Session.View())
    end)

    it("tells Session.OnChange when what it holds changes, and not when nothing did", function()
      local changes = 0
      Session.OnChange(function() changes = changes + 1 end)
      receive(B2)
      assert.equal(1, changes)
      receive(B2) -- a repeat changes nothing
      assert.equal(1, changes)
      receive(L2)
      assert.equal(2, changes)
      assert.is_true(Session.Pass(SID, 2))
      assert.equal(3, changes)
      wow.state.lootMethod = { "master", 2, 3 } -- the previous loot master's sessions end
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.is_true(changes > 3)
      local ended = changes
      wow.disband()
      assert.is_true(changes > ended)
    end)
  end)
end)
