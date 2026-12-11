local wow = require("spec.support.wow")

-- The Sync tab's status and raid list, and the minimap tooltip, as data (#218): called as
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

  describe("the minimap tooltip", function()
    before_each(function() start() end)

    local function raidLine() return Sync.TooltipLines()[2] end

    it("gives the raid line for each selection", function()
      assert.are.same({ "No raids loaded.", "text" }, raidLine())
      load(MC)
      assert.are.same({ "No raid chosen yet.", "text" }, raidLine())
      ns.Selection.ChooseRaid("raid00001")
      assert.are.same({ "Molten Core · " .. DAY, "text" }, raidLine())
      ns.Selection.ChooseOff()
      assert.are.same({ "Not a guild run.", "text" }, raidLine())
      assert.are.equal(ns.UI.RaidLine(), Sync.RaidLine())
    end)

    it("gives the title and hints, and no warning with nothing to confirm", function()
      assert.are.same({
        { "Bureaucracy Forever", "title" }, { "No raids loaded.", "text" },
        { "Click: open the window", "hint" }, { "Drag: move the button", "hint" },
      }, Sync.TooltipLines())
      assert.are.same(Sync.TooltipLines(), ns.UI.TooltipLines())
    end)
  end)
end)
