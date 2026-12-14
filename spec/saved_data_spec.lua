-- Saved data from the last published release (v1.0.6): the 2.0.0 add-on loads it as it is, with the
-- removed screens' keys left in the file and ignored without a word.
local wow = require("spec.support.wow")

local ME = "Ashla Brightwater"
local RAID = "raid00001"

local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[copy(k)] = copy(v) end
  return out
end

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

-- A database as v1.0.6 left it: one loaded raid with an award, the chosen raid, and what its old
-- window, pop-up and minimap button kept (db.ui, db.popups), none of which the add-on reads now.
local function v106()
  local ns = wow.start()
  wow.state.player = ME
  local tree = {
    formatVersion = 1, raid = RAID, code = "ON0001", env = "staging", name = "Onyxia's Lair",
    startsAt = 1792000000, durationMin = 240, generated = 1791990000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "b1", name = "Onyxia", trash = false, items = { 100 } } },
    reserves = { [100] = {} }, awards = {},
  }
  ns.Raids.Load(assert(ns.Snapshot.Validate(tree, "0.1.0")), "pasted")
  assert(ns.Selection.ChooseRaid(RAID))
  assert(ns.Records.Award({
    boss = "b1", item = 100, char = "Ana Vale", user = "u_ana", method = "HR", roll = 91,
  }))
  local db = copy(BureaucracyForeverDB)
  db.ui = {
    shown = true, tab = "awards",
    window = { point = "CENTER", x = 10, y = -20 },
    minimap = { angle = 120, hidden = false },
    popup = { point = "TOPLEFT", x = 5, y = -5 },
  }
  db.popups = { rolls = { x = 1, y = 2 } }
  db.tooltip = true
  db.enabled = true
  return db
end

describe("saved data from v1.0.6", function()
  after_each(function()
    if methods then methods.Show, methods.Hide = show, hide end
    methods = nil
  end)

  it("loads through login, the window's sections and /bf minimap with nothing said", function()
    local db = v106()
    local before = #(db.awards[RAID])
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
    assert.are.equal(before, #ns.db.awards[RAID])
    assert.is_not_nil(ns.Raids.Get(RAID))
    assert.are.equal(RAID, ns.Selection.Status().activeRaid)
  end)

  it("keeps the minimap button's place from db.ui.minimap", function()
    local db = v106()
    local ns = start({ saved = { BureaucracyForeverDB = db } })
    assert.are.equal(120, ns.db.ui.minimap.angle)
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
