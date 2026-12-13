-- MembersLoot (#323): the members' Loot section, design C's drops, passed, crowded, empty, boss-fight,
-- no-lm, lm-no-addon, lm-not-officer, catching-up and caught-up states (design/214-members-council,
-- revision 1), read from the loot session the game-named loot master sent.
local wow = require("spec.support.wow")

local RAE, ANA, BO, ZOE, CY = "Rae Quill", "Ana Vale", "Bo Marsh", "Zoé Brûlé", "Cy Orchard"
local GROUP = { RAE, ANA, BO, ZOE, CY }
local AT = 1792001100

local function strip(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- A listing: copy of copies, item, answer and the holders' names.
local function B(sid, copy, copies, item, answer, names, at)
  return ("B;%s;%d/%d;%d;SA0001;%d;Lucifron;%d;%s;%s"):format(sid, copy, copies, at or AT, at or AT, item,
    answer, names or "")
end
local function L(sid, copy, rev, mode, round, names)
  return ("L;%s;%d;%d;%s;%d;%s"):format(sid, copy, rev, mode, round or 1, names or "")
end
local function R(sid, copy, rev, method, roll, winner)
  return ("R;%s;%d;%d;A;%s;%s;%s;k%d"):format(sid, copy, rev, method, roll or "", winner or "", rev)
end

describe("MembersLoot", function()
  local ns, rolled

  local function receive(body, sender, channel)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, channel or "RAID", sender or RAE)
  end

  local function tick(seconds)
    for _ = 1, seconds do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
  end

  local function open()
    if not ns.Window.frame or not ns.Window.frame:IsShown() then ns.Window.Toggle() end
    wow.advance(1)
    return ns.Window.sections.loot
  end

  local function view()
    open()
    return ns.MembersLoot.View()
  end

  local function texts(rows)
    local list = {}
    for i, row in ipairs(rows) do list[i] = strip(row.text) end
    return list
  end

  local function pillWords(row)
    local words = {}
    for i, pill in ipairs(row.pills) do words[i] = pill.word end
    return words
  end

  -- The drawn piece for the row at i, and the words of its live buttons.
  local function buttons(piece)
    local words = {}
    for _, b in ipairs(piece.live) do words[#words + 1] = b.label:GetText() end
    return words
  end

  local function click(piece, words)
    for _, b in ipairs(piece.live) do
      if b.label:GetText() == words then return b.scripts.OnClick(b) end
    end
    error("no button " .. words)
  end

  before_each(function()
    ns = wow.start()
    wow.state.player = ZOE
    wow.state.group, wow.state.groupIsRaid = GROUP, true
    wow.state.lootMethod = { "master", 1, 1 }
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    tick(1)
    rolled = {}
    _G.RandomRoll = function(low, high) rolled[#rolled + 1] = { low, high } end
  end)

  after_each(function() _G.RandomRoll = nil end)

  describe("the states without a list", function()
    it("no loot master: says so", function()
      wow.state.lootMethod = { "group", 0, 0 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      local section = open()
      assert.equal("no-lm", ns.MembersLoot.View().state)
      local d = ns.MembersLoot.drawn
      assert.is_true(d.empty:IsShown())
      assert.equal("No loot master yet", d.empty.title:GetText())
      assert.equal("Loot shows here once the raid has a loot master.", d.empty.sentence:GetText())
      assert.is_false(d.card:IsShown())
      assert.is_true(section.memberBody:IsShown())
    end)

    it("the loot master has said nothing yet: catching up", function()
      open()
      assert.equal("catching", ns.MembersLoot.View().state)
      local d = ns.MembersLoot.drawn
      assert.equal("Catching up on tonight's loot", d.empty.title:GetText())
      assert.equal("One moment.", d.empty.sentence:GetText())
    end)

    it("a loot master never heard from, once the wait is over: running loot without the add-on", function()
      open()
      tick(16)
      assert.equal("no-addon", ns.MembersLoot.View().state)
      local d = ns.MembersLoot.drawn
      assert.is_true(d.master:IsShown())
      assert.equal(RAE .. " is running loot without the add-on tonight. Watch raid chat and /roll when you're"
        .. " called.", strip(d.master.text:GetText()))
      assert.equal("Nothing to show", d.empty.title:GetText())
      assert.equal("Loot shows here when the loot master uses the add-on with tonight's reserves.",
        d.empty.sentence:GetText())
    end)

    it("a loot master with the add-on that sent nothing: running loot without tonight's reserves", function()
      open()
      receive("P;0;0.0.1")
      tick(16)
      assert.equal("not-officer", ns.MembersLoot.View().state)
      local d = ns.MembersLoot.drawn
      assert.equal(RAE .. " is running loot without tonight's reserves. Watch raid chat and /roll when you're"
        .. " called.", strip(d.master.text:GetText()))
      assert.equal("Nothing to show", d.empty.title:GetText())
    end)

    it("a loot master whose catch-up answer lists nothing: no loot yet tonight", function()
      open()
      receive("E;" .. (AT + 5) .. ";;")
      assert.equal("empty", ns.MembersLoot.View().state)
      local d = ns.MembersLoot.drawn
      assert.is_false(d.master:IsShown())
      assert.equal("No loot yet tonight", d.empty.title:GetText())
      assert.equal("Each boss's loot shows here once it's down.", d.empty.sentence:GetText())
    end)

    it("the loot master themself sees Loot's list, not this", function()
      wow.state.player = RAE
      assert.is_false(ns.MembersLoot.Active())
    end)
  end)

  describe("the list", function()
    before_each(function()
      -- Two bosses: the first's copies are done, the second's wait.
      receive(B("s1aaaa", 1, 1, 16800, "HR", "Ana Vale", AT))
      receive(R("s1aaaa", 1, AT + 2, "HR", nil, ANA))
      receive(B("s1aaaa", 1, 1, 16801, "OPEN", "", AT)) -- ignored: a repeat of the copy (older rev)
      receive(B("s2bbbb", 1, 2, 16802, "SR", "Bo Marsh,Zoé Brûlé", AT + 100))
      receive(B("s2bbbb", 2, 2, 16802, "SR", "Bo Marsh,Zoé Brûlé", AT + 100))
      receive(B("s3cccc", 1, 1, 16803, "OPEN", "", AT + 200))
      receive(B("s4dddd", 1, 1, 16804, "SR", "Cy Orchard", AT + 300))
      receive(B("s5eeee", 1, 1, 16805, "HR", "Zoé Brûlé", AT + 400))
    end)

    it("lists every copy tonight, oldest first, with its reserves in design C's words", function()
      local v = view()
      assert.equal("list", v.state)
      assert.same({
        "Awarded to " .. ANA .. " (hard reserve).",
        "Soft reserve roll-off between you and " .. BO .. ".",
        "Soft reserve roll-off between you and " .. BO .. ".",
        "Nobody reserved it: open roll.",
        "Soft reserved by " .. CY .. ".",
        "Your hard reserve.",
      }, texts(v.rows))
      assert.same({ 16800, 16802, 16802, 16803, 16804, 16805 },
        { v.rows[1].item, v.rows[2].item, v.rows[3].item, v.rows[4].item, v.rows[5].item, v.rows[6].item })
    end)

    it("marks the player's own reserves and a copy's place, and dims a done row", function()
      local v = view()
      assert.same({}, pillWords(v.rows[1]))
      assert.same({ "Your SR" }, pillWords(v.rows[2]))
      assert.equal("Copy 1 of 2", v.rows[2].tag)
      assert.equal("Copy 2 of 2", v.rows[3].tag)
      assert.same({}, pillWords(v.rows[4]))
      assert.same({ "Your HR" }, pillWords(v.rows[6]))
      assert.is_true(v.rows[1].done)
      assert.is_nil(v.rows[2].done)
      local d = ns.MembersLoot.drawn
      assert.same({ ns.Kit.Color("fg-3") }, d.pieces[1].text.textColor)
      assert.same({ ns.Kit.Color("fg-2") }, d.pieces[2].text.textColor)
      assert.is_true(d.list:IsShown())
      assert.is_false(d.empty:IsShown())
    end)

    it("draws each row with its pills and tag after the name, and no award actions", function()
      view()
      local d = ns.MembersLoot.drawn
      local piece = d.pieces[2]
      assert.is_true(piece.frame:IsShown())
      assert.equal(2, #piece.marks)
      assert.same({}, piece.live)
      assert.is_true(piece.marks[1].tone == "sr" and piece.marks[1]:IsShown())
    end)

    it("each result sentence: the method, the roll, disenchant/bank, and the player's win", function()
      receive(R("s2bbbb", 1, AT + 120, "SR", 87, ZOE))
      receive(R("s2bbbb", 2, AT + 121, "OPEN_ROLL", 61, ANA))
      receive(R("s3cccc", 1, AT + 220, "DISENCHANT_BANK"))
      receive(R("s4dddd", 1, AT + 320, "LOOT_COUNCIL", nil, BO))
      local v = view()
      assert.same({
        "Awarded to " .. ANA .. " (hard reserve).",
        "You won it (soft reserve, roll 87). " .. RAE .. " will trade it to you.",
        "Awarded to " .. ANA .. " (open roll, roll 61).",
        "Disenchant/bank.",
        "Awarded to " .. BO .. " (loot council).",
        "Your hard reserve.",
      }, texts(v.rows))
      assert.same({ "Your SR", "Won" }, pillWords(v.rows[2]))
      assert.is_true(v.rows[2].won)
      assert.equal("Copy 1 of 2", v.rows[2].tag)
    end)

    it("an undone award is waiting again", function()
      receive("R;s1aaaa;1;" .. (AT + 9) .. ";N;;;;")
      local v = view()
      assert.equal("Hard reserved by " .. ANA .. ".", strip(v.rows[1].text))
      assert.is_nil(v.rows[1].done)
    end)

    it("shows nothing from anyone but the game-named loot master", function()
      receive(B("s9zzzz", 1, 1, 16999, "OPEN", "", AT + 50), ANA)
      receive(L("s9zzzz", 1, AT + 60, "OPEN"), ANA)
      receive(R("s2bbbb", 1, AT + 120, "SR", 87, BO), ANA)
      receive(B("s9zzzz", 1, 1, 16999, "OPEN", "", AT + 50), RAE, "WHISPER")
      local v = view()
      assert.equal(6, #v.rows)
      for _, row in ipairs(v.rows) do assert.not_equal(16999, row.item) end
      -- The result from someone else changed nothing.
      assert.equal("Soft reserve roll-off between you and " .. BO .. ".", strip(v.rows[2].text))
    end)

    it("drops the earlier loot master's loot when another is named", function()
      wow.state.lootMethod = { "master", 2, 2 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      local v = view()
      assert.equal(ANA, v.master)
      assert.same({}, v.rows)
      assert.equal("catching", v.state)
    end)
  end)

  describe("the For you card", function()
    local function call()
      receive(B("s1aaaa", 1, 1, 16800, "SR", "Bo Marsh,Zoé Brûlé"))
      receive(L("s1aaaa", 1, AT + 30, "SR", 1, "Bo Marsh,Zoé Brûlé"))
    end

    it("says nothing waits, and lists the player's reserves that have dropped", function()
      receive(B("s1aaaa", 1, 1, 16800, "SR", "Bo Marsh,Zoé Brûlé"))
      local v = view()
      assert.equal("Nothing waiting for your answer", v.card.heading)
      assert.same({}, v.card.entries)
      assert.equal("Your reserves tonight: Item 16800 (SR).", v.card.reserves)
      local d = ns.MembersLoot.drawn
      assert.is_true(d.card:IsShown())
      assert.equal("Nothing waiting for your answer", d.card.heading:GetText())
    end)

    it("has no reserves line when none of the drops is the player's", function()
      receive(B("s1aaaa", 1, 1, 16800, "HR", "Bo Marsh"))
      assert.is_nil(view().card.reserves)
    end)

    it("shows a roll-off waiting, on the card and on its row, each with Pass and Roll", function()
      call()
      local v = view()
      assert.equal("1 waiting for your answer", v.card.heading)
      assert.equal(1, #v.card.entries)
      assert.equal("Soft reserve roll-off between you and " .. BO .. ". Roll now!", strip(v.rows[1].text))
      assert.same({ "Your SR", "Rolling" }, pillWords(v.rows[1]))
      local d = ns.MembersLoot.drawn
      assert.same({ "Pass", "Roll" }, buttons(d.pieces[1]))
      assert.same({ "Pass", "Roll" }, buttons(d.cardPieces[1]))
    end)

    it("Roll from the row rolls once, and the card and the row then show the roll", function()
      call()
      view()
      local d = ns.MembersLoot.drawn
      click(d.pieces[1], "Roll")
      assert.same({ { 1, 100 } }, rolled)
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 87 (1-100)")
      local v = ns.MembersLoot.View()
      assert.truthy(strip(v.rows[1].text):find("^You rolled 87, the highest so far%."))
      assert.equal("Nothing waiting for your answer", v.card.heading)
      assert.same({}, buttons(d.pieces[1]))
      assert.same({}, v.card.entries)
    end)

    it("Roll from the card rolls once too", function()
      call()
      view()
      local d = ns.MembersLoot.drawn
      click(d.cardPieces[1], "Roll")
      assert.same({ { 1, 100 } }, rolled)
      click(d.cardPieces[1], "Roll")
      assert.same({ { 1, 100 } }, rolled)
    end)

    it("Pass from the row or the card passes once, and the row says so", function()
      call()
      receive(B("s2bbbb", 1, 1, 16801, "OPEN", "", AT + 40))
      receive(L("s2bbbb", 1, AT + 50, "OPEN"))
      view()
      local d = ns.MembersLoot.drawn
      assert.equal(2, #ns.MembersLoot.View().card.entries)
      click(d.cardPieces[1], "Pass")
      local v = ns.MembersLoot.View()
      assert.equal("You passed. Soft reserve roll-off for " .. BO .. ".", strip(v.rows[1].text))
      assert.same({ "Your SR", "Rolling" }, pillWords(v.rows[1]))
      assert.equal("1 waiting for your answer", v.card.heading)
      assert.same({}, buttons(d.pieces[1]))
      -- Passing again finds no button to press.
      assert.same({ nil, "no button" }, { ns.Requests.Press(ns.Requests.List()[1].key, "pass") })
      assert.equal("Open roll: anyone can roll.", strip(v.rows[2].text))
      click(d.pieces[2], "Pass")
      assert.equal("You passed.", strip(ns.MembersLoot.View().rows[2].text))
    end)

    it("an open roll's row", function()
      receive(B("s2bbbb", 1, 1, 16801, "OPEN", "", AT + 40))
      receive(L("s2bbbb", 1, AT + 50, "OPEN"))
      local v = view()
      assert.same({ "Rolling" }, pillWords(v.rows[1]))
      assert.same({ "Pass", "Roll" }, buttons(ns.MembersLoot.drawn.pieces[1]))
    end)

    it("a roll-off the player isn't in: who is rolling, no buttons, not on the card", function()
      receive(B("s1aaaa", 1, 1, 16800, "SR", "Bo Marsh,Cy Orchard"))
      receive(L("s1aaaa", 1, AT + 30, "SR", 1, "Bo Marsh,Cy Orchard"))
      local v = view()
      assert.equal("Soft reserve roll-off between " .. BO .. " and " .. CY .. ", rolling now.",
        strip(v.rows[1].text))
      assert.same({}, buttons(ns.MembersLoot.drawn.pieces[1]))
      assert.equal("Nothing waiting for your answer", v.card.heading)
    end)

    it("a tie is called again, and a long list of names is cut to two and a count", function()
      local names = "Ana Vale,Bo Marsh,Zoé Brûlé,Cy Orchard,Rae Quill"
      receive(B("s1aaaa", 1, 1, 16800, "HR", names))
      receive(L("s1aaaa", 1, AT + 30, "HR", 2, names))
      local v = view()
      assert.equal("Hard reserve roll-off between you, " .. ANA .. " and 3 more. Roll again!",
        strip(v.rows[1].text))
    end)

    -- The loot council's rows (#325): design C's council rows in popup-closed, wanted and
    -- council-cant-use.
    describe("a copy with the loot council", function()
      before_each(function()
        wow.state.class = { "Shaman", "SHAMAN" }
        wow.state.items[16800] = { name = "Nightmare Cloak", equip = "INVTYPE_CLOAK", class = 4,
          subclass = 1 }
        receive(B("s1aaaa", 1, 1, 16800, "SR", "Bo Marsh"))
        receive(L("s1aaaa", 1, AT + 30, "LC"))
      end)

      it("asks Want it or Pass in the row and the card", function()
        local v = view()
        assert.same({ "Loot council" }, pillWords(v.rows[1]))
        assert.equal("The loot council is deciding on this item. Would you like it?", v.rows[1].text)
        local d = ns.MembersLoot.drawn
        assert.same({ "Pass", "Want it" }, buttons(d.pieces[1]))
        assert.equal("1 waiting for your answer", v.card.heading)
        assert.same({ "Pass", "Want it" }, buttons(d.cardPieces[1]))
      end)

      it("Want it from the row says so, with Pass instead; Pass instead passes", function()
        open()
        click(ns.MembersLoot.drawn.pieces[1], "Want it")
        local v = view()
        assert.equal("The council has been told you'd like it.", v.rows[1].text)
        local piece = ns.MembersLoot.drawn.pieces[1]
        assert.same({ "Pass instead" }, buttons(piece))
        assert.equal("quiet", piece.live[1].kind)
        assert.equal("Nothing waiting for your answer", v.card.heading)
        click(piece, "Pass instead")
        v = view()
        assert.equal("You passed. The loot council is deciding.", v.rows[1].text)
        assert.same({}, buttons(ns.MembersLoot.drawn.pieces[1]))
      end)

      it("shows no buttons in a boss fight", function()
        wow.bossFight(true)
        local v = view()
        assert.equal("The loot council is deciding on this item. Would you like it?", v.rows[1].text)
        assert.same({}, buttons(ns.MembersLoot.drawn.pieces[1]))
        wow.bossFight(false)
        view()
        assert.same({ "Pass", "Want it" }, buttons(ns.MembersLoot.drawn.pieces[1]))
      end)

      it("says why a player whose class can't use it isn't asked, with the type's tag", function()
        wow.state.items[16800] = { name = "Dreadforged Pauldrons", equip = "INVTYPE_SHOULDER", class = 4,
          subclass = 4 }
        local v = view()
        assert.same({ "Loot council", "Plate" }, { v.rows[1].pills[1].word, v.rows[1].pills[2].tag })
        assert.equal("The loot council is deciding. Not for shamans (plate).", v.rows[1].text)
        local piece = ns.MembersLoot.drawn.pieces[1]
        assert.same({}, buttons(piece))
        assert.equal("Plate", piece.marks[2].text:GetText())
        assert.equal("Nothing waiting for your answer", v.card.heading)
      end)

      it("reads as awarded once the council gives it", function()
        receive(R("s1aaaa", 1, AT + 60, "LOOT_COUNCIL", nil, BO))
        local v = view()
        assert.equal("Awarded to " .. BO .. " (loot council).", strip(v.rows[1].text))
        assert.same({}, buttons(ns.MembersLoot.drawn.pieces[1]))
      end)
    end)

    it("Vote opens Loot with the council item's row in view", function()
      wow.state.items[16812] = { name = "Nightmare Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1 }
      for copy = 1, 14 do receive(B("s1aaaa", copy, 15, 16800 + copy, "OPEN", "")) end
      receive(B("s1aaaa", 15, 15, 16812, "OPEN", ""))
      receive("U;1792001000;Rae Quill=1792001000,Zoé Brûlé=1792001000")
      receive(L("s1aaaa", 15, AT + 30, "LC"))
      local d = ns.MembersLoot.drawn
      assert.is_nil(d)
      local request
      for _, r in ipairs(ns.Requests.List()) do
        if r.kind == "council" then request = r end
      end
      assert.is_true(ns.Requests.Press(request.key, "vote"))
      wow.advance(1)
      d = ns.MembersLoot.drawn
      assert.is_true(ns.Window.frame:IsShown())
      local scroll = d.list.scroll:GetVerticalScroll()
      assert.is_true(scroll > 0)
      -- The row's top is in view.
      local top = d.pieces[15].frame.points[1].y
      assert.is_true(-top >= scroll and -top < scroll + d.list.scroll:GetHeight())
      -- The row has no Vote of its own (the voting table is #326's).
      assert.same({ "Pass", "Want it" }, buttons(d.pieces[15]))
    end)

    it("shows a win coming, with the time left to trade", function()
      receive(B("s1aaaa", 1, 1, 16800, "SR", "Bo Marsh,Zoé Brûlé", AT))
      receive(R("s1aaaa", 1, AT + 30, "SR", 87, ZOE))
      wow.state.time = AT
      local v = view()
      assert.equal(1, #v.card.entries)
      local entry = v.card.entries[1]
      assert.equal(RAE .. " will trade it to you.", strip(entry.text))
      assert.same({ "Won" }, pillWords(entry))
      assert.equal("2 h 00 min", v.rows[1].time.value)
      assert.equal("Nothing waiting for your answer", v.card.heading)
      assert.is_nil(v.card.reserves)
      local d = ns.MembersLoot.drawn
      assert.is_true(d.cardPieces[1].time:IsShown())
      assert.equal("to trade", d.cardPieces[1].toTrade:GetText())
    end)

    it("counts the time down and turns it amber, then red, and shows none once it has run out", function()
      receive(B("s1aaaa", 1, 1, 16800, "SR", "Zoé Brûlé", AT))
      receive(R("s1aaaa", 1, AT + 30, "SR", nil, ZOE))
      wow.state.time = AT + 7200 - 25 * 60
      local row = view().rows[1]
      assert.same({ "25 min", "warn" }, { row.time.value, row.time.tone })
      wow.state.time = AT + 7200 - 5 * 60
      row = ns.MembersLoot.View().rows[1]
      assert.same({ "5 min", "stop" }, { row.time.value, row.time.tone })
      wow.state.time = AT + 7200 + 1
      row = ns.MembersLoot.View().rows[1]
      assert.is_nil(row.time)
      assert.same({}, ns.MembersLoot.View().card.entries)
      assert.truthy(strip(row.text):find("will trade it to you"))
    end)
  end)

  describe("a boss fight", function()
    before_each(function()
      receive(B("s1aaaa", 1, 1, 16800, "SR", "Bo Marsh,Zoé Brûlé"))
      receive(L("s1aaaa", 1, AT + 30, "SR", 1, "Bo Marsh,Zoé Brûlé"))
    end)

    it("shows its note and no buttons, which come back when it ends", function()
      view()
      local d = ns.MembersLoot.drawn
      assert.is_false(d.fight:IsShown())
      assert.same({ "Pass", "Roll" }, buttons(d.pieces[1]))
      wow.bossFight(true)
      local v = ns.MembersLoot.View()
      assert.is_true(d.fight:IsShown())
      assert.equal("Boss fight. Loot waits until it's over.", strip(d.fight.text:GetText()))
      assert.is_false(ns.Window.sections.loot.fight:IsShown())
      assert.same({}, buttons(d.pieces[1]))
      assert.equal("Nothing waiting for your answer", v.card.heading)
      assert.is_true(ns.Window.pills.fight:IsShown())
      wow.bossFight(false)
      assert.is_false(d.fight:IsShown())
      assert.same({ "Pass", "Roll" }, buttons(d.pieces[1]))
      assert.equal("1 waiting for your answer", ns.MembersLoot.View().card.heading)
    end)
  end)

  describe("joining late", function()
    it("shows the welcome once the catch-up has answered, and OK puts it away", function()
      open()
      assert.equal("catching", ns.MembersLoot.View().state)
      tick(3)
      receive(B("s1aaaa", 1, 1, 16800, "HR", "Ana Vale", AT))
      receive(R("s1aaaa", 1, AT + 2, "HR", nil, ANA))
      receive(B("s2bbbb", 1, 1, 16801, "OPEN", "", AT + 100))
      receive("E;" .. (AT + 200) .. ";;s1aaaa:" .. ns.SessionStore.Digest(RAE, "s1aaaa") .. ",s2bbbb:"
        .. ns.SessionStore.Digest(RAE, "s2bbbb"))
      local v = ns.MembersLoot.View()
      assert.equal("list", v.state)
      assert.equal(2, v.welcome)
      local d = ns.MembersLoot.drawn
      assert.is_true(d.welcome:IsShown())
      assert.equal("Welcome in. Here's tonight's loot from the first 2 bosses.",
        strip(d.welcome.text:GetText()))
      assert.is_false(d.master:IsShown())
      d.welcome.button.scripts.OnClick(d.welcome.button)
      assert.is_nil(ns.MembersLoot.View().welcome)
      assert.is_false(d.welcome:IsShown())
    end)

    it("says boss for one", function()
      open()
      receive(B("s1aaaa", 1, 1, 16800, "HR", "Ana Vale", AT))
      receive("E;" .. (AT + 200) .. ";;s1aaaa:" .. ns.SessionStore.Digest(RAE, "s1aaaa"))
      assert.equal("Welcome in. Here's tonight's loot from the first boss.",
        strip(ns.MembersLoot.drawn.welcome.text:GetText()))
    end)

    it("doesn't welcome someone who was there: loot that came live, summarised long after", function()
      open()
      tick(60)
      receive(B("s1aaaa", 1, 1, 16800, "HR", "Ana Vale", AT))
      tick(40)
      receive("E;" .. (AT + 200) .. ";;s1aaaa:" .. ns.SessionStore.Digest(RAE, "s1aaaa"))
      local v = ns.MembersLoot.View()
      assert.equal("list", v.state)
      assert.is_nil(v.welcome)
    end)

    it("lists what was kept through a /reload at once, with no catching up", function()
      receive(B("s1aaaa", 1, 1, 16800, "HR", "Ana Vale", AT))
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      local v = view()
      assert.equal("list", v.state)
      assert.is_nil(v.welcome)
    end)
  end)

  describe("many copies", function()
    it("scrolls the card and the rows together inside the add-on's own list", function()
      for i = 1, 14 do
        receive(B(("s%05d"):format(i), 1, 1, 16800 + i, "OPEN", "", AT + i))
      end
      local v = view()
      assert.equal(14, #v.rows)
      local d = ns.MembersLoot.drawn
      assert.is_true(d.card:IsShown())
      assert.is_true(d.list:IsShown())
      -- The card first in the list's content, the rows under it.
      assert.same({ d.list.content, 8, -8 },
        { d.card.points[1].relativeTo, d.card.points[1].x, d.card.points[1].y })
      assert.equal(d.card:GetHeight() + 16 + 14 * 54, d.list.content:GetHeight())
      assert.is_true(d.list.content:GetHeight() > d.list:GetHeight())
      local room = ns.Window.sections.loot.frame:GetHeight()
      assert.is_true(d.list:GetHeight() <= room)
      assert.equal(-(d.card:GetHeight() + 16), d.pieces[1].frame.points[1].y)
    end)

    it("keeps the rows reachable when the card is taller than the window", function()
      for i = 1, 10 do
        local sid = ("s%05d"):format(i)
        receive(B(sid, 1, 1, 16800 + i, "SR", "Zoé Brûlé", AT))
        receive(R(sid, 1, AT + 30 + i, "SR", 50 + i, ZOE))
      end
      wow.state.time = AT
      local v = view()
      assert.equal(10, #v.card.entries)
      local d = ns.MembersLoot.drawn
      local room = ns.Window.sections.loot.frame:GetHeight()
      -- The card is taller than the room, yet the list is no taller than it and holds the card and rows.
      assert.is_true(d.card:GetHeight() > room)
      assert.is_true(d.list:GetHeight() <= room)
      assert.equal(d.card:GetHeight() + 16 + 10 * 54, d.list.content:GetHeight())
    end)

    it("an empty state sits under the notes", function()
      open()
      tick(16)
      local d = ns.MembersLoot.drawn
      local at = d.empty.points[1]
      assert.same({ d.body, -(d.master:GetHeight() + 14) }, { at.relativeTo, at.y })
    end)
  end)

  describe("copy tags", function()
    it("number the copies of one item, not the session's drops", function()
      receive(B("s1aaaa", 1, 4, 16801, "OPEN", ""))
      receive(B("s1aaaa", 2, 4, 16802, "OPEN", ""))
      receive(B("s1aaaa", 3, 4, 16802, "OPEN", ""))
      receive(B("s1aaaa", 4, 4, 16803, "OPEN", ""))
      local v = view()
      assert.same({ false, "Copy 1 of 2", "Copy 2 of 2", false },
        { v.rows[1].tag or false, v.rows[2].tag or false, v.rows[3].tag or false, v.rows[4].tag or false })
    end)

    it("list a reserve once for repeated copies", function()
      receive(B("s1aaaa", 1, 2, 16800, "SR", "Zoé Brûlé"))
      receive(B("s1aaaa", 2, 2, 16800, "SR", "Zoé Brûlé"))
      assert.equal("Your reserves tonight: Item 16800 (SR).", view().card.reserves)
    end)
  end)
end)
