local wow = require("spec.support.wow")

-- The loot council (#342; ADDON-SPEC 10.7 to 10.10): Rae Quill, an officer, is the loot master; Ana,
-- Bo, Zoé and Cy are in the raid with the add-on, and Dee has none.
describe("Council", function()
  local ns, Council, Store
  local RAID_ID = "raid00001"
  local RAE, ANA, BO, ZOE = "Rae Quill", "Ana Vale", "Bo Marsh", "Zoé Brûlé"
  local CY, DEE = "Cy Orchard", "Dee Holt"
  local GROUP = { RAE, ANA, BO, ZOE, CY, DEE }
  local HR_ITEM, SR_ITEM, OPEN_ITEM, RING = 16805, 16800, 16801, 17063
  local WORN_1, WORN_2 = "item:18821::::::::60:::::", "item:19140::::::::60:::::"

  local function link(item)
    return "|cffa335ee|Hitem:" .. item .. "::::::::60:::::|h[Item " .. item .. "]|h|r"
  end
  local function holder(char, kind)
    return { user = char:lower():gsub("[^%w]", ""), char = char, kind = kind, trial = false }
  end
  local function member(char, class)
    return { user = char:lower():gsub("[^%w]", ""), char = char, role = "dps", class = class }
  end
  local function tree()
    return {
      formatVersion = 1, raid = RAID_ID, code = "SA0001", env = "staging", name = "Molten Core",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.1.0", url = "https://example.invalid/addon" },
      bosses = { { id = "lb_lucifron", name = "Lucifron", trash = false,
        items = { HR_ITEM, SR_ITEM, OPEN_ITEM, RING } } },
      reserves = { [HR_ITEM] = { holder(ANA, "HR") }, [RING] = { holder(BO, "SR"), holder(ZOE, "SR") } },
      awards = {}, officers = { RAE },
      roster = { member(RAE, "priest"), member(ANA, "mage"), member(BO, "warrior"), member(ZOE),
        member(CY, "rogue"), member(DEE, "druid") },
    }
  end

  local function tick(seconds)
    for _ = 1, seconds or 1 do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
  end
  local function bodies()
    local list = {}
    for _, m in ipairs(wow.addonMessages) do
      if m.prefix == "BFSESS1" then list[#list + 1] = m.text end
    end
    return list
  end
  -- The bodies of one kind sent, oldest first.
  local function of(kind)
    local list = {}
    for _, body in ipairs(bodies()) do
      if body:sub(1, 2) == kind .. ";" then list[#list + 1] = body end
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
  local function receive(body, sender, channel)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, channel or "RAID", sender or RAE)
  end

  -- A copy of the add-on for player, with saved data (a fresh install when nil), in the raid group
  -- with Rae as loot master, at the given time.
  local function copyFor(player, saved, at)
    ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
    Council, Store = ns.Council, ns.SessionStore
    wow.state.player, wow.state.time = player, at or wow.state.time
    wow.state.group, wow.state.groupIsRaid = GROUP, true
    wow.state.lootMethod = { "master", player == RAE and 0 or 1, 1 }
    wow.state.items[RING] = { name = "Ring", equip = "INVTYPE_FINGER" }
    wow.state.items[SR_ITEM] = { name = "Helm", equip = "INVTYPE_HEAD" }
    wow.fire("PLAYER_ENTERING_WORLD", saved == nil, saved ~= nil)
    wow.addonMessages = {}
  end

  local function asLootMaster()
    copyFor(RAE)
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(), "0.1.0")), "pasted")
    assert.is_true(ns.Selection.ChooseRaid(RAID_ID, true))
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    wow.addonMessages = {}
  end

  local slots = 0
  local function hold(items, corpse)
    local ids = {}
    for i, item in ipairs(items) do
      ids[i] = assert(ns.Drops.Record({ item = item, link = link(item), corpse = corpse or "c1", index = i,
        boss = "lb_lucifron" }))
      assert(ns.Drops.Take(ids[i]))
    end
    for _, item in ipairs(items) do
      slots = slots + 1
      wow.state.bags[0][slots] = { id = item, link = link(item), guid = "g" .. slots }
    end
    wow.fire("BAG_UPDATE", 0)
    tick()
    return unpack(ids)
  end
  local function sidOf() return of("B")[#of("B")]:match("^B;(%w+);") end

  -- A /reload of this copy: its saved data, group and clock kept.
  local function reload()
    local saved, state = BureaucracyForeverDB, wow.state
    ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
    Council, Store = ns.Council, ns.SessionStore
    for _, field in ipairs({ "bags", "player", "group", "groupIsRaid", "lootMethod", "time", "items",
      "worn", "sendResult" }) do
      wow.state[field] = state[field]
    end
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
  end

  -- Rae holds the ring and has put it to a council of Rae and Bo: the ring's sid and call.
  local function requested()
    assert.is_true(Council.Set({ BO }))
    hold({ RING }, "ring")
    tick(5)
    local sid = sidOf()
    assert.is_true(Council.Request(sid, 1))
    tick(6)
    local call = Store.OpenCall(RAE, sid, 1)
    assert.equal("LC", call.mode)
    return sid, call.rev
  end
  local function want(sid, call, from, worn)
    receive(("W;%s;1;%d;%d;%s"):format(sid, call, wow.state.time, worn or ""), from, "WHISPER")
  end
  local function pass(sid, call, from)
    receive(("X;%s;1;%d;%d"):format(sid, call, wow.state.time + 1), from, "WHISPER")
  end

  before_each(function() slots = 0 end)

  describe("choosing the council", function()
    before_each(asLootMaster)

    it("offers last raid's council ticked, those still in the group, the loot master first", function()
      assert.same({ RAE }, Council.Remembered())
      assert.is_true(Council.Set({ BO, ZOE }))
      wow.state.group = { RAE, ANA, ZOE }
      assert.same({ RAE, ZOE }, Council.Remembered())
      assert.same({ RAE, BO, ZOE }, BureaucracyForeverDB.lastCouncil)
    end)

    it("always keeps the loot master on it, first, and sends it as a U applied to its own store", function()
      assert.is_true(Council.Set({ BO, RAE, BO }))
      assert.same({}, Council.Members()) -- not yet left
      tick(6)
      local u = of("U")
      assert.equal(1, #u)
      local rev = tonumber(u[1]:match("^U;(%d+);"))
      assert.equal(("U;%d;Rae Quill=%d,Bo Marsh=%d"):format(rev, rev, rev), u[1])
      assert.same({ RAE, BO }, Council.Members())
      assert.equal(rev, Store.Council(RAE).rev)
      -- Taking the loot master off leaves them on.
      assert.is_true(Council.Set({}))
      tick(6)
      assert.same({ RAE }, Council.Members())
    end)

    it("keeps a member's since through a change, and gives one added the new U's rev", function()
      assert.is_true(Council.Set({ BO }))
      tick(6)
      local first = Store.Council(RAE).rev
      tick(5)
      assert.is_true(Council.Set({ BO, ZOE }))
      tick(6)
      local second = Store.Council(RAE).rev
      assert.is_true(second > first)
      assert.same({ { name = RAE, since = first }, { name = BO, since = first },
        { name = ZOE, since = second } }, Store.Council(RAE).members)
      assert.equal(("U;%d;Rae Quill=%d,Bo Marsh=%d,Zoé Brûlé=%d"):format(second, first, first, second),
        of("U")[2])
    end)

    it("sends a council change again after a /reload lost it from the queue", function()
      assert.is_true(Council.Set({ BO }))
      tick(6)
      wow.bossFight(true)
      assert.is_true(Council.Set({ CY }))
      reload()
      wow.bossFight(false)
      tick(10)
      assert.same({ RAE, CY }, Council.Members())
      -- Once it has left, a later /reload sends nothing again.
      reload()
      tick(10)
      assert.same({}, of("U"))
      assert.same({ RAE, CY }, Council.Members())
    end)

    it("refuses someone not in the group, and refuses outright when not the loot master", function()
      assert.same({ nil, "not in the group: Eve Stone" }, { Council.Set({ BO, "Eve Stone" }) })
      wow.state.lootMethod = { "master", 1, 2 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.same({ nil, "not the loot master" }, { Council.Set({ BO }) })
      tick(6)
      assert.same({}, of("U"))
    end)

    it("reaches a member's copy, which shows the loot master's council", function()
      assert.is_true(Council.Set({ BO, ZOE }))
      tick(6)
      local u = of("U")[1]
      copyFor(ZOE, nil, wow.state.time)
      receive(u)
      assert.same({ RAE, BO, ZOE }, Council.Members())
      receive(u, CY) -- only from the loot master
      assert.is_true(logged("refused Cy Orchard's U message: they aren't the loot master."))
    end)
  end)

  describe("sending a copy to the council", function()
    before_each(asLootMaster)

    it("sends an LC call for the copy, applied to its own store as it leaves", function()
      assert.is_true(Council.Set({ BO }))
      hold({ RING })
      tick(5)
      local sid = sidOf()
      assert.is_true(Council.Request(sid, 1))
      assert.is_nil(Store.OpenCall(RAE, sid, 1)) -- not yet left
      tick(6)
      local l = of("L")[1]
      assert.truthy(l:find("^L;" .. sid .. ";1;%d+;LC;1;$"))
      local call = Store.OpenCall(RAE, sid, 1)
      assert.same({ "LC", tonumber(l:match("^L;%w+;1;(%d+);")) }, { call.mode, call.rev })
      -- Ending it with no award is a result of none.
      assert.is_true(Council.EndRequest(sid, 1))
      tick(6)
      assert.truthy(of("R")[1]:find("^R;" .. sid .. ";1;%d+;N;;;;$"))
      assert.is_nil(Store.OpenCall(RAE, sid, 1))
    end)

    it("names the session copy a held drop is listed as, and if it is with the council (#233)", function()
      assert.is_true(Council.Set({ BO }))
      local ring = hold({ RING })
      tick(5)
      local sid = sidOf()
      assert.same({ sid, 1, false }, { Council.CopyOf(ring) })
      assert.is_true(Council.Request(sid, 1))
      assert.same({ sid, 1, true }, { Council.CopyOf(ring) }) -- asked, though not yet left
      assert.is_true(Council.EndRequest(sid, 1))
      assert.same({ sid, 1, false }, { Council.CopyOf(ring) })
      assert.is_nil(Council.CopyOf("unknown"))
    end)

    it("refuses with no council, an unknown copy, or an open roll-off", function()
      local hr, ring = hold({ HR_ITEM, RING })
      tick(5)
      local sid = sidOf()
      assert.same({ nil, "no council" }, { Council.Request(sid, 2) })
      assert.is_true(Council.Set({ BO }))
      assert.same({ nil, "not listed" }, { Council.Request(sid, 9) })
      assert.truthy(click(ns.Rolls.StartCopy, ring))
      assert.same({ nil, "rolling" }, { Council.Request(sid, 2) })
      assert(click(ns.Owed.Award, hr, { char = ANA, user = "anavale", method = "HR" }))
      assert.same({ nil, "awarded" }, { Council.Request(sid, 1) })
    end)

    it("closes the request when the copy is awarded", function()
      local sid = requested()
      local ring = ns.Drops.List()[1].id
      assert(click(ns.Owed.Award, ring, { char = BO, user = "bomarsh", method = "LOOT_COUNCIL" }))
      tick(6)
      assert.truthy(of("R")[1]:find("^R;" .. sid .. ";1;%d+;A;LOOT_COUNCIL;;Bo Marsh;"))
      assert.is_nil(Store.OpenCall(RAE, sid, 1))
      -- An undo doesn't open it again.
      assert(click(ns.Owed.Undo, ring))
      tick(6)
      assert.equal(1, #of("L"))
    end)
  end)

  describe("Want it and Pass, on the loot master's copy", function()
    before_each(asLootMaster)

    it("relays a Want it with what the council sees: class, worn, wins this raid and reserve", function()
      -- Ana won the HR item this raid; an award later undone doesn't count.
      local hr, open = hold({ HR_ITEM, OPEN_ITEM })
      assert(click(ns.Owed.Award, hr, { char = ANA, user = "anavale", method = "HR" }))
      assert(click(ns.Owed.Award, open, { char = ANA, user = "anavale", method = "OPEN_ROLL", roll = 50 }))
      assert(click(ns.Owed.Undo, open))
      tick(20)
      wow.addonMessages = {}
      local sid, call = requested()
      -- A ring: both finger slots.
      want(sid, call, BO, WORN_1 .. "," .. WORN_2)
      want(sid, call, ANA, "")
      tick(5)
      local a = of("A")
      assert.equal(2, #a)
      local bo = a[1]:match("^A;" .. sid .. ";1;" .. call .. ";%d+;Bo Marsh;W;warrior;SR;(.*)$")
      assert.equal(WORN_1 .. "," .. WORN_2 .. ";", bo)
      assert.truthy(a[2]:find("^A;" .. sid .. ";1;" .. call .. ";%d+;Ana Vale;W;mage;;;" .. HR_ITEM .. "$"))
      assert.same({
        { name = ANA, answer = "W", class = "mage", worn = {}, won = { HR_ITEM } },
        { name = BO, answer = "W", class = "warrior", reserve = "SR", worn = { WORN_1, WORN_2 }, won = {} },
      }, Council.Seen(sid, 1))
    end)

    it("relays a Want it that arrives while another message is leaving, once, after it (#350)", function()
      local sid, call = requested()
      local calls = 0
      -- The Want it is applied from inside the first message's sent callback, so its relay is queued
      -- while that message is going out.
      assert.is_true(ns.Session.Send("C", {}, { to = BO, sent = function()
        calls = calls + 1
        want(sid, call, BO, "")
      end }))
      tick(10)
      assert.equal(1, calls)
      -- The one C went out first, the one A relay after it.
      local kinds = {}
      for _, body in ipairs(bodies()) do
        if body == "C" or body:sub(1, 2) == "A;" then kinds[#kinds + 1] = body:sub(1, 1) end
      end
      assert.same({ "C", "A" }, kinds)
    end)

    it("counts an answer only for the sender the game names", function()
      local sid, call = requested()
      -- Cy's Want it is Cy's, whatever it says; one from outside the group, or not whispered, is refused.
      want(sid, call, CY, "")
      want(sid, call, "Eve Stone", "")
      receive(("W;%s;1;%d;%d;"):format(sid, call, wow.state.time), BO, "RAID")
      tick(5)
      assert.same({ CY }, { Council.Seen(sid, 1)[1].name })
      assert.equal(1, #Council.Seen(sid, 1))
      assert.is_true(logged("refused Bo Marsh's W message: it wasn't whispered."))
      -- A Pass from Bo leaves Cy wanting it.
      pass(sid, call, BO)
      tick(5)
      assert.equal(1, #of("A"))
    end)

    it("relays a Pass after a Want it as no longer, and a Want it again after it", function()
      local sid, call = requested()
      want(sid, call, BO, WORN_1)
      tick(6)
      pass(sid, call, BO)
      tick(6)
      local a = of("A")
      assert.equal(2, #a)
      assert.truthy(a[2]:find("^A;" .. sid .. ";1;" .. call .. ";%d+;Bo Marsh;%-;warrior;SR;;$"))
      assert.same({}, Council.Seen(sid, 1))
      tick(1)
      want(sid, call, BO, WORN_2)
      tick(6)
      assert.same({ WORN_2 }, Council.Seen(sid, 1)[1].worn)
    end)

    it("relays one Want it and a Pass queued together in order, ending with no longer", function()
      local sid, call = requested()
      want(sid, call, BO, "")
      pass(sid, call, BO)
      tick(5)
      assert.equal(2, #of("A"))
      assert.same({}, Council.Seen(sid, 1))
    end)

    it("relays a Want it the full queue refused once it can, looking again by itself", function()
      local sid, call = requested()
      local queue = ns.Hub.QueueSession
      ns.Hub.QueueSession = function() return false, "the sending queue is full" end
      want(sid, call, CY, "")
      tick(2)
      ns.Hub.QueueSession = queue
      assert.same({}, Council.Seen(sid, 1))
      tick(10)
      assert.same({ CY }, { Council.Seen(sid, 1)[1].name })
    end)

    it("relays a newer Want it wearing other items, even after a refused Pass relay", function()
      local sid, call = requested()
      want(sid, call, BO, WORN_1)
      tick(6)
      local queue = ns.Hub.QueueSession
      ns.Hub.QueueSession = function() return false, "the sending queue is full" end
      pass(sid, call, BO)
      tick(2)
      want(sid, call, BO, WORN_2)
      ns.Hub.QueueSession = queue
      tick(10)
      assert.same({ WORN_2 }, Council.Seen(sid, 1)[1].worn)
    end)

    it("lists someone added by hand like one who answered, and takes them off", function()
      local sid, call = requested()
      want(sid, call, BO, "")
      assert.is_true(Council.Add(sid, 1, DEE))
      assert.same({ true, "already" }, { Council.Add(sid, 1, BO) })
      assert.same({ nil, "not in the group" }, { Council.Add(sid, 1, "Eve Stone") })
      tick(5)
      assert.truthy(of("A")[2]:find("^A;" .. sid .. ";1;" .. call .. ";%d+;Dee Holt;H;druid;;;$"))
      assert.same({ { name = BO, answer = "W", class = "warrior", reserve = "SR", worn = {}, won = {} },
        { name = DEE, answer = "H", class = "druid", worn = {}, won = {} } }, Council.Seen(sid, 1))
      assert.is_true(Council.Remove(sid, 1, DEE))
      assert.same({ nil, "not listed" }, { Council.Remove(sid, 1, CY) })
      tick(6)
      assert.same({ BO }, { Council.Seen(sid, 1)[1].name, Council.Seen(sid, 1)[2] })
    end)

    it("applies its own player's Want it, relayed with what they wear, and never sends it as W", function()
      wow.state.worn = { [11] = link(18821), [12] = link(19140) }
      local sid = requested()
      assert.is_true(Council.Want(sid, 1))
      assert.same({ true, "already" }, { Council.Want(sid, 1) })
      tick(6)
      assert.same({}, of("W"))
      assert.equal(1, #of("A"))
      assert.same({ WORN_1, WORN_2 }, Council.Seen(sid, 1)[1].worn)
      -- Its own Pass after it is the newer answer.
      assert.is_true(ns.Session.Pass(sid, 1))
      tick(6)
      assert.same({}, Council.Seen(sid, 1))
    end)

    it("keeps the council, answers and relays through a /reload, and relays what the queue lost", function()
      local sid, call = requested()
      want(sid, call, BO, WORN_1)
      tick(6)
      wow.bossFight(true)
      want(sid, call, CY, "")
      tick(6)
      reload()
      wow.bossFight(false)
      assert.same({ RAE, BO }, Council.Members())
      assert.same({ call, "LC" }, { Store.OpenCall(RAE, sid, 1).rev, Store.OpenCall(RAE, sid, 1).mode })
      local answers = Store.Answers(RAE, sid, 1, call)
      assert.same({ "W", "W" }, { answers[BO].kind, answers[CY].kind })
      wow.addonMessages = {}
      tick(5)
      -- Cy's relay never left before the /reload: it goes now, and Bo's isn't sent again.
      local a = of("A")
      assert.equal(1, #a)
      assert.truthy(a[1]:find(";Cy Orchard;W;rogue;", 1, true))
      assert.same({ BO, CY }, { Council.Seen(sid, 1)[1].name, Council.Seen(sid, 1)[2].name })
    end)
  end)

  -- Votes and the tally (#253): Ana and Zoé are on the council with Rae; Bo and Cy want the ring.
  describe("votes, on the loot master's copy", function()
    local sid, call
    local function sinceOf(name)
      for _, each in ipairs(Store.Council(RAE).members) do
        if each.name == name then return each.since end
      end
    end
    -- A vote whispered to Rae by from, for person (nil withdraws), at the given at and council.
    local function vote(from, person, at, council, forCall)
      receive(("V;%s;1;%d;%d;%d;%s"):format(sid, forCall or call, council or sinceOf(from) or 1792000000,
        at or wow.state.time, person or ""), from, "WHISPER")
    end
    local function lastT() local t = of("T"); return t[#t] end
    local function votesOf(t) return t:match(";([^;]*)$") end
    local function shown() return Council.Votes(sid, 1).votes end

    before_each(function()
      asLootMaster()
      assert.is_true(Council.Set({ ANA, ZOE }))
      hold({ RING }, "ring")
      tick(5)
      sid = sidOf()
      assert.is_true(Council.Request(sid, 1))
      tick(6)
      call = Store.OpenCall(RAE, sid, 1).rev
      want(sid, call, BO, "")
      want(sid, call, CY, "")
      tick(6)
    end)

    it("sends a tally when the request opens, and counts a vote only from a council member", function()
      -- The request's first tally: no votes yet.
      local council = Store.Council(RAE).rev
      assert.truthy(of("T")[1]:find("^T;" .. sid .. ";1;" .. call .. ";%d+;" .. council .. ";"))
      assert.equal("", votesOf(lastT()))
      local before = #of("T")
      vote(CY, BO)                       -- not on the council
      vote("Eve Stone", BO, nil, Store.Council(RAE).rev) -- not in the group
      vote(ANA, BO, nil, nil, call - 1)  -- an older call
      vote(ANA, DEE)                     -- Dee hasn't asked
      receive(("V;%s;1;%d;%d;%d;Bo Marsh"):format(sid, call, sinceOf(ANA), wow.state.time), ANA, "RAID")
      tick(5)
      assert.equal(before, #of("T"))
      assert.is_true(logged("refused Cy Orchard's V message: they aren't on the council."))
      assert.is_true(logged("ignored a message from Eve Stone, who isn't in the group."))
      assert.is_true(logged("refused Ana Vale's V message: call " .. (call - 1)
        .. " isn't an open council request."))
      assert.is_true(logged("refused Ana Vale's V message: Dee Holt doesn't want it."))
      assert.same({}, shown())
      -- A vote counts for the sender the game names: Zoé's is Zoé's, whoever it was meant from.
      vote(ZOE, BO, nil, sinceOf(ANA))
      tick(5)
      assert.equal("Zoé Brûlé=Bo Marsh", votesOf(lastT()))
      assert.same({ { voter = ZOE, person = BO } }, shown())
      assert.same({ [BO] = 1 }, Council.Votes(sid, 1).counts)
    end)

    it("refuses a vote for someone whose Want it became no longer, and stops counting theirs", function()
      vote(ANA, BO)
      vote(ZOE, CY)
      tick(5)
      assert.equal("Ana Vale=Bo Marsh,Zoé Brûlé=Cy Orchard", votesOf(lastT()))
      pass(sid, call, BO)
      tick(6)
      assert.equal("Zoé Brûlé=Cy Orchard", votesOf(lastT()))
      vote(ZOE, BO, wow.state.time + 5)
      tick(5)
      assert.is_true(logged("refused Zoé Brûlé's V message: Bo Marsh doesn't want it."))
      -- Ana may vote again; Bo wanting it again brings no old vote back.
      tick(1)
      want(sid, call, BO, "")
      tick(6)
      assert.equal("Zoé Brûlé=Cy Orchard", votesOf(lastT()))
      vote(ANA, CY)
      tick(5)
      assert.same({ [CY] = 2 }, Council.Votes(sid, 1).counts)
      -- Taken off by the loot master: the same.
      assert.is_true(Council.Remove(sid, 1, CY))
      tick(6)
      assert.equal("", votesOf(lastT()))
    end)

    it("lets its own player vote again for someone listed again, as a new vote", function()
      assert.is_true(Council.Vote(sid, 1, BO))
      tick(6)
      assert.equal("Rae Quill=Bo Marsh", votesOf(lastT()))
      pass(sid, call, BO)
      tick(6)
      assert.equal("", votesOf(lastT()))
      assert.is_nil(Council.Votes(sid, 1).mine)
      tick(1)
      want(sid, call, BO, "")
      tick(6)
      assert.equal("", votesOf(lastT()))
      assert.same({ true }, { Council.Vote(sid, 1, BO) })
      tick(6)
      assert.equal("Rae Quill=Bo Marsh", votesOf(lastT()))
    end)

    it("sends a tally again after a /reload when the game never took it", function()
      local before = #of("T")
      vote(ANA, BO)
      wow.state.sendResult = 3 -- AddonMessageThrottle: built, applied here, never sent
      tick(5)
      assert.same({ { voter = ANA, person = BO } }, Store.Tally(RAE, sid, 1, call).votes)
      assert.equal(before, #of("T"))
      wow.state.sendResult = nil
      reload()
      tick(6)
      assert.equal(1, #of("T"))
      assert.equal("Ana Vale=Bo Marsh", votesOf(lastT()))
      -- Once it has left, a later /reload sends none.
      reload()
      tick(6)
      assert.same({}, of("T"))
    end)

    it("takes a changed or withdrawn vote by its at, until the award", function()
      local at = wow.state.time
      vote(ANA, BO, at)
      tick(5)
      vote(ANA, CY, at + 1)
      tick(5)
      assert.equal("Ana Vale=Cy Orchard", votesOf(lastT()))
      local count = #of("T")
      -- A lower or equal at changes nothing.
      vote(ANA, BO, at + 1)
      vote(ANA, BO, at)
      tick(5)
      assert.equal(count, #of("T"))
      vote(ANA, nil, at + 2)
      tick(5)
      assert.equal("", votesOf(lastT()))
      assert.same({}, shown())
      vote(ANA, BO, at + 3)
      tick(5)
      assert.same({ { voter = ANA, person = BO } }, shown())
    end)

    it("counts the answers: passed, waiting and those waiting without the add-on", function()
      receive("P;0;0.0.0-dev", ANA)
      pass(sid, call, DEE)
      assert.is_true(Council.Add(sid, 1, DEE))
      tick(6)
      -- Of six: Dee passed then was added by hand, Bo and Cy want it; Rae, Ana and Zoé are waited on,
      -- and only Zoé's add-on hasn't been heard.
      assert.truthy(lastT():find(";1;3;1;$"))
      pass(sid, call, ANA)
      tick(6)
      assert.truthy(lastT():find(";2;2;1;$"))
      assert.same({ 2, 2, 1 }, { Council.Votes(sid, 1).passed, Council.Votes(sid, 1).waiting,
        Council.Votes(sid, 1).noaddon })
    end)

    it("keeps only the newest tally waiting through a boss fight", function()
      local count = #of("T")
      wow.bossFight(true)
      vote(ANA, BO)
      tick(2)
      vote(ZOE, CY)
      tick(2)
      vote(ANA, CY, wow.state.time + 1)
      tick(2)
      wow.bossFight(false)
      tick(6)
      assert.equal(count + 1, #of("T"))
      assert.equal("Ana Vale=Cy Orchard,Zoé Brûlé=Cy Orchard", votesOf(lastT()))
    end)

    it("drops a member's votes once a U takes them off, and never brings them back (10.10)", function()
      local first = Store.Council(RAE).rev
      vote(ANA, BO)
      vote(ZOE, CY)
      tick(5)
      wow.addonMessages = {}
      assert.is_true(Council.Set({ ZOE }))
      tick(6)
      -- A fresh tally straight after the U, under it.
      local second = Store.Council(RAE).rev
      local sent = bodies()
      assert.equal("U", sent[1]:sub(1, 1))
      assert.truthy(sent[2]:find("^T;" .. sid .. ";1;" .. call .. ";%d+;" .. second .. ";"))
      assert.equal("Zoé Brûlé=Cy Orchard", votesOf(sent[2]))
      -- Put back on: a late vote from before, and one under the first council, count for nothing.
      assert.is_true(Council.Set({ ZOE, ANA }))
      tick(6)
      assert.equal(Store.Council(RAE).rev, sinceOf(ANA))
      vote(ANA, CY, nil, first)
      tick(5)
      assert.is_true(logged("refused Ana Vale's V message: council " .. first
        .. " is from before they were last added."))
      assert.equal("Zoé Brûlé=Cy Orchard", votesOf(lastT()))
      vote(ANA, CY)
      tick(5)
      -- In the council's order.
      assert.equal("Zoé Brûlé=Cy Orchard,Ana Vale=Cy Orchard", votesOf(lastT()))
    end)

    it("stops counting a member who leaves the group until they vote again on rejoining", function()
      vote(ANA, BO)
      vote(ZOE, CY)
      tick(5)
      wow.state.group = { RAE, ANA, BO, CY, DEE }
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(5)
      assert.equal("Ana Vale=Bo Marsh", votesOf(lastT()))
      wow.state.group = GROUP
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(5)
      assert.equal("Ana Vale=Bo Marsh", votesOf(lastT()))
      vote(ZOE, CY, wow.state.time + 1)
      tick(5)
      assert.equal("Ana Vale=Bo Marsh,Zoé Brûlé=Cy Orchard", votesOf(lastT()))
    end)

    it("applies its own vote, sends no V, and keeps the votes through a /reload", function()
      assert.same({ nil, "doesn't want it" }, { Council.Vote(sid, 1, DEE) })
      assert.is_true(Council.Vote(sid, 1, BO))
      assert.same({ true, "already" }, { Council.Vote(sid, 1, BO) })
      vote(ANA, CY)
      tick(6)
      assert.same({}, of("V"))
      assert.equal("Rae Quill=Bo Marsh,Ana Vale=Cy Orchard", votesOf(lastT()))
      assert.equal(BO, Council.Votes(sid, 1).mine)
      local before = Council.Votes(sid, 1)
      -- A vote the queue held through a /reload: the tally goes again with it.
      wow.bossFight(true)
      vote(ZOE, CY)
      tick(2)
      reload()
      wow.bossFight(false)
      wow.addonMessages = {}
      tick(6)
      assert.equal(1, #of("T"))
      assert.equal("Rae Quill=Bo Marsh,Ana Vale=Cy Orchard,Zoé Brûlé=Cy Orchard", votesOf(lastT()))
      assert.same(before.votes, { unpack(Council.Votes(sid, 1).votes, 1, 2) })
      assert.equal(BO, Council.Votes(sid, 1).mine)
      -- And the change it held from before: a lower at still changes nothing.
      vote(ANA, BO, wow.state.time - 30)
      tick(5)
      assert.equal(1, #of("T"))
    end)

    it("awards as loot council with no roll, ends the request and drops the votes", function()
      vote(ANA, BO)
      vote(ZOE, BO)
      assert.is_true(Council.Vote(sid, 1, CY))
      tick(6)
      local ring = ns.Drops.List()[1].id
      wow.sent = {}
      local op = assert(click(ns.Owed.Award, ring, { char = BO, user = "bomarsh", method = "LOOT_COUNCIL" }))
      tick(6)
      assert.truthy(wow.sent[1].text:find("-> Bo Marsh (loot council)", 1, true))
      local record = ns.Records.Get(op.id)
      assert.same({ "LOOT_COUNCIL", nil }, { record.method, record.roll })
      assert.truthy(of("R")[1]:find("^R;" .. sid .. ";1;%d+;A;LOOT_COUNCIL;;Bo Marsh;"))
      assert.is_nil(Council.Votes(sid, 1))
      assert.same({}, BureaucracyForeverDB.session.ballots)
      assert.same({}, BureaucracyForeverDB.session.votes)
      -- A vote after the R is refused, and no tally follows.
      local count = #of("T")
      vote(ANA, CY, wow.state.time + 1)
      tick(5)
      assert.equal(count, #of("T"))
      -- Nothing of the votes, the Want it or the Pass is in the operations or the awards out.
      local text = ns.Sync.CopyOut(RAID_ID)
      for _, each in ipairs(ns.Records.Ops(RAID_ID)) do text = text .. "\n" .. ns.OpText.Encode(each) end
      for _, name in ipairs({ ANA, ZOE, CY }) do assert.is_nil(text:find(name, 1, true), name) end
      assert.is_nil(text:find("vote", 1, true))
    end)
  end)

  describe("practice mode", function()
    before_each(asLootMaster)

    it("sends no council, no request and no relay", function()
      local sid, call = requested()
      wow.addonMessages = {}
      wow.slash("/bf practice")
      assert.same({ nil, "practice mode" }, { Council.Set({ BO, ZOE }) })
      assert.same({ nil, "not running" }, { Council.Request(sid, 1) })
      assert.same({ nil, "not running" }, { Council.Add(sid, 1, DEE) })
      want(sid, call, CY, "")
      tick(5)
      assert.same({}, bodies())
    end)

    it("drops a council message that waited when it was turned on", function()
      wow.bossFight(true)
      assert.is_true(Council.Set({ BO }))
      wow.slash("/bf practice")
      wow.bossFight(false)
      tick(5)
      assert.same({}, bodies())
      assert.same({}, Council.Members())
    end)
  end)

  describe("between copies", function()
    it("carries U, B, L, W and A from Session.Send to the other copy's Session.Receive", function()
      asLootMaster()
      local sid, call = requested()
      local lootMaster = BureaucracyForeverDB
      local fromRae = bodies()
      -- Zoé's copy takes the council, the listing and the request, and answers Want it with her rings.
      copyFor(ZOE, nil, wow.state.time)
      wow.state.worn = { [11] = link(18821) }
      for _, body in ipairs(fromRae) do receive(body) end
      assert.same({ RAE, BO }, Council.Members())
      assert.equal("LC", Store.OpenCall(RAE, sid, 1).mode)
      local view = ns.Session.View()[1].copies[1]
      assert.is_true(view.canPass)
      assert.same({ nil, "no call" }, { Council.Want(sid, 1, call + 1) })
      assert.is_true(Council.Want(sid, 1, call))
      assert.same({ WORN_1 }, ns.Session.View()[1].copies[1].wanted)
      tick(6)
      local w = wow.addonMessages[#wow.addonMessages]
      assert.same({ "WHISPER", RAE }, { w.channel, w.target })
      assert.truthy(w.text:find("^W;" .. sid .. ";1;" .. call .. ";%d+;" .. WORN_1 .. "$"))
      local zoes = BureaucracyForeverDB
      -- Rae's copy takes it from Zoé and relays it.
      copyFor(RAE, lootMaster, wow.state.time)
      receive(w.text, ZOE, "WHISPER")
      tick(6)
      local a = of("A")[1]
      assert.truthy(a:find("^A;" .. sid .. ";1;" .. call .. ";%d+;Zoé Brûlé;W;;SR;" .. WORN_1 .. ";$"))
      -- Zoé's copy shows it, after her /reload too.
      copyFor(ZOE, zoes, wow.state.time)
      receive(a)
      assert.equal(1, #Council.Seen(sid, 1))
      reload()
      assert.same({ { name = ZOE, answer = "W", reserve = "SR", worn = { WORN_1 }, won = {} } },
        Council.Seen(sid, 1))
      assert.same({ RAE, BO }, Council.Members())
    end)

    it("shows the same votes on every council member's copy, after /reload and through catch-up", function()
      asLootMaster()
      assert.is_true(Council.Set({ ANA, ZOE }))
      hold({ RING }, "ring")
      tick(5)
      local sid = sidOf()
      assert.is_true(Council.Request(sid, 1))
      tick(6)
      local call = Store.OpenCall(RAE, sid, 1).rev
      want(sid, call, BO, "")
      want(sid, call, CY, "")
      tick(6)
      local lootMaster, fromRae = BureaucracyForeverDB, bodies()
      -- Zoé votes for Bo on her copy: a V whispered to Rae.
      copyFor(ZOE, nil, wow.state.time)
      for _, body in ipairs(fromRae) do receive(body) end
      assert.is_true(Council.Vote(sid, 1, BO))
      tick(6)
      local v = of("V")
      assert.equal(1, #v)
      assert.same({ "WHISPER", RAE }, { wow.addonMessages[#wow.addonMessages].channel,
        wow.addonMessages[#wow.addonMessages].target })
      local zoes = BureaucracyForeverDB
      -- Rae counts it, votes for Cy herself, and relays the tally.
      copyFor(RAE, lootMaster, wow.state.time)
      receive(v[1], ZOE, "WHISPER")
      assert.is_true(Council.Vote(sid, 1, CY))
      tick(6)
      local votes = { { voter = RAE, person = CY }, { voter = ZOE, person = BO } }
      assert.same(votes, Council.Votes(sid, 1).votes)
      assert.same({ [BO] = 1, [CY] = 1 }, Council.Votes(sid, 1).counts)
      local tally = of("T")[#of("T")]
      reload()
      assert.same(votes, Council.Votes(sid, 1).votes)
      assert.equal(CY, Council.Votes(sid, 1).mine)
      lootMaster = BureaucracyForeverDB
      -- Zoé's copy shows them from the tally, with her own vote, after her /reload too.
      copyFor(ZOE, zoes, wow.state.time)
      receive(tally)
      assert.same(votes, Council.Votes(sid, 1).votes)
      assert.equal(BO, Council.Votes(sid, 1).mine)
      reload()
      assert.same(votes, Council.Votes(sid, 1).votes)
      assert.same({ [BO] = 1, [CY] = 1 }, Council.Votes(sid, 1).counts)
      -- Ana joins late: Rae's catch-up answer brings her the council, the relays and the tally.
      copyFor(RAE, lootMaster, wow.state.time)
      tick(40)
      wow.addonMessages = {}
      receive("C", ANA, "WHISPER")
      tick(20)
      local answer = bodies()
      copyFor(ANA, nil, wow.state.time)
      for _, body in ipairs(answer) do receive(body) end
      assert.same(votes, Council.Votes(sid, 1).votes)
      assert.is_nil(Council.Votes(sid, 1).mine)
      assert.equal(2, #Council.Seen(sid, 1))
    end)

    it("whispers the player's vote, again after a /reload while it counts, and not once closed", function()
      copyFor(ZOE)
      receive("B;s7k2m4;1/1;1792001101;SA0001;1792001100;Lucifron;17063;SR;Bo Marsh,Zoé Brûlé")
      assert.same({ nil, "no call" }, { Council.Vote("s7k2m4", 1, BO) })
      receive("L;s7k2m4;1;1792001140;LC;1;")
      receive("A;s7k2m4;1;1792001140;1792001141;Bo Marsh;W;;;;")
      assert.same({ nil, "not on the council" }, { Council.Vote("s7k2m4", 1, BO) })
      receive("U;1792001000;Rae Quill=1792001000,Zoé Brûlé=1792001000")
      assert.same({ nil, "doesn't want it" }, { Council.Vote("s7k2m4", 1, CY) })
      assert.is_true(Council.Vote("s7k2m4", 1, BO))
      assert.same({ true, "already" }, { Council.Vote("s7k2m4", 1, BO) })
      tick(6)
      local v = of("V")
      assert.equal(1, #v)
      assert.truthy(v[1]:find("^V;s7k2m4;1;1792001140;1792001000;%d+;Bo Marsh$"))
      reload()
      tick(6)
      local again = of("V")
      assert.equal(1, #again)
      assert.truthy(again[1]:find("^V;s7k2m4;1;1792001140;1792001000;%d+;Bo Marsh$"))
      assert.is_true(tonumber(again[1]:match("(%d+);Bo Marsh$")) > tonumber(v[1]:match("(%d+);Bo Marsh$")))
      -- Taken off and put back, the vote is gone: nothing is whispered again.
      receive("U;1792001150;Rae Quill=1792001000")
      receive("U;1792001160;Rae Quill=1792001000,Zoé Brûlé=1792001160")
      assert.is_nil(Council.Votes("s7k2m4", 1).mine)
      reload()
      tick(6)
      assert.same({}, of("V"))
      -- A vote for someone who then stops wanting it, and wants it again, is not sent again by a
      -- /reload; voting for them again is a new vote.
      assert.is_true(Council.Vote("s7k2m4", 1, BO))
      tick(6)
      receive("A;s7k2m4;1;1792001140;1792001170;Bo Marsh;-;;;;")
      receive("A;s7k2m4;1;1792001140;1792001171;Bo Marsh;W;;;;")
      tick(1)
      assert.is_nil(Council.Votes("s7k2m4", 1).mine)
      reload()
      tick(6)
      assert.same({}, of("V"))
      assert.same({ true }, { Council.Vote("s7k2m4", 1, BO) })
      tick(6)
      assert.truthy(of("V")[1]:find(";Bo Marsh$"))
      wow.addonMessages = {}
      -- A vote still waiting to go when its person stops wanting it is never sent, even when they want
      -- it again: before a /reload and after one.
      for _, reloading in ipairs({ false, true }) do
        assert.is_true(Council.Vote("s7k2m4", 1, nil))
        tick(6)
        wow.addonMessages = {}
        wow.state.sendResult = 3 -- AddonMessageThrottle
        assert.is_true(Council.Vote("s7k2m4", 1, BO))
        tick(2)
        if reloading then reload() end
        tick(2)
        local at = reloading and 1792001182 or 1792001180
        receive(("A;s7k2m4;1;1792001140;%d;Bo Marsh;-;;;;"):format(at))
        receive(("A;s7k2m4;1;1792001140;%d;Bo Marsh;W;;;;"):format(at + 1))
        wow.state.sendResult = nil
        tick(10)
        assert.same({}, of("V"))
        assert.is_nil(Council.Votes("s7k2m4", 1).mine)
      end
      -- A vote waiting through a boss fight when practice mode is turned on is dropped, and practice
      -- mode takes none.
      wow.bossFight(true)
      assert.is_true(Council.Vote("s7k2m4", 1, BO))
      wow.slash("/bf practice")
      wow.bossFight(false)
      tick(6)
      assert.same({}, of("V"))
      assert.same({ nil, "practice mode" }, { Council.Vote("s7k2m4", 1, nil) })
      wow.slash("/bf practice")
      -- Withdrawn, then the award closes the call: nothing after it.
      assert.is_true(Council.Vote("s7k2m4", 1, BO))
      assert.is_true(Council.Vote("s7k2m4", 1, nil))
      tick(6)
      local sentV = of("V")
      assert.truthy(sentV[#sentV]:find("^V;s7k2m4;1;1792001140;1792001160;%d+;$"))
      receive("R;s7k2m4;1;1792001200;A;LOOT_COUNCIL;;Bo Marsh;aw-2h6j9z4b")
      assert.is_nil(Council.Votes("s7k2m4", 1))
      assert.same({ nil, "no call" }, { Council.Vote("s7k2m4", 1, BO) })
      reload()
      tick(6)
      assert.same({}, of("V"))
    end)

    it("refuses Want it on a roll call, and a Pass after a Want it is sent as the newer answer", function()
      copyFor(ZOE)
      receive("B;s7k2m4;1/1;1792001101;SA0001;1792001100;Lucifron;17063;SR;Bo Marsh,Zoé Brûlé")
      receive("L;s7k2m4;1;1792001130;SR;1;Bo Marsh,Zoé Brûlé")
      assert.same({ nil, "not a council request" }, { ns.Session.Want("s7k2m4", 1, {}) })
      receive("L;s7k2m4;1;1792001140;LC;1;")
      assert.is_true(Council.Want("s7k2m4", 1))
      assert.is_true(ns.Session.Pass("s7k2m4", 1))
      assert.same({ true, "already" }, { ns.Session.Pass("s7k2m4", 1) })
      tick(6)
      local sent = bodies()
      assert.equal(2, #sent)
      local w, x = tonumber(sent[1]:match("^W;s7k2m4;1;1792001140;(%d+);$")),
        tonumber(sent[2]:match("^X;s7k2m4;1;1792001140;(%d+)$"))
      assert.is_true(x > w)
      assert.is_true(ns.Session.View()[1].copies[1].passed)
    end)
  end)
end)
