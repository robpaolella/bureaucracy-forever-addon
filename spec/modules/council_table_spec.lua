-- The loot council on screen (#233): the loot master's row with Loot council, the council table
-- (design/213-loot, revision 1: council, practice, boss-fight; design C's table for a council member,
-- #326), the loot master's vote, Add someone by hand, Take it back and the award.
local wow = require("spec.support.wow")

describe("the council table", function()
  local ns
  local ME, CORWIN, MAELIS, DORAN = "Ashla Brightwater", "Corwin Ashdown", "Maelis Thornbury",
    "Doran Fairweather"
  local WIL, IVO, TESSALY = "Wilhelminaar Thistlewoode", "Ivo Marchbank", "Tessaly Quill"
  local GROUP = { ME, CORWIN, MAELIS, DORAN, WIL, IVO, TESSALY }
  local CLOAK, SHROUD, CAPE = 3, 18821, 19140

  local function link(id, name)
    return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or ("Item " .. id)) .. "]|h|r"
  end
  local function holder(char, kind)
    return { user = (char:lower():gsub("%s", "")), char = char, kind = kind, trial = false }
  end
  local function member(char, class)
    return { user = (char:lower():gsub("%s", "")), char = char, role = "dps", class = class }
  end
  local function strip(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

  local function load()
    ns.Raids.Load(assert(ns.Snapshot.Validate({
      formatVersion = 1, raid = "raid00001", code = "SHY001", env = "staging", name = "Hyjal Summit",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.1.0", url = "https://example.invalid/addon" },
      officers = { ME, CORWIN },
      bosses = { { id = "b_anetheron", name = "Anetheron", trash = false, items = { 1, CLOAK } } },
      reserves = { [CLOAK] = { holder(WIL, "HR"), holder(IVO, "HR") } },
      awards = {},
      roster = { member(WIL, "warlock"), member(IVO, "rogue"), member(TESSALY, "mage") },
    }, "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid("raid00001"))
  end

  local function tick(seconds)
    for _ = 1, seconds or 1 do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
  end
  local function of(kind)
    local list = {}
    for _, m in ipairs(wow.addonMessages) do
      if m.prefix == "BFSESS1" and m.text:sub(1, 2) == kind .. ";" then list[#list + 1] = m.text end
    end
    return list
  end
  local function receive(body, sender)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, "WHISPER", sender)
  end
  local function press(button)
    wow.click(function() button.scripts.OnClick(button) end)
    wow.advance(1)
  end

  local function start(saved)
    ns = wow.start(saved and { saved = { BureaucracyForeverDB = saved } } or nil)
    wow.state.player = ME
    wow.state.group, wow.state.groupIsRaid = GROUP, true
    wow.state.lootMethod = { "master", 0, 0 }
    wow.state.items[CLOAK] = { name = "Nightmare Cloak", equip = "INVTYPE_CLOAK" }
    wow.state.items[SHROUD] = { name = "Shroud of Dusk", equip = "INVTYPE_CLOAK" }
    wow.state.items[CAPE] = { name = "Tattered Cape", equip = "INVTYPE_CLOAK" }
  end

  -- The cloak, held by the loot master and listed in its session.
  local function hold()
    local id = assert(ns.Drops.Record({ item = CLOAK, link = link(CLOAK, "Nightmare Cloak"), corpse = "c1",
      index = 1, boss = "b_anetheron" }))
    assert(ns.Drops.Take(id))
    wow.setBag(0, 1, { id = CLOAK, link = link(CLOAK, "Nightmare Cloak"), guid = "g1" })
    tick(6)
    return id
  end

  local function open()
    if not ns.Window.frame or not ns.Window.frame:IsShown() then ns.Window.Toggle() end
    ns.Window.Refresh()
    wow.advance(1)
  end
  local function row()
    for _, r in ipairs(ns.Loot.drawn.rows) do
      if r:IsShown() then return r end
    end
  end
  local function words(r)
    local list = {}
    for _, key in ipairs({ "award", "roll", "lcaward", "council", "db" }) do
      if r[key]:IsShown() then list[#list + 1] = r[key].label:GetText() end
    end
    if r.more:IsShown() then list[#list + 1] = "More" end
    return list
  end
  local function tableOf(r) return r.inset.table end
  local function lines(part)
    local list = {}
    for _, line in ipairs(part.lines) do
      if line:IsShown() then list[#list + 1] = line end
    end
    return list
  end

  local id, sid, call
  -- The loot master puts the cloak to a council of Ashla, Corwin and Doran; Wilhelminaar (wearing the
  -- Shroud), Ivo (the Cape) and Tessaly want it.
  local function council(fight, members)
    start()
    load()
    assert(ns.Council.Set(members or { CORWIN, DORAN }))
    id = hold()
    open()
    press(row().council)
    if fight then return end
    tick(6)
    sid, call = ns.Council.CopyOf(id), nil
    call = ns.SessionStore.OpenCall(ME, sid, 1).rev
  end
  local function want(name, worn)
    local text = worn and ("item:" .. worn .. "::::::::60:::::") or ""
    receive(("W;%s;1;%d;%d;%s"):format(sid, call, wow.state.time, text), name)
  end
  local function vote(from, person)
    local since
    for _, m in ipairs(ns.SessionStore.Council(ME).members) do
      if m.name == from then since = m.since end
    end
    receive(("V;%s;1;%d;%d;%d;%s"):format(sid, call, since, wow.state.time, person), from)
  end
  local function wanted()
    want(WIL, SHROUD)
    want(IVO, CAPE)
    want(TESSALY)
    tick(6)
    ns.Window.Refresh()
    wow.advance(1)
  end

  it("offers Loot council in a held copy's row, and greys it in practice mode or with no reserves", function()
    start()
    load()
    hold()
    open()
    assert.same({ "Start roll-off", "Loot council", "Disenchant/bank", "More" }, words(row()))
    assert.is_true(row().council:IsEnabled())
    assert.equal("secondary", row().council.kind)
    ns.SetPractice(true)
    open()
    assert.is_false(row().council:IsEnabled())
    assert.equal("Not in practice mode: nothing is sent to the council.", row().council.reason)
    assert.same({ nil, "not ready" }, { ns.Loot.Act(ns.Loot.Rows()[1].key, "council") })
    -- With no reserves loaded (members' mode) the council isn't chosen.
    start()
    hold()
    open()
    assert.is_false(row().council:IsEnabled())
    assert.equal("Needs reserves loaded: the council is chosen with the raid.", row().council.reason)
  end)

  it("sends the copy to the council and shows its table, Award greyed until someone wants it", function()
    council()
    local l = of("L")
    assert.equal(1, #l)
    assert.truthy(l[1]:find("^L;" .. sid .. ";1;%d+;LC;1;$"))
    local r = row()
    assert.is_true(r.lcPill:IsShown())
    assert.equal("Loot council", r.lcPill.text:GetText())
    assert.equal("With the loot council: 0 want it, 0 of 3 voted.", ns.Loot.Answer(ns.Loot.Rows()[1]))
    assert.same({ "Award", "More" }, words(r))
    assert.equal("Nobody wants it yet.", r.lcaward.reason)
    -- Greyed, it says why on hover (#379).
    GameTooltip:Hide()
    assert.is_true(wow.hover(r.lcaward))
    assert.same({ "Award", "Nobody wants it yet." }, GameTooltip.lines)
    assert.is_true(GameTooltip:IsShown())
    wow.hover(r.lcaward, "OnLeave")
    assert.is_false(GameTooltip:IsShown())
    local part = tableOf(r)
    assert.is_true(r.inset:IsShown())
    assert.truthy(strip(part.title:GetText()):find("^Loot council  sent at %d%d:%d%d · 0 want it"))
    assert.equal(0, #lines(part))
    assert.is_true(part.add:IsShown() and part.back:IsShown())
    assert.equal("Add someone by hand", part.add.label:GetText())
    assert.equal("Take it back", part.back.label:GetText())
  end)

  it("chooses last raid's council, the loot master first, when none is set yet", function()
    start()
    load()
    BureaucracyForeverDB.lastCouncil = { ME, CORWIN, "Eve Stone" }
    local held = hold()
    open()
    press(row().council)
    tick(12)
    assert.same({ ME, CORWIN }, ns.Council.Members())
    local copySid = ns.Council.CopyOf(held)
    assert.equal("LC", ns.SessionStore.OpenCall(ME, copySid, 1).mode)
  end)

  it("lists who wants it: what they wear, won tonight, reserve and votes, with the counts", function()
    council()
    wanted()
    local r = row()
    local view = ns.Loot.Council(ns.Loot.Rows()[1])
    assert.same({ IVO, TESSALY, WIL }, { view.people[1].name, view.people[2].name, view.people[3].name })
    assert.same({ "Tattered Cape", 0, "HR", 0 }, { view.people[1].worn, view.people[1].won,
      view.people[1].reserve, view.people[1].votes })
    assert.same({ "None", nil }, { view.people[2].worn, view.people[2].reserve })
    -- Three of the seven want it; nobody passed; Ashla, Corwin, Maelis and Doran haven't answered.
    assert.equal("3 want it, 0 passed, 4 haven't answered (3 without the add-on) · votes: 0 of 3",
      view.summary:match("· (.*)$"))
    assert.equal("You, Corwin and Doran haven't voted. Votes are open to the council. You award: usually the"
      .. " most votes, and a tie is your call.", view.hint)
    local part = tableOf(r)
    local shown = lines(part)
    assert.equal(3, #shown)
    assert.equal(IVO, strip(shown[1].name:GetText()))
    assert.same({ true, "classicon-rogue" }, { shown[1].icon:IsShown(), shown[1].icon.atlas })
    assert.equal("Tattered Cape", shown[1].wears:GetText())
    assert.equal("0", shown[1].won:GetText())
    assert.is_true(shown[1].hr:IsShown())
    assert.is_true(shown[2].none:IsShown())
    assert.is_true(shown[1].vote:IsShown())
    -- The inset grows with the table: heading, column labels, three lines and the hint with its buttons.
    assert.equal(10 + 12 + 8 + 22 + 1 + 3 * 28 + 8 + 2 + 24 + 10, r.inset:GetHeight())
    assert.equal(8 + 14 + 6, shown[1].name.points[1].x) -- after the class icon
    local cols = {}
    for i, col in ipairs(part.cols) do cols[i] = col:GetText() end
    assert.same({ "WANTS IT", "WEARS NOW", "WON TONIGHT", "RESERVE", "VOTES" }, cols) -- labels are upper case
    -- A tie at no votes: Award waits for the loot master's pick.
    assert.equal("A tie: pick a name in the table to award.", r.lcaward.reason)
  end)

  it("counts the loot master's own vote and the council's, and awards the most votes", function()
    council()
    wanted()
    press(lines(tableOf(row()))[3].vote) -- Wilhelminaar
    vote(CORWIN, WIL)
    vote(DORAN, IVO)
    tick(6)
    ns.Window.Refresh()
    wow.advance(1)
    local r = row()
    local shown = lines(tableOf(r))
    assert.equal(WIL, strip(shown[1].name:GetText()))
    assert.equal("2", shown[1].count:GetText())
    assert.same({ "Ashla (you)", "Corwin" },
      { shown[1].chips[1].text:GetText(), shown[1].chips[2].text:GetText() })
    assert.is_true(shown[1].yours:IsShown())
    assert.is_false(shown[1].vote:IsShown())
    assert.is_true(shown[1].fill:IsShown())
    assert.equal("With the loot council: 3 want it, 3 of 3 voted.", ns.Loot.Answer(ns.Loot.Rows()[1]))
    assert.equal("Award to Wilhelminaar", r.lcaward.label:GetText())
    assert.is_true(r.lcaward:IsEnabled())
    -- The award: Loot council, announced, the request closed with it.
    press(r.lcaward)
    local op = ns.Records.Ops("raid00001")[1]
    assert.same({ "award", WIL, "LOOT_COUNCIL" }, { op.type, op.char, op.method })
    assert.truthy(wow.sent[#wow.sent].text:find("(loot council)", 1, true))
    assert.equal("owed", ns.Drops.Get(id).state)
    tick(6)
    assert.truthy(of("R")[1]:find(";A;LOOT_COUNCIL;;" .. WIL .. ";", 1, true))
  end)

  it("names the votes that don't fit as +n, every voter in the line's tooltip", function()
    council(false, { CORWIN, DORAN, MAELIS })
    wanted()
    press(lines(tableOf(row()))[3].vote) -- Wilhelminaar
    vote(CORWIN, WIL)
    vote(DORAN, WIL)
    vote(MAELIS, WIL)
    tick(6)
    open()
    local line = lines(tableOf(row()))[1]
    assert.equal("4", line.count:GetText())
    -- The first chips that fit, then +n for the rest, all before the Vote column.
    local fit = 0
    while line.chips[fit + 1] and line.chips[fit + 1]:IsShown() do fit = fit + 1 end
    assert.is_true(fit >= 1 and fit < 4)
    for j = fit + 1, 4 do assert.is_false(line.chips[j]:IsShown()) end
    assert.same({ true, "+" .. (4 - fit) }, { line.more:IsShown(), line.more.text:GetText() })
    assert.is_true(line.more.points[1].x + line.more:GetWidth() <= line:GetWidth() - 8 - line.vote:GetWidth())
    line.scripts.OnEnter(line)
    local said = {}
    for _, text in ipairs(ns.Kit.sharedTooltip.lines) do
      if text:IsShown() then said[#said + 1] = text:GetText() end
    end
    assert.is_true(ns.Kit.sharedTooltip:IsShown())
    assert.same({ "Ashla (you)", "Corwin", "Doran", "Maelis" }, said)
    line.scripts.OnLeave(line)
    assert.is_false(ns.Kit.sharedTooltip:IsShown())
  end)

  it("gives the whole of a cut Wears now in the line's tooltip", function()
    council()
    wow.state.items[SHROUD] = { name = "Shroud of the Endless Midnight Dusk", equip = "INVTYPE_CLOAK" }
    want(WIL, SHROUD)
    tick(6)
    open()
    local line = lines(tableOf(row()))[1]
    assert.is_true(line.wears.cut)
    assert.truthy(line.wears:GetText():find("…$"))
    line.scripts.OnEnter(line)
    local said = {}
    for _, text in ipairs(ns.Kit.sharedTooltip.lines) do
      if text:IsShown() then said[#said + 1] = text:GetText() end
    end
    assert.same({ "Wears Shroud of the Endless Midnight Dusk" }, said)
    line.scripts.OnLeave(line)
    assert.is_false(ns.Kit.sharedTooltip:IsShown())
  end)

  it("lets the loot master pick a name in a tie, and picking it again lets go", function()
    council()
    wanted()
    vote(CORWIN, WIL)
    vote(DORAN, IVO)
    tick(6)
    open()
    assert.equal("A tie: pick a name in the table to award.", row().lcaward.reason)
    local shown = lines(tableOf(row()))
    press(shown[2]) -- Wilhelminaar, by name
    assert.equal("Award to Wilhelminaar", row().lcaward.label:GetText())
    -- The pick is kept through a /reload.
    local saved, time = BureaucracyForeverDB, wow.state.time
    start(saved)
    wow.state.time = time
    wow.setBag(0, 1, { id = CLOAK, link = link(CLOAK, "Nightmare Cloak"), guid = "g1" })
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    tick(6)
    open()
    assert.equal("Award to Wilhelminaar", row().lcaward.label:GetText())
    press(lines(tableOf(row()))[2])
    assert.equal("Award", row().lcaward.label:GetText())
  end)

  it("adds someone by hand from the group, and takes the item back", function()
    council()
    wanted()
    local part = tableOf(row())
    assert.same({ ME, CORWIN, DORAN, MAELIS }, ns.CouncilTable.AddList(sid, 1))
    press(part.add)
    -- Made on the window: the list it sits in would cut it off (#380).
    assert.truthy(wow.clippedBy(part.add))
    assert.is_nil(wow.clippedBy(part.menu))
    for _, item in ipairs(part.menu.rows) do
      if strip(item.text:GetText()) == MAELIS then press(item) end
    end
    tick(6)
    open()
    assert.equal(4, #lines(tableOf(row())))
    press(tableOf(row()).back)
    tick(6)
    open()
    assert.is_nil(ns.SessionStore.OpenCall(ME, sid, 1))
    assert.is_false(row().lcPill:IsShown())
    assert.same({ "Start roll-off", "Loot council", "Disenchant/bank", "More" }, words(row()))
    assert.is_false(row().inset:IsShown())
  end)

  it("holds the request in a boss fight and sends it when the fight ends", function()
    start()
    load()
    assert(ns.Council.Set({ CORWIN }))
    id = hold()
    open()
    wow.bossFight(true)
    open()
    assert.is_true(row().council:IsEnabled()) -- design B's boss-fight row
    press(row().council)
    tick(6)
    assert.same({}, of("L"))
    open()
    assert.equal("It goes to the loot council when the fight ends.", ns.Loot.Answer(ns.Loot.Rows()[1]))
    assert.same({ "More" }, words(row()))
    assert.is_true(row().lcPill:IsShown())
    assert.is_true(tableOf(row()).back:IsShown())
    assert.is_false(tableOf(row()).add:IsShown())
    wow.bossFight(false)
    tick(6)
    assert.equal(1, #of("L"))
    open()
    assert.truthy(ns.Loot.Answer(ns.Loot.Rows()[1]):find("^With the loot council"))
  end)

  it("comes back as it was after a /reload", function()
    council()
    wanted()
    press(lines(tableOf(row()))[3].vote)
    vote(CORWIN, WIL)
    tick(6)
    local saved, time = BureaucracyForeverDB, wow.state.time
    start(saved)
    wow.state.time = time
    wow.setBag(0, 1, { id = CLOAK, link = link(CLOAK, "Nightmare Cloak"), guid = "g1" })
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    tick(6)
    open()
    local r = row()
    assert.is_true(r.lcPill:IsShown())
    assert.equal("Award to Wilhelminaar", r.lcaward.label:GetText())
    local shown = lines(tableOf(r))
    assert.equal(3, #shown)
    assert.same({ WIL, "2" }, { strip(shown[1].name:GetText()), shown[1].count:GetText() })
  end)

  it("draws the same table without the loot master's actions, for a council member (#326)", function()
    council()
    wanted()
    press(lines(tableOf(row()))[3].vote)
    vote(CORWIN, WIL)
    tick(6)
    local full = ns.CouncilTable.View(sid, 1, { actions = true })
    local memberView = ns.CouncilTable.View(sid, 1)
    assert.is_false(memberView.actions)
    for i, person in ipairs(full.people) do
      local other = memberView.people[i]
      assert.same({ person.name, person.worn, person.won, person.reserve, person.votes },
        { other.name, other.worn, other.won, other.reserve, other.votes })
    end
    assert.is_nil(memberView.hint:find("You award", 1, true))
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(780, 300)
    local part = ns.CouncilTable.New(frame)
    ns.CouncilTable.Fill(part, memberView)
    -- A pill is a frame: laying it out never calls a text's methods on it.
    for _, line in ipairs(part.lines) do
      for _, pill in ipairs({ line.hr, line.sr }) do
        pill.SetJustifyH = function() error("a pill has no SetJustifyH") end
      end
    end
    assert.truthy(ns.CouncilTable.Lay(part, 780, 12))
    assert.is_false(part.add:IsShown())
    assert.is_false(part.back:IsShown())
    assert.equal(3, #lines(part))
    assert.is_true(lines(part)[1].yours:IsShown())
    -- The memberView's own vote is the row marked, and a click picks nothing.
    assert.is_true(lines(part)[1].fill:IsShown())
    press(lines(part)[2])
    assert.is_nil(ns.CouncilTable.View(sid, 1, { actions = true }).people[2].top)
  end)
end)
