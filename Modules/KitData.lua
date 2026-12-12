-- KitData: the toolkit's data pieces (#273), from design A's Components
-- (design/212-addon-look/DESIGN.md): pills and tags, the empty state and the note bars, each a Kit
-- function built from Kit's values and helpers alone. It adds the kit-data page to /bf toolkit,
-- drawn as design A's kit-data state shows it; the table and the scrolling list come next (#279).
-- The note bar's quiet button is drawn here, not with the controls page's buttons, so this part
-- waits for no other page. Not yet seen in the game (#227 checks): pills and tags 18 high, the
-- smallest boxes the toolkit draws.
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
  Kit.AfterFonts(function() pill:SetWidth(math.ceil(left + pill.text:GetStringWidth() + size.sides)) end)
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
  Kit.AfterFonts(function() tag:SetWidth(math.ceil(tag.text:GetStringWidth() + 2 * TAG_SIDES)) end)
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
  Kit.AfterFonts(function() button:SetWidth(math.ceil(button.text:GetStringWidth()) + 2 * size.sides) end)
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
    local room = width - 2 * NOTE_SIDES - (note.button and note.button:GetWidth() + NOTE_GAP or 0)
    note.text:SetWidth(room)
    local tall = math.ceil(note.text:GetStringHeight())
    if note.button then tall = math.max(tall, Kit.size.buttonSmall.height) end
    note:SetHeight(tall + 2 * NOTE_TOP)
  end)
  return note
end

-- The kit-data page ----------------------------------------------------------------------------

local COLUMN, GAP, CARD_SIDES, CARD_TOP, ROW1 = 408, Kit.space.cards, 16, 14, 216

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

  -- Note bars: info, warn, stop, and one with a quiet small button (design A's practice note).
  local notesCard = card(page, 0, ROW1 + GAP, 3, 228, "Note bars")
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
