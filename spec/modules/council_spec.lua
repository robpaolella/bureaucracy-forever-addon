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
      "worn" }) do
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
