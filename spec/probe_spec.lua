-- luacheck: globals BFProbeDB
-- Tests for BF Probe v6 (invites) and v5 (lines test) (the throwaway add-on in spec/probe/), run in the game
-- stand-in. The stand-in blocks every chat line sent from a timer, so these show the "blocked"
-- path and the no-group and no-rights cases. Whether the game itself lets party, raid and
-- raid warning lines through is what the beta test decides.
local wow = require("spec.support.wow")

describe("BF Probe v5 /bfprobe lines", function()
  local group

  local function lines() return table.concat(wow.printed, "\n") end

  local function logged()
    return table.concat(BFProbeDB.log, "\n")
  end

  before_each(function()
    wow.start()
    group = { raid = false, party = false, leader = false, assistant = false }
    _G.IsInRaid = function() return group.raid end
    _G.IsInGroup = function() return group.raid or group.party end
    _G.UnitIsGroupLeader = function() return group.leader end
    _G.UnitIsGroupAssistant = function() return group.assistant end
    _G.IsInInstance = function() return false, "none" end
    _G.GetInstanceInfo = function() return "Eastern Kingdoms" end
    _G.InCombatLockdown = function() return false end
    _G.UnitFullName = function() return "Konvett", "Konvett" end
    local chunk = assert(loadfile("spec/probe/BFProbe.lua"))
    chunk("BFProbe")
    wow.fire("ADDON_LOADED", "BFProbe")
    wow.printed = {}
  end)

  after_each(function()
    for _, name in ipairs({ "IsInRaid", "IsInGroup", "UnitIsGroupLeader", "UnitIsGroupAssistant",
      "IsInInstance", "GetInstanceInfo", "InCombatLockdown", "UnitFullName", "BFProbeDB" }) do
      _G[name] = nil
    end
  end)

  it("says so, and sends nothing, when not in a party or raid", function()
    wow.slash("/bfprobe lines")
    wow.advance(5)
    assert.matches("aren.t in a party or raid", lines())
    assert.are.same({}, wow.sent)
    assert.are.same({}, wow.blocked)
    assert.matches("nothing to send", logged())
  end)

  it("tries a party line from the timer, and logs it blocked", function()
    group.party = true
    wow.slash("/bfprobe lines")
    wow.advance(2)
    assert.are.same({}, wow.blocked)
    wow.advance(1)
    assert.are.same({ "SendChatMessage" }, wow.blocked)
    assert.matches("party line: blocked", lines())
    assert.matches("LINES_PARTY ; party line; call ok true; blocked", logged())
    assert.matches("ADDON_ACTION_BLOCKED", logged())
  end)

  it("tries a raid line and a raid warning for a raid leader", function()
    group.raid, group.leader = true, true
    wow.slash("/bfprobe lines")
    wow.advance(3)
    assert.are.same({ "SendChatMessage", "SendChatMessage" }, wow.blocked)
    assert.matches("raid line: blocked", lines())
    assert.matches("raid warning: blocked", lines())
    assert.matches("LINES_RAID_WARNING", logged())
  end)

  it("allows the raid warning for an assistant", function()
    group.raid, group.assistant = true, true
    wow.slash("/bfprobe lines")
    wow.advance(3)
    assert.matches("raid warning: blocked", lines())
  end)

  it("skips the raid warning, and says why, without raid rights", function()
    group.raid = true
    wow.slash("/bfprobe lines")
    assert.matches("no raid warning is tried", lines())
    wow.advance(3)
    assert.are.same({ "SendChatMessage" }, wow.blocked)
    assert.matches("raid line: blocked", lines())
    assert.is_nil(lines():match("raid warning: "))
    assert.matches("no raid warning is tried", logged())
  end)

  it("reports an error from the game call instead of raising it", function()
    group.party = true
    _G.C_ChatInfo.SendChatMessage = function() error("boom") end
    wow.slash("/bfprobe lines")
    wow.advance(3)
    assert.matches("party line: error: .*boom", lines())
  end)

  it("lists the command in the help", function()
    wow.slash("/bfprobe")
    assert.matches("/bfprobe lines", lines())
  end)
end)

describe("BF Probe v6 invites", function()
  local group, calls, clicking, partyInfo

  local function lines() return table.concat(wow.printed, "\n") end
  local function logged() return table.concat(BFProbeDB.log, "\n") end

  -- Like the game, an invite from a timer or an event (no click behind it) is blocked.
  local function gameCall(name)
    return function(...)
      if not clicking then
        wow.fire("ADDON_ACTION_BLOCKED", "BFProbe", name)
        return
      end
      calls[#calls + 1] = { name, ... }
    end
  end

  local function click(command)
    clicking = true
    local ok, err = pcall(wow.slash, command)
    clicking = false
    assert(ok, err)
  end

  before_each(function()
    wow.start()
    calls, clicking = {}, false
    group = { raid = false, party = false, leader = false, assistant = false, members = 0 }
    partyInfo = _G.C_PartyInfo
    _G.C_PartyInfo = { InviteUnit = gameCall("C_PartyInfo.InviteUnit"),
      ConvertToRaid = function()
        gameCall("C_PartyInfo.ConvertToRaid")()
        if clicking then group.raid = true end
      end }
    _G.InviteUnit = gameCall("InviteUnit")
    _G.InviteByName = gameCall("InviteByName")
    _G.ConvertToRaid = gameCall("ConvertToRaid")
    _G.IsInRaid = function() return group.raid end
    _G.IsInGroup = function() return group.raid or group.party end
    _G.GetNumGroupMembers = function() return group.members end
    _G.UnitIsGroupLeader = function() return group.leader end
    _G.UnitIsGroupAssistant = function() return group.assistant end
    _G.IsInInstance = function() return false, "none" end
    _G.GetInstanceInfo = function() return "Eastern Kingdoms" end
    _G.InCombatLockdown = function() return false end
    _G.GetBuildInfo = function() return "1.60.1", "70374", "", 16001 end
    _G.UnitFullName = function() return "Konvett", "Konvett" end
    local chunk = assert(loadfile("spec/probe/BFProbe.lua"))
    chunk("BFProbe")
    wow.fire("ADDON_LOADED", "BFProbe")
    wow.printed = {}
  end)

  after_each(function()
    _G.C_PartyInfo = partyInfo
    for _, name in ipairs({ "InviteUnit", "InviteByName", "ConvertToRaid", "IsInRaid", "IsInGroup",
      "GetNumGroupMembers", "UnitIsGroupLeader", "UnitIsGroupAssistant", "IsInInstance",
      "GetInstanceInfo", "InCombatLockdown", "GetBuildInfo", "UnitFullName", "BFProbeDB",
      "ERR_INVITE_PLAYER_S", "ERR_GROUP_FULL", "ERR_PARTY_CONVERTED_TO_RAID" }) do
      _G[name] = nil
    end
  end)

  it("logs which calls exist, and a missing one as missing", function()
    _G.InviteByName, _G.C_PartyInfo.ConvertToRaid = nil, nil
    wow.slash("/bfprobe calls")
    assert.matches("InviteByName: MISSING", logged())
    assert.matches("C_PartyInfo.ConvertToRaid: MISSING", logged())
    assert.matches("C_PartyInfo.InviteUnit: exists", logged())
    assert.matches("ConvertToRaid: exists", logged())
  end)

  it("invites with the space kept, on the first call that exists", function()
    click("/bfprobe invite Ana Vale")
    assert.are.same({ { "C_PartyInfo.InviteUnit", "Ana Vale" } }, calls)
    assert.matches("INVITE ; click; C_PartyInfo.InviteUnit%(Ana Vale%): ran", logged())
  end)

  it("invites with a dash, and with the call chosen", function()
    click("/bfprobe invite unit dash Ana Vale")
    assert.are.same({ { "InviteUnit", "Ana-Vale" } }, calls)
  end)

  it("logs a missing invite call as missing, not an error", function()
    _G.InviteByName = nil
    click("/bfprobe invite byname Ana Vale")
    assert.same({}, calls)
    assert.matches("InviteByName is missing on this client", logged())
    assert.is_nil(logged():match("ERROR ;"))
  end)

  it("logs when no invite call exists at all", function()
    _G.InviteByName, _G.InviteUnit, _G.C_PartyInfo.InviteUnit = nil, nil, nil
    click("/bfprobe invite Ana Vale")
    assert.matches("no call of this kind exists", logged())
  end)

  it("logs a call that raises an error, with its text", function()
    _G.C_PartyInfo.InviteUnit = function() error("boom") end
    click("/bfprobe invite Ana Vale")
    assert.matches("raised an error: .*boom", logged())
    assert.matches("raised an error", lines())
  end)

  it("logs not being in a group, and having no rights", function()
    click("/bfprobe invite Ana Vale")
    assert.matches("IsInRaid false; IsInGroup false; 0 member%(s%); leader false; assistant false", logged())
  end)

  it("logs the rights of a raid assistant", function()
    group.raid, group.assistant, group.members = true, true, 5
    click("/bfprobe invite Ana Vale")
    assert.matches("IsInRaid true; IsInGroup true; 5 member%(s%); leader false; assistant true", logged())
  end)

  it("asks for a name when none is given", function()
    click("/bfprobe invite dash")
    assert.same({}, calls)
    assert.matches("add the name to invite", lines())
  end)

  it("sends an invite from a timer, and logs it blocked", function()
    wow.slash("/bfprobe where invite timer Ana Vale")
    assert.same({}, wow.blocked)
    wow.advance(3)
    assert.same({}, calls)
    assert.matches("timer; C_PartyInfo.InviteUnit%(Ana Vale%): blocked %(ADDON_ACTION_BLOCKED%)", logged())
  end)

  it("sends an invite from an event on the next group change, once", function()
    wow.slash("/bfprobe where invite event Ana Vale")
    assert.same({}, calls)
    wow.fire("GROUP_ROSTER_UPDATE")
    wow.fire("GROUP_ROSTER_UPDATE")
    assert.matches("event %(GROUP_ROSTER_UPDATE%); C_PartyInfo.InviteUnit%(Ana Vale%): blocked", logged())
    local _, count = logged():gsub("INVITE ;", "")
    assert.equals(1, count)
  end)

  it("converts from an event, and from a timer", function()
    group.party, group.members = true, 2
    wow.slash("/bfprobe where convert event")
    wow.fire("GROUP_ROSTER_UPDATE")
    wow.slash("/bfprobe where convert timer")
    wow.advance(3)
    assert.matches("CONVERT ; event %(GROUP_ROSTER_UPDATE%); C_PartyInfo.ConvertToRaid%(%): blocked",
      logged())
    assert.matches("CONVERT ; timer; C_PartyInfo.ConvertToRaid%(%): blocked", logged())
  end)

  it("explains a bad where command", function()
    wow.slash("/bfprobe where invite sometime Ana")
    wow.slash("/bfprobe where invite click")
    assert.matches("use: /bfprobe where", lines())
    assert.matches("add the name to invite", lines())
  end)

  it("sends three invites from one click", function()
    click("/bfprobe many click Ana Vale, Bo Chen, Cy Dunn")
    assert.same({ { "C_PartyInfo.InviteUnit", "Ana Vale" }, { "C_PartyInfo.InviteUnit", "Bo Chen" },
      { "C_PartyInfo.InviteUnit", "Cy Dunn" } }, calls)
  end)

  it("sends invites one a second from timers", function()
    wow.slash("/bfprobe many timer Ana Vale, Bo Chen")
    wow.advance(2)
    local _, count = logged():gsub("INVITE ;", "")
    assert.equals(2, count)
  end)

  it("explains a bad many command", function()
    wow.slash("/bfprobe many fast")
    assert.matches("use: /bfprobe many", lines())
  end)

  it("converts, and shows whether the raid is true at once and a second later", function()
    group.party, group.members = true, 2
    click("/bfprobe convert Ana Vale")
    assert.matches("before: IsInRaid false.*right after the call: IsInRaid true", logged())
    assert.same({ "C_PartyInfo.ConvertToRaid", { "C_PartyInfo.InviteUnit", "Ana Vale" } },
      { calls[1][1], calls[2] })
    wow.advance(1)
    assert.matches("one second later: IsInRaid true", logged())
    assert.matches("click, right after converting", logged())
  end)

  it("converts with the global call when chosen, and logs it missing when it is", function()
    _G.ConvertToRaid = nil
    click("/bfprobe convert global")
    assert.matches("ConvertToRaid is missing on this client", logged())
  end)

  it("logs the game's replies and roster changes after a call, with the delay", function()
    click("/bfprobe invite Ana Vale")
    wow.advance(2.5)
    wow.fire("CHAT_MSG_SYSTEM", "You have invited Ana Vale to join your group.")
    wow.fire("GROUP_ROSTER_UPDATE")
    assert.matches("CHAT_MSG_SYSTEM invite ; 2.5s after the last call; names Ana Vale: yes; text: You",
      logged())
    assert.matches("GROUP_ROSTER_UPDATE invite ; 2.5s after the last call", logged())
  end)

  it("says whether a reply names the dash form, and ignores replies long after", function()
    click("/bfprobe invite dash Ana Vale")
    wow.fire("CHAT_MSG_SYSTEM", "Ana-Vale declines your group invitation.")
    assert.matches("names Ana Vale: yes", logged())
    wow.advance(181)
    wow.fire("CHAT_MSG_SYSTEM", "Someone else is busy.")
    assert.is_nil(logged():match("Someone else"))
  end)

  it("logs a reply that arrives hidden", function()
    click("/bfprobe invite Ana Vale")
    _G.issecretvalue = function() return true end
    wow.fire("CHAT_MSG_SYSTEM", "hidden")
    _G.issecretvalue = nil
    assert.matches("CHAT_MSG_SYSTEM ; <secret> 0.0s after the last call", logged())
  end)

  it("prints the game's strings, a missing one as missing, and finds related ones", function()
    _G.ERR_INVITE_PLAYER_S = "You have invited %s to join your group."
    _G.ERR_PARTY_CONVERTED_TO_RAID = "You have converted to a raid group."
    wow.slash("/bfprobe strings")
    assert.matches("ERR_INVITE_PLAYER_S = You have invited", lines())
    assert.matches("ERR_GROUP_FULL = MISSING", logged())
    assert.matches("STRINGS_OTHER ; 1 found: ERR_PARTY_CONVERTED_TO_RAID = You have converted", logged())
  end)

  it("lists the invite commands in the help", function()
    wow.slash("/bfprobe")
    for _, command in ipairs({ "calls", "strings", "invite", "where", "many", "convert" }) do
      assert.matches("/bfprobe " .. command, lines())
    end
  end)
end)
