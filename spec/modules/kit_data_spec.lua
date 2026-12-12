-- luacheck: max line length 130
-- The toolkit's data pieces (#273) against design A's Components (design/212-addon-look/DESIGN.md
-- and its kit-data state): pills and tags, the empty state, the note bars and the kit-data page.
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

describe("the kit-data page (#273)", function()
  local ns, Kit, KitSample

  -- What design A's kit-data state shows, in order, with the note bar carrying a button (#273's
  -- brief); the table and the scrolling list come with #279.
  local PIECES = {
    "type:eyebrow", "type:sectionTitle", "type:cardTitle", "type:strong", "type:body", "type:help",
    "type:label", "type:numbers",
    "pill:hr", "pill:sr", "tag:plain", "pill:ok", "pill:warn", "pill:stop", "pill:neutral",
    "pill:officer", "pill:council", "pill:member", "pill:practice",
    "empty:default",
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
