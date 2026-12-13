-- The minimap button (#275): design A's look and tooltip (design/212-addon-look, DESIGN.md
-- Components: Minimap button), the click and drag, the place and shown state kept where the old
-- button kept them, design B's count badge and tooltip counts (#247), the not-confirmed tooltip line
-- kept from it, and /bf minimap.
local wow = require("spec.support.wow")

local function item(name)
  return { link = "[" .. name .. "]", name = name, quality = 4, quantity = 1, candidates = { "Alice" } }
end

describe("the minimap button (#275)", function()
  local ns, Kit, button
  local slots = 0

  local function start(options)
    ns = wow.start(options)
    Kit = ns.Kit
    button = ns.Minimap.button
    wow.advance(0) -- the fonts load
  end

  local function reload() start({ saved = { BureaucracyForeverDB = ns.db } }) end

  before_each(function()
    slots = 0
    start()
  end)

  -- The Kit colour a texture or text is tinted, by name.
  local function nameOf(rgb)
    local names = {}
    for name in pairs(Kit.color) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local r, g, b = Kit.Color(name)
      if math.abs(r - rgb[1]) < 1e-9 and math.abs(g - rgb[2]) < 1e-9 and math.abs(b - rgb[3]) < 1e-9 then
        return name
      end
    end
  end

  -- Hovers the button and returns the shared tooltip's shown lines.
  local function hover()
    button.scripts.OnEnter(button)
    local lines = {}
    for _, text in ipairs(Kit.sharedTooltip.lines) do
      if text:IsShown() then lines[#lines + 1] = text.text end
    end
    return lines
  end

  local function give(slot)
    wow.click(function() ns.Tracking.Give(slot, 1) end)
  end

  describe("its look", function()
    it("is one frame, named as the old button was, on the minimap", function()
      local named = 0
      for _, frame in ipairs(wow.allFrames()) do
        if frame.name == "BureaucracyForeverMinimapButton" then named = named + 1 end
      end
      assert.equal(1, named)
      assert.equal(button, _G.BureaucracyForeverMinimapButton)
      assert.equal(_G.Minimap, button:GetParent())
      assert.is_nil(ns.UI.button)
      assert.is_nil(ns.UI.ShowMinimapButton)
      assert.is_nil(ns.UI.RefreshBadge)
    end)

    it("is the round logo at 30 in a 32 circle with a line-strong ring", function()
      assert.same({ 32, 32 }, { button:GetWidth(), button:GetHeight() })
      assert.equal(Kit.MEDIA .. "Circle.tga", button.ring.texture)
      assert.same({ 32, 32 }, { button.ring.width, button.ring.height })
      assert.equal("line-strong", nameOf(button.ring.vertexColor))
      assert.equal(Kit.MEDIA .. "Logo.tga", button.logo.texture)
      assert.same({ 30, 30 }, { button.logo.width, button.logo.height })
      assert.equal("normal", button.state)
    end)

    it("on hover has a sand-dim ring, a brighter logo and design A's three tooltip lines first", function()
      local dim = button.logo.vertexColor[1]
      local lines = hover()
      assert.equal("hover", button.state)
      assert.equal("sand-dim", nameOf(button.ring.vertexColor))
      assert.is_true(button.logo.vertexColor[1] > dim)
      assert.is_true(Kit.sharedTooltip:IsShown())
      assert.equal(button, Kit.sharedTooltip.owner)
      assert.same(
        { "Bureaucracy Forever", "Click to open or close the window.", "Drag to move this button." },
        { lines[1], lines[2], lines[3] })
      local looks = {}
      for i = 1, 4 do looks[i] = nameOf(Kit.sharedTooltip.lines[i].textColor) end
      assert.same({ "fg", "fg-2", "fg-3", "fg-3" }, looks)
      button.scripts.OnLeave(button)
      assert.equal("normal", button.state)
      assert.equal("line-strong", nameOf(button.ring.vertexColor))
      assert.equal(dim, button.logo.vertexColor[1])
      assert.is_false(Kit.sharedTooltip:IsShown())
    end)
  end)

  -- A copy the loot master holds, its trade line saying `left` ("6 minutes"; nil for none), and awarded to
  -- `char` when given, which makes it owed.
  local TRADE = "You may trade this item with players that were also eligible to loot this item"
    .. " for the next %s."
  local function raid()
    ns.Raids.Load(assert(ns.Snapshot.Validate({
      formatVersion = 1, raid = "raid00001", code = "SMC001", env = "staging", name = "Molten Core",
      startsAt = 1792000000, durationMin = 240, generated = 1791990000,
      addon = { version = "0.1.0", url = "https://example.invalid/addon" },
      bosses = { { id = "lb_lucifron", name = "Lucifron", trash = false, items = { 1, 2, 3, 4, 5, 6, 7, 8, 9,
        10, 11 } } }, reserves = {}, awards = {},
    }, "0.1.0")), "pasted")
    assert(ns.Selection.ChooseRaid("raid00001", true))
  end
  local function hold(number, left, char)
    if not ns.Raids.Get("raid00001") then raid() end
    slots = slots + 1
    local link = "|cffa335ee|Hitem:" .. number .. "::::::::60:::::|h[Item " .. number .. "]|h|r"
    local id = assert(ns.Drops.Record({ item = number, link = link, corpse = "c" .. slots,
      boss = "lb_lucifron" }))
    assert(ns.Drops.Take(id))
    wow.setBag(0, slots, { id = number, link = link, guid = "g" .. slots,
      trade = left and TRADE:format(left) or nil })
    wow.advance(1)
    assert.equal("held", ns.Drops.Get(id).state)
    if char then
      wow.click(function()
        assert(ns.Owed.Award(id, { char = char, user = char:lower(), method = "HR" }))
      end)
    end
    return id
  end

  describe("its tooltip", function()
    it("says design B's counts after design A's lines, then the raid, with nothing waiting", function()
      assert.same({ "Bureaucracy Forever", "Click to open or close the window.", "Drag to move this button.",
        "0 to award · 0 to trade.", "No raids loaded." }, hover())
    end)

    it("counts items to award and to trade, the first with its time left", function()
      hold(1)
      hold(2)
      hold(3, "24 minutes", "Alice")
      hold(4, "6 minutes", "Bob")
      assert.equal("2 to award · 2 to trade, the first with 6 min left.", hover()[4])
    end)

    it("leaves the time out when no owed copy is counting down", function()
      hold(1, nil, "Alice")
      assert.equal("0 to award · 1 to trade.", hover()[4])
    end)

    it("names the selected raid, or why there is none", function()
      ns.Selection.ChooseOff()
      assert.equal("Not a guild run.", hover()[5])
    end)

    it("counts hand-outs not confirmed, in singular and plural, and one that timed out", function()
      wow.openLoot({ item("Choker"), item("Ring") })
      give(1)
      assert.equal("1 hand-out not confirmed", hover()[6])
      give(2)
      assert.equal("2 hand-outs not confirmed", hover()[6])
      wow.advance(ns.Tracking.confirmWait)
      assert.equal("2 hand-outs not confirmed", hover()[6])
      assert.equal(6, #hover())
    end)
  end)

  describe("the count badge", function()
    it("is hidden at zero", function()
      assert.is_false(button.badge:IsShown())
      assert.equal("0", button.badge.text:GetText())
    end)

    it("is a sand pill counting items to award plus items to trade, with ink-950 numbers", function()
      hold(1)
      assert.is_true(button.badge:IsShown())
      assert.equal("1", button.badge.text:GetText())
      hold(2, "24 minutes", "Alice")
      assert.equal("2", button.badge.text:GetText())
      hold(3, "6 minutes", "Bob")
      assert.equal("3", button.badge.text:GetText())
      assert.equal("sand", nameOf(button.badge.box.pieces[1].vertexColor))
      assert.equal("ink-950", nameOf(button.badge.text.textColor))
    end)

    it("grows with its number", function()
      hold(1)
      local one = button.badge:GetWidth()
      for number = 2, 11 do hold(number) end
      wow.advance(1)
      assert.equal("11", button.badge.text:GetText())
      assert.is_true(button.badge:GetWidth() > one)
    end)

    it("falls as an item is awarded and traded, and hides again at zero", function()
      local id = hold(1)
      assert.equal("1", button.badge.text:GetText())
      wow.click(function() assert(ns.Owed.Award(id, { char = "Alice", user = "alice", method = "HR" })) end)
      assert.equal("1", button.badge.text:GetText()) -- awarded, now to trade
      wow.click(function() assert(ns.Owed.Confirm(id)) end)
      assert.is_false(button.badge:IsShown())
    end)

    it("counts an item still on the corpse", function()
      raid()
      wow.state.lootMethod = { "master", 0, 0 }
      wow.state.group = { "Alice" }
      local choker = { link = "|cffa335ee|Hitem:5::::::::60:::::|h[Choker]|h|r", name = "Choker", quality = 4,
        quantity = 1, candidates = { "Alice" }, sourceGuid = "c9" }
      wow.openLoot({ choker })
      wow.fire("LOOT_OPENED")
      assert.equal("1", button.badge.text:GetText())
      wow.closeLoot()
      assert.is_false(button.badge:IsShown())
    end)

    it("adds the requests waiting unseen to the count, and shows for a member with only those", function()
      ns.RollPopup.Unseen = function() return 3 end
      assert.equal("3", hover() and button.badge.text:GetText())
      assert.is_true(button.badge:IsShown())
      hold(1)
      hold(2, "24 minutes", "Alice")
      local lines = hover()
      assert.equal("5", button.badge.text:GetText())
      assert.equal("1 to award · 1 to trade, the first with 24 min left.", lines[4])
      assert.equal("3 waiting for your answer.", lines[6])
      ns.RollPopup.Unseen = function() return 0 end
      hover()
      assert.equal("2", button.badge.text:GetText())
    end)

    it("does not count hand-outs not confirmed, which the tooltip still names", function()
      wow.openLoot({ item("Choker") })
      give(1)
      wow.advance(ns.Tracking.confirmWait)
      hover()
      assert.is_false(button.badge:IsShown())
      assert.equal("1 hand-out not confirmed", hover()[6])
    end)
  end)

  describe("a click", function()
    it("opens and closes the add-on's window, as /bf does", function()
      button.scripts.OnClick(button)
      assert.is_true(ns.Window.frame:IsShown())
      assert.is_false(ns.UI.window:IsShown())
      wow.slash("/bf")
      assert.is_false(ns.Window.frame:IsShown())
      button.scripts.OnClick(button)
      assert.is_true(ns.Window.frame:IsShown())
      button.scripts.OnClick(button)
      assert.is_false(ns.Window.frame:IsShown())
    end)
  end)

  describe("its place", function()
    it("starts at the minimap's lower left", function()
      local point = button.points[1]
      assert.equal(_G.Minimap, point.relativeTo)
      assert.is_true(point.x < 0 and point.y < 0)
      assert.are.near(point.x, point.y, 1e-6)
    end)

    it("follows the cursor while dragged, and keeps the spot through /reload", function()
      -- The minimap's centre is (1300, 800): a cursor straight above it puts the button at 90 degrees.
      wow.state.cursor = { 1300, 900 }
      button.scripts.OnDragStart(button)
      button.scripts.OnUpdate(button)
      assert.is_true(math.abs(button.points[1].x) < 1e-6)
      assert.is_true(button.points[1].y > 0)
      wow.state.cursor = { 1200, 800 }
      button.scripts.OnDragStop(button)
      assert.is_nil(button.scripts.OnUpdate)
      assert.are.near(math.pi, ns.db.ui.minimap.angle, 1e-6)
      reload()
      assert.are.near(-75, button.points[1].x, 1e-6)
      assert.are.near(0, button.points[1].y, 1e-6)
    end)

    it("keeps the place and the hidden choice the old button saved", function()
      ns.db.ui = { minimap = { angle = math.pi / 2 } }
      reload()
      assert.are.near(0, button.points[1].x, 1e-6)
      assert.are.near(75, button.points[1].y, 1e-6)
      assert.is_true(button:IsShown())
      ns.db.ui = { minimap = { angle = 0, hidden = true } }
      reload()
      assert.is_false(button:IsShown())
      assert.is_false(ns.Minimap.IsShown())
    end)

    it("ignores a saved angle that isn't a number", function()
      ns.db.ui = { minimap = { angle = 0 / 0 } }
      reload()
      assert.is_true(button.points[1].x < 0)
      assert.is_true(button:IsShown())
    end)

    it("saves nothing until it is moved or hidden", function()
      button.scripts.OnClick(button)
      button.scripts.OnClick(button)
      assert.is_nil(ns.db.ui and ns.db.ui.minimap)
    end)
  end)

  describe("/bf minimap", function()
    it("hides and shows it, kept through /reload, and the other commands still work", function()
      wow.slash("/bf minimap")
      assert.is_false(button:IsShown())
      assert.is_true(ns.db.ui.minimap.hidden)
      reload()
      assert.is_false(button:IsShown())
      wow.slash("/bf minimap")
      assert.is_true(ns.Minimap.IsShown())
      assert.is_false(ns.db.ui.minimap.hidden)
      wow.printed = {}
      wow.slash("/bf version")
      assert.equal("|cff33ff99Bureaucracy:|r version 0.0.0-dev.", wow.printed[1])
      wow.slash("/bf log")
      assert.equal("|cff33ff99Bureaucracy:|r nothing has been logged this session.", wow.printed[2])
      wow.slash("/bf practice")
      assert.is_true(ns.Practice())
      wow.slash("/bf")
      assert.is_true(ns.Window.frame:IsShown())
    end)

    it("is what Show and IsShown do, for Settings", function()
      ns.Minimap.Show(false)
      assert.is_false(ns.Minimap.IsShown())
      ns.Minimap.Show(true)
      assert.is_true(button:IsShown())
    end)
  end)
end)
