local wow = require("spec.support.wow")

local RAID = "raid00001"
local ME, ANA, BO = "Rae Quill", "Ana Vale", "Bo Marsh"
local TRADE = "You may trade this item with players that were also eligible to loot this item"
  .. " for the next %s."

local function tree()
  return {
    formatVersion = 1, raid = RAID, code = "SMC001", env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "lb_lucifron", name = "Lucifron", trash = false, items = { 16805, 16806 } } },
    reserves = {}, awards = {},
  }
end

local function link(item)
  return "|cffa335ee|Hitem:" .. item .. "::::::::60:::::|h[Item " .. item .. "]|h|r"
end

describe("Owed", function()
  local ns, O, D, R, slots

  local function choose()
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(), "0.1.0")), "pasted")
    assert.is_true(ns.Selection.ChooseRaid(RAID, true))
  end

  -- A held drop of item in its own backpack slot, its trade line saying `left` ("1 hour", "soon"; nil:
  -- none, so it can't be traded). Returns the drop's id and its slot.
  local function held(left, item)
    item = item or 16805
    slots = slots + 1
    local id = assert(D.Record({ item = item, link = link(item), corpse = "c" .. slots,
      boss = "lb_lucifron" }))
    assert(D.Take(id))
    wow.setBag(0, slots, { id = item, link = link(item), guid = "g" .. slots,
      trade = left and TRADE:format(left) or nil })
    wow.advance(1)
    assert.equal("held", D.Get(id).state)
    return id, slots
  end
  local function setLeft(slot, left) wow.state.bags[0][slot].trade = left and TRADE:format(left) or nil end

  -- Runs fn as the loot master's click and returns what it returned.
  local function click(fn, ...)
    local args, out = { ... }, nil
    wow.click(function() out = { fn(unpack(args)) } end)
    return unpack(out)
  end
  local function award(id, fields)
    return click(O.Award, id, fields or { char = ANA, user = "u_ana", method = "HR" })
  end
  local function lines()
    local list = {}
    for _, m in ipairs(wow.sent) do list[#list + 1] = m.text end
    return list
  end
  local function types()
    local list = {}
    for _, op in ipairs(R.Ops(RAID)) do list[#list + 1] = op.type end
    return list
  end
  -- A new session with this session's saved data and bags; then the login or /reload.
  local function reload(before)
    local saved, bags = BureaucracyForeverDB, wow.state.bags
    ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
    O, D, R = ns.Owed, ns.Drops, ns.Records
    wow.state.player, wow.state.bags = ME, bags
    wow.state.group, wow.state.groupIsRaid = { ME, ANA, BO }, true
    if before then before() end
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
  end

  before_each(function()
    ns = wow.start()
    O, D, R = ns.Owed, ns.Drops, ns.Records
    slots = 0
    wow.state.player = ME
    choose() -- before joining the group, so no S message is queued
    wow.state.group, wow.state.groupIsRaid = { ME, ANA, BO }, true
  end)

  describe("the operations", function()
    it("awards a held copy: recorded, sent, announced, and owed to its winner", function()
      local id = held("1 hour")
      local op, line = award(id)
      assert.same({ "award", ANA, "HR", "lb_lucifron", 16805, RAID }, { op.type, op.char, op.method, op.boss,
        op.item, op.raid })
      assert.equal("posted", line)
      assert.same({ "owed", op.id, ANA }, { D.Get(id).state, D.Get(id).key, D.Get(id).char })
      assert.same({ link(16805) .. " -> " .. ANA .. " (hard reserve)" }, lines())
      assert.equal("RAID", wow.sent[1].channel)
      assert.equal(1, #wow.addonMessages) -- sent to the other officers
      assert.equal(ns.OpText.Encode(op), ns.Sync.ParseChunk(wow.addonMessages[1].text).piece)
    end)

    it("saves and sends an award whose line can't fit 255 bytes, posts nothing, and tells the officer",
      function()
        local long = link(16805):gsub("%[Item 16805%]", "[" .. string.rep("x", 260) .. "]")
        local id = assert(D.Record({ item = 16805, link = long, corpse = "cL", boss = "lb_lucifron" }))
        assert(D.Take(id))
        wow.setBag(0, 9, { id = 16805, link = long, guid = "gL", trade = TRADE:format("1 hour") })
        wow.advance(1)
        local printed = #wow.printed
        local op, line = award(id)
        assert.equal("not posted", line)
        assert.same({}, wow.sent)
        assert.same({ "owed", op.id }, { D.Get(id).state, D.Get(id).key })
        assert.equal(1, #wow.addonMessages)
        assert.is_truthy(wow.printed[printed + 1]:find("/bf log", 1, true))
        assert.is_truthy(ns.log[#ns.log].text:find("over 255 bytes", 1, true))
      end)

    it("Handed over confirms the award and delivers the copy, with no chat line", function()
      local id = held("1 hour")
      local op = award(id)
      local conf = assert(click(O.HandedOver, id))
      assert.same({ "confirm", op.id }, { conf.type, conf.key })
      assert.equal("confirmed", R.Get(op.id).state)
      assert.equal("delivered", D.Get(id).state)
      assert.equal(1, #lines())
      assert.same({ nil, "not owed" }, { click(O.Confirm, id) })
      assert.same({}, O.List())
    end)

    it("Handed over still confirms a copy owed before the run became not a guild run", function()
      local id = held("1 hour")
      local op = award(id)
      ns.Selection.ChooseOff()
      assert.equal("confirm", (click(O.HandedOver, id)).type)
      assert.same({ "confirmed", "delivered" }, { R.Get(op.id).state, D.Get(id).state })
    end)

    it("Undo voids the award, posts an undo line, and the copy is held again", function()
      local id = held("1 hour")
      local op = award(id)
      local void, line = click(O.Undo, id)
      assert.same({ "void", op.id, "posted" }, { void.type, void.key, line })
      assert.is_true(R.Get(op.id).voided)
      assert.same({ "held" }, { D.Get(id).state, D.Get(id).key })
      assert.equal("Undo: " .. link(16805) .. " is no longer awarded to " .. ANA, lines()[2])
      assert.same({ nil, "not owed" }, { click(O.Undo, id) })
      -- Held again, it can be awarded again.
      assert.equal("award", (award(id, { char = BO, method = "SR" })).type)
    end)

    it("Give to someone else replaces the award with one correction line, owed to the new winner", function()
      local id = held("1 hour")
      local op = award(id)
      local rp, line = click(O.GiveElse, id, { char = BO, user = "u_bo", method = "OPEN_ROLL", roll = 77 })
      assert.same({ "replace", op.id, BO, "posted" }, { rp.type, rp.key, rp.award.char, line })
      assert.is_true(R.Get(op.id).voided)
      assert.same({ "owed", rp.award.id, BO }, { D.Get(id).state, D.Get(id).key, D.Get(id).char })
      assert.equal(2, #lines())
      assert.equal("Correction: " .. link(16805) .. " -> " .. BO .. " (open roll, 77), not "
        .. ANA, lines()[2])
    end)

    for _, case in ipairs({ { "expired", "1 min" }, { "untradeable", nil } }) do
      it("Handed over and Undo work on a copy that is " .. case[1], function()
        local a, b = held(case[2]), held(case[2], 16806)
        award(a)
        award(b)
        wow.state.time = wow.state.time + 120
        assert.equal(case[1], (D.TimeLeft(a)))
        assert.equal(case[1], O.List()[1].state)
        assert(click(O.HandedOver, a))
        assert.equal("delivered", D.Get(a).state)
        assert(click(O.Undo, b))
        assert.equal("held", D.Get(b).state)
      end)
    end

    it("confirms the loot master's own award at once: nothing to trade", function()
      local id = held("1 hour")
      local op = award(id, { char = ME, method = "SR" })
      assert.same({ "award", "confirm" }, types())
      assert.equal("confirmed", R.Get(op.id).state)
      assert.equal("delivered", D.Get(id).state)
      assert.equal(1, #lines())
    end)

    it("owes a disenchant/bank award to the raid's pick, unless the pick is the loot master", function()
      local a, b = held("1 hour"), held("1 hour", 16806)
      assert.same({ nil, "no pick" }, { award(a, { method = "DISENCHANT_BANK" }) })
      assert.same({}, types())
      ns.db.dbPick = { [RAID] = BO }
      local op = award(a, { method = "DISENCHANT_BANK" })
      assert.same({ "owed", BO }, { D.Get(a).state, D.Get(a).char })
      assert.is_nil(op.char)
      assert.equal(link(16805) .. " -> disenchant/bank",
        lines()[1])
      ns.db.dbPick[RAID] = ME
      award(b, { method = "DISENCHANT_BANK" })
      assert.equal("delivered", D.Get(b).state)
      assert.same({ "award", "award", "confirm" }, types())
    end)

    it("refuses an award it can't make, changing nothing", function()
      local id, other = held("1 hour"), held("1 hour", 16806)
      assert.same({ nil, "unknown" }, { award("dr-99") })
      assert.same({ nil, "winner" }, { award(id, { method = "HR" }) })
      assert.same({ nil, "winner" }, { award(id, { char = ANA, method = "DISENCHANT_BANK" }) })
      award(id)
      assert.same({ nil, "not held" }, { award(id) })
      assert.same({ nil, "unknown" }, { click(O.HandedOver, "dr-99") })
      assert.same({ nil, "not owed" }, { click(O.HandedOver, other) })
      ns.Selection.ChooseOff() -- not a guild run: nothing new is recorded
      assert.same({ nil, "quiet" }, { award(other) })
      assert.same({ "award" }, types())
      assert.same({ "held" }, { D.Get(other).state, D.Get(other).key })
    end)

    it("awards an unresolved copy, which stays Which copy? until its copy is picked", function()
      local id, slot = held("40 min")
      wow.setBag(0, slot + 1, { id = 16805, link = link(16805), guid = "g" .. slot }) -- copies share an id
      wow.advance(1)
      assert.equal("unresolved", D.Get(id).state)
      local op = award(id)
      assert.same({ "unresolved", op.id }, { D.Get(id).state, D.Get(id).key })
      assert.is_true(O.List()[1].unresolved)
      assert(click(O.Undo, id))
      assert.same({ "unresolved" }, { D.Get(id).state, D.Get(id).key })
    end)
  end)

  describe("in a boss fight", function()
    it("records and queues an award at once; its line waits for a click after the fight", function()
      local id = held("1 hour")
      wow.bossFight(true)
      local _, line = award(id)
      assert.equal("waiting", line)
      assert.same({ "award" }, types())
      assert.equal("owed", D.Get(id).state)
      wow.advance(5)
      assert.same({}, wow.addonMessages) -- the officers' queue holds in the fight
      assert.same({}, lines())
      assert.equal(1, #O.Waiting())
      assert.same({ 0, "fight" }, { click(O.PostWaiting) })
      wow.bossFight(false)
      assert.equal(1, #wow.addonMessages)
      -- The fight's end posts nothing (no click behind it): the line still waits.
      assert.same({}, lines())
      assert.equal(1, #O.Waiting())
      assert.truthy(O.Waiting()[1].line:find(link(16805), 1, true))
      assert.equal(1, (click(O.PostWaiting)))
      assert.same({ O.Waiting()[1] }, { nil })
      assert.equal(1, #lines())
      assert.equal(link(16805) .. " -> " .. ANA .. " (hard reserve)", lines()[1])
      assert.is_nil(lines()[1]:find("<BF", 1, true))
    end)

    it("holds Undo's and Give to someone else's lines too, and posts them in order first", function()
      local a, b = held("1 hour"), held("1 hour", 16806)
      award(a)
      wow.bossFight(true)
      award(b)
      click(O.Undo, a)
      click(O.GiveElse, b, { char = BO, method = "SR" })
      assert.same({ "award", "award", "void", "replace" }, types())
      assert.equal(3, #O.Waiting())
      wow.bossFight(false)
      -- The next click (Handed over) posts the waiting lines first, then does its own job.
      click(O.HandedOver, b)
      local sent = lines()
      assert.equal(4, #sent)
      assert.truthy(sent[2]:find("^" .. link(16806):gsub("%p", "%%%0") .. " %-> "))
      assert.truthy(sent[3]:find("^Undo: "))
      assert.truthy(sent[4]:find("^Correction: "))
      assert.same({}, O.Waiting())
    end)

    it("keeps a line the stand-in blocks waiting: posted only from a click", function()
      local id = held("1 hour")
      wow.bossFight(true)
      award(id)
      wow.bossFight(false)
      assert.equal(0, (O.PostWaiting())) -- no click behind it: blocked
      assert.same({ "SendChatMessage" }, wow.blocked)
      assert.equal(1, #O.Waiting())
      assert.equal(1, (click(O.PostWaiting)))
      assert.equal(1, #lines())
    end)
  end)

  describe("what's owed", function()
    it("lists each owed copy and its winner: Ran out, least time left, Unknown, Can't trade", function()
      local out = held("1 min")
      local twenty = held("20 min")
      local unknown = held("soon")
      local five = held("5 min")
      local none = held(nil)
      local which, slot = held("15 min")
      for _, id in ipairs({ none, unknown, twenty, out, five, which }) do award(id) end
      award((held("1 hour"))) -- then delivered: no longer owed
      assert(click(O.HandedOver, "dr-7"))
      wow.setBag(0, slot + 3, { id = 16805, link = link(16805), guid = "g" .. slot }) -- shares which's id
      wow.advance(1)
      wow.state.time = wow.state.time + 90
      local list = O.List()
      local got = {}
      for i, e in ipairs(list) do got[i] = { e.id, e.state, e.left, e.unresolved, e.char } end
      assert.same({
        { out, "expired", nil, nil, ANA },
        { five, "tradeable", 300, nil, ANA },
        { which, "tradeable", 900 - 90, true, ANA },
        { twenty, "tradeable", 1200, nil, ANA },
        { unknown, "missing", nil, nil, ANA },
        { none, "untradeable", nil, nil, ANA },
      }, got)
      assert.equal(D.Get(five).key, list[2].award.key)
      assert.equal(link(16805), list[2].link)
    end)

    it("keeps a copy whose time ran out owed, marked expired", function()
      local id = held("1 min")
      award(id)
      wow.state.time = wow.state.time + 3600
      setLeft(1, nil) -- the trade line is gone
      assert.same({ "owed", "expired" }, { D.Get(id).state, O.List()[1].state })
    end)
  end)

  describe("reminders", function()
    local heard
    before_each(function()
      heard = {}
      O.OnReminder(function(list) heard[#heard + 1] = list end)
    end)
    local function ids(list)
      local out = {}
      for i, e in ipairs(list or {}) do out[i] = e.id end
      return out
    end

    it("are due at 30 and at 10 minutes left, once each", function()
      local id, slot = held("45 min")
      award(id)
      assert.is_nil(O.Reminder())
      setLeft(slot, "30 min")
      assert.same({ id }, ids(O.Reminder()))
      setLeft(slot, "29 min")
      assert.is_nil(O.Reminder())
      setLeft(slot, "10 min")
      assert.same({ id }, ids(O.Reminder()))
      setLeft(slot, "1 min")
      assert.is_nil(O.Reminder())
    end)

    it("are checked on their own, every few seconds", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      local id, slot = held("45 min")
      award(id)
      setLeft(slot, "29 min")
      wow.advance(O.checkEvery)
      assert.same({ { id } }, { ids(heard[1]) })
      wow.advance(O.checkEvery)
      assert.equal(1, #heard)
    end)

    it("are never due in a boss fight, but once it ends", function()
      local id, slot = held("45 min")
      award(id)
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.bossFight(true)
      setLeft(slot, "25 min")
      wow.advance(O.checkEvery)
      assert.is_nil(O.Reminder())
      assert.same({}, heard)
      wow.bossFight(false)
      assert.same({ id }, ids(heard[1]))
    end)

    it("are due once after a login past a point, and not again after a /reload", function()
      local id, slot = held("45 min")
      award(id)
      reload(function()
        setLeft(slot, "8 min")
        O.OnReminder(function(list) heard[#heard + 1] = list end)
      end)
      assert.same({ { id } }, { ids(heard[1]) })
      assert.same({ [1800] = true, [600] = true }, D.Get(id).reminded)
      reload(function() O.OnReminder(function(list) heard[#heard + 1] = list end) end)
      wow.advance(O.checkEvery)
      assert.equal(1, #heard)
    end)

    it("skip a point already passed when the copy was awarded", function()
      local id, slot = held("20 min")
      award(id)
      assert.is_nil(O.Reminder())
      setLeft(slot, "10 min")
      assert.same({ id }, ids(O.Reminder()))
    end)

    it("never come for a copy that ran out, whose time is unknown or that can't be traded", function()
      local out, unknown, none = held("1 min"), held("soon"), held(nil)
      for _, id in ipairs({ out, unknown, none }) do award(id) end
      wow.state.time = wow.state.time + 120
      assert.is_nil(O.Reminder())
    end)

    it("list every owed copy with 30 minutes or less, most urgent first", function()
      local later, slot = held("45 min")
      local soon = held("6 min")
      local far = held("2 hours")
      for _, id in ipairs({ later, soon, far }) do award(id) end
      assert.is_nil(O.Reminder()) -- soon's points had passed at the award
      setLeft(slot, "24 min")
      assert.same({ soon, later }, ids(O.Reminder()))
    end)

    it("start again for a copy given to someone else", function()
      local id, slot = held("45 min")
      award(id)
      setLeft(slot, "29 min")
      assert(O.Reminder())
      click(O.GiveElse, id, { char = BO, method = "SR" })
      assert.same({ [1800] = true }, D.Get(id).reminded) -- passed when owed to Bo
      setLeft(slot, "9 min")
      assert.same({ id }, ids(O.Reminder()))
    end)
  end)

  describe("what reaches the site", function()
    local function made()
      local a, b, c = held("1 hour"), held("1 hour", 16806), held("1 hour")
      local aw = award(a)
      local cf = click(O.HandedOver, a)
      local bw = award(b)
      local vd = click(O.Undo, b)
      local cw = award(c)
      local rp = click(O.GiveElse, c, { char = BO, method = "SR" })
      return { aw, cf, bw, vd, cw, rp }
    end

    it("shows every operation in Awards out, as Records saved it, in the unchanged format", function()
      local ops = made()
      local text, count = ns.Sync.CopyOut(RAID)
      assert.equal(6, count)
      local want = { "BFOUT1;" .. RAID .. ";SMC001;staging" }
      for _, op in ipairs(ops) do want[#want + 1] = ns.OpText.Encode(op) end
      want[#want + 1] = "E;6"
      assert.equal(table.concat(want, "\n"), text)
      -- The saved operations the helper uploads are those same operations.
      assert.same(ops, BureaucracyForeverDB.ops[RAID])
      assert.same({ "award", "confirm", "award", "void", "award", "replace" }, types())
    end)

    it("hands every operation to an officer's catch-up", function()
      local ops = made()
      for _ = 1, 20 do wow.advance(1) end
      wow.addonMessages = {}
      local want = {}
      for i, op in ipairs(ops) do want[i] = op.id end
      ns.Hub.onCatchUp(BO, "r00001", RAID, want)
      for _ = 1, 20 do wow.advance(1) end
      local got = {}
      for _, m in ipairs(wow.addonMessages) do
        local chunk = ns.Sync.ParseChunk(m.text)
        if chunk then got[#got + 1] = assert(ns.OpText.Decode(chunk.piece)).id end
        assert.same({ "WHISPER", BO }, { m.channel, m.target })
      end
      assert.same(want, got)
    end)
  end)

  describe("after a /reload", function()
    it("keeps what's owed, the reminded points and the waiting lines", function()
      local id, slot = held("45 min")
      local op = award(id)
      setLeft(slot, "29 min")
      assert(O.Reminder())
      wow.bossFight(true)
      local b = held("1 hour", 16806)
      award(b)
      reload()
      assert.same({ id, op.id, ANA }, { O.List()[1].id, O.List()[1].key, O.List()[1].char })
      assert.same({ [1800] = true }, D.Get(id).reminded)
      assert.equal(1, #O.Waiting())
      assert.equal(1, (click(O.PostWaiting)))
      assert.equal(1, #lines())
    end)
  end)
end)
