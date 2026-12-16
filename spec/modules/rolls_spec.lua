local wow = require("spec.support.wow")

local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[Item " .. id .. "]|h|r" end

local function holder(char, kind)
  return { user = char:lower():gsub("%s", ""), char = char, kind = kind, trial = false }
end

local function tree(reserves)
  return {
    formatVersion = 1, raid = "raid00001", code = "MC0001", env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "luc", name = "Lucifron", trash = false, items = { 1, 2, 3 } } },
    reserves = reserves, awards = {},
  }
end

describe("Rolls", function()
  local ns
  local OPEN_SUFFIX = ": /roll for main spec, /roll 99 for off spec"
  local function OPEN_LINE(id) return "Open roll for " .. link(id) .. OPEN_SUFFIX end
  local GROUP = { "Masterlooter", "Ashla Brightwater", "Doran Vale", "Bram Ironvein", "Mirel Stone" }

  -- Item 1: hard reserved by two; item 2: soft reserved by two; item 3: nobody.
  local function setup(reserves, group)
    ns = wow.start()
    wow.state.group = group or GROUP
    wow.state.groupIsRaid = true
    wow.state.lootMethod = { "master", 0, 0 }
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(reserves or {
      [1] = { holder("Ashla Brightwater", "HR"), holder("Doran Vale", "HR") },
      [2] = { holder("Bram Ironvein", "SR"), holder("Mirel Stone", "SR") },
    }), "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid("raid00001"))
    local items = {}
    for id = 1, 3 do
      items[id] = { id = id, link = link(id), quality = 4, sourceGuid = "corpse1",
        candidates = group or GROUP }
    end
    wow.openLoot(items)
    assert(ns.Popup.PickBoss("luc"))
  end

  local function call(slot)
    local result, why
    wow.click(function() result, why = ns.Rolls.Start(slot, slot) end)
    return result, why
  end

  local function roll(name, n, range)
    wow.fire("CHAT_MSG_SYSTEM", name .. " rolls " .. n .. " " .. (range or "(1-100)"))
  end

  local function reasons(result)
    local list = {}
    for _, e in ipairs(result.ignored) do list[#list + 1] = e.name .. ":" .. e.reason end
    return list
  end

  describe("the call", function()
    it("posts a raid warning for a hard reserve with leader rights (design Q7)", function()
      setup()
      wow.state.leader = true
      assert.is_truthy(call(1))
      local text = "Roll for " .. link(1) .. ": Ashla Brightwater and Doran Vale (hard reserve)"
      assert.are.same({ { text = text, channel = "RAID_WARNING" } }, wow.sent)
    end)

    it("posts a raid warning with assistant rights, and the soft reserve wording", function()
      setup()
      wow.state.assistant = true
      assert.is_truthy(call(2))
      assert.are.equal("Roll for " .. link(2) .. ": Bram Ironvein and Mirel Stone (soft reserve)",
        wow.sent[1].text)
      assert.are.equal("RAID_WARNING", wow.sent[1].channel)
    end)

    it("falls back to raid chat without rights", function()
      setup()
      assert.is_truthy(call(1))
      assert.are.equal("RAID", wow.sent[1].channel)
    end)

    it("calls an open roll", function()
      setup()
      assert.is_truthy(call(3))
      assert.are.equal(OPEN_LINE(3), wow.sent[1].text)
    end)

    it("calls an open roll instead on a roll-off row, when asked (#298)", function()
      setup()
      local result
      wow.click(function() result = ns.Rolls.Start(1, 1, nil, true) end)
      assert.are.equal("open", result.kind)
      assert.are.equal(OPEN_LINE(1), wow.sent[1].text)
      local _, why
      wow.click(function() _, why = ns.Rolls.Start(2, 2) end)
      assert.are.equal("another roll", why)
    end)

    it("says when it was called, and which roll-off reads rolls (#298)", function()
      setup()
      assert.is_nil(ns.Rolls.Reading())
      local before = time()
      local result = call(1)
      assert.are.equal(before, result.at)
      assert.are.equal("1:1", ns.Rolls.Reading())
      ns.Rolls.End(1, 1)
      assert.is_nil(ns.Rolls.Reading())
    end)

    it("starts with [Practice] in practice mode", function()
      setup()
      wow.slash("/bf practice")
      assert.is_truthy(call(3))
      -- The call itself depends on the made-up reserves; only the marker is fixed.
      assert.are.equal("[Practice] ", wow.sent[1].text:sub(1, 11))
      assert.is_truthy(wow.sent[1].text:find(link(3), 1, true))
    end)

    it("lists the names that fit, then 'and N more', on one line within 255 bytes", function()
      local names, group, holders = {}, { "Masterlooter" }, {}
      for i = 1, 14 do
        names[i] = "Longnamedplayer" .. string.char(64 + i) .. " Surname"
        group[#group + 1] = names[i]
        holders[i] = holder(names[i], "HR")
      end
      setup({ [1] = holders }, group)
      local result = call(1)
      local line = wow.sent[1].text
      assert.is_true(#line <= 255)
      assert.is_nil(line:find("\n"))
      assert.is_truthy(line:find(" and %d+ more %(hard reserve%)$"))
      assert.is_truthy(line:find(names[1], 1, true))
      assert.are.equal(14, result.total) -- the roll-off still waits for all of them
    end)

    it("posts nothing while the fight lock is on", function()
      setup()
      wow.bossFight(true)
      local result, why = call(1)
      assert.is_nil(result)
      assert.are.equal("fight", why)
      assert.are.same({}, wow.sent)
      assert.is_nil(ns.Rolls.Result(1, 1))
    end)

    it("refuses a row that is not a roll, or changed", function()
      setup({})
      assert.are.equal("not ready", select(2, call(9)))
      local _, why = ns.Rolls.Start(1, 99)
      assert.are.equal("changed", why)
    end)

    it("refuses a row that is not a roll", function()
      setup({ [1] = { holder("Ashla Brightwater", "HR") } })
      assert.are.equal("not a roll", select(2, call(1)))
    end)

    it("calls an open roll for a not confirmed row, given its award's key (#118)", function()
      setup({ [1] = { holder("Ashla Brightwater", "HR") } })
      local key
      wow.click(function() key = assert(ns.Popup.Give(1, 1, "Ashla Brightwater")).awardKey end)
      wow.advance(ns.Tracking.confirmWait)
      wow.sent = {}
      assert.are.equal("not a roll", select(2, call(1)))
      wow.click(function() assert.are.same({ nil, "changed" }, { ns.Rolls.Start(1, 1, "other") }) end)
      assert.are.same({}, wow.sent)
      local result
      wow.click(function() result = ns.Rolls.Start(1, 1, key) end)
      assert.are.same({ "open", key }, { result.kind, result.forKey })
      assert.are.equal(OPEN_LINE(1), wow.sent[1].text)
      assert.is_nil(ns.Rolls.Result(2, 2))
    end)
  end)

  describe("reading rolls", function()
    it("counts eligible rolls, shows waiting, and pre-selects the highest", function()
      setup()
      call(1)
      local r = ns.Rolls.Result(1, 1)
      assert.are.same({ { name = "Ashla Brightwater" }, { name = "Doran Vale" } }, r.entries)
      assert.are.equal(0, r.rolled)
      assert.are.equal(2, r.total)
      roll("Doran Vale", 40)
      r = ns.Rolls.Result(1, 1)
      assert.are.equal(1, r.rolled)
      assert.are.same({ { name = "Ashla Brightwater" }, { name = "Doran Vale", roll = 40 } }, r.entries)
      assert.are.equal("Doran Vale", r.winner)
      roll("Ashla Brightwater", 77)
      r = ns.Rolls.Result(1, 1)
      assert.are.equal(2, r.rolled)
      assert.are.equal("Ashla Brightwater", r.winner)
      assert.is_nil(r.tie)
      assert.is_false(r.hidden)
    end)

    it("lists a roll from someone not eligible with its reason", function()
      setup()
      call(1)
      roll("Mirel Stone", 99)
      local r = ns.Rolls.Result(1, 1)
      assert.are.same({ "Mirel Stone:not eligible" }, reasons(r))
      assert.is_nil(r.winner)
      assert.are.equal(0, r.rolled)
    end)

    it("counts the first of two rolls by one player", function()
      setup()
      call(1)
      roll("Doran Vale", 30)
      roll("Doran Vale", 95)
      local r = ns.Rolls.Result(1, 1)
      assert.are.same({ "Doran Vale:second roll, the first counts" }, reasons(r))
      assert.are.equal(30, r.entries[2].roll)
      assert.are.equal(1, r.rolled)
    end)

    it("ignores a roll typed before the call, and lists it", function()
      setup()
      roll("Doran Vale", 99)
      call(1)
      local r = ns.Rolls.Result(1, 1)
      assert.are.same({ "Doran Vale:rolled before the call" }, reasons(r))
      assert.are.equal(0, r.rolled)
      roll("Doran Vale", 10)
      assert.are.equal("Doran Vale", ns.Rolls.Result(1, 1).winner)
    end)

    describe("main spec and off spec on an open roll (#383)", function()
      local function open()
        setup()
        local r = call(3)
        assert.truthy(r)
        return r
      end

      it("keeps the call line for an open roll within the game's limit", function()
        local line = ns.Rolls.CallLine(link(3), "open")
        assert.is_true(#line <= 255)
        assert.are.equal(OPEN_LINE(3), line)
      end)

      it("lets a main spec roll beat a higher off spec roll", function()
        open()
        roll("Mirel Stone", 95, "(1-99)")
        roll("Masterlooter", 10)
        local r = ns.Rolls.Result(3, 3)
        assert.are.equal("Masterlooter", r.winner)
        assert.are.equal("MS", r.topSpec)
        assert.are.same({ "OS", "MS" }, { r.entries[1].spec, r.entries[2].spec })
      end)

      it("gives the highest main spec roll the win", function()
        open()
        roll("Mirel Stone", 30)
        roll("Masterlooter", 70)
        assert.are.equal("Masterlooter", ns.Rolls.Result(3, 3).winner)
      end)

      it("lets the highest off spec roll win when nobody rolled main spec", function()
        open()
        roll("Mirel Stone", 40, "(1-99)")
        roll("Masterlooter", 60, "(1-99)")
        local r = ns.Rolls.Result(3, 3)
        assert.are.equal("Masterlooter", r.winner)
        assert.are.equal("OS", r.topSpec)
      end)

      it("ties only within the top group and re-rolls the tied players in either range", function()
        open()
        roll("Mirel Stone", 50)
        roll("Masterlooter", 50)
        roll("Doran Vale", 99, "(1-99)")
        local r = ns.Rolls.Result(3, 3)
        assert.are.same({ "Mirel Stone", "Masterlooter" }, r.tie)
        wow.click(function() assert.truthy(ns.Rolls.Reroll(3, 3)) end)
        roll("Doran Vale", 80)
        roll("Mirel Stone", 20, "(1-99)")
        roll("Masterlooter", 15)
        r = ns.Rolls.Result(3, 3)
        assert.are.equal("Mirel Stone", r.winner)
        assert.are.same({ "Doran Vale:not in the tie" }, reasons(r))
        assert.are.same({ "MS", "MS" }, { r.entries[1].spec, r.entries[2].spec })
      end)

      it("counts the first roll, main or off spec, and ignores the second", function()
        open()
        roll("Mirel Stone", 20, "(1-99)")
        roll("Mirel Stone", 99)
        local r = ns.Rolls.Result(3, 3)
        assert.are.equal(1, r.rolled)
        assert.are.equal("OS", r.entries[1].spec)
        assert.are.same({ "Mirel Stone:second roll, the first counts" }, reasons(r))
      end)

      it("ignores any other range on an open roll", function()
        open()
        roll("Mirel Stone", 5, "(1-98)")
        roll("Masterlooter", 5, "(2-100)")
        assert.are.equal(0, ns.Rolls.Result(3, 3).rolled)
        assert.are.same({ "Mirel Stone:not a 1-100 or 1-99 roll", "Masterlooter:not a 1-100 or 1-99 roll" },
          reasons(ns.Rolls.Result(3, 3)))
      end)

      it("ignores a 1-99 roll on a reserve roll-off", function()
        setup({ [1] = { holder("Ashla Brightwater", "HR"), holder("Doran Vale", "HR") } })
        call(1)
        roll("Doran Vale", 50, "(1-99)")
        assert.are.equal(0, ns.Rolls.Result(1, 1).rolled)
        assert.are.same({ "Doran Vale:not a 1-100 roll" }, reasons(ns.Rolls.Result(1, 1)))
      end)
    end)

    it("ignores a roll that is not 1-100", function()
      setup()
      call(1)
      roll("Doran Vale", 500, "(1-1000)")
      roll("Ashla Brightwater", 3, "(5-100)")
      local r = ns.Rolls.Result(1, 1)
      assert.are.same({ "Doran Vale:not a 1-100 roll", "Ashla Brightwater:not a 1-100 roll" }, reasons(r))
      assert.are.equal(0, r.rolled)
    end)

    it("lets everyone count in an open roll", function()
      setup()
      call(3)
      roll("Mirel Stone", 12)
      roll("Masterlooter", 88)
      roll("Mirel Stone", 99)
      local r = ns.Rolls.Result(3, 3)
      assert.is_nil(r.total)
      assert.are.same({ { name = "Mirel Stone", roll = 12, spec = "MS" },
        { name = "Masterlooter", roll = 88, spec = "MS" } }, r.entries)
      assert.are.equal("Masterlooter", r.winner)
      assert.are.same({ "Mirel Stone:second roll, the first counts" }, reasons(r))
    end)

    it("matches a roll from a player with a realm in the name", function()
      setup()
      call(1)
      roll("Doran Vale-Realm", 50)
      assert.are.equal(1, ns.Rolls.Result(1, 1).rolled)
    end)

    it("ignores other system messages", function()
      setup()
      call(1)
      wow.fire("CHAT_MSG_SYSTEM", "Doran Vale has joined the raid group.")
      assert.are.equal(0, ns.Rolls.Result(1, 1).rolled)
      assert.are.same({}, ns.Rolls.Result(1, 1).ignored)
    end)

    it("stops reading once the game confirms the hand-out", function()
      setup()
      call(1)
      roll("Doran Vale", 50)
      ns.Tracking.Give(1, 3)
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "Doran Vale receives loot: " .. link(1) .. ".")
      roll("Ashla Brightwater", 90)
      local r = ns.Rolls.Result(1, 1)
      assert.are.equal("Doran Vale", r.winner)
      assert.are.equal(1, r.rolled)
    end)

    it("keeps one roll-off reading: a second row's call is refused until the first ends", function()
      setup()
      call(1)
      wow.sent = {}
      local result, why = call(2)
      assert.is_nil(result)
      assert.are.equal("another roll", why)
      assert.are.same({}, wow.sent)
      roll("Ashla Brightwater", 77)
      assert.are.equal(1, ns.Rolls.Result(1, 1).rolled)
      assert.is_truthy(call(1)) -- the same row may call again
      ns.Rolls.End(1, 1)
      assert.is_truthy(call(2))
      roll("Bram Ironvein", 5)
      assert.are.equal(1, ns.Rolls.Result(2, 2).rolled)
    end)

    it("frees the next call when the game gives up on a hand-out", function()
      setup()
      call(1)
      ns.Tracking.Give(1, 3)
      wow.advance(ns.Tracking.confirmWait) -- never confirmed
      assert.is_truthy(call(2))
    end)

    it("stops reading once the game confirms a hand-out it gave up on", function()
      setup()
      ns.Tracking.Give(1, 3)
      wow.advance(ns.Tracking.confirmWait)
      call(1)
      roll("Doran Vale", 50)
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "Doran Vale receives loot: " .. link(1) .. ".")
      roll("Ashla Brightwater", 90)
      assert.are.equal(1, ns.Rolls.Result(1, 1).rolled)
      assert.is_truthy(call(2))
    end)

    describe("the loot window closing (#177)", function()
      local function reopen(slots)
        local items = {}
        for i, id in ipairs(slots) do
          items[i] = { id = id, link = link(id), quality = 4, sourceGuid = "corpse1", candidates = GROUP }
        end
        wow.openLoot(items)
      end

      it("keeps counting rolls while it is shut, and shows them on reopening", function()
        setup()
        call(1)
        roll("Ashla Brightwater", 40)
        wow.closeLoot()
        roll("Doran Vale", 80)
        assert.are.equal(2, ns.Rolls.Result(1, 1).rolled)
        reopen({ 1, 2, 3 })
        local r = ns.Rolls.Result(1, 1)
        assert.are.same({ 2, "Doran Vale" }, { r.rolled, r.winner })
      end)

      it("follows its item to the slot it sits in when the corpse lists them in another order", function()
        setup()
        call(1)
        roll("Ashla Brightwater", 40)
        wow.closeLoot()
        reopen({ 3, 2, 1 })
        assert.is_nil(ns.Rolls.Result(1, 1))
        assert.are.equal(1, ns.Rolls.Result(3, 1).rolled)
        roll("Doran Vale", 80)
        assert.are.equal(2, ns.Rolls.Result(3, 1).rolled)
        assert.are.same({ nil, "another roll" }, { call(1) }) -- the one roll-off still reads
      end)

      it("ends when its item is gone from the reopened window or the loot is another corpse's", function()
        setup()
        call(1)
        wow.closeLoot()
        reopen({ 2, 3 })
        assert.is_nil(ns.Rolls.Result(1, 1))
        roll("Doran Vale", 80) -- no roll-off reads: kept as an early roll
        wow.click(function() assert(ns.Rolls.Start(1, 2)) end)
        wow.closeLoot()
        wow.openLoot({ { id = 2, link = link(2), quality = 4, sourceGuid = "corpse2", candidates = GROUP } })
        assert.is_nil(ns.Rolls.Result(1, 2))
      end)

      it("keeps the officer's pick of a roller who didn't win, with slots reordered", function()
        setup()
        call(1)
        roll("Ashla Brightwater", 40)
        roll("Doran Vale", 80)
        assert(ns.Popup.PickWinner(1, 1, "Ashla Brightwater"))
        wow.closeLoot()
        reopen({ 3, 1, 2 })
        local row = ns.Popup.Build().rows[2]
        assert.are.equal(1, row.item)
        local picked
        for _, e in ipairs(row.rolls.entries) do
          if e.selected then picked = e.name end
        end
        assert.are.equal("Ashla Brightwater", picked)
        assert.are.equal("Give to Ashla Brightwater (40)", row.buttons[1].text)
      end)

      it("doesn't hand a handed-out copy's roll-off to the copy that is left", function()
        setup()
        wow.closeLoot()
        local function twins(n)
          local items = {}
          for i = 1, n do
            items[i] = { id = 3, link = link(3), quality = 4, sourceGuid = "corpse1", candidates = GROUP }
          end
          wow.openLoot(items)
        end
        twins(2)
        wow.click(function() assert(ns.Rolls.Start(1, 3)) end)
        ns.Rolls.End(1, 3)
        wow.closeLoot()
        twins(1) -- one copy was handed out from the menu: which one is unknown
        assert.is_nil(ns.Rolls.Result(1, 3))
        local row = ns.Popup.Build().rows[1]
        assert.is_nil(row.rolls)
      end)

      it("matches nothing whose source is unknown", function()
        setup()
        local moved = ns.Popup.MatchSlots({ { slot = 1, item = 1 }, { slot = 2, item = 2, guid = "c" } },
          { { slot = 1, item = 1 }, { slot = 2, item = 2, guid = "c" } })
        assert.are.same({ false, 2 }, moved)
      end)

      it("ends when the item is handed out from the game's own menu, so the next call can start", function()
        setup()
        call(1)
        roll("Doran Vale", 80)
        wow.fire("LOOT_SLOT_CLEARED", 1)
        wow.fire("CHAT_MSG_LOOT", "Doran Vale receives loot: " .. link(1) .. ".")
        assert.are.equal(80, ns.Rolls.RollOf(1, "Doran Vale"))
        assert.is_truthy(call(2))
      end)

      it("ends with a Test drop's window", function()
        setup()
        wow.slash("/bf practice")
        wow.closeLoot()
        assert(ns.TestDrop.Open())
        local slot = 1
        wow.click(function() assert(ns.Rolls.Start(slot, ns.TestDrop.ITEM)) end)
        ns.TestDrop.Close()
        assert.is_nil(ns.Rolls.Result(slot, ns.TestDrop.ITEM))
      end)
    end)
  end)

  describe("ties", function()
    it("flags a tie and re-rolls with only the tied players' new rolls counting", function()
      setup({ [1] = { holder("Ashla Brightwater", "HR"), holder("Doran Vale", "HR"),
        holder("Bram Ironvein", "HR") } })
      call(1)
      roll("Ashla Brightwater", 60)
      roll("Doran Vale", 60)
      roll("Bram Ironvein", 20)
      local r = ns.Rolls.Result(1, 1)
      assert.is_nil(r.winner)
      assert.are.same({ "Ashla Brightwater", "Doran Vale" }, r.tie)
      wow.sent = {}
      local result
      wow.click(function() result = ns.Rolls.Reroll(1, 1) end)
      assert.are.equal("Tie for " .. link(1) .. ": Ashla Brightwater and Doran Vale, roll again",
        wow.sent[1].text)
      assert.are.equal("RAID", wow.sent[1].channel)
      assert.are.equal(2, result.round)
      assert.are.equal(0, result.rolled)
      roll("Bram Ironvein", 99)
      roll("Doran Vale", 10)
      roll("Ashla Brightwater", 11)
      r = ns.Rolls.Result(1, 1)
      assert.are.same({ "Bram Ironvein:not in the tie" }, reasons(r))
      assert.are.equal("Ashla Brightwater", r.winner)
      assert.is_nil(r.tie)
    end)

    it("refuses a re-roll with no tie, no roll-off or a fight on", function()
      setup()
      assert.are.equal("no roll-off", select(2, ns.Rolls.Reroll(1, 1)))
      call(1)
      roll("Doran Vale", 10)
      assert.are.equal("no tie", select(2, ns.Rolls.Reroll(1, 1)))
      roll("Ashla Brightwater", 10)
      wow.bossFight(true)
      wow.sent = {}
      assert.are.equal("fight", select(2, ns.Rolls.Reroll(1, 1)))
      assert.are.same({}, wow.sent)
    end)
  end)

  describe("the re-roll line", function()
    it("is the line Reroll posts, and refuses as Reroll does, without posting or the fight check", function()
      setup()
      assert.are.same({ nil, "no roll-off" }, { ns.Rolls.RerollLine(1, 1) })
      call(1)
      roll("Doran Vale", 10)
      assert.are.same({ nil, "no tie" }, { ns.Rolls.RerollLine(1, 1) })
      roll("Ashla Brightwater", 10)
      wow.sent = {}
      local line = ns.Rolls.RerollLine(1, 1)
      assert.are.equal("Tie for " .. link(1) .. ": Doran Vale and Ashla Brightwater, roll again", line)
      assert.are.same({}, wow.sent)
      wow.bossFight(true)
      assert.are.equal(line, ns.Rolls.RerollLine(1, 1))
      wow.bossFight(false)
      wow.click(function() ns.Rolls.Reroll(1, 1) end)
      assert.are.equal(line, wow.sent[1].text)
    end)

    it("has no line once rolls are hidden", function()
      setup()
      call(1)
      roll("Doran Vale", 10)
      roll("Ashla Brightwater", 10)
      wow.fire("CHAT_MSG_SYSTEM", wow.secret)
      assert.are.same({ nil, "no tie" }, { ns.Rolls.RerollLine(1, 1) })
    end)
  end)

  describe("hidden rolls", function()
    it("marks the roll-off hidden, lists the eligible names and pre-selects nobody", function()
      setup()
      call(1)
      roll("Doran Vale", 50)
      wow.fire("CHAT_MSG_SYSTEM", wow.secret)
      local r = ns.Rolls.Result(1, 1)
      assert.is_true(r.hidden)
      assert.is_nil(r.winner)
      assert.is_nil(r.tie)
      assert.are.same({ "Ashla Brightwater", "Doran Vale" }, { r.entries[1].name, r.entries[2].name })
    end)

    it("lists the group for a hidden open roll", function()
      setup()
      call(3)
      wow.fire("CHAT_MSG_SYSTEM", wow.secret)
      local r = ns.Rolls.Result(3, 3)
      assert.is_true(r.hidden)
      assert.are.equal(#GROUP, #r.entries)
    end)

    it("does nothing for a hidden message with no roll-off", function()
      setup()
      wow.fire("CHAT_MSG_SYSTEM", wow.secret)
      assert.is_nil(ns.Rolls.Result(1, 1))
    end)
  end)

  describe("a held copy's roll-off (#242)", function()
    local slots
    -- Items 1 (two hard reserves), 2 (two soft reserves), 3 (nobody) and 4 (one hard reserve), held.
    local function hold(item)
      local id = assert(ns.Drops.Record({ item = item, link = link(item), corpse = "c1", index = 1,
        boss = "luc" }))
      assert(ns.Drops.Take(id))
      slots = slots + 1
      wow.setBag(0, slots, { id = item, link = link(item), guid = "g" .. slots })
      wow.advance(1)
      return id
    end
    local function start(id, open)
      local result, why
      wow.click(function() result, why = ns.Rolls.StartCopy(id, open) end)
      return result, why
    end

    before_each(function()
      setup({
        [1] = { holder("Ashla Brightwater", "HR"), holder("Doran Vale", "HR") },
        [2] = { holder("Bram Ironvein", "SR"), holder("Mirel Stone", "SR") },
        [4] = { holder("Mirel Stone", "HR") },
      })
      wow.closeLoot()
      slots = 0
    end)

    it("calls the loot list's answer, keyed by the drop, and reads rolls as a slot's does", function()
      local id = hold(2)
      local result = assert(start(id))
      assert.same({ id, "sr", 1, 2 }, { result.drop, result.kind, result.round, result.total })
      assert.are.equal("Roll for " .. link(2) .. ": Bram Ironvein and Mirel Stone (soft reserve)",
        wow.sent[1].text)
      roll("Mirel Stone", 60)
      assert.are.equal("Mirel Stone", ns.Rolls.Result(id).winner)
      -- An open roll instead, and a held copy nobody reserved.
      ns.Rolls.End(id)
      assert.same({ "open" }, { start(id, true).kind })
      ns.Rolls.End(id)
      assert.same({ "open" }, { start(hold(3)).kind })
    end)

    it("refuses one winner, an unknown copy, a second reading roll-off and the fight lock", function()
      local single, rolled = hold(4), hold(1)
      assert.same({ nil, "not a roll" }, { start(single) })
      assert.same({ nil, "not ready" }, { start("dr-99") })
      assert.truthy(start(rolled))
      assert.same({ nil, "another roll" }, { start(hold(2)) })
      ns.Rolls.End(rolled)
      wow.bossFight(true)
      assert.same({ nil, "fight" }, { start(rolled) })
    end)

    it("marks a Pass from someone in it, not from someone not, and still counts a later roll", function()
      local id = hold(1)
      assert.same({ nil, "no roll-off" }, { ns.Rolls.Pass(id, "Doran Vale") })
      start(id)
      assert.same({ nil, "not in it" }, { ns.Rolls.Pass(id, "Mirel Stone") })
      assert.is_true(ns.Rolls.Pass(id, "Doran Vale"))
      local r = ns.Rolls.Result(id)
      assert.same({ "Doran Vale" }, r.passed)
      assert.same({ { name = "Ashla Brightwater" }, { name = "Doran Vale", passed = true } }, r.entries)
      roll("Doran Vale", 40)
      assert.are.equal("Doran Vale", ns.Rolls.Result(id).winner)
      -- A re-roll is a new call: nobody has passed it.
      roll("Ashla Brightwater", 40)
      local number = ns.Rolls.Result(id).call
      wow.click(function() ns.Rolls.Reroll(id) end)
      assert.same({ {}, number + 1 }, { ns.Rolls.Result(id).passed, ns.Rolls.Result(id).call })
    end)

    it("tells its listeners of each call, roll read, hidden roll, Pass and end", function()
      local heard = 0
      ns.Rolls.OnChange(function() heard = heard + 1 end)
      local id = hold(1)
      start(id)
      roll("Doran Vale", 40)
      ns.Rolls.Pass(id, "Ashla Brightwater")
      wow.fire("CHAT_MSG_SYSTEM", wow.secret)
      ns.Rolls.End(id)
      ns.Rolls.End(id)
      assert.are.equal(5, heard)
      -- A slot's roll-off ended by its hand-out tells them too.
      wow.openLoot({ { id = 3, link = link(3), quality = 4, sourceGuid = "corpse2", candidates = GROUP } })
      assert(ns.Popup.PickBoss("luc"))
      wow.click(function() assert(ns.Rolls.Start(1, 3)) end)
      roll("Doran Vale", 40)
      heard = 0
      wow.click(function() assert(ns.Popup.Give(1, 3, "Doran Vale", 40)) end)
      wow.advance(ns.Tracking.confirmWait)
      assert.are.equal(1, heard)
      assert.is_true(ns.Rolls.Result(1, 3).over)
    end)

    it("keeps reading through the loot window opening and closing, and ends once awarded", function()
      local id = hold(1)
      start(id)
      wow.openLoot({ { id = 3, link = link(3), quality = 4, sourceGuid = "corpse2", candidates = GROUP } })
      wow.closeLoot()
      roll("Doran Vale", 40)
      assert.are.equal(1, ns.Rolls.Result(id).rolled)
      assert.is_false(ns.Rolls.Result(id).over)
      wow.click(function()
        assert(ns.Owed.Award(id, { char = "Doran Vale", user = "doranvale", method = "HR", roll = 40 }))
      end)
      assert.is_true(ns.Rolls.Result(id).over)
      assert.truthy(start(hold(2)))
    end)

    describe("a roll the loot master doesn't count (#384)", function()
      local id
      before_each(function()
        id = hold(1)
        start(id)
        roll("Ashla Brightwater", 80)
        roll("Doran Vale", 40)
      end)

      it("moves the winner when the top roll is voided, and puts it back when counted again", function()
        assert.is_true(ns.Rolls.Void(id, "Ashla Brightwater"))
        local r = ns.Rolls.Result(id)
        assert.same({ "Doran Vale", 40, 1 }, { r.winner, r.top, r.rolled })
        assert.same({ { name = "Ashla Brightwater", roll = 80, reason = "not counted by the loot master" } },
          r.ignored)
        assert.same({ "Ashla Brightwater", 80, true }, { r.entries[1].name, r.entries[1].roll,
          r.entries[1].voided })
        assert.is_true(ns.Rolls.Unvoid(id, "Ashla Brightwater"))
        r = ns.Rolls.Result(id)
        assert.same({ "Ashla Brightwater", 80, 2, {} }, { r.winner, r.top, r.rolled, r.ignored })
      end)

      it("leaves no winner when the only roll is voided", function()
        assert.is_true(ns.Rolls.Void(id, "Ashla Brightwater"))
        assert.is_true(ns.Rolls.Void(id, "Doran Vale"))
        local r = ns.Rolls.Result(id)
        assert.same({ nil, nil, nil, 0 }, { r.winner, r.tie, r.top, r.rolled })
      end)

      it("re-works a tie when one of the tied rolls is voided", function()
        local pair = hold(2)
        ns.Rolls.End(id)
        start(pair)
        roll("Bram Ironvein", 70)
        roll("Mirel Stone", 70)
        assert.same({ "Bram Ironvein", "Mirel Stone" }, ns.Rolls.Result(pair).tie)
        assert.is_true(ns.Rolls.Void(pair, "Bram Ironvein"))
        local r = ns.Rolls.Result(pair)
        assert.same({ "Mirel Stone", nil }, { r.winner, r.tie })
      end)

      it("lets a voided player roll again, and counts the new roll", function()
        assert.is_true(ns.Rolls.Void(id, "Ashla Brightwater"))
        roll("Ashla Brightwater", 10)
        local r = ns.Rolls.Result(id)
        assert.same({ "Doran Vale", 40, 10 }, { r.winner, r.entries[2].roll, r.entries[1].roll })
        assert.is_nil(r.entries[1].voided)
        assert.same({ "Ashla Brightwater:not counted by the loot master" }, reasons(r))
      end)

      it("refuses Count it while they have another counted roll", function()
        assert.is_true(ns.Rolls.Void(id, "Ashla Brightwater"))
        roll("Ashla Brightwater", 10)
        assert.same({ nil, "already counted" }, { ns.Rolls.Unvoid(id, "Ashla Brightwater") })
        assert.same({ nil, "already counted" }, { ns.Rolls.Unvoid(id, "Doran Vale") })
      end)

      it("refuses what isn't there", function()
        assert.same({ nil, "no roll-off" }, { ns.Rolls.Void("dr-99", "Doran Vale") })
        assert.same({ nil, "no roll" }, { ns.Rolls.Void(id, "Mirel Stone") })
        assert.same({ nil, "no roll" }, { ns.Rolls.Unvoid(id, "Mirel Stone") })
      end)

      it("is refused once the copy is awarded, and in a hidden roll-off", function()
        wow.fire("CHAT_MSG_SYSTEM", wow.secret)
        assert.same({ nil, "hidden" }, { ns.Rolls.Void(id, "Doran Vale") })
        ns.Rolls.End(id)
        assert.same({ nil, "awarded" }, { ns.Rolls.Void(id, "Doran Vale") })
        assert.same({ nil, "awarded" }, { ns.Rolls.Unvoid(id, "Doran Vale") })
      end)

      it("is refused after the award is made", function()
        assert.is_true(ns.Rolls.Void(id, "Doran Vale"))
        wow.click(function()
          assert(ns.Owed.Award(id, { char = "Ashla Brightwater", user = "ashla", method = "HR", roll = 80 }))
        end)
        assert.same({ nil, "awarded" }, { ns.Rolls.Unvoid(id, "Doran Vale") })
      end)

      it("starts clean at a re-roll", function()
        local pair = hold(2)
        ns.Rolls.End(id)
        start(pair)
        roll("Bram Ironvein", 70)
        roll("Mirel Stone", 70)
        assert.is_true(ns.Rolls.Void(pair, "Bram Ironvein"))
        roll("Bram Ironvein", 70)
        wow.click(function() assert(ns.Rolls.Reroll(pair)) end)
        local r = ns.Rolls.Result(pair)
        assert.same({ {}, {} }, { r.voided, r.ignored })
        assert.same({ nil, "no roll" }, { ns.Rolls.Unvoid(pair, "Bram Ironvein") })
      end)

      it("is saved with the roll-off and survives a /reload", function()
        assert.is_true(ns.Rolls.Void(id, "Ashla Brightwater"))
        local saved, state = BureaucracyForeverDB, wow.state
        ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
        for _, field in ipairs({ "bags", "player", "group", "groupIsRaid", "lootMethod", "time" }) do
          wow.state[field] = state[field]
        end
        wow.fire("PLAYER_ENTERING_WORLD", false, true)
        wow.advance(1)
        local r = ns.Rolls.Result(id)
        assert.same({ "Doran Vale", { "Ashla Brightwater" } }, { r.winner, r.voided })
        assert.is_true(ns.Rolls.Unvoid(id, "Ashla Brightwater"))
        assert.equal("Ashla Brightwater", ns.Rolls.Result(id).winner)
      end)
    end)

    describe("whose copy leaves the loot list some other way (#379)", function()
      -- A /reload: a new session of the game with this one's saved data, bags, group and clock.
      local function reload(change)
        local saved, state = BureaucracyForeverDB, wow.state
        ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
        for _, field in ipairs({ "bags", "player", "group", "groupIsRaid", "lootMethod", "time" }) do
          wow.state[field] = state[field]
        end
        if change then change() end
        wow.fire("PLAYER_ENTERING_WORLD", false, true)
        wow.advance(1)
      end
      local function carriedOn()
        for _, line in ipairs(wow.printed) do
          if line:find("carries on", 1, true) then return true end
        end
        return false
      end

      it("ends once its copy is gone from the bags, unresolved: the next call may start", function()
        local id = hold(1)
        assert.truthy(start(id))
        wow.setBag(0, 1, nil) -- traded or moved away outside the add-on
        wow.advance(1)
        assert.equal("unresolved", ns.Drops.Get(id).state)
        assert.is_false(ns.Loot.Waiting(id))
        assert.is_true(ns.Rolls.Result(id).over)
        assert.is_nil(ns.Rolls.Reading())
        assert.truthy(start(hold(2)))
      end)

      it("ends once a taken copy goes back on the corpse", function()
        local id = assert(ns.Drops.Record({ item = 1, link = link(1), corpse = "c1", index = 1,
          boss = "luc" }))
        assert(ns.Drops.Take(id))
        assert.truthy(start(id))
        assert(ns.Drops.Untake(id))
        assert.is_true(ns.Rolls.Result(id).over)
        assert.truthy(start(hold(2)))
      end)

      it("blocks nothing even when its copy left the list unseen, and ends as the next starts", function()
        local id = hold(1)
        assert.truthy(start(id))
        BureaucracyForeverDB.drops.items[id].state = "corpse" -- a move the drops' change hook didn't hear
        assert.is_nil(ns.Rolls.Reading())
        local other = hold(2)
        BureaucracyForeverDB.drops.items[id].state = "corpse"
        assert.truthy(start(other))
        assert.is_true(ns.Rolls.Result(id).over)
        assert.equal(other, ns.Rolls.Reading())
      end)

      it("still blocks another call while its copy is listed", function()
        local id = hold(1)
        assert.truthy(start(id))
        assert.is_true(ns.Loot.Waiting(id))
        assert.same({ nil, "another roll" }, { start(hold(2)) })
        assert.equal(id, ns.Rolls.Reading())
      end)

      it("is ended at a /reload when its copy left the bags in between, with no click", function()
        local id = hold(1)
        assert.truthy(start(id))
        wow.state.bags[0][1] = nil -- gone before the add-on saw a bag change
        reload()
        assert.equal("unresolved", ns.Drops.Get(id).state)
        assert.is_true(ns.Rolls.Result(id).over)
        assert.is_nil(ns.Rolls.Reading())
        assert.is_false(carriedOn())
        assert.truthy(start(hold(2)))
      end)

      it("is ended as it loads when its copy was awarded or is gone", function()
        local id = hold(1)
        assert.truthy(start(id))
        BureaucracyForeverDB.drops.items[id].key = "an award the roll-off never heard of"
        BureaucracyForeverDB.drops.items[id].state = "owed"
        reload()
        assert.is_true(ns.Rolls.Result(id).over)
        assert.is_nil(ns.Rolls.Reading())
        assert.is_false(carriedOn())
        local other = hold(2)
        assert.truthy(start(other))
        BureaucracyForeverDB.drops.items[other] = nil
        reload()
        assert.is_nil(ns.Rolls.Reading())
      end)

      it("carries on at a /reload while its copy is listed, marked interrupted", function()
        local id = hold(1)
        assert.truthy(start(id))
        reload()
        assert.equal(id, ns.Rolls.Reading())
        assert.is_true(ns.Rolls.Result(id).interrupted)
        assert.is_true(carriedOn())
      end)
    end)
  end)
end)
