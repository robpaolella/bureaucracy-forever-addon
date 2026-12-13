-- luacheck: max line length 130
-- The toolkit's overlays (#274) against design A's DESIGN.md (Components) and its kit-overlays
-- state (design/212-addon-look): the picker and menu, the tooltip, the minimap button's look, the
-- notice and the small pop-up, and the kit-overlays page of /bf toolkit.
local wow = require("spec.support.wow")

describe("the toolkit's overlays (#274)", function()
  local ns, Kit

  local function start(options)
    ns = wow.start(options)
    Kit = ns.Kit
    wow.advance(0) -- the fonts load
  end

  before_each(function() start() end)

  -- The Kit colour a texture or text is tinted, by name (the first by name of two with one value:
  -- ink-800 and line-faint), and its opacity.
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
  local function tint(box) return nameOf(box.pieces[1].vertexColor), box.pieces[1].vertexColor[4] end
  local function font(text) return text.font.file:match("([^\\]+)%.ttf$"), text.font.size end

  local function showPage()
    wow.slash("/bf toolkit")
    local KitSample = ns.KitSample
    wow.click(function() KitSample.links["kit-overlays"].scripts.OnClick(KitSample.links["kit-overlays"]) end)
    return KitSample.pages["kit-overlays"]
  end

  describe("the kit-overlays page", function()
    it("lists exactly the pieces and states design A shows on it", function()
      assert.equal("Overlays", Kit.PageTitle("kit-overlays"))
      local page = showPage()
      assert.is_nil(page.empty)
      assert.same({
        "picker:open", "menu:selected", "menu:hover", "menu:not-available", "menu:separator", "menu:normal",
        "tooltip:default", "minimap:normal", "minimap:hover", "minimap:tooltip", "notice:default",
        "popup:default",
      }, Kit.Pieces("kit-overlays"))
    end)

    it("draws each piece in the state it lists, with the design's sample words", function()
      local page = showPage()
      assert.equal("open", page.picker.state)
      assert.is_true(page.menu:IsShown())
      local states, words = {}, {}
      for i, row in ipairs(page.menu.rows) do states[i], words[i] = row.state, row.text.text end
      assert.same({ "selected", "hover", "disabled", "normal" }, states)
      assert.same({ "Onyxia's Lair", "Hyjal Summit", "Barrow Deeps", "Not a guild run" }, words)
      assert.equal(1, #page.menu.separators)
      assert.equal("normal", page.minimap.state)
      assert.equal("hover", page.minimapHover.state)
      local lines = {}
      for i, text in ipairs(page.minimapTip.lines) do lines[i] = text.text end
      assert.same(Kit.MINIMAP_TIP, lines)
      assert.equal("Switch to Hyjal Summit?", page.notice.title.text)
      assert.equal("ROLL-OFF", page.popup.eyebrow.text)
      assert.equal("Emberwake Mantle", page.popup.item.text)
    end)

    it("has no text drawn over other text or past its frame", function()
      assert.same({}, wow.overlaps(showPage()))
    end)

    it("scales with the sample page at 60%, 100% and 140%", function()
      local page = showPage()
      for _, scale in ipairs({ 0.6, 1.4, 1.0 }) do
        ns.KitSample.SetScale(scale)
        assert.equal(scale, ns.KitSample.Frame():GetScale())
      end
      assert.is_true(page:IsShown())
    end)
  end)

  describe("the picker and menu", function()
    local picker, menu, picked

    before_each(function()
      picked = {}
      picker = Kit.Picker(UIParent, 200, "Onyxia's Lair")
      menu = Kit.Menu(UIParent, {
        { words = "Onyxia's Lair", sub = "Thu 20:00", selected = true }, { words = "Hyjal Summit" },
        { words = "Barrow Deeps", sub = "Ended", disabled = true }, Kit.SEPARATOR, { words = "Not a guild run" },
      }, function(item) picked[#picked + 1] = item.words end)
      picker.menu = menu
    end)

    it("looks like a field with the caret image, its line teal when open", function()
      assert.equal(28, picker:GetHeight())
      assert.same({ "line-strong", 1 }, { tint(picker.box.line) })
      assert.same({ "ink-700", 1 }, { tint(picker.box.fill) })
      assert.equal(4, picker.box.line.radius)
      assert.same({ "Archivo-Regular", 13 }, { font(picker.text) })
      assert.equal("fg", nameOf(picker.text.textColor))
      assert.equal(Kit.MEDIA .. "Icons\\Caret.tga", picker.caret.texture)
      assert.equal("fg", nameOf(picker.caret.vertexColor))
      assert.is_false(menu:IsShown())
      picker.scripts.OnClick(picker)
      assert.is_true(menu:IsShown())
      assert.equal("open", picker.state)
      assert.equal("teal", (tint(picker.box.line)))
    end)

    it("has the menu's look: ink-800 with a line-strong line, radius 4, items 28 high", function()
      assert.same({ "line-strong", 1 }, { tint(menu.box.line) })
      assert.same({ "ink-800", 1 }, { tint(menu.box.fill) })
      assert.equal(4, menu.box.line.radius)
      assert.equal(220, menu:GetWidth())
      for _, row in ipairs(menu.rows) do
        assert.equal(28, row:GetHeight())
        assert.equal(2, row.fill.radius)
        assert.same({ "Archivo-Regular", 13 }, { font(row.text) })
      end
      -- 1 line and 4 padding at each end, four items and one separator (4, a line, 4).
      assert.equal(2 * 5 + 4 * 28 + 9, menu:GetHeight())
      assert.equal("line", nameOf(menu.separators[1].color))
      assert.same({ "Archivo-Regular", 12 }, { font(menu.rows[1].sub) })
      assert.equal("fg-3", nameOf(menu.rows[1].sub.textColor))
    end)

    it("draws each item's state: normal, hover, selected with the tick, not available", function()
      local selected, normal, disabled = menu.rows[1], menu.rows[2], menu.rows[3]
      assert.same({ "teal-wash", 1 }, { tint(selected.fill) })
      assert.is_true(selected.tick:IsShown())
      assert.equal(Kit.MEDIA .. "Icons\\Tick.tga", selected.tick.texture)
      assert.equal("fg", nameOf(selected.text.textColor))
      assert.equal(0, select(2, tint(normal.fill)))
      assert.is_false(normal.tick:IsShown())
      assert.equal("fg-2", nameOf(normal.text.textColor))
      normal.scripts.OnEnter(normal)
      assert.same({ "ink-700", 1 }, { tint(normal.fill) })
      assert.equal("fg", nameOf(normal.text.textColor))
      normal.scripts.OnLeave(normal)
      assert.equal("normal", normal.state)
      assert.equal("disabled", disabled.state)
      assert.equal("fg-3", nameOf(disabled.text.textColor))
      assert.equal(0, select(2, tint(disabled.fill)))
      assert.is_nil(disabled.scripts.OnEnter)
      assert.is_nil(disabled.scripts.OnClick)
    end)

    it("picks an item on a click and closes", function()
      Kit.OpenMenu(menu, picker)
      menu.rows[2].scripts.OnClick(menu.rows[2])
      assert.same({ "Hyjal Summit" }, picked)
      assert.is_false(menu:IsShown())
      assert.equal("closed", picker.state)
      assert.is_false(Kit.catcher:IsShown())
    end)

    it("closes on Esc, before the window behind it", function()
      wow.slash("/bf toolkit")
      Kit.OpenMenu(menu, picker)
      wow.escape()
      assert.is_false(menu:IsShown())
      assert.equal("closed", picker.state)
      assert.is_false(Kit.catcher:IsShown())
      assert.is_true(ns.KitSample.Frame():IsShown())
      wow.escape()
      assert.is_false(ns.KitSample.Frame():IsShown())
    end)

    it("closes on a click outside it, without picking", function()
      Kit.OpenMenu(menu, picker)
      local catcher = Kit.catcher
      assert.is_true(catcher:IsShown())
      assert.equal("FULLSCREEN_DIALOG", menu.strata)
      catcher.scripts.OnMouseDown(catcher, "LeftButton")
      assert.is_false(menu:IsShown())
      assert.same({}, picked)
      assert.equal("closed", picker.state)
      assert.is_false(catcher:IsShown())
    end)

    it("scrolls a list longer than its greatest height inside it, with the thumb", function()
      local items = { { words = "Award to", disabled = true } }
      for i = 1, 14 do items[#items + 1] = { words = "Name " .. i } end
      items[#items + 1] = Kit.SEPARATOR
      items[#items + 1] = { words = "Far Away", sub = "not at the kill", disabled = true }
      local long = Kit.Menu(UIParent, items, function(item) picked[#picked + 1] = item.words end, 280, 300)
      assert.equal(300, long:GetHeight())
      assert.equal(280, long:GetWidth())
      assert.equal(16, #long.rows)
      assert.equal(long.content, long.rows[1]:GetParent())
      assert.equal(long.content, long.scroll.scrollChild)
      assert.equal(16 * 28 + 9, long.content:GetHeight())
      assert.equal(300 - 10, long.scroll:GetHeight())
      assert.equal(280 - 2 - 4 - 10, long.rows[1]:GetWidth())
      assert.is_true(long.track:IsShown())
      long.scroll.scripts.OnMouseWheel(long.scroll, -1)
      assert.equal(28, long.scroll:GetVerticalScroll())
      for _ = 1, 20 do long.scroll.scripts.OnMouseWheel(long.scroll, -1) end
      assert.equal(16 * 28 + 9 - 290, long.scroll:GetVerticalScroll())
      Kit.OpenMenu(long, nil)
      long.rows[15].scripts.OnClick(long.rows[15])
      assert.same({ "Name 14" }, picked)
      assert.is_false(long:IsShown())
      -- A short list doesn't scroll.
      assert.is_nil(menu.scroll)
      assert.equal(menu, menu.rows[1]:GetParent())
    end)

    it("closes any other open menu when one opens", function()
      local other = Kit.Menu(UIParent, { { words = "Pass" } })
      Kit.OpenMenu(menu, picker)
      Kit.OpenMenu(other, nil)
      assert.is_false(menu:IsShown())
      assert.is_true(other:IsShown())
      assert.is_true(Kit.catcher:IsShown())
    end)
  end)

  describe("the tooltip", function()
    it("has a 13 semibold fg line, then 12 fg-2, then 12 fg-3, in ink-800 at radius 4", function()
      local tip = Kit.Tooltip(UIParent, { "Award", "Only the loot master can award.", "The loot master is X.", "More." })
      local looks = {}
      for i, text in ipairs(tip.lines) do
        local file, size = font(text)
        looks[i] = { file, size, nameOf(text.textColor) }
      end
      assert.same({
        { "Archivo-SemiBold", 13, "fg" }, { "Archivo-Regular", 12, "fg-2" }, { "Archivo-Regular", 12, "fg-3" },
        { "Archivo-Regular", 12, "fg-3" },
      }, looks)
      assert.same({ "line-strong", 1 }, { tint(tip.box.line) })
      assert.same({ "ink-800", 1 }, { tint(tip.box.fill) })
      assert.equal(4, tip.box.line.radius)
      assert.equal(-(1 + 8), tip.lines[1].points[1].y)
      assert.equal(1 + 10, tip.lines[1].points[1].x)
    end)

    it("is no wider than 260, wrapping longer lines", function()
      local tip = Kit.Tooltip(UIParent, { "Award", string.rep("A long reason. ", 10) })
      assert.equal(260, tip:GetWidth())
      assert.equal(260 - 22, tip.lines[2].width)
      local short = Kit.Tooltip(UIParent, { "Award" })
      assert.equal(5 * 6 + 22, short:GetWidth())
    end)
  end)

  describe("the minimap button's look", function()
    it("is the round logo at 30 in a 32 circle with a line-strong ring", function()
      local button = Kit.MinimapButton(UIParent)
      assert.same({ 32, 32 }, { button:GetWidth(), button:GetHeight() })
      assert.equal(Kit.MEDIA .. "Circle.tga", button.ring.texture)
      assert.same({ 32, 32 }, { button.ring.width, button.ring.height })
      assert.equal("line-strong", nameOf(button.ring.vertexColor))
      assert.equal(Kit.MEDIA .. "Logo.tga", button.logo.texture)
      assert.same({ 30, 30 }, { button.logo.width, button.logo.height })
    end)

    it("on hover has a sand-dim ring, a brighter logo and its three tooltip lines", function()
      local button = Kit.MinimapButton(UIParent)
      local dim = button.logo.vertexColor[1]
      button.scripts.OnEnter(button)
      assert.equal("hover", button.state)
      assert.equal("sand-dim", nameOf(button.ring.vertexColor))
      assert.is_true(button.logo.vertexColor[1] > dim)
      local tip = Kit.sharedTooltip
      assert.is_true(tip:IsShown())
      assert.equal(button, tip.owner)
      local lines = {}
      for _, text in ipairs(tip.lines) do
        if text:IsShown() then lines[#lines + 1] = text.text end
      end
      assert.same({ "Bureaucracy Forever", "Click to open or close the window.", "Drag to move this button." }, lines)
      button.scripts.OnLeave(button)
      assert.equal("line-strong", nameOf(button.ring.vertexColor))
      assert.equal(dim, button.logo.vertexColor[1])
      assert.is_false(tip:IsShown())
    end)
  end)

  describe("the notice", function()
    local notice, ran

    before_each(function()
      ran = {}
      notice = Kit.Notice({
        title = "Switch to Hyjal Summit?", text = "You have 12 awards for Onyxia's Lair.",
        actions = {
          { words = "Keep Onyxia's Lair", onClick = function() ran[#ran + 1] = "keep" end },
          { words = "Switch", primary = true, onClick = function() ran[#ran + 1] = "switch" end },
        },
        onClose = function() ran[#ran + 1] = "closed" end,
      })
    end)

    it("is 420 wide in the middle of the screen, ink-800 at radius 8, with a 20 Newsreader title", function()
      assert.equal(420, notice:GetWidth())
      assert.same({ "CENTER", UIParent, "CENTER", 0, 0 }, { notice.points[1].point, notice.points[1].relativeTo,
        notice.points[1].relativePoint, notice.points[1].x, notice.points[1].y })
      assert.same({ "line-strong", 1 }, { tint(notice.box.line) })
      assert.same({ "ink-800", 1 }, { tint(notice.box.fill) })
      assert.equal(8, notice.box.line.radius)
      assert.same({ "Newsreader-Regular", 20 }, { font(notice.title) })
      assert.equal("fg", nameOf(notice.title.textColor))
      assert.same({ "Archivo-Regular", 13 }, { font(notice.text) })
      assert.equal("fg-2", nameOf(notice.text.textColor))
      assert.same({ 20, -20 }, { notice.title.points[1].x, notice.title.points[1].y })
    end)

    it("has its actions on the right, the main one primary, and × at the top right", function()
      local keep, switch = notice.actions[1], notice.actions[2]
      assert.same({ "TOPRIGHT", notice, -20 }, { switch.points[1].point, switch.points[1].relativeTo, switch.points[1].x })
      assert.same({ "TOPRIGHT", switch, "TOPLEFT", -8 },
        { keep.points[1].point, keep.points[1].relativeTo, keep.points[1].relativePoint, keep.points[1].x })
      assert.same({ "sand", 1 }, { tint(switch.box) })
      assert.equal("ink-950", nameOf(switch.text.textColor))
      assert.same({ "Archivo-SemiBold", 13 }, { font(switch.text) })
      assert.same({ 28, 6 * 6 + 28 }, { switch:GetHeight(), switch:GetWidth() })
      assert.equal("line-strong", (tint(keep.box.line)))
      assert.equal("fg", nameOf(keep.text.textColor))
      switch.scripts.OnEnter(switch)
      assert.equal("sand-hover", (tint(switch.box)))
      local close = notice.close
      assert.equal("×", close.text.text)
      assert.same({ "Archivo-Regular", 20 }, { font(close.text) })
      assert.equal("fg-2", nameOf(close.text.textColor))
      assert.same({ 28, 28 }, { close:GetWidth(), close:GetHeight() })
      assert.same({ "TOPRIGHT", -10, -10 }, { close.points[1].point, close.points[1].x, close.points[1].y })
      close.scripts.OnEnter(close)
      assert.same({ "ink-800", 1 }, { tint(close.fill) })
      assert.equal("fg", nameOf(close.text.textColor))
    end)

    it("is hidden by an action, after it runs, or by × with its onClose", function()
      notice.actions[2].scripts.OnClick(notice.actions[2])
      assert.same({ "switch" }, ran)
      assert.is_false(notice:IsShown())
      notice:Show()
      notice.close.scripts.OnClick(notice.close)
      assert.same({ "switch", "closed" }, ran)
      assert.is_false(notice:IsShown())
    end)
  end)

  describe("the small pop-up", function()
    local VIEW = {
      eyebrow = "Roll-off", item = { name = "Emberwake Mantle", icon = 134400, color = { 0.7, 0.4, 0.9 } },
      text = "You soft-reserved this. Roll 1 to 100, or pass.",
      actions = { { words = "Pass" }, { words = "Roll", primary = true } }, place = "roll-off",
    }

    it("is 300 wide, ink-800 at radius 8: an eyebrow, the item, a sentence and buttons on the right", function()
      local popup = Kit.Popup(VIEW)
      assert.equal(300, popup:GetWidth())
      assert.same({ "line-strong", 1 }, { tint(popup.box.line) })
      assert.same({ "ink-800", 1 }, { tint(popup.box.fill) })
      assert.equal(8, popup.box.line.radius)
      assert.equal("ROLL-OFF", popup.eyebrow.text)
      assert.same({ "Cinzel-SemiBold", 10 }, { font(popup.eyebrow) })
      assert.equal("sand", nameOf(popup.eyebrow.textColor))
      assert.equal(134400, popup.icon.texture)
      assert.same({ 0.7, 0.4, 0.9 }, popup.item.textColor)
      assert.same({ "Archivo-Medium", 13 }, { font(popup.item) })
      assert.same({ "Archivo-Regular", 13 }, { font(popup.text) })
      assert.equal(300 - 30, popup.text.width)
      assert.same({ "TOPRIGHT", popup, -15 },
        { popup.actions[2].points[1].point, popup.actions[2].points[1].relativeTo, popup.actions[2].points[1].x })
      assert.equal("sand", (tint(popup.actions[2].box)))
      assert.equal("×", popup.close.text.text)
      assert.same({ 20, 20 }, { popup.close:GetWidth(), popup.close:GetHeight() })
      assert.same({ "TOPRIGHT", -15, -13 }, { popup.close.points[1].point, popup.close.points[1].x,
        popup.close.points[1].y })
    end)

    it("is movable, and its place is kept through /reload", function()
      local popup = Kit.Popup(VIEW)
      assert.is_true(popup:GetScript("OnDragStart") == popup.StartMoving)
      popup.scripts.OnDragStart(popup)
      popup.center = { 1200, 300 } -- the officer drags it
      popup.scripts.OnDragStop(popup)
      assert.is_false(popup.moving)
      start({ saved = { BureaucracyForeverDB = _G.BureaucracyForeverDB } })
      local again = Kit.Popup(VIEW)
      assert.same({ "CENTER", UIParent, "CENTER", 1200 - 960, 300 - 540 }, { again.points[1].point,
        again.points[1].relativeTo, again.points[1].relativePoint, again.points[1].x, again.points[1].y })
      local other = Kit.Popup({ eyebrow = "Other", item = VIEW.item, text = "", place = "other" })
      assert.same({ 0, 0 }, { other.points[1].x, other.points[1].y })
    end)

    it("ignores a kept place that would leave it off the screen", function()
      start({ saved = { BureaucracyForeverDB = { popups = { ["roll-off"] = { x = 900, y = 0 } } } } })
      local popup = Kit.Popup(VIEW)
      assert.same({ 0, 0 }, { popup.points[1].x, popup.points[1].y })
    end)

    it("is hidden by × with its onClose", function()
      local closed = false
      local popup = Kit.Popup({ eyebrow = "Roll-off", item = VIEW.item, text = "x",
        onClose = function() closed = true end })
      popup.close.scripts.OnClick(popup.close)
      assert.is_false(popup:IsShown())
      assert.is_true(closed)
    end)
  end)

  it("leaves today's notice as it is, and draws the minimap button (#275)", function()
    assert.is_function(ns.Notice.Raise)
    assert.equal("BureaucracyForeverMinimapButton", ns.Minimap.button.name)
    assert.equal(Kit.size.minimap.button, ns.Minimap.button:GetWidth())
  end)
end)
