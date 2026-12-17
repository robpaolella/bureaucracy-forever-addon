local wow = require("spec.support.wow")

-- The Sync tab's status and raid list, and the minimap tooltip's raid line, as data (#218): called as
-- functions, no frame read.
local NOW = 1792000000
local DAY = os.date("%a %d %b", NOW)

local function grey(text) return "|cff808080" .. text .. "|r" end
local function at(t) return os.date("%H:%M", t) end

local function holder(user, char, kind)
  return { user = user, char = char, kind = kind, trial = false }
end

-- A raid's snapshot as the site's tree; fields override the rest. Molten Core, under way.
local function raidTree(id, fields)
  local tree = {
    formatVersion = 1, raid = id, code = "C" .. id:sub(-5), env = "staging", name = "Molten Core",
    startsAt = NOW, durationMin = 240, instance = 409, generated = NOW - 10000,
    addon = { version = "0.0.0", url = "https://example.invalid/addon" },
    bosses = {}, awards = {},
    reserves = {
      [100] = { holder("u1", "Ashla", "HR"), holder("u1", "Ashla", "SR"), holder("u2", "Bo", "SR") },
    },
  }
  for k, v in pairs(fields or {}) do tree[k] = v end
  return tree
end

local MC = raidTree("raid00001")
local ONY = raidTree("raid00002", { name = "Onyxia's Lair", instance = 249, startsAt = NOW + 7200 })

describe("the Sync tab's data", function()
  local ns, Sync

  local function inbox(...)
    local raids = {}
    for i, tree in ipairs({ ... }) do raids[i] = { snapshot = tree } end
    return { inbox = { formatVersion = 1, written = NOW - 1000, raids = raids } }
  end

  local function start(options)
    ns = wow.start(options)
    Sync = ns.Sync
    wow.state.player = "Konvett"
  end

  local function load(tree, origin)
    return ns.Raids.Load(assert(ns.Snapshot.Validate(tree, "0.0.0")), origin or "pasted")
  end

  local function awards(raidId, count)
    ns.db.awards = ns.db.awards or {}
    ns.db.awards[raidId] = {}
    for i = 1, count do
      ns.db.awards[raidId][i] = { key = "k" .. i, item = 100, char = "Ashla", method = "HR" }
    end
  end

  describe("its status", function()
    before_each(function() start() end)

    it("says no raids are loaded", function()
      assert.are.same({ "warn", "No raids loaded. The pop-up still works, but every item is an open roll." },
        { Sync.Status() })
    end)

    it("says raids are loaded but none is chosen", function()
      load(MC)
      assert.are.same({ "warn", "No raid chosen yet. Awards are held as \"no raid\" until you choose one." },
        { Sync.Status() })
    end)

    it("names the chosen raid, its counts and who chose it", function()
      load(MC)
      ns.Selection.ChooseRaid("raid00001")
      awards("raid00001", 1)
      assert.are.same({ "good", "|cffffffffMolten Core · " .. DAY .. "|r · 2 players · 3 reserves · 1 award\n"
        .. "Chosen by you at " .. at(NOW) .. ". Awards from this group go to this raid." }, { Sync.Status() })
    end)

    it("says the paste chose it when the paste passed in made the selection", function()
      load(MC)
      ns.Selection.ChooseRaid("raid00001")
      local pasted = { raid = "raid00001", at = ns.Selection.Status().at }
      assert.are.equal("Chosen when you pasted its reserves at " .. at(NOW) .. ".",
        select(2, Sync.Status(pasted)):match("\n(.*)$"))
      -- A paste for another selection, or none, leaves who chose it.
      assert.are.equal("Chosen by you at " .. at(NOW) .. ". Awards from this group go to this raid.",
        select(2, Sync.Status({ raid = "raid00001", at = NOW - 60 })):match("\n(.*)$"))
    end)

    it("marks another officer who chose it as the loot master", function()
      load(MC)
      ns.Selection.Apply("C00001", NOW + 300, "Ashla")
      assert.are.equal("Chosen by Ashla at " .. at(NOW + 300) .. ". Awards from this group go to this raid.",
        select(2, Sync.Status()):match("\n(.*)$"))
      wow.state.group, wow.state.groupIsRaid = { "Konvett", "Ashla" }, true
      wow.state.lootMethod = { "master", 1, 2 }
      assert.are.equal("Ashla", Sync.LootMaster())
      assert.are.equal("Chosen by Ashla (loot master) at " .. at(NOW + 300)
        .. ". Awards from this group go to this raid.", select(2, Sync.Status()):match("\n(.*)$"))
    end)

    it("says when the selection is off, and who chose it", function()
      ns.Selection.ChooseOff()
      assert.are.same({ "warn", "Not a guild run. The add-on is off for this group: no loot pop-up, no chat "
        .. "lines, nothing recorded. It turns back on when you leave the group.\nYou chose this at "
        .. at(NOW) .. "." }, { Sync.Status() })
      ns.Selection.Apply("-", NOW + 300, "Ashla")
      assert.are.equal("Ashla chose this at " .. at(NOW + 300) .. ".",
        select(2, Sync.Status()):match("\n(.*)$"))
    end)

    it("says when the chosen raid isn't loaded here yet", function()
      ns.Selection.Apply("C00009", NOW + 300, "Ashla")
      assert.are.same({ "warn", "The chosen raid (C00009) isn't loaded here yet. Awards are held as "
        .. "\"no raid\" until it loads.\nChosen by Ashla at " .. at(NOW + 300) .. ". It applies here once "
        .. "the raid loads: from the helper at login or /reload, or by pasting its reserves below." },
        { Sync.Status() })
    end)
  end)

  describe("its raid list", function()
    it("is empty, with no Not a guild run row, when no raid is loaded", function()
      start()
      assert.are.same({ rows = {} }, Sync.RaidList())
    end)

    it("gives each raid's cells, tip and choice, soonest first, Remove only on a pasted one", function()
      start(inbox(MC, ONY))
      load(raidTree("raid00003", { name = "Blackwing Lair", instance = 469, startsAt = NOW - 100000 }))
      ns.Selection.ChooseRaid("raid00001")
      awards("raid00001", 2)
      local list = Sync.RaidList()
      local bwlDay, bwlEnds = os.date("%a %d %b", NOW - 100000), "Ended " .. at(NOW - 100000 + 240 * 60)
      assert.are.equal(3, #list.rows)
      assert.are.same({
        choice = "raid00003", selected = false, removable = true,
        cells = { name = "Blackwing Lair " .. grey("· " .. bwlDay), when = bwlEnds, instance = "469",
          counts = "2 · 3", awards = grey("-"), pasted = grey("Pasted " .. at(NOW)) },
        tip = { "Blackwing Lair · " .. bwlDay, bwlEnds },
      }, list.rows[1])
      assert.are.same({
        choice = "raid00001", selected = true, removable = false,
        cells = { name = "Molten Core " .. grey("· " .. DAY), when = "Under way since " .. at(NOW),
          instance = "409", counts = "2 · 3", awards = "2", pasted = "" },
        tip = { "Molten Core · " .. DAY, "Under way since " .. at(NOW) },
      }, list.rows[2])
      assert.are.equal("Starts " .. at(NOW + 7200), list.rows[3].cells.when)
      assert.are.same({ choice = "off", selected = false,
        text = "Not a guild run " .. grey("· the add-on stays off until you leave the group"),
        tip = { "Not a guild run: the add-on stays off until you leave the group" } }, list.off)
    end)

    it("marks a raid with no instance number, and a pasted copy the inbox's newer copy replaced", function()
      local custom = raidTree("raid00003", { name = "Custom run" })
      custom.instance = nil
      start(inbox(custom))
      load(raidTree("raid00003", { name = "Custom run", generated = NOW - 20000, instance = 409 }))
      local row = Sync.RaidList().rows[1]
      assert.are.equal("|cffffa020None|r", row.cells.instance)
      assert.is_true(row.removable)
      assert.are.equal(grey("Pasted"), row.cells.pasted)
    end)

    it("selects the Not a guild run row when the selection is off", function()
      start(inbox(MC))
      ns.Selection.ChooseOff()
      local list = Sync.RaidList()
      assert.is_false(list.rows[1].selected)
      assert.is_true(list.off.selected)
    end)

    it("selects no row when none is chosen", function()
      start(inbox(MC, ONY))
      local list = Sync.RaidList()
      assert.is_false(list.rows[1].selected)
      assert.is_false(list.rows[2].selected)
      assert.is_false(list.off.selected)
    end)
  end)

  describe("when the selected raid has left the list", function()
    it("names it in the status and lists the raids still loaded", function()
      start(inbox(MC, ONY))
      ns.Selection.ChooseRaid("raid00001")
      local db = ns.db
      start({ saved = { BureaucracyForeverDB = db },
        inbox = { formatVersion = 1, written = NOW, raids = { { snapshot = ONY } } } })
      assert.are.same({ "warn", "No raid chosen. Molten Core · " .. DAY .. " has left the helper's list. "
        .. "Awards are held as \"no raid\" until a raid is chosen." }, { Sync.Status() })
      local list = Sync.RaidList()
      assert.are.equal(1, #list.rows)
      assert.are.equal("raid00002", list.rows[1].choice)
      assert.is_false(list.rows[1].selected)
      assert.is_false(list.off.selected)
      assert.are.equal("No raid chosen yet.", Sync.RaidLine())
    end)

    it("names it by its code when its name wasn't kept", function()
      start()
      assert.are.equal("The selected raid (C00001)", Sync.GoneName({ raid = "raid00001", code = "C00001" }))
      assert.are.equal("Molten Core · " .. DAY, Sync.GoneName({ raid = "raid00001", code = "C00001",
        name = "Molten Core", startsAt = NOW }))
    end)
  end)

  describe("the helper line", function()
    it("says the helper isn't running without an inbox", function()
      start()
      assert.are.equal("|TInterface\\COMMON\\Indicator-Gray:12|t Desktop helper not running: paste reserves "
        .. "in and copy awards out below.", Sync.HelperLine())
    end)

    it("says when the helper's raids were read", function()
      start(inbox(MC))
      assert.are.equal("|TInterface\\COMMON\\Indicator-Green:12|t Desktop helper in use: raid events read at "
        .. at(NOW) .. " (they update at login or /reload), and awards go to the site live.",
        Sync.HelperLine())
    end)
  end)

  it("says where the player is", function()
    start()
    wow.state.instance = { name = "Ironforge", type = "none", id = 0 }
    assert.are.equal("You're not in an instance.", Sync.WhereLine())
    wow.state.instance = { name = "Molten Core", type = "raid", id = 409 }
    assert.are.equal("You're in Molten Core (instance 409).", Sync.WhereLine())
  end)

  describe("the minimap tooltip's raid line", function()
    before_each(function() start() end)

    it("gives the raid line for each selection, as the tooltip's fifth line", function()
      assert.are.equal("No raids loaded.", Sync.RaidLine())
      load(MC)
      assert.are.equal("No raid chosen yet.", Sync.RaidLine())
      ns.Selection.ChooseRaid("raid00001")
      assert.are.equal("Molten Core · " .. DAY, Sync.RaidLine())
      ns.Selection.ChooseOff()
      assert.are.equal("Not a guild run.", Sync.RaidLine())
      assert.are.equal(Sync.RaidLine(), ns.Minimap.TooltipLines()[5])
    end)
  end)

  describe("its actions (#219)", function()
    before_each(function()
      start()
      wow.state.items[100] = { name = "Choker", link = "[Choker]", icon = 1 }
    end)

    local function made(fields)
      local f = { boss = "lb_lucifron", item = 100, char = "Ashla Brightwater", user = "u1",
        method = "OPEN_ROLL", roll = 71 }
      for k, v in pairs(fields or {}) do f[k] = v end
      return assert(ns.Records.Award(f))
    end

    describe("the paste result", function()
      it("says what loaded, with the update notice", function()
        local id = load(MC)
        local result = Sync.PasteResult(id)
        assert.are.equal("good", result.kind)
        assert.is_falsy(result.link)
        assert.are.equal("Loaded Molten Core · " .. DAY .. ". Copied from the site " .. at(NOW - 10000)
          .. ", loaded " .. at(time()) .. ".", result.text)
        assert.is_truthy(Sync.PasteResult(id, "Update soon.").text:find(" Update soon.", 1, true))
      end)

      it("keeps a refused text's error, and links a newer add-on's", function()
        assert.are.same({ kind = "bad", link = false,
          text = "Nothing recognised. Nothing was loaded; your raids are unchanged." },
          Sync.PasteResult(nil, "Nothing recognised."))
        local newer = Sync.PasteResult(nil, "Made by a newer version of the add-on.")
        assert.is_true(newer.link)
        assert.are.equal("This text needs a newer version of the add-on (you have " .. ns.version
          .. "). Nothing was loaded; your raids are unchanged.", newer.text)
      end)

      local function pasted(id, code)
        return "BFSNAP1:1/1:{ formatVersion = 1, raid = \"" .. id .. "\", code = \"" .. code .. "\", "
          .. "env = \"staging\", name = \"Onyxia\", startsAt = 1792000000, durationMin = 120, "
          .. "generated = 1791990000, addon = { version = \"0.0.1\", url = \"u\" }, bosses = {}, "
          .. "reserves = {}, awards = {} }"
      end

      it("loads and chooses a pasted raid with no question when the selected raid has no awards", function()
        local loaded = Sync.Load(pasted("raid00003", "S00003"))
        assert.are.equal("raid00003", loaded.raid)
        assert.are.equal("good", loaded.result.kind)
        assert.is_nil(loaded.question)
        assert.are.equal("raid00003", ns.Selection.Status().activeRaid)
        assert.are.equal("raid00003", Sync.PasteNote(loaded.raid, loaded.before).raid)
      end)

      it("loads a pasted raid but asks before leaving a raid with awards, switching on Yes", function()
        load(MC)
        ns.Selection.ChooseRaid("raid00001")
        made()
        local loaded = Sync.Load(pasted("raid00003", "S00003"))
        assert.are.equal("raid00003", loaded.raid)
        assert.are.equal("good", loaded.result.kind)
        assert.is_truthy(ns.Raids.Get("raid00003"))
        assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
        assert.is_nil(Sync.PasteNote(loaded.raid, loaded.before))
        assert.are.equal("Keep Molten Core", loaded.question.no)
        assert.are.equal("Switch", loaded.question.yes)
        loaded.question.apply()
        assert.are.equal("raid00003", ns.Selection.Status().activeRaid)
        assert.is_truthy(Sync.PasteNote(loaded.raid, loaded.before - 1))
      end)

      it("reads a refused pasted text", function()
        local loaded = Sync.Load("not reserves")
        assert.is_nil(loaded.raid)
        assert.are.equal("bad", loaded.result.kind)
        assert.is_nil(loaded.question)
      end)
    end)

    describe("choosing, and asking first", function()
      before_each(function()
        load(MC)
        load(ONY)
      end)

      it("chooses a raid and Not a guild run without asking", function()
        assert.is_nil(Sync.Choose("raid00001"))
        assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
        assert.is_nil(Sync.Choose("raid00001"))
        assert.is_nil(Sync.Choose("off"))
        assert.are.equal("off", ns.Selection.Status().activeBy)
      end)

      it("asks before leaving a raid with awards, and switches on Yes", function()
        ns.Selection.ChooseRaid("raid00001")
        made()
        made({ item = 101, char = "Bo Marsh", user = "u2" })
        local question = Sync.Choose("raid00002")
        assert.are.equal("raid00001", ns.Selection.Status().activeRaid)
        assert.are.equal("Switch the raid to |cffffffffOnyxia's Lair · " .. DAY .. "|r?", question.title)
        assert.are.equal("You have 2 awards for Molten Core. They stay with that raid and are still sent "
          .. "to the site. Every officer or Raid Lead in the group switches too.", question.text)
        assert.are.equal("Switch", question.yes)
        assert.are.equal("Keep Molten Core", question.no)
        question.apply()
        assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
      end)

      it("words the question for one award", function()
        ns.Selection.ChooseRaid("raid00001")
        made()
        assert.are.equal("You have 1 award for Molten Core. It stays with that raid and is still sent to "
          .. "the site. Every officer or Raid Lead in the group switches too.", Sync.Choose("raid00002").text)
      end)

      it("doesn't ask when the raid left has no awards", function()
        ns.Selection.ChooseRaid("raid00001")
        assert.is_nil(Sync.Choose("raid00002"))
        assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
      end)
    end)

    describe("removing a raid", function()
      it("removes one with no awards without asking", function()
        load(MC)
        assert.is_nil(Sync.Remove("raid00001"))
        assert.is_nil(ns.Raids.Get("raid00001"))
      end)

      it("asks first when it has awards, and removes on Yes", function()
        load(MC)
        ns.Selection.ChooseRaid("raid00001")
        made()
        local question = Sync.Remove("raid00001")
        assert.is_truthy(ns.Raids.Get("raid00001"))
        assert.are.equal("Remove |cffffffffMolten Core · " .. DAY .. "|r?", question.title)
        assert.are.equal("Its 1 award stays saved.", question.text)
        assert.are.equal("Remove", question.yes)
        assert.are.equal("Cancel", question.no)
        question.apply()
        assert.is_nil(ns.Raids.Get("raid00001"))
      end)

      it("words the question for several awards", function()
        load(MC)
        ns.Selection.ChooseRaid("raid00001")
        made()
        made({ item = 101, char = "Bo Marsh", user = "u2" })
        assert.are.equal("Its 2 awards stay saved.", Sync.Remove("raid00001").text)
      end)
    end)

    describe("Awards out", function()
      it("offers nothing with no raid loaded", function()
        local out = Sync.AwardsOut(nil)
        assert.are.same({}, out.offered)
        assert.is_nil(out.picked)
        assert.are.equal("Nothing to copy yet.", out.countText)
      end)

      it("offers nothing to copy from raids with no awards", function()
        load(MC)
        local out = Sync.AwardsOut(nil)
        assert.are.same({}, out.offered)
        assert.are.equal("Nothing to copy yet.", out.countText)
      end)

      it("defaults to the selected raid, and counts its awards and undos", function()
        load(MC)
        load(ONY)
        ns.Selection.ChooseRaid("raid00001")
        made()
        local out = Sync.AwardsOut(nil)
        assert.are.equal(1, #out.offered)
        assert.are.equal("raid00001", out.picked.id)
        assert.are.equal("Molten Core · " .. DAY, out.picked.name)
        assert.are.equal(1, out.picked.awards)
        assert.are.equal(0, out.picked.undos)
        assert.are.equal(ns.Sync.CopyOut("raid00001"), out.picked.text)
        assert.are.equal("1 award, 0 undos. Practice awards are never included.", out.countText)
      end)

      it("prefers the officer's pick while it still gives text", function()
        load(MC)
        load(ONY)
        ns.Selection.ChooseRaid("raid00001")
        made()
        ns.Selection.ChooseRaid("raid00002", true)
        made({ item = 101 })
        assert.are.equal(2, #Sync.AwardsOut(nil).offered)
        assert.are.equal("raid00002", Sync.AwardsOut(nil).picked.id)
        assert.are.equal("raid00001", Sync.AwardsOut("raid00001").picked.id)
        assert.are.equal("raid00002", Sync.AwardsOut("gone").picked.id)
      end)

      it("asks for a pick when the selected raid gives no text", function()
        load(MC)
        load(ONY)
        ns.Selection.ChooseRaid("raid00001")
        made()
        ns.Selection.ChooseRaid("raid00002", true)
        local out = Sync.AwardsOut(nil)
        assert.are.equal("raid00002", ns.Selection.Status().activeRaid)
        assert.are.equal(1, #out.offered)
        assert.is_nil(out.picked)
        assert.are.equal("Choose a raid to copy.", out.countText)
      end)
    end)

    describe("awards made with no raid", function()
      it("lists them, and waits for a raid to attach to", function()
        made({ noRaid = true })
        local state = Sync.NoRaid(nil)
        assert.are.equal(1, #state.awards)
        assert.is_nil(state.picked)
        assert.is_false(state.attach)
        assert.are.equal("Choose a raid to attach them to.", state.attachWhy)
        assert.is_true(state.discard)
        assert.is_false(Sync.Attach(nil))
        assert.are.equal(1, #ns.Raids.RealNoRaidAwards())
      end)

      it("leaves practice awards out", function()
        made({ noRaid = true, practice = true })
        local state = Sync.NoRaid(nil)
        assert.are.same({}, state.awards)
        assert.is_false(state.discard)
        assert.is_nil(Sync.DiscardQuestion())
      end)

      it("picks the officer's raid, else the selected one", function()
        load(MC)
        load(ONY)
        made({ noRaid = true })
        assert.is_nil(Sync.NoRaid(nil).picked)
        assert.are.equal("raid00002", Sync.NoRaid("raid00002").picked.id)
        assert.are.equal(2, #Sync.NoRaid(nil).raids)
        ns.Selection.ChooseRaid("raid00001")
        assert.are.equal("raid00001", Sync.NoRaid("not loaded").picked.id)
        assert.are.equal("raid00002", Sync.NoRaid("raid00002").picked.id)
        local state = Sync.NoRaid(nil)
        assert.is_true(state.attach)
        assert.is_nil(state.attachWhy)
      end)

      it("waits to attach in a run that isn't a guild run", function()
        load(MC)
        ns.Selection.ChooseRaid("raid00001")
        made({ noRaid = true })
        ns.Selection.ChooseOff()
        local state = Sync.NoRaid("raid00001")
        assert.are.equal("raid00001", state.picked.id)
        assert.is_false(state.attach)
        assert.are.equal("Not a guild run records nothing new.", state.attachWhy)
        assert.is_true(state.discard)
        assert.is_false(Sync.Attach("raid00001"))
        assert.are.equal(1, #ns.Raids.RealNoRaidAwards())
      end)

      it("attaches them to the picked raid", function()
        load(MC)
        made({ noRaid = true })
        assert.is_true(Sync.Attach("raid00001"))
        assert.are.equal(0, #ns.Raids.RealNoRaidAwards())
        assert.are.equal(1, #ns.Raids.Awards("raid00001"))
      end)

      -- Moved from the old window's Sync tab tests by #249: Attach's sending is Sync.Attach's own.
      it("sends the attached operations to the other officers once, under who made them (#98)", function()
        local maker = wow.state.player
        local award = made({ noRaid = true })
        local confirm = assert(ns.Records.Confirm(award.id))
        wow.state.group, wow.state.groupIsRaid = { "Doran Vale", "Ashla Brightwater" }, true
        wow.state.player = "Doran Vale"
        load(MC)
        local function sent()
          for _ = 1, 10 do wow.advance(1) end
          local list = {}
          for _, message in ipairs(wow.addonMessages) do
            local chunk = message.text:find("^O;") and assert(Sync.ParseChunk(message.text))
            if chunk then
              list[#list + 1] = { chunk.raid, assert(ns.OpText.Decode(chunk.piece)).id, chunk.author }
            end
          end
          return list
        end
        assert.are.same({}, sent())
        assert.is_true(Sync.Attach("raid00001"))
        local code = ns.Raids.Get("raid00001").code
        assert.are.same({ { code, award.id, maker }, { code, confirm.id, maker } }, sent())
        assert.are.same({ { code, award.id, maker }, { code, confirm.id, maker } }, sent()) -- once
      end)

      it("asks before discarding, and asks again when one was added meanwhile", function()
        made({ noRaid = true })
        local question = Sync.DiscardQuestion()
        assert.are.equal("Discard |cffffffff1 award|r that isn't linked to a raid?", question.title)
        assert.are.equal("They were never sent to the site. This can't be undone.", question.text)
        assert.are.equal("Discard", question.yes)
        assert.are.equal("Cancel", question.no)
        made({ noRaid = true, item = 101 })
        assert.is_false(question.apply())
        assert.are.equal(2, #ns.Raids.RealNoRaidAwards())
        local again = Sync.DiscardQuestion()
        assert.are.equal("Discard |cffffffff2 awards|r that aren't linked to a raid?", again.title)
        assert.is_true(again.apply())
        assert.are.equal(0, #ns.Raids.RealNoRaidAwards())
      end)
    end)

    describe("pasting", function()
      it("notes the selection a paste made, only when it changed it", function()
        load(MC)
        ns.Selection.ChooseRaid("raid00001")
        local chosenAt = ns.Selection.Status().at
        assert.is_nil(Sync.PasteNote("raid00001", chosenAt))
        assert.are.same({ raid = "raid00001", at = chosenAt }, Sync.PasteNote("raid00001", chosenAt - 1))
        assert.is_nil(Sync.PasteNote("raid00002", chosenAt - 1))
      end)
    end)
  end)
end)
