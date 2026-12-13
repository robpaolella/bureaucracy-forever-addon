-- The trade reminder (#247), as design B's `reminder` state draws it (design/213-loot, revision 1): one
-- notice, "Trades running out", at 30 and at 10 minutes left, listing every copy due; never in a boss
-- fight; shown with the add-on's window closed. The owed ledger decides when a point is due (Owed,
-- #223); these tests cover what the player sees.
local wow = require("spec.support.wow")

local RAID = "raid00001"
local ME, ANA, BO = "Rae Quill", "Ana Vale", "Bo Marsh"
local TRADE = "You may trade this item with players that were also eligible to loot this item"
  .. " for the next %s."

local function link(item)
  return "|cffa335ee|Hitem:" .. item .. "::::::::60:::::|h[Item " .. item .. "]|h|r"
end

describe("the trade reminder", function()
  local ns, N, slots

  local function choose()
    ns.Raids.Load(assert(ns.Snapshot.Validate({
      formatVersion = 1, raid = RAID, code = "SMC001", env = "staging", name = "Molten Core",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.0.0", url = "https://example.invalid/addon" },
      bosses = { { id = "lb_lucifron", name = "Lucifron", trash = false, items = { 16805, 16806 } } },
      reserves = {}, awards = {},
    }, "0.1.0")), "pasted")
    assert.is_true(ns.Selection.ChooseRaid(RAID, true))
  end

  -- A held drop, awarded to `char`, its trade line saying `left`. Returns its bag slot.
  local function owe(item, char, left)
    slots = slots + 1
    local id = assert(ns.Drops.Record({ item = item, link = link(item), corpse = "c" .. slots,
      boss = "lb_lucifron" }))
    assert(ns.Drops.Take(id))
    wow.setBag(0, slots, { id = item, link = link(item), guid = "g" .. slots, trade = TRADE:format(left) })
    wow.advance(1)
    wow.click(function() assert(ns.Owed.Award(id, { char = char, user = char:lower(), method = "HR" })) end)
    return slots
  end
  local function setLeft(slot, left) wow.state.bags[0][slot].trade = TRADE:format(left) end

  local function check() wow.advance(ns.Owed.checkEvery) end
  local function shown() return N.Shown() end
  local function press(label)
    for _, b in ipairs(N.notice.actions) do
      if b.text:GetText() == label then return wow.click(function() b.scripts.OnClick(b) end) end
    end
    error("no action " .. label)
  end
  -- The drawn rows: { item, winner, time } as the notice's words, and each time's colour name.
  local function drawn()
    local list = {}
    for i, row in ipairs(N.notice.body.rows) do
      list[i] = { row.item:GetText(), row.winner:GetText(), row.time:GetText() }
    end
    return list
  end

  before_each(function()
    ns = wow.start()
    N = ns.Notice
    slots = 0
    wow.state.player = ME
    choose()
    wow.state.group, wow.state.groupIsRaid = { ME, ANA, BO }, true
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
  end)

  it("says nothing before the first point, with no window open", function()
    owe(16805, ANA, "45 minutes")
    check()
    assert.is_nil(shown())
    assert.is_nil(N.notice)
  end)

  it("shows 'Trades running out' at 30 minutes left, with the window closed, in design B's words", function()
    local slot = owe(16805, ANA, "45 minutes")
    setLeft(slot, "29 minutes")
    check()
    assert.is_nil(ns.Window.frame)
    local view = shown().view
    assert.equal("reminder", shown().key)
    assert.equal("Trades running out", view.title)
    assert.equal("These items must be traded soon, or their winners can't receive them.", view.text)
    assert.equal("Open a trade with each winner: the add-on puts their items in. This comes at 30 and 10"
      .. " minutes left, never during a boss fight.", view.small)
    assert.same({ { "|cffa335eeItem 16805|r", ANA, "29 min" } }, drawn())
    assert.same({ "Later", "Open To trade" }, { N.notice.actions[1].text:GetText(),
      N.notice.actions[2].text:GetText() })
    assert.equal("secondary", N.notice.actions[1].kind)
    assert.equal("primary", N.notice.actions[2].kind)
    assert.is_true(N.notice:IsShown())
  end)

  it("colours the time amber over 10 minutes left and red under, and the winner by class", function()
    local a = owe(16805, ANA, "45 minutes")
    local b = owe(16806, BO, "45 minutes")
    setLeft(a, "29 minutes")
    setLeft(b, "9 minutes")
    check()
    local rows = shown().view.rows
    assert.same({ "stop", "warn" }, { rows[1].tone, rows[2].tone })
    assert.equal(BO, rows[1].winner)
    assert.equal(ns.Window.ClassColour(BO), rows[1].colour)
    local body = N.notice.body.rows
    assert.same({ ns.Kit.Color("stop") }, { unpack(body[1].time.textColor, 1, 3) })
    assert.same({ ns.Kit.Color("warn") }, { unpack(body[2].time.textColor, 1, 3) })
  end)

  it("comes again at 10 minutes left, listing every copy due most urgent first", function()
    local a = owe(16805, ANA, "45 minutes")
    local b = owe(16806, BO, "45 minutes")
    setLeft(a, "29 minutes")
    setLeft(b, "25 minutes")
    check()
    assert.same({ "29 min", "25 min" }, { drawn()[2][3], drawn()[1][3] })
    press("Later")
    assert.is_nil(shown())
    setLeft(a, "9 minutes")
    setLeft(b, "24 minutes")
    check()
    assert.equal("reminder", shown().key)
    assert.same({ { "|cffa335eeItem 16805|r", ANA, "9 min" }, { "|cffa335eeItem 16806|r", BO, "24 min" } },
      drawn())
  end)

  it("keeps a long winner's name clear of the time left", function()
    local slot = owe(16805, "Wilhelminaar Thistlewoode", "45 minutes")
    setLeft(slot, "59 seconds")
    check()
    local line = N.notice.body.rows[1]
    assert.equal("under 1 min", line.time:GetText())
    local start = line.winner.points[1].x
    local ends = start + math.min(line.winner:GetStringWidth(), line.winner.cutWidth or math.huge)
    local timeAt = N.notice.body:GetWidth() - line.time:GetStringWidth()
    assert.is_true(ends <= timeAt, ends .. " runs into the time at " .. timeAt)
  end)

  it("says each point once", function()
    local slot = owe(16805, ANA, "45 minutes")
    setLeft(slot, "29 minutes")
    check()
    press("Later")
    check()
    assert.is_nil(shown())
  end)

  it("is held in a boss fight and shown when it ends", function()
    local slot = owe(16805, ANA, "45 minutes")
    wow.bossFight(true)
    setLeft(slot, "29 minutes")
    check()
    assert.is_nil(shown())
    assert.is_nil(N.Pending())
    wow.bossFight(false)
    assert.equal("reminder", shown().key)
    assert.is_true(N.notice:IsShown())
  end)

  it("closes with Later and leaves the window as it was", function()
    local slot = owe(16805, ANA, "45 minutes")
    setLeft(slot, "29 minutes")
    check()
    local notice = N.notice
    press("Later")
    assert.is_false(notice:IsShown())
    assert.is_nil(shown())
    assert.is_nil(ns.Window.frame)
  end)

  it("opens the window on To trade with Open To trade", function()
    local slot = owe(16805, ANA, "45 minutes")
    setLeft(slot, "29 minutes")
    check()
    ns.Loot.SelectTab("drops")
    local notice = N.notice
    press("Open To trade")
    assert.is_false(notice:IsShown())
    assert.is_true(ns.Window.frame:IsShown())
    assert.is_true(ns.Window.sections.loot.frame:IsShown())
    assert.equal("trade", ns.Loot.Tab())
  end)

  it("also opens To trade when the window is open on another section", function()
    local slot = owe(16805, ANA, "45 minutes")
    ns.Window.Open("settings")
    setLeft(slot, "29 minutes")
    check()
    press("Open To trade")
    assert.equal("trade", ns.Loot.Tab())
    assert.is_true(ns.Window.sections.loot.frame:IsShown())
  end)
end)
