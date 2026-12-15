-- luacheck: max line length 130
-- The toolkit's values and helpers (#226) against design A's style rules,
-- design/212-addon-look/DESIGN.md: its tables are read from the file, so a change on either side
-- fails here until the other matches.
local wow = require("spec.support.wow")

local DESIGN = "design/212-addon-look/DESIGN.md"

local function readDesign()
  local file = assert(io.open(DESIGN))
  local text = file:read("*a")
  file:close()
  return text
end

-- The table rows of a DESIGN.md section (## heading), as lists of trimmed cells; the header row
-- and the dashes under it are left out.
local function rows(text, heading)
  local section = text:match("\n## " .. heading .. "\n(.-)\n## ")
  assert(section, "no section " .. heading)
  local list, seen = {}, 0
  for line in section:gmatch("[^\n]+") do
    if line:match("^|") then
      seen = seen + 1
      if seen > 2 then
        local cells = {}
        for cell in line:gmatch("|([^|]*)") do cells[#cells + 1] = cell:match("^%s*(.-)%s*$") end
        cells[#cells] = nil
        list[#list + 1] = cells
      end
    end
  end
  return list
end

local function ticked(cell)
  local list = {}
  for token in cell:gmatch("`([^`]+)`") do list[#list + 1] = token end
  return list
end

describe("the toolkit's values (#226)", function()
  local Kit, text

  before_each(function()
    Kit = wow.start().Kit
    text = readDesign()
  end)

  it("has DESIGN.md's colours, and the site's ok, warn and stop it points to", function()
    local expected = {
      -- DESIGN.md says "see the site" for these: the site's app/tokens.css at commit ac394c2.
      ok = "#79D0A0", ["ok-wash"] = "#12251C", ["ok-line"] = "#2E5C44",
      warn = "#E9B872", ["warn-wash"] = "#241E14", ["warn-line"] = "#6B5530",
      stop = "#E08A8A", ["stop-wash"] = "#241416", ["stop-line"] = "#5A3434",
    }
    local read = 0
    for _, cells in ipairs(rows(text, "Colours")) do
      local names, codes = ticked(cells[1]), ticked(cells[2])
      if #codes > 0 then
        assert.equal(#names, #codes, cells[1])
        for i, name in ipairs(names) do expected[name], read = codes[i], read + 1 end
      else
        assert.equal("see the site", cells[2])
      end
    end
    assert.equal(21, read)
    local actual = {}
    for name, colour in pairs(Kit.color) do
      actual[name] = colour.hex
      local r, g, b = Kit.Color(name)
      assert.near(tonumber(colour.hex:sub(2, 3), 16) / 255, r, 1e-9)
      assert.near(tonumber(colour.hex:sub(4, 5), 16) / 255, g, 1e-9)
      assert.near(tonumber(colour.hex:sub(6, 7), 16) / 255, b, 1e-9)
    end
    assert.same(expected, actual)
  end)

  it("has DESIGN.md's type scale: each role's file, size, colour and case", function()
    local KEYS = {
      ["Section title"] = "sectionTitle", ["Notice title"] = "noticeTitle", ["Card title"] = "cardTitle",
      Eyebrow = "eyebrow", ["Header links"] = "headerLink", Body = "body",
      ["Strong body, setting names"] = "strong", ["Button labels"] = "button",
      ["Help, captions, hints"] = "help", ["Labels and table headers"] = "label", Pills = "pill",
    }
    -- The second colour or size in a cell: the selected header link, field labels, small buttons.
    local SECOND = { headerLink = "headerLinkSelected", label = "fieldLabel", button = "buttonSmall" }
    local expected = {}
    for _, cells in ipairs(rows(text, "Type")) do
      local key = assert(KEYS[cells[1]], cells[1])
      local sizes = {}
      for n in cells[3]:gmatch("%d+") do sizes[#sizes + 1] = tonumber(n) end
      local colours = ticked(cells[4])
      local upper = cells[3]:find("upper case", 1, true) ~= nil or nil
      expected[key] = { file = cells[2], size = sizes[1], color = colours[1], upper = upper }
      if SECOND[key] then
        expected[SECOND[key]] = { file = cells[2], size = sizes[2] or sizes[1], color = colours[2] or colours[1],
          upper = upper }
      end
    end
    -- Two sizes DESIGN.md names in its Components: the empty state's title and the close mark.
    assert.truthy(text:find("a 15 semibold `fg` title", 1, true))
    expected.emptyTitle = { file = "Archivo-SemiBold", size = 15, color = "fg" }
    assert.truthy(text:find("`×` in Archivo 20, `fg-2`", 1, true))
    expected.close = { file = "Archivo-Regular", size = 20, color = "fg-2" }
    assert.same(expected, Kit.type)
    for _, step in pairs(Kit.type) do assert.is_true(step.size >= 10) end
  end)

  it("ships exactly the six font files DESIGN.md names", function()
    local named = {}
    for _, cells in ipairs(rows(text, "Type")) do named[cells[2]] = true end
    named["Archivo-SemiBold"] = true
    local list = {}
    for file in pairs(named) do list[#list + 1] = file end
    table.sort(list)
    local fonts = { unpack(Kit.fonts) }
    table.sort(fonts)
    assert.same(list, fonts)
  end)

  it("has DESIGN.md's radii", function()
    local TOKENS = { ["rounded.tag"] = "tag", ["rounded.control"] = "control", ["rounded.card"] = "card",
      ["rounded-full"] = "full" }
    local expected = {}
    for _, cells in ipairs(rows(text, "Shapes, lines and images")) do
      local key = TOKENS[ticked(cells[3])[1]]
      expected[key] = tonumber(cells[1]) or (cells[1]:match("^Full") and "full")
    end
    assert.same(expected, Kit.radius)
  end)

  it("has DESIGN.md's spacing and sizes", function()
    -- DESIGN.md's Spacing and sizes rows, as written, then the values each gives.
    local ROWS = {
      ["Window padding (content)"] = "20 top, 24 sides",
      Gaps = "4 inside a group, 8 between controls, 12 between cards, 16 inside a card and before a new section",
      Button = "28 high, 14 sides (small: 24 high, 10 sides)",
      ["Text field and picker"] = "28 high, 10 sides; paste box 56 high",
      Table = "header 24, rows 32, 10 sides",
      ["Menu item"] = "28 high",
      Toggle = "36 × 20, knob 14",
      Checkbox = "16",
      Pill = "18 high, 8 sides; dot 6",
      ["Segmented button"] = "28 high, 10 sides, 4 apart",
      ["Scroll bar"] = "4 wide, 4 from the edge",
      ["Minimap button"] = "32, the logo at 30",
    }
    local read = {}
    for _, cells in ipairs(rows(text, "Spacing and sizes")) do read[cells[1]] = cells[2] end
    assert.same(ROWS, read)
    assert.same({ padTop = 20, padSides = 24, group = 4, controls = 8, cards = 12, card = 16, section = 16 },
      Kit.space)
    local size = Kit.size
    assert.same({ height = 28, sides = 14 }, size.button)
    assert.same({ height = 24, sides = 10 }, size.buttonSmall)
    assert.same({ height = 28, sides = 10 }, size.field)
    assert.equal(56, size.pasteBox)
    assert.same({ header = 24, row = 32, sides = 10 }, size.table)
    assert.equal(28, size.menuItem)
    assert.same({ width = 36, height = 20, knob = 14 }, size.toggle)
    assert.equal(16, size.checkbox)
    assert.same({ height = 18, sides = 8, dot = 6 }, size.pill)
    assert.same({ height = 28, sides = 10, gap = 4 }, size.segment)
    assert.same({ width = 4, inset = 4 }, size.scrollBar)
    assert.same({ button = 32, logo = 30 }, size.minimap)
    -- The window, its header and the floating parts, from DESIGN.md's prose.
    assert.truthy(text:find("The window at 100% is **880 × 580**", 1, true))
    assert.same({ width = 880, height = 580 }, size.window)
    assert.truthy(text:find("(the Window size setting:\n  60%, 80%, 100%, 120%, 140%; default 100%)", 1, true))
    assert.same({ 0.6, 0.8, 1.0, 1.2, 1.4 }, size.scales)
    assert.truthy(text:find("a 52 `ink-900` header with\n  the wordmark (30 high)", 1, true))
    assert.equal(52, size.header)
    assert.equal(30, size.wordmark)
    assert.truthy(text:find("in a 28 square", 1, true))
    assert.equal(28, size.close)
    assert.truthy(text:find("in the middle of the screen, 420 wide", 1, true))
    assert.equal(420, size.notice)
    assert.truthy(text:find("**Small pop-up outside the window**: 300 wide", 1, true))
    assert.equal(300, size.popup)
  end)

  it("refuses a colour or type step it doesn't have", function()
    assert.has_error(function() Kit.Color("ink-1000") end, "Kit: no colour ink-1000")
    assert.has_error(function() Kit.Text(UIParent, "huge") end, "Kit: no type step huge")
  end)
end)

describe("the toolkit's text (#226)", function()
  local Kit

  before_each(function() Kit = wow.start().Kit end)

  it("gives each type step its file, size and colour", function()
    for name, step in pairs(Kit.type) do
      local text = Kit.Text(UIParent, name)
      assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Fonts\\" .. step.file .. ".ttf", text.font.file)
      assert.equal(step.size, text.font.size)
      assert.same({ Kit.Color(step.color or "fg") }, text.textColor)
    end
  end)

  it("takes a colour for a step that has none, or instead of its own", function()
    assert.same({ Kit.Color("ink-950") }, Kit.Text(UIParent, "button", "ink-950").textColor)
    local text = Kit.Text(UIParent, "body", "stop")
    assert.same({ Kit.Color("stop") }, text.textColor)
    Kit.SetType(text, "help")
    assert.same({ Kit.Color("fg-3") }, text.textColor)
    assert.equal(12, text.font.size)
  end)

  it("sets an upper-case step's words in capitals, and others as given", function()
    local eyebrow = Kit.Text(UIParent, "eyebrow")
    Kit.SetText(eyebrow, "Onyxia's Lair")
    assert.equal("ONYXIA'S LAIR", eyebrow.text)
    local body = Kit.Text(UIParent, "body")
    Kit.SetText(body, "Onyxia's Lair")
    assert.equal("Onyxia's Lair", body.text)
  end)

  it("uses each font file once at load, and measures only once they have loaded", function()
    for _, file in ipairs(Kit.fonts) do assert.is_true(wow.fontsLoaded[Kit.FontFile(file)]) end
    assert.is_false(Kit.FontsReady())
    local measured = 0
    Kit.AfterFonts(function() measured = measured + 1 end)
    assert.equal(0, measured)
    wow.advance(0)
    assert.is_true(Kit.FontsReady())
    assert.equal(1, measured)
    Kit.AfterFonts(function() measured = measured + 1 end)
    assert.equal(2, measured)
  end)

  it("waits for a font that hasn't loaded, then past 2 seconds draws it in another and measures (#375)", function()
    local ns = wow.start()
    Kit = ns.Kit
    wow.state.fontsStuck = true
    local measured = false
    Kit.AfterFonts(function() measured = true end)
    wow.advance(0)
    for _ = 1, 19 do wow.advance(0.1) end
    assert.is_false(measured)
    assert.is_false(Kit.FontsReady())
    local text = Kit.Text(UIParent, "button")
    assert.equal(Kit.MEDIA .. "Fonts\\Archivo-SemiBold.ttf", text:GetFont())
    wow.advance(0.1)
    assert.matches("These fonts hadn't loaded after 2 seconds: Archivo%-Regular, ", ns.log[#ns.log].text)
    local logged = #ns.log
    assert.is_true(measured)
    assert.is_true(Kit.FontsReady())
    -- Every file is stuck, so each is drawn in the game's own font, the texts already made too.
    assert.equal("Fonts\\FRIZQT__.TTF", Kit.FontFile("Archivo-SemiBold"))
    assert.equal("Fonts\\FRIZQT__.TTF", text:GetFont())
    wow.advance(1)
    assert.equal(logged, #ns.log)
    wow.state.fontsStuck = false
  end)

  it("draws every text again once the fonts settle, and once more when the window next shows (#375)", function()
    local ns = wow.start()
    Kit = ns.Kit
    local calls = {}
    local function spy(text, name)
      local original = text[name]
      text[name] = function(self, ...)
        calls[name] = (calls[name] or 0) + 1
        return original(self, ...)
      end
    end
    local shown, hidden = Kit.Text(UIParent, "body"), Kit.Text(UIParent, "body")
    Kit.SetText(shown, "Drops")
    Kit.SetText(hidden, "Hidden")
    hidden:Hide()
    shown:SetFont(Kit.FontFile("Archivo-SemiBold"), 20, "")
    for _, text in ipairs({ shown, hidden }) do
      for _, name in ipairs({ "SetText", "Hide", "Show" }) do spy(text, name) end
    end
    wow.advance(0)
    -- The shown text got its words and was hidden and shown; the hidden one stayed hidden; a size
    -- set by hand stays.
    assert.equal(2, calls.SetText)
    assert.equal(1, calls.Hide)
    assert.equal(1, calls.Show)
    assert.is_false(hidden:IsShown())
    assert.is_true(shown:IsShown())
    local file, size = shown:GetFont()
    assert.same({ Kit.FontFile("Archivo-SemiBold"), 20 }, { file, size })
    Kit.Remeasure()
    assert.equal(4, calls.SetText)
    Kit.Remeasure()
    assert.equal(4, calls.SetText)
  end)

  it("draws a font that never loads in its sibling weight when that one loaded (#375)", function()
    local ns = wow.start()
    Kit = ns.Kit
    local stuck = Kit.FontFile("Archivo-Medium")
    local setFont = getmetatable(UIParent).__index.SetFont
    getmetatable(UIParent).__index.SetFont = function(self, file, size, ...)
      if file == stuck then
        self.font, self.fontMissing = { file = file, size = size }, true
        return false
      end
      return setFont(self, file, size, ...)
    end
    local text = Kit.Text(UIParent, "headerLink")
    for _ = 1, 22 do wow.advance(0.1) end
    getmetatable(UIParent).__index.SetFont = setFont
    assert.is_true(Kit.FontsReady())
    assert.equal(Kit.FontFile("Archivo-Regular"), Kit.FontFile("Archivo-Medium"))
    assert.equal(Kit.FontFile("Archivo-Regular"), text:GetFont())
    assert.equal(Kit.FontFile("Archivo-SemiBold"), Kit.MEDIA .. "Fonts\\Archivo-SemiBold.ttf")
  end)
end)

describe("the toolkit's boxes and lines (#226)", function()
  local Kit

  local function tint(texture) return { unpack(texture.vertexColor, 1, 3) } end

  local function frame(w, h)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(w, h)
    return f
  end

  local function shown(box)
    local list = {}
    for i, piece in ipairs(box.pieces) do
      if piece.shown then list[#list + 1] = i end
    end
    return list
  end

  before_each(function() Kit = wow.start().Kit end)

  it("draws a rounded box at each radius DESIGN.md names, corners at the radius", function()
    for _, radius in ipairs({ Kit.radius.tag, Kit.radius.control, Kit.radius.card }) do
      local f = frame(96, 48)
      local box = Kit.Box(f, radius, "ink-800")
      assert.same({ 1, 2, 3, 4, 5, 6, 7, 8, 9 }, shown(box))
      local corner, middle = box.pieces[1], box.pieces[5]
      assert.equal(radius, corner.width)
      assert.equal(radius, corner.height)
      assert.same({ 0, 12 / 64, 0, 12 / 64 }, corner.texCoord)
      assert.equal(96 - 2 * radius, middle.width)
      assert.equal(48 - 2 * radius, middle.height)
      local last = box.pieces[9]
      assert.same({ point = "TOPLEFT", relativeTo = f, relativePoint = "TOPLEFT", x = 96 - radius, y = -(48 - radius) },
        last.points[1])
      assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\RoundedSquare.tga", last.texture)
      assert.equal("BACKGROUND", last.layer)
      for _, piece in ipairs(box.pieces) do assert.same({ Kit.Color("ink-800") }, tint(piece)) end
    end
  end)

  it("hides the middle pieces of an 18-high full-round box, never sizing a piece 0", function()
    local pill = Kit.Box(frame(60, Kit.size.pill.height), Kit.radius.full, "teal-wash")
    assert.equal(9, pill.pieces[1].width)
    assert.same({ 1, 2, 3, 7, 8, 9 }, shown(pill))
    assert.equal(42, pill.pieces[2].width)
    for _, piece in ipairs(pill.pieces) do
      if piece.shown then assert.is_true(piece.width > 0 and piece.height > 0) end
    end
  end)

  it("draws a dot as its four corners, and lays a box out again when its frame's size changes", function()
    local f = frame(6, 6)
    local dot = Kit.Box(f, "full", "ok")
    assert.same({ 1, 3, 7, 9 }, shown(dot))
    assert.equal(3, dot.pieces[1].width)
    f:SetSize(36, 20)
    assert.same({ 1, 2, 3, 7, 8, 9 }, shown(dot))
    assert.equal(10, dot.pieces[1].width)
    assert.equal(16, dot.pieces[2].width)
    f:SetHeight(40)
    assert.same({ 1, 3, 4, 6, 7, 9 }, shown(dot))
    assert.equal(18, dot.pieces[1].width)
  end)

  it("keeps a radius to half the box's shorter side", function()
    local box = Kit.Box(frame(12, 40), Kit.radius.card, "ink-850")
    assert.equal(6, box.pieces[1].width)
    assert.same({ 1, 3, 4, 6, 7, 9 }, shown(box))
  end)

  it("keeps the frame's own OnSizeChanged script", function()
    local f, sizes = CreateFrame("Frame", nil, UIParent), {}
    f:SetScript("OnSizeChanged", function(_, w) sizes[#sizes + 1] = w end)
    local box = Kit.Box(f, Kit.radius.control, "ink-700")
    f:SetSize(50, 28)
    assert.same({ 50 }, sizes)
    assert.equal(42, box.pieces[2].width)
  end)

  it("draws a bordered box with its fill inset 1 unit over its line, and retints it", function()
    local f = frame(120, 28)
    local box = Kit.BorderedBox(f, Kit.radius.control, "line-strong", "ink-700")
    assert.equal(4, box.line.pieces[1].width)
    assert.same({ point = "TOPLEFT", relativeTo = f, relativePoint = "TOPLEFT", x = 0, y = 0 },
      box.line.pieces[1].points[1])
    assert.equal(3, box.fill.pieces[1].width)
    assert.same({ point = "TOPLEFT", relativeTo = f, relativePoint = "TOPLEFT", x = 1, y = -1 },
      box.fill.pieces[1].points[1])
    assert.equal(120 - 8, box.line.pieces[5].width)
    assert.equal(118 - 6, box.fill.pieces[5].width)
    assert.equal(26 - 6, box.fill.pieces[5].height)
    assert.same({ point = "TOPLEFT", relativeTo = f, relativePoint = "TOPLEFT", x = 1 + 118 - 3, y = -(1 + 26 - 3) },
      box.fill.pieces[9].points[1])
    assert.equal(0, box.line.pieces[1].sublevel)
    assert.equal(1, box.fill.pieces[1].sublevel)
    assert.same({ Kit.Color("line-strong") }, tint(box.line.pieces[5]))
    assert.same({ Kit.Color("ink-700") }, tint(box.fill.pieces[5]))
    Kit.Tint(box.line, "teal")
    assert.same({ Kit.Color("teal") }, tint(box.line.pieces[5]))
    Kit.Tint(box.fill, "ink-800", 0.5)
    assert.equal(0.5, box.fill.pieces[1].vertexColor[4])
  end)

  it("draws a full-round bordered box with a full-round fill", function()
    local box = Kit.BorderedBox(frame(60, 18), Kit.radius.full, "sand-dim", "sand-wash")
    assert.equal(9, box.line.pieces[1].width)
    assert.equal(8, box.fill.pieces[1].width)
    assert.same({ 1, 2, 3, 7, 8, 9 }, shown(box.line))
    assert.same({ 1, 2, 3, 7, 8, 9 }, shown(box.fill))
  end)

  it("draws a 1-unit line in a colour", function()
    local line = Kit.Line(UIParent, "line-faint", 200, 1)
    assert.same({ Kit.Color("line-faint") }, { unpack(line.color, 1, 3) })
    assert.equal(200, line.width)
    assert.equal(1, line.height)
  end)

  it("draws an image from Media, tinted when asked", function()
    local tick = Kit.Image(UIParent, "Icons\\Tick.tga", 10, 10, "ink-950")
    assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Icons\\Tick.tga", tick.texture)
    assert.same({ Kit.Color("ink-950") }, tint(tick))
    assert.is_nil(Kit.Image(UIParent, "Mark.tga", 28, 32).vertexColor)
  end)

  it("measures again, in order, what couldn't be measured yet (#293)", function()
    local ns = wow.start()
    Kit = ns.Kit
    wow.advance(0)
    local text = Kit.Text(UIParent, "body")
    Kit.SetText(text, "Award")
    wow.state.unmeasurable = true
    local sizes = {}
    Kit.AfterFonts(function()
      local width = Kit.Width(text)
      if not width then return false end
      sizes[#sizes + 1] = width
    end)
    local after = 0
    Kit.AfterFonts(function() after = after + 1 end)
    assert.same({}, sizes)
    wow.state.unmeasurable = false
    wow.advance(0.1)
    assert.same({ 30 }, sizes)
    assert.equal(2, after) -- run again with the one before it
    wow.advance(1)
    assert.equal(2, after) -- and then no more
  end)

  it("gives a text its font again once the fonts have loaded, when its first SetFont failed (#293)", function()
    local ns = wow.start()
    Kit = ns.Kit
    wow.state.fontsStuck = true
    local text = Kit.Text(UIParent, "button")
    Kit.SetText(text, "Award")
    assert.equal(0, text:GetStringWidth())
    wow.advance(0)
    wow.state.fontsStuck = false
    wow.advance(0.1)
    assert.equal(30, text:GetStringWidth())
  end)
end)
