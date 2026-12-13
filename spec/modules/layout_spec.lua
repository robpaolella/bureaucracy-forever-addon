local wow = require("spec.support.wow")

-- Long text must never be drawn over its neighbour or past its box (#182). The stand-in measures
-- text at 6 pixels a character and 12 a line (wow.overlaps), so these tests catch pieces placed
-- over one another, not the game's exact glyph widths.

local T0 = 1792000000
local DAY = os.date("%a %d %b", T0)
-- The longest kind of event name the site makes, with the date the site already put in it.
local LONG = "Upper Blackrock Spire: Loot Addon Test with the whole guild and friends — "
  .. os.date("%a %b ", T0) .. tonumber(os.date("%d", T0))
local FIRST, SECOND = "Abcdefghijkl", "Mnopqrstuvwx" -- a character: 12 + 12 letters
local function long(n) return FIRST .. " " .. SECOND:sub(1, 11) .. string.char(64 + n):lower() end

local function holder(user, char, kind)
  return { user = user, char = char, kind = kind, trial = false }
end

local function chooseRaid(ns)
  local tree = {
    formatVersion = 1, raid = "raid00001", code = "UB0001", env = "staging", name = LONG,
    startsAt = T0, durationMin = 240, generated = T0 - 100,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "b1", name = "Warchief Rend Blackhand and his many friends", trash = false,
      items = { 100, 101 } } },
    reserves = {
      [100] = { holder("u1", long(1), "HR"), holder("u2", long(2), "SR"), holder("u3", long(3), "SR"),
        holder("u4", long(4), "SR") },
      [101] = { holder("u1", long(1), "SR") },
    },
    awards = {},
  }
  ns.Raids.Load(assert(ns.Snapshot.Validate(tree, "0.1.0")), "pasted")
  assert(ns.Selection.ChooseRaid("raid00001"))
end

local function noOverlap(frame)
  assert.are.same({}, wow.overlaps(frame))
end

describe("long names in the officers' window", function()
  local ns

  before_each(function()
    ns = wow.start()
    wow.state.player = "Konvett"
    wow.state.group = { "Masterlooter", long(1), long(2), long(3) }
    wow.state.groupIsRaid = true
    wow.state.items[100] = { name = "Choker", link = "|cffa335ee[Choker]|r", icon = 12345 }
    chooseRaid(ns)
  end)

  describe("the event's name", function()
    it("shows its date once: the site's own name keeps it, another gets it after a dot", function()
      assert.are.equal(LONG, ns.Raids.Label(LONG, T0))
      assert.are.equal("Molten Core · " .. DAY, ns.Raids.Label("Molten Core", T0))
      -- Nov 3 is not Nov 30.
      local nov3 = T0 + 86400 * 20
      assert.are.equal("Raid Nov 30 · " .. os.date("%a %d %b", nov3), ns.Raids.Label("Raid Nov 30", nov3))
    end)

    it("knows the date by its other forms", function()
      for _, name in ipairs({ "Raid on " .. os.date("%A %B %d", T0), "Raid " .. os.date("%Y-%m-%d", T0) }) do
        assert.are.equal(name, ns.Raids.Label(name, T0))
      end
    end)
  end)

  describe("the Reserves tab", function()
    local function open()
      ns.UI.Toggle()
      ns.UI.tabButtons.Reserves.scripts.OnClick()
      return ns.UI.reserves
    end

    it("draws its header and its key on separate lines, the header one line cut at its width", function()
      local reserves = open()
      assert.are.equal(LONG .. " · 4 players · 5 reserves", reserves.header:GetText())
      assert.is_true(reserves.key.points[1].y < reserves.header.points[1].y)
      assert.is_false(reserves.header.wordWrap)
      assert.are.equal(12, reserves.header:GetStringHeight())
      assert.are.equal(LONG .. " · 4 players · 5 reserves", reserves.headerTip.tip)
    end)

    it("keeps long names and several names in a cell inside their columns", function()
      local reserves = open()
      noOverlap(ns.UI.tabs.Reserves)
      noOverlap(reserves.child)
      -- A cell of several long names wraps in its own column and its row grows to fit it.
      local first = reserves.shown[2]
      assert.is_true(first.sr:GetStringHeight() > 12)
      local y1, y2 = reserves.shown[2].item.points[1].y, reserves.shown[3].item.points[1].y
      assert.is_true(-y2 >= -y1 + first.sr:GetStringHeight())
    end)
  end)

  describe("the Sync tab", function()
    local function open()
      ns.UI.Toggle()
      ns.UI.tabButtons.Sync.scripts.OnClick()
      return ns.UI.sync
    end

    it("keeps each raid row on one line, cut at its column, with the full row in a tooltip", function()
      local sync = open()
      local row = sync.rows[1]
      for _, column in ipairs({ "name", "when", "instance", "counts", "awards", "pasted" }) do
        assert.is_false(row[column].wordWrap, column)
        assert.are.equal(12, row[column]:GetStringHeight(), column)
      end
      assert.are.equal(LONG, row.name:GetText())
      assert.is_true(row.pick:IsShown())
      local tooltip = row.pick.tip
      assert.is_truthy(tooltip:find(LONG, 1, true))
      wow.click(function() row.pick.scripts.OnEnter(row.pick) end)
      assert.is_true(_G.GameTooltip.shown)
    end)

    it("draws the raid list, where you are and the paste box without overlap", function()
      wow.state.instance = { name = "Upper Blackrock Spire", type = "raid", id = 229 }
      local sync = open()
      ns.UI.RefreshSync()
      assert.is_true(sync.whereHint.points[1].y < sync.where.points[1].y)
      noOverlap(ns.UI.tabs.Sync)
    end)

    it("draws Awards out with the picker's name cut inside the picker, apart from Copy awards", function()
      ns.Records.Award({ boss = "b1", item = 100, char = long(1), user = "u1", method = "HR", roll = 91 })
      local sync = open()
      wow.click(function() sync.copy.scripts.OnClick() end)
      assert.are.equal(LONG, sync.outPick.label:GetText())
      assert.is_false(sync.outPick.label.wordWrap)
      assert.is_true(sync.outPick.label:GetWidth() + 6 + 22 <= sync.outPick:GetWidth())
      -- The label, the picker and Copy awards are in one row without overlap.
      local label, pick, copy = sync.outRaidLabel.points[1], sync.outPick.points[1], sync.copy.points[1]
      assert.are.same({ -label.y - 4, -pick.y, -copy.y }, { -pick.y, -pick.y, -pick.y })
      assert.is_true(label.x + sync.outRaidLabel:GetWidth() <= pick.x)
      assert.is_true(pick.x + sync.outPick:GetWidth() <= copy.x)
      noOverlap(ns.UI.tabs.Sync)
    end)

    it("draws awards with no raid and their long names, each row as tall as its tallest cell", function()
      for i = 1, 2 do
        ns.Records.Award({ boss = "b1", item = 100, char = long(i), user = "u" .. i, method = "HR",
          noRaid = true })
      end
      ns.db.noRaid = ns.db.noRaid or {}
      local sync = open()
      noOverlap(ns.UI.tabs.Sync)
      assert.is_true(sync.attachPick:IsShown())
      assert.is_false(sync.attachPick.label.wordWrap)
    end)
  end)

  describe("the Awards tab", function()
    it("keeps long names in their columns, the footer clear of the practice box", function()
      local key = "k1"
      ns.db.awards = { raid00001 = { { key = key, raid = "raid00001", boss = "b1", item = 100,
        char = long(1), method = "HR", at = T0 + 60, state = "not-confirmed", stateAt = T0 + 60,
        note = "A note about it that is quite long indeed" } } }
      ns.UI.Toggle()
      local tab = ns.UI.awards
      noOverlap(tab.child)
      assert.is_false(tab.footer.wordWrap)
      assert.is_true(tab.footer:GetWidth() <= 380)
    end)
  end)

  describe("the pop-up", function()
    local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[Item " .. id .. "]|h|r" end

    it("keeps long names in its rows, buttons and foot", function()
      wow.state.lootMethod = { "master", 0, 0 }
      local items = {}
      for id = 100, 101 do
        items[#items + 1] = { id = id, link = link(id), quality = 4, sourceGuid = "corpse1",
          candidates = wow.state.group }
      end
      wow.openLoot(items)
      local frame = ns.PopupFrame.frame
      noOverlap(frame)
      for _, row in ipairs(ns.PopupFrame.rows()) do
        if row:IsShown() then
          noOverlap(row)
          for _, button in ipairs({ row.primary, row.db }) do
            assert.is_false(button.label.wordWrap)
            assert.is_true(button.label:GetWidth() <= button:GetWidth())
          end
          -- The text beside the badge stops short of the row's buttons.
          assert.is_false(row.beside.wordWrap)
          assert.is_true(row.beside:GetWidth() + row.badge:GetWidth() + 6 + 40 + row.primary:GetWidth()
            <= frame:GetWidth())
        end
      end
      -- A name cut short in the main button shows in full in its tooltip.
      local primary = ns.PopupFrame.rows()[1].primary
      assert.is_true(primary.label:GetStringWidth() > primary.label:GetWidth())
      wow.click(function() primary.scripts.OnEnter(primary) end)
      assert.is_true(_G.GameTooltip.shown)
      assert.is_truthy(_G.GameTooltip.lines[1]:find("Give to " .. long(1), 1, true))
      assert.is_truthy(frame.foot:GetText():find(LONG, 1, true))
      assert.is_nil(frame.foot:GetText():find(DAY, 1, true)) -- the date is not added again
    end)
  end)
end)

-- The loot council's pop-up and row (#325): a long item and a long worn item stay in their box.
describe("long names in the members' council pop-up", function()
  local ns
  local LM = "Rae Quill"

  before_each(function()
    ns = wow.start()
    wow.state.player = "Zoé Brûlé"
    wow.state.group, wow.state.groupIsRaid = { LM, "Zoé Brûlé", long(1) }, true
    wow.state.lootMethod = { "master", 1, 1 }
    wow.state.class = { "Shaman", "SHAMAN" }
    wow.state.items[100] = { name = "Onyxia Hide Backpack of the Brood Matriarch", equip = "INVTYPE_CLOAK",
      class = 4, subclass = 1 }
    wow.state.items[200] = { name = "Shroud of the Endless Night and Every Dawn After",
      equip = "INVTYPE_CLOAK", class = 4, subclass = 1 }
    wow.state.worn = { [15] = "|cffa335ee|Hitem:200::::::::60:::::::|h[Shroud]|h|r" }
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    wow.advance(1)
    local function receive(body)
      wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, "RAID", LM)
    end
    receive("B;s7k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;100;OPEN;")
    receive("L;s7k2m4;1;1792001140;LC;1;")
  end)

  it("cuts the worn item short beside its label, inside the line", function()
    local b = ns.RollPopup.blocks[1]
    assert.is_true(b.lineBox:IsShown())
    noOverlap(b.lineBox)
    assert.is_false(b.timeValue.wordWrap)
    assert.is_true(b.timeValue:GetWidth() < b.timeValue:GetStringWidth())
    -- The worn item's icon sits between the label and the name, with room kept for it.
    assert.is_true(b.lineIcon:IsShown())
    assert.is_true(8 + b.timeLabel:GetStringWidth() + 6 + 16 + 6 + b.timeValue:GetWidth() + 8
      <= b.lineBox:GetWidth())
    noOverlap(ns.RollPopup.frame)
    noOverlap(b.frame)
  end)
end)
