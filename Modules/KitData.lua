-- KitData: the toolkit's data pieces (#273, #279), from design A's Components
-- (design/212-addon-look/DESIGN.md): pills and tags, the empty state, the note bars, the table and
-- the add-on's own scrolling list, each a Kit function built from Kit's values and helpers alone.
-- It adds the kit-data page to /bf toolkit, drawn as design A's kit-data state shows it. The note
-- bar's quiet button is drawn here, not with the controls page's buttons, so this part waits for
-- no other page; the table's tooltip is the overlays' shared one (Kit.ShowTooltip). Not yet seen
-- in the game (#227 checks): pills and tags 18 high, the smallest boxes the toolkit draws; the
-- list's ScrollFrame clipping its rows, as the old screens' scroll frames do.
local _, ns = ...

local Kit = ns.Kit

local KitData = {}
ns.KitData = KitData

-- Pills and tags ---------------------------------------------------------------------------

-- Each tone's text (and dot), fill and line (DESIGN.md, Pills).
Kit.pillTones = {
  ok = { "ok", "ok-wash", "ok-line" },
  warn = { "warn", "warn-wash", "warn-line" },
  stop = { "stop", "stop-wash", "stop-line" },
  neutral = { "fg-muted", "ink-700", "line-strong" },
  officer = { "sand", "sand-wash", "sand-dim" },
  council = { "teal-text", "teal-wash", "teal-line" },
  hr = { "sand", "sand-wash", "sand-dim" },
  sr = { "teal", "teal-wash", "teal-line" },
}

local DOT_GAP = 6

-- A full-round pill 18 high in a tone, with its word and, when dot is true, a dot before it. Its
-- width is set once the fonts have loaded. Anchor it by a side or a corner.
function Kit.Pill(parent, tone, word, dot)
  local colours = Kit.pillTones[tone]
  if not colours then error("Kit.Pill: no tone " .. tostring(tone), 2) end
  local size = Kit.size.pill
  local pill = CreateFrame("Frame", nil, parent)
  pill:SetHeight(size.height)
  pill.tone = tone
  pill.box = Kit.BorderedBox(pill, Kit.radius.full, colours[3], colours[2])
  local left = size.sides
  if dot then
    pill.dot = Kit.Image(pill, "Circle.tga", size.dot, size.dot, colours[1], "ARTWORK")
    pill.dot:SetPoint("LEFT", pill, "LEFT", left, 0)
    left = left + size.dot + DOT_GAP
  end
  pill.text = Kit.Text(pill, "pill", colours[1])
  pill.text:SetPoint("LEFT", pill, "LEFT", left, 0)
  Kit.SetText(pill.text, word)
  Kit.AfterFonts(function()
    local width = Kit.Width(pill.text)
    if not width then return false end
    pill:SetWidth(left + width + size.sides)
  end)
  return pill
end

-- A status pill: ok, warn, stop or neutral, always with its dot and word (status never by colour
-- alone). Practice mode's pill is Kit.StatusPill(parent, "warn", "Practice").
function Kit.StatusPill(parent, tone, word)
  if tone ~= "ok" and tone ~= "warn" and tone ~= "stop" and tone ~= "neutral" then
    error("Kit.StatusPill: no status " .. tostring(tone), 2)
  end
  return Kit.Pill(parent, tone, word, true)
end

local ROLE_TONES = { Officer = "officer", Council = "council", Member = "neutral" }

-- A role pill: "Officer", "Council" or "Member".
function Kit.RolePill(parent, role)
  local tone = ROLE_TONES[role]
  if not tone then error("Kit.RolePill: no role " .. tostring(role), 2) end
  return Kit.Pill(parent, tone, role)
end

local TAG_SIDES = 6

-- A tag: a plain label, radius 2, never an action.
function Kit.Tag(parent, words)
  local tag = CreateFrame("Frame", nil, parent)
  tag:SetHeight(Kit.size.pill.height)
  tag.box = Kit.BorderedBox(tag, Kit.radius.tag, "line-strong", "ink-700")
  tag.text = Kit.Text(tag, "pill", "fg-2")
  tag.text:SetPoint("LEFT", tag, "LEFT", TAG_SIDES, 0)
  Kit.SetText(tag.text, words)
  Kit.AfterFonts(function()
    local width = Kit.Width(tag.text)
    if not width then return false end
    tag:SetWidth(width + 2 * TAG_SIDES)
  end)
  return tag
end

-- The empty state ---------------------------------------------------------------------------

local MARK_WIDTH, MARK_HEIGHT, MARK_ALPHA, EMPTY_GAP, EMPTY_TEXT = 28, 32, 0.28, 10, 340

-- An empty state filling width × height: the mark at 28%, a title and a sentence, centred.
function Kit.EmptyState(parent, width, height, title, sentence)
  local empty = CreateFrame("Frame", nil, parent)
  empty:SetSize(width, height)
  empty.box = Kit.BorderedBox(empty, Kit.radius.card, "line-strong", "ink-850")
  empty.title = Kit.Text(empty, "emptyTitle")
  empty.title:SetPoint("CENTER", empty, "CENTER", 0, 0)
  Kit.SetText(empty.title, title)
  empty.mark = Kit.Image(empty, "Mark.tga", MARK_WIDTH, MARK_HEIGHT, nil, "ARTWORK")
  empty.mark:SetAlpha(MARK_ALPHA)
  empty.mark:SetPoint("BOTTOM", empty.title, "TOP", 0, EMPTY_GAP)
  empty.sentence = Kit.Text(empty, "body")
  empty.sentence:SetWidth(math.min(EMPTY_TEXT, width - 2 * Kit.space.padSides))
  empty.sentence:SetJustifyH("CENTER")
  empty.sentence:SetPoint("TOP", empty.title, "BOTTOM", 0, -EMPTY_GAP)
  Kit.SetText(empty.sentence, sentence)
  return empty
end

-- Note bars ----------------------------------------------------------------------------------

-- Each tone's fill, line and text (DESIGN.md, Note bar).
Kit.noteTones = {
  info = { "teal-wash", "teal-line", "teal-text" },
  warn = { "warn-wash", "warn-line", "fg" },
  stop = { "stop-wash", "stop-line", "fg" },
}

local NOTE_SIDES, NOTE_TOP, NOTE_GAP = 12, 8, 10

-- A quiet small button (DESIGN.md, Buttons): fg-2 words, no fill until hovered (ink-800, fg).
local function quietButton(parent, words, onClick)
  local size = Kit.size.buttonSmall
  local button = CreateFrame("Button", nil, parent)
  button:SetHeight(size.height)
  button.box = Kit.Box(button, Kit.radius.control, "ink-800")
  Kit.Tint(button.box, "ink-800", 0)
  button.text = Kit.Text(button, "buttonSmall", "fg-2")
  button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
  Kit.SetText(button.text, words)
  button:SetScript("OnEnter", function(self)
    Kit.Tint(self.box, "ink-800", 1)
    self.text:SetTextColor(Kit.Color("fg"))
  end)
  button:SetScript("OnLeave", function(self)
    Kit.Tint(self.box, "ink-800", 0)
    self.text:SetTextColor(Kit.Color("fg-2"))
  end)
  button:SetScript("OnClick", onClick)
  Kit.AfterFonts(function()
    local width = Kit.Width(button.text)
    if not width then return false end
    button:SetWidth(width + 2 * size.sides)
  end)
  return button
end

-- A note bar width units wide: a sentence in a tone (info, warn or stop), radius 4. A warn note's
-- first words (lead) are in warn. button, when given, is { words, onClick }: one quiet small
-- button at the right. Its height fits the sentence once the fonts have loaded.
function Kit.NoteBar(parent, tone, width, sentence, lead, button)
  local colours = Kit.noteTones[tone]
  if not colours then error("Kit.NoteBar: no tone " .. tostring(tone), 2) end
  local note = CreateFrame("Frame", nil, parent)
  note:SetSize(width, Kit.size.buttonSmall.height + 2 * NOTE_TOP)
  note.tone = tone
  note.box = Kit.BorderedBox(note, Kit.radius.control, colours[2], colours[1])
  note.text = Kit.Text(note, "body", colours[3])
  note.text:SetPoint("LEFT", note, "LEFT", NOTE_SIDES, 0)
  if lead and tone ~= "warn" then error("Kit.NoteBar: only a warn note has first words in warn", 2) end
  local words = sentence
  if lead then words = "|cff" .. Kit.color.warn.hex:sub(2) .. lead .. "|r " .. sentence end
  note.text:SetText(words)
  if button then
    note.button = quietButton(note, button[1], button[2])
    note.button:SetPoint("RIGHT", note, "RIGHT", -NOTE_SIDES, 0)
  end
  Kit.AfterFonts(function()
    if not Kit.Width(note.text) then return false end
    local room = width - 2 * NOTE_SIDES - (note.button and note.button:GetWidth() + NOTE_GAP or 0)
    note.text:SetWidth(room)
    local tall = math.ceil(note.text:GetStringHeight())
    if note.button then tall = math.max(tall, Kit.size.buttonSmall.height) end
    note:SetHeight(tall + 2 * NOTE_TOP)
  end)
  return note
end

-- Long text --------------------------------------------------------------------------------

-- Text cut at a set width (DESIGN.md, Table: a raid name at 220).
Kit.CUT = 220

-- Whether byte i of words is inside a letter (a UTF-8 continuation byte).
local function inside(words, i)
  local byte = words:byte(i)
  return byte ~= nil and byte >= 0x80 and byte < 0xC0
end

-- Sets a one-line text's words, cut with … to fit width once the fonts have loaded (never
-- between the bytes of one letter). A cut text keeps its whole words in text.whole and has
-- text.cut set, for its tooltip. Only the latest call's cut is made.
function Kit.SetCutText(text, words, width)
  text:SetWordWrap(false)
  local request = {}
  text.whole, text.cut, text.cutRequest = words, false, request
  Kit.SetText(text, words)
  Kit.AfterFonts(function()
    if text.cutRequest ~= request then return end
    local whole = Kit.Width(text)
    if not whole then return false end
    if whole <= width then return end
    local keep = #words
    repeat
      keep = keep - 1
      while keep > 0 and inside(words, keep + 1) do keep = keep - 1 end
      Kit.SetText(text, words:sub(1, keep):gsub("%s+$", "") .. "…")
    until keep <= 0 or text:GetStringWidth() <= width
    text.cut = true
  end)
end

-- The table ------------------------------------------------------------------------------------

-- A row's fill in each state (DESIGN.md, Table); a plain row has none.
Kit.rowStates = { plain = false, hover = "ink-800", selected = "teal-wash" }

-- A fill w × h in a frame, square, or with its top or bottom corners round to sit inside a radius
-- 4 frame's line: a box at radius 3 with a square fill over its other half. Returns its parts.
local function fill(frame, colour, w, h, round)
  local inner = Kit.radius.control - 1
  local square = Kit.Line(frame, colour, w, round and h - inner or h, "BACKGROUND")
  if not round then
    square:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    return { square }
  end
  local box = Kit.Box(frame, inner, colour, "BACKGROUND", -1)
  local corner = round == "top" and "BOTTOMLEFT" or "TOPLEFT"
  square:SetPoint(corner, frame, corner)
  return { square, box }
end

local function paint(row, state)
  local colour = Kit.rowStates[state]
  for _, part in ipairs(row.fill) do
    if part.pieces then
      if colour then Kit.Tint(part, colour) end
      for _, piece in ipairs(part.pieces) do piece:SetAlpha(colour and 1 or 0) end
    else
      if colour then part:SetColorTexture(Kit.Color(colour)) end
      part:SetShown(colour and true or false)
    end
  end
  row.drawn = state
end

-- Sets a row's state: plain, hover or selected. Hovering a row shows hover, except on a selected
-- row, and leaving it shows its state again.
function Kit.RowState(row, state)
  if Kit.rowStates[state] == nil then error("Kit.RowState: no state " .. tostring(state), 2) end
  row.state = state
  paint(row, state)
end

-- An icon stand-in: a square at radius 2 on ink-700 with a 1-unit line in rgb (a class or item
-- quality colour), until the game's own icons are drawn.
local function icon(parent, size, rgb)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(size, size)
  frame.box = Kit.BorderedBox(frame, Kit.radius.tag, "ink-700", "ink-700", "ARTWORK")
  for _, piece in ipairs(frame.box.line.pieces) do piece:SetVertexColor(rgb[1], rgb[2], rgb[3], 1) end
  return frame
end

local ICON_GAP = 6

-- One cell's piece in a row, from x (its column's left) in a column w wide: a frame from a
-- function, or words (in body fg-2, or the cell's step and colour) with the cell's icon before.
local function cell(row, spec, x, w, right)
  local sides = Kit.size.table.sides
  if type(spec) == "function" then
    local piece = spec(row)
    if right then piece:SetPoint("RIGHT", row, "LEFT", x + w - sides, 0)
    else piece:SetPoint("LEFT", row, "LEFT", x + sides, 0) end
    return piece
  end
  if type(spec) == "string" then spec = { spec } end
  local left = x + sides
  local piece
  if spec.icon then
    piece = icon(row, spec.icon[1], spec.icon[2])
    piece:SetPoint("LEFT", row, "LEFT", left, 0)
    left = left + spec.icon[1] + ICON_GAP
  end
  local colour = type(spec.colour) == "string" and spec.colour or nil
  local text = Kit.Text(row, spec.step or "body", colour)
  if type(spec.colour) == "table" then text:SetTextColor(unpack(spec.colour)) end
  if right then
    text:SetJustifyH("RIGHT")
    text:SetPoint("RIGHT", row, "LEFT", x + w - sides, 0)
  else
    text:SetPoint("LEFT", row, "LEFT", left, 0)
  end
  Kit.SetCutText(text, spec[1], math.min(Kit.CUT, x + w - sides - left))
  text.icon = piece
  return text
end

local TIP_GAP = Kit.space.group

-- Hovering a row shows hover and, when any of its texts is cut, their whole words in the tooltip
-- under the first cut one.
local function enter(row)
  if row.state ~= "selected" then paint(row, "hover") end
  local lines, first = {}, nil
  for _, piece in ipairs(row.cells) do
    if piece.cut then
      lines[#lines + 1] = piece.whole
      first = first or piece
    end
  end
  if first then
    Kit.ShowTooltip(first, lines)
    Kit.sharedTooltip:ClearAllPoints()
    Kit.sharedTooltip:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 0, -TIP_GAP)
    row.tip = true
  end
end

local function leave(row)
  paint(row, row.state)
  if row.tip then
    Kit.HideTooltip()
    row.tip = nil
  end
end

-- A table width units wide (DESIGN.md, Table): a line frame at radius 4 on ink-900, a 24 header
-- on ink-850 with upper-case 11 fg-3 labels and a line under it, then 32-high rows with
-- line-faint lines between them. columns: { label, width, right = true for numbers }, their
-- widths adding up to width - 2. rows: one list of cells each, in the columns' order; a cell is
-- words, or { words, step =, colour = (a Kit.color name, or { r, g, b } for class and quality
-- colours, text only), icon = { size, { r, g, b } } }, or a function(row) returning a frame (a
-- pill). Text is cut with … to fit (at most Kit.CUT). Every row starts plain.
function Kit.Table(parent, width, columns, rows)
  local size = Kit.size.table
  local inner = width - 2
  local total = 0
  for _, column in ipairs(columns) do total = total + column.width end
  if total ~= inner then error("Kit.Table: the columns are " .. total .. " wide, not " .. inner, 2) end
  local tbl = CreateFrame("Frame", nil, parent)
  tbl:SetSize(width, 2 + size.header + 1 + #rows * size.row)
  tbl.box = Kit.BorderedBox(tbl, Kit.radius.control, "line", "ink-900")

  local head = CreateFrame("Frame", nil, tbl)
  head:SetPoint("TOPLEFT", tbl, "TOPLEFT", 1, -1)
  head:SetSize(inner, size.header)
  head.fill = fill(head, "ink-850", inner, size.header, "top")
  head.line = Kit.Line(tbl, "line", inner, 1)
  head.line:SetPoint("TOPLEFT", tbl, "TOPLEFT", 1, -(1 + size.header))
  tbl.header, tbl.labels = head, {}
  local x = 0
  for i, column in ipairs(columns) do
    local label = Kit.Text(head, "label")
    if column.right then
      label:SetJustifyH("RIGHT")
      label:SetPoint("RIGHT", head, "LEFT", x + column.width - size.sides, 0)
    else
      label:SetPoint("LEFT", head, "LEFT", x + size.sides, 0)
    end
    Kit.SetText(label, column[1])
    tbl.labels[i] = label
    x = x + column.width
  end

  tbl.rows = {}
  for r, cells in ipairs(rows) do
    local row = CreateFrame("Button", nil, tbl)
    row:SetPoint("TOPLEFT", tbl, "TOPLEFT", 1, -(1 + size.header + 1 + (r - 1) * size.row))
    row:SetSize(inner, size.row)
    row.fill = fill(row, "ink-800", inner, size.row, r == #rows and "bottom")
    if r < #rows then
      row.line = Kit.Line(row, "line-faint", inner, 1)
      row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    end
    row.cells = {}
    x = 0
    for i, column in ipairs(columns) do
      row.cells[i] = cell(row, cells[i], x, column.width, column.right)
      x = x + column.width
    end
    row:SetScript("OnEnter", enter)
    row:SetScript("OnLeave", leave)
    Kit.RowState(row, "plain")
    tbl.rows[r] = row
  end
  return tbl
end

-- A list that scrolls -------------------------------------------------------------------------

local BAR_ROOM, THUMB_MIN, WHEEL_STEP = 10, 24, 28

-- Places the scroll bar for the list's content: shown only when the content is taller than the
-- list, its thumb as tall as the part shown (at least 24) and as far down as the list is scrolled.
local function placeThumb(list)
  local view, content = list.scroll:GetHeight(), list.content:GetHeight()
  local range = math.max(0, content - view)
  local offset = math.min(list.scroll:GetVerticalScroll(), range)
  list.scroll:SetVerticalScroll(offset)
  list.track:SetShown(range > 0)
  if range <= 0 then return end
  local track = list.track:GetHeight()
  local tall = math.max(THUMB_MIN, math.floor(track * view / content))
  list.thumb:SetHeight(tall)
  list.thumb:ClearAllPoints()
  list.thumb:SetPoint("TOPLEFT", list.track, "TOPLEFT", 0, -math.floor((track - tall) * offset / range + 0.5))
end

-- Scrolls a list to offset units down its content, kept within it.
function Kit.ScrollTo(list, offset)
  local range = math.max(0, list.content:GetHeight() - list.scroll:GetHeight())
  list.scroll:SetVerticalScroll(math.max(0, math.min(offset, range)))
  placeThumb(list)
end

-- A list that scrolls, width × height (DESIGN.md, A list that scrolls): the add-on's own scroll
-- frame (the game's ScrollBox drew no rows in BF Probe v7) in a line frame at radius 4 on ink-900,
-- with a 4-wide ink-800 track and a line-strong thumb, 4 from the edge, shown only when the
-- content is taller than the list. Put rows in list.content (10 short of the right, clear of the
-- bar) and set its height; the bar follows. The mouse wheel scrolls 28 a step.
function Kit.ScrollList(parent, width, height)
  local bar = Kit.size.scrollBar
  local list = CreateFrame("Frame", nil, parent)
  list:SetSize(width, height)
  list.box = Kit.BorderedBox(list, Kit.radius.control, "line", "ink-900")
  list.scroll = CreateFrame("ScrollFrame", nil, list)
  list.scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 1, -1)
  list.scroll:SetSize(width - 2, height - 2)
  list.content = CreateFrame("Frame", nil, list.scroll)
  list.content:SetSize(width - 2 - BAR_ROOM, 0)
  list.scroll:SetScrollChild(list.content)
  list.scroll:EnableMouseWheel(true)
  list.scroll:SetScript("OnMouseWheel", function(self, delta)
    Kit.ScrollTo(list, self:GetVerticalScroll() - delta * WHEEL_STEP)
  end)
  list.track = CreateFrame("Frame", nil, list)
  list.track:SetSize(bar.width, height - 2 * bar.inset)
  list.track:SetPoint("TOPRIGHT", list, "TOPRIGHT", -bar.inset, -bar.inset)
  list.track.box = Kit.Box(list.track, Kit.radius.full, "ink-800", "ARTWORK")
  list.thumb = CreateFrame("Frame", nil, list.track)
  list.thumb:SetWidth(bar.width)
  list.thumb.box = Kit.Box(list.thumb, Kit.radius.full, "line-strong", "OVERLAY")
  list.content:HookScript("OnSizeChanged", function() placeThumb(list) end)
  placeThumb(list)
  return list
end

-- The kit-data page ----------------------------------------------------------------------------

local COLUMN, GAP, CARD_SIDES, CARD_TOP, ROW1, ROW2 = 408, Kit.space.cards, 16, 14, 216, 256

-- The sample's class and item-quality colours: the site's on-ink values (DESIGN.md, Colours), for
-- text and the icon stand-ins only.
local function rgb(hex)
  local function part(from) return tonumber(hex:sub(from, from + 1), 16) / 255 end
  return { part(1), part(3), part(5) }
end
local CLASS = {
  warrior = rgb("C79C6E"), paladin = rgb("F58CBA"), hunter = rgb("ABD473"), rogue = rgb("FFF569"),
  priest = rgb("F2F2F2"), shaman = rgb("3A9BE8"), mage = rgb("69CCF0"), warlock = rgb("9C8BD8"),
  druid = rgb("FF7D0A"),
}
local QUALITY = { uncommon = rgb("1EFF00"), rare = rgb("3A9BE8"), epic = rgb("B866F5") }
KitData.CLASS, KitData.QUALITY = CLASS, QUALITY

local PEOPLE = {
  { "Ashla Brightwater", "priest" }, { "Corwin Ashdown", "warrior" }, { "Maelis Thornbury", "druid" },
  { "Wilhelminaar Thistlewoode", "warlock" }, { "Doran Fairweather", "paladin" }, { "Tessaly Quill", "mage" },
  { "Brannoc Hale", "hunter" }, { "Ivo Marchbank", "rogue" }, { "Sefa Oakhollow", "shaman" },
}

local ITEM_ICON, CLASS_ICON, LIST_ROW, LIST_HEIGHT = 18, 14, 28, 160

local function itemCell(name, quality)
  return { name, step = "strong", colour = QUALITY[quality], icon = { ITEM_ICON, QUALITY[quality] } }
end

local function playerCell(name, class)
  return { name, step = "strong", colour = CLASS[class], icon = { CLASS_ICON, CLASS[class] } }
end

local function pillCell(tone, word)
  return function(row) return Kit.Pill(row, tone, word) end
end

-- Design A's sample table, with a long item name added so the cut shows (#279).
local COLUMNS = {
  { "Item", width = 264 }, { "Player", width = 264 }, { "Reserve", width = 90 },
  { "Roll", width = 76, right = true }, { "Won tonight", width = 100, right = true },
}
local ROWS = {
  { itemCell("Band of the Barrow King", "epic"), playerCell("Wilhelminaar Thistlewoode", "warlock"),
    pillCell("hr", "HR"), "–", "0" },
  { itemCell("Emberwake Mantle", "epic"), playerCell("Sefa Oakhollow", "shaman"),
    pillCell("sr", "SR"), "87", "1" },
  { itemCell("Scale of the Brood", "rare"), playerCell("Doran Fairweather", "paladin"),
    pillCell("sr", "SR"), "64", "2" },
  { itemCell("Ashen Wristguards", "uncommon"), playerCell("Ivo Marchbank", "rogue"),
    { "Open roll", step = "help" }, "12", "0" },
  { itemCell("Greatcloak of the Unbroken Bureaucratic Oath", "epic"), playerCell("Corwin Ashdown", "warrior"),
    pillCell("sr", "SR"), "41", "0" },
}
local ROW_STATES = { "plain", "hover", "selected", "plain", "plain" }

-- A card at x, y (from the page's top left), spans columns wide and height high, with its eyebrow.
local function card(page, x, y, spans, height, eyebrow)
  local frame = CreateFrame("Frame", nil, page)
  frame:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
  frame:SetSize(spans * COLUMN + (spans - 1) * GAP, height)
  Kit.BorderedBox(frame, Kit.radius.card, "line", "ink-850")
  frame.eyebrow = Kit.Text(frame, "eyebrow")
  frame.eyebrow:SetPoint("TOPLEFT", frame, "TOPLEFT", CARD_SIDES, -CARD_TOP)
  Kit.SetText(frame.eyebrow, eyebrow)
  frame.inner = frame:GetWidth() - 2 * CARD_SIDES
  return frame
end

-- Texts stacked down a card from y: each { step, words, its piece's state, the gap under it }.
local function stack(frame, y, lines, drawn)
  for _, line in ipairs(lines) do
    local text = Kit.Text(frame, line[1])
    text:SetPoint("TOPLEFT", frame, "TOPLEFT", CARD_SIDES, -y)
    Kit.SetText(text, line[2])
    y = y + Kit.type[line[1]].size + line[4]
    drawn[#drawn + 1] = "type:" .. line[3]
  end
end

-- Pieces in a line from the previous one's right, 10 apart.
local function inline(frame, x, y, pieces)
  local previous
  for _, piece in ipairs(pieces) do
    if previous then
      piece:SetPoint("LEFT", previous, "RIGHT", 10, 0)
    else
      piece:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    end
    previous = piece
  end
end

local function build(page)
  local drawn, shown = {}, {}
  KitData.shown = shown

  -- Type: the steps design A samples, in its words.
  local typeCard = card(page, 0, 0, 1, ROW1, "Type")
  stack(typeCard, 38, {
    { "eyebrow", "Cinzel 10 · eyebrow", "eyebrow", 4 },
    { "sectionTitle", "Newsreader 24 · title", "sectionTitle", 10 },
    { "cardTitle", "Newsreader semibold 16 · card title", "cardTitle", 10 },
  }, drawn)
  local strong = Kit.Text(typeCard, "strong")
  strong:SetPoint("TOPLEFT", typeCard, "TOPLEFT", CARD_SIDES, -112)
  Kit.SetText(strong, "Archivo medium 13")
  local body = Kit.Text(typeCard, "body")
  body:SetPoint("LEFT", strong, "RIGHT", 0, 0)
  Kit.SetText(body, " · Archivo 13 body")
  drawn[#drawn + 1], drawn[#drawn + 2] = "type:strong", "type:body"
  stack(typeCard, 134, {
    { "help", "Archivo 12 · help and captions", "help", 12 },
    { "label", "Archivo semibold 11 · labels", "label", 12 },
    { "body", "Numbers: 12 awards · 19:42 · Roll 87", "numbers", 0 },
  }, drawn)

  -- Pills and tags.
  local pills = card(page, COLUMN + GAP, 0, 1, ROW1, "Pills and tags")
  shown.pills = {
    hr = Kit.Pill(pills, "hr", "HR"), sr = Kit.Pill(pills, "sr", "SR"),
    tag = Kit.Tag(pills, "Disenchant/bank"),
    ok = Kit.StatusPill(pills, "ok", "In sync"), warn = Kit.StatusPill(pills, "warn", "Waiting"),
    stop = Kit.StatusPill(pills, "stop", "Not sent"),
    neutral = Kit.StatusPill(pills, "neutral", "Not connected"),
    officer = Kit.RolePill(pills, "Officer"), council = Kit.RolePill(pills, "Council"),
    member = Kit.RolePill(pills, "Member"), practice = Kit.StatusPill(pills, "warn", "Practice"),
  }
  local p = shown.pills
  inline(pills, CARD_SIDES, 36, { p.hr, p.sr, p.tag })
  inline(pills, CARD_SIDES, 64, { p.ok, p.warn, p.stop, p.neutral })
  inline(pills, CARD_SIDES, 92, { p.officer, p.council, p.member, p.practice })
  local caption = Kit.Text(pills, "help")
  caption:SetPoint("TOPLEFT", pills, "TOPLEFT", CARD_SIDES, -118)
  Kit.SetText(caption, "Status: a dot (Circle.tga) and a word, never colour alone.")
  for _, key in ipairs({ "hr", "sr" }) do drawn[#drawn + 1] = "pill:" .. key end
  drawn[#drawn + 1] = "tag:plain"
  for _, key in ipairs({ "ok", "warn", "stop", "neutral", "officer", "council", "member", "practice" }) do
    drawn[#drawn + 1] = "pill:" .. key
  end

  -- The empty state.
  local emptyCard = card(page, 2 * (COLUMN + GAP), 0, 1, ROW1, "Empty state")
  shown.empty = Kit.EmptyState(emptyCard, emptyCard.inner, ROW1 - 36 - CARD_TOP, "No loot yet tonight",
    "Loot a boss and its drops show here.")
  shown.empty:SetPoint("TOPLEFT", emptyCard, "TOPLEFT", CARD_SIDES, -36)
  drawn[#drawn + 1] = "empty:default"

  -- The table: a header, then rows plain, hover, selected, "Open roll" and one cut.
  local tableCard = card(page, 0, ROW1 + GAP, 2, ROW2, "Table: header, rows, hover, selected")
  shown.table = Kit.Table(tableCard, tableCard.inner, COLUMNS, ROWS)
  shown.table:SetPoint("TOPLEFT", tableCard, "TOPLEFT", CARD_SIDES, -36)
  for r, state in ipairs(ROW_STATES) do Kit.RowState(shown.table.rows[r], state) end
  local tableCaption = Kit.Text(tableCard, "help")
  tableCaption:SetPoint("TOPLEFT", tableCard, "TOPLEFT", CARD_SIDES, -(36 + shown.table:GetHeight() + 8))
  Kit.SetText(tableCaption, "Class and item-quality colours are for text only. The small squares stand in "
    .. "for the game's class icons and item icons.")
  for _, state in ipairs({ "header", "plain", "hover", "selected", "cut" }) do
    drawn[#drawn + 1] = "table:" .. state
  end

  -- A list that scrolls: 30 people, taller than the list, so its bar shows.
  local listCard = card(page, 2 * (COLUMN + GAP), ROW1 + GAP, 1, ROW2, "A list that scrolls")
  local list = Kit.ScrollList(listCard, listCard.inner, LIST_HEIGHT)
  list:SetPoint("TOPLEFT", listCard, "TOPLEFT", CARD_SIDES, -36)
  local width = list.content:GetWidth()
  for i = 1, 30 do
    local person = PEOPLE[(i - 1) % #PEOPLE + 1]
    local row = CreateFrame("Frame", nil, list.content)
    row:SetSize(width, LIST_ROW)
    row:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -(i - 1) * LIST_ROW)
    local line = Kit.Line(row, "line-faint", width, 1)
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    local square = icon(row, CLASS_ICON, CLASS[person[2]])
    square:SetPoint("LEFT", row, "LEFT", Kit.size.table.sides, 0)
    row.name = Kit.Text(row, "strong")
    row.name:SetTextColor(unpack(CLASS[person[2]]))
    row.name:SetPoint("LEFT", square, "RIGHT", ICON_GAP, 0)
    Kit.SetText(row.name, person[1])
    row.number = Kit.Text(row, "help")
    row.number:SetJustifyH("RIGHT")
    row.number:SetPoint("RIGHT", row, "RIGHT", -Kit.size.table.sides, 0)
    Kit.SetText(row.number, tostring(i))
  end
  list.content:SetHeight(30 * LIST_ROW)
  shown.list = list
  local listCaption = Kit.Text(listCard, "help")
  listCaption:SetPoint("TOPLEFT", listCard, "TOPLEFT", CARD_SIDES, -(36 + LIST_HEIGHT + 8))
  Kit.SetText(listCaption, "The add-on's own scroll frame: 4-unit track and thumb.")
  drawn[#drawn + 1] = "list:scrolls"

  -- Note bars: info, warn, stop, and one with a quiet small button (design A's practice note).
  local notesCard = card(page, 0, ROW1 + GAP + ROW2 + GAP, 3, 228, "Note bars")
  shown.notes = {
    info = Kit.NoteBar(notesCard, "info", notesCard.inner,
      "You're on the loot council tonight. Items sent to the council show here for your vote."),
    warn = Kit.NoteBar(notesCard, "warn", notesCard.inner,
      "Messages to other officers wait until it ends. Nothing is lost.", "Boss fight."),
    stop = Kit.NoteBar(notesCard, "stop", notesCard.inner,
      "Hollis Grey now has the item on the record, but its raid chat line couldn't be posted. "
        .. "Type /bf log for why."),
    button = Kit.NoteBar(notesCard, "warn", notesCard.inner,
      "Reserves are made up from your group. Nothing is recorded or sent to the site.", "Practice mode.",
      { "Turn off", function() end }),
  }
  local previous
  for _, key in ipairs({ "info", "warn", "stop", "button" }) do
    local note = shown.notes[key]
    if previous then
      note:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -Kit.space.cards)
    else
      note:SetPoint("TOPLEFT", notesCard, "TOPLEFT", CARD_SIDES, -36)
    end
    previous = note
    drawn[#drawn + 1] = "note:" .. key
  end
  return drawn
end

Kit.AddPage("kit-data", "Data", build)
