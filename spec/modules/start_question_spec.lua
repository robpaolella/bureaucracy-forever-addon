local wow = require("spec.support.wow")

local NOW = 1792000000
local ZOE, BO = "Zoé Brûlé", "Bo Marsh"
local MC = { name = "Molten Core", id = 409, type = "raid" }
local ONY = { name = "Onyxia's Lair", id = 249, type = "raid" }
local ZG = { name = "Zul'Gurub", id = 309, type = "raid" }
local OUTSIDE = { name = "Eastern Kingdoms", id = 0, type = "none" }

local function holder(user, char, kind)
  return { user = user, char = char, kind = kind, trial = false }
end

-- A raid's snapshot as the site's tree; fields override the rest. Molten Core, under way.
local function raidTree(id, fields)
  local tree = {
    formatVersion = 1, raid = id, code = "S" .. id:sub(-5):upper(), env = "staging", name = "Molten Core",
    startsAt = NOW - 1800, durationMin = 240, instance = 409, generated = NOW - 10000,
    addon = { version = "0.0.0", url = "https://example.invalid/addon" },
    bosses = {}, awards = {},
    roster = { { user = "u1", char = "Ashla Brightwater", role = "dps", class = "mage" },
      { user = "u2", char = "Doran Vale", role = "dps", class = "rogue" } },
    reserves = { [100] = { holder("u1", "Ashla Brightwater", "HR"), holder("u2", "Doran Vale", "SR") } },
  }
  for k, v in pairs(fields or {}) do tree[k] = v end
  return tree
end

local MC_RAID = raidTree("raid00001")
local ONY_RAID = raidTree("raid00002", { name = "Onyxia's Lair", instance = 249, startsAt = NOW + 7200 })
local MC_TWO = raidTree("raid00003", { name = "Molten Core: second team", startsAt = NOW - 900 })

local function day(tree) return os.date("%a %d %b", tree.startsAt) end
local function white(text) return "|cffffffff" .. text .. "|r" end
local function matches(text) return text .. " (Matches)" end

describe("the raid question", function()
  local ns

  local function receive(body, sender)
    wow.fire("CHAT_MSG_ADDON", "BFLOOT1", body, "RAID", sender)
  end

  -- The session: player in a raid group with the others, the raids loaded, logged in outside.
  -- options: player, group, users (the others running the add-on), raids, leader, lootMethod.
  local function start(options)
    options = options or {}
    ns = wow.start()
    wow.state.player = options.player or "Konvett"
    wow.state.group = options.group or { wow.state.player, ZOE, BO }
    wow.state.groupIsRaid = options.groupIsRaid ~= false
    wow.state.groupLeader = options.leader or wow.state.player
    wow.state.lootMethod = options.lootMethod or { "master", 0, 0 }
    for _, tree in ipairs(options.raids or { MC_RAID, ONY_RAID }) do
      ns.Raids.Load(assert(ns.Snapshot.Validate(tree, "0.0.0")), "inbox")
    end
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    for _, name in ipairs(options.users or {}) do receive("P;0", name) end
    -- The login's P and H messages go out, paced, before the session goes on.
    for _ = 1, 3 do wow.advance(1) end
  end

  -- A loading screen into instance, then the wait (5 seconds unless given).
  local function enter(instance, seconds, reloading)
    wow.state.instance = instance
    wow.fire("PLAYER_ENTERING_WORLD", false, reloading or false)
    wow.advance(seconds or 5)
  end

  -- The notice on screen, or nil.
  local function frame()
    local shown = ns.StartQuestion.Shown()
    return shown and shown.notice or nil
  end

  -- What the question shows: its texts, rows ({ picked, name (with " (Matches)" for the suggestion),
  -- facts }) and buttons ({ label, enabled }), left to right.
  local function view()
    local f = frame()
    if not f or not f:IsShown() then return nil end
    local rows, buttons = {}, {}
    for _, r in ipairs(f.optionRows) do
      local name = r.text:GetText() .. (r.matches and " (Matches)" or "")
      rows[#rows + 1] = { r.selected, name, r.sub:GetText() }
    end
    for _, b in ipairs(f.actions) do buttons[#buttons + 1] = { b.text:GetText(), b:IsEnabled() } end
    return { title = f.title:GetText(), lead = f.lead:GetText(),
      hint = f.hint and f.hint:GetText() or nil,
      note = f.warn and f.warn.text:GetText() or nil, rows = rows, buttons = buttons }
  end

  local function press(label)
    for _, b in ipairs(frame().actions) do
      if b.text:GetText() == label then
        assert.is_true(b:IsEnabled(), label .. " is disabled")
        return wow.click(function() b.scripts.OnClick(b) end)
      end
    end
    error("no button " .. label)
  end

  local function pick(i)
    local r = frame().optionRows[i]
    wow.click(function() r.scripts.OnClick(r) end)
  end

  local function selection() return { ns.db.activeBy, ns.db.activeRaid, ns.db.chosenBy } end

  local function selectionMessages()
    local list = {}
    for _, m in ipairs(wow.addonMessages) do
      if m.text:find("^S;") then list[#list + 1] = m.text end
    end
    return list
  end

  local function awards(raidId, count)
    ns.db.awards = ns.db.awards or {}
    ns.db.awards[raidId] = {}
    for i = 1, count do
      ns.db.awards[raidId][i] = { key = "k" .. i, item = 100, char = "Ashla", method = "HR" }
    end
  end

  local function when(tree) return os.date("%a %H:%M", tree.startsAt) .. " · 2 signed up" end
  local MC_ROW = { matches("Molten Core"), when(MC_RAID) }
  local ONY_ROW = { "Onyxia's Lair", when(ONY_RAID) }
  local OFF_ROW = { "Not a guild run", "The add-on stays off until you leave the group" }
  local function picked(on, r) return { on, r[1], r[2] } end

  describe("on entering a raid instance in a raid group", function()
    it("asks the chooser after waiting 5 seconds, by a timer, drawing only (ask-raid)", function()
      start({ users = { ZOE } })
      wow.state.instance = MC
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      wow.advance(4.9)
      assert.is_nil(view())
      wow.advance(0.1)
      assert.are.same({
        title = "Is this a guild run?",
        lead = "You've entered " .. white("Molten Core") .. " with a raid group. Which raid is this?",
        rows = { picked(true, MC_ROW), picked(false, ONY_ROW), picked(false, OFF_ROW) },
        buttons = { { "Decide later", true }, { "Start", true } },
      }, view())
      assert.are.same({}, wow.sent)
      assert.are.same({}, wow.blocked)
      assert.are.same({}, selectionMessages())
      assert.are.equal("none", ns.Selection.ActiveBy())
    end)

    it("chooses the picked raid on Start and shares it with the group", function()
      start({ users = { ZOE } })
      enter(MC)
      press("Start")
      assert.is_nil(view())
      assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
      assert.are.same({ "S;S00001;" .. NOW .. ";Konvett" }, selectionMessages())
      assert.are.same({}, wow.sent)
    end)

    it("can pick another raid instead of the suggestion", function()
      start()
      enter(MC)
      pick(2)
      assert.are.same({ picked(false, MC_ROW), picked(true, ONY_ROW), picked(false, OFF_ROW) }, view().rows)
      press("Start")
      assert.are.same({ "chosen", "raid00002", "Konvett" }, selection())
    end)

    it("pre-selects none when two raids for the instance are under way (ask-overlap)", function()
      start({ raids = { MC_RAID, MC_TWO, ONY_RAID } })
      enter(MC)
      local v = view()
      assert.are.equal("You've entered " .. white("Molten Core") .. " with a raid group. Two raid events for "
        .. "Molten Core are under way. Which one is this?", v.lead)
      assert.are.same({ picked(false, MC_ROW),
        { false, matches("Molten Core: second team"), when(MC_TWO) },
        picked(false, ONY_ROW), picked(false, OFF_ROW) }, v.rows)
      assert.are.same({ { "Decide later", true }, { "Start", false } }, v.buttons)
      pick(2)
      assert.are.same({ "Start", true }, view().buttons[2])
      press("Start")
      assert.are.same({ "chosen", "raid00003", "Konvett" }, selection())
    end)

    it("pre-selects none when two raids for the instance start at the same soonest time", function()
      local later = raidTree("raid00004", { name = "Onyxia's Lair: second team", instance = 249,
        startsAt = ONY_RAID.startsAt })
      start({ raids = { MC_RAID, ONY_RAID, later } })
      enter(ONY)
      local v = view()
      assert.are.equal("You've entered " .. white("Onyxia's Lair")
        .. " with a raid group. Which raid is this?", v.lead)
      for i = 1, 4 do assert.is_false(v.rows[i][1]) end
      assert.are.same({ "Start", false }, v.buttons[2])
    end)

    it("names the instance and lists the raids anyway when none matches (ask-nomatch)", function()
      start()
      enter(ZG)
      assert.are.same({
        title = "Is this a guild run?",
        lead = "You've entered " .. white("Zul'Gurub") .. " with a raid group.",
        hint = "No raid event is set for Zul'Gurub (instance 309). If this is a custom raid, an officer can "
          .. "enter 309 as its In-game instance number on the guild site.",
        rows = { { false, "Molten Core", MC_ROW[2] }, picked(false, ONY_ROW),
          picked(false, OFF_ROW) },
        buttons = { { "Decide later", true }, { "Start", false } },
      }, view())
    end)

    it("says so when master loot is off (ask-fallback)", function()
      start({ lootMethod = { "group", 0, 0 } })
      enter(MC)
      assert.are.equal("You're asked because master loot is off and you lead the raid. Turn master loot on "
        .. "to hand out items with the pop-up.", view().note)
      assert.are.same(picked(true, MC_ROW), view().rows[1])
      start({ lootMethod = { "group", 0, 0 }, leader = "Cy Stone", group = { "Konvett", ZOE, "Cy Stone" } })
      enter(MC)
      assert.are.equal("You're asked because master loot is off. Turn master loot on to hand out items with "
        .. "the pop-up.", view().note)
    end)

    it("has no note when master loot is on", function()
      start()
      enter(MC)
      assert.is_nil(view().note)
    end)

    it("doesn't offer a raid that left the list, though its awards are kept (#187)", function()
      start({ raids = {} })
      ns.Raids.ReplaceInbox({ assert(ns.Snapshot.Validate(MC_RAID, "0.0.0")) })
      assert.is_true(ns.Selection.ChooseRaid(MC_RAID.raid, true))
      ns.Records.Award({ id = "aw-00000001", boss = "lb_lucifron", item = 100, char = "Ashla Brightwater",
        user = "u_ashla", method = "HR", roll = 91 })
      ns.Raids.ReplaceInbox({})
      assert.are.equal(1, #ns.Raids.Unloaded())
      ns.Selection.Clear()
      -- Another raid stays loaded, so the add-on is in officer mode and asks (#220).
      ns.Raids.Load(assert(ns.Snapshot.Validate(ONY_RAID, "0.0.0")), "pasted")
      enter(MC)
      for _, row in ipairs(view().rows) do
        assert.is_nil(row[2]:find("Molten Core", 1, true))
      end
    end)

    it("asks no one when no raid is loaded: a members' mode copy is never the chooser (#220)", function()
      start({ raids = {} })
      enter(MC)
      assert.is_nil(view())
      assert.is_nil(ns.Hub.Chooser())
    end)

    it("records nothing for not a guild run, and never asks again in that group", function()
      start()
      enter(MC)
      pick(3)
      press("Start")
      assert.are.same({ "off", nil, "Konvett" }, selection())
      assert.are.same({ "S;-;" .. NOW .. ";Konvett" }, selectionMessages())
      enter(ONY)
      assert.is_nil(view())
    end)

    it("leaves the selection on Decide later, and asks again on the next entry, the same one too", function()
      start()
      enter(MC)
      press("Decide later")
      assert.is_nil(view())
      assert.are.equal("none", ns.Selection.ActiveBy())
      assert.are.same({}, selectionMessages())
      enter(OUTSIDE)
      assert.is_nil(view())
      enter(MC)
      assert.are.equal("Is this a guild run?", view().title)
    end)

    it("closes with Escape, changing nothing, as Decide later does", function()
      start()
      enter(MC)
      ns.StartQuestion.frame:Hide()
      assert.is_nil(ns.StartQuestion.Shown())
      assert.are.equal("none", ns.Selection.ActiveBy())
    end)

    it("closes by itself when the selection changes under it, with no old window", function()
      start()
      ns.UI = nil
      enter(MC)
      assert.is_not_nil(view())
      ns.Selection.Apply("S00009", NOW + 5, ZOE)
      assert.is_nil(ns.StartQuestion.Shown())
    end)

    it("stays open when the selection is set again without changing", function()
      start()
      ns.UI = nil
      enter(MC)
      ns.Selection.Clear()
      assert.is_not_nil(view())
    end)
  end)

  describe("who is asked", function()
    -- Each add-on in the group, as the players in users, hears P from the others and enters.
    local function asked(users, options)
      local list = {}
      for _, player in ipairs(users) do
        local others = {}
        for _, other in ipairs(users) do
          if other ~= player then others[#others + 1] = other end
        end
        start({ player = player, group = { "Konvett", ZOE, BO, "Cy Stone" }, users = others,
          leader = options.leader, lootMethod = options.lootMethod })
        enter(MC)
        if view() then list[#list + 1] = player end
      end
      return list
    end

    local USERS = { "Konvett", ZOE, BO }

    it("is the loot master when master loot is on and they run the add-on", function()
      assert.are.same({ BO }, asked(USERS, { lootMethod = { "master", 2, 3 }, leader = ZOE }))
    end)

    it("is the raid leader when the loot master doesn't run it, or master loot is off", function()
      assert.are.same({ ZOE }, asked(USERS, { lootMethod = { "master", 3, 4 }, leader = ZOE }))
      assert.are.same({ ZOE }, asked(USERS, { lootMethod = { "group", 0, 0 }, leader = ZOE }))
    end)

    it("is the first add-on user by name when neither runs it", function()
      assert.are.same({ BO }, asked(USERS, { lootMethod = { "master", 3, 4 }, leader = "Cy Stone" }))
    end)

    it("is the new chooser, in the instance, when the one asked leaves the group", function()
      start({ group = { "Konvett", ZOE, BO }, users = { ZOE }, leader = ZOE, lootMethod = { "group", 0, 0 } })
      enter(MC)
      assert.is_nil(view())
      wow.state.group = { "Konvett", BO }
      wow.fire("GROUP_ROSTER_UPDATE")
      wow.advance(5)
      assert.are.equal("Is this a guild run?", view().title)
    end)

    describe("when the one asked goes offline", function()
      local function setup()
        start({ group = { "Konvett", ZOE, BO }, users = { ZOE }, leader = ZOE,
          lootMethod = { "group", 0, 0 } })
        enter(MC)
        assert.is_nil(view())
      end

      it("asks the next chooser after the wait, on either event", function()
        for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_MEMBER_DISABLE" }) do
          setup()
          wow.state.offline = { [ZOE] = true }
          wow.fire(event, "raid1")
          assert.is_nil(view())
          wow.advance(5)
          assert.are.equal("Is this a guild run?", view().title)
        end
      end)

      it("asks only once when they are back within the wait", function()
        setup()
        wow.state.offline = { [ZOE] = true }
        wow.fire("PARTY_MEMBER_DISABLE", "raid1")
        wow.advance(2)
        wow.state.offline = nil
        wow.fire("PARTY_MEMBER_ENABLE", "raid1")
        wow.advance(5)
        assert.is_nil(view())
      end)

      it("doesn't ask again for an answered run when they come back", function()
        setup()
        wow.state.offline = { [ZOE] = true }
        wow.fire("PARTY_MEMBER_DISABLE", "raid1")
        wow.advance(5)
        pick(3)
        press("Start")
        assert.are.equal("off", ns.Selection.ActiveBy())
        wow.state.offline = nil
        wow.fire("PARTY_MEMBER_ENABLE", "raid1")
        wow.advance(5)
        assert.is_nil(view())
      end)
    end)

    it("asks after the wait on joining a raid group inside the instance", function()
      start({ groupIsRaid = false })
      wow.state.group = nil
      wow.fire("GROUP_ROSTER_UPDATE")
      enter(MC)
      assert.is_nil(view())
      wow.state.group, wow.state.groupIsRaid = { "Konvett", ZOE }, true
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.is_nil(view())
      wow.advance(5)
      assert.are.equal("Is this a guild run?", view().title)
    end)

    it("closes the question when the player leaves the group, or another officer chooses", function()
      start({ users = { ZOE } })
      enter(MC)
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.is_nil(view())
      start({ users = { ZOE } })
      enter(MC)
      receive("S;S00002;" .. (NOW + 1) .. ";" .. ZOE, ZOE)
      assert.is_nil(view())
      assert.are.same({ "chosen", "raid00002", ZOE }, selection())
    end)
  end)

  describe("asking again", function()
    -- Molten Core chosen with count awards, then a corpse run or another instance.
    local function chosen(count)
      start()
      enter(MC)
      press("Start")
      -- The council's U waits for its first stamp: let the clock catch up, so the queue is clear.
      for _ = 1, 3 do
        wow.state.time = wow.state.time + 1
        wow.advance(1)
      end
      awards("raid00001", count or 0)
      wow.addonMessages = {}
    end

    it("in a different instance, with its raid pre-selected and the awards kept (ask-again)", function()
      chosen(12)
      enter(OUTSIDE)
      enter(ONY)
      assert.are.same({
        title = "Bureaucracy Forever",
        lead = "You've entered " .. white("Onyxia's Lair") .. ". Switch the raid to "
          .. white("Onyxia's Lair · " .. day(ONY_RAID)) .. "?",
        hint = "Your 12 Molten Core awards stay with that raid and are still sent to the site.",
        rows = {},
        buttons = { { "Keep Molten Core", true }, { "Not a guild run", true }, { "Switch", true } },
      }, view())
      press("Switch")
      assert.are.same({ "chosen", "raid00002", "Konvett" }, selection())
      assert.are.equal(12, #ns.Raids.Awards("raid00001"))
      assert.are.equal(1, #selectionMessages())
    end)

    it("says one award in the singular, and nothing with none", function()
      chosen(1)
      enter(ONY)
      assert.are.equal("Your 1 Molten Core award stays with that raid and is still sent to the site.",
        view().hint)
      press("Keep Molten Core")
      chosen(0)
      enter(ONY)
      assert.is_nil(view().hint)
    end)

    it("keeps the raid on Keep, and doesn't ask again on a corpse run there", function()
      chosen(12)
      enter(ONY)
      press("Keep Molten Core")
      assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
      assert.are.same({}, selectionMessages())
      enter(OUTSIDE)
      enter(ONY)
      assert.is_nil(view())
      enter(MC)
      enter(ONY)
      assert.is_truthy(view())
    end)

    it("still doesn't ask there after a /reload, then a corpse run", function()
      chosen(12)
      enter(ONY)
      press("Keep Molten Core")
      local db = ns.db
      ns = wow.start({ saved = { BureaucracyForeverDB = db } })
      wow.state.player, wow.state.group, wow.state.groupIsRaid = "Konvett", { "Konvett", ZOE, BO }, true
      wow.state.groupLeader, wow.state.lootMethod = "Konvett", { "master", 0, 0 }
      wow.state.instance = ONY
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      enter(OUTSIDE)
      enter(ONY)
      assert.is_nil(view())
      assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
    end)

    it("asks again there once the raid is changed", function()
      chosen(12)
      enter(ONY)
      press("Keep Molten Core")
      wow.state.time = NOW + 60
      ns.Selection.ChooseRaid("raid00002", true)
      ns.Selection.ChooseRaid("raid00001", true)
      enter(ONY)
      assert.are.equal("Bureaucracy Forever", view().title)
    end)

    it("says so when master loot is off", function()
      chosen(12)
      wow.state.lootMethod = { "group", 0, 0 }
      enter(ONY)
      assert.are.equal("You're asked because master loot is off and you lead the raid. Turn master loot on "
        .. "to hand out items with the pop-up.", view().note)
      press("Keep Molten Core")
      enter(ZG)
      assert.is_truthy(view().note)
    end)

    it("can make it not a guild run", function()
      chosen(12)
      enter(ONY)
      press("Not a guild run")
      assert.are.same({ "off", nil, "Konvett" }, selection())
    end)

    it("lists the raids when the new instance has no single suggestion", function()
      chosen(12)
      enter(ZG)
      local v = view()
      assert.are.same({ "Bureaucracy Forever",
        "You've entered " .. white("Zul'Gurub") .. ". Which raid event is this?",
        "No raid event is set for Zul'Gurub (instance 309). If this is a custom raid, an officer can enter "
        .. "309 as its In-game instance number on the guild site. Your 12 Molten Core awards stay "
        .. "with that raid and are still sent to the site." }, { v.title, v.lead, v.hint })
      assert.are.same({ { "Keep Molten Core", true }, { "Start", false } }, v.buttons)
      pick(2)
      press("Start")
      assert.are.same({ "chosen", "raid00002", "Konvett" }, selection())
    end)

    it("never after /reload, a corpse run or re-entering the same instance", function()
      chosen(12)
      enter(ONY, 5, true)
      assert.is_nil(view())
      wow.fire("GROUP_ROSTER_UPDATE")
      wow.advance(5)
      assert.is_nil(view())
      enter(OUTSIDE)
      enter(MC)
      assert.is_nil(view())
      enter(MC)
      assert.is_nil(view())
    end)

    it("never when the selected raid has no instance number, or isn't loaded here", function()
      local custom = raidTree("raid00001")
      custom.instance = nil
      start({ raids = { custom, ONY_RAID } })
      ns.Selection.ChooseRaid("raid00001")
      enter(ONY)
      assert.is_nil(view())
      ns.Selection.Apply("S00009", NOW + 5, ZOE)
      enter(MC)
      assert.is_nil(view())
    end)

    it("never in a dungeon with no event, or a party in a raid instance", function()
      start()
      enter({ name = "The Stockade", id = 34, type = "party" })
      assert.is_nil(view())
      start({ groupIsRaid = false, group = { "Konvett", ZOE } })
      enter(MC)
      assert.is_nil(view())
    end)

    it("keeps the selection when master loot is set later, and the new loot master isn't asked", function()
      start({ player = BO, users = { ZOE }, leader = ZOE, lootMethod = { "group", 0, 0 } })
      receive("S;S00001;" .. NOW .. ";" .. ZOE, ZOE)
      enter(MC)
      assert.is_nil(view())
      wow.state.lootMethod = { "master", 0, 0 }
      wow.fire("GROUP_ROSTER_UPDATE")
      wow.advance(5)
      enter(OUTSIDE)
      enter(MC)
      assert.is_nil(view())
      assert.are.same({ "chosen", "raid00001", ZOE }, selection())
    end)
  end)

  describe("in a dungeon", function()
    local DM = { name = "The Deadmines", id = 36, type = "party" }
    local SFK = { name = "Shadowfang Keep", id = 33, type = "party" }
    local STOCK = { name = "The Stockade", id = 34, type = "party" }
    local DM_RAID = raidTree("raid00010", { name = "The Deadmines", instance = 36 })
    local SFK_RAID = raidTree("raid00011", { name = "Shadowfang Keep", instance = 33 })

    -- A party (not a raid group) with the dungeon events loaded; options override start's.
    local function party(options)
      local o = { groupIsRaid = false, raids = { DM_RAID, SFK_RAID }, users = { ZOE } }
      for k, v in pairs(options or {}) do o[k] = v end
      start(o)
    end

    local function asks() return view() ~= nil end

    it("asks the party chooser after 5 seconds, with the event pre-selected and its own wording", function()
      party()
      wow.state.instance = DM
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      wow.advance(4.9)
      assert.is_nil(view())
      wow.advance(0.1)
      local v = view()
      assert.are.equal("You've entered " .. white("The Deadmines") .. " with your group. "
        .. "Which raid is this?", v.lead)
      assert.is_true(v.rows[1][1])
      assert.is_false(v.rows[2][1])
      assert.are.same({}, wow.sent)
      assert.are.same({}, wow.blocked)
      press("Start")
      assert.are.same({ "chosen", "raid00010", "Konvett" }, selection())
    end)

    it("asks the same in a raid group inside the dungeon", function()
      party({ groupIsRaid = true })
      enter(DM)
      assert.is_true(view().rows[1][1])
      assert.is_truthy(view().lead:find("with your group", 1, true))
    end)

    it("says the leader leads the group when master loot is off", function()
      party({ lootMethod = { "group", 0, 0 } })
      enter(DM)
      assert.are.equal("You're asked because master loot is off and you lead the group. Turn master loot on "
        .. "to hand out items with the pop-up.", view().note)
    end)

    it("asks nothing with no candidate, alone, or without a group", function()
      party()
      enter(STOCK)
      assert.is_false(asks())
      party({ group = { "Konvett" }, users = {} })
      enter(DM)
      assert.is_false(asks())
      party({ group = {} })
      wow.state.group = nil
      enter(DM)
      assert.is_false(asks())
    end)

    it("asks nothing for an ended candidate or one over 12 hours ahead, and asks at exactly 12", function()
      local function with(fields)
        party({ raids = { raidTree("raid00010", fields) } })
        enter(DM)
        return asks()
      end
      assert.is_false(with({ instance = 36, startsAt = NOW - 5 * 3600 }))
      assert.is_false(with({ instance = 36, startsAt = NOW + 12 * 3600 + 1 }))
      assert.is_true(with({ instance = 36, startsAt = NOW + 12 * 3600 }))
    end)

    it("lists the events with none picked for two under way, or two tied at the soonest start", function()
      party({ raids = { DM_RAID, raidTree("raid00012", { instance = 36, startsAt = NOW - 900 }) } })
      enter(DM)
      for _, r in ipairs(view().rows) do assert.is_false(r[1]) end
      party({ raids = { raidTree("raid00010", { instance = 36, startsAt = NOW + 3600 }),
        raidTree("raid00012", { instance = 36, startsAt = NOW + 3600 }) } })
      enter(DM)
      for _, r in ipairs(view().rows) do assert.is_false(r[1]) end
      assert.is_true(asks())
    end)

    it("asks in any instance type but party, and not for a missing type or number", function()
      party()
      enter({ name = "The Deadmines", id = 36, type = "scenario" })
      assert.is_true(asks())
      for _, i in ipairs({ { name = "X", id = 36, type = "" }, { name = "X", id = 36 },
        { name = "X", type = "party" }, { name = "X", id = 0, type = "party" } }) do
        party()
        enter(i)
        assert.is_false(asks())
      end
    end)

    describe("who is asked in a party", function()
      local function asked(users, options)
        local list = {}
        for _, player in ipairs(users) do
          local others = {}
          for _, other in ipairs(users) do
            if other ~= player then others[#others + 1] = other end
          end
          party({ player = player, group = { "Konvett", ZOE, BO }, users = others, leader = options.leader,
            lootMethod = options.lootMethod })
          enter(DM)
          if view() then list[#list + 1] = player end
        end
        return list
      end
      local USERS = { "Konvett", ZOE, BO }

      it("is the loot master, else the party leader, else the first add-on user by name", function()
        assert.are.same({ BO }, asked(USERS, { lootMethod = { "master", 2, 3 }, leader = ZOE }))
        assert.are.same({ ZOE }, asked(USERS, { lootMethod = { "group", 0, 0 }, leader = ZOE }))
        assert.are.same({ BO }, asked(USERS, { lootMethod = { "master", 3, 4 }, leader = "Cy Stone" }))
      end)

      it("asks the next chooser when the one asked goes offline, on either event", function()
        for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_MEMBER_DISABLE" }) do
          party({ leader = ZOE, lootMethod = { "group", 0, 0 } })
          enter(DM)
          assert.is_nil(view())
          wow.state.offline = { [ZOE] = true }
          wow.fire(event, "party1")
          assert.is_nil(view())
          wow.advance(5)
          assert.is_true(asks())
        end
      end)

      it("asks the next chooser when the one asked leaves, and closes on another officer's choice", function()
        party({ leader = ZOE, lootMethod = { "group", 0, 0 } })
        enter(DM)
        assert.is_nil(view())
        wow.state.group = { "Konvett", BO }
        wow.fire("GROUP_ROSTER_UPDATE")
        wow.advance(5)
        assert.is_true(asks())
        receive("S;S00010;" .. (NOW + 1) .. ";" .. BO, BO)
        assert.is_nil(view())
        assert.are.same({ "chosen", "raid00010", BO }, selection())
      end)
    end)

    it("doesn't ask again when the party becomes a raid group inside, but does in a raid instance", function()
      party()
      enter(DM)
      press("Decide later")
      wow.state.groupIsRaid = true
      wow.fire("GROUP_ROSTER_UPDATE")
      wow.advance(5)
      assert.is_nil(view())
      party({ raids = { MC_RAID } })
      enter(MC)
      wow.advance(5)
      assert.is_nil(view())
      wow.state.groupIsRaid = true
      wow.fire("GROUP_ROSTER_UPDATE")
      wow.advance(5)
      assert.is_true(asks())
    end)

    it("asks nothing when leaving during the wait, and once about B moving from A to B", function()
      party()
      enter(DM, 2)
      enter(OUTSIDE, 10)
      assert.is_nil(view())
      enter(DM, 2)
      enter(SFK, 5)
      assert.is_truthy(view().lead:find("Shadowfang Keep", 1, true))
      wow.advance(10)
      assert.is_true(asks())
    end)

    it("asks again after Decide later, but not once the event is chosen", function()
      party()
      enter(DM)
      press("Decide later")
      enter(OUTSIDE)
      enter(DM)
      assert.is_true(asks())
      press("Start")
      enter(OUTSIDE)
      enter(DM)
      assert.is_nil(view())
    end)

    it("asks again for another dungeon with a candidate, and nothing for one without", function()
      party()
      enter(DM)
      press("Start")
      enter(SFK)
      assert.is_truthy(view().lead:find("Switch the raid to", 1, true))
      press("Keep The Deadmines")
      enter(STOCK)
      assert.is_nil(view())
      assert.are.same({ "chosen", "raid00010", "Konvett" }, selection())
    end)

    it("asks on joining a party inside the dungeon, and closes when leaving it", function()
      party({ group = {} })
      wow.state.group = nil
      enter(DM)
      assert.is_nil(view())
      wow.state.group = { "Konvett", ZOE }
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.is_nil(view())
      wow.advance(5)
      assert.is_true(asks())
      wow.state.group = nil
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.is_nil(view())
    end)

    it("never asks after /reload", function()
      party()
      enter(DM, 5, true)
      assert.is_nil(view())
    end)
  end)

  describe("from Choose a raid on the gone notice (ask-gone)", function()
    it("lists only the raids still loaded, nothing picked", function()
      ns = wow.start({ inbox = { formatVersion = 1, written = NOW - 1000, raids = {
        { snapshot = MC_RAID }, { snapshot = ONY_RAID } } } })
      ns.Selection.ChooseRaid("raid00001")
      local db = ns.db
      ns = wow.start({ saved = { BureaucracyForeverDB = db },
        inbox = { formatVersion = 1, written = NOW, raids = { { snapshot = ONY_RAID } } } })
      wow.state.player = "Konvett"
      local choose = ns.Notice.notice.actions[2]
      assert.are.equal("Choose a raid", choose.text:GetText())
      wow.click(function() choose.scripts.OnClick(choose) end)
      assert.is_nil(ns.Notice.Shown())
      assert.are.same({
        title = "Is this a guild run?",
        lead = white("Molten Core · " .. day(MC_RAID)) .. " has left the helper's list. If this is still a "
          .. "guild run, pick its raid event. If not, choose the last option.",
        rows = { picked(false, ONY_ROW), picked(false, OFF_ROW) },
        buttons = { { "Decide later", true }, { "Start", false } },
      }, view())
      pick(1)
      press("Start")
      assert.are.same({ "chosen", "raid00002", "Konvett" }, selection())
      assert.is_nil(ns.Selection.Gone())
    end)
  end)

  describe("its decisions as data (no frames read)", function()
    local Q
    local function enterAt(instance)
      wow.state.instance = instance
    end

    before_each(function()
      start()
      Q = ns.StartQuestion
    end)

    it("says an entry question is due while no raid is chosen, and why", function()
      local kind, reason = Q.Due(409)
      assert.are.equal("entry", kind)
      assert.are.equal("no raid is chosen", reason)
    end)

    it("says ask-again is due in a different instance, and nothing is due when off or the same", function()
      ns.Selection.ChooseRaid("raid00001")
      local kind, reason = Q.Due(249)
      assert.are.equal("again", kind)
      assert.are.equal("the instance differs from the selected raid's", reason)
      assert.is_nil(Q.Due(409))
      ns.Selection.ChooseOff()
      assert.is_nil(Q.Due(249))
    end)

    it("builds the entry built with the suggestion, the rows and Start needing a pick", function()
      enterAt(MC)
      local built, suggested = Q.Question("entry", 409, "Molten Core", true)
      assert.are.equal("Is this a guild run?", built.title)
      assert.are.equal("raid00001", suggested)
      assert.are.equal(2, #built.rows)
      assert.are.equal("Start", built.buttons[1].label)
      assert.is_true(built.buttons[1].needsPick)
      assert.are.equal("Decide later", built.buttons[2].label)
    end)

    it("builds the ask-again built with a suggestion to switch to", function()
      ns.Selection.ChooseRaid("raid00001")
      local built, suggested = Q.Question("again", 249, "Onyxia's Lair", true)
      assert.is_nil(suggested)
      assert.are.equal("Bureaucracy Forever", built.title)
      assert.are.equal("Switch", built.buttons[1].label)
      assert.are.equal("Keep Molten Core", built.buttons[2].label)
      assert.are.equal("Not a guild run", built.buttons[3].label)
    end)

    it("builds the gone built listing the loaded raids", function()
      local built, suggested = Q.Question("gone")
      assert.is_nil(suggested)
      assert.are.equal("Is this a guild run?", built.title)
      assert.are.equal(2, #built.rows)
      assert.is_nil(Q.Question("nonsense"))
    end)

    it("puts Not a guild run after the rows, and no choices for a built without rows", function()
      local choices = Q.Choices({ rows = { { choice = "raid00001" } } }, "off")
      assert.are.equal(2, #choices)
      assert.is_false(choices[1].picked)
      assert.is_true(choices[2].picked)
      assert.is_false(Q.Choices({ rows = { { choice = "raid00001" } } })[2].picked)
      assert.are.equal("off", choices[2].choice)
      assert.are.equal("Not a guild run", choices[2].name)
      assert.is_nil(Q.Choices({ buttons = {} }))
    end)

    it("enables Start only with a pick, giving the reason when it isn't", function()
      local built = { buttons = { { label = "Start", needsPick = true }, { label = "Decide later" } } }
      local without = Q.Buttons(built, nil)
      assert.is_false(without[1].enabled)
      assert.are.equal("Pick a raid, or Not a guild run, first", without[1].reason)
      assert.is_true(without[2].enabled)
      assert.is_nil(without[2].reason)
      local with = Q.Buttons(built, "off")
      assert.is_true(with[1].enabled)
      assert.is_nil(with[1].reason)
    end)

    it("reports the picked row and the kind on screen, and nothing with no question", function()
      assert.is_nil(Q.Picked())
      assert.is_nil(Q.Showing())
      enter(MC)
      assert.are.equal("entry", Q.Showing())
      assert.are.equal("raid00001", Q.Picked())
      Q.AskGone()
      assert.are.equal("gone", Q.Showing())
      assert.is_nil(Q.Picked())
    end)
  end)

  -- The notice and the council picker (design B's start-question, start-not-guild and council-change).
  describe("in the wider notice, with the council picker", function()
    local CY, DEE = "Cy Stone", "Dee Holt"
    local GROUP = { "Konvett", ZOE, BO, CY, DEE }

    local function hear(name, version)
      wow.fire("CHAT_MSG_ADDON", "BFSESS1", "P;0;" .. (version or "1.0.0"), "RAID", name)
    end

    -- Time and timers, a second at a time (a session message's first stamp waits for the clock).
    local function tick(seconds)
      for _ = 1, seconds do
        wow.state.time = wow.state.time + 1
        wow.advance(1)
      end
    end

    local function sessionBodies(kind)
      local list = {}
      for _, m in ipairs(wow.addonMessages) do
        if m.prefix == "BFSESS1" and m.text:sub(1, 2) == kind .. ";" then list[#list + 1] = m.text end
      end
      return list
    end

    -- The loot master asked in Molten Core, with the others on the add-on but Cy and Dee.
    local function ask(options)
      options = options or {}
      start({ group = options.group or GROUP, users = { ZOE, BO }, lootMethod = options.lootMethod,
        leader = options.leader })
      for _, name in ipairs(options.heard or { ZOE, BO }) do hear(name) end
      ns.db.lastCouncil = options.last or { "Konvett", BO }
      enter(MC)
      return frame()
    end

    local function cell(notice, name)
      for _, c in ipairs(notice.council.picker.cells) do
        if c.name == name then return c end
      end
    end

    local function tickBox(name)
      local c = cell(frame(), name)
      wow.click(function() c.check.scripts.OnClick(c.check) end)
    end

    it("is the wider notice, with radio rows, the suggestion marked and the pick shown", function()
      local notice = ask()
      assert.are.equal(ns.Kit.NOTICE_WIDE, notice:GetWidth())
      assert.is_true(notice.optionRows[1].selected)
      assert.is_false(notice.optionRows[2].selected)
      assert.is_false(notice.optionRows[3].selected)
      assert.is_not_nil(notice.optionRows[1].matches)
      assert.is_nil(notice.optionRows[2].matches)
      assert.are.equal("Not a guild run", notice.optionRows[3].text:GetText())
      -- Secondary at the left, the primary at the right.
      assert.are.equal("Decide later", notice.actions[1].text:GetText())
      assert.are.equal("Start", notice.actions[2].text:GetText())
    end)

    it("gives Start's reason when nothing is picked", function()
      ask({ group = GROUP })
      enter(ZG)
      local notice = frame()
      assert.is_false(notice.actions[2]:IsEnabled())
      assert.are.equal("Pick a raid, or Not a guild run, first", notice.actions[2].reason)
    end)

    it("lists the group with the loot master first, ticked and fixed, last raid's council ticked", function()
      local notice = ask()
      local picker = notice.council
      assert.are.equal("LOOT COUNCIL", picker.label:GetText())
      assert.are.equal("2 chosen · last raid's council is ticked", picker.count:GetText())
      local names = {}
      for i, c in ipairs(picker.picker.cells) do names[i] = { c.name, c.check.ticked } end
      assert.are.same({ { "Konvett", true }, { ZOE, false }, { BO, true }, { CY, false }, { DEE, false } },
        names)
      assert.are.equal("You", cell(notice, "Konvett").tag:GetText())
      assert.is_false(cell(notice, "Konvett").check:IsEnabled())
      assert.are.equal("No add-on", cell(notice, CY).tag:GetText())
      assert.are.equal("No add-on", cell(notice, DEE).tag:GetText())
      assert.is_nil(cell(notice, ZOE).tag)
      assert.are.equal("Anyone in the raid can sit on the council. You're always on it. People without the "
        .. "add-on can't vote. Change it any time under Loot.", notice.councilHelp:GetText())
    end)

    it("colours names by class and counts ticks, never unticking the loot master", function()
      local notice = ask()
      tickBox("Konvett")
      assert.is_true(cell(notice, "Konvett").check.ticked)
      assert.are.equal("2 chosen · last raid's council is ticked", notice.council.count:GetText())
      tickBox(CY)
      assert.are.equal("3 chosen · last raid's council is ticked", notice.council.count:GetText())
      tickBox(BO)
      tickBox(BO)
      tickBox(CY)
      assert.are.equal("2 chosen · last raid's council is ticked", notice.council.count:GetText())
      assert.is_not_nil(cell(notice, ZOE).check.label.textColor)
    end)

    it("saves the ticked council on Start, after choosing the raid, and remembers it", function()
      ask()
      tickBox(ZOE)
      tickBox(CY)
      press("Start")
      tick(6)
      assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
      assert.are.same({ "Konvett", ZOE, BO, CY }, ns.Council.Members())
      assert.are.same({ "Konvett", ZOE, BO, CY }, ns.db.lastCouncil)
      assert.are.equal(1, #sessionBodies("U"))
    end)

    it("keeps its ticks when the pick changes", function()
      ask()
      tickBox(CY)
      pick(2)
      assert.is_true(cell(frame(), CY).check.ticked)
      assert.are.equal("3 chosen · last raid's council is ticked", frame().council.count:GetText())
    end)

    it("says no council is needed for not a guild run, and saves none (start-not-guild)", function()
      ask()
      pick(3)
      local notice = frame()
      assert.is_nil(notice.council)
      assert.are.equal("Nothing is recorded or sent to the site for this group. No council is needed.",
        notice.offNote:GetText())
      assert.is_true(notice.optionRows[3].selected)
      press("Start")
      tick(6)
      assert.are.same({ "off", nil, "Konvett" }, selection())
      assert.are.same({}, ns.Council.Members())
      assert.are.same({ "Konvett", BO }, ns.db.lastCouncil)
      assert.are.same({}, sessionBodies("U"))
    end)

    it("shows the picker again when a raid is picked back", function()
      ask()
      pick(3)
      pick(2)
      assert.is_not_nil(frame().council)
      assert.is_nil(frame().offNote)
    end)

    it("leaves the picker out when the asker isn't the loot master, and saves no council", function()
      local notice = ask({ lootMethod = { "group", 0, 0 } })
      assert.is_nil(notice.council)
      assert.is_nil(notice.offNote)
      press("Start")
      tick(6)
      assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
      assert.are.same({}, sessionBodies("U"))
    end)

    it("scrolls a 40-player group past 7 rows, with the longest names fitting their column", function()
      -- The site's longest name: a first and a last name of 12 letters each.
      local group, long = { "Konvett" }, "Wilhelminaar Thistlewoode"
      assert.are.equal(25, #long)
      for i = 2, 40 do group[i] = "Player" .. i .. " Stone" end
      group[2] = long
      local notice = ask({ group = group, heard = {}, last = { "Konvett" } })
      local picker = notice.council.picker
      assert.are.equal(40, #picker.cells)
      assert.are.equal(7 * 24 + 16, picker:GetHeight())
      assert.is_true(picker.content:GetHeight() > picker:GetHeight())
      assert.are.equal(14 * 24 + 16, picker.content:GetHeight())
      for _, c in ipairs(picker.cells) do
        assert.is_true(c.check:GetWidth() <= picker.column, c.name)
      end
      local first = cell(notice, long)
      assert.are.equal("No add-on", first.tag:GetText())
      -- Cut with … where the tag needs the room; its whole name is kept for the tooltip.
      assert.are.equal("Wilhelminaar…", first.check.label:GetText())
      assert.are.equal(long, first.check.label.whole)
      for _, hook in ipairs(first.check.hooks.OnEnter) do hook(first.check) end
      local tip = ns.Kit.sharedTooltip
      assert.are.equal(long, tip.lines[1]:GetText())
      assert.are.equal("Doesn't have the add-on, so can't vote.", tip.lines[2]:GetText())
      -- Name, gap and tag together: the checkbox ends before its column does.
      assert.is_true(first.check:GetWidth() <= picker.column)
      assert.are.equal("1 chosen · last raid's council is ticked", notice.council.count:GetText())
    end)

    it("fits a small group without scrolling", function()
      local picker = ask().council.picker
      assert.are.equal(2 * 24 + 16, picker:GetHeight())
      assert.are.equal(picker:GetHeight(), picker.content:GetHeight())
    end)

    it("shows the data behind it: members, tags and the count", function()
      ask()
      local council = ns.StartQuestion.CouncilView({ [BO] = true, [CY] = true })
      assert.are.equal(3, council.chosen)
      assert.are.equal(true, council.members[1].you)
      assert.is_nil(council.members[2].noAddon)
      assert.are.equal(true, council.members[4].noAddon)
      assert.is_false(council.members[5].ticked)
    end)

    describe("answering without the old window", function()
      local function noOldWindow() ns.UI = nil end

      it("chooses a raid, and not a guild run", function()
        ask()
        noOldWindow()
        press("Start")
        assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
        ask()
        noOldWindow()
        pick(3)
        press("Start")
        assert.are.same({ "off", nil, "Konvett" }, selection())
      end)

      it("asks first when leaving a raid with awards, and saves the council once it is confirmed", function()
        ask()
        press("Start")
        tick(6)
        awards("raid00001", 2)
        ns.UI = nil
        ns.StartQuestion.AskGone()
        pick(2)
        tickBox(CY)
        press("Start")
        assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
        assert.are.equal("start-switch", ns.Notice.State().showing)
        local notice = ns.Notice.Shown().frame
        assert.are.equal("Switch", notice.actions[2].text:GetText())
        wow.click(function() notice.actions[2].scripts.OnClick(notice.actions[2]) end)
        tick(6)
        assert.are.same({ "chosen", "raid00002", "Konvett" }, selection())
        assert.are.same({ "Konvett", BO, CY }, ns.db.lastCouncil)
      end)

      it("leaves the selection alone when the switch is declined", function()
        ask()
        press("Start")
        awards("raid00001", 2)
        ns.UI = nil
        ns.StartQuestion.AskGone()
        pick(2)
        press("Start")
        local notice = ns.Notice.Shown().frame
        wow.click(function() notice.actions[1].scripts.OnClick(notice.actions[1]) end)
        assert.are.same({ "chosen", "raid00001", "Konvett" }, selection())
      end)

      it("saves the council too when a list question is confirmed by its own text (ask-again)", function()
        ask()
        press("Start")
        tick(6)
        awards("raid00001", 12)
        enter(ZG)
        ns.UI = nil
        assert.is_not_nil(frame().council)
        pick(2)
        tickBox(CY)
        press("Start")
        tick(6)
        assert.are.same({ "chosen", "raid00002", "Konvett" }, selection())
        assert.are.same({ "Konvett", BO, CY }, ns.db.lastCouncil)
        assert.are.same({ "Konvett", BO, CY }, ns.Council.Members())
      end)

      it("confirms at once when its own text said the awards stay (Switch)", function()
        ask()
        press("Start")
        awards("raid00001", 12)
        enter(OUTSIDE)
        enter(ONY)
        ns.UI = nil
        press("Switch")
        assert.are.same({ "chosen", "raid00002", "Konvett" }, selection())
        assert.is_nil(ns.Notice.State().showing)
      end)
    end)
  end)

  -- The line under the raids and its Reload (#291; design B's start-question and start-question-pasted).
  describe("when the picked raid's reserves were loaded", function()
    local at = os.date("%H:%M", NOW)

    local function ask(helper, origin)
      start({ raids = {} })
      ns.Raids.Load(assert(ns.Snapshot.Validate(MC_RAID, "0.0.0")), origin or "inbox")
      ns.Raids.Load(assert(ns.Snapshot.Validate(ONY_RAID, "0.0.0")), "pasted")
      ns.Inbox.HelperPresent = function() return helper end
      enter(MC)
      return frame()
    end

    local function reload(notice)
      local b = notice.reload
      wow.click(function() b.scripts.OnClick(b) end)
    end

    it("says loaded with the helper's copy, with Reload", function()
      local notice = ask(true)
      assert.are.equal("Molten Core's reserves were loaded at " .. at .. ".", notice.loaded:GetText())
      assert.is_true(notice.reload:IsShown())
      assert.are.equal("Reload", notice.reload.label:GetText())
    end)

    it("follows the pick, says pasted for a pasted copy, and hides for Not a guild run", function()
      ask(true)
      pick(2)
      local notice = frame()
      assert.are.equal("Onyxia's Lair's reserves were pasted at " .. at .. ".", notice.loaded:GetText())
      pick(3)
      notice = frame()
      assert.is_nil(notice.loaded)
      assert.is_nil(notice.reload)
    end)

    it("has no Reload without the helper", function()
      local notice = ask(false)
      assert.are.equal("Molten Core's reserves were loaded at " .. at .. ".", notice.loaded:GetText())
      assert.is_nil(notice.reload)
    end)

    it("reloads from a click when safe", function()
      local notice = ask(true)
      reload(notice)
      assert.are.equal(1, wow.reloads)
    end)

    it("reloads nothing at an unsafe moment and says why in red", function()
      local notice = ask(true)
      wow.combat(true)
      reload(notice)
      assert.are.equal(0, wow.reloads)
      assert.are.equal("Not reloaded: you're in combat. Reload once it ends.", frame().reloadNote:GetText())
      wow.combat(false)
      pick(2)
      assert.is_nil(frame().reloadNote)
    end)

    it("asks to type /reload, with no button, when a click can't reload", function()
      ask(true)
      ns.Reload.button = false
      pick(1)
      local notice = frame()
      assert.are.equal("Type /reload for the newest.", notice.loaded:GetText())
      assert.is_nil(notice.reload)
      assert.are.equal(0, wow.reloads)
    end)
  end)

  -- Changing the council later: Loot's "Council: n  Change" and the Loot council window.
  describe("changing the council from Loot", function()
    local CY = "Cy Stone"
    local GROUP = { "Konvett", ZOE, BO, CY }

    local function tick(seconds)
      for _ = 1, seconds do
        wow.state.time = wow.state.time + 1
        wow.advance(1)
      end
    end

    local function run()
      start({ group = GROUP, users = { ZOE, BO } })
      ns.db.lastCouncil = { "Konvett", BO }
      enter(MC)
      press("Start")
      tick(6)
    end

    local function window() return ns.StartQuestion.Changing() end

    local function tickBox(name)
      for _, c in ipairs(window().council.picker.cells) do
        if c.name == name then wow.click(function() c.check.scripts.OnClick(c.check) end) end
      end
    end

    it("opens the Loot council window with the council held ticked and Cancel and Save council", function()
      run()
      assert.is_true(ns.StartQuestion.ChangeCouncil())
      local notice = window()
      assert.are.equal("Loot council", notice.title:GetText())
      assert.are.equal("Tick who sits on tonight's council. Items already with the council keep their "
        .. "votes; someone you take off stops counting from now.", notice.text:GetText())
      assert.are.equal(ns.Kit.NOTICE_WIDE, notice:GetWidth())
      assert.are.equal("MOLTEN CORE · 4 IN THE RAID", notice.council.label:GetText())
      assert.are.equal("2 chosen", notice.council.count:GetText())
      assert.are.equal("Cancel", notice.actions[1].text:GetText())
      assert.are.equal("Save council", notice.actions[2].text:GetText())
      assert.is_true(notice.actions[2]:IsEnabled())
    end)

    it("saves the new council through Council.Set and remembers it", function()
      run()
      ns.StartQuestion.ChangeCouncil()
      tickBox(CY)
      tickBox(BO)
      assert.are.equal("2 chosen", window().council.count:GetText())
      local save = window().actions[2]
      wow.click(function() save.scripts.OnClick(save) end)
      assert.is_nil(window())
      tick(6)
      assert.are.same({ "Konvett", CY }, ns.Council.Members())
      assert.are.same({ "Konvett", CY }, ns.db.lastCouncil)
    end)

    it("changes nothing on Cancel, the close mark or Escape", function()
      run()
      ns.StartQuestion.ChangeCouncil()
      tickBox(CY)
      local cancel = window().actions[1]
      wow.click(function() cancel.scripts.OnClick(cancel) end)
      assert.is_nil(window())
      ns.StartQuestion.ChangeCouncil()
      ns.StartQuestion.changeFrame:Hide()
      assert.is_nil(window())
      tick(6)
      assert.are.same({ "Konvett", BO }, ns.Council.Members())
    end)

    it("keeps the loot master ticked and fixed, and lists the group", function()
      run()
      ns.StartQuestion.ChangeCouncil()
      local cells = window().council.picker.cells
      assert.are.equal(4, #cells)
      assert.is_false(cells[1].check:IsEnabled())
      assert.are.equal("You", cells[1].tag:GetText())
    end)

    it("is refused for anyone but the loot master, and Save council says why in practice mode", function()
      run()
      wow.state.lootMethod = { "master", 1, 0 }
      local ok, why = ns.StartQuestion.ChangeCouncil()
      assert.is_nil(ok)
      assert.are.equal("Only the loot master can change the council.", why)
      wow.state.lootMethod = { "master", 0, 0 }
      wow.slash("/bf practice")
      ns.StartQuestion.ChangeCouncil()
      assert.is_false(window().actions[2]:IsEnabled())
      assert.are.equal("Not in practice mode: nothing is sent to the council.", window().actions[2].reason)
    end)
  end)
end)
