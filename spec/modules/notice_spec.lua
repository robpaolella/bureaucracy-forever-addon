-- luacheck: max line length 130
local wow = require("spec.support.wow")

local URL = "https://github.com/robpaolella/bureaucracy-forever-addon/releases/latest"

local function tree(id, addon)
  return {
    formatVersion = 1, raid = id, code = "S" .. id:sub(-5):upper(), env = "staging", name = "Molten Core",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = addon, bosses = {}, awards = {}, reserves = {},
  }
end

local function deepCopy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = deepCopy(v) end
  return out
end

-- What the notice on screen shows: { title, text, note, copy, label, hint, actions (words) }, or nil.
local function drawn(N)
  local n = N.notice
  if not (N.frame:IsShown() and n and n:IsShown()) then return nil end
  local actions = {}
  for i, b in ipairs(n.actions) do actions[i] = b.text:GetText() end
  return { title = n.title:GetText(), text = n.text:GetText(), note = n.note and n.note.text:GetText(),
    copy = n.copy and n.copy:GetText(), label = n.copy and n.copy.label and n.copy.label:GetText(),
    hint = n.copy and n.copy.note:GetText(), actions = actions }
end

local function press(N, words)
  for _, b in ipairs(N.notice.actions) do
    if b.text:GetText() == words then return wow.click(function() b.scripts.OnClick(b) end) end
  end
  error("no action " .. words)
end

describe("the update notice", function()
  local ns, N

  before_each(function()
    ns = wow.start()
    N = ns.Notice
  end)

  local function load(version, id, origin)
    local snapshot = assert(ns.Snapshot.Validate(
      tree(id or "raid00001", { version = version, url = URL }), ns.version))
    ns.Raids.Load(snapshot, origin or "pasted")
  end

  it("is design A's update-notice: its title, words, the address to copy and OK", function()
    load("1.3.0")
    assert.are.same({ title = "A newer version is out",
      text = "Version 1.3.0 of the add-on is out; you have 0.0.0-dev. Download it from the page below and "
        .. "install it after the raid.",
      copy = URL, hint = "Press Ctrl+C to copy the address.", actions = { "OK" } },
      drawn(N))
    assert.are.equal("copy", N.notice.copy.state)
    assert.is_true(N.notice.copy.focused)
    assert.is_true(N.notice.copy.highlighted)
    assert.are.equal("primary", N.notice.actions[1].kind)
    assert.are.equal(420, N.notice:GetWidth())
  end)

  it("puts the address back when it is typed in", function()
    load("1.3.0")
    local copy = N.notice.copy
    copy:SetText("changed")
    copy.scripts.OnTextChanged(copy, true)
    assert.equals(URL, copy:GetText())
  end)

  it("shows nothing for the same version, an older one or an unreadable one", function()
    for _, version in ipairs({ "0.0.0", "0.0.0-dev", "garbage", "" }) do
      load(version)
    end
    assert.is_nil(drawn(N))
  end)

  it("shows nothing when the snapshot is loaded from the inbox with no newer version", function()
    ns.Raids.ReplaceInbox({ assert(ns.Snapshot.Validate(tree("raid00001", { version = "0.0.0", url = URL }),
      ns.version)) })
    assert.is_nil(drawn(N))
  end)

  it("shows for a snapshot from the inbox", function()
    ns.Raids.ReplaceInbox({ assert(ns.Snapshot.Validate(tree("raid00001", { version = "2.0.0", url = URL }),
      ns.version)) })
    assert.matches("Version 2.0.0 of", drawn(N).text, 1, true)
  end)

  it("shows for a pasted snapshot", function()
    ns.Selection.Paste("BFSNAP1:1/1:{ formatVersion = 1, raid = \"raid00002\", code = \"S00002\", "
      .. "env = \"staging\", name = \"Onyxia\", startsAt = 1792000000, durationMin = 120, "
      .. "generated = 1791990000, addon = { version = \"1.0.0\", url = \"" .. URL .. "\" }, "
      .. "bosses = {}, reserves = {}, awards = {} }")
    assert.matches("Version 1.0.0 of", drawn(N).text, 1, true)
  end)

  it("closes with OK and stays closed for the same version", function()
    load("1.3.0")
    press(N, "OK")
    assert.is_nil(drawn(N))
    assert.is_false(N.frame:IsShown())
    load("1.3.0", "raid00002")
    load("1.2.0", "raid00003")
    assert.is_nil(drawn(N))
  end)

  it("closes with the close mark", function()
    load("1.3.0")
    N.notice.close.scripts.OnClick(N.notice.close)
    assert.is_nil(drawn(N))
    assert.is_nil(N.Shown())
  end)

  it("shows again for a still newer version", function()
    load("1.3.0")
    press(N, "OK")
    load("1.4.0", "raid00002")
    assert.matches("1.4.0", drawn(N).text, 1, true)
  end)

  it("shows again at the next login", function()
    load("1.3.0")
    ns = wow.start()
    N = ns.Notice
    load("1.3.0")
    assert.is_not_nil(drawn(N))
  end)

  it("closes with Escape: its frame is listed and hiding it closes the notice", function()
    load("1.3.0")
    local found = false
    for _, name in ipairs(UISpecialFrames) do
      if name == "BureaucracyForeverNotice" then found = true end
    end
    assert.is_true(found)
    N.frame:Hide()
    assert.is_nil(N.Shown())
    assert.is_false(N.notice:IsShown())
  end)

  it("says Install it after the raid when the snapshot gives no address", function()
    N.CheckUpdate({ version = "9.0.0" })
    local d = drawn(N)
    assert.are.equal("Version 9.0.0 of the add-on is out; you have 0.0.0-dev. Install it after the raid.", d.text)
    assert.is_nil(d.copy)
  end)

  describe("in a boss fight", function()
    it("waits until the fight ends, then shows once", function()
      wow.bossFight(true)
      load("1.3.0")
      assert.is_nil(drawn(N))
      assert.is_not_nil(N.Pending())
      wow.bossFight(false)
      assert.is_not_nil(drawn(N))
      assert.is_nil(N.Pending())
      press(N, "OK")
      wow.fire("ENCOUNTER_END", 1, "Boss", 0, 5, 1)
      assert.is_nil(drawn(N))
    end)

    it("shows only the newest version raised during the fight", function()
      wow.bossFight(true)
      load("1.3.0")
      load("1.4.0", "raid00002")
      wow.bossFight(false)
      assert.matches("1.4.0", drawn(N).text, 1, true)
      press(N, "OK")
      assert.is_nil(drawn(N))
    end)

    it("holds a same-key replacement of the notice on screen until the fight ends", function()
      N.Raise("a", { title = "A", text = "before" })
      wow.bossFight(true)
      N.Raise("a", { title = "A", text = "during" })
      assert.are.equal("before", drawn(N).text)
      assert.are.same({ showing = "a", held = "a" }, N.State())
      wow.bossFight(false)
      assert.are.equal("during", drawn(N).text)
      assert.are.same({ showing = "a" }, N.State())
      press(N, "OK")
      assert.is_nil(drawn(N))
    end)

    it("shows nothing at the end of a fight when none is waiting", function()
      wow.bossFight(true)
      wow.bossFight(false)
      assert.is_nil(drawn(N))
    end)
  end)

  describe("the shared notice", function()
    it("draws a notice with its own actions and runs the clicked one's action after closing", function()
      local ran
      N.Raise("handover", { title = "Title", text = "More.",
        actions = { { words = "OK" }, { words = "Go", primary = true, onClick = function()
          ran = N.notice:IsShown()
        end } } })
      assert.are.same({ "OK", "Go" }, drawn(N).actions)
      press(N, "Go")
      assert.is_false(ran)
      assert.is_nil(drawn(N))
    end)

    it("draws a red note under the text and a wider notice when asked", function()
      N.Raise("reload", { title = "Reserves have locked", text = "Reload to load the final list.",
        note = "Not reloaded: you're in combat. Reload once it ends.", width = ns.Kit.NOTICE_WIDE,
        actions = { { words = "Later" }, { words = "Reload", primary = true } } })
      assert.are.equal("Not reloaded: you're in combat. Reload once it ends.", drawn(N).note)
      assert.are.equal("stop", N.notice.note.tone)
      assert.are.equal(640, N.notice:GetWidth())
    end)

    it("shows a second notice once the first is closed, not over it", function()
      N.Raise("a", { title = "A", text = "a" })
      N.Raise("b", { title = "B", text = "b" })
      assert.are.equal("A", drawn(N).title)
      assert.are.same({ showing = "a", held = "b" }, N.State())
      press(N, "OK")
      assert.are.equal("B", drawn(N).title)
      press(N, "OK")
      assert.is_nil(drawn(N))
    end)

    it("replaces the notice on screen with a later one of the same key", function()
      N.Raise("a", { title = "A", text = "first" })
      local first = N.notice
      N.Raise("a", { title = "A", text = "second" })
      assert.is_false(first:IsShown())
      assert.are.equal("second", drawn(N).text)
      press(N, "OK")
      assert.is_nil(drawn(N))
    end)

    it("drops a notice whose onShow declines when its turn comes, and shows the next", function()
      N.Raise("a", { title = "A", text = "a" })
      N.Raise("b", { title = "B", text = "b", onShow = function() return false end })
      N.Raise("c", { title = "C", text = "c" })
      press(N, "OK")
      assert.are.equal("C", drawn(N).title)
      assert.are.same({ showing = "c" }, N.State())
    end)

    it("draws the view onShow gives in place of the one raised", function()
      N.Raise("a", { title = "A", text = "a", onShow = function() return { title = "Now", text = "now" } end })
      assert.are.equal("Now", drawn(N).title)
    end)

    it("withdraws a notice by its key, shown or waiting, and shows the next", function()
      N.Raise("a", { title = "A", text = "a" })
      N.Raise("b", { title = "B", text = "b" })
      N.Raise("c", { title = "C", text = "c" })
      N.Withdraw("b")
      assert.are.same({ showing = "a", held = "c" }, N.State())
      N.Withdraw("a")
      assert.are.equal("C", drawn(N).title)
      N.Withdraw("nothing")
      assert.are.equal("C", drawn(N).title)
    end)
  end)
end)

describe("the loot master handover notice", function()
  local ns, N
  local ME = "Masterlooter"

  local function masterIs(index) -- raid index of the loot master; 0 is the player
    wow.state.lootMethod = { "master", index == 0 and 0 or nil, index }
    wow.fire("PARTY_LOOT_METHOD_CHANGED")
  end

  before_each(function()
    ns = wow.start()
    N = ns.Notice
    wow.state.group = { ME, "Corwin Ashdown", "Other" }
    wow.state.groupIsRaid = true
    wow.state.lootMethod = { "master", nil, 2 }
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
  end)

  local function addAwards(n)
    local snapshot = assert(ns.Snapshot.Validate({
      formatVersion = 1, raid = "raid00001", code = "SRAID1", env = "staging", name = "Hyjal Summit",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.0.0", url = URL }, bosses = {},
      awards = {}, reserves = {},
    }, ns.version))
    ns.Raids.Load(snapshot, "pasted")
    ns.db.activeRaid = "raid00001"
    ns.db.awards = { raid00001 = {} }
    for i = 1, n do ns.db.awards.raid00001[i] = { char = "X" } end
  end

  it("is design B's notice-handover: the previous loot master, the awards for the raid, OK and Open Loot",
    function()
      addAwards(9)
      masterIs(0)
      assert.are.same({ title = "You're now the loot master",
        text = "Corwin Ashdown's 9 awards for Hyjal Summit are loaded as history. Your add-on now hands out "
          .. "and records awards, and other officers' and Raid Leads' add-ons follow you. Items Corwin still holds stay on "
          .. "their To trade list.", actions = { "OK", "Open Loot" } }, drawn(N))
      assert.are.same({ "secondary", "primary" }, { N.notice.actions[1].kind, N.notice.actions[2].kind })
    end)

  it("reads 0 with no raid selected, and 1 award in the singular", function()
    masterIs(0)
    assert.matches("^Corwin Ashdown's 0 awards are loaded as history%.", drawn(N).text)
    press(N, "OK")
    wow.state.lootMethod = { "master", nil, 2 }
    wow.fire("PARTY_LOOT_METHOD_CHANGED")
    addAwards(1)
    masterIs(0)
    assert.matches("^Corwin Ashdown's 1 award for Hyjal Summit is loaded", drawn(N).text)
  end)

  it("shows nothing for a change to someone else", function()
    wow.state.lootMethod = { "master", nil, 3 }
    wow.fire("PARTY_LOOT_METHOD_CHANGED")
    assert.is_nil(drawn(N))
  end)

  it("shows nothing when no loot master was seen before", function()
    wow.state.lootMethod = { "group", 0, 0 }
    ns = wow.start()
    wow.state.group = { ME, "Corwin Ashdown" }
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    masterIs(0)
    assert.is_nil(drawn(ns.Notice))
  end)

  it("Open Loot opens the closed window at Loot and closes the notice; OK closes it", function()
    masterIs(0)
    assert.is_false(ns.Window.frame ~= nil and ns.Window.frame:IsShown())
    press(N, "Open Loot")
    assert.is_nil(drawn(N))
    assert.is_true(ns.Window.frame:IsShown())
    assert.equals("loot", ns.Window.Section())
    masterIs(2)
    masterIs(0)
    press(N, "OK")
    assert.is_nil(drawn(N))
  end)

  it("Open Loot selects Loot in a window already open on another section", function()
    ns.Window.Open("settings")
    masterIs(0)
    press(N, "Open Loot")
    assert.is_true(ns.Window.frame:IsShown())
    assert.equals("loot", ns.Window.Section())
  end)

  it("names the awards and opens Loot through the window", function()
    addAwards(2)
    -- The game makes the player loot master (other modules hear it too), then the notice is read.
    wow.state.lootMethod = { "master", 0, 0 }
    N.Handover("Corwin Ashdown")
    assert.matches("^Corwin Ashdown's 2 awards", drawn(N).text)
    local opened = {}
    local open = ns.Window.Open
    finally(function() ns.Window.Open = open end)
    ns.Window.Open = function(key) opened[#opened + 1] = key end
    press(N, "Open Loot")
    assert.are.same({ "loot" }, opened)
    assert.is_nil(drawn(N))
  end)

  it("still shows after a /reload, since the first look at the world seeds the memory", function()
    ns = wow.start()
    N = ns.Notice
    wow.state.group = { ME, "Corwin Ashdown" }
    wow.state.groupIsRaid = true
    wow.state.lootMethod = { "master", nil, 2 }
    wow.fire("PLAYER_ENTERING_WORLD", false, true)
    masterIs(0)
    assert.is_not_nil(drawn(N))
  end)

  it("keeps the last loot master when master loot goes off and on", function()
    wow.state.lootMethod = { "group", 0, 0 }
    wow.fire("PARTY_LOOT_METHOD_CHANGED")
    masterIs(0)
    assert.matches("^Corwin Ashdown's", drawn(N).text)
  end)

  it("forgets the previous loot master on leaving the group", function()
    wow.state.group = {}
    wow.fire("GROUP_ROSTER_UPDATE")
    wow.state.group = { ME, "Other" }
    wow.state.lootMethod = { "group", 0, 0 }
    wow.fire("GROUP_ROSTER_UPDATE")
    masterIs(0)
    assert.is_nil(drawn(N))
  end)

  it("waits for the end of a boss fight, and the pop-up stays", function()
    wow.bossFight(true)
    wow.openLoot({ { link = "|cffa335ee|Hitem:1:::::::::::::|h[Choker]|h|r", name = "Choker", quality = 4,
      quantity = 1, candidates = { ME } } })
    masterIs(0)
    assert.is_nil(drawn(N))
    assert.is_table(ns.Popup.Build())
    assert.equals("handover", N.Pending().key)
    wow.bossFight(false)
    assert.is_not_nil(drawn(N))
    assert.equals("handover", N.Shown().key)
    assert.is_table(ns.Popup.Build())
  end)
end)

describe("the notice that the selected raid has left the list", function()
  local function inbox(raids)
    local list = {}
    for i, id in ipairs(raids) do
      local snapshot = tree(id, { version = "0.0.0", url = URL })
      snapshot.name = "Hyjal Summit"
      snapshot.instance = 534
      list[i] = { snapshot = snapshot }
    end
    return { formatVersion = 1, written = 1791999940, raids = list }
  end

  -- A session with raid00001 from the helper chosen and awards made in it, then a login whose inbox
  -- no longer lists it.
  local function leaves(awards, hooks)
    local ns = wow.start({ inbox = inbox({ "raid00001", "raid00002" }) })
    assert(ns.Selection.ChooseRaid("raid00001"))
    ns.db.awards = { raid00001 = {} }
    for i = 1, awards do ns.db.awards.raid00001[i] = { char = "X" } end
    local saved = deepCopy(ns.db)
    if hooks then hooks() end
    return wow.start({ inbox = inbox({ "raid00002" }), saved = { BureaucracyForeverDB = saved } })
  end

  it("is design B's notice-gone at login, with Later and Choose a raid", function()
    local ns = leaves(9)
    local name = ns.Sync.GoneName(ns.Selection.Gone())
    assert.are.same({ title = name .. " has left the list",
      text = "The raid this group was set to is no longer on the helper's list (it may have been cancelled "
        .. "or moved on the site). Its 9 awards stay saved and are still sent to the site.",
      actions = { "Later", "Choose a raid" } }, drawn(ns.Notice))
    assert.equals("gone", ns.Notice.Shown().key)
  end)

  it("words one award and none", function()
    local ns = leaves(1)
    assert.matches("Its 1 award stays saved and is still sent to the site%.$", drawn(ns.Notice).text)
    ns = leaves(0)
    assert.matches("It had no awards%.$", drawn(ns.Notice).text)
  end)

  it("Choose a raid opens the raid question for a raid still loaded; Later only closes it", function()
    local ns = leaves(2)
    local asked = 0
    ns.StartQuestion.AskGone = function() asked = asked + 1 end
    press(ns.Notice, "Choose a raid")
    assert.equals(1, asked)
    assert.is_nil(drawn(ns.Notice))
    ns.Notice.Gone(ns.Selection.Gone())
    press(ns.Notice, "Later")
    assert.equals(1, asked)
    assert.is_nil(drawn(ns.Notice))
  end)

  it("shows nothing at a login after the one it left in", function()
    local ns = leaves(1)
    local saved = deepCopy(ns.db)
    ns = wow.start({ inbox = inbox({ "raid00002" }), saved = { BureaucracyForeverDB = saved } })
    assert.is_nil(drawn(ns.Notice))
  end)

  it("waits through a boss fight", function()
    local ns = leaves(1)
    ns.Notice.frame:Hide()
    wow.bossFight(true)
    ns.Notice.Gone(ns.Selection.Gone())
    assert.is_nil(drawn(ns.Notice))
    assert.equals("gone", ns.Notice.Pending().key)
    wow.bossFight(false)
    assert.equals("gone", ns.Notice.Shown().key)
  end)
end)

describe("the update notice at login", function()
  local function inboxWith(version)
    local snapshot = tree("raid00001", { version = version, url = URL })
    snapshot.instance = 409
    return { formatVersion = 1, written = 1791999940, raids = { { snapshot = snapshot } } }
  end

  it("shows when the inbox's raid names a newer version, though the inbox loads before the add-on", function()
    local ns = wow.start({ inbox = inboxWith("9.0.0") })
    local N = ns.Notice
    assert.equals("update", N.Shown().key)
    assert.matches("Version 9.0.0 of", drawn(N).text, 1, true)
    assert.equals(URL, drawn(N).copy)
    assert.is_nil(N.Pending())
  end)

  it("stays held through a fight that begins before the add-on has loaded, then shows once", function()
    -- The fight starts as the inbox is read, which is before the notice's own handler runs.
    local real = inboxWith("9.0.0")
    local fought = false
    local file = setmetatable({}, { __index = function(_, key)
      if not fought then
        fought = true
        wow.fire("ENCOUNTER_START", 1, "Boss", 0, 5)
      end
      return real[key]
    end })
    local ns = wow.start({ inbox = file })
    local N = ns.Notice
    assert.is_true(fought)
    assert.is_nil(N.Shown())
    assert.is_nil(drawn(N))
    assert.equals("update", N.Pending().key)
    wow.bossFight(false)
    assert.equals("update", N.Shown().key)
    assert.is_not_nil(drawn(N))
    assert.is_nil(N.Pending())
  end)

  it("does not raise a second notice for the same version from a pasted snapshot", function()
    local ns = wow.start({ inbox = inboxWith("9.0.0") })
    local N = ns.Notice
    N.frame:Hide()
    local snapshot = assert(ns.Snapshot.Validate(
      tree("raid00002", { version = "9.0.0", url = URL }), ns.version))
    ns.Raids.Load(snapshot, "pasted")
    assert.is_nil(drawn(N))
    assert.is_nil(N.Pending())
  end)
end)

describe("the notice's decisions as data (no frames read)", function()
  local ns, N

  before_each(function()
    ns = wow.start()
    N = ns.Notice
  end)

  it("adds an OK to a view with no actions, leaving the raised view alone", function()
    local raised = { title = "Hello", text = "x" }
    local view = N.Drawable(raised)
    assert.are.same({ { words = "OK" } }, view.actions)
    assert.are.equal("Hello", view.title)
    assert.is_nil(raised.actions)
  end)

  it("keeps the actions a view has", function()
    local actions = { { words = "OK" } }
    assert.are.equal(actions, N.Drawable({ title = "x", actions = actions }).actions)
  end)

  it("says which notice is showing and which is held", function()
    assert.are.same({}, N.State())
    N.Raise("a", { title = "A" })
    assert.are.same({ showing = "a" }, N.State())
    wow.bossFight(true)
    N.Raise("b", { title = "B" })
    assert.are.same({ showing = "a", held = "b" }, N.State())
    N.Shown().frame:Hide()
    assert.are.same({ held = "b" }, N.State())
    wow.bossFight(false)
    assert.are.same({ showing = "b" }, N.State())
  end)

  it("replaces a held notice with a later one of the same key", function()
    wow.bossFight(true)
    N.Raise("update", { title = "first" })
    N.Raise("update", { title = "second" })
    assert.are.same({ held = "update" }, N.State())
    assert.are.equal("second", N.Pending().view.title)
  end)

  it("gives the view to draw for the showing or held key, and nothing for another", function()
    N.Raise("a", { title = "A" })
    wow.bossFight(true)
    N.Raise("b", { title = "B", actions = { { words = "Later" } } })
    assert.are.same({ { words = "OK" } }, N.View("a").actions)
    assert.are.equal("B", N.View("b").title)
    assert.are.same({ { words = "Later" } }, N.View("b").actions)
    assert.is_nil(N.View("c"))
  end)

  it("builds the update notice as a view with the address to copy and OK", function()
    N.CheckUpdate({ version = "9.0.0", url = "https://example.invalid/a" })
    local view = N.View("update")
    assert.are.same({ text = "https://example.invalid/a", hint = "Press Ctrl+C to copy the address." }, view.copy)
    assert.are.equal("A newer version is out", view.title)
    assert.are.same({ "OK" }, { view.actions[1].words })
  end)

  it("words a member's update notice as design C does, once per version", function()
    N.CheckMasterUpdate("Rae Quill", "9.0.0", "https://example.invalid/a")
    local view = N.View("update")
    assert.are.equal("A newer version is out", view.title)
    assert.are.equal("The loot master, Rae Quill, has version 9.0.0 of the add-on; you have 0.0.0-dev. "
      .. "Download it from the page below and install it after the raid.", view.text)
    assert.are.equal("https://example.invalid/a", view.copy.text)
    assert.are.equal("Download page", view.copy.label)
    N.Shown().frame:Hide()
    N.CheckMasterUpdate("Rae Quill", "9.0.0", "https://example.invalid/a")
    assert.is_nil(N.Shown())
  end)

  it("draws the member's notice with Download page over the address (design C), and design A's without", function()
    N.CheckMasterUpdate("Rae Quill", "9.0.0", "https://example.invalid/a")
    assert.are.equal("DOWNLOAD PAGE", drawn(N).label)
    N.Shown().frame:Hide()
    N.CheckUpdate({ version = "9.1.0", url = "https://example.invalid/a" })
    assert.is_nil(drawn(N).label)
    assert.is_nil(N.notice.copy.label)
    assert.are.equal("https://example.invalid/a", drawn(N).copy)
  end)

  it("builds the handover notice with OK and Open Loot", function()
    N.Handover("Zoé Brûlé")
    local view = N.View("handover")
    assert.are.same({ "OK", "Open Loot" }, { view.actions[1].words, view.actions[2].words })
    assert.matches("Zoé Brûlé's 0 awards are loaded as history", view.text, 1, true)
    assert.matches("Items Zoé still holds", view.text, 1, true)
  end)
end)

describe("the master loot reminder", function()
  local ns, N
  local ME = "Master Looter"

  local function loadRaid(officers)
    local snapshot = assert(ns.Snapshot.Validate({
      formatVersion = 1, raid = "raid00001", code = "SRAID1", env = "staging", name = "Hyjal Summit",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.0.0", url = URL }, bosses = {}, awards = {}, reserves = {},
      officers = officers,
    }, ns.version))
    ns.Raids.Load(snapshot, "pasted")
  end

  local function methodIs(method)
    wow.state.lootMethod = { method, 0, 0 }
    wow.fire("PARTY_LOOT_METHOD_CHANGED")
  end

  before_each(function()
    ns = wow.start()
    N = ns.Notice
    wow.state.player = ME
    wow.state.group = { ME, "Corwin Ashdown", "Other" }
    wow.state.groupIsRaid = true
    wow.state.leader = true
    wow.state.lootMethod = { "master", 0, 0 }
    loadRaid()
    ns.Selection.ChooseRaid("raid00001")
    wow.state.lootMethod = { "group", 0, 0 } -- off, with no event: the tests say when it is noticed
  end)

  it("is raised when the raid question's Start chooses a raid with master loot off", function()
    ns.db.activeRaid, ns.db.activeBy = nil, nil
    ns.Sync.Choose("raid00001")
    local n = drawn(N)
    assert.equals("Master loot is off", n.title)
    assert.equals("Turn it on so the add-on can hand out loot.", n.text)
    assert.same({ "Later", "Turn on master loot" }, n.actions)
  end)

  it("is raised on entering the instance of a guild run", function()
    wow.state.instance = { name = "Hyjal Summit", type = "raid", id = 534 }
    wow.fire("PLAYER_ENTERING_WORLD", false, false)
    wow.advance(6)
    assert.equals("masterloot", N.Shown().key)
  end)

  it("is raised when the loot method changes away from master loot, once per switch", function()
    methodIs("master")
    assert.is_nil(drawn(N))
    methodIs("group")
    assert.equals("masterloot", N.Shown().key)
    press(N, "Later")
    methodIs("group")
    assert.is_nil(drawn(N))
    methodIs("master")
    methodIs("group")
    assert.equals("masterloot", N.Shown().key)
  end)

  it("is not raised with master loot on, in a quiet run, with no raid, in practice or in members' mode", function()
    methodIs("master")
    assert.is_nil(drawn(N))
    methodIs("group")
    press(N, "Later")
    ns.Selection.ChooseOff()
    methodIs("master"); methodIs("group")
    assert.is_nil(drawn(N))
    ns.db.activeRaid, ns.db.activeBy = nil, nil
    methodIs("master"); methodIs("group")
    assert.is_nil(drawn(N))
    ns.Selection.ChooseRaid("raid00001")
    ns.db.practice = true
    methodIs("master"); methodIs("group")
    assert.is_nil(drawn(N))
    ns.db.practice = false
    ns.Raids.Remove("raid00001", true)
    methodIs("master"); methodIs("group")
    assert.is_nil(drawn(N))
  end)

  it("is taken down when the run becomes quiet, practice mode starts or the raid goes", function()
    methodIs("group")
    assert.equals("masterloot", N.Shown().key)
    ns.Sync.Choose("off")
    assert.is_nil(N.Shown())
    ns.Sync.Choose("raid00001")
    assert.equals("masterloot", N.Shown().key)
    ns.SetPractice(true)
    assert.is_nil(N.Shown())
    ns.SetPractice(false)
    assert.equals("masterloot", N.Shown().key)
    ns.Raids.Remove("raid00001", true)
    assert.is_nil(N.Shown())
  end)

  it("is not raised outside a group", function()
    wow.state.group, wow.state.groupIsRaid = { ME }, false
    methodIs("group")
    assert.is_nil(drawn(N))
  end)

  it("lets the leader turn it on with the player as loot master, and goes once master loot is on", function()
    methodIs("group")
    press(N, "Turn on master loot")
    assert.same({ { "master", ME } }, wow.lootSets)
    assert.is_nil(drawn(N))
    assert.is_nil(N.Shown())
  end)

  it("keeps the notice with a red note when the game refuses", function()
    wow.state.lootSetRefused = true
    methodIs("group")
    press(N, "Turn on master loot")
    wow.advance(2)
    local n = drawn(N)
    assert.equals("The game wouldn't change it. Open the loot settings and set Master Loot.", n.note)
  end)

  it("keeps the notice with the note when the game has no setter", function()
    rawset(C_PartyInfo, "SetLootMethod", nil)
    methodIs("group")
    press(N, "Turn on master loot")
    assert.equals("The game wouldn't change it. Open the loot settings and set Master Loot.", drawn(N).note)
  end)

  it("asks the group leader, with OK only, of another officer", function()
    wow.state.leader = false
    wow.state.groupLeader = "Corwin Ashdown"
    ns.Raids.Remove("raid00001", true)
    loadRaid({ ME })
    ns.Selection.ChooseRaid("raid00001")
    methodIs("group")
    local n = drawn(N)
    assert.equals("Turn it on so the add-on can hand out loot. Ask the group leader to turn it on.", n.text)
    assert.same({ "OK" }, n.actions)
  end)

  it("is not shown to someone who is neither leader nor officer", function()
    wow.state.leader = false
    ns.Raids.Remove("raid00001", true)
    loadRaid({ "Someone Else" })
    ns.Selection.ChooseRaid("raid00001")
    methodIs("group")
    assert.is_nil(drawn(N))
  end)

  it("waits for the end of a boss fight", function()
    wow.bossFight(true)
    methodIs("group")
    assert.is_nil(drawn(N))
    assert.equals("masterloot", N.Pending().key)
    wow.bossFight(false)
    assert.equals("masterloot", N.Shown().key)
  end)

  it("is taken down when master loot comes on by other means", function()
    methodIs("group")
    assert.is_not_nil(drawn(N))
    methodIs("master")
    assert.is_nil(N.Shown())
  end)
end)
