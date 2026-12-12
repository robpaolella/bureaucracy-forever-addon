local wow = require("spec.support.wow")

local ME = "Ashla Brightwater"

-- "Member 1" to "Member n".
local function members(from, to)
  local out = {}
  for i = from, to do out[#out + 1] = "Member " .. i end
  return out
end

local function tree(roster, standby, id)
  local function list(names)
    local out = {}
    for _, name in ipairs(names) do out[#out + 1] = { user = "u-" .. name, char = name, role = "dps" } end
    return out
  end
  return {
    formatVersion = 1, raid = id or "raid00001", code = "ONY001", env = "staging", name = "Onyxia's Lair",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "ony", name = "Onyxia", trash = false, items = { 1 } } },
    reserves = {}, awards = {}, roster = list(roster), standby = list(standby or {}),
  }
end

-- Moves time on by seconds, a quarter second at a time, so timers set by timers run in turn.
local function wait(seconds)
  for _ = 1, seconds * 4 do wow.advance(0.25) end
end

describe("Invites", function()
  local ns, I

  -- Loads a raid whose roster is the player then the names given, and shows it.
  local function show(names, standby, id)
    local roster = { ME }
    for _, n in ipairs(names) do roster[#roster + 1] = n end
    ns.Raids.Load(assert(ns.Snapshot.Validate(tree(roster, standby, id), "0.1.0")), "pasted")
    I.SetRaid(id or "raid00001")
  end

  local function boot(saved)
    ns = wow.start(saved and { saved = { BureaucracyForeverDB = saved } } or nil)
    I = ns.Invites
    wow.state.player = ME
  end

  -- The player leads a raid of the player and the names given.
  local function raid(names)
    wow.state.group = { ME }
    for _, n in ipairs(names) do wow.state.group[#wow.state.group + 1] = n end
    wow.state.groupIsRaid, wow.state.leader = true, true
  end

  local function texts()
    local out = {}
    for _, note in ipairs(I.Notes()) do
      out[#out + 1] = (note.lead and note.lead .. " " or "") .. note.text
    end
    return out
  end

  before_each(function() boot() end)

  describe("capacity", function()
    it("alone with 12 to invite: invites 4 a second apart, makes a raid when the first joins, then the rest",
      function()
        show(members(1, 12))
        assert.equal(12, I.RosterCount())
        assert.is_true(I.WouldFormGroup())
        local b
        wow.click(function() b = I.InviteRoster() end)
        assert.is_true(b.formsGroup)
        assert.same({ "Member 1" }, wow.invites) -- the first from the click itself
        wait(0.5)
        assert.equal(1, #wow.invites)
        wait(0.5)
        assert.equal(2, #wow.invites)
        wait(2)
        assert.same(members(1, 4), wow.invites)
        wait(5)
        assert.equal(4, #wow.invites)
        assert.same({ "group", 0, 0 }, wow.state.lootMethod) -- the game formed the group with Group Loot
        assert.equal("party", I.Batch().status)
        assert.equal(8, I.Batch().left)
        assert.same({ "Invited 4: a party holds 5. When the first of them joins, the party becomes a raid "
          .. "and the other 8 are invited." }, texts())
        assert.equal("The other 8 are invited as soon as the party is a raid.", I.RosterRefusal())
        assert.equal("The other 8 are invited as soon as the party is a raid.", I.RowRefusal())
        assert.equal("invited", I.State("Member 1"))
        assert.equal("out", I.State("Member 5"))

        wow.join("Member 1")
        assert.equal(0, wow.converts) -- never from the event itself
        wow.advance(0)
        assert.equal(1, wow.converts)
        assert.equal(4, #wow.invites)
        wait(0.5) -- the game makes it a raid
        assert.equal(5, #wow.invites)
        wait(1)
        assert.equal(6, #wow.invites)
        wait(10)
        assert.same(members(1, 12), wow.invites)
        assert.equal("done", I.Batch().status)
        assert.equal("in", I.State("Member 1"))
        assert.same({ "The party is now a raid. The other 8 have been invited." }, texts())
      end)

    it("counts a party of 3, 2 of them not on the roster, then makes it a raid at once", function()
      wow.state.group = { ME, "Stranger One", "Stranger Two" }
      wow.state.leader = true
      show(members(1, 5))
      wow.click(function() I.InviteRoster() end)
      wait(1)
      assert.same(members(1, 2), wow.invites) -- 3 in the party and 2 waiting make 5
      assert.same({}, texts()) -- no one need join first
      wow.advance(0)
      assert.equal(1, wow.converts)
      wait(0.5)
      wait(3)
      assert.same(members(1, 5), wow.invites)
      assert.same({ "The party is now a raid. The other 3 have been invited." }, texts())
    end)

    it("a raid of 38 with 5 to invite: invites 2 and marks 3 Raid full", function()
      local inGroup = members(1, 34)
      for _, n in ipairs({ "Stranger One", "Stranger Two", "Stranger Three" }) do
        inGroup[#inGroup + 1] = n
      end
      raid(inGroup)
      show(members(1, 39))
      assert.equal(5, I.RosterCount())
      wow.click(function() I.InviteRoster() end)
      wait(5)
      assert.same({ "Member 35", "Member 36" }, wow.invites)
      for i = 37, 39 do
        assert.equal("full", I.State("Member " .. i))
        assert.equal("Raid full", I.LABELS[I.State("Member " .. i)])
      end
      assert.same({ "The raid is full. 38 in the group (3 of them not on these lists) and 2 invites waiting "
        .. "make 40, so 3 people weren't invited." }, texts())
      assert.equal("The raid is full.", I.RosterRefusal())
      assert.equal("The raid is full.", I.RowRefusal())
      assert.equal(0, wow.converts)
      -- The note keeps the numbers that left them out, whatever changes after.
      local note = texts()
      wow.system("Member 35 declines your group invitation.")
      wait(70)
      table.remove(wow.state.group)
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.same(note, texts())
      assert.is_nil(I.RowRefusal())
    end)

    it("a single invite into a full party makes it a raid first", function()
      wow.state.group = { ME, "Stranger One", "Stranger Two", "Stranger Three", "Stranger Four" }
      wow.state.leader = true
      show(members(1, 1))
      wow.click(function() assert.is_true(I.InviteOne("Member 1")) end)
      assert.same({}, wow.invites)
      wow.advance(0)
      assert.equal(1, wow.converts)
      wait(0.5)
      assert.same({ "Member 1" }, wow.invites)
      assert.equal("done", I.Batch().status)
      assert.same({}, texts())
    end)

    it("holds what doesn't fit a party when the game refuses to make it a raid", function()
      wow.state.convertRefused = true
      show(members(1, 7))
      wow.click(function() I.InviteRoster() end)
      wait(3)
      wow.join("Member 1")
      wow.advance(0)
      assert.equal(1, wow.converts)
      wait(3)
      assert.same(members(1, 4), wow.invites)
      local b = I.Batch()
      assert.equal("refused", b.status)
      assert.equal(3, b.left)
      assert.same({ "The game didn't turn the party into a raid, so the other 3 weren't invited. Make it a "
        .. "raid from the game's party menu, then press Invite roster again." }, texts())
      assert.is_nil(I.RosterRefusal())
      assert.equal(3, I.RosterCount())
    end)
  end)

  describe("what happens to an invite", function()
    -- A raid of the player and Member 9, with Members 1 to 5 invited, and the game's confirmation for
    -- each but the one numbered unconfirmed.
    local function invited(unconfirmed)
      raid({ "Member 9" })
      show(members(1, 5), { "Member 8" })
      wow.click(function() I.InviteRoster() end)
      wait(4)
      assert.same(members(1, 5), wow.invites)
      for i = 1, 5 do
        if i ~= unconfirmed then wow.system("You have invited Member " .. i .. " to join your group.") end
      end
    end

    it("sets each state from the game's replies and a timeout", function()
      invited(3)
      wow.system("Member 1 declines your group invitation.")
      wow.system("Cannot find player 'Member 2'.")
      wow.system("Member 3 is already in a group.") -- the game's answer instead of a confirmation
      wow.system("Member 5 has gone offline.") -- not an invite reply
      assert.same({ "declined", "notfound", "other", "invited", "invited" },
        { I.State("Member 1"), I.State("Member 2"), I.State("Member 3"), I.State("Member 4"),
          I.State("Member 5") })
      wow.state.group[#wow.state.group + 1] = "Member 5"
      wow.fire("GROUP_ROSTER_UPDATE")
      wait(70)
      assert.same({ "declined", "notfound", "noanswer", "in" },
        { I.State("Member 1"), I.State("Member 2"), I.State("Member 4"), I.State("Member 5") })
      assert.same({ "Declined", "Offline or not found", "No answer", "In group" },
        { I.LABELS.declined, I.LABELS.notfound, I.LABELS.noanswer, I.LABELS["in"] })
      assert.same({}, texts())
    end)

    it("reads 'is already in a group.' by the group first, then a confirmed invite, else another group",
      function()
        raid({ "Member 9" })
        show(members(1, 3))
        wow.click(function() I.InviteRoster() end)
        wow.system("Member 1 is already in a group.") -- the game's answer to the invite just sent
        assert.equal("other", I.State("Member 1"))
        assert.equal("In another group", I.LABELS.other)
        wait(2)
        wow.system("You have invited Member 2 to join your group.")
        wow.click(function() assert.is_true(I.InviteOne("Member 2")) end) -- sent again while waiting
        wow.system("Member 2 is already in a group.")
        assert.equal("already", I.State("Member 2"))
        assert.equal("Invited", I.LABELS.already)
        wow.system("Member 9 is already in a group.") -- in the group: the group wins, no note
        assert.equal("in", I.State("Member 9"))
        assert.same({}, texts())
        wow.system("Member 3 says hello.") -- an unknown reply leaves them Invited
        assert.equal("invited", I.State("Member 3"))
      end)

    it("the group always wins over a reply", function()
      invited()
      wow.system("Member 1 declines your group invitation.")
      wow.join("Member 1")
      assert.equal("in", I.State("Member 1"))
    end)

    it("inviting again sends only to those not in the group, with no invite waiting, and not declined",
      function()
        invited(3)
        wow.system("Member 1 declines your group invitation.")
        wow.system("Cannot find player 'Member 2'.")
        wow.system("Member 3 is already in a group.")
        wait(70) -- Member 4 and 5: no answer
        wow.join("Member 5")
        assert.is_true(I.SkipDeclined())
        assert.equal(3, I.RosterCount())
        wow.invites = {}
        wow.click(function() I.InviteRoster() end)
        wait(3)
        assert.same({ "Member 2", "Member 3", "Member 4" }, wow.invites)

        assert.equal("Everyone on the roster is in the group or has an invite waiting, except 1 who "
          .. "declined.", I.RosterRefusal())
        I.SetSkipDeclined(false)
        assert.equal(1, I.RosterCount())
        assert.is_nil(I.RosterRefusal())
        I.SetSkipDeclined(true)

        wow.invites = {}
        wow.click(function() assert.is_true(I.InviteOne("Member 1")) end) -- a row's own Invite
        assert.same({ "Member 1" }, wow.invites)
        assert.equal("invited", I.State("Member 1"))
        assert.equal("Everyone on the roster is in the group or has an invite waiting.", I.RosterRefusal())
      end)

    it("invites declined names when Skip people who declined is off", function()
      invited()
      wow.system("Member 1 declines your group invitation.")
      wait(70)
      I.SetSkipDeclined(false)
      wow.invites = {}
      wow.click(function() I.InviteRoster() end)
      wait(5)
      assert.same(members(1, 5), wow.invites)
    end)

    it("keeps Skip people who declined, on by default, through /reload, and forgets waiting invites",
      function()
        assert.is_true(I.SkipDeclined())
        invited()
        I.SetSkipDeclined(false)
        local db = ns.db
        boot(db)
        raid({ "Member 9" })
        show(members(1, 5))
        assert.is_false(I.SkipDeclined())
        assert.equal("out", I.State("Member 1"))
        assert.equal(5, I.RosterCount())
      end)

    it("keeps a reply tied to no one as a note, until dismissed", function()
      invited()
      wow.system("Cannot find player 'Thorn'.")
      assert.same({ "The game said \"Cannot find player 'Thorn'.\" It doesn't match anyone on these lists." },
        texts())
      wow.system("Cannot find player 'Member 8'.") -- on stand-by, invited by hand: not this add-on's
      wow.system("You have invited Someone Else to join your group.")
      assert.equal(1, #I.Notes())
      I.Dismiss(I.Notes()[1])
      assert.same({}, texts())
    end)

    it("skips a reply the game hides in a boss fight", function()
      invited()
      wow.bossFight(true)
      wow.system(wow.secret)
      assert.equal("invited", I.State("Member 1"))
      assert.same({}, texts())
    end)

    it("sends no chat line and saves nothing but the option", function()
      invited()
      assert.same({}, wow.sent)
      assert.same({}, wow.blocked)
      local keys = {}
      for k in pairs(ns.db) do if tostring(k):find("nvite") then keys[#keys + 1] = k end end
      assert.same({}, keys)
    end)
  end)

  describe("a batch stops", function()
    it("when the raid shown changes", function()
      raid({})
      show(members(1, 5))
      ns.Raids.Load(assert(ns.Snapshot.Validate(tree({ ME }, {}, "raid00002"), "0.1.0")), "pasted")
      wow.click(function() I.InviteRoster() end)
      I.SetRaid("raid00002")
      wait(5)
      assert.same({ "Member 1" }, wow.invites)
      assert.same({ "stopped", "raid" }, { I.Batch().status, I.Batch().why })
      assert.same({ "Invites stopped. Another raid's lists are shown now, so 4 people weren't invited." },
        texts())
      I.SetRaid("raid00001")
      wow.click(function() assert.is_true(I.InviteOne("Member 2")) end) -- a row's Invite keeps the note
      assert.same({ "Member 1", "Member 2" }, wow.invites)
      assert.equal(1, #I.Notes())
    end)

    it("when the player leaves the group", function()
      show(members(1, 3))
      wow.click(function() I.InviteRoster() end)
      wow.disband()
      wait(5)
      assert.same({ "Member 1" }, wow.invites)
      assert.same({ "stopped", "left" }, { I.Batch().status, I.Batch().why })
      assert.same({ "Invites stopped. You're no longer in a group, so 2 people weren't invited." }, texts())
    end)

    it("when the player loses the right to invite", function()
      raid({})
      wow.state.leader, wow.state.assistant, wow.state.groupLeader = false, true, "Corwin Ashdown"
      show(members(1, 5))
      wow.click(function() I.InviteRoster() end)
      wow.state.assistant = false
      wow.fire("GROUP_ROSTER_UPDATE")
      wait(5)
      assert.same({ "Member 1" }, wow.invites)
      assert.same({ "stopped", "rights" }, { I.Batch().status, I.Batch().why })
      assert.same({ "Invites stopped. You're no longer the raid leader or an assistant, so 4 people weren't "
        .. "invited." }, texts())
      assert.equal("Only the raid leader or an assistant can invite.", I.RosterRefusal())
    end)

    it("when no one joins the party before every invite is answered", function()
      show(members(1, 6))
      wow.click(function() I.InviteRoster() end)
      wait(3)
      for i = 1, 4 do wow.system("Member " .. i .. " declines your group invitation.") end
      assert.same({ "stopped", "nobody" }, { I.Batch().status, I.Batch().why })
      assert.same({ "Invites stopped. No one joined the party, so 2 people weren't invited." }, texts())
    end)
  end)

  describe("who may invite", function()
    it("refuses a party member who isn't the leader", function()
      wow.state.group = { ME, "Corwin Ashdown" }
      wow.state.groupLeader = "Corwin Ashdown"
      show(members(1, 3))
      assert.same({ false, "Only the party leader can invite." }, { I.Rights() })
      assert.equal("Only the party leader can invite.", I.RosterRefusal())
      assert.equal("Only the party leader can invite.", I.RowRefusal())
      local ok, why = I.InviteOne("Member 1")
      assert.same({ false, "Only the party leader can invite." }, { ok, why })
      assert.same({}, wow.invites)
    end)

    it("refuses a raid member without assist", function()
      raid({ "Corwin Ashdown" })
      wow.state.leader, wow.state.groupLeader = false, "Corwin Ashdown"
      show(members(1, 3))
      assert.same({ false, "Only the raid leader or an assistant can invite." }, { I.Rights() })
      assert.same({ nil, "Only the raid leader or an assistant can invite." }, { I.InviteRoster() })
    end)

    it("lets a raid assistant who isn't the leader invite; the game's suggestion counts as Invited",
      function()
        raid({ "Corwin Ashdown" })
        wow.state.leader, wow.state.assistant, wow.state.groupLeader = false, true, "Corwin Ashdown"
        show(members(1, 1))
        assert.is_true((I.Rights()))
        wow.click(function() I.InviteRoster() end)
        wow.system("You have suggested that Member 1 join your group.")
        assert.equal("invited", I.State("Member 1"))
        wow.click(function() I.InviteOne("Member 1") end)
        wow.system("Member 1 is already in a group.")
        assert.equal("already", I.State("Member 1")) -- the suggestion was confirmed, so still waiting
      end)
  end)

  describe("design D's states, counts and reasons", function()
    it("has the nine row states", function()
      local words = {}
      for _, word in pairs(I.LABELS) do words[word] = true end
      local list = {}
      for word in pairs(words) do list[#list + 1] = word end
      table.sort(list)
      assert.same({ "Declined", "In another group", "In group", "Invited", "No answer", "Not in group",
        "Offline or not found", "Raid full", "You" }, list)
      show(members(1, 2))
      assert.same({ "you", "out" }, { I.State(ME), I.State("Member 1") })
    end)

    it("counts Invite roster's names, skipping the player, and greys it for an empty roster", function()
      ns.Raids.Load(assert(ns.Snapshot.Validate(tree({}, { "Member 8" }), "0.1.0")), "pasted")
      I.SetRaid("raid00001")
      assert.equal(0, I.RosterCount())
      assert.equal("No one is on the roster.", I.RosterRefusal())
      assert.is_nil(I.RowRefusal()) -- stand-by rows can still be invited
      show(members(1, 31))
      assert.equal(31, I.RosterCount())
    end)

    it("keeps one invite a second across row invites and batches", function()
      raid({})
      show(members(1, 6))
      wow.click(function()
        for i = 1, 3 do assert.is_true(I.InviteOne("Member " .. i)) end
      end)
      assert.same({ "Member 1" }, wow.invites)
      wait(1)
      assert.same(members(1, 2), wow.invites)
      wait(1)
      assert.same(members(1, 3), wow.invites)
      wow.click(function() I.InviteRoster() end)
      assert.equal(3, #wow.invites) -- the last went less than a second ago
      wait(1)
      assert.same(members(1, 4), wow.invites)
      wow.click(function() assert.is_true(I.InviteOne("Member 9")) end) -- joins the running batch
      assert.is_nil(I.RowRefusal())
      assert.equal("Invites are being sent.", I.RosterRefusal())
      wait(3)
      assert.same({ "Member 1", "Member 2", "Member 3", "Member 4", "Member 5", "Member 6", "Member 9" },
        wow.invites)
      assert.equal("done", I.Batch().status)
    end)

    it("invites a stand-by name with its row's own Invite", function()
      raid({})
      show(members(1, 1), { "Member 8" })
      wow.click(function() assert.is_true(I.InviteOne("Member 8")) end)
      assert.same({ "Member 8" }, wow.invites)
      assert.is_false((I.InviteOne(ME)))
    end)
  end)
end)
