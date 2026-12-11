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
  local function copy(id, guid) return { id = id, link = "[Item " .. id .. "]", guid = guid } end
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
  local function held()
    local id = record(1)
    assert(D.Take(id))
    bag(1, copy(1, "g1"))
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
end)
