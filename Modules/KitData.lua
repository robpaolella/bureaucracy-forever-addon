-- KitData: the toolkit's data pieces (#273, #279), from design A's Components
-- (design/212-addon-look/DESIGN.md): pills and tags, the empty state, the note bars, the table and
-- the add-on's own scrolling list, each a Kit function built from Kit's values and helpers alone.
-- The note bar's quiet button is drawn here, not with the controls' buttons; the table's tooltip is
-- the overlays' shared one (Kit.ShowTooltip). Not yet seen in the game (#227 checks): pills and
-- tags 18 high, the smallest boxes the toolkit draws; the list's ScrollFrame clipping its rows, as
-- the old screens' scroll frames do.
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

local ROLE_TONES = { ["Officer or Raid Lead"] = "officer", Council = "council", Member = "neutral" }

-- A role pill: "Officer or Raid Lead", "Council" or "Member".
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

local BAR_ROOM, THUMB_MIN = 10, 24

-- One mouse-wheel notch, in window units, for every scrolling area (lists, pages and menus): three rows.
Kit.WHEEL_STEP = 84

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
-- bar) and set its height; the bar follows. The mouse wheel scrolls Kit.WHEEL_STEP (84) a step.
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
    Kit.ScrollTo(list, self:GetVerticalScroll() - delta * Kit.WHEEL_STEP)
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

-- Class and item-quality colours: the site's on-ink values (DESIGN.md, Colours), for text and icons.
local function rgb(hex)
  local function part(from) return tonumber(hex:sub(from, from + 1), 16) / 255 end
  return { part(1), part(3), part(5) }
end
KitData.CLASS = {
  warrior = rgb("C79C6E"), paladin = rgb("F58CBA"), hunter = rgb("ABD473"), rogue = rgb("FFF569"),
  priest = rgb("F2F2F2"), shaman = rgb("3A9BE8"), mage = rgb("69CCF0"), warlock = rgb("9C8BD8"),
  druid = rgb("FF7D0A"),
}
KitData.QUALITY = { uncommon = rgb("1EFF00"), rare = rgb("3A9BE8"), epic = rgb("B866F5") }
