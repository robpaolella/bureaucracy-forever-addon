-- Requests (#232): what waits for this player's answer, read from the loot session the game-named
-- loot master sent: Roll / Pass first, and a kind of a test's own.
local wow = require("spec.support.wow")

local RAE, ANA, BO, ZOE, CY = "Rae Quill", "Ana Vale", "Bo Marsh", "Zoé Brûlé", "Cy Orchard"
local GROUP = { RAE, ANA, BO, ZOE, CY }
local B1 = "B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"
local B2 = "B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16801;OPEN;"
local L1 = "L;s7k2m4;1;1792001130;SR;1;Bo Marsh,Zoé Brûlé"
local L2 = "L;s7k2m4;2;1792001131;OPEN;1;"

describe("Requests", function()
  local ns, Requests, rolled

  local function receive(body, sender, channel)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, channel or "RAID", sender or RAE)
  end

  local function tick(seconds)
    for _ = 1, seconds do
      wow.state.time = wow.state.time + 1
      wow.advance(1)
    end
  end

  before_each(function()
    ns = wow.start()
    Requests = ns.Requests
    wow.state.player = ZOE
    wow.state.group, wow.state.groupIsRaid = GROUP, true
    wow.state.lootMethod = { "master", 1, 1 }
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    -- The stand-in has no RandomRoll (the probe's tests need it missing): this spec's own.
    rolled = {}
    _G.RandomRoll = function(low, high) rolled[#rolled + 1] = { low, high } end
  end)

  after_each(function() _G.RandomRoll = nil end)

  it("lists nothing before any call", function()
    receive(B1)
    assert.same({}, Requests.List())
  end)

  it("lists a roll-off the player is in, with its words and its Pass and Roll buttons", function()
    receive(B1)
    receive(L1)
    local list = Requests.List()
    assert.equal(1, #list)
    local r = list[1]
    assert.same({ "roll", 16800, "Roll-off", nil }, { r.kind, r.item, r.eyebrow, r.answer })
    assert.same({ "sr", "Your SR" }, { r.pill.tone, r.pill.word })
    assert.truthy(r.text:find("You and .-Bo Marsh|r soft reserved it%. Roll for it!"))
    assert.equal("Or type /roll.", r.hint)
    assert.same({ { "pass", "Pass" }, { "roll", "Roll" } },
      { { r.buttons[1].id, r.buttons[1].words }, { r.buttons[2].id, r.buttons[2].words } })
    assert.is_true(r.buttons[2].primary)
    assert.equal(1, #Requests.Waiting())
  end)

  it("says hard reserved for a hard reserve, and names a long list's first two and the count", function()
    local names = "Ana Vale,Bo Marsh,Zoé Brûlé,Cy Orchard,Rae Quill"
    receive("B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16800;HR;" .. names)
    receive("L;s7k2m4;1;1792001130;HR;1;" .. names)
    local r = Requests.List()[1]
    assert.same({ "hr", "Your HR" }, { r.pill.tone, r.pill.word })
    assert.truthy(r.text:find("hard reserved it"))
    assert.truthy(r.text:find("You, .-Ana Vale|r, .-Bo Marsh|r and 2 more hard reserved"))
  end)

  it("lists an open roll with no pill and its own words", function()
    receive(B2)
    receive(L2)
    local r = Requests.List()[1]
    assert.same({ "Open roll", nil, "Nobody reserved it. Anyone can roll." }, { r.eyebrow, r.pill, r.text })
  end)

  it("says a tie roll again", function()
    receive(B1)
    receive("L;s7k2m4;1;1792001130;SR;2;Bo Marsh,Zoé Brûlé")
    assert.truthy(Requests.List()[1].text:find(" tied%. Roll again!"))
  end)

  it("lists nothing for a call without the player, or one from anyone else", function()
    receive(B1)
    receive("L;s7k2m4;1;1792001130;HR;1;Bo Marsh,Ana Vale")
    assert.same({}, Requests.List())
    -- A roll call from someone who isn't the game-named loot master asks nothing.
    local other = "B;s8k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"
    receive(other, ANA)
    receive("L;s8k2m4;1;1792001130;SR;1;Bo Marsh,Zoé Brûlé", ANA)
    assert.same({}, Requests.List())
  end)

  it("lists nothing once another loot master is named: the old calls close", function()
    receive(B1)
    receive(L1)
    wow.state.lootMethod = { "master", 2, 2 }
    wow.fire("PARTY_LOOT_METHOD_CHANGED")
    assert.same({}, Requests.List())
  end)

  it("calls the game's roll for 1 to 100 once from Roll, and shows the roll when its line comes", function()
    receive(B1)
    receive(L1)
    local key = Requests.List()[1].key
    assert.is_true(Requests.Press(key, "roll"))
    assert.same({ { 1, 100 } }, rolled)
    assert.same({ nil, "already rolled" }, { Requests.Press(key, "roll") })
    assert.same({ { 1, 100 } }, rolled)
    assert.equal(1, #Requests.Waiting())
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 87 (1-100)")
    local r = Requests.List()[1]
    assert.equal("Rolled", r.answer)
    assert.same({}, r.buttons)
    assert.same({ "neutral", "Rolled" }, { r.pill.tone, r.pill.word })
    assert.truthy(r.text:find("You rolled |c%x%x%x%x%x%x%x%x87|r, the highest so far%."))
    assert.truthy(r.text:find(" Waiting on .-Bo|r%.$"))
    assert.same({}, Requests.Waiting())
  end)

  it("counts a hand-typed /roll the same, and says so when someone rolled higher", function()
    receive(B1)
    receive(L1)
    wow.fire("CHAT_MSG_SYSTEM", BO .. " rolls 92 (1-100)")
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 40 (1-100)")
    assert.same({}, rolled)
    local r = Requests.List()[1]
    assert.equal("Rolled", r.answer)
    assert.truthy(r.text:find("You rolled |c%x%x%x%x%x%x%x%x40|r%.$"))
  end)

  it("ignores rolls that aren't 1 to 100, hidden lines, and other players' rolls for the player's", function()
    receive(B1)
    receive(L1)
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 5 (1-20)")
    wow.fire("CHAT_MSG_SYSTEM", wow.secret)
    wow.fire("CHAT_MSG_SYSTEM", CY .. " rolls 99 (1-100)")
    assert.is_nil(Requests.List()[1].answer)
  end)

  it("counts a typed /roll for the newest call waiting, and a click's for its own call", function()
    receive(B1)
    receive(B2)
    receive(L1)
    receive(L2)
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 50 (1-100)")
    local list = Requests.List()
    assert.same({ 16800, nil, 16801, "Rolled" },
      { list[1].item, list[1].answer, list[2].item, list[2].answer })
    assert.is_true(Requests.Press(list[1].key, "roll"))
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 60 (1-100)")
    assert.equal("Rolled", Requests.Find(list[1].key).answer)
  end)

  it("counts a second typed /roll on no call, the first being the one that counts", function()
    receive(B1)
    receive(B2)
    receive(L1)
    receive(L2)
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 50 (1-100)")
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 99 (1-100)")
    local list = Requests.List()
    assert.is_nil(list[1].answer)
    assert.truthy(list[2].text:find("50"))
    assert.is_nil(list[2].text:find("99"))
  end)

  it("shows a roll made after a Pass, as the loot master's copy counts it", function()
    receive(B1)
    receive(L1)
    assert.is_true(Requests.Press(Requests.List()[1].key, "pass"))
    assert.equal("Passed", Requests.List()[1].answer)
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 87 (1-100)")
    assert.equal("Rolled", Requests.List()[1].answer)
    assert.truthy(Requests.List()[1].text:find("You rolled"))
  end)

  it("keeps each player's first roll on a call, and names who is still to roll", function()
    local names = "Ana Vale,Bo Marsh,Zoé Brûlé,Cy Orchard"
    receive("B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16800;SR;" .. names)
    receive("L;s7k2m4;1;1792001130;SR;1;" .. names)
    wow.fire("CHAT_MSG_SYSTEM", BO .. " rolls 10 (1-100)")
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 87 (1-100)")
    wow.fire("CHAT_MSG_SYSTEM", BO .. " rolls 100 (1-100)") -- a second roll doesn't count
    local text = Requests.List()[1].text
    assert.truthy(text:find("the highest so far%. Waiting on .-Ana|r and .-Cy|r%.$"))
    wow.fire("CHAT_MSG_SYSTEM", ANA .. " rolls 91 (1-100)")
    text = Requests.List()[1].text
    assert.truthy(text:find("You rolled .-87|r%. Waiting on .-Cy|r%.$"))
  end)

  it("tells an open roll's roller good luck", function()
    receive(B2)
    receive(L2)
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 44 (1-100)")
    assert.truthy(Requests.List()[1].text:find("You rolled .-44|r for main spec%. Good luck!"))
  end)

  describe("an open call's main spec and off spec (#383)", function()
    it("lists Pass, Roll OS, Roll MS and the typed-roll hint", function()
      receive(B2)
      receive(L2)
      local r = Requests.List()[1]
      assert.same({ "pass", "rollos", "roll" }, { r.buttons[1].id, r.buttons[2].id, r.buttons[3].id })
      assert.same({ "Pass", "Roll OS", "Roll MS" },
        { r.buttons[1].words, r.buttons[2].words, r.buttons[3].words })
      assert.is_true(r.buttons[3].primary)
      assert.equal("Or type /roll (main spec) or /roll 99 (off spec).", r.hint)
    end)

    it("rolls 1 to 100 from Roll MS and 1 to 99 from Roll OS, once", function()
      receive(B2)
      receive(L2)
      local key = Requests.List()[1].key
      assert.is_true(Requests.Press(key, "rollos"))
      assert.same({ { 1, 99 } }, rolled)
      assert.same({ nil, "already rolled" }, { Requests.Press(key, "roll") })
      assert.equal(1, #rolled)
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 44 (1-99)")
      assert.truthy(Requests.List()[1].text:find("You rolled .-44|r for off spec%. Good luck!"))
      assert.same({}, Requests.List()[1].buttons)
    end)

    it("rolls 1 to 100 from Roll MS", function()
      receive(B2)
      receive(L2)
      Requests.Press(Requests.List()[1].key, "roll")
      assert.same({ { 1, 100 } }, rolled)
    end)

    it("counts a typed /roll 99 as off spec on an open call, and ignores it on a reserve roll-off", function()
      receive(B1)
      receive(L1)
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 44 (1-99)")
      assert.is_nil(Requests.List()[1].answer)
      receive(B2)
      receive(L2)
      wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 44 (1-99)")
      local open
      for _, r in ipairs(Requests.List()) do if r.eyebrow == "Open roll" then open = r end end
      assert.equal("Rolled", open.answer)
      assert.truthy(open.text:find("for off spec"))
    end)
  end)

  it("sends Pass once, and the request then shows Passed with no buttons", function()
    receive(B1)
    receive(L1)
    local key = Requests.List()[1].key
    wow.addonMessages = {}
    assert.is_true(Requests.Press(key, "pass"))
    assert.same({ nil, "no button" }, { Requests.Press(key, "pass") })
    tick(3)
    local xs = {}
    for _, m in ipairs(wow.addonMessages) do
      if m.text:sub(1, 2) == "X;" then xs[#xs + 1] = m end
    end
    assert.equal(1, #xs)
    assert.same({ "WHISPER", RAE }, { xs[1].channel, xs[1].target })
    local r = Requests.List()[1]
    assert.same({ "Passed", "You passed.", 0 }, { r.answer, r.text, #r.buttons })
    assert.same({}, Requests.Waiting())
  end)

  it("is gone when the item is awarded", function()
    receive(B1)
    receive(L1)
    receive("R;s7k2m4;1;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z")
    assert.same({}, Requests.List())
    assert.same({ nil, "gone" }, { Requests.Press("anything", "roll") })
  end)

  it("lists several, the older call first", function()
    receive(B1)
    receive(B2)
    receive(L2)
    receive(L1)
    local list = Requests.List()
    assert.same({ 16800, 16801 }, { list[1].item, list[2].item })
    assert.equal(2, #Requests.Waiting())
  end)

  it("tells its listeners when a call comes, a roll is read or a button is pressed", function()
    local n = 0
    Requests.OnChange(function() n = n + 1 end)
    receive(B1)
    local before = n
    receive(L1)
    assert.is_true(n > before)
    before = n
    wow.fire("CHAT_MSG_SYSTEM", ZOE .. " rolls 12 (1-100)")
    assert.is_true(n > before)
  end)

  describe("a kind of its own", function()
    it("adds its requests with its own buttons, and presses them", function()
      local pressed = {}
      Requests.RegisterKind("test", {
        collect = function()
          return { { key = "t1", item = 1, eyebrow = "Test", text = "Want it?",
            buttons = { { id = "want", words = "Want it", primary = true }, { id = "no", words = "No" } } } }
        end,
        press = function(request, id) pressed[#pressed + 1] = { request.key, id } return true end,
      })
      receive(B1)
      receive(L1)
      local list = Requests.List()
      assert.same({ "roll", "test" }, { list[1].kind, list[2].kind })
      assert.same({ "want", "no" }, { list[2].buttons[1].id, list[2].buttons[2].id })
      assert.is_true(Requests.Press("t1", "want"))
      assert.same({ { "t1", "want" } }, pressed)
      assert.same({ nil, "no button" }, { Requests.Press("t1", "roll") })
      assert.equal(2, #Requests.Waiting())
    end)
  end)
  -- Want it / Pass (#325): design C's council-popup, wanted, awarded-first and council-popup-council.
  describe("the loot council's request", function()
    local LC = "L;s7k2m4;1;1792001140;LC;1;"
    local CLOAK, WORN = 16800, 16900

    local function sent(prefix)
      local list = {}
      for _, m in ipairs(wow.addonMessages) do
        if m.text:sub(1, #prefix) == prefix then list[#list + 1] = m end
      end
      return list
    end

    local function council()
      for _, r in ipairs(Requests.List()) do
        if r.kind == "council" then return r end
      end
    end

    local function ids(r)
      local list = {}
      for i, b in ipairs(r.buttons) do list[i] = { b.id, b.words } end
      return list
    end

    before_each(function()
      wow.state.items[CLOAK] = { name = "Nightmare Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1 }
      wow.state.items[WORN] = { name = "Stormweave Cloak", equip = "INVTYPE_CLOAK", class = 4, subclass = 1,
        icon = 133762 }
      wow.state.worn = { [15] = "|cff0070dd|Hitem:16900::::::::60:::::::|h[Stormweave Cloak]|h|r" }
      wow.state.class = { "Shaman", "SHAMAN" }
      receive(B1)
      receive(LC)
    end)

    it("asks Want it or Pass, with the item's slot and what the player wears", function()
      local r = council()
      assert.same({ "Loot council", CLOAK, "Back", nil },
        { r.eyebrow, r.item, r.tag, r.answer })
      assert.equal("The loot council is deciding on this item. Would you like it?", r.text)
      assert.equal("You wear", r.wear.label)
      assert.truthy(r.wear.value:find("Stormweave Cloak", 1, true))
      assert.equal(133762, r.wear.icon)
      assert.same({ { "pass", "Pass" }, { "want", "Want it" } }, ids(r))
      assert.is_true(r.buttons[2].primary)
      assert.equal(1, #Requests.Waiting())
    end)

    it("leaves out the You wear line when nothing is worn there", function()
      wow.state.worn = {}
      assert.is_nil(council().wear)
    end)

    it("sends Want it once with the worn item, then says so with Pass instead", function()
      wow.addonMessages = {}
      local key = council().key
      assert.is_true(Requests.Press(key, "want"))
      assert.same({ nil, "no button" }, { Requests.Press(key, "want") })
      tick(3)
      local ws = sent("W;")
      assert.equal(1, #ws)
      assert.same({ "WHISPER", RAE }, { ws[1].channel, ws[1].target })
      assert.truthy(ws[1].text:find("item:16900", 1, true))
      local r = council()
      assert.same({ "Sent", "The council has been told you'd like it.", "ok", "Sent" },
        { r.answer, r.text, r.pill.tone, r.pill.word })
      assert.same({ { "pass", "Pass instead" } }, ids(r))
      assert.equal("quiet", r.buttons[1].look)
      assert.is_nil(r.wear)
      assert.same({}, Requests.Waiting())
    end)

    it("Pass instead sends a Pass and leaves no buttons", function()
      Requests.Press(council().key, "want")
      tick(3)
      wow.addonMessages = {}
      assert.is_true(Requests.Press(council().key, "pass"))
      tick(3)
      assert.equal(1, #sent("X;"))
      local r = council()
      assert.same({ "Passed", "You passed.", 0 }, { r.answer, r.text, #r.buttons })
    end)

    it("Pass sends once", function()
      wow.addonMessages = {}
      local key = council().key
      assert.is_true(Requests.Press(key, "pass"))
      assert.same({ nil, "no button" }, { Requests.Press(key, "pass") })
      tick(3)
      assert.equal(1, #sent("X;"))
      assert.equal(0, #sent("W;"))
      assert.equal("Passed", council().answer)
    end)

    it("gives a council member Vote first, which opens Loot at the item's row", function()
      receive("U;1792001000;Rae Quill=1792001000,Zoé Brûlé=1792001000")
      local r = council()
      assert.same({ { "vote", "Vote" }, { "pass", "Pass" }, { "want", "Want it" } }, ids(r))
      assert.same({ "quiet", true }, { r.buttons[1].look, r.buttons[1].closes })
      assert.is_true(Requests.Press(r.key, "vote"))
      assert.is_true(ns.Window.frame:IsShown())
      assert.equal("loot", ns.Window.Section())
      assert.equal(0, #sent("W;") + #sent("X;"))
      -- Voting doesn't answer: Want it and Pass still wait.
      assert.is_nil(council().answer)
    end)

    it("doesn't ask a player whose class can't use the item", function()
      wow.state.items[CLOAK] = { name = "Dreadforged Pauldrons", equip = "INVTYPE_SHOULDER", class = 4,
        subclass = 4 }
      assert.is_nil(council())
      assert.same({}, Requests.Waiting())
    end)

    it("asks when it can't tell: the item's data or the player's class isn't known yet", function()
      wow.state.items[CLOAK] = nil
      wow.state.typed = { [CLOAK] = { equip = "INVTYPE_SHOULDER", class = 4, subclass = 1 } }
      assert.is_not_nil(council())
      wow.state.items[CLOAK] = { name = "Dreadforged Pauldrons", class = 4, subclass = 4 }
      wow.state.class = nil
      assert.is_not_nil(council())
    end)

    it("asks nothing from anyone but the game-named loot master", function()
      receive("B;s8k2m4;1/1;1792001100;SA0001;1792001100;Lucifron;16800;OPEN;", ANA)
      receive("L;s8k2m4;1;1792001140;LC;1;", ANA)
      local list = Requests.List()
      assert.equal(1, #list)
      assert.equal(RAE, list[1].row:match("^([^;]+)"))
    end)

    it("is gone once awarded, and tells a player who hadn't answered who got it, once", function()
      receive("R;s7k2m4;1;1792001190;A;LOOT_COUNCIL;;Bo Marsh;aw-6k1m4v8z")
      local list = Requests.List()
      assert.equal(1, #list)
      local r = list[1]
      assert.same({ "Loot council", true, "neutral", "Awarded" },
        { r.eyebrow, r.info, r.pill.tone, r.pill.word })
      assert.truthy(r.text:find("^The council gave it to .-Bo Marsh|r%.$"))
      assert.same({ { "ok", "OK" } }, ids(r))
      assert.same({}, Requests.Waiting())
      assert.is_true(Requests.Press(r.key, "ok"))
      assert.same({}, Requests.List())
    end)

    it("tells nothing once awarded to a player who had answered, or to the player", function()
      Requests.Press(council().key, "want")
      receive("R;s7k2m4;1;1792001190;A;LOOT_COUNCIL;;Bo Marsh;aw-6k1m4v8z")
      assert.same({}, Requests.List())
      receive("B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16800;OPEN;")
      receive("L;s7k2m4;2;1792001141;LC;1;")
      receive("R;s7k2m4;2;1792001191;A;LOOT_COUNCIL;;Zoé Brûlé;aw-6k1m4v8y")
      local list = Requests.List()
      assert.equal(1, #list)
      assert.equal("won", list[1].kind)
    end)

    it("tells nothing when the request ended with no award, then the copy went another way", function()
      receive("R;s7k2m4;1;1792001150;N;;;;")
      assert.same({}, Requests.List())
      receive("R;s7k2m4;1;1792001190;A;HR;;Bo Marsh;aw-6k1m4v8z")
      assert.same({}, Requests.List())
    end)

    it("tells nothing for an award made another way while it waited", function()
      receive("R;s7k2m4;1;1792001190;A;HR;;Bo Marsh;aw-6k1m4v8z")
      assert.same({}, Requests.List())
    end)

    it("tells nothing when the copy went to a roll-off instead", function()
      receive("L;s7k2m4;1;1792001150;SR;1;Bo Marsh")
      receive("R;s7k2m4;1;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z")
      assert.same({}, Requests.List())
    end)
  end)
end)
