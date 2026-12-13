local wow = require("spec.support.wow")

local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::|h[Item " .. id .. "]|h|r" end

local function tree()
  return {
    formatVersion = 1, raid = "raid00001", code = "MC0001", env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "luc", name = "Lucifron", trash = false, items = { 1, 2, 3 } } },
    reserves = {}, awards = {},
  }
end

describe("TakeAll", function()
  local ns, T, D

  local function slot(id, extra)
    local s = { link = link(id), name = "Item " .. id, quality = 4, sourceGuid = "c1",
      candidates = { "Ashla Brightwater", "Masterlooter" } }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
  end

  before_each(function()
    ns = wow.start()
    T, D = ns.TakeAll, ns.Drops
    wow.state.group = { "Masterlooter", "Ashla Brightwater" }
    wow.state.groupIsRaid = true
    wow.state.lootMethod = { "master", 0, 0 }
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(), "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid("raid00001"))
  end)

  local function drops(state)
    local ids = {}
    for _, d in ipairs(D.List(state)) do ids[#ids + 1] = d.item end
    return ids
  end

  it("gives every qualifying slot to the loot master, one at a time, and takes each drop", function()
    wow.openLoot({ slot(1), slot(2), slot(3, { quality = 1 }) })
    local done
    local run = assert(T.Run(function(r) done = r end))
    assert.same({ { slot = 1, candidate = 2 } }, wow.gives) -- the second in the list is the player
    assert.same({ "taken", "corpse" }, { D.List()[1].state, D.List()[2].state }) -- taken as given
    wow.fire("LOOT_SLOT_CLEARED", 1)
    assert.same({ "taken", "taken" }, { D.List()[1].state, D.List()[2].state })
    assert.same({ { slot = 1, candidate = 2 }, { slot = 2, candidate = 2 } }, wow.gives)
    assert.is_nil(done)
    wow.fire("LOOT_SLOT_CLEARED", 2)
    assert.equal(run, done)
    assert.same({ "taken", "taken" }, { run.items[1].status, run.items[2].status })
    assert.equal(2, #D.List()) -- the item below the threshold is not a drop
    wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" })
    wow.advance(1)
    assert.same({ 1 }, drops("held"))
  end)

  it("reports each failure with its reason and leaves the item on the corpse", function()
    wow.openLoot({ slot(1), slot(2), slot(3), slot(4) })
    local run = assert(T.Run())
    wow.uiError(_G.ERR_INV_FULL)
    wow.uiError(_G.ERR_ITEM_MAX_COUNT)
    wow.uiError("Something else went wrong.")
    wow.fire("LOOT_SLOT_CLEARED", 4)
    assert.is_true(run.done)
    assert.same({ "failed", "failed", "failed", "taken" },
      { run.items[1].status, run.items[2].status, run.items[3].status, run.items[4].status })
    assert.same({ "bags full", "unique item already held", "Something else went wrong." },
      { run.items[1].why, run.items[2].why, run.items[3].why })
    assert.same({ 1, 2, 3 }, drops("corpse"))
    assert.same({ 4 }, drops("taken"))
    local said = table.concat(wow.printed, "\n")
    assert.truthy(said:find("Took 1 of 4 items. 3 are still on the corpse: your bags are full, you can't"
      .. " carry more of that item and Something else went wrong.", 1, true))
    -- It can be tried again.
    assert(T.Run())
    assert.equal(5, #wow.gives)
  end)

  it("takes an item the game refused but then gave anyway, its copy told apart", function()
    wow.openLoot({ slot(1) })
    local run = assert(T.Run())
    wow.uiError(_G.ERR_INV_FULL)
    wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" })
    wow.fire("LOOT_SLOT_CLEARED", 1)
    wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
    wow.advance(ns.Tracking.confirmWait + 1)
    assert.equal("taken", run.items[1].status)
    assert.same({ 1 }, drops("held"))
  end)

  it("ends when the loot window closes or another corpse opens, leaving the rest on the corpse", function()
    wow.openLoot({ slot(1), slot(2) })
    local run = assert(T.Run())
    wow.closeLoot()
    assert.is_true(run.done)
    assert.equal("stopped: the loot window closed.", run.items[2].why)
    wow.openLoot({ slot(3, { sourceGuid = "c2" }), slot(4, { sourceGuid = "c2" }) })
    wow.advance(ns.Tracking.confirmWait + 1) -- the first give's wait runs out
    assert.equal(1, #wow.gives) -- nothing was given from the new corpse
    assert.same({ 1, 2 }, (function() local l = {} for _, d in ipairs(D.List("corpse")) do
      if d.corpse == "c1" then l[#l + 1] = d.item end end return l end)())
    local second = assert(T.Run())
    wow.openLoot({ slot(5, { sourceGuid = "c3" }) })
    assert.is_true(second.done)
    assert.equal(2, #wow.gives)
  end)

  it("still settles a give left unanswered by a closed run, after a new run starts", function()
    wow.openLoot({ slot(1) })
    local first = assert(T.Run())
    wow.closeLoot()
    assert.truthy(table.concat(wow.printed, "\n"):find(
      "Took 0 of 1 item from Lucifron. 1 is still on the corpse: the game didn't answer yet.", 1, true))
    wow.openLoot({ slot(2, { sourceGuid = "c2" }) })
    assert(T.Run())
    wow.advance(ns.Tracking.confirmWait + 1)
    assert.same({ "failed", "the game didn't confirm it" }, { first.items[1].status, first.items[1].why })
    assert.same({ 1, 2 }, drops("corpse"))
  end)

  it("does not give from a new corpse when the old run is advanced while it opens", function()
    wow.openLoot({ slot(1), slot(2) })
    local run = assert(T.Run())
    wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".") -- the line before the clear
    wow.openLoot({ slot(3, { sourceGuid = "c2" }), slot(4, { sourceGuid = "c2" }) })
    assert.equal(1, #wow.gives)
    assert.is_true(run.done)
    assert.same({ 2 }, (function() local l = {} for _, d in ipairs(D.List("corpse")) do
      if d.corpse == "c1" then l[#l + 1] = d.item end end return l end)())
  end)

  it("fails an item the game never answers, and counts a late answer", function()
    wow.openLoot({ slot(1) })
    local run = assert(T.Run())
    wow.advance(ns.Tracking.confirmWait + 1)
    assert.same({ "failed", "the game didn't confirm it" }, { run.items[1].status, run.items[1].why })
    assert.same({ 1 }, drops("corpse"))
    wow.fire("LOOT_SLOT_CLEARED", 1)
    wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
    assert.equal("taken", run.items[1].status)
    assert.same({ 1 }, drops("taken"))
  end)

  it("fails an item whose slot is empty or has no place for the loot master", function()
    wow.openLoot({ slot(1, { candidates = { "Ashla Brightwater" } }) })
    local run = assert(T.Run())
    assert.same({ "failed", "couldn't assign" }, { run.items[1].status, run.items[1].why })
    assert.same({}, wow.gives)
  end)

  it("fails an assignment error from the game per item, leaving it on the corpse", function()
    wow.openLoot({ slot(1) })
    local run = assert(T.Run())
    wow.uiError(_G.ERR_LOOT_CANT_LOOT_THAT_NOW)
    assert.same({ "failed", "couldn't assign" }, { run.items[1].status, run.items[1].why })
    assert.same({ 1 }, drops("corpse"))
  end)

  it("reads the bags before the copy can arrive, whichever comes first", function()
    wow.openLoot({ slot(1) })
    assert(T.Run())
    wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" }) -- the copy arrives before the slot clears
    wow.fire("LOOT_SLOT_CLEARED", 1)
    wow.advance(1)
    assert.same({ 1 }, drops("held"))
  end)

  it("keeps each identical copy's own drop through a partial take and a retry", function()
    wow.openLoot({ slot(1), slot(1) })
    assert(T.Run())
    wow.fire("LOOT_SLOT_CLEARED", 1)
    wow.uiError(_G.ERR_INV_FULL)
    wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" })
    wow.advance(1)
    wow.closeLoot()
    wow.openLoot({ { link = link(1), name = "Item 1", quality = 4, sourceGuid = "c1",
      candidates = { "Ashla Brightwater", "Masterlooter" } } })
    assert(T.Run())
    wow.fire("LOOT_SLOT_CLEARED", 1)
    wow.setBag(0, 2, { id = 1, link = link(1), guid = "g2" })
    wow.advance(1)
    assert.same({ "held", "held" }, { D.List()[1].state, D.List()[2].state })
    assert.same({ "g1", "g2" }, { D.List()[1].copy, D.List()[2].copy })
  end)

  it("checks again before each give: a boss fight stops the rest, each left on the corpse", function()
    wow.openLoot({ slot(1), slot(2) })
    local run = assert(T.Run())
    wow.bossFight(true)
    wow.fire("LOOT_SLOT_CLEARED", 1)
    assert.equal(1, #wow.gives)
    assert.is_true(run.done)
    assert.same({ "taken", "failed" }, { run.items[1].status, run.items[2].status })
    assert.same({ "stopped: a boss fight is on." }, { run.items[2].why })
    assert.same({ 2 }, drops("corpse"))
  end)

  describe("refuses, giving nothing", function()
    local function refused(reason)
      local before = #wow.gives
      local run, why = T.Run()
      assert.is_nil(run)
      assert.equal(reason, why)
      assert.equal(before, #wow.gives)
      assert.truthy(select(2, T.Refusal()))
    end

    it("when it is not a guild run", function()
      ns.Selection.ChooseOff()
      wow.openLoot({ slot(1) })
      refused("quiet")
      assert.same({}, D.List())
    end)

    it("in a boss fight", function()
      wow.openLoot({ slot(1) })
      wow.bossFight(true)
      refused("boss fight")
    end)

    it("with master loot off", function()
      wow.state.lootMethod = { "group", 0, 0 }
      wow.openLoot({ slot(1) })
      refused("no master loot")
    end)

    it("for a player who is not the loot master", function()
      wow.state.lootMethod = { "master", 2, 2 }
      wow.openLoot({ slot(1) })
      refused("not loot master")
    end)

    it("with nothing at the threshold, and while a run is going", function()
      wow.openLoot({ slot(1, { quality = 1 }) })
      refused("nothing")
      wow.openLoot({ slot(1) })
      assert(T.Run())
      refused("busy")
    end)
  end)

  describe("by itself", function()
    it("runs on opening a corpse only when turned on, as the loot master, outside a boss fight", function()
      wow.openLoot({ slot(1) })
      assert.same({}, wow.gives) -- off by default
      ns.db.takeAllAuto = true
      wow.closeLoot()
      wow.openLoot({ slot(1) })
      assert.equal(1, #wow.gives)
      wow.closeLoot()
      wow.state.lootMethod = { "master", 2, 2 }
      wow.openLoot({ slot(1) })
      assert.equal(1, #wow.gives)
      wow.state.lootMethod = { "master", 0, 0 }
      wow.bossFight(true)
      wow.openLoot({ slot(2) })
      assert.equal(1, #wow.gives)
    end)
  end)

  describe("by hand", function()
    it("makes an item the loot master loots themself a taken drop, then held", function()
      wow.openLoot({ slot(1) })
      assert.same({ 1 }, drops("corpse")) -- seen on opening
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      assert.same({ 1 }, drops("taken"))
      wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" })
      wow.advance(1)
      assert.same({ 1 }, drops("held"))
    end)

    it("takes each of two identical copies looted by hand as its own drop", function()
      wow.openLoot({ slot(1), slot(1) })
      for n = 1, 2 do
        wow.fire("LOOT_SLOT_CLEARED", n)
        wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      end
      assert.same({ "taken", "taken" }, { D.List()[1].state, D.List()[2].state })
    end)

    it("is held when its copy reaches the bags before the loot line", function()
      wow.openLoot({ slot(1) })
      wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      wow.advance(1)
      assert.same({ 1 }, drops("held"))
    end)

    it("still takes it when the loot line comes after the window closes, or another opens", function()
      wow.openLoot({ slot(1) })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.closeLoot()
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" })
      wow.advance(1)
      assert.same({ 1 }, drops("held"))
      wow.openLoot({ slot(2, { sourceGuid = "c2" }) })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.openLoot({ slot(3, { sourceGuid = "c3" }) })
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(2) .. ".")
      assert.same({ 2 }, drops("taken"))
      assert.same({ 3 }, drops("corpse"))
    end)

    it("is held when its bag check finished before the loot line came", function()
      wow.openLoot({ slot(1) })
      wow.setBag(0, 1, { id = 1, link = link(1), guid = "g1" })
      wow.advance(1)
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      wow.advance(10)
      assert.same({ 1 }, drops("held"))
    end)

    it("takes the corpse whose slot cleared, not a new corpse's identical item", function()
      wow.openLoot({ slot(1) })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.closeLoot()
      wow.openLoot({ slot(1, { sourceGuid = "c2" }) })
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      local list = D.List()
      assert.same({ "c1", "taken", "c2", "corpse" },
        { list[1].corpse, list[1].state, list[2].corpse, list[2].state })
    end)

    it("does not match a later copy to an item already given to someone else", function()
      wow.openLoot({ slot(1) })
      ns.Tracking.Give(1, 1) -- to Ashla
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "Ashla Brightwater receives loot: " .. link(1) .. ".")
      wow.closeLoot()
      wow.advance(0.1)
      wow.openLoot({ slot(1, { sourceGuid = "c2" }) })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      local list = D.List()
      assert.same({ "c1", "corpse", "c2", "taken" },
        { list[1].corpse, list[1].state, list[2].corpse, list[2].state })
    end)

    it("does not match a later copy to an item given away from the game's own menu", function()
      wow.openLoot({ slot(1) })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "Ashla receives loot: " .. link(1) .. ".")
      wow.closeLoot()
      wow.openLoot({ slot(1, { sourceGuid = "c2" }) })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      local list = D.List()
      assert.same({ "corpse", "taken" }, { list[1].state, list[2].state })
    end)

    it("does not match a later copy to an item whose hand-out to someone else was confirmed late", function()
      wow.openLoot({ slot(1) })
      ns.Tracking.Give(1, 1) -- to Ashla
      wow.advance(ns.Tracking.confirmWait + 1)
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "Ashla Brightwater receives loot: " .. link(1) .. ".")
      wow.closeLoot()
      wow.openLoot({ slot(1, { sourceGuid = "c2" }) })
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1) .. ".")
      local list = D.List()
      assert.same({ "corpse", "taken" }, { list[1].state, list[2].state })
    end)

    it("leaves an item given to someone else on the corpse", function()
      wow.openLoot({ slot(1) })
      ns.Tracking.Give(1, 1)
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "Ashla receives loot: " .. link(1) .. ".")
      assert.same({ 1 }, drops("corpse"))
    end)
  end)

  describe("in practice", function()
    it("takes a Test drop's items the same way, marked practice, with no refusal for the run", function()
      ns.db.practice = true
      ns.Selection.ChooseOff()
      assert(ns.TestDrop.Open())
      local sent = #wow.sent
      local run = assert(T.Run())
      wow.advance(ns.TestDrop.confirmAfter + 1)
      assert.is_true(run.done)
      assert.equal("taken", run.items[1].status)
      local list = D.List()
      assert.same({ true, "taken" }, { list[1].practice, list[1].state })
      assert.equal(sent, #wow.sent)
    end)

    it("still refuses a Test drop in a boss fight", function()
      ns.db.practice = true
      assert(ns.TestDrop.Open())
      wow.bossFight(true)
      assert.same({ nil, "boss fight" }, { T.Run() })
    end)
  end)

  describe("its settings (#297)", function()
    it("read as on when unset and off when false, each kept in the saved data", function()
      assert.is_true(T.Auto())
      assert.is_true(T.OpenAfter())
      T.SetAuto(false)
      T.SetOpenAfter(false)
      assert.is_false(ns.db.takeAllAuto)
      assert.is_false(ns.db.takeAllOpen)
      assert.is_false(T.Auto())
      assert.is_false(T.OpenAfter())
      T.SetAuto(true)
      assert.is_true(T.Auto())
      assert.is_false(T.OpenAfter())
    end)

    it("runs by itself on opening a corpse with nothing saved, still only when its checks pass", function()
      wow.state.takeAllDefault = true
      wow.openLoot({ slot(1) })
      assert.equal(1, #wow.gives)
      wow.closeLoot()
      wow.state.lootMethod = { "group", 0, 0 }
      wow.openLoot({ slot(2) })
      assert.equal(1, #wow.gives)
      wow.closeLoot()
      wow.state.lootMethod = { "master", 0, 0 }
      wow.bossFight(true)
      wow.openLoot({ slot(3) })
      assert.equal(1, #wow.gives)
    end)

    it("stays off when saved as false", function()
      ns.db.takeAllAuto = false
      wow.openLoot({ slot(1) })
      assert.same({}, wow.gives)
    end)
  end)

  describe("what a run says and opens (#297)", function()
    local function took(n)
      for i = 1, n do wow.fire("LOOT_SLOT_CLEARED", i) end
    end

    it("says the done line, opens the window on Loot, Drops, and keeps the note until OK", function()
      ns.Loot.SelectTab("awards")
      wow.openLoot({ slot(1), slot(2) })
      assert(T.Run())
      took(2)
      local said = table.concat(wow.printed, "\n")
      assert.truthy(said:find("Took 2 items from Lucifron. The window is open to award them.", 1, true))
      assert.is_true(ns.Window.frame:IsShown())
      assert.equal("loot", ns.Window.Section())
      assert.equal("drops", ns.Loot.Tab())
      local r = T.Result()
      assert.equal("done", r.kind)
      assert.equal("Took 2 items from Lucifron. Award them here, or close this window and award them later.",
        T.Words(r).note)
      T.Dismiss()
      assert.is_nil(T.Result())
    end)

    it("leaves the window shut and the line short when opening it is turned off", function()
      T.SetOpenAfter(false)
      wow.openLoot({ slot(1) })
      assert(T.Run())
      took(1)
      local said = table.concat(wow.printed, "\n")
      assert.truthy(said:find("Took 1 item from Lucifron.", 1, true))
      assert.is_nil(said:find("window is open", 1, true))
      assert.is_true(not ns.Window.frame or not ns.Window.frame:IsShown())
      assert.equal("done", T.Result().kind)
    end)

    it("says what a failure left and why, naming bags full in its note and short words", function()
      wow.openLoot({ slot(1), slot(2), slot(3) })
      assert(T.Run())
      took(1)
      wow.uiError(_G.ERR_INV_FULL)
      wow.uiError(_G.ERR_INV_FULL)
      local r = T.Result()
      assert.equal("failed", r.kind)
      local words = T.Words(r)
      assert.equal("Took 1 of 3 items from Lucifron. 2 are still on the corpse: your bags are full."
        .. " Make room, then choose Take all again.", words.note)
      assert.equal("2 left: bags full", words.short)
      assert.equal("Your bags are full. Make room, then Take all again.", words.help)
      assert.truthy(table.concat(wow.printed, "\n"):find(
        "Took 1 of 3 items from Lucifron. 2 are still on the corpse: your bags are full.", 1, true))
    end)

    it("drops a failure's note once its copies are off the open corpse, and a new run replaces it", function()
      wow.openLoot({ slot(1), slot(2) })
      assert(T.Run())
      wow.uiError(_G.ERR_INV_FULL)
      wow.uiError(_G.ERR_INV_FULL)
      assert.equal("failed", T.Result().kind)
      wow.openLoot({ slot(5, { sourceGuid = "c7" }) })
      assert.is_nil(T.Result())
    end)

    it("counts what is still left as copies leave the corpse, and never brings a note back", function()
      wow.openLoot({ slot(1), slot(2) })
      assert(T.Run())
      wow.uiError(_G.ERR_INV_FULL)
      wow.uiError(_G.ERR_INV_FULL)
      assert.equal(2, T.Result().left)
      table.remove(wow.state.loot, 1) -- one is looted by hand
      wow.fire("LOOT_SLOT_CLEARED", 1)
      assert.equal(1, T.Result().left)
      assert.equal("1 left: bags full", T.Words(T.Result()).short)
      table.remove(wow.state.loot, 1)
      wow.fire("LOOT_SLOT_CLEARED", 1)
      assert.is_nil(T.Result())
      wow.closeLoot() -- the window shuts: the old failure does not return
      assert.is_nil(T.Result())
    end)

    it("says every reason a run's copies failed for", function()
      wow.openLoot({ slot(1), slot(2) })
      assert(T.Run())
      wow.uiError(_G.ERR_INV_FULL)
      wow.uiError(_G.ERR_ITEM_MAX_COUNT)
      local words = T.Words(T.Result())
      assert.equal("2 left: bags full and unique item already held", words.short)
      assert.equal("Your bags are full and you can't carry more of that item. Then Take all again.",
        words.help)
    end)
  end)
end)
