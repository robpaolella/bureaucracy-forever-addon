local wow = require("spec.support.wow")

-- Long text must never be drawn over its neighbour or past its box (#182). The stand-in measures
-- text at 6 pixels a character and 12 a line (wow.overlaps), so these tests catch pieces placed
-- over one another, not the game's exact glyph widths.

local FIRST, SECOND = "Abcdefghijkl", "Mnopqrstuvwx" -- a character: 12 + 12 letters
local function long(n) return FIRST .. " " .. SECOND:sub(1, 11) .. string.char(64 + n):lower() end

local function noOverlap(frame)
  assert.are.same({}, wow.overlaps(frame))
end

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
