local wow = require("spec.support.wow")

local RAID = "raid00001"
local ME, ANA, BO, ANA2 = "Rae Quill", "Ana Vale", "Bo Marsh", "Ana Pike"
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

describe("Trade", function()
  local ns, T, O, D, R, slots

  -- A held drop of item in its own backpack slot, its trade line saying `left` (nil: none). Returns
  -- the drop's id and its slot.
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
  local function click(fn, ...)
    local args, out = { ... }, nil
    wow.click(function() out = { fn(unpack(args)) } end)
    return unpack(out)
  end
  local function award(id, char)
    return click(O.Award, id, { char = char or ANA, user = "u", method = "HR" })
  end
  -- An owed copy: held, then awarded to char. left defaults to "1 hour"; false: it can't be traded.
  local function owed(char, left, item)
    if left == nil then left = "1 hour" end
    local id, slot = held(left or nil, item)
    award(id, char)
    return id, slot
  end
  local function types()
    local list = {}
    for _, op in ipairs(R.Ops(RAID)) do list[#list + 1] = op.type end
    return list
  end
  local function state(id) return D.Get(id).state end
  local function logged()
    local list = {}
    for _, entry in ipairs(ns.log) do list[#list + 1] = entry.text end
    return table.concat(list, "\n")
  end
  local function inTrade(i) return GetTradePlayerItemLink(i) end
  local function complete() wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE) end

  before_each(function()
    ns = wow.start()
    T, O, D, R = ns.Trade, ns.Owed, ns.Drops, ns.Records
    slots = 0
    wow.state.player = ME
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(), "0.1.0")), "pasted")
    assert.is_true(ns.Selection.ChooseRaid(RAID, true))
    wow.state.group, wow.state.groupIsRaid = { ME, ANA, BO }, true
  end)

  describe("confirming a trade", function()
    it("confirms only the owed copies traded to their winner, after the close and the bag check", function()
      local a = owed(ANA)
      local b, bSlot = owed(ANA, "2 hours")
      local c = owed(BO)
      wow.sent = {}
      wow.openTrade(ANA)
      assert.equal(link(16805), inTrade(1))
      assert.equal(link(16805), inTrade(2))
      wow.tradePut(2, nil) -- the loot master takes b out again
      assert.is_nil(inTrade(2)) -- and it isn't put back
      local s = T.State()
      assert.same({ true, false, 0, bSlot }, { s.copies[1].placed, s.copies[2].placed, s.copies[2].bag,
        s.copies[2].slot })
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      wow.advance(1) -- the bag check: a is no longer in the bags
      assert.equal("unresolved", state(a))
      complete()
      assert.same({ "delivered", "owed", "owed" }, { state(a), state(b), state(c) })
      assert.same({ "award", "award", "award", "confirm" }, types())
      assert.equal("confirmed", R.Get(D.Get(a).key).state)
      assert.same({}, wow.sent) -- no chat line
      assert.same({}, wow.blocked)
      assert.is_nil(T.State())
    end)

    it("confirms on a message before TRADE_CLOSED, once, as a system message too", function()
      local a = owed(ANA)
      wow.openTrade(ANA)
      local heard = 0
      T.OnChange(function() heard = heard + 1 end)
      wow.tradeAccept(0, 1)
      wow.fire("CHAT_MSG_SYSTEM", ERR_TRADE_COMPLETE)
      complete()
      wow.closeTrade(true)
      wow.advance(10)
      assert.equal("delivered", state(a))
      assert.same({ "award", "confirm" }, types())
      assert.is_true(heard >= 3)
    end)

    it("leaves a line waiting from a boss fight waiting", function()
      local id = held("1 hour")
      wow.bossFight(true)
      award(id)
      wow.bossFight(false)
      assert.equal(1, #O.Waiting())
      wow.sent = {}
      wow.openTrade(ANA)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.equal("delivered", state(id))
      assert.equal(1, #O.Waiting())
      assert.same({}, wow.sent)
      assert.same({}, wow.blocked)
    end)

    it("confirms nothing for an offer changed after the accept and not accepted again", function()
      local a = owed(ANA)
      local other = held("1 hour", 16806)
      wow.openTrade(ANA)
      wow.tradeAccept(1, 0)
      wow.tradePut(2, 0, D.Get(other).slot)
      wow.closeTrade(true)
      complete()
      assert.equal("owed", state(a))
      assert.same({ "award" }, types())
      assert.matches("no accepted offer was read: nothing recorded", logged())
    end)

    it("confirms nothing for a cancelled trade, and logs it", function()
      local a = owed(ANA)
      wow.openTrade(ANA)
      wow.tradeAccept(1, 0)
      wow.closeTrade(false)
      wow.advance(T.closeWait + 1)
      complete() -- too late
      assert.equal("owed", state(a))
      assert.matches("not completed %(cancelled, or no \"Trade complete.\"%): nothing recorded", logged())
    end)

    it("logs a trade cancelled before anyone accepted", function()
      owed(ANA)
      wow.openTrade(ANA)
      wow.closeTrade(false)
      wow.advance(T.closeWait + 1)
      assert.matches("Trade with Ana Vale not completed %(cancelled before an accept%)", logged())
    end)

    it("confirms nothing for a refused trade, and logs the game's error", function()
      local a = owed(ANA)
      wow.openTrade(ANA)
      wow.tradeAccept(1, 0)
      wow.uiError(ERR_TRADE_NOT_ON_TAPLIST)
      wow.closeTrade(false)
      wow.advance(T.closeWait + 1)
      assert.equal("owed", state(a))
      assert.matches("not completed %(the game refused it: You can only trade", logged())
    end)

    it("confirms nothing on a hidden message, and logs it", function()
      local a = owed(ANA)
      wow.openTrade(ANA)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      wow.fire("UI_INFO_MESSAGE", 0, wow.secret)
      wow.advance(T.closeWait + 1)
      assert.equal("unresolved", state(a))
      assert.same({ "award" }, types())
      assert.matches("not completed %(its message was hidden%)", logged())
    end)

    it("confirms nothing in a trade with someone owed nothing", function()
      local a, aSlot = owed(ANA)
      wow.openTrade(BO)
      assert.is_nil(inTrade(1))
      wow.tradePut(1, 0, aSlot) -- by hand, to the wrong person
      wow.tradeAccept(1, 1)
      wow.closeTrade(true)
      complete()
      wow.advance(1)
      assert.same({ "award" }, types())
      assert.equal("unresolved", state(a)) -- gone from the bags, its award still open
      assert.matches("went to Bo Marsh, but it is owed to Ana Vale: its award stays open", logged())
    end)
  end)

  describe("telling copies apart", function()
    it("confirms only the copy traded of two owed copies of one item, placed by hand", function()
      local a = owed(ANA)
      local b, bSlot = owed(ANA)
      wow.state.cursorItem = { bag = 0, slot = 9 } -- busy: nothing is placed
      wow.openTrade(ANA)
      wow.state.cursorItem = nil
      assert.is_nil(inTrade(1))
      wow.tradePut(1, 0, bSlot)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.same({ "owed", "delivered" }, { state(a), state(b) })
    end)

    it("with no lock to read, confirms the copy the add-on placed", function()
      wow.state.noLock = true
      local a = owed(ANA)
      local b = owed(ANA, "2 hours")
      wow.openTrade(ANA)
      wow.tradePut(2, nil)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.same({ "delivered", "owed" }, { state(a), state(b) })
    end)

    it("with no lock to read, forgets a placed copy another copy of the item replaced", function()
      wow.state.noLock = true
      local a = owed(ANA)
      local b, bSlot = owed(ANA, "2 hours")
      wow.openTrade(ANA)
      wow.tradePut(2, nil)
      wow.tradePut(1, 0, bSlot) -- b takes a's place: the same item, another copy
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.same({ "owed", "owed" }, { state(a), state(b) })
      assert.same({ "award", "award" }, types())
      assert.matches("couldn't tell which copy", logged())
    end)

    it("with no lock to read, confirms nothing for copies placed by hand it can't tell apart", function()
      wow.state.noLock = true
      local a = owed(ANA)
      local b, bSlot = owed(ANA)
      wow.state.cursorItem = { bag = 0, slot = 9 }
      wow.openTrade(ANA)
      wow.state.cursorItem = nil
      wow.tradePut(1, 0, bSlot)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      wow.advance(1)
      assert.same({ "owed", "unresolved" }, { state(a), state(b) })
      assert.same({ "award", "award" }, types())
      local pattern = link(16805):gsub("%p", "%%%0")
      assert.matches("couldn't tell which copy of " .. pattern .. " was traded", logged())
    end)

    it("with no lock to read, confirms a lone copy placed by hand", function()
      wow.state.noLock = true
      local a, aSlot = owed(ANA)
      wow.state.cursorItem = { bag = 0, slot = 9 }
      wow.openTrade(ANA)
      wow.state.cursorItem = nil
      wow.tradePut(1, 0, aSlot)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.equal("delivered", state(a))
    end)

    it("confirms nothing for an item with a Which copy? drop", function()
      local a = owed(ANA)
      local w, wSlot = owed(ANA, "1 hour", 16806)
      wow.setBag(0, wSlot + 1, { id = 16806, link = link(16806), guid = "g" .. wSlot }) -- shares w's id
      wow.advance(1)
      assert.equal("unresolved", state(w))
      wow.openTrade(ANA)
      assert.same({ { w, "which" } }, { { T.State().notPlaceable[1].id, T.State().notPlaceable[1].why } })
      assert.equal(link(16805), inTrade(1))
      wow.tradePut(2, 0, wSlot)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.same({ "delivered", "unresolved" }, { state(a), state(w) })
      assert.matches("couldn't tell which copy of " .. link(16806):gsub("%p", "%%%0"), logged())
    end)
  end)

  describe("filling the trade window", function()
    it("places the owed copies most urgent first into slots 1 to 6; the rest wait", function()
      local ids = {}
      for i, left in ipairs({ "6 hours", "5 hours", "soon", "4 hours", "3 hours", "2 hours", "1 hour" }) do
        ids[i] = owed(ANA, left, i % 2 == 0 and 16806 or 16805)
      end
      local bo = owed(BO, "10 min")
      assert.is_nil(_G.BureaucracyForeverWindow) -- the add-on's window isn't built until it first opens
      wow.openTrade(ANA)
      local s = T.State()
      assert.equal(ANA, s.partner)
      local order = {}
      for i, c in ipairs(s.copies) do order[i] = { c.id, c.placed, c.waiting } end
      assert.same({ { ids[7], true }, { ids[6], true }, { ids[5], true }, { ids[4], true }, { ids[2], true },
        { ids[1], true }, { ids[3], false, true } }, order)
      for i = 1, 6 do assert.equal(D.Get(order[i][1]).link, inTrade(i)) end
      assert.is_nil(inTrade(7))
      assert.equal("owed", state(bo))
      assert.same({}, s.warnings)
    end)

    it("places with the add-on's window open too", function()
      wow.slash("/bf")
      assert.is_true(_G.BureaucracyForeverWindow:IsShown())
      owed(ANA)
      wow.openTrade(ANA)
      assert.equal(link(16805), inTrade(1))
    end)

    it("doesn't place Ran out, Can't trade and Which copy? copies", function()
      local out = owed(ANA, "1 min")
      local none = owed(ANA, false, 16806)
      local ok = owed(ANA, "1 hour")
      wow.state.time = wow.state.time + 120
      wow.openTrade(ANA)
      local s = T.State()
      assert.same({ ok }, { s.copies[1].id, s.copies[2] })
      local blocked = {}
      for i, c in ipairs(s.notPlaceable) do blocked[i] = { c.id, c.why } end
      assert.same({ { out, "expired" }, { none, "untradeable" } }, blocked)
      assert.equal(link(16805), inTrade(1))
      assert.is_nil(inTrade(2))
    end)

    it("lists copies the game refuses, with bag and slot, and clears the cursor", function()
      local _, slot = owed(ANA)
      wow.state.tradeRefuses = true
      wow.openTrade(ANA)
      assert.is_nil(inTrade(1))
      assert.is_false(CursorHasItem())
      local c = T.State().copies[1]
      assert.same({ false, 0, slot }, { c.placed, c.bag, c.slot })
      assert.matches("wasn't placed; it is to place by hand", logged())
    end)

    it("places nothing while the cursor holds something", function()
      local _, slot = owed(ANA)
      wow.state.cursorItem = { bag = 0, slot = 9 }
      wow.openTrade(ANA)
      assert.is_nil(inTrade(1))
      local c = T.State().copies[1]
      assert.same({ false, 0, slot }, { c.placed, c.bag, c.slot })
    end)

    it("says whether the partner was at the kill", function()
      local id = held("1 hour")
      wow.fire("ENCOUNTER_END", 663, "Lucifron", 0, 40, 1)
      award(id)
      owed(ANA, "2 hours") -- recorded after the kill too
      wow.openTrade(ANA)
      local s = T.State()
      assert.equal(D.AtKill(s.copies[1].id, ANA), s.copies[1].atKill)
      assert.equal(D.AtKill(s.copies[2].id, ANA), s.copies[2].atKill)
    end)
  end)

  describe("the partner", function()
    it("matches a first name alone when one person owed items has it", function()
      owed(ANA)
      owed(BO)
      wow.openTrade("Ana")
      assert.same({ ANA, "Ana" }, { T.State().partner, T.State().read })
      assert.equal(link(16805), inTrade(1))
    end)

    it("is unknown when two people owed items share the first name: nothing placed or confirmed", function()
      local a = owed(ANA)
      owed(ANA2)
      wow.openTrade("Ana")
      local s = T.State()
      assert.same({ nil, "Ana" }, { s.partner, s.read })
      assert.is_nil(inTrade(1))
      wow.tradePut(1, 0, D.Get(a).slot)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.same({ "award", "award" }, types())
      assert.matches("the partner's name couldn't be read %(Ana%)", logged())
    end)

    it("is unknown for a first name no one owed items has", function()
      owed(ANA)
      wow.openTrade("Hollis")
      assert.is_nil(T.State().partner)
      assert.is_nil(inTrade(1))
    end)
  end)

  describe("the wrong-person warning", function()
    it("names the item, its winner and the partner, owed nothing, and blocks nothing", function()
      local a, aSlot = owed(ANA)
      wow.openTrade(BO)
      wow.tradePut(1, 0, aSlot)
      local w = T.State().warnings
      assert.same({ { id = a, link = link(16805), winner = ANA, partner = BO, partnerOwed = false } }, w)
      assert.equal(link(16805), inTrade(1)) -- still in the trade
      wow.tradeAccept(1, 1)
      wow.closeTrade(true)
      complete()
      assert.same({ "award" }, types()) -- the award stays open
    end)

    it("says when the partner is owed something; their own copy still confirms", function()
      local a, aSlot = owed(ANA)
      local b = owed(BO, "1 hour", 16806)
      wow.openTrade(BO)
      assert.equal(link(16806), inTrade(1))
      wow.tradePut(2, 0, aSlot)
      local w = T.State().warnings
      assert.same({ a, true }, { w[1].id, w[1].partnerOwed })
      assert.equal(1, #w)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.same({ "delivered", "owed" }, { state(b), state(a) })
      assert.same({ "award", "award", "confirm" }, types())
    end)
  end)

  describe("the open trade's state", function()
    it("is nil with no trade open, and tells listeners when it changes", function()
      assert.is_nil(T.State())
      local heard = 0
      T.OnChange(function() heard = heard + 1 end)
      owed(ANA)
      wow.openTrade(ANA)
      local before = heard
      assert.is_true(before > 0)
      wow.tradePut(1, nil)
      assert.equal(before + 1, heard)
      wow.tradeAccept(1, 0)
      assert.equal(before + 2, heard)
      wow.closeTrade(false)
      assert.equal(before + 3, heard)
      assert.is_nil(T.State())
    end)
  end)

  describe("what reaches the site", function()
    local function traded()
      local a = owed(ANA)
      wow.openTrade(ANA)
      wow.tradeAccept(1, 0)
      wow.closeTrade(true)
      complete()
      assert.equal("delivered", state(a))
      return R.Ops(RAID)
    end

    it("shows a trade's confirm in Awards out, in the unchanged format", function()
      local ops = traded()
      local text, count = ns.Sync.CopyOut(RAID)
      assert.equal(2, count)
      local want = { "BFOUT1;" .. RAID .. ";SMC001;staging" }
      for _, op in ipairs(ops) do want[#want + 1] = ns.OpText.Encode(op) end
      want[#want + 1] = "E;2"
      assert.equal(table.concat(want, "\n"), text)
    end)

    it("hands a trade's confirm to the officers and an officer's catch-up", function()
      local ops = traded()
      for _ = 1, 20 do wow.advance(1) end
      local sent = {}
      for _, m in ipairs(wow.addonMessages) do
        local chunk = ns.Sync.ParseChunk(m.text)
        if chunk then sent[#sent + 1] = assert(ns.OpText.Decode(chunk.piece)).id end
      end
      assert.same({ ops[1].id, ops[2].id }, sent)
      wow.addonMessages = {}
      ns.Hub.onCatchUp(BO, "r00001", RAID, { ops[1].id, ops[2].id })
      for _ = 1, 20 do wow.advance(1) end
      local got = {}
      for _, m in ipairs(wow.addonMessages) do
        local chunk = ns.Sync.ParseChunk(m.text)
        if chunk then got[#got + 1] = assert(ns.OpText.Decode(chunk.piece)).id end
      end
      assert.same({ ops[1].id, ops[2].id }, got)
    end)
  end)
end)
