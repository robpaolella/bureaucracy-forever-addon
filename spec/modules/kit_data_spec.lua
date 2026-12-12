-- luacheck: max line length 130
-- The toolkit's data pieces (#273, #279) against design A's Components
-- (design/212-addon-look/DESIGN.md and its kit-data state): pills and tags, the empty state, the
-- note bars, the table, the list that scrolls and the kit-data page.
local wow = require("spec.support.wow")

-- The stand-in measures text at 6 units a character, 12 a line.
local CHAR, LINE = 6, 12

local function tint(texture) return { unpack(texture.vertexColor, 1, 3) } end

local function shown(box)
  local list = {}
  for i, piece in ipairs(box.pieces) do
    if piece.shown then list[#list + 1] = i end
  end
  return list
end

describe("the toolkit's pills and tags (#273)", function()
  local Kit

  before_each(function() Kit = wow.start().Kit end)

  -- Each tone's text, fill and line, as design A's pills draw them.
  local TONES = {
    ok = { "ok", "ok-wash", "ok-line" }, warn = { "warn", "warn-wash", "warn-line" },
    stop = { "stop", "stop-wash", "stop-line" }, neutral = { "fg-muted", "ink-700", "line-strong" },
    officer = { "sand", "sand-wash", "sand-dim" }, council = { "teal-text", "teal-wash", "teal-line" },
    hr = { "sand", "sand-wash", "sand-dim" }, sr = { "teal", "teal-wash", "teal-line" },
  }

  it("draws each tone in its colours: word, fill and line", function()
    assert.same(TONES, Kit.pillTones)
    for tone, colours in pairs(TONES) do
      local pill = Kit.Pill(UIParent, tone, "Word")
      assert.equal("pill", pill.text.kitStep)
      assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Fonts\\Archivo-SemiBold.ttf", pill.text.font.file)
      assert.equal(11, pill.text.font.size)
      assert.same({ Kit.Color(colours[1]) }, pill.text.textColor)
      assert.same({ Kit.Color(colours[2]) }, tint(pill.box.fill.pieces[1]))
      assert.same({ Kit.Color(colours[3]) }, tint(pill.box.line.pieces[1]))
      assert.is_nil(pill.dot)
    end
  end)

  it("is 18 high and full round, hiding the middle pieces, and sized to its word once the fonts load", function()
    local pill = Kit.Pill(UIParent, "sr", "SR")
    assert.equal(18, pill:GetHeight())
    assert.equal(0, pill:GetWidth())
    wow.advance(0)
    assert.equal(8 + 2 * CHAR + 8, pill:GetWidth())
    assert.equal(9, pill.box.line.pieces[1].width)
    assert.same({ 1, 2, 3, 7, 8, 9 }, shown(pill.box.line))
    assert.same({ 1, 2, 3, 7, 8, 9 }, shown(pill.box.fill))
    for _, box in ipairs({ pill.box.line, pill.box.fill }) do
      for _, piece in ipairs(box.pieces) do
        if piece.shown then assert.is_true(piece.width > 0 and piece.height > 0) end
      end
    end
  end)

  it("gives a status pill its dot and word, and refuses a tone that isn't a status", function()
    for _, tone in ipairs({ "ok", "warn", "stop", "neutral" }) do
      local pill = Kit.StatusPill(UIParent, tone, "In sync")
      assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Circle.tga", pill.dot.texture)
      assert.equal(6, pill.dot.width)
      assert.equal(6, pill.dot.height)
      assert.same({ Kit.Color(TONES[tone][1]) }, tint(pill.dot))
      assert.same({ point = "LEFT", relativeTo = pill, relativePoint = "LEFT", x = 8 + 6 + 6, y = 0 },
        pill.text.points[1])
      assert.equal("In sync", pill.text.text)
    end
    local practice = Kit.StatusPill(UIParent, "warn", "Practice")
    wow.advance(0)
    assert.equal(8 + 6 + 6 + 8 * CHAR + 8, practice:GetWidth())
    assert.has_error(function() Kit.StatusPill(UIParent, "hr", "HR") end, "Kit.StatusPill: no status hr")
    assert.has_error(function() Kit.Pill(UIParent, "gold", "Gold") end, "Kit.Pill: no tone gold")
  end)

  it("gives each role its pill: Officer sand, Council teal, Member neutral", function()
    assert.equal("officer", Kit.RolePill(UIParent, "Officer").tone)
    assert.equal("council", Kit.RolePill(UIParent, "Council").tone)
    local member = Kit.RolePill(UIParent, "Member")
    assert.equal("neutral", member.tone)
    assert.equal("Member", member.text.text)
    assert.is_nil(member.dot)
    assert.has_error(function() Kit.RolePill(UIParent, "Raider") end, "Kit.RolePill: no role Raider")
  end)

  it("draws a tag at radius 2 in ink-700 with a line-strong line and fg-2 11 semibold words", function()
    local tag = Kit.Tag(UIParent, "Disenchant/bank")
    assert.equal(18, tag:GetHeight())
    assert.same({ Kit.Color("ink-700") }, tint(tag.box.fill.pieces[1]))
    assert.same({ Kit.Color("line-strong") }, tint(tag.box.line.pieces[1]))
    assert.equal("pill", tag.text.kitStep)
    assert.same({ Kit.Color("fg-2") }, tag.text.textColor)
    assert.equal("Disenchant/bank", tag.text.text)
    wow.advance(0)
    assert.equal(6 + 15 * CHAR + 6, tag:GetWidth())
    assert.equal(2, tag.box.line.pieces[1].width)
    assert.equal(1, tag.box.fill.pieces[1].width)
    assert.is_nil(tag.scripts.OnClick)
  end)
end)

describe("the toolkit's empty state (#273)", function()
  local Kit

  before_each(function() Kit = wow.start().Kit end)

  it("draws the mark at 28%, a 15 semibold title and a 13 sentence on ink-850, radius 8", function()
    local empty = Kit.EmptyState(UIParent, 376, 166, "No loot yet tonight", "Loot a boss and its drops show here.")
    assert.equal(376, empty:GetWidth())
    assert.equal(166, empty:GetHeight())
    assert.same({ Kit.Color("ink-850") }, tint(empty.box.fill.pieces[1]))
    assert.same({ Kit.Color("line-strong") }, tint(empty.box.line.pieces[1]))
    assert.equal(8, empty.box.line.pieces[1].width)
    assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Mark.tga", empty.mark.texture)
    assert.equal(28, empty.mark.width)
    assert.equal(32, empty.mark.height)
    assert.equal(0.28, empty.mark:GetAlpha())
    assert.equal("No loot yet tonight", empty.title.text)
    assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Fonts\\Archivo-SemiBold.ttf", empty.title.font.file)
    assert.equal(15, empty.title.font.size)
    assert.same({ Kit.Color("fg") }, empty.title.textColor)
    assert.equal("Loot a boss and its drops show here.", empty.sentence.text)
    assert.equal(13, empty.sentence.font.size)
    assert.same({ Kit.Color("fg-2") }, empty.sentence.textColor)
    assert.equal("CENTER", empty.sentence.justifyH)
    assert.equal(328, empty.sentence.width)
    assert.equal(340, Kit.EmptyState(UIParent, 600, 166, "Title", "Words.").sentence.width)
  end)
end)

describe("the toolkit's note bars (#273)", function()
  local Kit

  before_each(function() Kit = wow.start().Kit end)

  it("draws each tone in its wash, line and text colour, radius 4", function()
    local TONES = {
      info = { "teal-wash", "teal-line", "teal-text" }, warn = { "warn-wash", "warn-line", "fg" },
      stop = { "stop-wash", "stop-line", "fg" },
    }
    assert.same(TONES, Kit.noteTones)
    for tone, colours in pairs(TONES) do
      local note = Kit.NoteBar(UIParent, tone, 600, "A sentence.")
      assert.same({ Kit.Color(colours[1]) }, tint(note.box.fill.pieces[1]))
      assert.same({ Kit.Color(colours[2]) }, tint(note.box.line.pieces[1]))
      assert.same({ Kit.Color(colours[3]) }, note.text.textColor)
      assert.equal(13, note.text.font.size)
      assert.equal(4, note.box.line.pieces[1].width)
      assert.equal("A sentence.", note.text.text)
      assert.is_nil(note.button)
    end
    assert.has_error(function() Kit.NoteBar(UIParent, "ok", 600, "Words.") end, "Kit.NoteBar: no tone ok")
  end)

  it("sets a warn note's first words in warn, and only a warn note's", function()
    local note = Kit.NoteBar(UIParent, "warn", 600, "Messages to other officers wait until it ends.", "Boss fight.")
    assert.equal("|cffE9B872Boss fight.|r Messages to other officers wait until it ends.", note.text.text)
    assert.has_error(function() Kit.NoteBar(UIParent, "info", 600, "Words.", "Lead.") end,
      "Kit.NoteBar: only a warn note has first words in warn")
  end)

  it("fits its height to the sentence once the fonts load, wrapping in the room it has", function()
    local note = Kit.NoteBar(UIParent, "stop", 224, string.rep("x", 50))
    wow.advance(0)
    assert.equal(200, note.text.width)
    assert.equal(2 * LINE + 16, note:GetHeight())
  end)

  it("carries one quiet small button at its right: fg-2, ink-800 and fg on hover", function()
    local clicked = 0
    local note = Kit.NoteBar(UIParent, "warn", 600, "Reserves are made up from your group.", "Practice mode.",
      { "Turn off", function() clicked = clicked + 1 end })
    local button = note.button
    wow.advance(0)
    assert.equal(24, button:GetHeight())
    assert.equal(8 * CHAR + 20, button:GetWidth())
    assert.equal("buttonSmall", button.text.kitStep)
    assert.equal(12, button.text.font.size)
    assert.equal("Turn off", button.text.text)
    assert.same({ point = "RIGHT", relativeTo = note, relativePoint = "RIGHT", x = -12, y = 0 }, button.points[1])
    assert.equal(600 - 24 - button:GetWidth() - 10, note.text.width)
    assert.equal(24 + 16, note:GetHeight())
    assert.same({ Kit.Color("fg-2") }, button.text.textColor)
    assert.equal(0, button.box.pieces[5].vertexColor[4])
    button.scripts.OnEnter(button)
    assert.same({ Kit.Color("ink-800") }, tint(button.box.pieces[5]))
    assert.equal(1, button.box.pieces[5].vertexColor[4])
    assert.same({ Kit.Color("fg") }, button.text.textColor)
    button.scripts.OnLeave(button)
    assert.equal(0, button.box.pieces[5].vertexColor[4])
    assert.same({ Kit.Color("fg-2") }, button.text.textColor)
    wow.click(function() button.scripts.OnClick(button) end)
    assert.equal(1, clicked)
  end)
end)

describe("the toolkit's table (#279)", function()
  local Kit

  before_each(function() Kit = wow.start().Kit end)

  local COLUMNS = {
    { "Item", width = 264 }, { "Player", width = 264 }, { "Reserve", width = 90 },
    { "Roll", width = 76, right = true }, { "Won tonight", width = 100, right = true },
  }
  local LONG = "Greatcloak of the Unbroken Bureaucratic Oath"

  local function sample()
    return Kit.Table(UIParent, 796, COLUMNS, {
      { { "Band of the Barrow King", step = "strong", colour = { 0.7, 0.4, 0.9 }, icon = { 18, { 0.7, 0.4, 0.9 } } },
        "Ashla Brightwater", function(row) return Kit.Pill(row, "hr", "HR") end, "–", "0" },
      { "Emberwake Mantle", "Sefa Oakhollow", { "Open roll", step = "help" }, "87", "1" },
      { LONG, "Corwin Ashdown", "SR", "41", "0" },
    })
  end

  local function colour(texture) return { unpack(texture.color, 1, 3) } end

  it("draws a line frame at radius 4 on ink-900, and a 24 ink-850 header with a line under it", function()
    local tbl = sample()
    assert.equal(796, tbl:GetWidth())
    assert.equal(1 + 24 + 1 + 3 * 32 + 1, tbl:GetHeight())
    assert.same({ Kit.Color("line") }, tint(tbl.box.line.pieces[1]))
    assert.same({ Kit.Color("ink-900") }, tint(tbl.box.fill.pieces[1]))
    assert.equal(4, tbl.box.line.pieces[1].width)
    assert.equal(24, tbl.header:GetHeight())
    assert.same({ Kit.Color("ink-850") }, colour(tbl.header.fill[1]))
    assert.same({ Kit.Color("ink-850") }, tint(tbl.header.fill[2].pieces[1]))
    assert.equal(3, tbl.header.fill[2].pieces[1].width)
    assert.equal(24 - 3, tbl.header.fill[1].height)
    assert.equal("BOTTOMLEFT", tbl.header.fill[1].points[1].point)
    assert.same({ Kit.Color("line") }, colour(tbl.header.line))
    assert.equal(1, tbl.header.line.height)
    assert.equal(-(1 + 24), tbl.header.line.points[1].y)
  end)

  it("labels its columns in upper-case 11 semibold fg-3, numbers' labels on the right", function()
    local tbl = sample()
    local words = {}
    for i, label in ipairs(tbl.labels) do
      words[i] = label.text
      assert.equal("label", label.kitStep)
      assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Fonts\\Archivo-SemiBold.ttf", label.font.file)
      assert.equal(11, label.font.size)
      assert.same({ Kit.Color("fg-3") }, label.textColor)
    end
    assert.same({ "ITEM", "PLAYER", "RESERVE", "ROLL", "WON TONIGHT" }, words)
    assert.same({ point = "LEFT", relativeTo = tbl.header, relativePoint = "LEFT", x = 10, y = 0 },
      tbl.labels[1].points[1])
    assert.equal("RIGHT", tbl.labels[4].justifyH)
    assert.same({ point = "RIGHT", relativeTo = tbl.header, relativePoint = "LEFT", x = 264 + 264 + 90 + 76 - 10, y = 0 },
      tbl.labels[4].points[1])
  end)

  it("lays its rows 32 high under the header, with line-faint lines between them, none under the last", function()
    local tbl = sample()
    for r, row in ipairs(tbl.rows) do
      assert.equal(794, row:GetWidth())
      assert.equal(32, row:GetHeight())
      assert.equal(-(1 + 24 + 1 + (r - 1) * 32), row.points[1].y)
    end
    assert.same({ Kit.Color("line-faint") }, colour(tbl.rows[1].line))
    assert.equal(1, tbl.rows[2].line.height)
    assert.is_nil(tbl.rows[3].line)
    assert.equal(1, #tbl.rows[1].fill)
    assert.equal(2, #tbl.rows[3].fill)
    assert.equal(32 - 3, tbl.rows[3].fill[1].height)
  end)

  it("draws each cell: body fg-2 words unless given, text colours, icons, pills and numbers on the right", function()
    local tbl = sample()
    local cells = tbl.rows[1].cells
    local item, plain, pill, number = cells[1], cells[2], cells[3], cells[4]
    assert.equal("strong", item.kitStep)
    assert.equal("Interface\\AddOns\\BureaucracyForever\\Media\\Fonts\\Archivo-Medium.ttf", item.font.file)
    assert.same({ 0.7, 0.4, 0.9 }, item.textColor)
    assert.equal(18, item.icon:GetWidth())
    assert.same({ 0.7, 0.4, 0.9 }, tint(item.icon.box.line.pieces[1]))
    assert.same({ Kit.Color("ink-700") }, tint(item.icon.box.fill.pieces[1]))
    assert.equal(2, item.icon.box.line.pieces[1].width)
    assert.equal(10 + 18 + 6, item.points[1].x)
    assert.equal("body", plain.kitStep)
    assert.same({ Kit.Color("fg-2") }, plain.textColor)
    assert.equal(264 + 10, plain.points[1].x)
    assert.equal("hr", pill.tone)
    assert.equal("LEFT", pill.points[1].point)
    assert.equal(264 + 264 + 10, pill.points[1].x)
    assert.equal("–", number.text)
    assert.equal("RIGHT", number.justifyH)
    assert.same({ point = "RIGHT", relativeTo = tbl.rows[1], relativePoint = "LEFT", x = 264 + 264 + 90 + 76 - 10, y = 0 },
      number.points[1])
    local open = tbl.rows[2].cells[3]
    assert.equal("Open roll", open.text)
    assert.same({ Kit.Color("fg-3") }, open.textColor)
    assert.equal(12, open.font.size)
  end)

  it("shows a row plain, hover in ink-800 or selected in teal-wash, and hovering keeps a selected row", function()
    local tbl = sample()
    local row = tbl.rows[1]
    assert.equal("plain", row.state)
    assert.is_false(row.fill[1]:IsShown())
    Kit.RowState(row, "hover")
    assert.is_true(row.fill[1]:IsShown())
    assert.same({ Kit.Color("ink-800") }, colour(row.fill[1]))
    Kit.RowState(row, "selected")
    assert.same({ Kit.Color("teal-wash") }, colour(row.fill[1]))
    row.scripts.OnEnter(row)
    assert.equal("selected", row.drawn)
    row.scripts.OnLeave(row)
    assert.equal("selected", row.drawn)
    local last = tbl.rows[3]
    last.scripts.OnEnter(last)
    assert.equal("hover", last.drawn)
    assert.is_true(last.fill[1]:IsShown())
    assert.same({ Kit.Color("ink-800") }, tint(last.fill[2].pieces[7]))
    assert.equal(1, last.fill[2].pieces[7]:GetAlpha())
    last.scripts.OnLeave(last)
    assert.equal("plain", last.drawn)
    assert.is_false(last.fill[1]:IsShown())
    assert.equal(0, last.fill[2].pieces[7]:GetAlpha())
    assert.has_error(function() Kit.RowState(row, "pressed") end, "Kit.RowState: no state pressed")
  end)

  it("cuts long text with … at 220 once the fonts load, and shows it whole in the tooltip on hover", function()
    local tbl = sample()
    local long = tbl.rows[3].cells[1]
    assert.equal(LONG, long.text)
    wow.advance(0)
    assert.equal("…", long.text:sub(-3))
    assert.is_true(long:GetStringWidth() <= 220)
    assert.is_true(long:GetStringWidth() > 220 - 2 * CHAR - 3 * CHAR)
    assert.equal(LONG:sub(1, #long.text - 3), long.text:sub(1, -4))
    assert.is_true(long.cut)
    assert.equal(LONG, long.whole)
    local row = tbl.rows[3]
    row.scripts.OnEnter(row)
    local tip = Kit.sharedTooltip
    assert.is_true(tip:IsShown())
    assert.equal(LONG, tip.lines[1].text)
    assert.same({ point = "TOPLEFT", relativeTo = long, relativePoint = "BOTTOMLEFT", x = 0, y = -4 }, tip.points[1])
    row.scripts.OnLeave(row)
    assert.is_false(tip:IsShown())
    -- Short text isn't cut, and its row shows no tooltip.
    local short = tbl.rows[2].cells[1]
    assert.equal("Emberwake Mantle", short.text)
    assert.is_false(short.cut)
    tbl.rows[2].scripts.OnEnter(tbl.rows[2])
    assert.is_false(tip:IsShown())
  end)

  it("cuts within a column narrower than 220, never inside a letter", function()
    local tbl = Kit.Table(UIParent, 100, { { "Name", width = 98 } }, { { string.rep("é", 20) } })
    wow.advance(0)
    local text = tbl.rows[1].cells[1]
    assert.is_true(text.cut)
    assert.is_true(text:GetStringWidth() <= 98 - 20)
    local kept = text.text:sub(1, -4)
    assert.is_true(#kept > 0)
    assert.equal(string.rep("é", #kept / 2), kept)
  end)

  it("makes only the latest cut asked for before the fonts load", function()
    local text = UIParent:CreateFontString()
    Kit.SetType(text, "body")
    Kit.SetCutText(text, string.rep("a", 30), 60)
    Kit.SetCutText(text, string.rep("a", 30), 220)
    wow.advance(0)
    assert.equal(string.rep("a", 30), text.text)
    assert.is_false(text.cut)
  end)

  it("refuses columns that don't fill the table", function()
    assert.has_error(function() Kit.Table(UIParent, 300, { { "A", width = 100 } }, {}) end,
      "Kit.Table: the columns are 100 wide, not 298")
  end)
end)

describe("the toolkit's list that scrolls (#279)", function()
  local Kit

  before_each(function() Kit = wow.start().Kit end)

  it("is its own scroll frame in a line frame at radius 4 on ink-900, with a 4-wide bar 4 from the edge", function()
    local list = Kit.ScrollList(UIParent, 376, 160)
    assert.equal("ScrollFrame", list.scroll.kind)
    assert.equal(list.content, list.scroll.scrollChild)
    assert.equal(374, list.scroll:GetWidth())
    assert.equal(158, list.scroll:GetHeight())
    assert.equal(374 - 10, list.content:GetWidth())
    assert.same({ Kit.Color("line") }, tint(list.box.line.pieces[1]))
    assert.same({ Kit.Color("ink-900") }, tint(list.box.fill.pieces[1]))
    assert.equal(4, list.box.line.pieces[1].width)
    assert.equal(4, list.track:GetWidth())
    assert.equal(160 - 8, list.track:GetHeight())
    assert.same({ point = "TOPRIGHT", relativeTo = list, relativePoint = "TOPRIGHT", x = -4, y = -4 },
      list.track.points[1])
    assert.same({ Kit.Color("ink-800") }, tint(list.track.box.pieces[1]))
    assert.equal(4, list.thumb:GetWidth())
    assert.same({ Kit.Color("line-strong") }, tint(list.thumb.box.pieces[1]))
  end)

  it("shows its bar only when the content is taller than the list", function()
    local list = Kit.ScrollList(UIParent, 376, 160)
    assert.is_false(list.track:IsShown())
    list.content:SetHeight(158)
    assert.is_false(list.track:IsShown())
    list.content:SetHeight(159)
    assert.is_true(list.track:IsShown())
    list.content:SetHeight(30 * 28)
    assert.is_true(list.track:IsShown())
    assert.equal(math.floor(152 * 158 / 840), list.thumb:GetHeight())
    list.content:SetHeight(100)
    assert.is_false(list.track:IsShown())
  end)

  it("keeps the thumb at least 24 high, and places it as far down as the list is scrolled", function()
    local list = Kit.ScrollList(UIParent, 376, 160)
    list.content:SetHeight(10000)
    assert.equal(24, list.thumb:GetHeight())
    assert.equal(0, list.thumb.points[1].y)
    Kit.ScrollTo(list, 99999)
    assert.equal(10000 - 158, list.scroll:GetVerticalScroll())
    assert.equal(-(152 - 24), list.thumb.points[1].y)
    Kit.ScrollTo(list, -5)
    assert.equal(0, list.scroll:GetVerticalScroll())
  end)

  it("scrolls 28 a step with the mouse wheel, within the content, and back when the content shrinks", function()
    local list = Kit.ScrollList(UIParent, 376, 160)
    list.content:SetHeight(200)
    list.scroll.scripts.OnMouseWheel(list.scroll, -1)
    assert.equal(28, list.scroll:GetVerticalScroll())
    list.scroll.scripts.OnMouseWheel(list.scroll, -1)
    assert.equal(200 - 158, list.scroll:GetVerticalScroll())
    list.scroll.scripts.OnMouseWheel(list.scroll, 1)
    assert.equal(200 - 158 - 28, list.scroll:GetVerticalScroll())
    list.content:SetHeight(170)
    assert.equal(12, list.scroll:GetVerticalScroll())
    list.content:SetHeight(50)
    assert.equal(0, list.scroll:GetVerticalScroll())
  end)
end)

describe("the kit-data page (#273, #279)", function()
  local ns, Kit, KitSample

  -- What design A's kit-data state shows, in order, with the note bar carrying a button (#273's
  -- brief) and the table's cut row (#279's).
  local PIECES = {
    "type:eyebrow", "type:sectionTitle", "type:cardTitle", "type:strong", "type:body", "type:help",
    "type:label", "type:numbers",
    "pill:hr", "pill:sr", "tag:plain", "pill:ok", "pill:warn", "pill:stop", "pill:neutral",
    "pill:officer", "pill:council", "pill:member", "pill:practice",
    "empty:default",
    "table:header", "table:plain", "table:hover", "table:selected", "table:cut",
    "list:scrolls",
    "note:info", "note:warn", "note:stop", "note:button",
  }

  before_each(function()
    ns = wow.start()
    Kit, KitSample = ns.Kit, ns.KitSample
    wow.advance(0)
  end)

  local function open()
    wow.slash("/bf toolkit")
    wow.click(function() KitSample.links["kit-data"].scripts.OnClick(KitSample.links["kit-data"]) end)
  end

  it("is the Data page, and lists exactly the pieces and states design A shows", function()
    assert.equal("Data", Kit.PageTitle("kit-data"))
    assert.same({}, Kit.Pieces("kit-data"))
    open()
    assert.same(PIECES, Kit.Pieces("kit-data"))
    assert.is_nil(KitSample.pages["kit-data"].empty)
  end)

  it("draws the pills, tag, empty state and note bars in design A's words", function()
    open()
    local drawn = ns.KitData.shown
    local words = {}
    for _, key in ipairs({ "hr", "sr", "tag", "ok", "warn", "stop", "neutral", "officer", "council", "member",
      "practice" }) do
      words[#words + 1] = drawn.pills[key].text.text
    end
    assert.same({ "HR", "SR", "Disenchant/bank", "In sync", "Waiting", "Not sent", "Not connected", "Officer",
      "Council", "Member", "Practice" }, words)
    assert.equal("warn", drawn.pills.practice.tone)
    assert.truthy(drawn.pills.practice.dot)
    assert.equal("No loot yet tonight", drawn.empty.title.text)
    assert.equal("Loot a boss and its drops show here.", drawn.empty.sentence.text)
    assert.equal("|cffE9B872Boss fight.|r Messages to other officers wait until it ends. Nothing is lost.",
      drawn.notes.warn.text.text)
    assert.equal("Turn off", drawn.notes.button.button.text.text)
    for _, key in ipairs({ "info", "warn", "stop", "button" }) do
      assert.is_true(drawn.notes[key]:GetHeight() > 0)
    end
  end)

  it("draws design A's sample table, with the long name cut, and a list of 30 that scrolls", function()
    open()
    local drawn = ns.KitData.shown
    local tbl = drawn.table
    local labels = {}
    for i, label in ipairs(tbl.labels) do labels[i] = label.text end
    assert.same({ "ITEM", "PLAYER", "RESERVE", "ROLL", "WON TONIGHT" }, labels)
    assert.is_true(tbl.labels[4].justifyH == "RIGHT" and tbl.labels[5].justifyH == "RIGHT")
    local rows = {}
    for r, row in ipairs(tbl.rows) do
      local reserve = row.cells[3]
      rows[r] = { row.cells[1].whole, row.cells[2].text, reserve.tone or reserve.text, row.cells[4].text,
        row.cells[5].text, row.state }
    end
    assert.same({
      { "Band of the Barrow King", "Wilhelminaar Thistlewoode", "hr", "–", "0", "plain" },
      { "Emberwake Mantle", "Sefa Oakhollow", "sr", "87", "1", "hover" },
      { "Scale of the Brood", "Doran Fairweather", "sr", "64", "2", "selected" },
      { "Ashen Wristguards", "Ivo Marchbank", "Open roll", "12", "0", "plain" },
      { "Greatcloak of the Unbroken Bureaucratic Oath", "Corwin Ashdown", "sr", "41", "0", "plain" },
    }, rows)
    local Q, C = ns.KitData.QUALITY, ns.KitData.CLASS
    assert.same(Q.epic, tbl.rows[1].cells[1].textColor)
    assert.same(Q.rare, tbl.rows[3].cells[1].textColor)
    assert.same(Q.uncommon, tbl.rows[4].cells[1].textColor)
    assert.same({ 0x3A / 255, 0x9B / 255, 0xE8 / 255 }, C.shaman)
    assert.same({ 0xB8 / 255, 0x66 / 255, 0xF5 / 255 }, Q.epic)
    assert.same(C.warlock, tbl.rows[1].cells[2].textColor)
    assert.same(C.shaman, tint(tbl.rows[2].cells[2].icon.box.line.pieces[1]))
    assert.equal(14, tbl.rows[2].cells[2].icon:GetWidth())
    assert.equal(18, tbl.rows[2].cells[1].icon:GetWidth())
    assert.equal("hover", tbl.rows[2].drawn)
    assert.equal("selected", tbl.rows[3].drawn)
    assert.is_true(tbl.rows[5].cells[1].cut)
    assert.equal("…", tbl.rows[5].cells[1].text:sub(-3))
    for r = 1, 4 do assert.is_false(tbl.rows[r].cells[1].cut) end

    local list = drawn.list
    assert.equal(30 * 28, list.content:GetHeight())
    assert.is_true(list.track:IsShown())
    assert.equal(160, list:GetHeight())
  end)

  it("fits its cards on the page, the table's and list's between the first row and the note bars", function()
    open()
    local drawn = ns.KitData.shown
    local page = KitSample.pages["kit-data"]
    local tableCard, listCard = drawn.table.parent, drawn.list.parent
    local notesCard = drawn.notes.info.parent
    assert.equal(-(216 + 12), tableCard.points[1].y)
    assert.equal(2 * 408 + 12, tableCard:GetWidth())
    assert.equal(tableCard.points[1].y, listCard.points[1].y)
    assert.equal(2 * (408 + 12), listCard.points[1].x)
    assert.equal(-(216 + 12 + 256 + 12), notesCard.points[1].y)
    assert.is_true(-notesCard.points[1].y + notesCard:GetHeight() <= page:GetHeight())
    assert.is_true(36 + drawn.table:GetHeight() + 8 + 12 <= tableCard:GetHeight())
  end)

  it("keeps its pieces at each window size the sample page offers", function()
    open()
    for _, scale in ipairs({ 0.6, 1.4, 1.0 }) do
      wow.click(function() KitSample.scaleLinks[scale].scripts.OnClick(KitSample.scaleLinks[scale]) end)
      assert.equal(scale, KitSample.Frame():GetScale())
      assert.is_true(KitSample.pages["kit-data"]:IsShown())
      assert.same(PIECES, Kit.Pieces("kit-data"))
    end
  end)
end)
