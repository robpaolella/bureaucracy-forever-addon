local wow = require("spec.support.wow")

-- The session store's revisions and digest (ADDON-SPEC 10.10, 10.12), through 10.13's example: Rae
-- Quill is the loot master, and this copy is Dee Holt's.
describe("SessionStore", function()
  local ns, Store
  local RAE, DEE = "Rae Quill", "Dee Holt"
  local B1 = "B;s7k2m4;1/2;1792001100;SA0001;1792001100;Lucifron;16805;HR;Ana Vale"
  local B2 = "B;s7k2m4;2/2;1792001101;SA0001;1792001100;Lucifron;16800;SR;Bo Marsh,Zoé Brûlé"
  local L2 = "L;s7k2m4;2;1792001130;SR;1;Bo Marsh,Zoé Brûlé"
  local R1 = "R;s7k2m4;1;1792001200;A;HR;;Ana Vale;aw-7f3k2m9q"
  local R2 = "R;s7k2m4;2;1792001190;A;SR;77;Bo Marsh;aw-6k1m4v8z"
  local UNDO2 = "R;s7k2m4;2;1792001260;N;;;;"

  local function receive(body)
    wow.fire("CHAT_MSG_ADDON", "BFSESS1", body, "RAID", RAE)
  end

  local function copy(n)
    local session = Store.Get(RAE, "s7k2m4")
    return session and session.items[n] or {}
  end

  before_each(function()
    ns = wow.start()
    Store = ns.SessionStore
    wow.state.player = DEE
    wow.state.group, wow.state.groupIsRaid = { DEE, RAE, "Ana Vale", "Bo Marsh", "Zoé Brûlé" }, true
    wow.state.lootMethod = { "master", 1, 2 }
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
  end)

  it("keeps 10.13's out-of-order and repeated messages as its table says", function()
    receive(B2)
    assert.are.equal(1792001101, copy(2).listing.rev)
    assert.is_nil(copy(2).stage)
    receive(R2)
    assert.are.same({ "R", "A", "Bo Marsh", 77 },
      { copy(2).stage.kind, copy(2).stage.outcome, copy(2).stage.winner, copy(2).stage.roll })
    -- A late roll call never reopens an awarded copy; a repeat changes nothing.
    receive(L2)
    receive(R2)
    assert.are.equal(1792001190, copy(2).stage.rev)
    assert.is_nil(Store.OpenCall(RAE, "s7k2m4", 2))
    -- The undo: no result. A very late copy of the award doesn't bring it back.
    receive(UNDO2)
    receive(R2)
    assert.are.same({ "N", 1792001260 }, { copy(2).stage.outcome, copy(2).stage.rev })
  end)

  it("opens a call with an L and closes it with an R", function()
    receive(B2)
    receive(L2)
    assert.are.same({ "SR", 1792001130 }, { Store.OpenCall(RAE, "s7k2m4", 2).mode,
      Store.OpenCall(RAE, "s7k2m4", 2).rev })
    receive(R2)
    assert.is_nil(Store.OpenCall(RAE, "s7k2m4", 2))
  end)

  it("opens no call for an L that comes before its B, until the B", function()
    receive(L2)
    assert.are.equal(1792001130, copy(2).stage.rev)
    assert.is_nil(Store.OpenCall(RAE, "s7k2m4", 2))
    receive(B2)
    assert.are.equal(1792001130, Store.OpenCall(RAE, "s7k2m4", 2).rev)
  end)

  it("keeps an L or R that comes before its B, which takes effect with the B", function()
    receive(R1)
    assert.is_nil(copy(1).listing)
    assert.are.equal("00000000", Store.Digest(RAE, "s7k2m4"))
    receive(B1)
    assert.are.equal(1792001200, copy(1).stage.rev)
    assert.are.equal(string.format("%08x", (1792001100 + 1792001200) % 2 ^ 32), Store.Digest(RAE, "s7k2m4"))
  end)

  it("replaces a listing only with a higher rev, and keeps the session's at and copies", function()
    receive(B1)
    receive("B;s7k2m4;1/2;1792001100;SA0001;1792001100;Golemagg;16805;HR;Ana Vale")
    assert.are.equal("Lucifron", copy(1).listing.boss)
    receive("B;s7k2m4;1/2;1792001150;SA0001;1792001100;Golemagg;16805;OPEN;")
    assert.are.same({ "Golemagg", "OPEN" }, { copy(1).listing.boss, copy(1).listing.answer })
    local session = Store.Get(RAE, "s7k2m4")
    assert.are.same({ 1792001100, 2 }, { session.at, session.copies })
  end)

  it("ignores a B, L or R for an ended session, and keeps what it holds", function()
    receive(B2)
    receive(R2)
    Store.End(RAE, "s7k2m4")
    assert.is_true(Store.Ended(RAE, "s7k2m4"))
    assert.is_false(Store.Apply(RAE, ns.Session.Kind("R").decode(UNDO2)))
    assert.is_false(Store.Apply(RAE, ns.Session.Kind("B").decode(B1)))
    assert.are.equal(1792001190, copy(2).stage.rev)
    assert.is_nil(copy(1).listing)
  end)

  describe("the digest", function()
    it("matches 10.13's catch-up: ab3f1235", function()
      for _, body in ipairs({ B2, R2, B1, R1, UNDO2 }) do receive(body) end
      assert.are.equal("ab3f1235", Store.Digest(RAE, "s7k2m4"))
    end)

    it("differs while the undo is missing, as Dee's would", function()
      for _, body in ipairs({ B1, B2, R1, R2 }) do receive(body) end
      assert.are_not.equal("ab3f1235", Store.Digest(RAE, "s7k2m4"))
    end)

    it("changes when any one B, L or R is replaced, and not for a repeat", function()
      local last = nil
      local relisted = "B;s7k2m4;1/2;1792001300;SA0001;1792001100;;16805;OPEN;"
      for _, body in ipairs({ B1, B2, L2, R2, R1, UNDO2, relisted }) do
        receive(body)
        local digest = Store.Digest(RAE, "s7k2m4")
        assert.are_not.equal(last, digest, body)
        receive(body)
        assert.are.equal(digest, Store.Digest(RAE, "s7k2m4"), body)
        last = digest
      end
    end)

    it("is nil for a session not held", function()
      assert.is_nil(Store.Digest(RAE, "q2w8e5"))
    end)
  end)

  it("finds what it lacks, and differs from an E only where that E still says what is held", function()
    local decode = ns.Session.Kind("E").decode
    receive(B2)
    assert.is_true(Store.Lacking(RAE)) -- copy 1 of 2 isn't listed
    receive(B1)
    receive(R2)
    assert.is_false(Store.Lacking(RAE))
    assert.same({}, Store.Summarize(RAE, decode("E;1792001305;;s7k2m4:ab3f1235")))
    assert.is_true(Store.Differs(RAE)) -- copy 1's award and copy 2's undo are missing
    -- A late message from before the E repairs only part of it: the difference stays.
    receive(R1)
    assert.is_true(Store.Differs(RAE))
    receive(UNDO2)
    assert.is_false(Store.Differs(RAE))
    assert.is_nil(Store.Summarize(RAE, decode("E;1792001300;;")))
    -- A change after the E: its digest no longer says what the loot master holds.
    Store.Apply(RAE, ns.Session.Kind("R").decode("R;s7k2m4;2;1792001400;N;;;;"))
    assert.is_false(Store.Differs(RAE))
    -- A session the E lists that isn't held differs.
    Store.Summarize(RAE, decode("E;1792001500;;s7k2m4:" .. Store.Digest(RAE, "s7k2m4") .. ",q2w8e5:00000001"))
    assert.is_true(Store.Differs(RAE))
  end)

  it("keeps each player's newest answer per call, by at, on the loot master's copy", function()
    local decode = ns.Session.Kind("X").decode
    Store.Apply(DEE, ns.Session.Kind("B").decode(B2))
    Store.Apply(DEE, ns.Session.Kind("L").decode(L2))
    assert.is_true(Store.Answer(DEE, decode("X;s7k2m4;2;1792001130;1792001134"), "Zoé Brûlé"))
    assert.is_false(Store.Answer(DEE, decode("X;s7k2m4;2;1792001130;1792001133"), "Zoé Brûlé"))
    assert.is_false(Store.Answer(DEE, decode("X;s7k2m4;2;1792001129;1792001140"), "Zoé Brûlé"))
    local answers = Store.Answers(DEE, "s7k2m4", 2, 1792001130)
    assert.are.equal(1792001134, answers["Zoé Brûlé"].at)
    Store.Apply(DEE, ns.Session.Kind("R").decode(R2))
    assert.is_false(Store.Answer(DEE, decode("X;s7k2m4;2;1792001130;1792001150"), "Zoé Brûlé"))
  end)

  it("ends an owner's sessions, dropping their answers and keeping what they show, and lists newest first",
    function()
      local decode = ns.Session.Kind("X").decode
      Store.Apply(DEE, ns.Session.Kind("B").decode(B2))
      Store.Apply(DEE, ns.Session.Kind("L").decode(L2))
      Store.Answer(DEE, decode("X;s7k2m4;2;1792001130;1792001134"), "Zoé Brûlé")
      Store.Apply(RAE, ns.Session.Kind("B").decode(B1))
      Store.Apply(RAE, ns.Session.Kind("B").decode(B1:gsub("s7k2m4", "q2w8e5"):gsub(";1792001100;Luc",
        ";1792001300;Luc")))
      assert.same({ "q2w8e5", "s7k2m4", "s7k2m4" }, { Store.List()[1].sid, Store.List()[2].sid,
        Store.List()[3].sid })
      assert.same({ "s7k2m4" }, Store.EndOwner(DEE))
      assert.same({}, Store.EndOwner(DEE))
      local held = Store.Get(DEE, "s7k2m4").items[2]
      assert.same({ true, {}, "L" }, { Store.Ended(DEE, "s7k2m4"),
        Store.Answers(DEE, "s7k2m4", 2, 1792001130), held.stage.kind })
      assert.is_nil(Store.OpenCall(DEE, "s7k2m4", 2))
      assert.is_false(Store.Ended(RAE, "s7k2m4"))
      Store.Clear()
      assert.same({}, Store.List())
    end)
  describe("the council's (#225)", function()
    -- 10.13's council request: Magmadar's copy of 16796 in session p9x3c1, sent to the council.
    local BC = "B;p9x3c1;1/1;1792002000;SA0001;1792002000;Magmadar;16796;OPEN;"
    local LC = "L;p9x3c1;1;1792002010;LC;1;"
    local A = "A;p9x3c1;1;1792002010;1792002017;Bo Marsh;W;warrior;;item:16812::::::::60:::::::;16800"
    local U1 = "U;1792000900;Rae Quill=1792000900,Ana Vale=1792000900,Dee Holt=1792000900"
    local U2 = "U;1792002040;Rae Quill=1792000900,Ana Vale=1792000900"
    local U3 = "U;1792002050;Rae Quill=1792000900,Ana Vale=1792000900,Dee Holt=1792002050"
    local T1 = "T;p9x3c1;1;1792002010;1792002033;1792000900;6;9;2;Ana Vale=Bo Marsh,Dee Holt=Zoé Brûlé"
    local T3 = "T;p9x3c1;1;1792002010;1792002052;1792002050;6;9;2;Ana Vale=Bo Marsh,Dee Holt=Zoé Brûlé"
    local CALL = 1792002010

    local function shown()
      local list = {}
      for _, vote in ipairs(Store.Votes(RAE, "p9x3c1", 1, CALL)) do
        list[#list + 1] = vote.voter .. ">" .. vote.person
      end
      return table.concat(list, ",")
    end

    it("replaces the council only with a higher rev", function()
      receive(U2)
      receive(U1)
      assert.are.equal(1792002040, Store.Council(RAE).rev)
      receive(U3)
      receive(U3)
      assert.are.same({ "Rae Quill", "Ana Vale", "Dee Holt" }, { Store.Council(RAE).members[1].name,
        Store.Council(RAE).members[2].name, Store.Council(RAE).members[3].name })
      assert.are.equal(1792002050, Store.Council(RAE).members[3].since)
    end)

    it("keeps an A or T that comes before its L, and applies it when the L arrives", function()
      receive(A)
      receive(T1)
      assert.is_true(Store.Lacking(RAE)) -- a relay for a copy with no listing
      receive(BC)
      receive(LC)
      assert.are.equal("W", Store.Relays(RAE, "p9x3c1", 1, CALL)["Bo Marsh"].answer)
      assert.are.equal(1792002033, Store.Tally(RAE, "p9x3c1", 1, CALL).rev)
      assert.are.equal(string.format("%08x", (1792002000 + 1792002010 + 1792002017 + 1792002033) % 2 ^ 32),
        Store.Digest(RAE, "p9x3c1"))
    end)

    it("shows no relay, tally or vote kept before its listing or its call, until both arrive", function()
      receive(U1)
      receive(A)
      receive(T1)
      assert.same({}, Store.Relays(RAE, "p9x3c1", 1, CALL))
      assert.is_nil(Store.Tally(RAE, "p9x3c1", 1, CALL))
      assert.are.equal("", shown())
      receive(LC)
      assert.are.equal("", shown()) -- the call, but no listing yet
      receive(BC)
      assert.are.equal("Ana Vale>Bo Marsh,Dee Holt>Zoé Brûlé", shown())
      assert.are.equal("W", Store.Relays(RAE, "p9x3c1", 1, CALL)["Bo Marsh"].answer)
    end)

    it("shows a later call's tally, kept while an earlier call is open, only once that call arrives",
      function()
      local later = "T;p9x3c1;1;1792002020;1792002033;1792000900;6;9;2;Ana Vale=Bo Marsh"
      for _, body in ipairs({ U1, BC, LC, later }) do receive(body) end
      assert.is_nil(Store.Tally(RAE, "p9x3c1", 1, 1792002020))
      assert.same({}, Store.Votes(RAE, "p9x3c1", 1, 1792002020))
      receive("L;p9x3c1;1;1792002020;LC;1;")
      assert.are.equal(1, #Store.Votes(RAE, "p9x3c1", 1, 1792002020))
    end)

    it("replaces a relay or a tally only with a higher rev", function()
      for _, body in ipairs({ BC, LC, A, T3 }) do receive(body) end
      receive("A;p9x3c1;1;1792002010;1792002016;Bo Marsh;-;;;;")
      receive(T1)
      assert.are.equal("W", Store.Relays(RAE, "p9x3c1", 1, CALL)["Bo Marsh"].answer)
      assert.are.equal(1792002052, Store.Tally(RAE, "p9x3c1", 1, CALL).rev)
      receive("A;p9x3c1;1;1792002010;1792002060;Bo Marsh;-;;;;")
      assert.are.equal("-", Store.Relays(RAE, "p9x3c1", 1, CALL)["Bo Marsh"].answer)
    end)

    it("ignores an A or T for a call that is closed or isn't a council request", function()
      for _, body in ipairs({ BC, "L;p9x3c1;1;1792002010;OPEN;1;", A, T1 }) do receive(body) end
      assert.same({}, Store.Relays(RAE, "p9x3c1", 1, CALL))
      assert.is_nil(Store.Tally(RAE, "p9x3c1", 1, CALL))
      receive("L;p9x3c1;1;1792002020;LC;1;")
      receive(A)
      assert.same({}, Store.Relays(RAE, "p9x3c1", 1, CALL))
    end)

    it("drops a call's relays, tally and answers once a newer call or a result closes it", function()
      for _, body in ipairs({ BC, LC, A, T1 }) do receive(body) end
      receive("R;p9x3c1;1;1792002060;A;LOOT_COUNCIL;;Bo Marsh;aw-2h6j9z4b")
      assert.same({}, Store.Relays(RAE, "p9x3c1", 1, CALL))
      assert.is_nil(Store.Tally(RAE, "p9x3c1", 1, CALL))
      assert.are.equal(string.format("%08x", (1792002000 + 1792002060) % 2 ^ 32), Store.Digest(RAE, "p9x3c1"))
    end)

    -- 10.13's two copies that get the council changes and tallies in different orders.
    it("shows Ana's copy's votes as 10.13's table says: the old tally late", function()
      for _, body in ipairs({ U1, BC, LC }) do receive(body) end
      receive(U2)
      receive(U3)
      assert.are.equal("", shown())
      receive(T1)
      assert.are.equal("Ana Vale>Bo Marsh", shown())
      receive(T3)
      assert.are.equal("Ana Vale>Bo Marsh,Dee Holt>Zoé Brûlé", shown())
    end)

    it("shows Cy's copy's votes as 10.13's table says: the new tally before both council changes", function()
      for _, body in ipairs({ U1, BC, LC }) do receive(body) end
      receive(T3)
      assert.are.equal("Ana Vale>Bo Marsh,Dee Holt>Zoé Brûlé", shown())
      receive(U2)
      assert.are.equal("Ana Vale>Bo Marsh", shown())
      assert.are.equal(1792002052, Store.Tally(RAE, "p9x3c1", 1, CALL).rev) -- the tally itself is kept
      receive(U3)
      assert.are.equal("Ana Vale>Bo Marsh,Dee Holt>Zoé Brûlé", shown())
    end)

    it("differs from an E naming another council, unless the one held is later", function()
      local decode = ns.Session.Kind("E").decode
      receive(U1)
      Store.Summarize(RAE, decode("E;1792002045;1792002040;"))
      assert.is_true(Store.Differs(RAE))
      receive(U2)
      assert.is_false(Store.Differs(RAE))
      receive(U3) -- sent after the E
      assert.is_false(Store.Differs(RAE))
    end)

    it("forgets the owner's council with their sessions, and every relay when a session ends", function()
      for _, body in ipairs({ U1, BC, LC, A, T1 }) do receive(body) end
      Store.End(RAE, "p9x3c1")
      assert.same({}, Store.Relays(RAE, "p9x3c1", 1, CALL))
      assert.is_nil(Store.Tally(RAE, "p9x3c1", 1, CALL))
      assert.is_table(Store.Council(RAE))
      Store.EndOwner(RAE)
      assert.is_nil(Store.Council(RAE))
      receive(U1)
      Store.Clear()
      assert.is_nil(Store.Council(RAE))
    end)

    -- A /reload: a new session of the game with this one's saved data.
    local function reload(lootMethod)
      local saved = BureaucracyForeverDB
      ns = wow.start({ saved = { BureaucracyForeverDB = saved } })
      Store = ns.SessionStore
      wow.state.player = DEE
      wow.state.group, wow.state.groupIsRaid = { DEE, RAE, "Ana Vale", "Bo Marsh", "Zoé Brûlé" }, true
      wow.state.lootMethod = lootMethod or { "master", 1, 2 }
      wow.fire("PLAYER_ENTERING_WORLD", false, true)
    end

    it("keeps the council, relays and tally through a /reload, and forgets a council whose owner isn't the "
      .. "loot master", function()
        for _, body in ipairs({ U1, BC, LC, A, T1 }) do receive(body) end
        reload()
        assert.are.equal(1792000900, Store.Council(RAE).rev)
        assert.are.equal("W", Store.Relays(RAE, "p9x3c1", 1, CALL)["Bo Marsh"].answer)
        assert.are.equal("Ana Vale>Bo Marsh,Dee Holt>Zoé Brûlé", shown())
        reload({ "master", 1, 3 })
        assert.is_nil(Store.Council(RAE))
        assert.same({}, Store.Relays(RAE, "p9x3c1", 1, CALL))
      end)

    it("forgets the previous loot master's council when the game names another", function()
      receive(U1)
      wow.state.lootMethod = { "master", 1, 3 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.is_nil(Store.Council(RAE))
    end)
  end)
end)
