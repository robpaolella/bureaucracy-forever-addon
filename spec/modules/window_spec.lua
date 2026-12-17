-- The add-on's window (#228): design A's window (design/212-addon-look), its sections by role,
-- heading, notes, window size, spot, Esc and the commands that open it.
local wow = require("spec.support.wow")

local ME, CORWIN = "Ashla Brightwater", "Corwin Ashdown"
local STARTS = 1792000000
local WARN = "|cffE9B872" -- the warn colour, a note's first words

-- The game runs a frame's OnShow and OnHide hooks after its script; the stand-in runs only the
-- script, so these tests add the hooks (until spec/support/wow.lua does).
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

local function stop()
  if methods then methods.Show, methods.Hide = show, hide end
  methods = nil
end

-- Loads a raid's reserves (officer mode) and chooses it, as pasting it does.
local function loadRaid(ns, fields)
  local tree = {
    formatVersion = 1, raid = "raid00001", code = "ON0001", env = "staging", name = "Onyxia's Lair",
    startsAt = STARTS, durationMin = 240, generated = STARTS - 10000,
    addon = { version = "0.1.0", url = "https://example.invalid/addon" },
    bosses = { { id = "b1", name = "Onyxia", trash = false, items = { 100 } } },
    reserves = { [100] = {} }, awards = {},
  }
  for k, v in pairs(fields or {}) do tree[k] = v end
  ns.Raids.Load(assert(ns.Snapshot.Validate(tree, "0.1.0")), "pasted")
  assert(ns.Selection.ChooseRaid(tree.raid))
  ns.Window.Refresh()
  return tree
end

local function open(ns)
  if not ns.Window.frame or not ns.Window.frame:IsShown() then ns.Window.Toggle() end
  return ns.Window.frame
end

local function shownLinks(ns)
  local list = {}
  for _, key in ipairs(ns.Window.ORDER) do
    if ns.Window.links[key]:IsShown() then list[#list + 1] = key end
  end
  return list
end

local function section(ns, key) return ns.Window.sections[key or ns.Window.Section()] end

local function strip(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function startLine() return date("%a %d %b %H:%M", STARTS) end

describe("the window", function()
  local ns

  before_each(function() ns = start() end)
  after_each(stop)

  it("isn't built or saved until it first opens, then is 880 x 580 with no footer", function()
    assert.is_nil(ns.Window.frame)
    assert.are.same({}, ns.db)
    local frame = open(ns)
    assert.are.same({ 880, 580 }, { frame:GetWidth(), frame:GetHeight() })
    assert.are.same({ ns.Kit.size.window.width, ns.Kit.size.window.height },
      { frame:GetWidth(), frame:GetHeight() })
    assert.are.equal(52, ns.Kit.size.header)
    assert.are.equal(51, ns.Window.header:GetHeight())
    -- Its frames are the header and the three sections, and each section fills the window to its
    -- padding: there is nothing under them.
    local children = {}
    for _, f in ipairs(wow.allFrames()) do
      if f.parent == frame and f.kind == "Frame" then children[#children + 1] = f end
    end
    assert.are.equal(4, #children)
    for _, key in ipairs({ "loot", "group", "settings" }) do
      local s = section(ns, key)
      assert.are.equal(frame, s.frame.parent)
      -- Under the 1-unit border, the 51 header and its line: 20 down and 24 in, 24 clear of the foot.
      local point = s.frame.points[1]
      assert.are.same({ "TOPLEFT", 25, -73 }, { point.point, point.x, point.y })
      assert.are.equal(830, s.frame:GetWidth())
      assert.are.equal(580 - 73 - 24, s.frame:GetHeight())
    end
    assert.is_nil(ns.Window.footer)
  end)

  it("draws the site's look: an ink-950 window in a line-strong border, an ink-900 header", function()
    local frame = open(ns)
    local K = ns.Kit
    assert.are.same({ K.Color("line-strong") }, { unpack(frame.box.line.pieces[5].vertexColor, 1, 3) })
    assert.are.same({ K.Color("ink-950") }, { unpack(frame.box.fill.pieces[5].vertexColor, 1, 3) })
    assert.are.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Wordmark.tga", ns.Window.wordmark.texture)
    -- The wordmark's drawn rows at 30 high, as the site's 1000 x 201 image; the links 28 after it.
    assert.are.same({ 149, 30 }, { ns.Window.wordmark.width, ns.Window.wordmark.height })
    assert.are.same({ 0, 1, 12 / 128, 115 / 128 }, ns.Window.wordmark.texCoord)
    assert.are.equal(18 + 149 + 28, ns.Window.links.loot.points[1].x)
    assert.are.equal("×", ns.Window.close.label:GetText())
  end)

  -- WoW Forever drew nothing in Archivo Medium and SemiBold and Newsreader SemiBold, so the links,
  -- the role pill and the empty state were invisible. Such a font never loads: its SetFont returns
  -- false, the text has no font and measures 0 wide. The window is opened after the add-on's 2 second
  -- wait for fonts, as /bf is typed after a login.
  local function openWithStuckFonts(officer)
    local stuck = {}
    for _, file in ipairs({ "Archivo-Medium", "Archivo-SemiBold", "Newsreader-SemiBold" }) do
      stuck[ns.Kit.FontFile(file)] = true
    end
    local setFont = getmetatable(UIParent).__index.SetFont
    getmetatable(UIParent).__index.SetFont = function(self, file, size, ...)
      if stuck[file] then
        self.font, self.fontMissing = { file = file, size = size }, true
        return false
      end
      return setFont(self, file, size, ...)
    end
    for _ = 1, 21 do wow.advance(0.1) end
    local ok, err = pcall(function()
      if officer then loadRaid(ns) end
      open(ns)
    end)
    getmetatable(UIParent).__index.SetFont = setFont
    assert(ok, err)
    wow.advance(1)
    return stuck
  end

  local function assertDrawn(stuck, links, pill, empty)
    assert.are.same(links, shownLinks(ns))
    for _, key in ipairs(links) do
      local link = ns.Window.links[key]
      assert.is_true(link:GetWidth() > 24)
      assert.is_false(stuck[link.text:GetFont()] == true)
    end
    local role = ns.Window.pills[pill]
    assert.is_true(role:IsShown())
    assert.is_true(role:GetWidth() > 16)
    assert.is_false(stuck[role.text:GetFont()] == true)
    assert.is_true(empty:IsShown())
    assert.is_false(stuck[empty.title:GetFont()] == true)
  end

  it("opens fully in members' mode when the game never loads three of the fonts (#375)", function()
    local stuck = openWithStuckFonts(false)
    assertDrawn(stuck, { "loot", "settings" }, "member", ns.MembersLoot.drawn.empty)
  end)

  it("opens fully in officer mode when the game never loads three of the fonts (#375)", function()
    local stuck = openWithStuckFonts(true)
    assertDrawn(stuck, { "loot", "group", "settings" }, "officer", section(ns, "loot").empty)
  end)

  it("sets its scale again each time it shows, which redraws text left blank (#375)", function()
    local frame = open(ns)
    local scales = {}
    local original = frame.SetScale
    frame.SetScale = function(self, scale)
      scales[#scales + 1] = scale
      return original(self, scale)
    end
    ns.Window.SetWindowSize(120)
    frame:Hide()
    frame:Show()
    assert.are.same({ 1.2, 1.2 }, scales)
  end)

  it("opens and closes with /bf and the close mark", function()
    wow.slash("/bf")
    assert.is_true(ns.Window.frame:IsShown())
    wow.slash("/bf")
    assert.is_false(ns.Window.frame:IsShown())
    wow.slash("/bf")
    ns.Window.close.scripts.OnClick(ns.Window.close)
    assert.is_false(ns.Window.frame:IsShown())
    assert.are.same({}, wow.printed)
  end)

  it("keeps /bf version, /bf minimap, /bf log and /bf practice working, without opening it", function()
    wow.slash("/bf version")
    assert.are.equal("|cff33ff99Bureaucracy:|r version 0.0.0-dev.", wow.printed[1])
    wow.slash("/bf minimap")
    assert.is_false(ns.Minimap.IsShown())
    wow.slash("/bf log")
    assert.are.equal("|cff33ff99Bureaucracy:|r nothing has been logged this session.", wow.printed[2])
    wow.slash("/bf practice")
    assert.is_true(ns.Practice())
    assert.is_nil(ns.Window.frame)
  end)

  describe("in officer mode", function()
    it("shows Loot, Group and Settings, Loot first, and the Officer or Raid Lead pill", function()
      loadRaid(ns)
      open(ns)
      assert.are.same({ "loot", "group", "settings" }, shownLinks(ns))
      assert.are.equal("loot", ns.Window.Section())
      assert.is_true(ns.Window.links.loot.selected)
      assert.is_true(ns.Window.links.loot.underline:IsShown())
      assert.is_false(ns.Window.links.group.underline:IsShown())
      assert.is_true(ns.Window.pills.officer:IsShown())
      assert.is_false(ns.Window.pills.member:IsShown())
      assert.are.equal("Officer or Raid Lead", ns.Window.pills.officer.text:GetText())
      -- The role pill sits left of the close mark; Practice and Boss fight are off.
      assert.are.equal(ns.Window.close, ns.Window.pills.officer.points[1].relativeTo)
      assert.is_false(ns.Window.pills.practice:IsShown())
      assert.is_false(ns.Window.pills.fight:IsShown())
    end)

    it("heads Loot with the raid, its start and who chose it, and the loot master", function()
      wow.state.lootMethod = { "master", 0, 0 }
      local tree = loadRaid(ns)
      assert(ns.Selection.Apply(tree.code, wow.state.time + 60, CORWIN))
      open(ns)
      local s = section(ns, "loot")
      assert.is_true(s.frame:IsShown())
      assert.is_true(s.eyebrow:IsShown())
      assert.are.equal("ONYXIA'S LAIR", s.eyebrow:GetText())
      assert.are.equal("Loot", s.title:GetText())
      assert.are.equal("sectionTitle", s.title.kitStep)
      assert.are.equal("eyebrow", s.eyebrow.kitStep)
      assert.are.equal(-16, s.title.points[1].y)
      assert.are.equal(44, s.head:GetHeight())
      assert.is_true(s.run:IsShown())
      assert.are.equal(startLine() .. " · chosen by " .. CORWIN, strip(s.run:GetText()))
      assert.are.equal("Loot master: " .. ME .. " (you)", strip(s.master:GetText()))
      assert.are.equal("help", s.master.kitStep)
      assert.are.equal("No loot yet tonight", s.empty.title:GetText())
      assert.are.equal(ns.Window.EMPTY.loot[2], s.empty.sentence:GetText())
      assert.are.same({ 830, 184 }, { s.empty:GetWidth(), s.empty:GetHeight() })
      -- Loot's body (#229) sits under the heading, the empty state under its sub-tabs.
      wow.advance(1)
      assert.are.same({ s.head, -16 }, { s.body.points[1].relativeTo, s.body.points[1].y })
      assert.are.same({ s.body, -42 }, { s.empty.points[1].relativeTo, s.empty.points[1].y })
    end)

    it("names the chooser and the loot master in their class colours when the roster gives them", function()
      local tree = loadRaid(ns)
      assert(ns.Selection.Apply(tree.code, wow.state.time + 60, CORWIN))
      wow.state.group, wow.state.groupIsRaid = { ME, CORWIN }, true
      local roster = _G.GetRaidRosterInfo
      _G.GetRaidRosterInfo = function(i)
        local name, rank, group, level = roster(i)
        return name, rank, group, level, "", name == CORWIN and "WARRIOR" or "PRIEST"
      end
      wow.state.lootMethod = { "master", nil, 2 }
      open(ns)
      local s = section(ns)
      assert.are.equal(startLine() .. " · chosen by |cffc79c6e" .. CORWIN .. "|r", s.run:GetText())
      assert.are.equal("Loot master: |cffc79c6e" .. CORWIN .. "|r", s.master:GetText())
      wow.state.lootMethod = { "master", nil, 1 }
      wow.fire("PARTY_LOOT_METHOD_CHANGED")
      assert.are.equal("Loot master: |cfff2f2f2" .. ME .. "|r (you)", s.master:GetText())
      _G.GetRaidRosterInfo = roster
    end)

    it("names them in fg when the roster doesn't give their class", function()
      wow.state.lootMethod = { "master", 0, 0 }
      loadRaid(ns)
      open(ns)
      assert.are.equal("Loot master: |cffE8EDF7" .. ME .. "|r (you)", section(ns).master:GetText())
    end)

    it("says chosen by you for the player's own choice", function()
      loadRaid(ns)
      open(ns)
      assert.are.equal(startLine() .. " · chosen by you", section(ns).run:GetText())
    end)

    it("heads Group the same way, over the shown raid's lists", function()
      local tree = loadRaid(ns)
      assert(ns.Selection.Apply(tree.code, wow.state.time + 60, CORWIN))
      open(ns)
      wow.click(function() ns.Window.links.group.scripts.OnClick(ns.Window.links.group) end)
      assert.are.equal("group", ns.Window.Section())
      local s = section(ns, "group")
      assert.is_true(s.frame:IsShown())
      assert.is_false(section(ns, "loot").frame:IsShown())
      assert.is_true(ns.Window.links.group.selected)
      assert.is_false(ns.Window.links.loot.selected)
      assert.are.equal("Group", s.title:GetText())
      assert.are.equal("ONYXIA'S LAIR", s.eyebrow:GetText())
      assert.are.equal(startLine() .. " · chosen by " .. CORWIN, strip(s.run:GetText()))
      assert.is_nil(s.empty)
      assert.is_true(s.body:IsShown())
      assert.are.same({ s.head, -16 }, { s.body.points[1].relativeTo, s.body.points[1].y })
    end)

    it("heads Loot and Group with the title and the loot master alone when no raid is chosen", function()
      loadRaid(ns)
      ns.Selection.Clear()
      open(ns)
      for _, key in ipairs({ "loot", "group" }) do
        local s = section(ns, key)
        assert.is_false(s.eyebrow:IsShown())
        assert.is_false(s.run:IsShown())
        assert.are.equal(32, s.head:GetHeight())
        assert.are.equal(-4, s.title.points[1].y)
        assert.are.equal(ns.Window.NO_MASTER, s.master:GetText())
      end
    end)

    it("heads them the same way on a run marked not a guild run", function()
      loadRaid(ns)
      ns.Selection.ChooseOff()
      ns.Window.Refresh()
      open(ns)
      local s = section(ns, "loot")
      assert.is_false(s.eyebrow:IsShown())
      assert.is_false(s.run:IsShown())
      assert.are.equal(ns.Window.NO_MASTER, s.master:GetText())
    end)

    it("names another loot master, without (you)", function()
      wow.state.group, wow.state.groupIsRaid = { ME, CORWIN }, true
      wow.state.lootMethod = { "master", nil, 2 }
      loadRaid(ns)
      open(ns)
      assert.are.equal("Loot master: " .. CORWIN, strip(section(ns).master:GetText()))
    end)

    it("follows a raid chosen while it is open", function()
      loadRaid(ns, { raid = "raid00001" })
      open(ns)
      loadRaid(ns, { raid = "raid00002", code = "HY0002", name = "Hyjal Summit" })
      assert.are.equal("HYJAL SUMMIT", section(ns).eyebrow:GetText())
    end)
  end)

  describe("in members' mode", function()
    it("shows Loot and Settings, the Member pill, and Loot's heading with the loot master alone", function()
      wow.state.group, wow.state.groupIsRaid = { ME, CORWIN }, true
      wow.state.lootMethod = { "master", nil, 2 }
      open(ns)
      assert.are.same({ "loot", "settings" }, shownLinks(ns))
      assert.are.equal(ns.Window.links.loot, ns.Window.links.settings.points[1].relativeTo)
      assert.is_true(ns.Window.pills.member:IsShown())
      assert.is_false(ns.Window.pills.officer:IsShown())
      assert.are.equal("Member", ns.Window.pills.member.text:GetText())
      local s = section(ns, "loot")
      assert.is_false(s.eyebrow:IsShown())
      assert.is_false(s.run:IsShown())
      assert.are.equal("Loot master: " .. CORWIN, strip(s.master:GetText()))
      -- The loot master is named but has said nothing yet: the members' part says it is catching up.
      assert.is_false(s.empty:IsShown())
      assert.is_true(s.memberBody:IsShown())
      assert.is_false(s.lootBody:IsShown())
      assert.are.equal("Catching up on tonight's loot", ns.MembersLoot.drawn.empty.title:GetText())
    end)

    it("refuses the Group section", function()
      open(ns)
      assert.is_false(ns.Window.Select("group"))
      assert.is_false(ns.Window.Select("nonsense"))
      assert.are.equal("loot", ns.Window.Section())
      assert.is_true(ns.Window.Select("settings"))
    end)

    it("switches to officer mode when a raid's reserves load, and back when they're removed", function()
      open(ns)
      local tree = loadRaid(ns)
      assert.are.same({ "loot", "group", "settings" }, shownLinks(ns))
      assert.is_true(ns.Window.pills.officer:IsShown())
      assert.are.equal(ns.Window.EMPTY.loot[2], section(ns, "loot").empty.sentence:GetText())
      assert.is_true(ns.Window.Select("group"))
      assert(ns.Raids.Remove(tree.raid, true))
      assert.are.same({ "loot", "settings" }, shownLinks(ns))
      assert.are.equal("loot", ns.Window.Section())
      assert.is_true(section(ns, "loot").frame:IsShown())
      assert.is_false(section(ns, "group").frame:IsShown())
      assert.is_true(ns.Window.pills.member:IsShown())
    end)
  end)

  describe("Settings", function()
    it("shows its title and its page (settings_spec.lua), with no raid or loot master line", function()
      loadRaid(ns)
      open(ns)
      assert.is_true(ns.Window.Select("settings"))
      local s = section(ns, "settings")
      assert.is_true(s.frame:IsShown())
      assert.are.equal("Settings", s.title:GetText())
      assert.is_false(s.eyebrow:IsShown())
      assert.is_nil(s.master)
      assert.is_nil(ns.Window.EMPTY.settings)
      assert.is_nil(s.empty)
      assert.are.equal(ns.Settings.page.body, s.body)
    end)
  end)

  describe("notes", function()
    it("shows practice mode's pill and warn note, whose Turn off turns it off", function()
      loadRaid(ns)
      wow.slash("/bf practice")
      open(ns)
      local s = section(ns)
      assert.is_true(ns.Window.pills.practice:IsShown())
      assert.are.equal("Practice", ns.Window.pills.practice.text:GetText())
      assert.is_table(ns.Window.pills.practice.dot)
      assert.are.equal(ns.Window.pills.officer, ns.Window.pills.practice.points[1].relativeTo)
      assert.is_true(s.practice:IsShown())
      assert.are.equal("warn", s.practice.tone)
      assert.are.equal(WARN .. "Practice mode.|r " .. ns.Window.PRACTICE[2], s.practice.text:GetText())
      assert.are.same({ s.head, -16 }, { s.practice.points[1].relativeTo, s.practice.points[1].y })
      assert.are.same({ s.practice, -14 }, { s.body.points[1].relativeTo, s.body.points[1].y })
      assert.are.equal("Turn off", s.practice.button.text:GetText())
      wow.click(function() s.practice.button.scripts.OnClick(s.practice.button) end)
      assert.is_false(ns.Practice())
      assert.is_false(s.practice:IsShown())
      assert.is_false(ns.Window.pills.practice:IsShown())
      assert.are.same({ s.head, -16 }, { s.body.points[1].relativeTo, s.body.points[1].y })
    end)

    it("shows practice mode in members' mode too", function()
      wow.slash("/bf practice")
      open(ns)
      assert.is_true(ns.Window.pills.practice:IsShown())
      assert.is_true(section(ns).practice:IsShown())
    end)

    it("shows a boss fight's pill and its warn note until the fight ends", function()
      loadRaid(ns)
      open(ns)
      wow.bossFight(true)
      local s = section(ns)
      assert.is_true(ns.Window.pills.fight:IsShown())
      assert.are.equal("Boss fight", ns.Window.pills.fight.text:GetText())
      assert.is_true(s.fight:IsShown())
      -- Loot's note says design B's words (#229); Group draws its own among the invites' notes (#340).
      assert.are.equal(WARN .. "Boss fight.|r Awards you make now are announced in raid chat when it ends,"
        .. " and items you send to the loot council reach it then. Roll-offs wait for the end of the fight.",
        s.fight.text:GetText())
      assert.is_false(section(ns, "group").fight:IsShown())
      assert.is_nil(s.fight.button)
      wow.slash("/bf practice")
      -- Left to right: Boss fight, Practice, Officer; the fight's note over practice mode's.
      assert.are.equal(ns.Window.pills.practice, ns.Window.pills.fight.points[1].relativeTo)
      assert.are.same({ s.head, s.fight, s.practice },
        { s.fight.points[1].relativeTo, s.practice.points[1].relativeTo, s.body.points[1].relativeTo })
      wow.bossFight(false)
      assert.is_false(ns.Window.pills.fight:IsShown())
      assert.is_false(s.fight:IsShown())
      assert.are.equal(s.head, s.practice.points[1].relativeTo)
    end)

    it("shows a boss fight in members' mode too, as design A's prototype does", function()
      open(ns)
      wow.bossFight(true)
      assert.is_true(ns.Window.pills.fight:IsShown())
      assert.are.equal(ns.Window.pills.member, ns.Window.pills.fight.points[1].relativeTo)
      -- Loot's own note is replaced by the members' part's, in design C's words.
      assert.is_false(section(ns).fight:IsShown())
      assert.is_true(ns.MembersLoot.drawn.fight:IsShown())
    end)
  end)

  describe("window size", function()
    it("is 100% until set, then scales the whole window from 60% to 140%, saved", function()
      assert.are.equal(100, ns.Window.WindowSize())
      local frame = open(ns)
      assert.are.equal(1, frame:GetScale())
      assert.is_true(ns.Window.SetWindowSize(60))
      assert.are.equal(0.6, frame:GetScale())
      assert.are.equal(60, ns.Window.WindowSize())
      assert.are.equal(60, ns.db.window.size)
      assert.is_true(ns.Window.SetWindowSize(140))
      assert.are.equal(1.4, frame:GetScale())
      for _, size in ipairs({ 80, 100, 120 }) do
        assert.is_true(ns.Window.SetWindowSize(size))
        assert.are.equal(size / 100, frame:GetScale())
      end
      assert.are.same(ns.Window.SIZES, { 60, 80, 100, 120, 140 })
      assert.are.same(ns.Kit.size.scales, { 0.6, 0.8, 1.0, 1.2, 1.4 })
    end)

    it("fits the Officer or Raid Lead pill beside the links, Practice and Boss fight at 60% and 140% (#374)",
      function()
        loadRaid(ns)
        local frame = open(ns)
        wow.slash("/bf practice")
        wow.bossFight(true)
        wow.advance(1) -- the fonts load and the pills and links take their widths
        local W = ns.Window
        for _, size in ipairs({ 60, 140 }) do
          assert.is_true(W.SetWindowSize(size))
          -- The header is laid out in the window's own units, so the scale changes nothing; measure it
          -- anyway at both ends. Left: the wordmark and links; right: the close mark and the pills.
          local left = 18 + 149 + 28
          for _, key in ipairs(W.Sections()) do
            assert.is_true(W.links[key]:GetWidth() > 24)
            left = left + W.links[key]:GetWidth() + 4
          end
          local right = 10 + W.close:GetWidth()
          for _, pill in ipairs({ W.pills.officer, W.pills.practice, W.pills.fight }) do
            assert.is_true(pill:IsShown())
            assert.is_true(pill:GetWidth() > 16)
            right = right + 8 + pill:GetWidth()
          end
          assert.is_true(left < frame:GetWidth() - 2 - right, size .. "%: links end " .. left
            .. ", pills start " .. (frame:GetWidth() - 2 - right))
        end
      end)

    it("refuses any other size, changing nothing", function()
      local frame = open(ns)
      assert.is_true(ns.Window.SetWindowSize(120))
      for _, size in ipairs({ 50, 150, 90, "100", 0 / 0 }) do
        assert.is_false(ns.Window.SetWindowSize(size))
      end
      assert.is_false(ns.Window.SetWindowSize(nil))
      assert.are.equal(1.2, frame:GetScale())
      assert.are.equal(120, ns.Window.WindowSize())
    end)

    it("can be set before the window first opens", function()
      assert.is_true(ns.Window.SetWindowSize(80))
      assert.are.equal(0.8, open(ns):GetScale())
    end)
  end)

  describe("Esc", function()
    it("closes the window", function()
      open(ns)
      wow.escape()
      assert.is_false(ns.Window.frame:IsShown())
      assert.is_false(_G.BureaucracyForeverWindowEsc:IsShown())
      wow.slash("/bf")
      assert.is_true(_G.BureaucracyForeverWindowEsc:IsShown())
    end)

    it("closes a notice first, then the window", function()
      open(ns)
      ns.Notice.Raise("update", { lead = "A newer version is out", hint = "Install it after the raid." })
      assert.is_true(ns.Notice.frame:IsShown())
      wow.escape()
      assert.is_false(ns.Notice.frame:IsShown())
      assert.is_true(ns.Window.frame:IsShown())
      wow.escape()
      assert.is_false(ns.Window.frame:IsShown())
    end)

    it("closes a menu first, then a notice, then the window", function()
      local menu = CreateFrame("Frame", "BureaucracyForeverTestMenu", UIParent)
      table.insert(UIMenus, "BureaucracyForeverTestMenu")
      open(ns)
      ns.Notice.Raise("update", { lead = "A newer version is out", hint = "Install it after the raid." })
      menu:Show()
      wow.escape()
      assert.are.same({ false, true, true },
        { menu:IsShown(), ns.Notice.frame:IsShown(), ns.Window.frame:IsShown() })
      wow.escape()
      assert.are.same({ false, true }, { ns.Notice.frame:IsShown(), ns.Window.frame:IsShown() })
      wow.escape()
      assert.is_false(ns.Window.frame:IsShown())
    end)

    it("leaves a notice that opens while it is closed to Esc alone", function()
      ns.Notice.Raise("update", { lead = "A newer version is out", hint = "Install it after the raid." })
      assert.is_false(_G.BureaucracyForeverWindowEsc:IsShown())
      wow.escape()
      assert.is_false(ns.Notice.frame:IsShown())
      assert.is_nil(ns.Window.frame)
    end)
  end)
end)

describe("what the window keeps through /reload", function()
  local screen
  before_each(function() screen = nil end)
  after_each(stop)

  local function reload(ns)
    stop()
    return start({ saved = { BureaucracyForeverDB = ns.db }, screen = screen })
  end

  -- Drags the window by its header to put its centre at x, y (in its own units, as GetCenter gives).
  local function drag(ns, x, y)
    local header = ns.Window.header
    header.scripts.OnDragStart(header)
    assert.is_true(ns.Window.frame.moving)
    ns.Window.frame.center = { x, y }
    header.scripts.OnDragStop(header)
    assert.is_false(ns.Window.frame.moving)
  end

  it("opens again where it was left, at its size", function()
    local ns = start()
    open(ns)
    ns.Window.SetWindowSize(140)
    drag(ns, 700, 400) -- 980, 560 on the screen
    assert.are.near(20, ns.db.window.spot.x, 1e-9)
    assert.are.near(20, ns.db.window.spot.y, 1e-9)
    ns = reload(ns)
    local frame = ns.Window.frame
    assert.is_true(frame:IsShown())
    assert.are.equal(1.4, frame:GetScale())
    local point = frame.points[1]
    assert.are.same({ "CENTER", UIParent, "CENTER" }, { point.point, point.relativeTo, point.relativePoint })
    assert.are.near(20 / 1.4, point.x, 1e-9)
    assert.are.near(20 / 1.4, point.y, 1e-9)
  end)

  it("keeps its spot when its size changes", function()
    local ns = start()
    open(ns)
    drag(ns, 1160, 640)
    ns.Window.SetWindowSize(60)
    local point = ns.Window.frame.points[1]
    assert.are.near(200 / 0.6, point.x, 1e-9)
    assert.are.near(100 / 0.6, point.y, 1e-9)
  end)

  it("stays closed if it was closed", function()
    local ns = start()
    open(ns)
    wow.slash("/bf")
    assert.is_false(ns.db.window.shown)
    ns = reload(ns)
    assert.is_nil(ns.Window.frame)
    wow.slash("/bf")
    assert.is_true(ns.Window.frame:IsShown())
  end)

  it("goes back to the middle when its spot would leave the screen", function()
    local ns = start()
    ns.db.window = { spot = { x = 400, y = 0 }, shown = true }
    ns = reload(ns)
    assert.are.same({ 400, 0 }, { ns.Window.frame.points[1].x, ns.Window.frame.points[1].y })
    -- 400 + 1232 / 2 is past half of 1920 at 140%.
    ns.db.window.size = 140
    ns = reload(ns)
    assert.are.same({ 0, 0 }, { ns.Window.frame.points[1].x, ns.Window.frame.points[1].y })
    screen = { width = 1000, height = 700 }
    ns.db.window = { spot = { x = 100, y = 0 }, shown = true }
    ns = reload(ns)
    assert.are.same({ 0, 0 }, { ns.Window.frame.points[1].x, ns.Window.frame.points[1].y })
  end)

  it("ignores a saved size or spot that isn't one", function()
    local ns = start()
    ns.db.window = { size = 75, spot = { x = "left", y = 0 }, shown = true }
    ns = reload(ns)
    assert.are.equal(1, ns.Window.frame:GetScale())
    assert.are.equal(100, ns.Window.WindowSize())
    assert.are.same({ 0, 0 }, { ns.Window.frame.points[1].x, ns.Window.frame.points[1].y })
  end)

  it("opens on a section without closing a window that is open already (Take all's)", function()
    local ns = start()
    ns.Window.Open("loot")
    assert.is_true(ns.Window.frame:IsShown())
    assert.are.equal("loot", ns.Window.Section())
    ns.Window.Open()
    assert.is_true(ns.Window.frame:IsShown())
    ns.Window.Select("settings")
    ns.Window.Open("loot")
    assert.are.equal("loot", ns.Window.Section())
  end)
end)
