-- Saved data from the last published release (v1.0.6): the 2.0.0 add-on loads it as it is, with the
-- removed screens' keys left in the file and ignored without a word.
local wow = require("spec.support.wow")

local ME = "Ashla Brightwater"
local RAID = "raid00001"

local methods, show, hide
local function withHooks(original, script)
  return function(self)
    local was = self.shown
    original(self)
    if was == self.shown then return end
    for _, hook in ipairs((self.hooks or {})[script] or {}) do hook(self) end
  end
end

local function start(options)
  local ns = wow.start(options)
  methods = getmetatable(UIParent).__index
  show, hide = methods.Show, methods.Hide
  methods.Show, methods.Hide = withHooks(show, "OnShow"), withHooks(hide, "OnHide")
  wow.state.player = ME
  return ns
end

-- A database as v1.0.6 left it, written out by hand from its writers (Raids, Records, Selection and
-- UI's saved().window, .minimap and .shown at the v1.0.6 tag), not made by today's code: one pasted raid
-- with an award and its operation, the chosen raid, and what the old window and its minimap button kept
-- in db.ui (the angle is the radians `math.atan2` gave). Nothing reads db.ui.window or db.ui.shown now.
local function v106()
  local snapshot = {
    formatVersion = 1, raid = RAID, code = "ON0001", env = "staging", name = "Onyxia's Lair",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "b1", name = "Onyxia", trash = false, items = { 100 } } },
    reserves = { [100] = {} }, awards = {},
  }
  local award = {
    key = "aw-4o226hm1", raid = RAID, env = "staging", boss = "b1", item = 100, char = "Ana Vale",
    user = "u_ana", method = "HR", roll = 91, sender = ME, at = 1792000000, state = "announced",
    stateAt = 1792000000,
  }
  local op = {
    type = "award", formatVersion = 1, id = "aw-4o226hm1", raid = RAID, env = "staging", boss = "b1",
    item = 100, char = "Ana Vale", user = "u_ana", method = "HR", roll = 91, sender = ME, at = 1792000000,
  }
  return {
    raids = { [RAID] = { pasted = { snapshot = snapshot, loadedAt = 1792000000 } } },
    raidInfo = {
      [RAID] = { code = "ON0001", env = "staging", name = "Onyxia's Lair", startsAt = 1792000000 },
    },
    awards = { [RAID] = { award } },
    ops = { [RAID] = { op } },
    activeRaid = RAID, activeBy = "chosen", chosenBy = ME, selectionAt = 1792000000,
    selectionBy = ME, selectionCode = "ON0001", selectionName = "Onyxia's Lair",
    selectionStartsAt = 1792000000,
    ui = {
      shown = true,
      window = { x = 10, y = -20 },
      minimap = { angle = 2.0943951023932, hidden = false },
    },
    popups = { rolls = { x = 1, y = 2 } },
  }
end

describe("saved data from v1.0.6", function()
  after_each(function()
    if methods then methods.Show, methods.Hide = show, hide end
    methods = nil
  end)

  it("loads through login, the window's sections and /bf minimap with nothing said", function()
    local db = v106()
    local ns = start({ saved = { BureaucracyForeverDB = db } })
    assert.are.equal(db, ns.db)
    ns.Window.Toggle()
    for _, key in ipairs(ns.Window.Sections()) do ns.Window.Select(key) end
    assert.is_true(#ns.Window.Sections() >= 3)
    ns.Window.Select("loot")
    local hidden = ns.Minimap.IsShown()
    wow.slash("/bf minimap")
    assert.are.equal(not hidden, ns.Minimap.IsShown())
    assert.are.same({}, wow.printed)
    assert.are.same({}, ns.log)
    assert.are.equal(1, #ns.db.awards[RAID])
    assert.are.equal("Ana Vale", ns.db.awards[RAID][1].char)
    assert.are.equal(91, ns.db.awards[RAID][1].roll)
    assert.are.equal("aw-4o226hm1", ns.db.ops[RAID][1].id)
    assert.are.equal("Onyxia's Lair", ns.Raids.Get(RAID).name)
    assert.is_not_nil(ns.Raids.Get(RAID))
    assert.are.equal(RAID, ns.Selection.Status().activeRaid)
  end)

  it("keeps the minimap button's place from db.ui.minimap", function()
    local db = v106()
    local ns = start({ saved = { BureaucracyForeverDB = db } })
    assert.are.equal(2.0943951023932, ns.db.ui.minimap.angle)
    assert.is_true(ns.Minimap.IsShown())
  end)

  it("loads a database with every field missing", function()
    local ns = start({ saved = { BureaucracyForeverDB = {} } })
    ns.Window.Toggle()
    for _, key in ipairs(ns.Window.Sections()) do ns.Window.Select(key) end
    wow.slash("/bf minimap")
    assert.are.same({}, wow.printed)
  end)
end)
