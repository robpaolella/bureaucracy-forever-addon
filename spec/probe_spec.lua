-- luacheck: globals BFProbeDB BFProbeLookWindow
-- luacheck: max line length 130
-- Tests for BF Probe v8 (the quiet-sync tests), v7 (look and loot), v6 (invites) and v5 (lines test) (the throwaway add-on in
-- spec/probe/BFProbe/), run in the game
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
    local chunk = assert(loadfile("spec/probe/BFProbe/BFProbe.lua"))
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
    _G.IsInInstance = function() return false, "none" end
    _G.InCombatLockdown = function() return false end
    _G.GetBuildInfo = function() return "1.60.1", "70374", "", 16001 end
    _G.UnitFullName = function() return "Konvett", "Konvett" end
    local chunk = assert(loadfile("spec/probe/BFProbe/BFProbe.lua"))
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

describe("BF Probe v7 /bfprobe look", function()
  local methods, added, made, probeNs, originalCreateFrame

  local function logged() return table.concat(BFProbeDB.log, "\n") end
  local function lines() return table.concat(wow.printed, "\n") end

  -- The stand-in lacks the drawing calls the look test uses; add some, to show both paths.
  local function addMethod(name, fn)
    added[#added + 1] = { name, methods[name] }
    methods[name] = fn
  end

  local function loadProbe()
    local ns = {}
    probeNs = ns
    for _, file in ipairs({ "BFProbe", "Look", "Panels" }) do
      local chunk = assert(loadfile("spec/probe/BFProbe/" .. file .. ".lua"))
      chunk("BFProbe", ns)
    end
    wow.fire("ADDON_LOADED", "BFProbe")
    wow.printed = {}
  end

  before_each(function()
    wow.start()
    methods = getmetatable(UIParent).__index
    added = {}
    wow.knownTemplates.UIPanelButtonTemplate = true
    wow.knownTemplates.UIPanelScrollFrameTemplate = true
    -- Every frame and texture the test add-on makes, to look at.
    made = {}
    originalCreateFrame = _G.CreateFrame
    _G.CreateFrame = function(...)
      local frame = originalCreateFrame(...)
      made[#made + 1] = frame
      return frame
    end
    local makeTexture = methods.CreateTexture
    addMethod("CreateTexture", function(...)
      local frame = makeTexture(...)
      made[#made + 1] = frame
      return frame
    end)
    addMethod("CreateFontString", function(parent) return CreateFrame("FontString", nil, parent) end)
    addMethod("SetFont", function(self, path, size) self.font = { path, size }; return true end)
    addMethod("GetStringWidth", function(self) return #(self.text or "") * 8 end)
    addMethod("SetScale", function(self, scale) self.scale = scale end)
    addMethod("GetScale", function(self) return self.scale or 1 end)
    addMethod("GetPoint", function(self)
      local p = self.points[1]
      return p.point, UIParent, p.relativePoint or p.point, p.x, p.y
    end)
    addMethod("SetTexCoord", function(self, ...) self.coords = { ... } end)
    addMethod("SetVertexColor", function(self, r, g, b) self.tint = { r, g, b } end)
    addMethod("GetTexture", function(self) return self.texture end)
    addMethod("SetJustifyH", function() end)
    addMethod("SetFrameStrata", function() end)
    addMethod("RegisterForDrag", function() end)
    addMethod("EnableMouse", function() end)
    addMethod("SetMovable", function() end)
    addMethod("SetAllPoints", function() end)
    addMethod("SetTextColor", function() end)
    -- The toolkit's drawing calls the stand-in gained (#226) are taken away again, so the probe's
    -- tests see the client they were written for and add each call they need.
    for _, name in ipairs({ "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetBlendMode", "SetDrawLayer",
      "SetRotation", "SetDesaturated", "SetGradient", "SetAlpha", "GetAlpha", "SetClipsChildren",
      "CreateMaskTexture", "AddMaskTexture", "RemoveMaskTexture", "SetJustifyV", "IsMouseOver", "GetFont",
      "SetShown", "SetEnabled", "SetSpacing", "SetNonSpaceWrap", "SetHighlightColor", "SetCursorPosition",
      "SetToplevel", "Raise", "EnableKeyboard", "SetPropagateKeyboardInput", "SetHitRectInsets" }) do
      addMethod(name, nil)
    end
    _G.IsInInstance = function() return false, "none" end
    _G.InCombatLockdown = function() return false end
    _G.GetBuildInfo = function() return "1.60.1", "70374", "", 16001 end
    _G.tinsert = table.insert
    loadProbe()
  end)

  after_each(function()
    _G.CreateFrame = originalCreateFrame
    for i = #added, 1, -1 do methods[added[i][1]] = added[i][2] end
    for _, name in ipairs({ "GetBuildInfo", "IsInInstance", "InCombatLockdown", "tinsert", "BFProbeDB",
      "GetPhysicalScreenSize" }) do
      _G[name] = nil
    end
  end)

  it("opens with one command and builds all nine panels, each logging a line", function()
    wow.slash("/bfprobe look")
    local window = BFProbeLookWindow
    assert.is_true(window.shown)
    for n = 1, 9 do
      assert.matches("LOOK_PANEL ; panel " .. n, logged())
    end
    assert.matches("Panels: 1 Fonts, 2 Images, 3 Effects, 4 Lists, 5 Settings, 6 Icons, 7 Window, 8 Roll, 9 Worn", lines())
    assert.matches("Panel 1: Fonts", window.heading.text)
    assert.matches("^Testing: ", window.tests.text)
  end)

  it("opens on the panel asked for, and says so when there is none", function()
    wow.slash("/bfprobe look 7")
    assert.matches("Panel 7: Window", BFProbeLookWindow.heading.text)
    wow.slash("/bfprobe look 10")
    assert.matches("no panel 10 yet", lines())
  end)

  it("logs a call the game lacks as missing, not raised", function()
    wow.slash("/bfprobe look")
    assert.matches("LOOK_MISSING ; lines: SetSnapToPixelGrid is missing on this client", logged())
    assert.matches("LOOK_MISSING ; lines: GetPhysicalScreenSize is missing", logged())
    assert.is_nil(logged():match("LOOK_PANEL ; panel %d %b() failed"))
  end)

  it("logs a call that errors with its error, and carries on", function()
    methods.SetVertexColor = function() error("no tint here") end
    wow.slash("/bfprobe look")
    assert.matches("LOOK_ERROR ; nine SetVertexColor: .-no tint here", logged())
    assert.matches("LOOK_PANEL ; panel 2 %(Images%) built", logged())
  end)

  it("logs a panel that fails as failed, and still opens the others", function()
    probeNs.Look.AddPanel(3, "Broken", "nothing", function() error("panel broke") end)
    wow.slash("/bfprobe look")
    assert.matches("LOOK_ERROR ; panel 3: .-panel broke", logged())
    assert.matches("LOOK_PANEL ; panel 3 %(Broken%) failed", logged())
    assert.matches("LOOK_PANEL ; panel 7 %(Window%) built", logged())
    assert.is_true(BFProbeLookWindow.shown)
  end)

  it("measures every symbol in every font and logs the widths", function()
    wow.slash("/bfprobe look")
    local entries = logged()
    for _, label in ipairs({ "Archivo regular", "Archivo medium", "Archivo semibold", "Newsreader regular",
      "Newsreader semibold", "Cinzel semibold", "Archivo variable" }) do
      assert.matches("LOOK_FONT ; " .. label, entries)
    end
    assert.matches("▾=24", entries)
    assert.matches("⏱=", entries)
    assert.matches("SetFont by size 11:true 13:true 16:true 24:true", entries)
  end)

  it("draws the images from the Media folder, nine pieces per box", function()
    wow.slash("/bfprobe look 2")
    assert.matches("LOOK_IMAGE ; Wordmark.tga; SetTexture ok true", logged())
    assert.matches("LOOK_IMAGE ; Mark.tga", logged())
    assert.matches("LOOK_NINE", logged())
    local pieces = 0
    for _, frame in ipairs(made) do
      if frame.coords and frame.texture == "Interface\\AddOns\\BFProbe\\Media\\RoundedSquare.tga" then
        pieces = pieces + 1
        assert.equals(4, #frame.coords)
      end
    end
    assert.equals(9 * 4 * 3, pieces)
  end)

  it("measures a 1 px line at three scales", function()
    wow.slash("/bfprobe look 2")
    assert.matches("LOOK_LINES ; scale 0.6: .-scale 1: .-scale 1.4:", logged())
  end)

  it("scales, moves and reopens the window where it was left, at its scale", function()
    wow.slash("/bfprobe look 7")
    local window = BFProbeLookWindow
    local clicked
    for _, frame in ipairs(made) do
      if frame.kind == "Button" and frame.text == "1.4" then
        frame.scripts.OnClick(frame)
        clicked = true
      end
    end
    assert.is_true(clicked)
    assert.equals(1.4, window.scale)
    assert.equals(1.4, BFProbeDB.look.scale)
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -50)
    window.scripts.OnDragStop(window)
    assert.same({ "TOPLEFT", "TOPLEFT", 40, -50 },
      { BFProbeDB.look.point, BFProbeDB.look.relative, BFProbeDB.look.x, BFProbeDB.look.y })
    assert.matches("moved; position kept: TOPLEFT", logged())
    -- After /reload: the saved data survives, the window is built again.
    local saved = BFProbeDB
    -- The add-on, loaded again, draws its minimap button with the stand-in's own calls, changed above.
    local probeMethods = {}
    for i = #added, 1, -1 do
      local name = added[i][1]
      if probeMethods[name] == nil then probeMethods[name] = methods[name] or false end
      methods[name] = added[i][2]
    end
    wow.start({ saved = { BFProbeDB = saved } })
    for name, fn in pairs(probeMethods) do methods[name] = fn or nil end
    _G.CreateFrame = (function(original) return function(...)
      local frame = original(...)
      made[#made + 1] = frame
      return frame
    end end)(_G.CreateFrame)
    loadProbe()
    wow.slash("/bfprobe look")
    assert.equals(1.4, BFProbeLookWindow.scale)
    assert.same({ "TOPLEFT", 40, -50 },
      { BFProbeLookWindow.points[1].point, BFProbeLookWindow.points[1].x, BFProbeLookWindow.points[1].y })
  end)

  it("closes with Esc: the window is in the special frames, and closing is logged", function()
    wow.slash("/bfprobe look")
    local found
    for _, name in ipairs(UISpecialFrames) do
      if name == "BFProbeLookWindow" then found = true end
    end
    assert.is_true(found)
    BFProbeLookWindow:Hide()
    assert.matches("LOOK_WINDOW ; closed", logged())
  end)

  it("lists the look command in the help", function()
    wow.slash("/bfprobe")
    assert.matches("/bfprobe look", lines())
  end)

  describe("panels 3 to 6, 8 and 9", function()
    local function find(kind, label)
      for _, frame in ipairs(made) do
        if frame.kind == kind and frame.text == label then return frame end
      end
    end

    after_each(function()
      for _, name in ipairs({ "RandomRoll", "GetInventoryItemLink", "CreateColor", "Settings", "C_Item", "C_ClassColor",
        "RAID_CLASS_COLORS", "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil", "GetTime" }) do
        _G[name] = nil
      end
      wow.knownTemplates.WowScrollBoxList, wow.knownTemplates.MinimalScrollBar = nil, nil
    end)

    it("logs each effect as missing when the game lacks it", function()
      wow.slash("/bfprobe look 3")
      assert.matches("LOOK_MISSING ; colour: CreateColor is missing", logged())
      assert.matches("LOOK_MISSING ; effects mask: CreateMaskTexture is missing", logged())
      assert.matches("LOOK_MISSING ; effects clip: SetClipsChildren is missing", logged())
      assert.matches("LOOK_EFFECT ; gradient: SetGradient not drawn", logged())
      assert.matches("LOOK_EFFECT ; clip: SetClipsChildren not applied", logged())
    end)

    it("draws the effects when the game has them", function()
      _G.CreateColor = function(r, g, b, a) return { r, g, b, a } end
      local calls = {}
      addMethod("SetGradient", function(_, ...) calls.gradient = { ... } end)
      addMethod("CreateMaskTexture", function() return CreateFrame("MaskTexture") end)
      addMethod("AddMaskTexture", function(_, mask) calls.mask = mask end)
      addMethod("SetClipsChildren", function(_, on) calls.clip = on end)
      addMethod("SetBlendMode", function(_, mode) calls.blend = mode end)
      wow.slash("/bfprobe look 3")
      assert.equals("HORIZONTAL", calls.gradient[1])
      assert.is_table(calls.mask)
      assert.is_true(calls.clip)
      assert.equals("ADD", calls.blend)
      assert.matches("gradient: SetGradient called", logged())
      assert.matches("mask: AddMaskTexture called", logged())
    end)

    it("logs an effect call that errors, with its error", function()
      _G.CreateColor = function() return {} end
      addMethod("SetGradient", function() error("bad colour") end)
      wow.slash("/bfprobe look 3")
      assert.matches("LOOK_ERROR ; effects gradient SetGradient: .-bad colour", logged())
    end)

    it("logs the list's missing parts, then builds 100 rows when the game has the ScrollBox", function()
      wow.slash("/bfprobe look 4")
      assert.matches("LOOK_ERROR ; lists ScrollBox: .-WowScrollBoxList", logged())
      assert.matches("LOOK_LIST ; WowScrollBoxList FAILED", logged())
    end)

    it("fills a ScrollBox from a data provider of 100 rows", function()
      wow.knownTemplates.WowScrollBoxList, wow.knownTemplates.MinimalScrollBar = true, true
      local view = { SetElementInitializer = function(self, _, init) self.init = init end }
      _G.CreateScrollBoxListLinearView = function() return view end
      _G.ScrollUtil = { InitScrollBoxListWithScrollBar = function() end }
      _G.CreateDataProvider = function()
        local p = { rows = {} }
        function p:Insert(row) self.rows[#self.rows + 1] = row end
        return p
      end
      local provided
      addMethod("SetDataProvider", function(_, p)
        provided = p
        -- The game draws only the visible rows.
        for i = 1, 12 do view.init(CreateFrame("Button"), p.rows[i]) end
      end)
      wow.slash("/bfprobe look 4")
      assert.equals(100, #provided.rows)
      assert.matches("SetDataProvider ok", logged())
      assert.matches("CreateDataProvider %(100 rows%) ok", logged())
      assert.matches("rows drawn on first show: 12", logged())
    end)

    it("registers the settings page once, and opens it from a button", function()
      local registered, opened = {}, {}
      _G.Settings = {
        RegisterCanvasLayoutCategory = function(canvas, name)
          registered[#registered + 1] = name
          return { GetID = function() return 42 end, canvas = canvas }
        end,
        RegisterAddOnCategory = function() end,
        OpenToCategory = function(id) opened[#opened + 1] = id end,
      }
      wow.slash("/bfprobe look 5")
      assert.same({ "BF Probe" }, registered)
      assert.matches("RegisterAddOnCategory ok", logged())
      find("Button", "Open the page from code").scripts.OnClick()
      assert.same({ 42 }, opened)
      assert.matches("OpenToCategory from code called", logged())
    end)

    it("logs the settings calls as missing when the game lacks the Settings API", function()
      wow.slash("/bfprobe look 5")
      assert.matches("LOOK_MISSING ; settings: Settings.RegisterCanvasLayoutCategory is missing", logged())
      assert.matches("RegisterCanvasLayoutCategory FAILED", logged())
    end)

    it("logs icons, item data and colours, from the game's calls or their fallbacks", function()
      _G.C_Item = {
        GetItemInfoInstant = function(id) return id, "Weapon", "Sword", "INVTYPE_WEAPON", 135349 end,
        GetItemQualityByID = function() return 5 end,
        GetItemQualityColor = function() return 1, 0.5, 0 end,
      }
      _G.RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
      wow.slash("/bfprobe look 6")
      assert.matches("LOOK_ICONS ; atlases .-warrior set/nil", logged())
      assert.matches("LOOK_ITEMS ; 6948: icon 135349, equip INVTYPE_WEAPON, quality 5", logged())
      assert.matches("LOOK_QUALITY ; 0=1.00,0.50,0.00 via C_Item", logged())
      assert.matches("warrior=0.78,0.61,0.43 via RAID_CLASS_COLORS", logged())
      assert.matches("paladin=none via missing", logged())
    end)

    it("prefers C_ClassColor when the game has it", function()
      _G.C_ClassColor = { GetClassColor = function() return { r = 1, g = 0, b = 0 } end }
      wow.slash("/bfprobe look 6")
      assert.matches("druid=1.00,0.00,0.00 via C_ClassColor", logged())
    end)

    it("rolls 1 to 100 on a click and logs the line arriving", function()
      local rolled
      _G.RandomRoll = function(low, high) rolled = { low, high } end
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      assert.same({ 1, 100 }, rolled)
      assert.matches("click 1: RandomRoll%(1, 100%) call ok true", logged())
      wow.advance(1)
      wow.fire("CHAT_MSG_SYSTEM", "Masterlooter rolls 57 (1-100)")
      assert.matches("LOOK_ROLL ; arrived: roll line, .-rolls 57 %(1%-100%)", logged())
    end)

    it("logs a blocked roll, and doesn't take a later roll line for its result", function()
      _G.RandomRoll = function() end
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      wow.fire("ADDON_ACTION_BLOCKED", "BFProbe", "RandomRoll")
      assert.matches("LOOK_ROLL ; blocked: ADDON_ACTION_BLOCKED BFProbe RandomRoll", logged())
      wow.fire("CHAT_MSG_SYSTEM", "Masterlooter rolls 57 (1-100)")
      assert.is_nil(logged():match("arrived"))
    end)

    it("ignores another add-on's blocked action", function()
      _G.RandomRoll = function() end
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      wow.fire("ADDON_ACTION_BLOCKED", "OtherAddon", "RandomRoll")
      wow.fire("ADDON_ACTION_BLOCKED", "BFProbe", "SendChatMessage")
      assert.is_nil(logged():match("blocked: ADDON"))
      wow.fire("CHAT_MSG_SYSTEM", "Masterlooter rolls 12 (1-100)")
      assert.matches("arrived: roll line", logged())
    end)

    it("tells apart two players with the same first name", function()
      wow.state.player = "Ana Vale"
      _G.RandomRoll = function() end
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      wow.fire("CHAT_MSG_SYSTEM", "Ana Smith rolls 57 (1-100)")
      assert.is_nil(logged():match("arrived"))
      wow.fire("CHAT_MSG_SYSTEM", "Ana Vale rolls 12 (1-100)")
      assert.matches("arrived: roll line", logged())
    end)

    it("says in the panel when the roll call was not made", function()
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      local found
      for _, frame in ipairs(made) do
        if frame.text and frame.text:match("the roll call was not made") then found = true end
      end
      assert.is_true(found)
    end)

    it("ignores another player's roll line", function()
      _G.RandomRoll = function() end
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      wow.fire("CHAT_MSG_SYSTEM", "Bob rolls 57 (1-100)")
      assert.is_nil(logged():match("arrived"))
      wow.fire("CHAT_MSG_SYSTEM", "Masterlooter rolls 12 (1-100)")
      assert.matches("arrived: roll line", logged())
    end)

    it("logs a roll line that arrives hidden", function()
      _G.RandomRoll = function() end
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      wow.fire("CHAT_MSG_SYSTEM", setmetatable({}, { __index = function() error("secret") end }))
      assert.matches("LOOK_ROLL ; arrived hidden", logged())
    end)

    it("logs a roll call that is missing or errors, never raised", function()
      wow.slash("/bfprobe look 8")
      find("Button", "Roll 1-100").scripts.OnClick()
      assert.matches("LOOK_MISSING ; roll: RandomRoll is missing", logged())
      assert.matches("call ok false", logged())
      _G.RandomRoll = function() error("protected") end
      find("Button", "Roll 1-100").scripts.OnClick()
      assert.matches("call ok false .-protected", logged())
    end)

    it("logs the link for each worn slot, and the slot its equip location gives", function()
      _G.GetInventoryItemLink = function(_, slot) if slot == 1 or slot == 16 then return "|cff|Hitem:1:|h[Thing]|h|r" end end
      _G.C_Item = { GetItemInfoInstant = function(link)
        return 1, "x", "y", link and "INVTYPE_HEAD", 1
      end }
      wow.slash("/bfprobe look 9")
      local entries = logged()
      assert.matches("LOOK_WORN ; 2 of 19 slots have a link; equip location fits the slot for 2 of 2", entries)
      assert.matches("1 Head: !cff!Hitem:1:!h%[Thing%]!h!r equip INVTYPE_HEAD", entries)
      assert.matches("5 Chest: empty", entries)
      assert.matches("4 Shirt: empty", entries)
      assert.matches("19 Tabard: empty", entries)
    end)

    it("logs the calls the panels use as missing, once each, when the game lacks them", function()
      -- The add-on's stand-in has these two (#342); this game lacks them.
      _G.GetInventoryItemLink, _G.C_Item.GetItemInfoInstant = nil, nil
      wow.slash("/bfprobe look")
      for _, call in ipairs({ "C_Item.GetItemInfoInstant", "GetInventoryItemLink", "CreateScrollBoxListLinearView",
        "C_ClassColor.GetClassColor", "RandomRoll", "Settings.RegisterCanvasLayoutCategory" }) do
        local _, count = logged():gsub(call:gsub("%.", "%%.") .. " is missing", "")
        assert.is_true(count <= 1, call)
      end
      assert.matches("worn: GetInventoryItemLink is missing", logged())
      assert.matches("icons: C_Item.GetItemInfoInstant is missing", logged())
    end)

    it("logs the worn call erroring, never raised", function()
      _G.GetInventoryItemLink = function() error("no inventory") end
      wow.slash("/bfprobe look 9")
      assert.matches("LOOK_ERROR ; worn GetInventoryItemLink: .-no inventory", logged())
      assert.matches("1 Head: call failed", logged())
    end)
  end)
end)

describe("BF Probe v7 /bfprobe loot", function()
  local bags

  local function logged() return table.concat(BFProbeDB.log, "\n") end
  local function lines() return table.concat(wow.printed, "\n") end

  local function loadProbe()
    local ns = {}
    for _, file in ipairs({ "BFProbe", "Look", "Panels", "Loot", "Trade" }) do
      local chunk = assert(loadfile("spec/probe/BFProbe/" .. file .. ".lua"))
      chunk("BFProbe", ns)
    end
    wow.fire("ADDON_LOADED", "BFProbe")
    wow.printed = {}
  end

  -- A master looter in a group, with two items in the loot window.
  local function masterLoot()
    wow.state.player = "Mas Looter"
    wow.state.group = { "Mas Looter", "Other Person" }
    wow.state.groupIsRaid = true
    _G.Enum.LootMethod = { Group = 1, Masterlooter = 2 }
    wow.state.lootMethod = { 2, 0, 0 }
    wow.openLoot({
      { link = "[Sword]", name = "Sword", quality = 4, candidates = { "Other Person", "Mas Looter" } },
      { link = "[Ring]", name = "Ring", quality = 4, candidates = { "Mas Looter" } },
    })
  end

  before_each(function()
    wow.start()
    -- The probe's tests set the bag calls themselves, or leave them missing.
    for _, name in ipairs({ "C_Container", "C_TooltipInfo", "BIND_TRADE_TIME_REMAINING", "ItemLocation",
      "NUM_BAG_SLOTS" }) do
      _G[name] = nil
    end
    wow.knownTemplates.UIPanelButtonTemplate = true
    local methods = getmetatable(UIParent).__index
    methods.SetFrameStrata = methods.SetFrameStrata or function() end
    _G.IsInInstance = function() return true, "raid" end
    _G.InCombatLockdown = function() return false end
    _G.GetBuildInfo = function() return "1.60.1", "70374", "", 16001 end
    _G.tinsert = table.insert
    bags = {}
    loadProbe()
  end)

  after_each(function()
    for _, name in ipairs({ "IsInInstance", "InCombatLockdown", "GetBuildInfo", "tinsert", "BFProbeDB", "C_Container",
      "C_TooltipInfo", "ItemLocation", "LootSlot", "BIND_TRADE_TIME_REMAINING", "NUM_BAG_SLOTS" }) do
      _G[name] = nil
    end
    _G.Enum.LootMethod, _G.Enum.TooltipDataLineType = nil, nil
  end)

  describe("1 take all", function()
    it("gives every slot to oneself on the Take all button's click", function()
      masterLoot()
      local original, made = _G.CreateFrame, {}
      _G.CreateFrame = function(...)
        local f = original(...)
        made[#made + 1] = f
        return f
      end
      wow.slash("/bfprobe loot 1")
      _G.CreateFrame = original
      local button
      for _, f in ipairs(made) do
        if f.text == "Take all" then button = f end
      end
      assert.is_table(button)
      assert.same({}, wow.gives)
      wow.click(function() button.scripts.OnClick(button) end)
      assert.equals(2, #wow.gives)
      assert.matches("LOOT_TAKE ; click; give;", logged())
    end)

    it("takes all from a typed command: the second slot goes to oneself, the first to the right index", function()
      masterLoot()
      wow.slash("/bfprobe loot 1 now")
      assert.same({ { slot = 1, candidate = 2 }, { slot = 2, candidate = 1 } }, wow.gives)
      assert.matches("LOOT_TAKE ; typed command; give;", logged())
      assert.matches("slot 1 %(%[Sword%]%) to Mas Looter %(candidate 2%): ran", logged())
    end)

    it("logs a call that raises, with its text, and one that is blocked", function()
      masterLoot()
      _G.GiveMasterLoot = function(slot)
        if slot == 1 then error("cannot assign") end
        wow.fire("ADDON_ACTION_BLOCKED", "BFProbe", "GiveMasterLoot")
      end
      wow.slash("/bfprobe loot 1 now")
      assert.matches("slot 1 .-raised an error: .-cannot assign", logged())
      assert.matches("slot 2 .-blocked %(ADDON_ACTION_BLOCKED%)", logged())
    end)

    it("loots slot by slot with LootSlot, and logs LootSlot as an error when missing", function()
      masterLoot()
      wow.slash("/bfprobe loot 1 slots")
      assert.matches("slot 1 .-LootSlot is missing on this client", logged())
      local looted = {}
      _G.LootSlot = function(slot) looted[#looted + 1] = slot end
      wow.slash("/bfprobe loot 1 slots")
      assert.same({ 1, 2 }, looted)
      assert.same({}, wow.gives)
    end)

    it("logs no master loot, no group and no loot window as such", function()
      masterLoot()
      wow.state.lootMethod = { 1, 0, 0 }
      wow.slash("/bfprobe loot 1 now")
      assert.matches("not tried: Group, so no master loot", logged())
      wow.state.group, wow.state.groupIsRaid = { "Mas Looter" }, false
      wow.slash("/bfprobe loot 1 now")
      assert.matches("not tried: no group, so no master loot", logged())
      wow.closeLoot()
      wow.slash("/bfprobe loot 1 now")
      assert.matches("no loot window open %(count 0%)", logged())
      assert.same({}, wow.gives)
    end)

    it("takes nothing with no click on LOOT_OPENED until armed, once, then switches itself off", function()
      masterLoot()
      assert.same({}, wow.gives)
      wow.slash("/bfprobe loot 1 auto")
      assert.same({}, wow.gives)
      wow.fire("LOOT_OPENED", false)
      assert.equals(2, #wow.gives)
      assert.matches("LOOT_AUTO ; LOOT_OPENED; armed take all runs once", logged())
      wow.fire("LOOT_READY")
      wow.fire("LOOT_OPENED", false)
      assert.equals(2, #wow.gives)
    end)

    it("takes all on LOOT_READY when armed, and the same window's LOOT_OPENED then takes nothing more", function()
      masterLoot()
      wow.slash("/bfprobe loot 1 auto")
      wow.fire("LOOT_READY")
      assert.equals(2, #wow.gives)
      wow.fire("LOOT_OPENED", false)
      assert.equals(2, #wow.gives)
    end)

    it("can be switched off before the window opens", function()
      masterLoot()
      wow.slash("/bfprobe loot 1 auto")
      wow.slash("/bfprobe loot 1 off")
      wow.fire("LOOT_OPENED", false)
      assert.same({}, wow.gives)
    end)

    it("logs the error and bags-full messages after a take, with the time since it", function()
      masterLoot()
      wow.slash("/bfprobe loot 1 now")
      wow.advance(2)
      wow.fire("UI_ERROR_MESSAGE", 50, "Inventory is full.")
      wow.fire("BAG_UPDATE_DELAYED")
      assert.matches("UI_ERROR_MESSAGE ; 2.0s after the last loot test; t=2.00; 50, Inventory is full.", logged())
      assert.matches("BAG_UPDATE_DELAYED ; 2.0s after the last loot test", logged())
    end)

    it("logs no error message once the minute is up", function()
      masterLoot()
      wow.slash("/bfprobe loot 1 now")
      wow.advance(61)
      wow.fire("UI_ERROR_MESSAGE", 50, "Inventory is full.")
      assert.not_matches("UI_ERROR_MESSAGE", logged())
    end)
  end)

  describe("2 copies", function()
    local function fillBags(items)
      bags = items
      _G.NUM_BAG_SLOTS = 1
      _G.C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 3 or 0 end,
        GetContainerItemInfo = function(bag, slot)
          local item = bags[bag .. ":" .. slot]
          return item and { hyperlink = item.link, itemID = item.id, stackCount = 1, quality = 4 } or nil
        end,
      }
      _G.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
      _G.C_Item.GetItemGUID = function(location)
        local item = bags[location.bag .. ":" .. location.slot]
        return item and item.guid
      end
    end

    it("logs a missing bag call as missing", function()
      wow.slash("/bfprobe loot 2")
      assert.matches("LOOT_MISSING ; bags: C_Container.GetContainerNumSlots is missing", logged())
    end)

    it("logs a missing GetContainerItemInfo, and a missing ItemLocation, as missing", function()
      fillBags({ ["0:1"] = { link = "[Ring]", id = 7, guid = "x" } })
      _G.C_Container.GetContainerItemInfo = nil
      wow.slash("/bfprobe loot 2")
      assert.matches("LOOT_MISSING ; bags: C_Container.GetContainerItemInfo is missing", logged())
      fillBags({ ["0:1"] = { link = "[Ring]", id = 7, guid = "x" } })
      _G.ItemLocation = nil
      wow.slash("/bfprobe loot 2")
      assert.matches("no item location %(ItemLocation is missing%)", logged())
    end)

    it("says each copy has its own id", function()
      fillBags({ ["0:1"] = { link = "[Ring]", id = 7, guid = "Item-1" }, ["0:2"] = { link = "[Ring]", id = 7, guid = "Item-2" } })
      wow.slash("/bfprobe loot 2")
      assert.matches("item 7 x2 places: 0:1=Item%-1, 0:2=Item%-2 %-> each copy has its own id", logged())
    end)

    it("says copies share an id when they do", function()
      fillBags({ ["0:1"] = { link = "[Ring]", id = 7, guid = "Item-1" }, ["0:2"] = { link = "[Ring]", id = 7, guid = "Item-1" } })
      wow.slash("/bfprobe loot 2")
      assert.matches("SAME id for different copies %(unresolved%)", logged())
    end)

    it("logs a missing GetItemGUID", function()
      fillBags({ ["0:1"] = { link = "[Ring]", id = 7, guid = "x" } })
      _G.C_Item.GetItemGUID = nil
      wow.slash("/bfprobe loot 2")
      assert.matches("C_Item.GetItemGUID is missing", logged())
    end)

    it("logs the bag events after the test, with the time", function()
      fillBags({ ["0:1"] = { link = "[Ring]", id = 7, guid = "Item-1" } })
      wow.slash("/bfprobe loot 2 save")
      wow.advance(3)
      wow.fire("BAG_UPDATE_DELAYED")
      assert.matches("BAG_UPDATE_DELAYED ; 3.0s after the last loot test", logged())
    end)

    it("saves a list and then reports each id kept (moved) or gone", function()
      fillBags({ ["0:1"] = { link = "[Ring]", id = 7, guid = "Item-1" }, ["0:2"] = { link = "[Cape]", id = 8, guid = "Item-2" } })
      wow.slash("/bfprobe loot 2 save")
      assert.equals(2, #BFProbeDB.lootGuids)
      fillBags({ ["0:3"] = { link = "[Ring]", id = 7, guid = "Item-1" }, ["0:2"] = { link = "[Cape]", id = 8, guid = "Item-9" } })
      wow.slash("/bfprobe loot 2")
      assert.matches("%[Ring%]: same id, was 0:1 now 0:3", logged())
      assert.matches("%[Cape%]: id Item%-2 is gone", logged())
    end)
  end)

  describe("3 trade time", function()
    local function bagWith(link, quality)
      _G.NUM_BAG_SLOTS = 0
      _G.C_Container = {
        GetContainerNumSlots = function() return 1 end,
        GetContainerItemInfo = function() return { hyperlink = link, itemID = 5, stackCount = 1, quality = quality } end,
      }
      _G.ItemLocation = { CreateFromBagAndSlot = function() return {} end }
      _G.C_Item.GetItemGUID = function() return "Item-1" end
    end

    it("logs a missing tooltip call as missing", function()
      bagWith("[Sword]", 4)
      wow.slash("/bfprobe loot 3")
      assert.matches("C_TooltipInfo.GetBagItem is missing", logged())
    end)

    it("finds the trade line by its line type and shows its text", function()
      bagWith("[Sword]", 4)
      _G.Enum.TooltipDataLineType = { TradeTimeRemaining = 20, Blank = 0 }
      _G.C_TooltipInfo = { GetBagItem = function()
        return { lines = { { type = 0, leftText = "Sword" },
          { type = 20, leftText = "You may trade this item for 1 hour 59 min." } } }
      end }
      wow.slash("/bfprobe loot 3")
      assert.matches("trade line: You may trade this item for 1 hour 59 min. %(TradeTimeRemaining line%)", logged())
      assert.matches("1 item%(s%) with a trade line, 0 without", logged())
    end)

    it("finds the trade line by the game's own text when the line type is unknown", function()
      bagWith("[Sword]", 4)
      _G.BIND_TRADE_TIME_REMAINING = "You may trade this item for %s."
      _G.C_TooltipInfo = { GetBagItem = function()
        return { lines = { { type = 1, leftText = "You may trade this item for 30 min." } } }
      end }
      wow.slash("/bfprobe loot 3")
      assert.matches("%(text matches BIND_TRADE_TIME_REMAINING%)", logged())
    end)

    it("shows every line of an item with no trade line (not tradeable or expired)", function()
      bagWith("[Sword]", 4)
      _G.C_TooltipInfo = { GetBagItem = function()
        return { lines = { { type = 1, leftText = "Sword" }, { type = 2, leftText = "Soulbound" } } }
      end }
      wow.slash("/bfprobe loot 3")
      assert.matches("no trade line; lines: 1:Sword | 2:Soulbound", logged())
      wow.slash("/bfprobe loot 3 0 1")
      assert.matches("bag 0 slot 1; trade line: none; lines: 1:Sword | 2:Soulbound", logged())
    end)

    it("logs an error from the tooltip call with its text, never raised", function()
      bagWith("[Sword]", 4)
      _G.C_TooltipInfo = { GetBagItem = function() error("no tooltip") end }
      wow.slash("/bfprobe loot 3")
      assert.matches("C_TooltipInfo.GetBagItem raised: .-no tooltip", logged())
    end)

    it("logs a hidden tooltip text as hidden", function()
      bagWith("[Sword]", 4)
      _G.C_TooltipInfo = { GetBagItem = function() return { lines = { { type = 1, leftText = wow.secret } } } end }
      wow.slash("/bfprobe loot 3")
      assert.matches("1:<secret>", logged())
    end)
  end)

  it("lists the tests, and logs a test that errors, never raised", function()
    wow.slash("/bfprobe loot")
    assert.matches("/bfprobe loot 3", lines())
    _G.GetNumLootItems = function() error("loot broke") end
    wow.slash("/bfprobe loot 1 now")
    assert.matches("GetNumLootItems raised: .-loot broke", logged())
  end)
end)

describe("BF Probe v7 /bfprobe loot 4 to 8", function()
  local trade, cursor, picked

  local function logged() return table.concat(BFProbeDB.log, "\n") end
  local function lines() return table.concat(wow.printed, "\n") end

  local function loadProbe()
    local ns = {}
    for _, file in ipairs({ "BFProbe", "Look", "Panels", "Loot", "Trade" }) do
      local chunk = assert(loadfile("spec/probe/BFProbe/" .. file .. ".lua"))
      chunk("BFProbe", ns)
    end
    wow.fire("ADDON_LOADED", "BFProbe")
    wow.printed = {}
  end

  -- A trade window stand-in: two sides' slots, and a bag with one item (bag 0 slot 1).
  local function tradeCalls()
    trade = { mine = {}, theirs = {} }
    cursor, picked = false, nil
    _G.UnitName = function(unit) if unit == "NPC" then return "Guild" end return "Mas" end
    _G.GetUnitName = function(unit) if unit == "NPC" then return "Guild Mate" end return "Mas Looter" end
    _G.GetTradePlayerItemLink = function(i) return trade.mine[i] end
    _G.GetTradeTargetItemLink = function(i) return trade.theirs[i] end
    _G.GetTradePlayerItemInfo = function(i) return trade.mine[i] and "Sword", nil, 1 end
    _G.C_Container = {
      GetContainerItemInfo = function(bag, slot)
        return bag == 0 and slot == 1 and { hyperlink = "[Sword]", itemID = 5 } or nil
      end,
      PickupContainerItem = function() cursor, picked = true, "[Sword]" end,
      UseContainerItem = function() trade.mine[1] = "[Sword]" end,
    }
    _G.CursorHasItem = function() return cursor end
    _G.ClearCursor = function() cursor = false end
    _G.ClickTradeButton = function(i) trade.mine[i], cursor = picked, false end
  end

  local function openTrade()
    wow.fire("TRADE_SHOW")
  end

  before_each(function()
    wow.start()
    wow.knownTemplates.UIPanelButtonTemplate = true
    local methods = getmetatable(UIParent).__index
    methods.SetFrameStrata = methods.SetFrameStrata or function() end
    _G.IsInInstance = function() return true, "raid" end
    _G.InCombatLockdown = function() return false end
    _G.GetBuildInfo = function() return "1.60.1", "70374", "", 16001 end
    _G.tinsert = table.insert
    tradeCalls()
    loadProbe()
  end)

  after_each(function()
    for _, name in ipairs({ "IsInInstance", "InCombatLockdown", "GetBuildInfo", "tinsert", "BFProbeDB", "C_Container",
      "GetTradePlayerItemLink", "GetTradeTargetItemLink", "GetTradePlayerItemInfo", "CursorHasItem", "ClearCursor",
      "ClickTradeButton", "RandomRoll", "ERR_TRADE_COMPLETE", "ERR_TRADE_NOT_ON_TAPLIST" }) do
      _G[name] = nil
    end
  end)

  describe("4 the trade window", function()
    it("logs the window with the partner's names, the offers, and the events in order with the time", function()
      openTrade()
      assert.matches("TRADE_SHOW ; #1 t=0.00; UnitName Guild; GetUnitName Guild Mate; combat false", logged())
      trade.mine[1] = "[Sword]"
      wow.advance(1)
      wow.fire("TRADE_PLAYER_ITEM_CHANGED", 1)
      assert.matches("TRADE_PLAYER_ITEM_CHANGED ; #2 t=1.00;.-args 1; mine %[1=%[Sword%] %(Sword x1%)%]", logged())
      trade.theirs[2] = "[Ring]"
      wow.fire("TRADE_TARGET_ITEM_CHANGED", 2)
      wow.fire("TRADE_ACCEPT_UPDATE", 1, 0)
      assert.matches("TRADE_ACCEPT_UPDATE ;.-args 1, 0; mine .-theirs %[2=%[Ring%]%]", logged())
    end)

    it("logs Trade complete and the close in the order they came", function()
      _G.ERR_TRADE_COMPLETE = "Trade complete."
      openTrade()
      wow.fire("UI_INFO_MESSAGE", 17, "Trade complete.")
      wow.fire("TRADE_CLOSED")
      local info = logged():find("UI_INFO_MESSAGE ; #2", 1, true)
      local closed = logged():find("TRADE_CLOSED ; #3", 1, true)
      assert.is_true(info < closed)
      assert.matches("17, Trade complete.; this is ERR_TRADE_COMPLETE", logged())
    end)

    it("logs a cancelled trade and the request events", function()
      wow.fire("TRADE_REQUEST", "Guild Mate")
      wow.fire("TRADE_REQUEST_CANCEL")
      openTrade()
      wow.fire("TRADE_CLOSED")
      assert.matches("TRADE_REQUEST ;.-no trade open;.-args Guild Mate", logged())
      assert.matches("TRADE_REQUEST_CANCEL ;", logged())
      assert.matches("TRADE_CLOSED ;.-UnitName Guild", logged())
    end)

    it("logs the combat state during the trade", function()
      _G.InCombatLockdown = function() return true end
      openTrade()
      assert.matches("TRADE_SHOW ;.-combat true", logged())
    end)

    it("logs the messages around the trade, then stops after 30 seconds", function()
      openTrade()
      wow.fire("UI_ERROR_MESSAGE", 1, "That player is not eligible.")
      wow.fire("CHAT_MSG_SYSTEM", "Trade cancelled.")
      wow.fire("TRADE_CLOSED")
      wow.advance(10)
      wow.fire("UI_ERROR_MESSAGE", 2, "after")
      wow.advance(30)
      wow.fire("UI_ERROR_MESSAGE", 3, "late")
      assert.matches("UI_ERROR_MESSAGE ; #2 t=0.00; trade open true; 1, That player is not eligible.", logged())
      assert.matches("CHAT_MSG_SYSTEM trade ;.-Trade cancelled.", logged())
      assert.matches("UI_ERROR_MESSAGE ;.-2, after", logged())
      assert.not_matches("3, late", logged())
    end)

    it("logs a hidden message as hidden", function()
      openTrade()
      wow.fire("CHAT_MSG_SYSTEM", wow.secret)
      assert.matches("CHAT_MSG_SYSTEM trade ;.-<secret>", logged())
    end)

    it("places the owed item on the button's click", function()
      wow.slash("/bfprobe loot 4 set 0 1")
      assert.matches("TRADE_OWED ; bag 0 slot 1: %[Sword%]", logged())
      local original, made = _G.CreateFrame, {}
      _G.CreateFrame = function(...)
        local f = original(...)
        made[#made + 1] = f
        return f
      end
      wow.slash("/bfprobe loot 4")
      _G.CreateFrame = original
      local button
      for _, f in ipairs(made) do
        if f.text == "Place owed item" then button = f end
      end
      openTrade()
      wow.click(function() button.scripts.OnClick(button) end)
      assert.equals("[Sword]", trade.mine[1])
      assert.matches("TRADE_PLACE ; click; pickup;.-slot 1;.-pick up C_Container.PickupContainerItem%(0, 1%): ran", logged())
      assert.matches("click ClickTradeButton%(1%): ran", logged())
    end)

    it("places from a typed command, in the first free slot, with either way", function()
      wow.slash("/bfprobe loot 4 set 0 1")
      openTrade()
      trade.mine[1] = "[Other]"
      wow.slash("/bfprobe loot 4 place")
      assert.equals("[Sword]", trade.mine[2])
      trade.mine = {}
      wow.slash("/bfprobe loot 4 place use")
      assert.matches("TRADE_PLACE ; typed command; use;.-use C_Container.UseContainerItem%(0, 1%): ran", logged())
      assert.equals("[Sword]", trade.mine[1])
    end)

    it("places nothing on TRADE_SHOW until armed; armed, it places once and switches itself off", function()
      wow.slash("/bfprobe loot 4 set 0 1")
      openTrade()
      assert.is_nil(trade.mine[1])
      wow.fire("TRADE_CLOSED")
      wow.slash("/bfprobe loot 4 auto")
      assert.is_nil(trade.mine[1])
      openTrade()
      assert.equals("[Sword]", trade.mine[1])
      assert.matches("TRADE_PLACE ; TRADE_SHOW; pickup;", logged())
      assert.matches("TRADE_AUTO ; TRADE_SHOW; armed placing runs once, now switched off", logged())
      wow.fire("TRADE_CLOSED")
      trade.mine = {}
      openTrade()
      assert.is_nil(trade.mine[1])
    end)

    it("can be switched off before the window opens", function()
      wow.slash("/bfprobe loot 4 set 0 1")
      wow.slash("/bfprobe loot 4 auto")
      wow.slash("/bfprobe loot 4 off")
      openTrade()
      assert.is_nil(trade.mine[1])
    end)

    it("logs no trade open, no owed item and no free slot as such", function()
      wow.slash("/bfprobe loot 4 place")
      assert.matches("TRADE_PLACE ; typed command; pickup; no trade open", logged())
      openTrade()
      wow.slash("/bfprobe loot 4 place")
      assert.matches("no owed item set", logged())
      wow.slash("/bfprobe loot 4 set 0 1")
      for i = 1, 6 do trade.mine[i] = "[Full]" end
      wow.slash("/bfprobe loot 4 place")
      assert.matches("no free trade slot", logged())
      wow.slash("/bfprobe loot 4 state")
      assert.matches("TRADE_STATE ;.-owed bag 0 slot 1; armed no", logged())
    end)

    it("logs a missing call as missing, an error with its text, and a blocked call", function()
      wow.slash("/bfprobe loot 4 set 0 1")
      openTrade()
      _G.ClickTradeButton = nil
      wow.slash("/bfprobe loot 4 place")
      assert.matches("ClickTradeButton is missing on this client", logged())
      _G.C_Container.PickupContainerItem = function() error("cannot pick up") end
      wow.slash("/bfprobe loot 4 place")
      assert.matches("raised an error: .-cannot pick up", logged())
      _G.C_Container.PickupContainerItem = function() wow.fire("ADDON_ACTION_BLOCKED", "BFProbe", "PickupContainerItem") end
      wow.slash("/bfprobe loot 4 place")
      assert.matches("pick up .-: blocked %(ADDON_ACTION_BLOCKED%)", logged())
    end)

    it("clears the cursor when the click didn't take the item", function()
      wow.slash("/bfprobe loot 4 set 0 1")
      openTrade()
      _G.ClickTradeButton = function() end
      wow.slash("/bfprobe loot 4 place")
      assert.matches("cursor still held; clear ClearCursor%(%): ran", logged())
    end)

    it("logs a missing trade call in the offer as missing", function()
      _G.GetTradePlayerItemLink = nil
      openTrade()
      assert.matches("1=GetTradePlayerItemLink is missing", logged())
    end)
  end)

  describe("5 who can receive", function()
    it("logs the partner, the offer, the last error and the game's trade strings", function()
      _G.ERR_TRADE_NOT_ON_TAPLIST = "That player was not there."
      openTrade()
      wow.fire("UI_ERROR_MESSAGE", 9, "That player was not there.")
      wow.slash("/bfprobe loot 5 at the kill: no")
      assert.matches("TRADE_WHO ;.-UnitName Guild.-last error: 9 That player was not there.;", logged())
      assert.matches("ERR_TRADE_NOT_ON_TAPLIST = That player was not there.; note: at the kill: no", logged())
      assert.matches("TRADE_WHO_STRINGS ; ERR_TRADE_NOT_ON_TAPLIST = That player was not there.", logged())
    end)

    it("says so with no trade and no strings", function()
      wow.slash("/bfprobe loot 5")
      assert.matches("TRADE_WHO ;.-no trade open;.-last error: none;.-= MISSING; note: none", logged())
      assert.matches("no ERR_TRADE strings on this client", logged())
    end)
  end)

  describe("6 hidden messages", function()
    local function group()
      wow.state.group = { "Mas Looter", "Guild Mate" }
      wow.state.groupIsRaid = true
    end

    it("sends to the group and to a named player, logging each result", function()
      group()
      wow.slash("/bfprobe loot 6 group")
      wow.slash("/bfprobe loot 6 whisper Guild Mate")
      assert.equals(2, #wow.addonMessages)
      assert.equals("WHISPER", wow.addonMessages[2].channel)
      assert.equals("Guild Mate", wow.addonMessages[2].target)
      assert.matches("MSG_SEND ;.-RAID 'fight 1 .-': Success", logged())
      assert.matches("WHISPER to Guild Mate 'fight 2 .-': Success", logged())
    end)

    it("sends to the group and whispers a name given alone", function()
      group()
      wow.slash("/bfprobe loot 6 Guild Mate")
      assert.equals(2, #wow.addonMessages)
      assert.equals("WHISPER", wow.addonMessages[2].channel)
      assert.equals("Guild Mate", wow.addonMessages[2].target)
    end)

    it("sends only to the group with 'group', and whispers the trade partner when none is named", function()
      group()
      wow.slash("/bfprobe loot 6 group")
      assert.equals(1, #wow.addonMessages)
      assert.not_matches("WHISPER", logged())
      openTrade()
      wow.slash("/bfprobe loot 6 whisper")
      assert.equals("Guild Mate", wow.addonMessages[2].target)
    end)

    it("logs no group and no name as such", function()
      wow.slash("/bfprobe loot 6")
      assert.matches("group: not sent, no group / whisper: not sent, no name", logged())
      assert.same({}, wow.addonMessages)
    end)

    it("logs the result code the game gives, an error and a missing call", function()
      group()
      _G.Enum.SendAddonMessageResult.AddonMessageThrottle = 3
      _G.C_ChatInfo.SendAddonMessage = function() return 3 end
      wow.slash("/bfprobe loot 6 group")
      assert.matches("RAID .-: AddonMessageThrottle", logged())
      _G.C_ChatInfo.SendAddonMessage = function() error("blocked in fight") end
      wow.slash("/bfprobe loot 6 group")
      assert.matches("raised an error: .-blocked in fight", logged())
      _G.C_ChatInfo.SendAddonMessage = nil
      wow.slash("/bfprobe loot 6 group")
      assert.matches("C_ChatInfo.SendAddonMessage is missing", logged())
    end)

    it("sends a burst of 20 out of combat and counts the results", function()
      group()
      local n = 0
      _G.Enum.SendAddonMessageResult.AddonMessageThrottle = 3
      _G.C_ChatInfo.SendAddonMessage = function()
        n = n + 1
        return n > 15 and 3 or 0
      end
      wow.slash("/bfprobe loot 6 burst")
      assert.equals(20, n)
      assert.matches("MSG_BURST ;.-20 to RAID: Success x15, AddonMessageThrottle x5", logged())
    end)

    it("refuses the burst in combat, in a chat lockdown and with no group", function()
      group()
      _G.InCombatLockdown = function() return true end
      wow.slash("/bfprobe loot 6 burst")
      assert.matches("MSG_BURST ;.-not sent: in combat or chat lockdown", logged())
      _G.InCombatLockdown = function() return false end
      wow.state.chatLockdown = true
      wow.slash("/bfprobe loot 6 burst")
      wow.state.chatLockdown = false
      wow.state.group, wow.state.groupIsRaid = { "Mas Looter" }, false
      wow.slash("/bfprobe loot 6 burst")
      assert.matches("not sent: no group", logged())
      assert.same({}, wow.addonMessages)
    end)

    it("reads a hidden message from the other player, with the sender", function()
      wow.fire("CHAT_MSG_ADDON", "BFProbe", "fight 3 12:00:00", "RAID", "Guild Mate")
      assert.matches("CHAT_MSG_ADDON ; from Guild Mate in RAID: fight 3", logged())
    end)
  end)

  describe("guild messages", function()
    it("sends one hidden message on GUILD and logs the result and the group state", function()
      wow.state.inGuild = true
      wow.slash("/bfprobe guild")
      assert.equals(1, #wow.addonMessages)
      assert.equals("GUILD", wow.addonMessages[1].channel)
      assert.equals("BFProbe", wow.addonMessages[1].prefix)
      assert.matches("GUILD_SEND ; GUILD 'guild .-'; call ok true; result Success; in group false, in raid false",
        logged())
      assert.matches("sent a hidden message to your guild", lines())
    end)

    it("logs an error from the call", function()
      wow.state.inGuild = true
      _G.C_ChatInfo.SendAddonMessage = function() error("nope") end
      wow.slash("/bfprobe guild")
      assert.matches("GUILD_SEND ;.-call ok false;.-nope", logged())
    end)

    it("sends nothing when not in a guild", function()
      wow.state.inGuild = false
      wow.slash("/bfprobe guild")
      assert.same({}, wow.addonMessages)
      assert.matches("GUILD_SEND ; not sent: not in a guild", logged())
    end)

    it("logs a received GUILD message with its sender, and the player's own echo", function()
      wow.fire("CHAT_MSG_ADDON", "BFProbe", "guild 12:00:00", "GUILD", "Ana Smith")
      assert.matches("CHAT_MSG_ADDON ; from Ana Smith in GUILD: guild 12:00:00", logged())
    end)

    it("lists the command in the help", function()
      wow.slash("/bfprobe")
      assert.matches("/bfprobe guild", lines())
    end)
  end)

  describe("7 the Roll button", function()
    local function rollButton()
      local original, made = _G.CreateFrame, {}
      _G.CreateFrame = function(...)
        local f = original(...)
        made[#made + 1] = f
        return f
      end
      wow.slash("/bfprobe loot 7")
      _G.CreateFrame = original
      for _, f in ipairs(made) do
        if f.text == "Roll 1-100" then return f end
      end
    end

    it("rolls 1 to 100 on the click and logs the call", function()
      local rolled
      _G.RandomRoll = function(low, high) rolled = { low, high } end
      local button = rollButton()
      wow.click(function() button.scripts.OnClick(button) end)
      assert.same({ 1, 100 }, rolled)
      assert.matches("ROLL ; click; t=0.00; combat false; RandomRoll%(1, 100%): ran", logged())
    end)

    it("rolls from a typed command, and logs blocked, an error and a missing call", function()
      wow.slash("/bfprobe loot 7 now")
      assert.matches("RandomRoll is missing on this client", logged())
      _G.RandomRoll = function() error("no roll") end
      wow.slash("/bfprobe loot 7 now")
      assert.matches("raised an error: .-no roll", logged())
      _G.RandomRoll = function() wow.fire("ADDON_ACTION_BLOCKED", "BFProbe", "RandomRoll") end
      wow.slash("/bfprobe loot 7 now")
      assert.matches("RandomRoll%(1, 100%): blocked", logged())
    end)

    it("reads the roll line that arrives, and one that arrives hidden", function()
      wow.fire("CHAT_MSG_SYSTEM", "Guild Mate rolls 42 (1-100)")
      assert.matches("CHAT_MSG_SYSTEM roll ; Guild Mate rolls 42 %(1%-100%)", logged())
      wow.fire("CHAT_MSG_SYSTEM", wow.secret)
      assert.matches("CHAT_MSG_SYSTEM ; <secret>", logged())
    end)
  end)

  it("8 points to v6's invite tests, and the list names every test", function()
    wow.slash("/bfprobe loot 8")
    assert.matches("INVITES ; question 8 is v6's invite tests, unchanged", logged())
    wow.printed = {}
    wow.slash("/bfprobe loot")
    for n = 1, 8 do assert.matches("/bfprobe loot " .. n, lines()) end
  end)

  it("logs a trade call that errors, with its text, never raised", function()
    _G.GetTradePlayerItemLink = function() error("trade broke") end
    openTrade()
    assert.matches("mine %[1=error .-trade broke", logged())
  end)
end)

describe("BF Probe v8 /bfprobe quiet", function()
  local filtersAdded, channelJoined, probeNs

  local function logged() return table.concat(BFProbeDB.log, "\n") end
  local function lines() return table.concat(wow.printed, "\n") end

  local function loadProbe()
    local ns = {}
    probeNs = ns
    for _, file in ipairs({ "BFProbe", "Look", "Panels", "Loot", "Trade", "Quiet" }) do
      local chunk = assert(loadfile("spec/probe/BFProbe/" .. file .. ".lua"))
      chunk("BFProbe", ns)
    end
    wow.fire("ADDON_LOADED", "BFProbe")
    wow.printed = {}
  end

  -- Types the command, and returns the button it put on screen (so a test can click it).
  local function buttonFor(command, label)
    local original, made = _G.CreateFrame, {}
    _G.CreateFrame = function(...)
      local f = original(...)
      made[#made + 1] = f
      return f
    end
    wow.slash(command)
    _G.CreateFrame = original
    for _, f in ipairs(made) do
      if f.text == label then return f end
    end
    -- The window's button is made once and relabelled.
    local button = probeNs.Quiet.Button()
    assert.equals(label, button.text)
    return button
  end

  local function click(button)
    wow.click(function() button.scripts.OnClick(button) end)
  end

  -- The game's chat filters and channel calls, as simple stand-ins.
  local function chatCalls()
    filtersAdded = {}
    channelJoined = nil
    _G.ChatFrameUtil = {
      AddMessageEventFilter = function(event, fn) filtersAdded[event] = fn end,
      RemoveMessageEventFilter = function(event) filtersAdded[event] = nil end,
    }
    _G.JoinTemporaryChannel = function(name) channelJoined = name end
    _G.GetChannelName = function(name) return name == channelJoined and 5 or 0 end
    _G.LeaveChannelByName = function() channelJoined = nil end
    _G.NUM_CHAT_WINDOWS = 2
    _G.ChatFrame1, _G.ChatFrame2 = {}, {}
    _G.ChatFrame_RemoveChannel = function() end
    _G.ChatEdit_GetLastTellTarget = function() return "Someone" end
  end

  before_each(function()
    wow.start()
    wow.state.player = "Konvett Strand"
    wow.knownTemplates.UIPanelButtonTemplate = true
    local methods = getmetatable(UIParent).__index
    methods.SetFrameStrata = methods.SetFrameStrata or function() end
    _G.IsInInstance = function() return false, "none" end
    _G.GetInstanceInfo = function() return "Eastern Kingdoms" end
    _G.InCombatLockdown = function() return false end
    _G.GetBuildInfo = function() return "1.60.1", "70374", "", 16001 end
    _G.tinsert = table.insert
    chatCalls()
    loadProbe()
  end)

  after_each(function()
    for _, name in ipairs({ "IsInInstance", "GetInstanceInfo", "InCombatLockdown", "GetBuildInfo", "tinsert",
      "BFProbeDB", "ChatFrameUtil", "JoinTemporaryChannel", "GetChannelName", "LeaveChannelByName",
      "NUM_CHAT_WINDOWS", "ChatFrame1", "ChatFrame2", "ChatFrame_RemoveChannel", "ChatEdit_GetLastTellTarget" }) do
      _G[name] = nil
    end
  end)

  it("lists the tests, and the main help names them", function()
    wow.slash("/bfprobe quiet")
    for n = 1, 6 do assert.matches("quiet " .. n, lines()) end
    wow.printed = {}
    wow.slash("/bfprobe")
    assert.matches("/bfprobe quiet", lines())
  end)

  describe("1 a printed line", function()
    it("prints two lines with one marker, switches the chat log on and logs it", function()
      wow.slash("/bfprobe quiet 1")
      local marked = {}
      for _, line in ipairs(wow.printed) do
        if line:find("BFQ1%-") then marked[#marked + 1] = line end
      end
      assert.equals(2, #marked)
      assert.is_true(wow.state.chatLog)
      assert.matches("LoggingChat%(true%) ran, returned true; now on: true", logged())
      assert.matches("QUIET_PRINT ;.-print ran", logged())
      assert.matches("DEFAULT_CHAT_FRAME:AddMessage ran", logged())
    end)

    it("says a missing AddMessage and LoggingChat are missing, and never raises", function()
      _G.DEFAULT_CHAT_FRAME = nil
      _G.LoggingChat = nil
      wow.slash("/bfprobe quiet 1")
      assert.matches("DEFAULT_CHAT_FRAME:AddMessage is missing", logged())
      assert.matches("LoggingChat%(true%) is missing", logged())
    end)

    it("does not repeat the marker in its own chat lines", function()
      wow.slash("/bfprobe quiet 1")
      local count = 0
      for _, line in ipairs(wow.printed) do
        if line:find("BFQ1%-") then count = count + 1 end
      end
      assert.equals(2, count)
    end)
  end)

  describe("2 a whisper to yourself", function()
    it("sends the full name and the first name from a click, filters both, and logs what arrived", function()
      local button = buttonFor("/bfprobe quiet 2", "Whisper myself (2)")
      assert.are.same({}, wow.sent)
      click(button)
      assert.equals(2, #wow.sent)
      assert.equals("WHISPER", wow.sent[1].channel)
      assert.equals("Konvett Strand", wow.sent[1].target)
      assert.equals("Konvett", wow.sent[2].target)
      assert.matches("BFQ2%-", wow.sent[1].text)
      assert.is_function(filtersAdded.CHAT_MSG_WHISPER)
      assert.is_function(filtersAdded.CHAT_MSG_WHISPER_INFORM)
      assert.matches("whisper to full name; .-C_ChatInfo.SendChatMessage%(WHISPER, Konvett Strand%) ran.-blocked.-: no", logged())
      wow.fire("CHAT_MSG_WHISPER_INFORM", wow.sent[1].text, "Konvett Strand", nil, "")
      wow.fire("CHAT_MSG_WHISPER", wow.sent[1].text, "Konvett Strand-Realm")
      assert.matches("CHAT_MSG_WHISPER_INFORM; t=0.00; sender Konvett Strand;", logged())
      assert.matches("CHAT_MSG_WHISPER; t=0.00; sender Konvett Strand%-Realm;", logged())
      assert.is_true(filtersAdded.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", wow.sent[1].text, "Konvett Strand"))
      assert.is_false(filtersAdded.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "hello", "Other"))
      wow.advance(4)
      assert.matches("4 s later: /r answers %(after%): Someone; lines hidden by the filter so far: 1", logged())
      wow.advance(20)
      assert.is_nil(filtersAdded.CHAT_MSG_WHISPER)
    end)

    it("logs a blocked send from the typed-command timer path, and a hidden line, without raising", function()
      wow.slash("/bfprobe quiet 2 now")
      assert.equals(2, #wow.sent)
      wow.fire("CHAT_MSG_WHISPER", wow.secret, wow.secret)
      assert.matches("CHAT_MSG_WHISPER; t=0.00; <secret> text", logged())
    end)

    it("logs a blocked whisper (chat lockdown) as blocked", function()
      wow.state.chatLockdown = true
      wow.slash("/bfprobe quiet 2 now")
      assert.are.same({}, wow.sent)
      assert.matches("whisper to full name;.-blocked by ADDON_ACTION_BLOCKED: yes", logged())
    end)

    it("logs a missing filter call and a send that errors", function()
      _G.ChatFrameUtil = nil
      _G.C_ChatInfo.SendChatMessage = function() error("send broke") end
      wow.slash("/bfprobe quiet 2 now")
      assert.matches("add filter for CHAT_MSG_WHISPER: ChatFrameUtil.AddMessageEventFilter is missing", logged())
      assert.matches("raised: .-send broke", logged())
    end)

    it("nofilter adds no filter", function()
      wow.slash("/bfprobe quiet 2 nofilter")
      assert.is_nil(filtersAdded.CHAT_MSG_WHISPER)
      assert.matches("filter off", logged())
    end)
  end)

  it("logs a missing timer call instead of raising, and carries on", function()
    _G.C_Timer = nil
    wow.slash("/bfprobe quiet 2 now")
    assert.equals(2, #wow.sent)
    assert.matches("QUIET_TIMER ;.-C_Timer.After is missing; the step after 4 s did not run", logged())
    _G.C_Timer = { After = function() error("timer broke") end }
    wow.slash("/bfprobe quiet 6 now")
    assert.matches("C_Timer.After raised: .-timer broke", logged())
  end)

  describe("3 a private channel", function()
    it("joins with a password, leaves the windows, hides notices, sends from a click and a timer, and leaves", function()
      local button = buttonFor("/bfprobe quiet 3", "Send channel lines (3)")
      assert.matches("^bfprobeq", channelJoined)
      assert.matches("JoinTemporaryChannel%(bfprobeq%d+, password%) ran", logged())
      assert.matches("removed bfprobeq%d+ from 2 of 2 chat window", logged())
      assert.is_function(filtersAdded.CHAT_MSG_CHANNEL_NOTICE)
      local notice = filtersAdded.CHAT_MSG_CHANNEL_NOTICE
      assert.is_true(notice(nil, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "5. " .. channelJoined))
      wow.advance(2)
      assert.matches("GetChannelName%(bfprobeq%d+%) gives 5", logged())
      click(button)
      assert.equals(1, #wow.sent)
      assert.equals("CHANNEL", wow.sent[1].channel)
      assert.equals(5, wow.sent[1].target)
      wow.advance(3)
      assert.equals(1, #wow.sent)
      assert.matches("timer, 3 s after click.-blocked by ADDON_ACTION_BLOCKED: yes", logged())
      wow.fire("CHAT_MSG_CHANNEL", wow.sent[1].text, "Konvett Strand", nil, "5. " .. channelJoined)
      assert.matches("CHAT_MSG_CHANNEL; t=5.00; sender Konvett Strand; channel 5%.", logged())
      wow.slash("/bfprobe quiet leave")
      assert.is_nil(channelJoined)
      assert.matches("LeaveChannelByName%(bfprobeq%d+%) ran; still in it: false", logged())
      -- The leave notice can arrive after the call returns: still hidden, then released after 5 seconds.
      local name = "bfprobeq" .. logged():match("LeaveChannelByName%(bfprobeq(%d+)%)")
      assert.is_function(filtersAdded.CHAT_MSG_CHANNEL_NOTICE)
      assert.is_true(filtersAdded.CHAT_MSG_CHANNEL_NOTICE(nil, "CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "5. " .. name))
      wow.fire("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "5. " .. name)
      assert.matches("CHAT_MSG_CHANNEL_NOTICE; t=5.00; notice YOU_LEFT", logged())
      wow.advance(5)
      assert.matches("5 s after leaving " .. name .. ": its notice filters are released", logged())
      assert.is_nil(filtersAdded.CHAT_MSG_CHANNEL_NOTICE)
      assert.is_nil(filtersAdded.CHAT_MSG_CHANNEL_NOTICE_USER)
    end)

    it("logs a missing join call and says nothing was joined", function()
      _G.JoinTemporaryChannel = nil
      wow.slash("/bfprobe quiet 3")
      assert.matches("JoinTemporaryChannel%(bfprobeq%d+, password%) is missing", logged())
      assert.matches("couldn't be joined", lines())
      wow.slash("/bfprobe quiet leave")
      assert.matches("no probe channel is joined", lines())
    end)
  end)

  describe("4 a hidden add-on message to yourself", function()
    it("sends to each name form with a marker, logs the result and what arrives", function()
      wow.slash("/bfprobe quiet 4")
      assert.equals(2, #wow.addonMessages)
      assert.equals("WHISPER", wow.addonMessages[1].channel)
      assert.equals("Konvett Strand", wow.addonMessages[1].target)
      assert.matches("BFQ4%-", wow.addonMessages[1].text)
      assert.matches("full name; SendAddonMessage%(WHISPER, Konvett Strand%) ran, result Success", logged())
      wow.fire("CHAT_MSG_ADDON", "BFProbe", wow.addonMessages[1].text, "WHISPER", "Konvett Strand")
      assert.matches("CHAT_MSG_ADDON; t=0.00; prefix BFProbe; channel WHISPER; sender Konvett Strand;", logged())
    end)

    it("logs a missing call and an error", function()
      _G.C_ChatInfo.SendAddonMessage = nil
      wow.slash("/bfprobe quiet 4")
      assert.matches("SendAddonMessage%(WHISPER, Konvett Strand%) is missing", logged())
      _G.C_ChatInfo.SendAddonMessage = function() error("nope") end
      wow.slash("/bfprobe quiet 4")
      assert.matches("raised: .-nope", logged())
    end)
  end)

  describe("5 two chat sends from one click", function()
    it("sends the visible line, the whisper code and the channel code, and leaves the channel", function()
      wow.slash("/bfprobe quiet 3")
      wow.advance(2)
      local button = buttonFor("/bfprobe quiet 5", "Visible line + code (5)")
      click(button)
      assert.equals(3, #wow.sent)
      assert.equals("SAY", wow.sent[1].channel)
      assert.equals("WHISPER", wow.sent[2].channel)
      assert.equals("CHANNEL", wow.sent[3].channel)
      assert.matches("QUIET_TWO ;.-visible SAY line: sent; whisper code: sent; channel code: sent", logged())
      wow.advance(4)
      assert.is_nil(channelJoined)
      assert.matches("end of question 5", logged())
      assert.is_function(filtersAdded.CHAT_MSG_CHANNEL_NOTICE)
      wow.advance(5)
      assert.is_nil(filtersAdded.CHAT_MSG_CHANNEL_NOTICE)
    end)

    it("says a channel that isn't joined was not tried, and a blocked code is blocked", function()
      wow.state.chatLockdown = true
      wow.slash("/bfprobe quiet 5 now")
      assert.matches("visible SAY line: blocked; whisper code: blocked; channel code: not tried", logged())
    end)
  end)

  describe("6 ReloadUI", function()
    it("saves the note before the call, and the next load logs how it was asked for", function()
      local button = buttonFor("/bfprobe quiet 6", "Reload the game (6)")
      local noteDuring
      local real = _G.ReloadUI
      _G.ReloadUI = function() noteDuring = BFProbeDB.quietReload and BFProbeDB.quietReload.how; real() end
      click(button)
      assert.equals("click", noteDuring)
      assert.equals(1, wow.reloads)
      local saved = BFProbeDB
      -- The game reloads: a new session holding the saved data.
      wow.start({ saved = { BFProbeDB = saved } })
      loadProbe()
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      assert.matches("asked by click; isLogin false, isReload true; so the reload happened", logged())
      assert.is_nil(BFProbeDB.quietReload)
    end)

    it("logs when the game did not reload, and clears the note", function()
      wow.slash("/bfprobe quiet 6 now")
      wow.advance(3)
      assert.matches("still running 3 s after ReloadUI: no reload", logged())
      assert.is_nil(BFProbeDB.quietReload)
    end)

    it("from a timer, the stand-in blocks ReloadUI, and a missing call is logged", function()
      wow.slash("/bfprobe quiet 6 timer")
      wow.advance(3)
      assert.are.same({ "ReloadUI" }, wow.blocked)
      assert.equals(0, wow.reloads)
      assert.matches("timer; saved the note, now calling ReloadUI", logged())
      _G.ReloadUI = nil
      wow.slash("/bfprobe quiet 6 now")
      assert.matches("ReloadUI is missing", logged())
    end)

    it("logs an error from ReloadUI, never raised", function()
      _G.ReloadUI = function() error("reload broke") end
      wow.slash("/bfprobe quiet 6 now")
      assert.matches("ReloadUI raised: .-reload broke", logged())
    end)
  end)
end)
