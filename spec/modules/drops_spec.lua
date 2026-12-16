local wow = require("spec.support.wow")

local function tree(id)
  return {
    formatVersion = 1, raid = id, code = "MC0001", env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = {
      { id = "luc", name = "Lucifron", trash = false, items = { 1, 3 } },
      { id = "mag", name = "Magmadar", trash = false, items = { 2, 3 } },
    },
    reserves = {}, awards = {},
  }
end

describe("Drops", function()
  local ns, D

  local function choose()
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree("raid00001"), "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid("raid00001"))
  end
  local TRADE = "You may trade this item with players that were also eligible to loot this item"
    .. " for the next %s."
  local function copy(id, guid, extra)
    local c = { id = id, link = "[Item " .. id .. "]", guid = guid }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
  end
  -- Puts a copy in the backpack and lets the bag check run.
  local function bag(slot, item)
    wow.setBag(0, slot, item)
    wow.advance(1)
  end
  local function record(item, corpse, index)
    return assert(D.Record({ item = item, link = "[Item " .. item .. "]", corpse = corpse or "c1",
      index = index }))
  end
  local function state(id) return D.Get(id).state end
  -- A held drop of item 1, in backpack slot 1 as copy g1.
  local function held(extra)
    local id = record(1)
    assert(D.Take(id))
    bag(1, copy(1, "g1", extra))
    assert.equal("held", state(id))
    return id
  end
  -- A new session with this session's saved data and the bags as they are; then the login.
  local function reload(change)
    local saved, bags = BureaucracyForeverDB, wow.state.bags
    ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
    D = ns.Drops
    wow.state.bags = bags
    if change then change() end
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
  end

  before_each(function()
    ns = wow.start()
    D = ns.Drops
  end)

  describe("moves", function()
    it("goes from the corpse to delivered, each move made once", function()
      choose()
      local id = record(3, "c1")
      local drop = D.Get(id)
      assert.same({ "corpse", "raid00001", 1792000000 }, { drop.state, drop.raid, drop.seen })
      assert.is_true(D.Take(id))
      assert.equal("taken", state(id))
      assert.same({ true, "already" }, { D.Take(id) })
      bag(1, copy(3, "g1"))
      drop = D.Get(id)
      assert.same({ "held", "g1", 0, 1 }, { drop.state, drop.copy, drop.bag, drop.slot })
      assert.equal(id, D.Find("g1"))
      assert.is_true(D.Award(id, "aw-key00001", "Ana Vale"))
      assert.same({ true, "already" }, { D.Award(id, "aw-key00001", "Ana Vale") })
      assert.same({ "owed", "aw-key00001", "Ana Vale" }, { state(id), D.Get(id).key, D.Get(id).char })
      assert.same({ id }, { D.Owed()[1].id })
      assert.is_true(D.Deliver(id))
      assert.same({ true, "already" }, { D.Deliver(id) })
      assert.equal("delivered", state(id))
      assert.same({}, D.Owed())
      assert.is_nil(D.Find("g1"))
    end)

    it("refuses moves the drop's state doesn't allow", function()
      local id = record(1)
      assert.same({ nil, "refused" }, { D.Award(id, "aw-key00001", "Ana Vale") })
      assert.same({ nil, "refused" }, { D.Deliver(id) })
      assert(D.Take(id))
      assert.same({ nil, "refused" }, { D.Award(id, "aw-key00001", "Ana Vale") })
      bag(1, copy(1, "g1"))
      assert.same({ nil, "refused" }, { D.Deliver(id) }) -- held, never awarded
      assert.same({ true, "already" }, { D.Unaward(id, "aw-key00001") })
      assert(D.Award(id, "aw-key00001", "Ana Vale"))
      assert.same({ nil, "refused" }, { D.Award(id, "aw-key00002", "Bo Reed") })
      assert.same({ nil, "refused" }, { D.Unaward(id, "aw-key00002") })
      assert.is_true(D.Unaward(id, "aw-key00001"))
      assert.same({ "held" }, { state(id), D.Get(id).key })
      assert.same({ nil, "unknown" }, { D.Take("dr-99") })
      assert.same({ nil, "unknown" }, { D.Deliver("dr-99") })
      assert.is_nil(D.Get("dr-99"))
    end)

    it("records a corpse's copy once, and nothing on a run that is not a guild run", function()
      choose()
      local id = record(3, "c1", 1)
      assert.same({ id, "already" }, { D.Record({ item = 3, corpse = "c1", index = 1 }) })
      assert.not_equal(id, record(3, "c1", 2))
      assert.same({ nil, "item" }, { D.Record({ corpse = "c1" }) })
      ns.Selection.ChooseOff()
      assert.same({ nil, "quiet" }, { D.Record({ item = 3, corpse = "c2" }) })
      assert.equal(2, #D.List())
    end)

    it("suggests the boss from the kills, as awards do", function()
      choose()
      assert.equal("luc", D.Get(record(1, "c0")).boss)
      wow.fire("ENCOUNTER_END", 2, "Magmadar", 0, 5, 1)
      wow.openLoot({ { link = "[Item 3]", quality = 4, sourceGuid = "c1" } })
      wow.closeLoot()
      assert.equal("mag", D.Get(record(3, "c1")).boss)
    end)
  end)

  describe("copies", function()
    it("keeps two copies of one item apart by their own ids", function()
      local a, b = record(1, "c1", 1), record(1, "c1", 2)
      assert(D.Take(a))
      assert(D.Take(b))
      wow.setBag(0, 1, copy(1, "g1"))
      bag(2, copy(1, "g2"))
      assert.same({ "held", "g1" }, { state(a), D.Get(a).copy })
      assert.same({ "held", "g2" }, { state(b), D.Get(b).copy })
    end)

    it("doesn't take a copy that was in the bags before", function()
      bag(1, copy(1, "old"))
      local id = record(1)
      assert(D.Take(id))
      wow.advance(1)
      assert.equal("taken", state(id))
      bag(2, copy(1, "g1"))
      assert.same({ "held", "g1" }, { state(id), D.Get(id).copy })
    end)

    it("gives a later take the copy it saw arrive, when two arrive at once", function()
      local a, b = record(1, "c1"), record(1, "c2")
      assert(D.Take(a))
      wow.setBag(0, 1, copy(1, "g1")) -- a's copy arrives before b is taken
      assert(D.Take(b))
      bag(2, copy(1, "g2"))
      assert.same({ "g1", "g2" }, { D.Get(a).copy, D.Get(b).copy })
    end)

    it("leaves both unresolved when a new copy could be either corpse's", function()
      local a, b = record(1, "c1"), record(1, "c2")
      assert(D.Take(a))
      assert(D.Take(b))
      bag(1, copy(1, "g1"))
      assert.same({ "unresolved", "unresolved" }, { state(a), state(b) })
      assert.equal("a copy another take could own", D.Get(b).why)
    end)

    it("leaves a drop taken with the bags unread unresolved once a copy turns up", function()
      bag(1, copy(1, "old"))
      local id = record(1)
      wow.state.bagsUnread = true
      assert(D.Take(id))
      wow.state.bagsUnread = false
      wow.fire("BAG_UPDATE", 0)
      wow.advance(1)
      assert.same({ "unresolved", "bags not fully read when taken" }, { state(id), D.Get(id).why })
    end)

    it("lets no later take claim a copy an unresolved take may own", function()
      local a, b = record(1, "c1"), record(1, "c2")
      assert(D.Take(a))
      assert(D.Take(b))
      bag(1, copy(1, "g1")) -- a's copy, which either could own
      assert.same({ "unresolved", "unresolved" }, { state(a), state(b) })
      local c = record(1, "c3")
      assert(D.Take(c))
      bag(2, copy(1, "g2")) -- b's late copy
      assert.same({ "unresolved", "a copy another take could own" }, { state(c), D.Get(c).why })
      assert.is_nil(D.Find("g2"))
    end)

    it("leaves a take unresolved when a copy already in the bags had no id", function()
      bag(1, copy(1, nil))
      local id = record(1)
      assert(D.Take(id))
      wow.state.bags[0][1].guid = "old" -- its id reads now
      wow.fire("BAG_UPDATE", 0)
      wow.advance(1)
      assert.same({ "unresolved", "bags not fully read when taken" }, { state(id), D.Get(id).why })
      assert.is_nil(D.Find("old"))
    end)

    it("leaves both unresolved when two copies show the same id", function()
      local a, b = record(1, "c1", 1), record(1, "c1", 2)
      assert(D.Take(a))
      assert(D.Take(b))
      wow.setBag(0, 1, copy(1, "same"))
      bag(2, copy(1, "same"))
      assert.same({ "unresolved", "unresolved" }, { state(a), state(b) })
      assert.equal("copies share an id or have none", D.Get(a).why)
    end)

    it("leaves a drop unresolved when its copy has no id, until the loot master picks one", function()
      local id = record(1)
      assert(D.Take(id))
      bag(1, copy(1, nil))
      assert.equal("unresolved", state(id))
      assert.same({ nil, "refused" }, { D.Pick(id, "g9") }) -- not in the bags
      bag(1, copy(1, "g1"))
      assert.equal("unresolved", state(id)) -- found again, but never guessed
      assert.is_true(D.Pick(id, "g1"))
      assert.same({ "held", "g1" }, { state(id), D.Get(id).copy })
      assert.same({ true, "already" }, { D.Pick(id, "g1") })
    end)

    it("leaves drops unresolved when more new copies arrive than were taken", function()
      local id = record(1)
      assert(D.Take(id))
      wow.setBag(0, 1, copy(1, "g1"))
      bag(2, copy(1, "g2"))
      assert.equal("unresolved", state(id))
      assert.equal("more copies than drops", D.Get(id).why)
    end)

    it("refuses a pick of another drop's copy or another item", function()
      local a = held()
      local b = record(1, "c2")
      assert(D.Take(b))
      bag(2, copy(2, "g2"))
      assert.equal("taken", state(b))
      assert.same({ nil, "refused" }, { D.Pick(b, "g1") })
      assert.same({ nil, "refused" }, { D.Pick(b, "g2") })
      assert.same({ nil, "refused" }, { D.Pick(a, "g2") })
    end)

    it("makes a held copy unresolved when another copy shows its id", function()
      local id = held()
      bag(2, copy(1, "g1"))
      assert.same({ "unresolved", "copies share an id" }, { state(id), D.Get(id).why })
    end)
  end)

  describe("the bags", function()
    it("keeps a held copy that moved to another bag, at its new place", function()
      local id = held()
      wow.state.bags[0][1] = nil
      wow.setBag(1, 3, copy(1, "g1"))
      wow.advance(1)
      assert.same({ "held", 1, 3 }, { state(id), D.Get(id).bag, D.Get(id).slot })
    end)

    it("makes a held copy gone from the bags unresolved; an awarded one can still be delivered", function()
      local id = held()
      assert(D.Award(id, "aw-key00001", "Ana Vale"))
      bag(1, nil)
      assert.same({ "unresolved", "not in the bags" }, { state(id), D.Get(id).why })
      assert.is_true(D.Unaward(id, "aw-key00001")) -- an award undone stays undone
      assert.same({ "unresolved" }, { state(id), D.Get(id).key })
      assert.same({ nil, "refused" }, { D.Deliver(id) })
      assert(D.Pick(id, "g1") == nil)
      bag(1, copy(1, "g1"))
      assert.is_true(D.Pick(id, "g1"))
      assert.equal("held", state(id))
      assert(D.Award(id, "aw-key00001", "Ana Vale"))
      bag(1, nil)
      assert.is_true(D.Deliver(id)) -- a trade can empty the bag before it is reported
      assert.equal("delivered", state(id))
    end)

    it("awards an unresolved drop, which stays unresolved until its copy is picked (#223)", function()
      local id = held()
      bag(1, nil)
      assert.is_true(D.Award(id, "aw-key00001", "Ana Vale"))
      assert.same({ "unresolved", "aw-key00001" }, { state(id), D.Get(id).key })
      assert.same({ true, "already" }, { D.Award(id, "aw-key00001", "Ana Vale") })
      assert.same({ nil, "refused" }, { D.Award(id, "aw-key00002", "Bo Reed") })
      bag(1, copy(1, "g1"))
      assert.is_true(D.Pick(id, "g1"))
      assert.equal("owed", state(id))
    end)

    it("notes each reminder point once per award, cleared when the award is undone (#223)", function()
      local id = held()
      assert.same({ nil, "refused" }, { D.Remind(id, 1800) })
      assert(D.Award(id, "aw-key00001", "Ana Vale"))
      assert.is_true(D.Remind(id, 1800))
      assert.same({ true, "already" }, { D.Remind(id, 1800) })
      assert.same({ [1800] = true }, D.Get(id).reminded)
      assert(D.Unaward(id, "aw-key00001"))
      assert.is_nil(D.Get(id).reminded)
      assert.same({ nil, "unknown" }, { D.Remind("dr-99", 1800) })
    end)

    it("keeps every drop through /reload and logout", function()
      local a = held()
      assert(D.Award(a, "aw-key00001", "Ana Vale"))
      local b = record(2, "c2")
      local before = D.List()
      reload()
      assert.same(before, D.List())
      assert.equal("owed", state(a))
      assert.equal("corpse", state(b))
      assert.is_true(D.Take(b)) -- the moves go on after it
    end)

    it("makes a held copy missing from the bags at login unresolved", function()
      local a = held()
      local b = record(2, "c2")
      assert(D.Take(b))
      reload(function() wow.state.bags = { [0] = { size = 16 } } end)
      assert.same({ "unresolved", "unresolved" }, { state(a), state(b) })
      assert.same({ "not in the bags", "not in the bags" }, { D.Get(a).why, D.Get(b).why })
    end)

    it("waits at login for bags that haven't loaded, then checks them", function()
      local id = held()
      reload(function() wow.state.bagsUnread = true end)
      assert.equal("held", state(id))
      wow.state.bagsUnread = false
      wow.setBag(0, 1, nil)
      wow.advance(1)
      assert.equal("unresolved", state(id))
    end)

    it("waits for a taken copy after a bag change, and gives up on it only at login", function()
      local id = record(1)
      assert(D.Take(id))
      bag(5, copy(9, "other"))
      assert.equal("taken", state(id))
      reload()
      assert.equal("unresolved", state(id))
    end)
  end)

  describe("the group at the kill", function()
    local function kill(name, id, success) wow.fire("ENCOUNTER_END", id or 1, name, 0, 5, success or 1) end
    local function kills() return (BureaucracyForeverDB.drops or {}).kills end

    before_each(function()
      choose()
      wow.state.player = "Mas Looter"
      wow.state.group = { "Mas Looter", "Ana Vale", "Bo Reed" }
      wow.state.groupIsRaid = true
    end)

    it("notes the names at a kill by raid and boss; the boss's drops know who was there", function()
      kill("Lucifron")
      wow.state.time = wow.state.time + 60
      assert.same({ at = 1792000000, names = { "Mas Looter", "Ana Vale", "Bo Reed" }, complete = true,
        size = 3 },
        kills().raid00001.luc)
      local id = record(1, "c1")
      assert.same({ at = 1792000000, names = { "Mas Looter", "Ana Vale", "Bo Reed" }, complete = true,
        size = 3 },
        D.Group(id))
      assert.is_true(D.AtKill(id, "Ana Vale"))
      assert.is_false(D.AtKill(id, "Cy Late"))
    end)

    it("changes nothing on a second end of the same kill", function()
      kill("Lucifron")
      wow.state.group = { "Mas Looter" }
      wow.state.time = wow.state.time + 60
      kill("Lucifron")
      assert.same({ "Mas Looter", "Ana Vale", "Bo Reed" }, kills().raid00001.luc.names)
      assert.equal(1792000000, kills().raid00001.luc.at)
    end)

    it("marks a capture with an unreadable name incomplete, so an absent name is unknown", function()
      wow.state.group = { "Mas Looter", wow.secret, "Unknown", "Bo" }
      kill("Lucifron")
      local id = record(1, "c1")
      local group = D.Group(id)
      -- The group's size is kept, so the loot list can say how many names it lacks (#229).
      assert.same({ { "Mas Looter", "Bo" }, false, 4 }, { group.names, group.complete, group.size })
      assert.is_true(D.AtKill(id, "Mas Looter"))
      assert.is_nil(D.AtKill(id, "Ana Vale"))
    end)

    it("reads a party's names", function()
      wow.state.groupIsRaid = false
      wow.state.group = { "Mas Looter", "Ana Vale" }
      kill("Lucifron")
      assert.same({ "Mas Looter", "Ana Vale" }, D.Group(record(1, "c1")).names)
    end)

    it("knows nothing with no kill noted, or a kill noted after the drop was seen", function()
      local early = record(1, "c0")
      assert.is_nil(D.Group(early))
      assert.is_nil(D.AtKill(early, "Ana Vale"))
      wow.state.time = wow.state.time + 60
      kill("Lucifron")
      assert.is_nil(D.Group(early))
    end)

    it("marks the capture incomplete when the player's own name is hidden", function()
      wow.state.groupIsRaid = false
      wow.state.group = { "Mas Looter", "Ana Vale" }
      local original = _G.UnitName
      _G.UnitName = function(unit)
        if unit == "player" then return wow.secret, "Looter" end
        return original(unit)
      end
      kill("Lucifron")
      _G.UnitName = original
      local entry = kills().raid00001.luc
      assert.same({ { "Ana Vale" }, false }, { entry.names, entry.complete })
    end)

    it("tells its hooks when a drop moves or the bags are checked (#229)", function()
      local calls = 0
      D.OnChange(function() calls = calls + 1 end)
      local id = record(1, "c1")
      assert.equal(1, calls)
      assert.is_true(D.Take(id))
      local taken = calls
      assert.is_true(taken > 1)
      wow.advance(1)
      assert.is_true(calls > taken) -- the bag check after the take
      taken = calls
      assert.is_true(D.Untake(id))
      assert.is_true(calls > taken)
    end)

    it("notes nothing for a failed kill or an unmatched boss", function()
      kill("Lucifron", 1, 0)
      kill("Nobody")
      assert.is_nil(BureaucracyForeverDB.drops)
    end)

    it("notes nothing on a run that is not a guild run", function()
      ns.Selection.ChooseOff()
      kill("Lucifron")
      assert.is_nil(BureaucracyForeverDB.drops)
    end)

    it("keeps the group through /reload", function()
      kill("Lucifron")
      local id = record(1, "c1")
      reload()
      assert.same({ "Mas Looter", "Ana Vale", "Bo Reed" }, D.Group(id).names)
    end)
  end)

  describe("trade time", function()
    it("reads the time left from the tooltip line, and counts it down to expired", function()
      local id = held({ trade = TRADE:format("1 hour 59 min") })
      assert.same({ "tradeable", 7140 }, { D.TimeLeft(id) })
      assert.equal(1792000000 + 7140, D.Get(id).tradeUntil)
      wow.state.time = wow.state.time + 7140
      assert.same({ "expired" }, { D.TimeLeft(id) })
    end)

    it("reads every unit, and the line by the game's line type", function()
      wow.setBag(0, 1, copy(1, "g1", { trade = TRADE:format("1 hr 2 mins 3 sec") }))
      assert.same({ "tradeable", 3723 }, { D.ReadTradeTime(0, 1) })
      _G.Enum.TooltipDataLineType = { TradeTimeRemaining = 20 }
      local original = _G.C_TooltipInfo.GetBagItem
      _G.C_TooltipInfo.GetBagItem = function()
        return { lines = { { leftText = "[Item 1]" }, { leftText = "Trade for 45 min", type = 20 } } }
      end
      assert.same({ "tradeable", 2700 }, { D.ReadTradeTime(0, 1) })
      _G.C_TooltipInfo.GetBagItem = original
      _G.Enum.TooltipDataLineType = nil
    end)

    it("resolves the game's plural codes in the trade line", function()
      local function read(time)
        wow.setBag(0, 1, copy(1, "g1", { trade = TRADE:format(time) }))
        return { D.ReadTradeTime(0, 1) }
      end
      assert.same({ "tradeable", 3 * 3600 + 58 * 60 }, read("3 |4hour:hrs; 58 min"))
      wow.setBag(0, 1, copy(1, "g1", {
        trade = TRADE:gsub("%%s%.$", "") .. "3 |4hour:hrs; 58 min (including time offline)." }))
      assert.same({ "tradeable", 3 * 3600 + 58 * 60 }, { D.ReadTradeTime(0, 1) })
      assert.same({ "tradeable", 3600 }, read("1 |4hour:hrs;"))
      assert.same({ "tradeable", 3600 + 58 * 60 }, read("1 |4hour:hrs; 58 |4min:mins;"))
      assert.same({ "tradeable", 58 * 60 }, read("58 |4min:mins;"))
      assert.same({ "tradeable", 2 * 3600 }, read("2 |4hour:hrs;"))
      assert.same({ "tradeable", 3 * 3600 + 58 * 60 }, read("3 hours 58 min"))
      assert.same({ "tradeable", 58 * 60 }, read("58 min"))
      assert.same({ "tradeable", 3600 }, read("1 hour"))
    end)

    it("reads a malformed plural code as missing, never a wrong time", function()
      local bad = { "3 |4hour 58 min", "3 |4hour:hrs 58 min", "3 |4hour;hrs; 58 min",
        "3 |4hour:; 58 min", "3 |4:hrs; 58 min", "3 |4fortnight:fortnights; 58 min" }
      for _, time in ipairs(bad) do
        wow.setBag(0, 1, copy(1, "g1", { trade = TRADE:format(time) }))
        assert.same({ "missing" }, { D.ReadTradeTime(0, 1) }, time)
      end
    end)

    it("says not tradeable with the line never seen, and expired once the line went", function()
      local id = held({ lines = { "Soulbound" } })
      assert.same({ "untradeable" }, { D.TimeLeft(id) })
      local other = record(2, "c2")
      assert(D.Take(other))
      bag(2, copy(2, "g2", { trade = TRADE:format("10 min") }))
      wow.state.bags[0][2].trade = nil
      assert.same({ "expired" }, { D.TimeLeft(other) })
      wow.state.noTooltip = true -- unreadable later, it is still expired, through a /reload too
      assert.same({ "expired" }, { D.TimeLeft(other) })
      reload()
      assert.same({ "expired" }, { D.TimeLeft(other) })
    end)

    it("says timer missing when the tooltip or its time can't be read, with no countdown", function()
      wow.state.noTooltip = true
      local id = held({ trade = TRADE:format("1 hour") })
      assert.same({ "missing" }, { D.TimeLeft(id) })
      wow.state.noTooltip = false
      wow.state.bags[0][1].trade = TRADE:format("soon")
      assert.same({ "missing" }, { D.TimeLeft(id) })
      assert.same({ "missing" }, { D.ReadTradeTime(0, 9) })
      wow.state.bags[0][1].trade = nil
      _G.C_TooltipInfo.GetBagItem = function() return { lines = {} } end
      assert.same({ "missing" }, { D.ReadTradeTime(0, 1) })
      assert.same({ "missing" }, { D.TimeLeft("dr-99") })
    end)

    it("says timer missing for a trade line whose text can't be read, and never expires the drop", function()
      local id = held({ trade = TRADE:format("1 hour") })
      assert.same({ "tradeable", 3600 }, { D.TimeLeft(id) })
      _G.Enum.TooltipDataLineType = { TradeTimeRemaining = 20 }
      _G.C_TooltipInfo.GetBagItem = function()
        return { lines = { { leftText = "[Item 1]" }, { type = 20 } } }
      end
      assert.same({ "missing" }, { D.ReadTradeTime(0, 1) })
      assert.same({ "tradeable", 3600 }, { D.TimeLeft(id) }) -- the earlier deadline stands
      _G.Enum.TooltipDataLineType = nil
    end)

    it("keeps the time it runs out through a /reload", function()
      local id = held({ trade = TRADE:format("1 hour") })
      reload(function()
        wow.state.time = wow.state.time + 600
        wow.state.noTooltip = true
      end)
      assert.same({ "tradeable", 3000 }, { D.TimeLeft(id) })
    end)
  end)

  describe("saved data", function()
    it("loads saved data from before this change unchanged, and adds no drops", function()
      local saved = {
        awards = { raid00001 = { { key = "aw-key00001", item = 3, char = "Ana Vale",
          state = "confirmed" } } },
        ops = { raid00001 = {} },
        attribution = { raid00001 = { kills = { luc = 1791999000 }, pulls = {}, corpses = {} } },
      }
      local function deep(t)
        local c = {}
        for k, v in pairs(t) do c[k] = type(v) == "table" and deep(v) or v end
        return c
      end
      local expected = deep(saved)
      ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      bag(1, copy(1, "g1"))
      assert.same(expected, BureaucracyForeverDB)
      assert.same({}, ns.Drops.List())
    end)

    it("loads drop records from #221, with no kills or trade time, unchanged", function()
      local drop = { id = "dr-1", n = 1, item = 1, link = "[Item 1]", corpse = "c1", index = 1,
        seen = 1791999000, state = "held", copy = "g1", bag = 0, slot = 1, raid = "raid00001", boss = "luc" }
      local saved = { drops = { next = 2, items = { ["dr-1"] = drop } } }
      wow.state.bags = { [0] = { size = 16, [1] = copy(1, "g1") } }
      ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
      wow.state.bags = { [0] = { size = 16, [1] = copy(1, "g1") } }
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      D = ns.Drops
      assert.is_nil(D.Group("dr-1"))
      assert.is_nil(D.AtKill("dr-1", "Ana Vale"))
      assert.is_nil(BureaucracyForeverDB.drops.kills)
      assert.same({ "untradeable" }, { D.TimeLeft("dr-1") })
      assert.same({ "held", "g1" }, { D.Get("dr-1").state, D.Get("dr-1").copy })
    end)

    it("puts a taken drop back on the corpse, unless its copy was found", function()
      choose()
      local id = record(1)
      assert.same({ true, "already" }, { D.Untake(id) })
      assert(D.Take(id))
      assert.is_true(D.Untake(id))
      assert.same({ "corpse", nil, true }, { state(id), D.Get(id).taken, D.Get(id).marked })
      assert(D.Take(id))
      bag(1, copy(1, "g1"))
      assert.same({ nil, "refused" }, { D.Untake(id) })
      assert.same({ nil, "unknown" }, { D.Untake("dr-99") })
    end)

    it("notes the bags before a take, so a copy that comes first is still new", function()
      choose()
      local id = record(1)
      assert.is_true(D.Mark(id))
      bag(1, copy(1, "g1")) -- the copy arrives before the take
      assert(D.Take(id))
      wow.advance(1)
      bag(2, nil)
      assert.same({ "held", "g1" }, { state(id), D.Get(id).copy })
      assert.same({ nil, "refused" }, { D.Mark(id) })
      assert.same({ nil, "unknown" }, { D.Mark("dr-99") })
    end)

    it("marks drops in practice mode, and a Test drop's, practice, and sends nothing", function()
      choose()
      ns.db.practice = true
      local id = record(1, "c1")
      assert.same({ true, "raid00001" }, { D.Get(id).practice, D.Get(id).raid })
      assert(ns.TestDrop.Open())
      local test = record(ns.TestDrop.ITEM, "test-drop")
      assert.same({ true }, { D.Get(test).practice, D.Get(test).raid, D.Get(test).boss })
      ns.TestDrop.Close()
      ns.db.practice = nil
      assert.is_nil(D.Get(record(2, "c2")).practice)
      assert.same({}, wow.addonMessages)
      assert.same({}, wow.sent)
    end)
  end)
  describe("adding a copy the add-on didn't see (#386)", function()
    -- A tradeable copy of an epic item with its own id, in backpack slot n.
    local function loose(slot, item, guid, extra)
      local fields = { quality = 4, trade = TRADE:format("1 hour 52 min") }
      for k, v in pairs(extra or {}) do fields[k] = v end
      bag(slot, copy(item, guid, fields))
    end
    local function guids()
      local list = {}
      for _, c in ipairs(assert(D.Unseen())) do list[#list + 1] = c.guid end
      return list
    end

    before_each(function() choose() end)

    it("lists the tradeable copies at the threshold no drop holds, with their time left", function()
      loose(1, 3, "a1")
      local first = D.Unseen()[1]
      assert.same({ "a1", 3, "[Item 3]", 0, 1, 6720 },
        { first.guid, first.item, first.link, first.bag, first.slot, first.left })
      loose(2, 2, "low", { quality = 1 }) -- under the threshold (2)
      loose(3, 2, "bound", { trade = false }) -- no trade line: bound to the loot master
      loose(4, 2, nil) -- no id: it couldn't be told apart later
      loose(5, 2, "ran", { trade = TRADE:format("0 min") }) -- no time left
      wow.state.lootThreshold = 3
      loose(6, 2, "rare", { quality = 3 })
      assert.same({ "a1", "rare" }, guids())
      wow.state.lootThreshold = 4
      assert.same({ "a1" }, guids())
    end)

    it("leaves out a copy any drop holds, in every state, and one a take may yet own", function()
      local id = held({ quality = 4, trade = TRADE:format("1 hour") })
      assert.same({}, guids())
      assert(D.Award(id, "aw-key00001", "Ana Vale"))
      assert.same({}, guids())
      assert(D.Deliver(id))
      assert.same({}, guids())
      -- A take still looking for its copy may own a new one of its item, not one it saw before.
      loose(2, 2, "old")
      local taken = record(2, "c2")
      assert(D.Take(taken))
      assert.equal("taken", state(taken))
      assert.same({ "old" }, guids())
      loose(3, 2, "new")
      assert.same({ "held", "new" }, { state(taken), D.Get(taken).copy }) -- the take found it
      assert.same({ "old" }, guids())
    end)

    it("leaves out copies that share an id, and is nil when the bags can't be read", function()
      loose(1, 3, "same")
      loose(2, 3, "same")
      assert.same({}, guids())
      wow.state.bagsUnread = true
      assert.is_nil(D.Unseen())
      assert.same({ nil, "unread" }, { D.Adopt("same", "luc") })
    end)

    it("adds a held drop with the boss picked and the copy's id, once", function()
      loose(4, 3, "a1")
      wow.state.time = wow.state.time + 30
      local id = assert(D.Adopt("a1", "mag"))
      local drop = D.Get(id)
      assert.same({ "held", "raid00001", "mag", 3, "[Item 3]", "a1", 0, 4, "bags:a1", 1792000030 },
        { drop.state, drop.raid, drop.boss, drop.item, drop.link, drop.copy, drop.bag, drop.slot, drop.corpse,
          drop.seen })
      assert.equal(1792000030 + 6720, drop.tradeUntil)
      assert.equal(id, D.Find("a1"))
      assert.same({}, guids())
      assert.same({ nil, "already" }, { D.Adopt("a1", "mag") })
      assert.equal(1, #D.List())
      -- It moves through the rest like any held drop.
      assert(D.Award(id, "aw-key00001", "Ana Vale"))
      assert.equal("owed", state(id))
      assert.same({ id }, { D.Owed()[1].id })
    end)

    it("keeps two added copies of one item as two drops", function()
      loose(1, 3, "a1")
      loose(2, 3, "a2")
      local one, two = assert(D.Adopt("a1", "luc")), assert(D.Adopt("a2", "luc"))
      assert.are_not.equal(one, two)
      assert.same({ "a1", "a2" }, { D.Get(one).copy, D.Get(two).copy })
      assert.equal(2, #D.List("held"))
    end)

    it("finds a copy that moved by its id, and refuses one gone or no longer addable", function()
      loose(1, 3, "a1")
      loose(2, 3, "a2", { trade = TRADE:format("5 min") })
      assert.same({ "a1", "a2" }, guids())
      bag(1, nil)
      wow.setBag(1, 7, copy(3, "a1", { quality = 4, trade = TRADE:format("1 hour") }))
      wow.advance(1)
      local id = assert(D.Adopt("a1", "luc"))
      assert.same({ 1, 7 }, { D.Get(id).bag, D.Get(id).slot })
      wow.state.bags[0][2].trade = false -- the trade time ran out while the menu was open
      assert.same({ nil, "gone" }, { D.Adopt("a2", "luc") })
      assert.same({ nil, "gone" }, { D.Adopt("nope", "luc") })
      assert.equal(1, #D.List())
    end)

    it("adds nothing in practice mode, on a run that isn't a guild run, or with no raid", function()
      loose(1, 3, "a1")
      ns.db.practice = true
      assert.same({ nil, "practice" }, { D.Adopt("a1", "luc") })
      ns.db.practice = nil
      ns.Selection.ChooseOff()
      assert.same({ nil, "quiet" }, { D.Adopt("a1", "luc") })
      ns = wow.start()
      D = ns.Drops
      assert.same({ nil, "no raid" }, { D.Adopt("a1", "luc") })
      assert.same({}, D.List())
    end)

    it("knows no group at the kill for an added copy, and keeps it through a /reload", function()
      wow.state.player = "Mas Looter"
      wow.state.group = { "Mas Looter", "Ana Vale" }
      wow.state.groupIsRaid = true
      wow.fire("ENCOUNTER_END", 1, "Lucifron", 0, 5, 1)
      wow.state.time = wow.state.time + 60
      loose(1, 3, "a1")
      local id = assert(D.Adopt("a1", "luc"))
      assert.is_nil(D.Group(id))
      assert.is_nil(D.AtKill(id, "Ana Vale"))
      reload()
      assert.same({ "held", "a1" }, { state(id), D.Get(id).copy })
    end)
  end)
end)
