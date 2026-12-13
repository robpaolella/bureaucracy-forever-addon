local wow = require("spec.support.wow")

local DEE, RAE, ANA, BO, CY = "Dee Holt", "Rae Quill", "Ana Vale", "Bo Marsh", "Cy Orchard"
local RELEASES = "https://github.com/robpaolella/bureaucracy-forever-addon/releases/latest"

describe("Presence (#243)", function()
  local ns, P

  local function tick(seconds)
    for _ = 1, seconds do wow.advance(1) end
  end

  local function receive(body, sender, channel)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, channel or "RAID", sender or RAE)
  end

  local function logged(text)
    for _, entry in ipairs(ns.log) do
      if entry.text:find(text, 1, true) then return true end
    end
    return false
  end

  -- The presence messages sent so far: { body, channel }.
  local function sent()
    local list = {}
    for _, m in ipairs(wow.addonMessages) do
      if m.prefix == "BFSESS1" and m.text:find("^P;") then list[#list + 1] = { m.text, m.channel } end
    end
    return list
  end

  local function names(list)
    local out = {}
    for _, each in ipairs(list) do out[#out + 1] = each.name end
    return out
  end

  local function find(list, name)
    for _, each in ipairs(list) do
      if each.name == name then return each end
    end
  end

  -- Dee in a raid with Rae, Ana and Bo, in a guild; Rae is the loot master. Nothing has loaded yet.
  before_each(function()
    ns = wow.start()
    P = ns.Presence
    wow.state.player = DEE
    wow.state.group, wow.state.groupIsRaid = { DEE, RAE, ANA, BO }, true
    wow.state.inGuild = true
    wow.state.lootMethod = { "master", 2, 2 }
    wow.state.presenceShown = true
  end)

  describe("who is kept", function()
    before_each(function() wow.fire("PLAYER_ENTERING_WORLD", true, false) end)

    it("lists who in the group has the add-on, and who is out of date on the loot master's copy", function()
      wow.state.player = RAE
      wow.state.group = { RAE, DEE, ANA, BO }
      wow.state.lootMethod = { "master", 0, 0 }
      ns.version = "2.1.0"
      receive("P;0;2.1.0", DEE)
      receive("P;0;2.0.0", ANA)
      receive("P;0;2.2.0", BO)
      local list = P.Group()
      assert.same({ ANA, BO, DEE, RAE }, names(list))
      assert.equal("2.0.0", find(list, ANA).version)
      assert.is_true(find(list, ANA).outOfDate)
      assert.is_false(find(list, DEE).outOfDate)
      assert.is_false(find(list, BO).outOfDate)
      assert.is_true(find(list, RAE).self)
      assert.is_true(P.OutOfDate(ANA))
      assert.equal("2.0.0", P.Version(ANA))
      assert.is_nil(P.Version("Cy Orchard"))
      assert.is_nil(P.OutOfDate("Cy Orchard"))
    end)

    it("shows no one out of date on a copy that isn't the loot master's", function()
      ns.version = "2.1.0"
      receive("P;0;2.0.0", ANA)
      assert.is_nil(P.OutOfDate(ANA))
      assert.is_nil(find(P.Group(), ANA).outOfDate)
    end)

    it("drops someone who leaves the group, and the whole list when the player leaves", function()
      receive("P;0;1.0.0", ANA)
      receive("P;0;1.0.0", BO)
      local told = 0
      P.OnChange(function() told = told + 1 end)
      wow.state.group = { DEE, RAE, BO }
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.same({ BO, DEE }, names(P.Group()))
      assert.is_nil(P.Version(ANA))
      assert.equal(1, told)
      wow.disband()
      assert.same({}, P.Group())
      assert.is_nil(P.Version(BO))
    end)

    it("takes group presence only from the group, and the name from the game's sender", function()
      receive("P;0;1.0.0", CY)
      assert.is_nil(P.Version(CY))
      receive("P;0;1.0.0", ANA .. "-Realm")
      assert.equal("1.0.0", P.Version(ANA))
    end)

    it("drops a malformed version and logs it", function()
      receive("P;0;banana", ANA)
      receive("P;0;1.0.0;x", BO)
      assert.is_nil(P.Version(ANA))
      assert.is_nil(P.Version(BO))
      assert.is_true(logged("dropped a malformed P message from " .. ANA))
    end)
  end)

  describe("the guild", function()
    before_each(function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.state.guild = { { name = CY, online = true }, { name = ANA, online = true },
        { name = "Eve Stone", online = true } }
    end)

    it("takes presence on GUILD from a guild member who isn't an officer or in the group", function()
      receive("P;1;1.4.0", CY, "GUILD")
      assert.equal("1.4.0", P.Version(CY))
      local list = P.Guild()
      assert.equal("1.4.0", find(list, CY).version)
      assert.is_nil(find(P.Group(), CY))
    end)

    it("drops a malformed version on GUILD", function()
      receive("P;1;v1", CY, "GUILD")
      assert.is_nil(P.Version(CY))
      assert.is_nil(find(P.Guild(), CY))
    end)

    it("is empty outside a guild", function()
      receive("P;0;1.4.0", CY, "GUILD")
      wow.state.inGuild = false
      assert.same({}, P.Guild())
    end)

    it("drops who the roster shows offline or gone from the guild, but not who was just heard", function()
      receive("P;0;1.4.0", CY, "GUILD")
      receive("P;0;1.4.0", "Eve Stone", "GUILD")
      tick(40)
      wow.state.guild = { { name = CY, online = false }, { name = "Eve Stone", online = true } }
      wow.fire("GUILD_ROSTER_UPDATE")
      assert.is_nil(P.Version(CY))
      assert.equal("1.4.0", P.Version("Eve Stone"))
      wow.state.guild = { { name = ANA, online = true } }
      wow.fire("GUILD_ROSTER_UPDATE")
      assert.is_nil(find(P.Guild(), "Eve Stone"))
      -- Heard a moment ago: a stale roster doesn't drop them.
      receive("P;0;1.4.0", CY, "GUILD")
      wow.fire("GUILD_ROSTER_UPDATE")
      assert.equal("1.4.0", P.Version(CY))
    end)

    it("never lists someone online without the add-on, and keeps the list if the roster is unread", function()
      receive("P;0;1.4.0", CY, "GUILD")
      assert.is_nil(find(P.Guild(), ANA))
      tick(40)
      wow.state.guild = {}
      wow.fire("GUILD_ROSTER_UPDATE")
      assert.equal("1.4.0", P.Version(CY))
    end)

    it("asks for the roster on hearing a guild member, and each minute while anyone is listed", function()
      local before = wow.guildRosterRequests
      receive("P;0;1.4.0", CY, "GUILD")
      assert.equal(before + 1, wow.guildRosterRequests)
      tick(60)
      assert.equal(before + 2, wow.guildRosterRequests)
      wow.state.guild = { { name = CY, online = false } }
      wow.fire("GUILD_ROSTER_UPDATE")
      assert.is_nil(P.Version(CY))
      -- Nobody is listed now, so the look stops.
      tick(180)
      assert.equal(before + 2, wow.guildRosterRequests)
    end)
  end)

  describe("sending", function()
    before_each(function() wow.state.inGuild = false end)

    it("asks the group 2 seconds after login in a group, in a member's copy too", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(1)
      assert.same({}, sent())
      tick(1)
      assert.same({ { "P;1;" .. ns.version, "RAID" } }, sent())
    end)

    it("asks again after a /reload, and sends nothing on a zone change", function()
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      tick(5)
      assert.same({}, sent())
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      tick(5)
      assert.equal(1, #sent())
    end)

    it("asks on joining a group, but not on every roster change", function()
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.state.inGuild = false
      tick(5)
      assert.same({}, sent())
      wow.state.group = { DEE, RAE }
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(2)
      assert.equal(1, #sent())
      table.insert(wow.state.group, ANA)
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(30)
      assert.equal(1, #sent())
    end)

    it("does not ask on a roster change before the first login event", function()
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(10)
      assert.same({}, sent())
    end)

    it("answers a group ask once, after 2 to 5 seconds, however many asks came", function()
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      receive("P;1;1.0.0", ANA)
      receive("P;1;1.0.0", BO)
      tick(1)
      assert.same({}, sent())
      tick(4)
      assert.same({ { "P;0;" .. ns.version, "RAID" } }, sent())
      tick(30)
      assert.equal(1, #sent())
    end)

    it("never answers an answer, and keeps what it heard", function()
      receive("P;0;1.0.0", ANA)
      tick(30)
      assert.same({}, sent())
      assert.equal("1.0.0", P.Version(ANA))
    end)

    it("sends at most one group P every 10 seconds, and an ask waiting answers a later ask", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(2)
      assert.equal(1, #sent())
      receive("P;1;1.0.0", ANA)
      tick(5)
      -- 2 to 5 seconds on, but the 10 seconds since the first are not up.
      assert.equal(1, #sent())
      tick(6)
      assert.equal(2, #sent())
      assert.equal("P;0;" .. ns.version, sent()[2][1])
    end)

    it("keeps an ask when an answer is due too, and sends it once", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      receive("P;1;1.0.0", ANA)
      tick(10)
      assert.same({ { "P;1;" .. ns.version, "RAID" } }, sent())
    end)

    it("sends nothing to a group the player has left meanwhile", function()
      receive("P;1;1.0.0", ANA)
      wow.disband()
      tick(10)
      assert.same({}, sent())
    end)

    it("asks the guild 10 seconds after login or /reload, and not when joining a group", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(9)
      assert.same({}, sent())
      tick(1)
      assert.same({ { "P;1;" .. ns.version, "GUILD" } }, sent())
      wow.state.group = { DEE, RAE }
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(2)
      assert.equal(2, #sent())
      assert.equal("PARTY", sent()[2][2])
    end)

    it("sends no guild P outside a guild", function()
      wow.state.inGuild = false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(60)
      for _, m in ipairs(sent()) do assert.not_equal("GUILD", m[2]) end
    end)

    it("answers a guild ask on GUILD after 5 to 30 seconds, once for every ask", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", false, false)
      receive("P;1;1.0.0", CY, "GUILD")
      receive("P;1;1.0.0", ANA, "GUILD")
      tick(4)
      assert.same({}, sent())
      tick(26)
      assert.same({ { "P;0;" .. ns.version, "GUILD" } }, sent())
      tick(120)
      assert.equal(1, #sent())
    end)

    it("sends at most one GUILD P every 60 seconds, ask or answer", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(10)
      assert.equal(1, #sent())
      receive("P;1;1.0.0", CY, "GUILD")
      tick(49)
      assert.equal(1, #sent())
      -- The answer was due within 30 seconds of the ask, and goes when 60 seconds have passed since
      -- the first one left.
      tick(12)
      assert.equal(2, #sent())
      assert.equal("P;0;" .. ns.version, sent()[2][1])
    end)

    it("keeps the 60 seconds through a /reload", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(10)
      assert.equal(1, #sent())
      assert.equal(wow.state.time, ns.db.presenceGuildAt)
      -- The player reloads 20 seconds after that send.
      local saved = { presenceGuildAt = wow.state.time - 20 }
      ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
      wow.state.player, wow.state.inGuild, wow.state.presenceShown = DEE, true, true
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      tick(39)
      assert.same({}, sent())
      -- 20 of the 60 seconds were already gone.
      tick(1)
      assert.equal(1, #sent())
      assert.equal("GUILD", sent()[1][2])
    end)

    it("holds presence through a boss fight, and sends it once the boss is dead", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.fire("ENCOUNTER_START", 1, "Lucifron")
      tick(15)
      assert.same({}, sent())
      wow.fire("ENCOUNTER_END", 1, "Lucifron")
      tick(5)
      assert.equal(1, #sent())
    end)

    it("counts the limit from when a held message leaves, not when it was queued", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      wow.fire("ENCOUNTER_START", 1, "Lucifron")
      tick(60)
      wow.fire("ENCOUNTER_END", 1, "Lucifron")
      tick(2)
      assert.equal(1, #sent())
      -- An ask heard now is answered once 60 seconds have passed since that message left.
      receive("P;1;1.0.0", CY, "GUILD")
      tick(55)
      assert.equal(1, #sent())
      tick(10)
      assert.equal(2, #sent())
    end)

    it("counts the limit from when the game took the message, after refusals, on GUILD", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.state.sendResult = Enum.SendAddonMessageResult.AddonMessageThrottle
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      -- The login ask is built at 10 seconds and refused; an ask heard at 70 must not queue behind it.
      tick(70)
      receive("P;1;1.0.0", CY, "GUILD")
      tick(30)
      wow.state.sendResult = nil
      local at
      for second = 1, 30 do
        tick(1)
        if #sent() == 1 and not at then
          at = second
          -- A new ask heard now is answered 60 seconds after this message left.
          receive("P;1;1.0.0", ANA, "GUILD")
        end
      end
      assert.is_truthy(at)
      -- The ask heard at 70 was covered by the message that went, so nothing else goes before.
      assert.equal(1, #sent())
      tick(60 - (30 - at))
      assert.equal(2, #sent())
    end)

    for _, channel in ipairs({ "group", "GUILD" }) do
      it("sends no answer for an ask a message that left meanwhile covered, on " .. channel, function()
        wow.state.inGuild = channel == "GUILD"
        if channel == "GUILD" then wow.state.group, wow.state.groupIsRaid = nil, false end
        wow.fire("PLAYER_ENTERING_WORLD", true, false)
        wow.fire("ENCOUNTER_START", 1, "Lucifron")
        tick(30)
        receive("P;1;1.0.0", channel == "GUILD" and CY or ANA, channel == "GUILD" and "GUILD" or "RAID")
        wow.fire("ENCOUNTER_END", 1, "Lucifron")
        tick(200)
        assert.same({ { "P;1;" .. ns.version, channel == "GUILD" and "GUILD" or "RAID" } }, sent())
      end)
    end

    it("keeps sending to the group while the GUILD channel refuses everything", function()
      wow.state.inGuild = true
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.state.guildSendResult = Enum.SendAddonMessageResult.GeneralError
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(11)
      wow.state.group = { DEE, RAE }
      wow.fire("GROUP_ROSTER_UPDATE")
      tick(30)
      assert.same({ { "P;1;" .. ns.version, "PARTY" } }, sent())
      -- The guild message is still waiting and goes once the channel works.
      wow.state.guildSendResult = nil
      tick(10)
      assert.same({ { "P;1;" .. ns.version, "PARTY" }, { "P;1;" .. ns.version, "GUILD" } }, sent())
    end)

    it("tells the screens when this player joins or leaves a group", function()
      wow.state.group, wow.state.groupIsRaid = nil, false
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      local told = 0
      P.OnChange(function() told = told + 1 end)
      wow.state.group = { DEE, RAE }
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.equal(1, told)
      assert.same({ DEE }, names(P.Group()))
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.equal(1, told)
      wow.disband()
      assert.equal(2, told)
    end)

    for _, channel in ipairs({ "group", "GUILD" }) do
      it("tries again when the sending queue was full, on " .. channel, function()
        wow.state.inGuild = channel == "GUILD"
        if channel == "GUILD" then wow.state.group, wow.state.groupIsRaid = nil, false end
        wow.fire("PLAYER_ENTERING_WORLD", true, false)
        wow.fire("ENCOUNTER_START", 1, "Lucifron")
        if channel == "GUILD" then wow.state.group, wow.state.groupIsRaid = { DEE, RAE }, true end
        for _ = 1, 100 do ns.Session.Send("C", {}, { to = RAE, unkeyed = true }) end
        tick(30)
        wow.fire("ENCOUNTER_END", 1, "Lucifron")
        tick(200)
        local found = false
        for _, m in ipairs(sent()) do found = found or (channel == "GUILD") == (m[2] == "GUILD") end
        assert.is_true(found)
      end)
    end

    it("tells the screens when the loot master's role changes who shows as out of date", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      ns.version = "2.1.0"
      receive("P;0;2.0.0", ANA)
      local told = 0
      P.OnChange(function() told = told + 1 end)
      wow.state.lootMethod = { "master", 0, 0 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.equal(1, told)
      assert.is_true(P.OutOfDate(ANA))
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.equal(1, told)
      wow.state.lootMethod = { "master", 2, 2 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.equal(2, told)
      assert.is_nil(P.OutOfDate(ANA))
    end)

    it("sends only presence: never an award operation", function()
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      receive("P;1;1.0.0", ANA)
      receive("P;1;1.0.0", CY, "GUILD")
      tick(60)
      assert.is_true(#sent() > 0)
      for _, m in ipairs(wow.addonMessages) do
        assert.equal("BFSESS1", m.prefix)
        assert.is_true(m.text:find("^P;") ~= nil or m.text == "C")
      end
    end)
  end)

  describe("the update notice", function()
    before_each(function()
      ns.version = "1.0.0"
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
    end)

    it("shows a member the loot master's newer version, with the Releases link", function()
      receive("P;0;1.2.0", RAE)
      local notice = ns.Notice.Shown() or ns.Notice.Pending()
      assert.equal("update", notice.key)
      assert.equal(RELEASES, notice.view.copy.text)
      assert.matches("1.2.0", notice.view.text, 1, true)
    end)

    it("shows nothing for the same version or an older one", function()
      receive("P;0;1.0.0", RAE)
      receive("P;0;0.9.0", RAE)
      assert.is_nil(ns.Notice.Shown())
      assert.is_nil(ns.Notice.Pending())
    end)

    it("shows nothing for a newer version from anyone but the loot master", function()
      receive("P;0;3.0.0", ANA)
      receive("P;0;3.0.0", CY, "GUILD")
      assert.is_nil(ns.Notice.Shown())
      assert.is_nil(ns.Notice.Pending())
    end)

    it("shows nothing for the loot master's version on the GUILD channel", function()
      receive("P;0;3.0.0", RAE, "GUILD")
      assert.is_nil(ns.Notice.Shown())
      assert.is_nil(ns.Notice.Pending())
    end)

    it("shows once per version, and again for a newer one", function()
      receive("P;0;1.2.0", RAE)
      local first = ns.Notice.Shown() or ns.Notice.Pending()
      ns.Notice.frame:Hide()
      receive("P;0;1.2.0", RAE)
      assert.is_nil(ns.Notice.Shown())
      receive("P;0;1.3.0", RAE)
      local second = ns.Notice.Shown() or ns.Notice.Pending()
      assert.not_equal(first, second)
      assert.matches("1.3.0", second.view.text, 1, true)
    end)

    it("checks the version already heard when master loot passes to someone else", function()
      receive("P;0;2.0.0", ANA)
      assert.is_nil(ns.Notice.Shown())
      wow.state.lootMethod = { "master", 3, 3 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      local notice = ns.Notice.Shown() or ns.Notice.Pending()
      assert.matches("2.0.0", notice.view.text, 1, true)
    end)

    it("leaves an officer's copy to its snapshot's notice and link", function()
      local ok = ns.Raids.Load(assert.truthy(ns.Snapshot.Validate({
        formatVersion = 1, raid = "raid00001", code = "SAID00001", env = "staging", name = "Molten Core",
        startsAt = 1792000000, durationMin = 240, generated = 1791990000,
        addon = { version = "1.0.0", url = "https://example.invalid/addon" },
        bosses = {}, awards = {}, reserves = {}, officers = { RAE },
      }, ns.version)), "pasted")
      assert.is_not_nil(ok)
      receive("P;0;1.2.0", RAE)
      assert.is_nil(ns.Notice.Shown())
      assert.is_nil(ns.Notice.Pending())
    end)
  end)
end)
