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

    it("a disenchant/bank row names who it went to, and just says so with no one named", function()
      receive(B("s6ffff", 1, 1, 16803, "OPEN", "", AT + 500))
      receive(R("s6ffff", 1, AT + 520, "DISENCHANT_BANK", nil, "Rae Dunn"))
      local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
      local found
      for _, text in ipairs(texts(view().rows)) do
        if plain(text):find("^Disenchant/bank: to Rae Dunn%.$") then found = true end
      end
      assert.is_true(found)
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
      assert.equal("Your reserves that dropped tonight: Item 16800 (SR).", v.card.reserves)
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
      assert.same({ "Pass", "Roll OS", "Roll MS" }, buttons(ns.MembersLoot.drawn.pieces[1]))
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
      assert.equal("Your reserves that dropped tonight: Item 16800 (SR).", view().card.reserves)
    end)
  end)

  -- The council member's view (#326): design C's council-vote, council-voted, council-awarded and
  -- council-removed. The council is Rae (the loot master), Zoé (the player), Ana and Cy; Bo, Ana and
  -- Cy want the cloak, and Rae and Ana have voted for Bo.
  describe("a council member's view", function()
    local SID, CALL, U1 = "s1aaaa", AT + 30, 1792001000
    local CLOAK = 16800

    local function U(rev, names)
      local pairs_ = {}
      for i, name in ipairs(names) do pairs_[i] = name .. "=" .. (name == ZOE and rev or U1) end
      return ("U;%d;%s"):format(rev, table.concat(pairs_, ","))
    end
    local function A(name, rev, class, reserve)
      return ("A;%s;1;%d;%d;%s;W;%s;%s;;"):format(SID, CALL, rev, name, class or "", reserve or "")
    end
    local function T(rev, votes)
      return ("T;%s;1;%d;%d;%d;9;8;3;%s"):format(SID, CALL, rev, U1, votes or "")
    end
    local FIRST = ("U;%d;Rae Quill=%d,Zoé Brûlé=%d,Ana Vale=%d,Cy Orchard=%d"):format(U1, U1, U1, U1, U1)

    local function request()
      wow.state.items[CLOAK] = { name = "Nightmare Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1 }
      receive(B(SID, 1, 1, CLOAK, "HR", "Bo Marsh,Ana Vale"))
      receive(FIRST)
      receive(L(SID, 1, CALL, "LC"))
      receive(A(BO, CALL + 1, "warlock", "HR"))
      receive(A(ANA, CALL + 2, "rogue", "HR"))
      receive(A(CY, CALL + 3, "mage"))
      receive(T(CALL + 4, "Rae Quill=Bo Marsh,Ana Vale=Bo Marsh"))
      wow.state.time = AT + 100
    end

    local function piece() return ns.MembersLoot.drawn.pieces[1] end
    local function lines()
      local list = {}
      for _, line in ipairs(piece().table.lines) do
        if line:IsShown() then list[#list + 1] = line end
      end
      return list
    end
    local function line(name)
      for _, each in ipairs(lines()) do
        if each.person.name == name then return each end
      end
    end
    local function voteFor(name)
      local button = line(name).vote
      assert.is_true(button:IsShown())
      wow.click(function() button.scripts.OnClick(button) end)
      wow.advance(1)
    end
    local function sent(kind)
      local list = {}
      for _, m in ipairs(wow.addonMessages) do
        if m.prefix == "BFSESS1" and m.text:sub(1, 2) == kind .. ";" then list[#list + 1] = m end
      end
      return list
    end
    local function people(council)
      local list = {}
      for i, person in ipairs(council.people) do
        local voters = {}
        for j, voter in ipairs(person.voters) do voters[j] = voter.words end
        list[i] = { person.name, person.worn, person.won, person.reserve or false, person.votes, voters,
          person.mine or false }
      end
      return list
    end
    local function reload()
      local saved, state = BureaucracyForeverDB, wow.state
      ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
      for _, field in ipairs({ "player", "group", "groupIsRaid", "lootMethod", "time", "items" }) do
        wow.state[field] = state[field]
      end
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
      tick(1)
    end

    before_each(request)

    it("shows the voting table under the row, without the loot master's actions", function()
      local v = view()
      local row = v.rows[1]
      assert.same({ "Loot council" }, pillWords(row))
      assert.equal("The loot council is deciding: 3 would like it, 2 of 4 votes in.", row.text)
      local d = ns.MembersLoot.drawn
      assert.is_true(d.council:IsShown())
      assert.equal("You're on tonight's loot council.", d.council.text:GetText())
      assert.is_false(d.removed:IsShown())
      assert.is_true(ns.Window.pills.council:IsShown())
      assert.is_false(ns.Window.pills.member:IsShown())
      -- The row still answers Want it or Pass; Vote is the table's.
      assert.same({ "Pass", "Want it" }, buttons(piece()))
      local part = piece().table
      assert.is_true(piece().inset:IsShown())
      assert.is_false(part.add:IsShown())
      assert.is_false(part.back:IsShown())
      assert.is_false(part.close:IsShown())
      assert.equal("Loot council  sent at " .. date("%H:%M", CALL)
        .. " · 3 want it, 9 passed, 8 haven't answered (3 without the add-on) · votes: 2 of 4",
        strip(part.title:GetText()))
      assert.equal("WANTS IT", part.cols[1]:GetText():upper())
      assert.equal("Waiting on votes from Cy and you. Votes are open to the council."
        .. " Rae makes the final call.",
        part.hint:GetText())
      assert.equal(3, #lines())
      for _, each in ipairs(lines()) do
        assert.is_true(each.vote:IsShown())
        assert.is_false(each.yours:IsShown())
        assert.is_false(each.fill:IsShown())
      end
      assert.equal("2", line(BO).count:GetText())
      -- The row grows to hold the inset under it.
      assert.equal(ns.MembersLoot.drawn.pieces[1].frame:GetHeight(), 54 - 1 + piece().inset:GetHeight() + 10)
      assert.same({ piece().frame, 40, -53 },
        { piece().inset.points[1].relativeTo, piece().inset.points[1].x, piece().inset.points[1].y })
    end)

    it("votes once, marks it and lets it change until the award, also for one who wants it", function()
      view()
      click(piece(), "Want it")
      voteFor(ANA)
      local v = view()
      assert.equal("The loot council is deciding: 3 would like it, 3 of 4 votes in.", v.rows[1].text)
      assert.same({ "Pass instead" }, buttons(piece()))
      assert.is_true(line(ANA).yours:IsShown())
      assert.is_false(line(ANA).vote:IsShown())
      assert.is_true(line(ANA).fill:IsShown())
      assert.equal("Zoé (you)", line(ANA).chips[1].text:GetText())
      assert.equal("Waiting on Cy's vote. Votes are open to the council."
        .. " You can change yours until Rae decides.",
        piece().table.hint:GetText())
      tick(6)
      local votes = sent("V")
      assert.equal(1, #votes)
      assert.equal(RAE, votes[1].target)
      assert.truthy(votes[1].text:find(";Ana Vale$"))
      -- Changed: one vote, now for Bo.
      voteFor(BO)
      view()
      assert.is_false(line(ANA).yours:IsShown())
      assert.is_true(line(BO).yours:IsShown())
      assert.equal("3", line(BO).count:GetText())
      tick(6)
      votes = sent("V")
      assert.equal(2, #votes)
      assert.truthy(votes[2].text:find(";Bo Marsh$"))
    end)

    it("names who the council still waits on", function()
      receive(T(CALL + 10, "Rae Quill=Bo Marsh,Ana Vale=Bo Marsh,Cy Orchard=Ana Vale"))
      view()
      assert.equal("Waiting on your vote. Votes are open to the council. Rae makes the final call.",
        piece().table.hint:GetText())
      voteFor(CY)
      view()
      assert.equal("Everyone on the council has voted. Votes are open to the council."
        .. " You can change yours until Rae decides.", piece().table.hint:GetText())
    end)

    it("hides Vote in a boss fight and shows it again after", function()
      wow.bossFight(true)
      view()
      assert.is_true(piece().inset:IsShown())
      for _, each in ipairs(lines()) do assert.is_false(each.vote:IsShown()) end
      assert.same({}, buttons(piece()))
      wow.bossFight(false)
      view()
      for _, each in ipairs(lines()) do assert.is_true(each.vote:IsShown()) end
    end)

    it("a vote withdrawn here isn't shown again from an older tally", function()
      view()
      voteFor(ANA)
      tick(6)
      receive(T(CALL + 10, "Rae Quill=Bo Marsh,Ana Vale=Bo Marsh,Zoé Brûlé=Ana Vale"))
      assert.is_true(ns.Council.Vote(SID, 1, nil))
      local v = view()
      assert.equal("The loot council is deciding: 3 would like it, 2 of 4 votes in.", v.rows[1].text)
      assert.is_false(line(ANA).person.mine)
      assert.is_true(line(ANA).vote:IsShown())
    end)

    it("a vote dropped when its person stopped wanting it isn't shown again from an older tally", function()
      view()
      voteFor(ANA)
      tick(6)
      receive(T(CALL + 10, "Rae Quill=Bo Marsh,Ana Vale=Bo Marsh,Zoé Brûlé=Ana Vale"))
      receive(("A;%s;1;%d;%d;%s;-;;;;"):format(SID, CALL, CALL + 11, ANA))
      receive(A(ANA, CALL + 12, "rogue", "HR"))
      local v = view()
      assert.equal("The loot council is deciding: 3 would like it, 2 of 4 votes in.", v.rows[1].text)
      assert.is_false(line(ANA).person.mine)
      assert.is_true(line(ANA).vote:IsShown())
      -- Voting for her again is a new vote.
      wow.addonMessages = {}
      voteFor(ANA)
      tick(6)
      assert.equal(1, #sent("V"))
      assert.is_true(line(ANA).yours:IsShown())
    end)

    it("says when the player passed on it", function()
      view()
      click(piece(), "Pass")
      assert.equal("The loot council is deciding: 3 would like it, 2 of 4 votes in. You passed on it.",
        view().rows[1].text)
    end)

    it("greys the table once awarded, with the vote given, until Close", function()
      view()
      voteFor(ANA)
      tick(6)
      receive(R(SID, 1, CALL + 60, "LOOT_COUNCIL", nil, BO))
      local v = view()
      local row = v.rows[1]
      assert.equal("Awarded to " .. BO .. " (loot council).", strip(row.text))
      assert.is_true(row.council.over)
      local part = piece().table
      assert.is_true(piece().inset:IsShown())
      assert.equal("Loot council  Rae awarded it to Bo Marsh at " .. date("%H:%M", CALL + 60)
        .. " · votes: 3 of 4",
        strip(part.title:GetText()))
      assert.equal("WANTED IT", part.cols[1]:GetText():upper())
      assert.equal("Voting is over. You voted for Ana Vale.", part.hint:GetText())
      assert.is_true(part.close:IsShown())
      assert.is_false(part.add:IsShown())
      for _, each in ipairs(lines()) do
        assert.is_false(each.vote:IsShown())
        assert.is_false(each.yours:IsShown())
        assert.equal(each.person.name == BO, each.fill:IsShown())
      end
      assert.same({ ns.Kit.Color("fg-3") }, line(ANA).won.textColor)
      assert.same({ ns.Kit.Color("fg-2") }, line(BO).won.textColor)
      -- No more voting, nothing more to answer, and the council note goes with no request open.
      assert.same({ nil, "no call" }, { ns.Council.Vote(SID, 1, BO) })
      assert.same({}, buttons(piece()))
      -- Close puts it away for the session.
      wow.click(function() part.close.scripts.OnClick(part.close) end)
      wow.advance(1)
      v = view()
      assert.is_nil(v.rows[1].council)
      assert.is_false(piece().inset:IsShown())
      assert.equal("Awarded to " .. BO .. " (loot council).", strip(v.rows[1].text))
    end)

    it("says only that voting is over for a member who hadn't voted", function()
      view()
      receive(R(SID, 1, CALL + 60, "LOOT_COUNCIL", nil, BO))
      view()
      assert.equal("Voting is over.", piece().table.hint:GetText())
    end)

    it("an award while voting ends it; another way of handing it out leaves no table", function()
      view()
      receive(R(SID, 1, CALL + 60, "SR", 55, ANA))
      assert.is_nil(view().rows[1].council)
    end)

    it("shows only the result after a /reload past the award", function()
      view()
      voteFor(ANA)
      tick(6)
      receive(R(SID, 1, CALL + 60, "LOOT_COUNCIL", nil, BO))
      reload()
      local v = view()
      assert.is_nil(v.rows[1].council)
      assert.equal("Awarded to " .. BO .. " (loot council).", strip(v.rows[1].text))
    end)

    it("shows the same votes after a /reload and to a late joiner", function()
      view()
      voteFor(ANA)
      tick(6)
      -- Rae's next tally carries the vote.
      receive(T(CALL + 10, "Rae Quill=Bo Marsh,Ana Vale=Bo Marsh,Zoé Brûlé=Ana Vale"))
      local before = people(view().rows[1].council)
      reload()
      local v = view()
      assert.same(before, people(v.rows[1].council))
      assert.equal("The loot council is deciding: 3 would like it, 3 of 4 votes in.", v.rows[1].text)
      -- A copy that joins late hears the same through the catch-up.
      ns = wow.start()
      wow.state.player = ZOE
      wow.state.group, wow.state.groupIsRaid = GROUP, true
      wow.state.lootMethod = { "master", 1, 1 }
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(1)
      request()
      receive(T(CALL + 10, "Rae Quill=Bo Marsh,Ana Vale=Bo Marsh,Zoé Brûlé=Ana Vale"))
      v = view()
      assert.same(before, people(v.rows[1].council))
      assert.is_nil(v.removed)
    end)

    it("a member taken off mid-vote loses the vote and sees a raider's view, until put back", function()
      view()
      voteFor(ANA)
      tick(6)
      wow.state.time = AT + 200
      receive(U(U1 + 300, { RAE, ANA, CY }))
      local v = view()
      local d = ns.MembersLoot.drawn
      assert.is_true(d.removed:IsShown())
      assert.equal("You're no longer on tonight's loot council. Rae took you off at "
        .. date("%H:%M", AT + 200)
        .. ", so your vote on Nightmare Cloak was removed.", strip(d.removed.text:GetText()))
      assert.is_false(d.council:IsShown())
      assert.is_true(ns.Window.pills.member:IsShown())
      assert.is_false(ns.Window.pills.council:IsShown())
      -- A raider's row: Want it or Pass, no table, and the vote no longer counts.
      assert.is_nil(v.rows[1].council)
      assert.equal("The loot council is deciding on this item. Would you like it?", v.rows[1].text)
      assert.same({ "Pass", "Want it" }, buttons(piece()))
      assert.is_false(piece().inset:IsShown())
      assert.is_nil(ns.Council.Votes(SID, 1).mine)
      assert.same({ nil, "not on the council" }, { ns.Council.Vote(SID, 1, BO) })
      -- The note's top is in view: first of the notes.
      assert.equal(0, d.removed.points[1].y)
      -- Put back: the note goes, and the table comes back with no vote of theirs.
      receive(U(U1 + 400, { RAE, ZOE, ANA, CY }))
      v = view()
      assert.is_nil(v.removed)
      assert.is_false(d.removed:IsShown())
      assert.is_not_nil(v.rows[1].council)
      assert.is_false(line(ANA).person.mine)
      -- Taken off again without a vote: the shorter words; the note goes when the request closes.
      wow.state.time = AT + 300
      receive(U(U1 + 500, { RAE, ANA }))
      view()
      assert.equal("You're no longer on tonight's loot council. Rae took you off at "
        .. date("%H:%M", AT + 300)
        .. ".", strip(d.removed.text:GetText()))
      receive(R(SID, 1, CALL + 600, "LOOT_COUNCIL", nil, BO))
      v = view()
      assert.is_nil(v.removed)
      assert.is_false(d.removed:IsShown())
      -- No greyed table for one taken off before the award.
      assert.is_nil(v.rows[1].council)
    end)

    it("forgets the note at a /reload, and a late joiner left off sees none", function()
      view()
      receive(U(U1 + 300, { RAE, ANA, CY }))
      assert.is_not_nil(view().removed)
      reload()
      assert.is_nil(view().removed)
      ns = wow.start()
      wow.state.player = ZOE
      wow.state.group, wow.state.groupIsRaid = GROUP, true
      wow.state.lootMethod = { "master", 1, 1 }
      wow.fire("PLAYER_ENTERING_WORLD", true, false)
      tick(1)
      wow.state.items[CLOAK] = { name = "Nightmare Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1 }
      receive(B(SID, 1, 1, CLOAK, "HR", "Bo Marsh,Ana Vale"))
      receive(U(U1 + 300, { RAE, ANA, CY }))
      receive(L(SID, 1, CALL, "LC"))
      local v = view()
      assert.is_nil(v.removed)
      assert.is_false(ns.MembersLoot.drawn.removed:IsShown())
      assert.is_nil(v.rows[1].council)
    end)
  end)
end)
