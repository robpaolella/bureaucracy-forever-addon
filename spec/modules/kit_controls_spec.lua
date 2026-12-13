-- luacheck: max line length 130
-- The toolkit's controls (#272) against design A's Components (design/212-addon-look/DESIGN.md),
-- and the kit-controls page of /bf toolkit.
local wow = require("spec.support.wow")

describe("the toolkit's controls (#272)", function()
  local ns, Kit, C, parent

  before_each(function()
    ns = wow.start()
    Kit, C = ns.Kit, ns.KitControls
    wow.advance(0) -- the fonts load
    parent = CreateFrame("Frame", nil, UIParent)
  end)

  local function rgba(name, alpha)
    local r, g, b = Kit.Color(name)
    return { r, g, b, alpha or 1 }
  end
  local function rgb(name) return { Kit.Color(name) } end
  -- A bordered box's line and fill colours (each box's middle piece).
  local function tints(box) return { box.line.pieces[5].vertexColor, box.fill.pieces[5].vertexColor } end
  local function font(text) return text.font.file:match("([^\\]+)%.ttf$"), text.font.size end
  local function run(frame, script, ...) frame.scripts[script](frame, ...) end

  describe("buttons", function()
    -- DESIGN.md, Components, Buttons: each kind's look normal and on hover, with no fill the ground's
    -- colour and no line the fill's.
    local LOOKS = {
      primary = { normal = { "sand", "sand", "ink-950" }, hover = { "sand-hover", "sand-hover", "ink-950" } },
      secondary = { normal = { "line-strong", "ink-950", "fg" }, hover = { "line-strong", "ink-800", "fg" } },
      quiet = { normal = { nil, nil, "fg-2" }, hover = { "ink-800", "ink-800", "fg" } },
      danger = { normal = { "stop-line", "ink-950", "stop" }, hover = { "stop-line", "stop-wash", "stop" } },
    }

    local function check(button, look)
      local line, fill = look[1], look[2]
      assert.same({ line and rgba(line) or rgba("ink-950", 0), fill and rgba(fill) or rgba("ink-950", 0) },
        tints(button.box))
      assert.same(rgb(look[3]), button.label.textColor)
    end

    it("draws each kind normal, hover and pressed, changing only what DESIGN.md says", function()
      for kind, looks in pairs(LOOKS) do
        local button = C.Button(parent, kind, "Award")
        assert.equal("normal", button.state)
        check(button, looks.normal)
        assert.equal(0, button.label.points[1].y)
        run(button, "OnEnter")
        assert.equal("hover", button.state)
        check(button, looks.hover)
        run(button, "OnMouseDown")
        assert.equal("pressed", button.state)
        check(button, looks.hover)
        assert.equal(-1, button.label.points[1].y)
        run(button, "OnMouseUp")
        assert.equal("normal", button.state)
        run(button, "OnLeave")
        check(button, looks.normal)
      end
    end)

    it("is 28 high with 14 sides in Archivo SemiBold 13, or small: 24, 10 and 12", function()
      local button = C.Button(parent, "primary", "Award")
      assert.same({ 28, 5 * 6 + 28 }, { button:GetHeight(), button:GetWidth() })
      assert.same({ "Archivo-SemiBold", 13 }, { font(button.label) })
      local small = C.Button(parent, "primary", "Award", { small = true })
      assert.same({ 24, 5 * 6 + 20 }, { small:GetHeight(), small:GetWidth() })
      assert.same({ "Archivo-SemiBold", 12 }, { font(small.label) })
    end)

    it("sits on the ground it's given, and refuses a kind it doesn't have", function()
      check(C.Button(parent, "secondary", "Change raid", { ground = "ink-850" }), { "line-strong", "ink-850", "fg" })
      assert.has_error(function() C.Button(parent, "loud", "Award") end, "KitControls: no button kind loud")
    end)

    it("refuses to be disabled without a reason", function()
      local button = C.Button(parent, "primary", "Award")
      for _, reason in ipairs({ false, "", "  " }) do
        assert.has_error(function() C.DisableButton(button, reason or nil) end,
          "KitControls: a disabled button needs a reason")
      end
      assert.is_true(button:IsEnabled())
    end)

    it("disabled, draws ink-700 with fg-3 and no line, its reason under it, and ignores the mouse", function()
      local clicked = 0
      local button = C.Button(parent, "danger", "Discard", { onClick = function() clicked = clicked + 1 end })
      C.DisableButton(button, "Nothing to discard.")
      assert.is_false(button:IsEnabled())
      assert.equal("disabled", button.state)
      check(button, { "ink-700", "ink-700", "fg-3" })
      assert.equal("Nothing to discard.", button.reasonText.text)
      assert.same({ "Archivo-Regular", 12 }, { font(button.reasonText) })
      assert.same(rgb("fg-3"), button.reasonText.textColor)
      assert.same({ "TOPLEFT", button, "BOTTOMLEFT", -4 }, { button.reasonText.points[1].point,
        button.reasonText.points[1].relativeTo, button.reasonText.points[1].relativePoint, button.reasonText.points[1].y })
      run(button, "OnEnter")
      run(button, "OnMouseDown")
      assert.equal("disabled", button.state)
      C.EnableButton(button)
      assert.is_true(button:IsEnabled())
      assert.is_false(button.reasonText:IsShown())
      check(button, LOOKS.danger.normal)
    end)

    it("can give its reason in its tooltip instead", function()
      local button = C.Button(parent, "primary", "Award")
      C.DisableButton(button, "Only the loot master can award.", "tooltip")
      assert.is_nil(button.reasonText)
      run(button, "OnEnter")
      assert.same({ "Award", "Only the loot master can award." }, GameTooltip.lines)
      assert.equal(button, GameTooltip.owner)
      assert.is_true(GameTooltip:IsShown())
      run(button, "OnLeave")
      assert.is_false(GameTooltip:IsShown())
    end)

    it("held in a state by Pin, no longer follows the mouse", function()
      local button = C.Button(parent, "primary", "Award")
      C.Pin(button, "hover")
      run(button, "OnLeave")
      assert.equal("hover", button.state)
    end)
  end)

  it("draws the close mark: × in Archivo 20 fg-2 in a 28 square, hover an ink-800 fill and fg", function()
    local closed = false
    local close = C.Close(parent, function() closed = true end)
    assert.same({ 28, 28, "×" }, { close:GetWidth(), close:GetHeight(), close.label.text })
    assert.same({ "Archivo-Regular", 20 }, { font(close.label) })
    assert.same({ rgba("ink-800", 0), rgb("fg-2") }, { close.box.pieces[5].vertexColor, close.label.textColor })
    run(close, "OnEnter")
    assert.same({ rgba("ink-800"), rgb("fg") }, { close.box.pieces[5].vertexColor, close.label.textColor })
    run(close, "OnClick")
    assert.is_true(closed)
  end)

  it("draws a toggle off, on and disabled, with the word beside it, and turns on a click", function()
    local turned
    local toggle = C.Toggle(parent, false, function(on) turned = on end)
    assert.same({ 36, 20 }, { toggle.track:GetWidth(), toggle.track:GetHeight() })
    assert.same({ 14, 14 }, { toggle.knob:GetWidth(), toggle.knob:GetHeight() })
    assert.same({ rgba("line-strong"), rgba("ink-700") }, tints(toggle.box))
    assert.same(rgba("fg-3"), toggle.knob.vertexColor)
    assert.same({ "Off", "LEFT", 3 }, { toggle.word.text, toggle.knob.points[1].point, toggle.knob.points[1].x })
    run(toggle, "OnClick")
    assert.is_true(turned)
    assert.same({ rgba("teal-dim"), rgba("teal-dim") }, tints(toggle.box))
    assert.same(rgba("teal"), toggle.knob.vertexColor)
    assert.same({ "On", "RIGHT", -3 }, { toggle.word.text, toggle.knob.points[1].point, toggle.knob.points[1].x })
    C.SetDisabled(toggle, true)
    assert.same({ false, 0.5, 1 }, { toggle:IsEnabled(), toggle.track:GetAlpha(), toggle:GetAlpha() })
    C.SetDisabled(toggle, false)
    assert.same({ true, 1 }, { toggle:IsEnabled(), toggle.track:GetAlpha() })
  end)

  it("draws a checkbox off, ticked with the tick image, and disabled, and ticks on a click", function()
    local ticked
    local box = C.Checkbox(parent, "Skip people who declined", false, function(on) ticked = on end)
    assert.same({ 16, 16, 2 }, { box.square:GetWidth(), box.square:GetHeight(), box.box.line.radius })
    assert.same({ rgba("line-strong"), rgba("ink-700") }, tints(box.box))
    assert.is_false(box.tick:IsShown())
    assert.same({ "Archivo-Regular", 13 }, { font(box.label) })
    run(box, "OnClick")
    assert.is_true(ticked)
    assert.same({ rgba("teal"), rgba("teal") }, tints(box.box))
    assert.is_true(box.tick:IsShown())
    assert.equal(Kit.MEDIA .. "Icons\\Tick.tga", box.tick.texture)
    assert.same(rgba("ink-950"), box.tick.vertexColor)
    C.SetDisabled(box, true)
    assert.same({ false, 0.5 }, { box:IsEnabled(), box:GetAlpha() })
  end)

  describe("text fields", function()
    it("shows its label above and placeholder until typed in, and a teal line while typing", function()
      local field = C.Field(parent, 300, { label = "Raid", placeholder = "Paste Copy reserves here", hint = "From the site." })
      assert.same({ 300, 28 }, { field:GetWidth(), field:GetHeight() })
      assert.same({ "RAID", "Archivo-SemiBold", 11 }, { field.label.text, font(field.label) })
      assert.same(rgb("fg-2"), field.label.textColor)
      assert.same({ "Paste Copy reserves here", true }, { field.placeholder.text, field.placeholder:IsShown() })
      assert.same(rgb("fg-3"), field.placeholder.textColor)
      assert.same({ "normal", "From the site." }, { field.state, field.note.text })
      assert.same({ rgba("line-strong"), rgba("ink-700") }, tints(field.box))
      run(field, "OnEditFocusGained")
      assert.equal("typing", field.state)
      assert.same({ rgba("teal"), rgba("ink-700") }, tints(field.box))
      field:SetText("Onyxia")
      run(field, "OnTextChanged", true)
      assert.is_false(field.placeholder:IsShown())
      run(field, "OnEditFocusLost")
      assert.equal("normal", field.state)
    end)

    it("not valid, draws a stop line on stop-wash with the error in place of the hint", function()
      local field = C.Field(parent, 300, { hint = "From the site." })
      C.SetFieldError(field, "This isn't reserves from the site.")
      assert.same({ "invalid", "This isn't reserves from the site." }, { field.state, field.note.text })
      assert.same({ rgba("stop"), rgba("stop-wash") }, tints(field.box))
      assert.same(rgb("stop"), field.note.textColor)
      C.SetFieldError(field, nil)
      assert.same({ "normal", "From the site." }, { field.state, field.note.text })
      assert.same(rgb("fg-3"), field.note.textColor)
    end)

    it("to copy, is read-only on ink-800 with its text selected and how to copy it under it", function()
      local field = C.Field(parent, 300, { copy = "BFA1;12" })
      assert.same({ "copy", "BFA1;12", true }, { field.state, field:GetText(), field.highlighted })
      assert.same({ rgba("line"), rgba("ink-800") }, tints(field.box))
      assert.equal("Press Ctrl+C to copy.", field.note.text)
      field:SetText("BFA1;1")
      field.highlighted = false
      run(field, "OnTextChanged", true)
      assert.same({ "BFA1;12", true }, { field:GetText(), field.highlighted })
    end)

    it("to copy, can say its own hint in place of how to copy it", function()
      local hint = "12 awards and 1 undo, selected. Press Ctrl+C."
      local field = C.Field(parent, 300, { copy = "BFA1;12", copyHint = hint })
      assert.equal(hint, field.note.text)
      run(field, "OnEditFocusLost")
      assert.equal(hint, field.note.text)
    end)

    it("as a paste box is 56 high", function()
      assert.equal(56, C.Field(parent, 300, { paste = true }):GetHeight())
    end)
  end)

  it("draws a segmented control 4 apart, unselected, hover and selected, and selects on a click", function()
    local chose
    local control = C.Segmented(parent, { "60%", "100%" }, "100%", function(value) chose = value end)
    local a, b = control.segments[1], control.segments[2]
    assert.same({ 28, 3 * 6 + 20 }, { a:GetHeight(), a:GetWidth() })
    assert.equal(a:GetWidth() + 4, b.points[1].x)
    assert.same({ rgba("line-strong"), rgba("ink-800") }, tints(a.box))
    assert.same(rgb("fg-2"), a.label.textColor)
    assert.same({ rgba("teal"), rgba("teal-wash") }, tints(b.box))
    assert.same(rgb("fg"), b.label.textColor)
    run(a, "OnEnter")
    assert.same({ "hover", rgba("ink-700") }, { a.state, a.box.fill.pieces[5].vertexColor })
    run(b, "OnEnter")
    assert.equal("selected", b.state)
    run(a, "OnClick")
    assert.same({ "60%", "selected", "unselected" }, { chose, a.state, b.state })
  end)

  it("draws a header link in Archivo Medium 14: fg-2, hover fg, selected fg with a 2-unit sand line", function()
    local link = C.HeaderLink(parent, "Loot")
    assert.same({ 52, 4 * 6 + 24 }, { link:GetHeight(), link:GetWidth() })
    assert.same({ "Archivo-Medium", 14 }, { font(link.text) })
    assert.same({ rgb("fg-2"), false }, { link.text.textColor, link.underline:IsShown() })
    run(link, "OnEnter")
    assert.same({ rgb("fg"), false }, { link.text.textColor, link.underline:IsShown() })
    C.SelectLink(link, true)
    run(link, "OnLeave")
    assert.same({ "selected", rgb("fg"), true }, { link.state, link.text.textColor, link.underline:IsShown() })
    assert.same({ 2, { Kit.Color("sand") } }, { link.underline:GetHeight(), { unpack(link.underline.color, 1, 3) } })
  end)

  describe("sizing to the words (#293)", function()
    -- The first /bf toolkit of a session: Controls is built before the fonts have loaded, and the fonts'
    -- first use leaves a text with no font (measuring 0) until it is given its font again.
    local function firstPage()
      ns = wow.start()
      Kit, C = ns.Kit, ns.KitControls
      wow.slash("/bf toolkit")
    end

    -- Every text inside a button, toggle, segment, link or pill is narrower than the piece around it.
    local function undersized()
      local bad = {}
      for _, text in ipairs(wow.allFrames()) do
        local p = text.parent
        if text.kind == "FontString" and (text.text or "") ~= "" and p and p.kind == "Button" and p.width
          and p.scripts.OnClick and text.font and text.font.file:find("Media", 1, true) then
          if p:GetWidth() < #text.text * 6 then bad[#bad + 1] = text.text end
        end
      end
      return bad
    end

    local function ready()
      wow.advance(0)
      wow.advance(0)
    end

    it("sizes every control to its words when the page is drawn before the fonts load", function()
      firstPage()
      ready()
      assert.same({}, undersized())
      local widths = {}
      for _, f in ipairs(wow.allFrames()) do
        if f.label and f.label.text == "Change raid" then widths[#widths + 1] = f:GetWidth() end
      end
      assert.is_true(#widths >= 4)
      for _, w in ipairs(widths) do assert.is_true(w == 11 * 6 + 28 or w == 11 * 6 + 20) end
    end)

    it("sizes them when the texts can't be measured until later, then lays the page out", function()
      firstPage()
      wow.state.unmeasurable = true
      ready()
      wow.advance(0.1)
      wow.state.unmeasurable = false
      wow.advance(0.1)
      assert.same({}, undersized())
    end)

    it("measures a control built on a page that is hidden, when it is shown", function()
      ns = wow.start()
      Kit, C = ns.Kit, ns.KitControls
      ready()
      wow.state.unmeasurable = true
      local hidden = CreateFrame("Frame", nil, UIParent)
      hidden:Hide()
      local button = C.Button(hidden, "primary", "Award")
      wow.state.unmeasurable = false
      assert.equal(0, button:GetWidth())
      Kit.Remeasure()
      assert.equal(5 * 6 + 28, button:GetWidth())
    end)

    -- #301: the row drew nothing in the game: a reason line anchored to a button with no place of its
    -- own doesn't measure there, and the buttons were placed only after it measured.
    local function disabledRow()
      local award, copy
      for _, f in ipairs(wow.allFrames()) do
        if f.reasonText and f.reasonText.text == "Only the loot master can award." then award = f end
        if f.reasonText and f.reasonText.text == "No awards to copy yet." then copy = f end
      end
      return award, copy
    end

    it("places the disabled buttons row, with its reasons", function()
      firstPage()
      ready()
      local award, copy = disabledRow()
      assert.is_truthy(award)
      assert.equal(1, #award.points)
      assert.equal(-188, award.points[1].y)
      assert.is_true(award.reasonText:IsShown())
      assert.equal(1, #copy.points)
      -- side by side: Copy awards hangs off the right end of Award's reason line, 10 across, a
      -- button and its gap up, so it is on Award's row
      local at = copy.points[1]
      assert.equal(award.reasonText, at.relativeTo)
      assert.same({ "TOPLEFT", "TOPRIGHT", 10, 32 }, { at.point, at.relativePoint, at.x, at.y })
      assert.is_true(copy:GetWidth() > 0)
      assert.is_true(copy.reasonText:IsShown())
    end)

    it("keeps Copy awards on Award's row, right of its reason, at 60%, 100% and 140%, measured or not", function()
      for _, stuck in ipairs({ false, true }) do
        ns = wow.start()
        Kit, C = ns.Kit, ns.KitControls
        wow.state.fontsStuck = stuck
        wow.slash("/bf toolkit")
        if not stuck then ready() end
        local award, copy = disabledRow()
        if not stuck then assert.is_true(copy:GetWidth() > 0) end
        for _, scale in ipairs({ 0.6, 1.0, 1.4 }) do
          ns.KitSample.SetScale(scale)
          -- a place hung off the reason line moves with the card, so it is the same at each scale
          assert.equal(1, #copy.points)
          assert.equal(award.reasonText, copy.points[1].relativeTo)
          assert.same({ "TOPLEFT", "TOPRIGHT", 10, 32 },
            { copy.points[1].point, copy.points[1].relativePoint, copy.points[1].x, copy.points[1].y })
          assert.equal(copy:GetParent(), award:GetParent())
          assert.is_true(copy:IsShown() and copy.reasonText:IsShown())
        end
      end
    end)

    it("places the disabled buttons and their reasons even when no text can be measured", function()
      firstPage()
      wow.state.fontsStuck = true
      local award, copy = disabledRow()
      for _, button in ipairs({ award, copy }) do
        assert.equal(1, #button.points)
        assert.is_true(button.reasonText:IsShown())
        assert.same({ "TOPLEFT", button, "BOTTOMLEFT", -4 }, { button.reasonText.points[1].point,
          button.reasonText.points[1].relativeTo, button.reasonText.points[1].relativePoint,
          button.reasonText.points[1].y })
      end
      -- and side by side: Copy awards hangs off Award's reason line, whatever it measures
      assert.equal(award.reasonText, copy.points[1].relativeTo)
    end)

    it("makes the paste box 56 high, and keeps it so if the game resizes it", function()
      ns = wow.start()
      Kit, C = ns.Kit, ns.KitControls
      ready()
      local paste = C.Field(UIParent, 300, { paste = true })
      assert.equal(56, paste:GetHeight())
      paste:SetHeight(16)
      assert.equal(56, paste:GetHeight())
    end)

    it("spaces wrapped lines at design A's pitch: 1.5 × the size, 1.4 × in the paste box", function()
      ns = wow.start()
      Kit, C = ns.Kit, ns.KitControls
      ready()
      local body = Kit.Text(UIParent, "body")
      assert.is_near(13 * (1.5 - 1.2), body:GetSpacing(), 0.001)
      local help = Kit.Text(UIParent, "help")
      assert.is_near(12 * 0.3, help:GetSpacing(), 0.001)
      local paste = C.Field(UIParent, 300, { paste = true })
      assert.is_near(13 * (1.4 - 1.2), paste:GetSpacing(), 0.001)
    end)
  end)

  describe("the kit-controls page", function()
    -- Every piece and state design A's kit-controls state shows (approved-kit-controls-default-1440.png),
    -- with the segmented control's hover from DESIGN.md.
    local PIECES = {
      "button-primary:normal", "button-primary:hover", "button-primary:pressed", "button-primary:small",
      "button-secondary:normal", "button-secondary:hover", "button-secondary:pressed", "button-secondary:small",
      "button-quiet:normal", "button-quiet:hover", "button-quiet:pressed", "button-quiet:small",
      "button-danger:normal", "button-danger:hover", "button-danger:pressed", "button-danger:small",
      "button-primary:disabled", "button-secondary:disabled",
      "toggle:off", "toggle:on", "toggle:disabled", "checkbox:off", "checkbox:ticked", "checkbox:disabled",
      "field:empty", "field:typing", "field:invalid", "field:copy", "paste-box:empty",
      "segmented:unselected", "segmented:hover", "segmented:selected",
      "header-link:selected", "header-link:hover", "header-link:normal", "close:hover",
    }

    it("draws exactly the design's pieces and states on /bf toolkit, under its Controls link", function()
      wow.slash("/bf toolkit")
      assert.equal("Controls", ns.KitSample.links["kit-controls"].text.text)
      assert.same(PIECES, Kit.Pieces("kit-controls"))
    end)

    it("draws at each window size the sample page offers", function()
      wow.slash("/bf toolkit")
      for _, scale in ipairs({ 0.6, 1.4 }) do
        ns.KitSample.SetScale(scale)
        assert.equal(scale, ns.KitSample.Frame():GetScale())
        assert.is_true(ns.KitSample.pages["kit-controls"]:IsShown())
      end
    end)
  end)
end)
