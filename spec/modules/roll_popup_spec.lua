-- RollPopup (#232): the members' Roll / Pass pop-up, design C's roll-popup, rolled, open-roll, several
-- and popup-closed states (design/214-members-council, revision 1).
local wow = require("spec.support.wow")

local RAE, ANA, BO, ZOE, CY = "Rae Quill", "Ana Vale", "Bo Marsh", "Zoé Brûlé", "Cy Orchard"
local GROUP = { RAE, ANA, BO, ZOE, CY }
local B1 = "B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"
local B2 = "B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16801;OPEN;"
local L1 = "L;s7k2m4;1;1792001130;SR;1;Bo Marsh,Zoé Brûlé"
local L2 = "L;s7k2m4;2;1792001131;OPEN;1;"

describe("RollPopup", function()
  local ns, Popup, rolled

  local function receive(body, sender)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, "RAID", sender or RAE)
  end

  local function tick(seconds)
    for _ = 1, seconds do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
  end

  -- The words of a block's live buttons.
  local function buttons(i)
    local words = {}
    for _, b in ipairs(Popup.blocks[i].live) do words[#words + 1] = b.label:GetText() end
    return words
  end

  local function click(i, words)
    for _, b in ipairs(Popup.blocks[i].live) do
      if b.label:GetText() == words then return b.scripts.OnClick(b) end
    end
    error("no button " .. words)
  end

  before_each(function()
    ns = wow.start()
    Popup = ns.RollPopup
    wow.state.player = ZOE
    wow.state.group, wow.state.groupIsRaid = GROUP, true
    wow.state.lootMethod = { "master", 1, 1 }
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    tick(1)
    -- The stand-in has no RandomRoll (the probe's tests need it missing): this spec's own.
    rolled = {}
    _G.RandomRoll = function(low, high) rolled[#rolled + 1] = { low, high } end
  end)

  after_each(function() _G.RandomRoll = nil end)

  it("shows nothing and builds nothing while nothing waits", function()
    receive(B1)
    assert.is_nil(Popup.frame)
    assert.is_false(Popup.IsShown())
  end)

  describe("a roll-off the player is in (roll-popup)", function()
    before_each(function()
      receive(B1)
      receive(L1)
    end)

    it("shows the eyebrow, the item, its pill, the sentence, the hint and Pass and Roll", function()
      assert.is_true(Popup.IsShown())
      local f = Popup.frame
      assert.equal(300, f:GetWidth())
      assert.equal("ROLL-OFF", f.eyebrow.text)
      assert.is_false(f.count:IsShown())
      local b = Popup.blocks[1]
      assert.equal("Item 16800", b.name.text)
      assert.same({ "sr", "Your SR" }, { b.mark.tone, b.mark.text.text })
      assert.truthy(b.text.text:find("soft reserved it%. Roll for it!"))
      assert.is_true(b.hint:IsShown())
      assert.equal("Or type /roll.", b.hint.text)
      assert.same({ "Pass", "Roll" }, buttons(1))
      assert.equal("primary", b.live[2].kind)
      assert.is_falsy(Popup.blocks[1].live[1].small)
    end)

    it("is placed under the minimap at its right edge until moved", function()
      local p = Popup.frame.points[1]
      assert.same({ "TOPRIGHT", Minimap, "BOTTOMRIGHT" }, { p.point, p.relativeTo, p.relativePoint })
    end)

    it("calls the game's roll once from Roll, then shows what it rolled until the award", function()
      click(1, "Roll")
      assert.same({ { 1, 100 } }, rolled)
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 87 (1-100)")
      assert.is_true(Popup.IsShown())
      local b = Popup.blocks[1]
      assert.same({ "neutral", "Rolled" }, { b.mark.tone, b.mark.text.text })
      assert.truthy(b.text.text:find("You rolled |c%x%x%x%x%x%x%x%x87|r, the highest so far%."))
      assert.same({}, buttons(1))
      assert.is_false(b.hint:IsShown())
      -- The award takes the roll request away; an award to the player is the You won pop-up instead.
      receive("R;s7k2m4;1;1792001190;A;SR;87;Zoé Brûlé;aw-6k1m4v8z")
      assert.equal("YOU WON", Popup.frame.eyebrow.text)
      assert.is_nil(ns.Requests.Find(Popup.Shown()[1]).call)
    end)

    it("shows a hand-typed /roll as a roll too", function()
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 31 (1-100)")
      assert.same({}, rolled)
      assert.truthy(Popup.blocks[1].text.text:find("You rolled"))
    end)

    it("sends Pass once and closes", function()
      wow.addonMessages = {}
      click(1, "Pass")
      assert.is_false(Popup.IsShown())
      tick(3)
      local count = 0
      for _, m in ipairs(wow.addonMessages) do
        if m.text:sub(1, 2) == "X;" then count = count + 1 end
      end
      assert.equal(1, count)
    end)

    it("is hidden by the close mark; the request still waits and the minimap's tooltip says so", function()
      Popup.frame.close.scripts.OnClick(Popup.frame.close)
      assert.is_false(Popup.IsShown())
      assert.equal(1, #ns.Requests.Waiting())
      assert.is_true(ns.Minimap.button.badge:IsShown())
      assert.equal("1", ns.Minimap.button.badge.text:GetText())
      assert.equal("1 waiting for your answer.", ns.Minimap.TooltipLines()[6])
    end)

    it("keeps counting a closed request in the minimap's tooltip while a newer one shows", function()
      Popup.frame.close.scripts.OnClick(Popup.frame.close)
      receive(B2)
      receive(L2)
      assert.is_true(Popup.IsShown())
      assert.equal(1, Popup.Unseen())
      assert.equal("1", ns.Minimap.button.badge.text:GetText())
      assert.equal("1 waiting for your answer.", ns.Minimap.TooltipLines()[6])
    end)

    it("keeps a long item name inside the pop-up, clear of its pill", function()
      _G.C_Item = { GetItemInfo = function() return string.rep("W", 60), nil, 4 end }
      Popup.Refresh()
      _G.C_Item = nil
      local b = Popup.blocks[1]
      assert.equal(string.rep("W", 60), b.name.text)
      assert.is_true(b.name:GetWidth() + b.mark:GetWidth() + 18 + 12 <= 270)
      assert.is_true(b.name:GetWidth() > 100)
    end)

    it("leaves no count on the minimap while the pop-up shows it", function()
      assert.is_false(ns.Minimap.button.badge:IsShown())
      for _, line in ipairs(ns.Minimap.TooltipLines()) do
        assert.is_nil(line:find("waiting for your answer", 1, true))
      end
    end)

    it("shows a request that comes after the close mark was pressed", function()
      Popup.frame.close.scripts.OnClick(Popup.frame.close)
      receive(B2)
      receive(L2)
      assert.is_true(Popup.IsShown())
      assert.same({ ns.Requests.List()[2].key }, Popup.Shown())
      assert.equal("OPEN ROLL", Popup.frame.eyebrow.text)
    end)

    it("is hidden by Esc as by the close mark", function()
      assert.equal("BureaucracyForeverRollPopup", _G.UISpecialFrames[#_G.UISpecialFrames])
      Popup.frame:Hide()
      assert.is_false(Popup.IsShown())
      assert.equal(1, #ns.Requests.Waiting())
      receive("L;s7k2m4;1;1792001140;SR;2;Bo Marsh,Zoé Brûlé") -- a re-roll is a new request: it shows
      assert.is_true(Popup.IsShown())
    end)

    it("shows the item's name once the game has it", function()
      assert.equal("Item 16800", Popup.blocks[1].name.text)
      _G.C_Item = { GetItemInfo = function() return "Doomforged Gauntlets", nil, 4 end }
      wow.fire("GET_ITEM_INFO_RECEIVED", 16800, true)
      _G.C_Item = nil
      assert.equal("Doomforged Gauntlets", Popup.blocks[1].name.text)
    end)

    it("keeps its place when dragged, through /reload", function()
      Popup.frame.scripts.OnDragStart(Popup.frame)
      Popup.frame.center = { 1200, 300 }
      Popup.frame.scripts.OnDragStop(Popup.frame)
      assert.same({ x = 240, y = -240 }, _G.BureaucracyForeverDB.popups.rolls)
    end)

    it("draws nothing once the loot master changes", function()
      wow.state.lootMethod = { "master", 2, 2 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.is_false(Popup.IsShown())
    end)
  end)

  describe("an open roll (open-roll)", function()
    it("shows Open roll, the sentence for anyone, and Pass and Roll", function()
      receive(B2)
      receive(L2)
      assert.equal("OPEN ROLL", Popup.frame.eyebrow.text)
      local b = Popup.blocks[1]
      assert.is_nil(b.mark)
      assert.equal("Nobody reserved it. Anyone can roll.", b.text.text)
      assert.same({ "Pass", "Roll OS", "Roll MS" }, buttons(1))
      assert.equal("Or type /roll (main spec) or /roll 99 (off spec).", b.hint.text)
      click(1, "Roll MS")
      assert.same({ { 1, 100 } }, rolled)
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 44 (1-100)")
      assert.truthy(b.text.text:find("You rolled .-44|r for main spec%. Good luck!"))
    end)

    it("rolls 1 to 99 from Roll OS", function()
      receive(B2)
      receive(L2)
      click(1, "Roll OS")
      assert.same({ { 1, 99 } }, rolled)
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 44 (1-99)")
      assert.truthy(Popup.blocks[1].text.text:find("for off spec%. Good luck!"))
    end)
  end)

  describe("several at once (several)", function()
    before_each(function()
      receive(B1)
      receive(B2)
      receive(L1)
      receive(L2)
    end)

    it("stacks them under For you, N waiting, each with its buttons and one /roll line", function()
      assert.equal("FOR YOU", Popup.frame.eyebrow.text)
      assert.is_true(Popup.frame.count:IsShown())
      assert.equal("2 waiting", Popup.frame.count.text)
      assert.same({ "Pass", "Roll" }, buttons(1))
      assert.same({ "Pass", "Roll OS", "Roll MS" }, buttons(2))
      assert.is_true(Popup.blocks[1].live[1].small)
      assert.is_true(Popup.frame.hint:IsShown())
      -- Each kind's own hint, once.
      assert.equal("Or type /roll for the roll-off. Or type /roll (main spec) or /roll 99 (off spec).",
        Popup.frame.hint.text)
      assert.is_false(Popup.blocks[1].hint:IsShown())
    end)

    it("folds an answered one to its item and pill, and says All answered at the end", function()
      click(1, "Pass")
      assert.equal("1 waiting", Popup.frame.count.text)
      local b = Popup.blocks[1]
      assert.same({ "neutral", "Passed" }, { b.mark.tone, b.mark.text.text })
      assert.is_false(b.text:IsShown())
      assert.same({}, buttons(1))
      assert.same({ "Pass", "Roll OS", "Roll MS" }, buttons(2))
      click(2, "Roll MS")
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 44 (1-100)")
      assert.equal("All answered", Popup.frame.count.text)
      assert.is_false(Popup.frame.hint:IsShown())
      assert.is_true(Popup.IsShown())
    end)

    it("goes back to the single form when only one is left", function()
      receive("R;s7k2m4;2;1792001190;A;OPEN_ROLL;50;Bo Marsh;aw-6k1m4v8z")
      assert.equal("ROLL-OFF", Popup.frame.eyebrow.text)
      assert.is_false(Popup.frame.count:IsShown())
    end)

    it("counts every one waiting on the minimap after the close mark", function()
      Popup.frame.close.scripts.OnClick(Popup.frame.close)
      assert.is_false(Popup.IsShown())
      assert.equal("2 waiting for your answer.", ns.Minimap.TooltipLines()[6])
    end)
  end)

  describe("an award to the player (won)", function()
    local function award(method, roll, winner, copy)
      receive("R;s7k2m4;" .. (copy or 1) .. ";" .. (1792001200 + (copy or 1)) .. ";A;" .. method .. ";"
        .. (roll or "") .. ";" .. (winner or ZOE) .. ";k" .. (copy or 1))
    end

    before_each(function()
      wow.state.time = 1792001100 + 600 -- ten minutes after the pick-up
      receive(B1)
    end)

    it("shows Won, the congratulation, the time left from the pick-up and the trade hint", function()
      award("SR", 87)
      assert.is_true(Popup.IsShown())
      local b = Popup.blocks[1]
      assert.equal("YOU WON", Popup.frame.eyebrow.text)
      assert.same({ "ok", "Won" }, { b.mark.tone, b.mark.text.text })
      assert.equal("Congratulations! |cff", b.text.text:sub(1, 21))
      assert.truthy(b.text.text:find("Rae Quill|r will trade it to you.", 1, true))
      assert.equal("Time left to trade", b.timeLabel.text)
      assert.is_false(b.lineIcon:IsShown())
      assert.equal("1 h 50 min", b.timeValue.text)
      assert.equal("Counted from when Rae picked it up. Stay near Rae and accept the trade.", b.hint.text)
      assert.same({ "OK" }, buttons(1))
      assert.equal("primary", b.live[1].kind)
    end)

    for _, method in ipairs({ "HR", "SR", "MAIN_SPEC", "OFF_SPEC", "OPEN_ROLL", "LOOT_COUNCIL" }) do
      it("pops up for a " .. method .. " award", function()
        award(method, (method == "OPEN_ROLL" or method == "SR") and 40 or nil)
        assert.is_true(Popup.IsShown())
        assert.equal("YOU WON", Popup.frame.eyebrow.text)
      end)
    end

    it("says nothing for a disenchant or bank, an award to someone else, or an undo", function()
      award("DISENCHANT_BANK", nil, "")
      award("SR", 50, BO, 2)
      assert.is_false(Popup.IsShown())
      receive("R;s7k2m4;1;1792001300;N;;;;")
      assert.is_false(Popup.IsShown())
    end)

    it("counts down from the pick-up and shows no time line when it is missing or over", function()
      award("HR")
      tick(60)
      assert.equal("1 h 49 min", Popup.blocks[1].timeValue.text)
      wow.state.time = 1792001100 + 7200 + 1
      ns.Requests.Changed()
      assert.is_false(Popup.IsShown())
    end)

    it("writes the minutes as two digits past the hour, and under an hour as minutes alone", function()
      local words = ns.Requests.TimeWords
      assert.equal("1 h 01 min", words(3660))
      assert.equal("2 h 00 min", words(7200))
      assert.equal("59 min", words(3599))
      assert.equal("under 1 min", words(59))
    end)

    it("has no time line without the session's at", function()
      -- A copy whose session has no start time: the codec needs one, so take it away from the store.
      award("HR")
      for _, session in ipairs(ns.SessionStore.List()) do session.at = nil end
      ns.Requests.Changed()
      local b = Popup.blocks[1]
      assert.is_false(b.timeLabel:IsShown())
      assert.is_false(b.timeValue:IsShown())
      assert.equal("Stay near Rae and accept the trade.", b.hint.text)
    end)

    it("closes with OK for good, even after /reload", function()
      award("HR")
      local key = Popup.Shown()[1]
      click(1, "OK")
      assert.is_false(Popup.IsShown())
      assert.is_true(ns.db.wonSeen[key])
      assert.same({}, ns.Requests.List())
      ns.Requests.Changed()
      assert.is_false(Popup.IsShown())
    end)

    it("does not count as waiting for an answer", function()
      award("HR")
      assert.same({}, ns.Requests.Waiting())
      assert.equal(0, Popup.Unseen())
    end)

    it("stacks with a roll-off, counting only the roll-off as waiting", function()
      award("HR")
      receive(B2)
      receive(L2)
      assert.equal("FOR YOU", Popup.frame.eyebrow.text)
      assert.equal("1 waiting", Popup.frame.count.text)
    end)

    it("is held in a boss fight and shown when it ends", function()
      wow.bossFight(true)
      award("HR")
      assert.is_false(Popup.IsShown())
      wow.bossFight(false)
      assert.is_true(Popup.IsShown())
      assert.equal("YOU WON", Popup.frame.eyebrow.text)
    end)

    it("shows nothing for a result from anyone but the game-named loot master", function()
      receive("B;s9k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;16800;SR;Zoé Brûlé", ANA)
      receive("R;s9k2m4;1;1792001200;A;SR;87;Zoé Brûlé;k1", ANA)
      assert.is_false(Popup.IsShown())
      assert.same({}, ns.Requests.List())
    end)

    it("shows nothing when the player is the loot master", function()
      wow.state.player = RAE
      award("HR", nil, RAE)
      wow.fire("GROUP_ROSTER_UPDATE")
      assert.same({}, ns.Requests.List())
    end)
  end)

  describe("in a boss fight", function()
    it("holds what comes and shows it when the fight ends", function()
      wow.bossFight(true)
      receive(B1)
      receive(L1)
      assert.is_false(Popup.IsShown())
      assert.is_nil(Popup.frame)
      assert.equal(1, #ns.Requests.Waiting())
      assert.equal("1 waiting for your answer.", ns.Minimap.TooltipLines()[6])
      wow.bossFight(false)
      assert.is_true(Popup.IsShown())
      assert.equal("ROLL-OFF", Popup.frame.eyebrow.text)
    end)

    it("hides a pop-up showing when the fight starts, and shows it again after", function()
      receive(B1)
      receive(L1)
      assert.is_true(Popup.IsShown())
      wow.bossFight(true)
      assert.is_false(Popup.IsShown())
      wow.bossFight(false)
      assert.is_true(Popup.IsShown())
    end)
  end)

  describe("whom it believes", function()
    it("shows nothing for a roll call from anyone but the game-named loot master", function()
      receive("B;s8k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé", ANA)
      receive("L;s8k2m4;1;1792001130;SR;1;Bo Marsh,Zoé Brûlé", ANA)
      receive("L;s8k2m4;1;1792001130;SR;1;Bo Marsh,Zoé Brûlé", CY)
      assert.is_false(Popup.IsShown())
      assert.same({}, ns.Requests.List())
    end)
  end)
  -- The loot council's (#325): design C's council-popup, wanted, awarded-first, council-popup-council,
  -- and the council rows in several and popup-closed.
  describe("the loot council", function()
    local B3 = "B;s7k2m4;3/3;1792001102;SA0001;1792001100;Lucifron;16802;OPEN;"
    local LC1 = "L;s7k2m4;1;1792001140;LC;1;"
    local LC3 = "L;s7k2m4;3;1792001142;LC;1;"

    local function kinds()
      local list = {}
      for i, b in ipairs(Popup.blocks[1].live) do list[i] = b.kind end
      return list
    end

    before_each(function()
      wow.state.class = { "Shaman", "SHAMAN" }
      wow.state.items[16800] = { name = "Nightmare Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1 }
      wow.state.items[16802] = { name = "Mantle of the Dreadlord", equip = "INVTYPE_SHOULDER", class = 4,
        subclass = 1 }
      wow.state.items[16900] = { name = "Stormweave Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1,
        icon = 133762 }
      wow.state.worn = { [15] = "|cff0070dd|Hitem:16900::::::::60:::::::|h[Stormweave Cloak]|h|r" }
      receive(B1)
    end)

    describe("a council item (council-popup)", function()
      before_each(function() receive(LC1) end)

      it("shows Loot council, the item and its slot, the question, You wear, and Pass and Want it", function()
        assert.is_true(Popup.IsShown())
        assert.equal("LOOT COUNCIL", Popup.frame.eyebrow.text)
        local b = Popup.blocks[1]
        assert.equal("Nightmare Cloak", b.name.text)
        assert.equal("Back", b.mark.text.text)
        assert.equal("The loot council is deciding on this item. Would you like it?", b.text.text)
        assert.is_true(b.lineBox:IsShown())
        assert.equal("You wear", b.timeLabel.text)
        assert.truthy(b.timeValue.text:find("Stormweave Cloak", 1, true))
        assert.is_true(b.lineIcon:IsShown())
        assert.equal(133762, b.lineIcon.texture)
        assert.is_false(b.hint:IsShown())
        assert.same({ "Pass", "Want it" }, buttons(1))
        assert.same({ "secondary", "primary" }, kinds())
      end)

      it("after Want it shows Sent and its line with Pass instead, until the award (wanted)", function()
        click(1, "Want it")
        assert.is_true(Popup.IsShown())
        local b = Popup.blocks[1]
        assert.same({ "ok", "Sent" }, { b.mark.tone, b.mark.text.text })
        assert.equal("The council has been told you'd like it.", b.text.text)
        assert.is_false(b.lineBox:IsShown())
        assert.same({ "Pass instead" }, buttons(1))
        assert.same({ "quiet" }, kinds())
        click(1, "Pass instead")
        assert.is_false(Popup.IsShown())
      end)

      it("closes on Pass", function()
        click(1, "Pass")
        assert.is_false(Popup.IsShown())
        assert.equal(0, Popup.Unseen())
      end)

      it("is gone once awarded to someone who had the player's answer", function()
        click(1, "Want it")
        receive("R;s7k2m4;1;1792001190;A;LOOT_COUNCIL;;Bo Marsh;aw-6k1m4v8z")
        assert.is_false(Popup.IsShown())
      end)
    end)

    it("tells a player who hadn't answered who the council gave it to (awarded-first)", function()
      receive(LC1)
      Popup.frame.close.scripts.OnClick(Popup.frame.close)
      receive("R;s7k2m4;1;1792001190;A;LOOT_COUNCIL;;Bo Marsh;aw-6k1m4v8z")
      assert.is_true(Popup.IsShown())
      assert.equal("LOOT COUNCIL", Popup.frame.eyebrow.text)
      local b = Popup.blocks[1]
      assert.same({ "neutral", "Awarded" }, { b.mark.tone, b.mark.text.text })
      assert.truthy(b.text.text:find("^The council gave it to .-Bo Marsh|r%.$"))
      assert.same({ "OK" }, buttons(1))
      assert.equal(0, Popup.Unseen())
      click(1, "OK")
      assert.is_false(Popup.IsShown())
      ns.Requests.Changed()
      assert.is_false(Popup.IsShown())
    end)

    it("gives a council member Vote, opening Loot and closing the pop-up (council-popup-council)", function()
      receive("U;1792001000;Rae Quill=1792001000,Zoé Brûlé=1792001000")
      receive(LC1)
      assert.same({ "Vote", "Pass", "Want it" }, buttons(1))
      assert.same({ "quiet", "secondary", "primary" }, kinds())
      click(1, "Vote")
      assert.is_false(Popup.IsShown())
      assert.is_true(ns.Window.frame:IsShown())
      assert.equal("loot", ns.Window.Section())
      -- Still waiting: the minimap counts it.
      assert.equal(1, Popup.Unseen())
    end)

    it("shows nothing to a player whose class can't use it (council-cant-use)", function()
      wow.state.items[16800] = { name = "Dreadforged Pauldrons", equip = "INVTYPE_SHOULDER", class = 4,
        subclass = 4 }
      receive(LC1)
      assert.is_false(Popup.IsShown())
      assert.equal(0, Popup.Unseen())
    end)

    it("shows nothing for a council item from anyone but the game-named loot master", function()
      receive("B;s8k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;16800;OPEN;", ANA)
      receive("L;s8k2m4;1;1792001140;LC;1;", ANA)
      assert.is_false(Popup.IsShown())
    end)

    describe("with a roll-off, after a boss fight (several)", function()
      before_each(function()
        wow.state.items[16801] = { name = "Felbark Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1 }
        wow.bossFight(true)
        receive(B2)
        receive(B3)
        receive(L1)
        receive("L;s7k2m4;2;1792001141;LC;1;")
        receive(LC3)
      end)

      it("holds them in the fight, then stacks the roll-off and the council items", function()
        assert.is_false(Popup.IsShown())
        wow.bossFight(false)
        assert.is_true(Popup.IsShown())
        assert.equal("FOR YOU", Popup.frame.eyebrow.text)
        assert.equal("3 waiting", Popup.frame.count.text)
        assert.same({ "Pass", "Roll" }, buttons(1))
        assert.same({ "Pass", "Want it" }, buttons(2))
        assert.same({ "Pass", "Want it" }, buttons(3))
        assert.is_true(Popup.blocks[2].live[1].small)
        assert.is_true(Popup.blocks[2].lineBox:IsShown())
        assert.is_true(Popup.blocks[2].lineIcon:IsShown())
        assert.equal("Or type /roll for the roll-off.", Popup.frame.hint.text)
      end)

      it("folds each answered one, and the close mark leaves the rest counted in the tooltip", function()
        wow.bossFight(false)
        click(2, "Want it")
        local b = Popup.blocks[2]
        assert.same({ "ok", "Sent" }, { b.mark.tone, b.mark.text.text })
        assert.same({}, buttons(2))
        assert.is_false(b.lineBox:IsShown())
        assert.equal("2 waiting", Popup.frame.count.text)
        Popup.frame.close.scripts.OnClick(Popup.frame.close)
        assert.is_false(Popup.IsShown())
        assert.equal("2 waiting for your answer.", ns.Minimap.TooltipLines()[6])
      end)
    end)
  end)
end)
