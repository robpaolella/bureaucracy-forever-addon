-- luacheck: max line length 130
local wow = require("spec.support.wow")

local NOW = 1792000000 -- the stand-in's clock at start
local LOCK = NOW - 600 -- past the 2-minute grace at the start
local MADE = NOW - 7000 -- a copy made before the lock

local function clock(at) return os.date("%H:%M", at) end

-- A raid snapshot locked at LOCK, starting in an hour; fields override the rest (false removes one).
local function tree(id, fields)
  local t = {
    formatVersion = 1, raid = id, code = "S" .. id:sub(-5):upper(), env = "staging",
    name = "Hyjal Summit", startsAt = NOW + 3600, durationMin = 240, instance = 534,
    generated = MADE, reservesLockAt = LOCK,
    addon = { version = "0.0.0", url = "https://example.invalid/addon" },
    bosses = {}, reserves = {}, awards = {},
  }
  for k, v in pairs(fields or {}) do
    if v == false then t[k] = nil else t[k] = v end
  end
  return t
end

-- The helper's inbox holding these snapshots.
local function inbox(...)
  local raids = {}
  for i, snapshot in ipairs({ ... }) do raids[i] = { snapshot = snapshot } end
  return { formatVersion = 1, written = NOW - 60, raids = raids }
end

local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[copy(k)] = copy(v) end
  return out
end

-- A /reload, or a later login, keeping the saved data, with the helper's file as given (nil: no helper).
local function reload(ns, file)
  return wow.start({ saved = { BureaucracyForeverDB = copy(ns.db) }, inbox = file })
end

-- What the notice on screen shows: { title, text, small, note, actions (words) }, or nil.
local function drawn(ns)
  local N = ns.Notice
  local n = N.notice
  if not (N.frame and N.frame:IsShown() and n and n:IsShown()) then return nil end
  local actions = {}
  for i, b in ipairs(n.actions) do actions[i] = b.text:GetText() end
  return { title = n.title:GetText(), text = n.text:GetText(), small = n.small and n.small:GetText(),
    note = n.note and n.note.text:GetText(), actions = actions }
end

local function press(ns, words)
  for _, b in ipairs(ns.Notice.notice.actions) do
    if b.text:GetText() == words then return wow.click(function() b.scripts.OnClick(b) end) end
  end
  error("no action " .. words)
end

-- Pastes a snapshot, with no helper.
local function paste(ns, snapshot)
  ns.Raids.Load(assert(ns.Snapshot.Validate(snapshot, ns.version)), "pasted")
end

local LOCK_TEXT = "Reserves for Hyjal Summit locked at " .. clock(LOCK) .. ". You loaded them at " .. clock(NOW) .. ". "
local PASTE_HYJAL = "On Hyjal Summit's raid page, choose Copy reserves and paste it in Settings, under Site connection."

describe("the reload prompts", function()
  describe("the lock", function()
    it("asks for a reload with the helper: design B's reload-lock", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001")) })
      assert.are.same({ title = "Reserves have locked", text = LOCK_TEXT .. "Reload to load the final list.",
        small = "Your drops and awards are kept through a reload.", actions = { "Later", "Reload" } }, drawn(ns))
      assert.equals("lock:raid00001", ns.Notice.Shown().key)
      assert.equals("primary", ns.Notice.notice.actions[2].kind)
    end)

    it("waits for the 2-minute grace after the lock, then asks while the game runs", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = NOW - 60 })) })
      assert.is_nil(drawn(ns))
      wow.state.time = NOW + 60
      wow.advance(30)
      assert.is_nil(drawn(ns))
      wow.state.time = NOW + 61
      wow.advance(30)
      assert.equals("Reserves have locked", drawn(ns).title)
    end)

    it("doesn't ask for a copy made at or after the lock, with no lock, or for a raid that has ended", function()
      local ended = { startsAt = NOW - 5 * 3600, reservesLockAt = NOW - 6 * 3600, generated = NOW - 7 * 3600 }
      for _, snapshot in ipairs({ tree("raid00001", { generated = LOCK }), tree("raid00001", { generated = LOCK + 30 }),
        tree("raid00001", { reservesLockAt = false }), tree("raid00001", ended) }) do
        local ns = wow.start({ inbox = inbox(snapshot) })
        assert.equals(1, #ns.Raids.Status())
        assert.is_nil(drawn(ns))
        assert.are.same({}, ns.ReloadPrompt.Due())
      end
    end)

    it("takes the notice down once a copy made after the lock loads", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001")) })
      assert.is_table(drawn(ns))
      paste(ns, tree("raid00001", { generated = LOCK + 10 }))
      assert.is_nil(drawn(ns))
      assert.are.same({}, ns.ReloadPrompt.Due())
    end)

    it("asks for a fresh paste with no helper: reload-lock-paste, with Open Settings and no Reload", function()
      local ns = wow.start()
      paste(ns, tree("raid00001"))
      assert.are.same({ title = "Reserves have locked", text = "Reserves for Hyjal Summit locked at " .. clock(LOCK)
        .. ". You pasted them at " .. clock(NOW) .. ". " .. PASTE_HYJAL, actions = { "Later", "Open Settings" } },
        drawn(ns))
    end)

    it("Open Settings opens the window at Settings, scrolled to the top", function()
      local ns = wow.start()
      paste(ns, tree("raid00001"))
      press(ns, "Open Settings")
      assert.is_nil(drawn(ns))
      assert.equals("settings", ns.Window.Section())
      assert.equals(0, ns.Settings.page.list.scroll:GetVerticalScroll())
    end)
  end)

  describe("nothing newer", function()
    local SAME = { title = "The final reserves haven't arrived",
      text = "You reloaded, but the helper still has Hyjal Summit's reserves from " .. clock(MADE)
        .. ", before they locked at " .. clock(LOCK) .. ". Check that the helper is running on your computer.",
      small = "Once it is, Reload from Settings, under Site connection.", actions = { "Later", "Open Settings" } }

    it("says the helper isn't sending after a reload that brought the same copy, and again after another", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001")) })
      assert.are.same({ raid00001 = MADE }, ns.db.lockAsked)
      ns = reload(ns, inbox(tree("raid00001")))
      assert.are.same(SAME, drawn(ns))
      assert.equals("same:raid00001", ns.Notice.Shown().key)
      ns = reload(ns, inbox(tree("raid00001")))
      assert.are.same(SAME, drawn(ns))
    end)

    it("is remembered when the prompt said to type /reload", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = NOW - 60 })) })
      ns.Reload.button = false
      wow.state.time = NOW + 61
      wow.advance(30)
      assert.are.same({ title = "Reserves have locked", text = "Reserves for Hyjal Summit locked at "
        .. clock(NOW - 60) .. ". You loaded them at " .. clock(NOW) .. ". Type /reload in chat to load the final list.",
        actions = { "Later" } }, drawn(ns))
      ns = reload(ns, inbox(tree("raid00001", { reservesLockAt = NOW - 60 })))
      wow.state.time = NOW + 61
      wow.advance(30)
      assert.equals("The final reserves haven't arrived", drawn(ns).title)
    end)

    it("a newer copy clears it: a copy still before the lock asks to reload again", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001")) })
      ns = reload(ns, inbox(tree("raid00001", { generated = MADE + 100 })))
      assert.equals("Reserves have locked", drawn(ns).title)
      assert.are.same({ raid00001 = MADE + 100 }, ns.db.lockAsked)
      ns = reload(ns, inbox(tree("raid00001", { generated = LOCK + 5 })))
      assert.is_nil(drawn(ns))
      assert.is_nil(ns.db.lockAsked)
    end)

    it("is kept for its own raid only", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001")) })
      ns = reload(ns, inbox(tree("raid00001"), tree("raid00002", { name = "Onyxia's Lair" })))
      assert.equals("same:raid00001", ns.Notice.Shown().key)
      press(ns, "Later")
      assert.equals("lock:raid00002", ns.Notice.Shown().key)
      assert.equals("Reserves have locked", drawn(ns).title)
    end)

    it("needs the helper: with none, it asks for a paste again", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001")) })
      ns = reload(ns, nil) -- the helper's copy stays loaded, but the helper didn't write this session
      assert.are.same({ title = "Reserves have locked", text = "Reserves for Hyjal Summit locked at " .. clock(LOCK)
        .. ". You loaded them at " .. clock(NOW) .. ". " .. PASTE_HYJAL, actions = { "Later", "Open Settings" } },
        drawn(ns))
    end)
  end)

  describe("another officer's raid", function()
    local function chosen(ns)
      assert(ns.Selection.Apply("SABCDE", NOW - 30, "Corwin Ashdown"))
    end

    it("asks for a reload with the helper: reload-other-raid", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = false })) })
      ns.db.raidInfo = { raid00009 = { code = "SABCDE", name = "Onyxia's Lair" } }
      chosen(ns)
      local view = drawn(ns)
      assert.are.same({ title = "Onyxia's Lair isn't loaded here", text = view.text, actions = { "Later", "Reload" } }, view)
      assert.matches("^|c%x+Corwin Ashdown|r set this group to Onyxia's Lair, but its reserves aren't in your add%-on%. "
        .. "Reload to load them from the helper%.$", view.text)
      assert.equals("other:SABCDE", ns.Notice.Shown().key)
    end)

    it("doesn't show the raid's code when its name isn't known (the conductor's decision)", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = false })) })
      chosen(ns)
      local view = drawn(ns)
      assert.equals("Their raid isn't loaded here", view.title)
      assert.matches("^|c%x+Corwin Ashdown|r set this group to a raid whose reserves aren't in your add%-on%. "
        .. "Reload to load them from the helper%.$", view.text)
      assert.are.same({ "Later", "Reload" }, view.actions)
      ns = wow.start()
      chosen(ns)
      view = drawn(ns)
      assert.matches("set this group to a raid whose reserves aren't in your add%-on%. On that raid's page on the "
        .. "site, choose Copy reserves and paste it in Settings, under Site connection%.$", view.text)
      assert.are.same({ "Later", "Open Settings" }, view.actions)
      assert.is_nil(view.text:find("SABCDE", 1, true))
    end)

    it("asks for a paste with no helper: reload-other-raid-paste, Open Settings and no Reload", function()
      local ns = wow.start()
      ns.db.raidInfo = { raid00009 = { code = "SABCDE", name = "Onyxia's Lair" } }
      chosen(ns)
      local view = drawn(ns)
      assert.are.same({ "Later", "Open Settings" }, view.actions)
      assert.matches("but its reserves aren't in your add%-on%. On Onyxia's Lair's raid page, choose Copy reserves "
        .. "and paste it in Settings, under Site connection%.$", view.text)
    end)

    it("says to type /reload with the button off", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = false })) })
      ns.Reload.button = false
      chosen(ns)
      assert.are.same({ "Later" }, drawn(ns).actions)
      assert.matches("Type /reload in chat to load them from the helper%.$", drawn(ns).text)
    end)

    it("goes once the raid loads, and doesn't ask for the player's own choice", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = false })) })
      chosen(ns)
      assert.is_table(drawn(ns))
      paste(ns, tree("raid00009", { code = "SABCDE", reservesLockAt = false }))
      assert.is_nil(drawn(ns))
      assert.are.same({}, ns.ReloadPrompt.Due())
      ns.Selection.Clear()
      wow.state.player = "Rae Quill"
      assert(ns.Selection.Apply("SZZZZZ", NOW, "Rae Quill"))
      assert.are.same({}, ns.ReloadPrompt.Due())
    end)
  end)

  describe("safe moments", function()
    it("a prompt due at an unsafe moment shows once it is safe", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = NOW - 60 })) })
      wow.combat(true)
      wow.state.time = NOW + 61
      wow.advance(30)
      assert.is_nil(drawn(ns))
      wow.combat(false)
      assert.equals("Reserves have locked", drawn(ns).title)
    end)

    it("waiting behind another notice, shows only at a safe moment once its turn comes", function()
      local ns = wow.start()
      ns.Notice.Raise("busy", { title = "Busy", text = "b" })
      paste(ns, tree("raid00001"))
      assert.equals("busy", ns.Notice.Shown().key)
      wow.combat(true)
      press(ns, "OK")
      assert.is_nil(drawn(ns))
      wow.combat(false)
      assert.equals("lock:raid00001", ns.Notice.Shown().key)
    end)

    it("waiting its turn, shows and remembers the copy loaded since, not the one it was raised for", function()
      local ns = wow.start()
      ns.Notice.Raise("busy", { title = "Busy", text = "b" })
      paste(ns, tree("raid00001"))
      assert.equals("lock:raid00001", ns.Notice.Pending().key)
      wow.state.time = NOW + 300
      paste(ns, tree("raid00001", { name = "Hyjal Summit Again", generated = MADE + 100 }))
      press(ns, "OK")
      assert.equals("Reserves for Hyjal Summit Again locked at " .. clock(LOCK) .. ". You pasted them at "
        .. clock(NOW + 300) .. ". On Hyjal Summit Again's raid page, choose Copy reserves and paste it in Settings, "
        .. "under Site connection.", drawn(ns).text)
      assert.are.same({ raid00001 = MADE + 100 }, ns.db.lockAsked)
    end)

    it("remembers the lock prompt only once it has shown", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = NOW - 60 })) })
      ns.Notice.Raise("busy", { title = "Busy", text = "b" })
      wow.state.time = NOW + 61
      wow.advance(30)
      assert.equals("lock:raid00001", ns.Notice.Pending().key)
      assert.is_nil(ns.db.lockAsked)
      ns = reload(ns, inbox(tree("raid00001", { reservesLockAt = NOW - 60 })))
      wow.state.time = NOW + 61
      wow.advance(30)
      assert.equals("Reserves have locked", drawn(ns).title)
    end)

    it("is held through a boss fight", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001", { reservesLockAt = NOW - 60 })) })
      wow.bossFight(true)
      wow.state.time = NOW + 61
      wow.advance(30)
      assert.is_nil(drawn(ns))
      wow.bossFight(false)
      assert.equals("Reserves have locked", drawn(ns).title)
    end)

    it("a click at an unsafe moment reloads nothing and says why; once safe it reloads", function()
      local ns = wow.start({ inbox = inbox(tree("raid00001")) })
      wow.reloads = 0
      wow.combat(true)
      press(ns, "Reload")
      assert.equals(0, wow.reloads)
      local view = drawn(ns)
      assert.equals("Not reloaded: you're in combat. Reload once it ends.", view.note)
      assert.equals(LOCK_TEXT .. "Reload to load the final list.", view.text)
      assert.are.same({ "Later", "Reload" }, view.actions)
      wow.combat(false)
      press(ns, "Reload")
      assert.equals(1, wow.reloads)
    end)

    it("with the button off says to type /reload, with no button", function()
      local ns = wow.start()
      ns.Reload.button = false
      local view = ns.ReloadPrompt.View({ kind = "lock", helper = true, name = "Hyjal Summit", lockAt = LOCK,
        loadedAt = NOW, origin = "inbox" })
      assert.equals(LOCK_TEXT .. "Type /reload in chat to load the final list.", view.text)
      assert.is_nil(view.small)
      assert.equals(1, #view.actions)
      assert.equals("Later", view.actions[1].words)
    end)
  end)

  describe("Later", function()
    it("silences that raid and reason for the session; another raid or reason still asks", function()
      local ns = wow.start()
      paste(ns, tree("raid00001"))
      press(ns, "Later")
      assert.is_nil(drawn(ns))
      wow.advance(60)
      assert.is_nil(drawn(ns))
      paste(ns, tree("raid00002", { name = "Onyxia's Lair" }))
      assert.equals("lock:raid00002", ns.Notice.Shown().key)
      press(ns, "Later")
      assert(ns.Selection.Apply("SABCDE", NOW, "Corwin Ashdown"))
      assert.equals("other:SABCDE", ns.Notice.Shown().key)
    end)

    it("a new session asks again", function()
      local ns = wow.start()
      paste(ns, tree("raid00001"))
      press(ns, "Later")
      ns = reload(ns, nil)
      assert.equals("lock:raid00001", ns.Notice.Shown().key)
    end)

    it("the close mark leaves it for the session too", function()
      local ns = wow.start()
      paste(ns, tree("raid00001"))
      local close = ns.Notice.notice.close
      wow.click(function() close.scripts.OnClick(close) end)
      wow.advance(60)
      assert.is_nil(drawn(ns))
    end)
  end)

  describe("the words", function()
    local function read(path)
      local f = assert(io.open(path))
      local text = f:read("*a")
      f:close()
      return (text:gsub("%*%*", ""):gsub("</?b>", ""):gsub("\\'", "'"):gsub("%s+", " "))
    end
    local design = read("design/213-loot/decisions.md") .. read("design/213-loot/index.html")
    -- The prototype builds some sentences from parts: each part as it stands there, and the sentences it
    -- makes for the sample raids and officer.
    for _, part in ipairs({
      { [[You " + (S.pasted ? "pasted" : "loaded") + " them at 18:12. "]],
        "You pasted them at 18:12. You loaded them at 18:12." },
      { [["On " + raid + "'s raid page, choose Copy reserves and paste it in Settings, under Site connection."]],
        "On Hyjal Summit's raid page, choose Copy reserves and paste it in Settings, under Site connection. "
        .. "On Onyxia's Lair's raid page, choose Copy reserves and paste it in Settings, under Site connection." },
      { [[who("Corwin Ashdown") + " set this group to Onyxia's Lair, but its reserves aren't in your add-on. "]],
        "Corwin Ashdown set this group to Onyxia's Lair, but its reserves aren't in your add-on." },
    }) do
      local template, made = part[1], part[2]
      assert(design:find(template, 1, true), "the design has changed: " .. template)
      design = design .. " " .. made
    end

    local function found(text)
      assert(design:find(text, 1, true), "not in the approved design: " .. text)
    end

    it("are the approved design's in every state", function()
      local ns = wow.start()
      local V = ns.ReloadPrompt.View
      local lock = { kind = "lock", helper = true, name = "Hyjal Summit", lockAt = LOCK, loadedAt = NOW, origin = "inbox" }
      local views = { V(lock), V({ kind = "lock", name = "Hyjal Summit", lockAt = LOCK, loadedAt = NOW, origin = "pasted" }),
        V({ kind = "same", helper = true, name = "Hyjal Summit", generated = MADE, lockAt = LOCK }),
        V({ kind = "other", helper = true, code = "SABCDE", name = "Onyxia's Lair", by = "Corwin Ashdown" }),
        V({ kind = "other", code = "SABCDE", name = "Onyxia's Lair", by = "Corwin Ashdown" }) }
      ns.Reload.button = false
      views[#views + 1] = V(lock)
      views[#views + 1] = V({ kind = "other", helper = true, code = "SABCDE", name = "Onyxia's Lair", by = "Corwin Ashdown" })
      for _, view in ipairs(views) do
        found(view.title)
        -- The sample times and the class colour are the design's examples.
        local text = view.text:gsub(clock(LOCK), "19:00"):gsub(clock(NOW), "18:12"):gsub(clock(MADE), "18:12")
          :gsub("|c%x%x%x%x%x%x%x%x(.-)|r", "%1")
        for sentence in text:gmatch("[^.]+%.") do found((sentence:gsub("^ ", ""))) end
        if view.small then found(view.small) end
        for _, action in ipairs(view.actions) do found(action.words) end
      end
      for _, reason in ipairs({ "COMBAT", "BOSS_FIGHT", "TAKE_ALL", "ROLL_OFF", "LOOT", "TRADE" }) do
        local why = ns.Reload[reason]
        local view = V(lock, why)
        assert.equals(ns.Reload.Note(why), view.note)
        found(view.note)
      end
    end)
  end)
end)
