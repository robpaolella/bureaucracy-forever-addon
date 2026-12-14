local wow = require("spec.support.wow")

-- The selected raid's reserves on item tooltips (#15), moved out of the old window by #249. The
-- name marks (grey, tick, trial) were the old Reserves tab's too; the tooltip is their one home now.

local function holder(user, char, kind, extra)
  local h = { user = user, char = char, kind = kind, trial = false }
  for k, v in pairs(extra or {}) do h[k] = v end
  return h
end

-- A raid with two bosses and trash, loaded and chosen. Item 100 and 101 drop from Lucifron,
-- 101 also from Magmadar, 102 from Trash; 103 is reserved but on no boss.
local function chooseRaid(ns, fields)
  local tree = {
    formatVersion = 1, raid = "raid00001", code = "MC0001", env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = {
      { id = "b1", name = "Lucifron", trash = false, items = { 100, 101, 104 } },
      { id = "b2", name = "Magmadar", trash = false, items = { 101, 105 } },
      { id = "b3", name = "Trash", trash = true, items = { 102 } },
    },
    reserves = {
      [100] = { holder("u1", "Ashla Brightwater", "HR"), holder("u2", "Doran Vale", "SR"),
        holder("u3", "Kessa Moorfield", "SR") },
      [101] = { holder("u1", "Ashla Brightwater", "HR"), holder("u4", "Lyra Dawnmere", "HR",
        { trial = true }) },
      [102] = { holder("u2", "Doran Vale", "SR") },
      [103] = { holder("u5", "Pell Harrow", "SR") },
      [104] = {},
    },
    awards = {},
  }
  for k, v in pairs(fields or {}) do tree[k] = v end
  local snapshot = assert(ns.Snapshot.Validate(tree, "0.1.0"))
  ns.Raids.Load(snapshot, "pasted")
  assert(ns.Selection.ChooseRaid(tree.raid))
end

local TICK = "|TInterface\\Buttons\\UI-CheckBox-Check:12|t"
local function grey(text) return "|cff808080" .. text .. "|r" end

describe("the item tooltips", function()
  local ns

  -- The older client hook: GameTooltip's item script, run as the game does after an item shows.
  local function hover(id)
    local tip = _G.GameTooltip
    tip.lines, tip.item = {}, id and ("|cffa335ee|Hitem:" .. id .. "::::::::60|h[Item]|h|r")
    for _, fn in ipairs(tip.hooks.OnTooltipCleared) do fn(tip) end
    for _, fn in ipairs(tip.hooks.OnTooltipSetItem) do fn(tip) end
    return tip.lines
  end

  before_each(function()
    ns = wow.start()
    wow.state.group = { "Masterlooter", "Ashla Brightwater" }
    wow.state.groupIsRaid = true
  end)

  it("adds the hard and soft reserve names to an item somebody reserved", function()
    chooseRaid(ns)
    wow.state.group = { "Masterlooter", "Ashla Brightwater", "Lyra Dawnmere" }
    assert.are.same({
      " ", "Bureaucracy reserves",
      "Hard: Ashla Brightwater, Lyra Dawnmere " .. grey("(trial)"),
      "Soft: " .. grey("none"),
    }, hover(101))
  end)

  it("greys absent holders and ticks the ones who received it", function()
    chooseRaid(ns, { awards = {
      { key = "k1", boss = "b1", item = 100, char = "Ashla Brightwater", user = "u1", method = "HR",
        voided = false },
    } })
    local lines = hover(100)
    assert.are.equal("Hard: Ashla Brightwater " .. TICK, lines[3])
    assert.are.equal("Soft: " .. grey("Doran Vale") .. ", " .. grey("Kessa Moorfield"), lines[4])
  end)

  it("ticks a holder who received it from the raid's own awards, but not from a voided one", function()
    chooseRaid(ns, { awards = {
      { key = "k1", boss = "b1", item = 100, char = "Ashla Brightwater", user = "u1", method = "HR",
        voided = true },
    } })
    ns.db.awards = { raid00001 = {
      { key = "k2", boss = "b3", item = 102, char = "Doran Vale", user = "u2", method = "SR",
        voided = false },
    } }
    wow.state.group = { "Masterlooter", "Ashla Brightwater", "Doran Vale" }
    assert.are.equal("Hard: Ashla Brightwater", hover(100)[3])
    assert.are.equal("Soft: Doran Vale " .. TICK, hover(102)[4])
  end)

  it("matches group names without a realm", function()
    chooseRaid(ns)
    wow.state.group = { "Masterlooter-Realm", "Ashla Brightwater-Realm" }
    assert.are.equal("Hard: Ashla Brightwater", hover(100)[3])
  end)

  it("uses the party when the group is not a raid, and the player alone when ungrouped", function()
    chooseRaid(ns)
    wow.state.groupIsRaid = false
    assert.are.equal("Hard: Ashla Brightwater", hover(100)[3])
    wow.state.group = {}
    assert.are.equal("Hard: " .. grey("Ashla Brightwater"), hover(100)[3])
  end)

  it("greys an absent trial holder", function()
    chooseRaid(ns)
    wow.state.group = { "Masterlooter" }
    assert.are.equal("Hard: " .. grey("Ashla Brightwater") .. ", " .. grey("Lyra Dawnmere") .. " "
      .. grey("(trial)"), hover(101)[3])
  end)

  it("keeps a name's own bars from becoming colour codes", function()
    wow.state.group = { "Masterlooter", "Evil|cffff0000Red" }
    chooseRaid(ns, { reserves = { [100] = { holder("u1", "Evil|cffff0000Red", "HR") } } })
    assert.are.equal("Hard: Evil||cffff0000Red", hover(100)[3])
  end)

  it("also adds the names to a clicked item link", function()
    chooseRaid(ns)
    local tip = _G.ItemRefTooltip
    tip.item, tip.lines = "|Hitem:100::::::::60|h[Item]|h", {}
    for _, fn in ipairs(tip.hooks.OnTooltipSetItem) do fn(tip) end
    assert.are.same({ " ", "Bureaucracy reserves",
      "Hard: Ashla Brightwater",
      "Soft: " .. grey("Doran Vale") .. ", " .. grey("Kessa Moorfield") }, tip.lines)
  end)

  it("adds nothing for an item nobody reserved, or one with an empty list", function()
    chooseRaid(ns)
    assert.are.same({}, hover(999))
    assert.are.same({}, hover(104))
  end)

  it("adds nothing with no raid chosen, no raid loaded or not a guild run", function()
    assert.are.same({}, hover(100))
    chooseRaid(ns)
    ns.Selection.ChooseOff()
    assert.are.same({}, hover(100))
  end)

  it("adds nothing for a tooltip that is not an item", function()
    chooseRaid(ns)
    assert.are.same({}, hover(nil))
  end)

  it("adds the lines once if the game runs the item script twice", function()
    chooseRaid(ns)
    local tip = _G.GameTooltip
    hover(100)
    for _, fn in ipairs(tip.hooks.OnTooltipSetItem) do fn(tip) end
    assert.are.equal(4, #tip.lines)
  end)

  it("hooks the client's own tooltip processor when it has one", function()
    local calls = {}
    _G.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) calls[#calls + 1] = { kind, fn } end }
    _G.Enum = { TooltipDataType = { Item = 0 } }
    finally(function() _G.TooltipDataProcessor, _G.Enum = nil, nil end)
    ns = wow.start()
    wow.state.group = { "Masterlooter", "Ashla Brightwater" }
    wow.state.groupIsRaid = true
    chooseRaid(ns)
    assert.are.equal(1, #calls)
    assert.are.equal(0, calls[1][1])
    assert.is_nil(_G.GameTooltip.hooks) -- the old script isn't hooked as well
    local tip = _G.GameTooltip
    tip.lines = {}
    calls[1][2](tip, { id = 100 })
    assert.are.equal("Bureaucracy reserves", tip.lines[2])
    tip.lines = {}
    calls[1][2](tip, { id = 999 })
    calls[1][2](tip, nil)
    assert.are.same({}, tip.lines)
  end)
end)
