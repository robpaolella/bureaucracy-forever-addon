local wow = require("spec.support.wow")

local PREFIX = "|cff33ff99Bureaucracy:|r "

describe("the log", function()
  local ns

  before_each(function() ns = wow.start() end)

  it("says plainly that nothing is logged", function()
    wow.slash("/bf log")
    assert.are.same({ PREFIX .. "nothing has been logged this session." }, wow.printed)
  end)

  it("prints each entry with its time, oldest first", function()
    wow.state.time = os.time({ year = 2026, month = 10, day = 15, hour = 20, min = 5, sec = 9 })
    ns.Log("first")
    wow.state.time = wow.state.time + 61
    ns.Log("second")
    wow.slash("/bf log")
    assert.are.same({ PREFIX .. "20:05:09 first", PREFIX .. "20:06:10 second" }, wow.printed)
  end)

  it("keeps only the last 50 entries", function()
    for i = 1, 51 do ns.Log("entry " .. i) end
    assert.are.equal(50, #ns.log)
    wow.slash("/bf log")
    assert.are.equal(50, #wow.printed)
    assert.matches("entry 2$", wow.printed[1])
    assert.matches("entry 51$", wow.printed[50])
  end)

  it("starts empty each session", function()
    ns.Log("before")
    ns = wow.start()
    assert.are.same({}, ns.log)
  end)

  it("is listed in the help line", function()
    wow.slash("/bf nonsense")
    assert.is_truthy(wow.printed[1]:find("/bf log", 1, true))
  end)
end)

describe("practice mode (#17)", function()
  local ns
  local ON = PREFIX .. "Practice mode on: reserves are made up, and nothing is sent to the guild site."
  local OFF = PREFIX .. "Practice mode off."

  -- A new session from the saved data: a login, or a /reload.
  local function restart(login)
    ns = wow.start({ saved = { BureaucracyForeverDB = BureaucracyForeverDB } })
    wow.fire("PLAYER_ENTERING_WORLD", login, not login)
  end

  before_each(function()
    ns = wow.start()
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
  end)

  it("starts off", function()
    assert.is_false(ns.Practice())
    assert.is_false(ns.Rolls.IsPractice())
  end)

  it("is toggled by /bf practice, which says so in chat", function()
    wow.slash("/bf practice")
    assert.is_true(ns.Practice())
    assert.is_true(ns.Rolls.IsPractice())
    wow.slash("/bf practice")
    assert.is_false(ns.Practice())
    assert.are.same({ ON, OFF }, wow.printed)
  end)

  it("survives a /reload and is off after a login", function()
    wow.slash("/bf practice")
    restart(false)
    assert.is_true(ns.Practice())
    restart(true)
    assert.is_false(ns.Practice())
    assert.is_nil(BureaucracyForeverDB.practice)
  end)

  -- Counts Window.Refresh's calls from here on.
  local function countRefresh()
    local calls, refresh = { n = 0 }, ns.Window.Refresh
    finally(function() ns.Window.Refresh = refresh end)
    ns.Window.Refresh = function(...)
      calls.n = calls.n + 1
      return refresh(...)
    end
    return calls
  end

  it("ends an open Test drop and redraws the window when it goes off", function()
    wow.slash("/bf practice")
    wow.slash("/bf testdrop")
    assert.is_true(ns.TestDrop.IsOpen())
    local calls = countRefresh()
    wow.slash("/bf practice")
    assert.is_false(ns.TestDrop.IsOpen())
    assert.is_true(calls.n > 0)
  end)

  it("redraws the window when it goes on, leaving no Test drop open", function()
    local calls = countRefresh()
    wow.slash("/bf practice")
    assert.is_true(calls.n > 0)
    assert.is_false(ns.TestDrop.IsOpen())
  end)

  it("ends a Test drop and redraws the window after a login that found it on", function()
    wow.slash("/bf practice")
    wow.slash("/bf testdrop")
    assert.is_true(ns.TestDrop.IsOpen())
    local calls = countRefresh()
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
    assert.is_false(ns.Practice())
    assert.is_false(ns.TestDrop.IsOpen())
    assert.is_true(calls.n > 0)
  end)

  it("drops a practice hand-out question when it goes off", function()
    wow.slash("/bf practice")
    ns.OutsideHandout.Ask({ winner = "Doran Vale", link = ns.TestDrop.LINK, item = ns.TestDrop.ITEM,
      quantity = 1, at = time(), boss = "testdrop", practice = true, kind = "SR",
      user = "practice-doran vale" })
    assert.is_table(ns.OutsideHandout.Shown())
    ns.SetPractice(false)
    assert.is_nil(ns.OutsideHandout.Shown())
    assert.is_false(ns.OutsideHandout.frame:IsShown())
  end)

  it("is listed in the help line", function()
    wow.slash("/bf nonsense")
    assert.is_truthy(wow.printed[1]:find("/bf practice", 1, true))
  end)
end)

-- The /bf command (#249 kept each as it was with the old window gone, and added /bf testdrop).
describe("/bf", function()
  local ns

  before_each(function()
    ns = wow.start()
    wow.fire("PLAYER_ENTERING_WORLD", true, false)
  end)

  it("opens and closes the window, saying nothing", function()
    wow.slash("/bf")
    assert.is_true(ns.Window.frame:IsShown())
    wow.slash("/bf")
    assert.is_false(ns.Window.frame:IsShown())
    assert.are.same({}, wow.printed)
  end)

  it("prints the .toc's version for /bf version", function()
    wow.slash("/bf version")
    assert.are.same({ PREFIX .. "version " .. wow.readToc().Version .. "." }, wow.printed)
  end)

  it("shows and hides the minimap button for /bf minimap", function()
    local shown = ns.Minimap.IsShown()
    wow.slash("/bf minimap")
    assert.are.equal(not shown, ns.Minimap.IsShown())
    wow.slash("/bf minimap")
    assert.are.equal(shown, ns.Minimap.IsShown())
  end)

  it("lists the commands, /bf testdrop among them, for one it doesn't know, /bf toolkit included", function()
    wow.slash("/bf nonsense")
    assert.are.equal(1, #wow.printed)
    for _, command in ipairs({ "/bf version", "/bf minimap", "/bf log", "/bf practice", "/bf testdrop" }) do
      assert.is_truthy(wow.printed[1]:find(command, 1, true), command)
    end
    assert.is_nil(wow.printed[1]:find("toolkit", 1, true))
    wow.slash("/bf toolkit")
    assert.are.same({ wow.printed[1], wow.printed[1] }, wow.printed)
  end)

  describe("testdrop", function()
    it("opens a Test drop in practice mode", function()
      wow.slash("/bf practice")
      wow.printed = {}
      wow.slash("/bf testdrop")
      assert.is_true(ns.TestDrop.IsOpen())
      assert.are.same({}, wow.printed)
    end)

    it("opens none with practice mode off, and says to turn it on", function()
      wow.slash("/bf testdrop")
      assert.is_false(ns.TestDrop.IsOpen())
      assert.are.same({ PREFIX .. "Test drop needs practice mode: type /bf practice first." }, wow.printed)
    end)

    it("leaves the game's own open loot window to TestDrop's own line, with no second", function()
      wow.slash("/bf practice")
      wow.printed = {}
      wow.state.loot = { { link = "|cffa335ee|Hitem:100::::::::60|h[Choker]|h|r", quality = 4 } }
      wow.slash("/bf testdrop")
      assert.is_false(ns.TestDrop.IsOpen())
      assert.are.same({ PREFIX .. "Close the game's loot window first." }, wow.printed)
    end)
  end)
end)

describe("the player's full name (#183)", function()
  local ns

  before_each(function()
    ns = wow.start()
    wow.state.player = "Konvett Bureaucrat"
  end)

  it("is joined from UnitName's two values, as Forever gives them", function()
    assert.are.same({ "Konvett", "Bureaucrat" }, { UnitName("player") })
    assert.are.equal("Konvett Bureaucrat", ns.PlayerName())
  end)

  it("joins other units' names the same way", function()
    wow.state.group = { "Konvett Bureaucrat", "Ana Vale" }
    assert.are.equal("Ana Vale", ns.UnitName("party1"))
    assert.is_nil(ns.UnitName("party2"))
  end)

  it("falls back to GetUnitName when UnitName gives no second value", function()
    _G.UnitName = function() return "Konvett" end
    assert.are.equal("Konvett Bureaucrat", ns.PlayerName())
  end)

  it("is the first name alone when nothing knows more", function()
    _G.UnitName = function() return "Konvett" end
    _G.GetUnitName = function() return "Konvett" end
    assert.are.equal("Konvett", ns.PlayerName())
  end)

  it("follows a change of character", function()
    assert.are.equal("Konvett Bureaucrat", ns.PlayerName())
    wow.state.player = "Ana Vale"
    assert.are.equal("Ana Vale", ns.PlayerName())
  end)

  it("knows the player by full name or by first name alone, and nobody else", function()
    assert.is_true(ns.IsPlayer("Konvett Bureaucrat"))
    assert.is_true(ns.IsPlayer("Konvett"))
    assert.is_false(ns.IsPlayer("Konvett Other"))
    assert.is_false(ns.IsPlayer("Konv"))
    assert.is_false(ns.IsPlayer(nil))
  end)

  it("keeps a last name when the realm is stripped from a name", function()
    assert.are.equal("Konvett Bureaucrat", ns.Rules.Bare("Konvett Bureaucrat-Forever"))
    assert.are.equal("Konvett Bureaucrat", ns.Rules.Bare("Konvett Bureaucrat"))
  end)
end)
