-- The minimap button (#275): design A's look and tooltip (design/212-addon-look, DESIGN.md
-- Components: Minimap button), the click and drag, the place and shown state kept where the old
-- button kept them, the not-confirmed badge and tooltip lines kept from it, and /bf minimap.
local wow = require("spec.support.wow")

local function item(name)
  return { link = "[" .. name .. "]", name = name, quality = 4, quantity = 1, candidates = { "Alice" } }
end

describe("the minimap button (#275)", function()
  local ns, Kit, button

  local function start(options)
    ns = wow.start(options)
    Kit = ns.Kit
    button = ns.Minimap.button
    wow.advance(0) -- the fonts load
  end

  local function reload() start({ saved = { BureaucracyForeverDB = ns.db } }) end

  before_each(function() start() end)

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

  describe("its tooltip", function()
    it("names the raid after design A's lines, with nothing loaded", function()
      assert.same({ "Bureaucracy Forever", "Click to open or close the window.", "Drag to move this button.",
        "No raids loaded." }, hover())
    end)

    it("names the selected raid, or why there is none", function()
      ns.Selection.ChooseOff()
      assert.equal("Not a guild run.", hover()[4])
    end)

    it("counts hand-outs not confirmed, in singular and plural, and one that timed out", function()
      wow.openLoot({ item("Choker"), item("Ring") })
      give(1)
      assert.equal("1 hand-out not confirmed", hover()[5])
      give(2)
      assert.equal("2 hand-outs not confirmed", hover()[5])
      wow.advance(ns.Tracking.confirmWait)
      assert.equal("2 hand-outs not confirmed", hover()[5])
      assert.equal(5, #hover())
    end)
  end)

  describe("the not-confirmed badge", function()
    -- As the old badge did, it is drawn again when a hand-out times out, is confirmed, or on hover.
    it("is hidden at none and shows the count above it, in the stop colour", function()
      assert.is_false(button.badge:IsShown())
      wow.openLoot({ item("Choker"), item("Ring") })
      give(1)
      wow.advance(ns.Tracking.confirmWait)
      assert.is_true(button.badge:IsShown())
      assert.equal(1, button.badge.text:GetText())
      give(2)
      hover()
      assert.equal(2, button.badge.text:GetText())
      assert.equal("stop", nameOf(button.badge.dot.vertexColor))
      assert.equal("ink-950", nameOf(button.badge.text.textColor))
    end)

    it("hides again once the hand-outs are confirmed", function()
      wow.openLoot({ item("Choker") })
      give(1)
      hover()
      assert.is_true(button.badge:IsShown())
      wow.fire("LOOT_SLOT_CLEARED", 1)
      wow.fire("CHAT_MSG_LOOT", "Alice receives loot: [Choker].")
      assert.is_false(button.badge:IsShown())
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
