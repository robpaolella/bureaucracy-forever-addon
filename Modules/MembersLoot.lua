-- MembersLoot: the members' Loot section (#323), as design C draws it (design/214-members-council,
-- revision 1: the drops, passed, crowded, empty, boss-fight, no-lm, lm-no-addon, lm-not-officer,
-- catching-up and caught-up states). Window shows it in place of Loot's list when this copy holds no
-- raid reserves (members' mode) and the player isn't the loot master (who hands out loot with
-- Loot's list). It shows only what the game-named loot master sent: their sessions' listings, calls
-- and results (Session.View), never anyone else's.
-- MembersLoot.View() is the section as data: its state (list, no-lm, catching, no-addon, not-officer
-- or empty), the For you card (what waits for the player's answer, what is coming to them with its
-- time left, or their reserves that have dropped), the welcome note after a catch-up, and one row per
-- copy tonight, oldest first, no boss headings and no award actions: a done row with its result, a
-- waiting one with its reserves, a called one with its Roll / Pass buttons (Requests, #232: they act
-- once each, on the row and on the card), or a loot council's Want it / Pass, with Pass instead once
-- wanted, and for a council item the player's class can't use (CanUse) no buttons and why: "The loot
-- council is deciding. Not for shamans (plate)." (#325). Nothing is sent from here but through those
-- buttons and the council table's Vote.
-- A council member (#326; design C's council-vote, council-voted, council-awarded and council-removed)
-- sees each open council request's row with the counts and the council table under it, without the
-- loot master's actions (CouncilTable), and "You're on tonight's loot council." at the top. What this
-- copy remembers for the session only, nothing saved: each request's last table, drawn greyed with
-- Close once the loot master awards it (after a /reload or a late join past the award, only the
-- result shows), and the council as last held, so a newer U that leaves the player out while a
-- request is open says they were taken off until it closes or they are put back.
-- What a member's copy can't know, and the section says less for: a disenchant/bank result names who
-- it is owed to only when the R carries one (ADDON-SPEC 10.8; else it just says disenchant/bank), and
-- the raid's reserves aren't held, so the card's reserves line lists only the drops seen so far.
-- The loot master has no add-on, or the add-on has no reserves, is told from presence (#243):
-- a name never heard from is "without the add-on", one heard from that sent nothing in the catch-up's
-- first moments is "without tonight's reserves".
-- Assumed, not seen in the game: the 15 seconds a catch-up is given to answer.
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local MembersLoot = {}
ns.MembersLoot = MembersLoot

local CONTENT = Kit.size.window.width - 2 - 2 * Kit.space.padSides
local ROW, FY, SIDES, ICON, GAP, PILL_GAP, TIME = 54, 50, 10, 18, 6, 8, 96
local TOP = 7
local NOTE_SIDES, NOTE_TOP, NOTE_GAP = 12, 8, 14
local CARD_SIDES, CARD_TOP, CARD_HEAD, LIST_PAD = 12, 10, 24, 8
local INSET_LEFT, INSET_SIDES = 40, 12 -- the council table's inset under its row, as Loot's
local EMPTY_HEIGHT = 184
local QUALITY = { [2] = "uncommon", [3] = "rare", [4] = "epic" }
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
-- How long a copy that just met a loot master waits for their catch-up before it says why nothing
-- came, and how soon after meeting them the catch-up's answer still counts as one.
MembersLoot.CATCH_WAIT, MembersLoot.CATCH_ANSWER = 15, 30

MembersLoot.FIGHT = { "Boss fight.", "Loot waits until it's over." }
MembersLoot.EMPTY = {
  ["no-lm"] = { "No loot master yet", "Loot shows here once the raid has a loot master." },
  catching = { "Catching up on tonight's loot", "One moment." },
  ["no-addon"] = { "Nothing to show",
    "Loot shows here when the loot master uses the add-on with tonight's reserves." },
  ["not-officer"] = { "Nothing to show",
    "Loot shows here when the loot master uses the add-on with tonight's reserves." },
  empty = { "No loot yet tonight", "Each boss's loot shows here once it's down." },
}
MembersLoot.NO_ADDON = { "%s is running loot without the add-on tonight.",
  "Watch raid chat and /roll when you're called." }
MembersLoot.NOT_OFFICER = { "%s is running loot without tonight's reserves.",
  "Watch raid chat and /roll when you're called." }
MembersLoot.WELCOME = "Welcome in. Here's tonight's loot from the first %s."
MembersLoot.OK = "OK"
MembersLoot.CARD = { eyebrow = "For you", none = "Nothing waiting for your answer",
  waiting = "%d waiting for your answer" }
MembersLoot.METHODS = { HR = "hard reserve", SR = "soft reserve", MAIN_SPEC = "main spec",
  OFF_SPEC = "off spec", OPEN_ROLL = "open roll", LOOT_COUNCIL = "loot council" }
MembersLoot.HEADINGS = { HR = "Hard reserve roll-off", SR = "Soft reserve roll-off", OPEN = "Open roll" }
MembersLoot.COUNCIL = { deciding = "The loot council is deciding.",
  passed = "You passed. The loot council is deciding.",
  -- A council member's (#326).
  voting = "The loot council is deciding: %d would like it, %d of %d votes in.",
  youPassed = " You passed on it.",
  on = "You're on tonight's loot council.", off = "You're no longer on tonight's loot council.",
  offAt = "%s took you off at %s.", offVote = "%s took you off at %s, so your vote on %s was removed." }

local plain = ns.Sync.Plain

local function coloured(name) return ns.Window.ClassColour(name) .. plain(name) .. "|r" end
local function strong(words) return "|cff" .. Kit.color.fg.hex:sub(2) .. words .. "|r" end

local function mentions(names)
  for _, name in ipairs(names or {}) do
    if ns.IsPlayer(name) then return true end
  end
  return false
end

-- "you, A and B": the player first, two named past three and the rest counted.
local function people(names)
  local list, me = {}, false
  for _, name in ipairs(names or {}) do
    if ns.IsPlayer(name) then me = true else list[#list + 1] = coloured(name) end
  end
  if me then table.insert(list, 1, "you") end
  if #list > 3 then return list[1] .. ", " .. list[2] .. " and " .. (#list - 2) .. " more" end
  if #list < 2 then return list[1] or "" end
  return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- The item's name, colour and icon from what the game knows, else a placeholder until it does.
local function describe(item)
  local name, _, quality, _, _, _, _, _, _, icon = ns.GetItemInfo(item)
  local rgb = QUALITY[quality or -1] and ns.KitData.QUALITY[QUALITY[quality]]
  return name or ("Item " .. item), rgb, icon or QUESTION_MARK
end

-- The loot master, met, and what this copy has heard of them -----------------------------------------

-- watch: the loot master this copy is following since GetTime() `since`; whether it held nothing of
-- theirs then (fresh); when their first E came (summaryAt); the catch-up's welcome (the number of
-- bosses it brought, or nil), and whether OK put it away.
local watch = {}

local function master()
  local name = ns.Roles.LootMaster()
  if not name or ns.IsPlayer(name) or not IsInGroup() then return nil end
  return name
end

local function summary(owner) return ns.Session.saved.summaries and ns.Session.saved.summaries[owner] end

local function sessionsOf(owner)
  local list = {}
  for _, session in ipairs(ns.Session.View()) do
    if session.owner == owner and #session.copies > 0 then list[#list + 1] = session end
  end
  table.sort(list, function(a, b)
    if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) < (b.at or 0) end
    return a.sid < b.sid
  end)
  return list
end

-- Follows the game-named loot master: a new one starts a new watch.
local function follow()
  local owner = master()
  if owner ~= watch.owner then
    watch = { owner = owner }
    if owner then
      watch.since = GetTime()
      watch.fresh = #sessionsOf(owner) == 0
      watch.summaryAt = summary(owner) and watch.since or nil
      -- Look again when the wait is over, to say why nothing came.
      C_Timer.After(MembersLoot.CATCH_WAIT + 1, function() ns.Window.Refresh() end)
    end
  end
  return owner
end

-- What came since the last look: a catch-up's answer (its E, which ends it) that brought sessions.
local function heard()
  local owner = follow()
  if not owner or watch.summaryAt or not summary(owner) then return end
  watch.summaryAt = GetTime()
  local count = #sessionsOf(owner)
  if watch.fresh and count > 0 and watch.summaryAt - watch.since <= MembersLoot.CATCH_ANSWER then
    watch.welcome = count
  end
end

-- The council, as this copy has seen it this session (#326) ----------------------------------------

-- snapshots: by owner;sid;copy, the last council table of an open council request the player could
-- vote on ({ call, view }), drawn greyed once it is awarded; closed: by the same key, the call whose
-- awarded table Close put away; onCouncil: by owner, whether the player was on their council at the
-- last look; removed: the note of a player taken off mid-vote ({ owner, at, item, voted, calls (the
-- requests open then, key -> call) }), until those close or they are put back.
local snapshots, closed, onCouncil, removed = {}, {}, {}, nil

local function firstOf(name) return name:match("^(%S+)") or name end

-- Looks at the game-named loot master's council and open council requests: after every change the
-- loot session hears, and before each view.
local function capture()
  local owner = master()
  if not owner then return end
  local member = ns.Requests.OnCouncil()
  local opens = {}
  for _, session in ipairs(sessionsOf(owner)) do
    for _, held in ipairs(session.copies) do
      local key = table.concat({ owner, session.sid, held.copy }, ";")
      local call, stage = held.call, held.stage
      if call and call.mode == "LC" then
        opens[#opens + 1] = { key = key, sid = session.sid, copy = held.copy, call = call.rev,
          item = held.listing.item }
      elseif call or (stage and stage.kind == "R" and stage.outcome ~= "A") then
        -- Called again as a roll-off, taken back or undone: the council's table is over, unawarded.
        snapshots[key] = nil
      end
    end
  end
  -- Taken off: on the council at the last look, not now, with a request open. Their vote is the one
  -- the last table showed (Council.Votes no longer counts it).
  if onCouncil[owner] and not member and #opens > 0 then
    local calls, voted = {}, nil
    for _, open in ipairs(opens) do
      calls[open.key] = open.call
      local snap = snapshots[open.key]
      for _, person in ipairs(snap and snap.call == open.call and snap.view.people or {}) do
        if person.mine and not voted then voted = open end
      end
    end
    removed = { owner = owner, at = date("%H:%M", time()), item = (voted or opens[1]).item,
      voted = voted ~= nil, calls = calls }
  end
  onCouncil[owner] = member
  if removed then
    local open = false
    for _, each in ipairs(opens) do open = open or removed.calls[each.key] == each.call end
    if member or removed.owner ~= owner or not open then removed = nil end
  end
  for _, open in ipairs(opens) do
    local view = member and ns.CouncilTable.View(open.sid, open.copy) or nil
    snapshots[open.key] = view and { call = open.call, view = view } or nil
  end
end

-- The rows -----------------------------------------------------------------------------------------

local function timeLeft(session)
  if not session.at then return nil end
  local left = session.at + ns.Requests.TRADE_SECONDS - time()
  if left <= 0 then return nil end
  local tone = left < 600 and "stop" or left < 1800 and "warn" or nil
  return { value = ns.Requests.TimeWords(left), tone = tone }
end

-- What a copy's result says.
local function resultText(owner, stage)
  if stage.method == "DISENCHANT_BANK" then
    return stage.winner and ("Disenchant/bank: to " .. coloured(stage.winner) .. ".") or "Disenchant/bank."
  end
  local how = MembersLoot.METHODS[stage.method] .. (stage.roll and (", roll " .. stage.roll) or "")
  if ns.IsPlayer(stage.winner) then
    return strong("You won it") .. " (" .. how .. "). " .. coloured(owner) .. " will trade it to you."
  end
  return "Awarded to " .. coloured(stage.winner) .. " (" .. how .. ")."
end

-- What a copy waiting for an award says before any call: its reserves.
local function reserveText(listing)
  local names = listing.names
  if listing.answer == "OPEN" or #names == 0 then return "Nobody reserved it: open roll." end
  local hard = listing.answer == "HR"
  if #names == 1 then
    if ns.IsPlayer(names[1]) then return "Your " .. (hard and "hard" or "soft") .. " reserve." end
    return (hard and "Hard" or "Soft") .. " reserved by " .. coloured(names[1]) .. "."
  end
  return (hard and "Hard" or "Soft") .. " reserve roll-off between " .. people(names) .. "."
end

-- What an open roll-off or open roll says to the player, from their request (Requests) when they are in
-- it.
local function callText(held, request)
  local call = held.call
  local label = MembersLoot.HEADINGS[call.mode]
  if request and request.answer == "Rolled" then return request.text end
  if request and request.answer == "Passed" then
    local others = {}
    for _, name in ipairs(call.names) do
      if not ns.IsPlayer(name) then others[#others + 1] = name end
    end
    if call.mode == "OPEN" or #others == 0 then return "You passed." end
    return "You passed. " .. label .. " for " .. people(others) .. "."
  end
  if call.mode == "OPEN" then return "Open roll: anyone can roll." end
  if request then
    local again = call.round > 1 and "Roll again!" or "Roll now!"
    return label .. " between " .. people(call.names) .. ". " .. again
  end
  return label .. " between " .. people(call.names) .. ", rolling now."
end

-- One copy as a row: { key, item, text, pills = { { tone, word, dot } or { tag } }, tag, done, won, request,
-- buttons (the request's, none in a boss fight), time = { value, tone }, mine (the reserve it holds
-- for the player: "HR" or "SR"), council (the council table's view, for a council member) }.
local function rowOf(session, held, requests, fight, member)
  local listing, stage = held.listing, held.stage
  local row = { key = table.concat({ session.owner, session.sid, held.copy }, ";"), item = listing.item,
    pills = {}, buttons = {}, copy = held.copy }
  if listing.answer ~= "OPEN" and mentions(listing.names) then
    row.mine = listing.answer
    local tone = listing.answer == "HR" and "hr" or "sr"
    row.pills[#row.pills + 1] = { tone = tone, word = "Your " .. listing.answer }
  end
  -- A copy's place among the copies of its own item: a session's numbers run through all its drops.
  local same, place = 0, 0
  for _, other in ipairs(session.copies) do
    if other.listing.item == listing.item then
      same = same + 1
      if other.copy <= held.copy then place = place + 1 end
    end
  end
  if same > 1 then row.tag = ("Copy %d of %d"):format(place, same) end
  local request = requests[session.sid .. ";" .. held.copy]
  if stage and stage.kind == "R" and stage.outcome == "A" then
    row.done, row.text = true, resultText(session.owner, stage)
    if stage.winner and ns.IsPlayer(stage.winner) then
      row.won = true
      row.pills[#row.pills + 1] = { tone = "ok", word = "Won", dot = true }
      row.time = timeLeft(session)
    end
    -- The council member's last table of it, greyed, until Close (#326).
    local snap, key = snapshots[row.key], row.key
    if snap and stage.method == "LOOT_COUNCIL" and stage.rev > snap.call and closed[key] ~= snap.call then
      row.council = ns.CouncilTable.Over(snap.view, stage, session.owner)
      row.council.onClose = function()
        closed[key] = snap.call
        ns.Window.Refresh()
      end
    end
  elseif held.call and held.call.mode == "LC" then
    -- The loot council's (#325): Want it and Pass, unless the player's class can't use it; for a
    -- council member the counts and the council table (#326).
    row.pills[#row.pills + 1] = { tone = "council", word = "Loot council" }
    local council = member and ns.CouncilTable.View(session.sid, held.copy) or nil
    if council then
      -- No buttons in a boss fight: Vote waits for its end too.
      council.held = fight
      row.council = council
      local passed = held.passed or (request and request.answer == "Passed")
      row.text = MembersLoot.COUNCIL.voting:format(#council.people, council.cast, council.size)
        .. (passed and MembersLoot.COUNCIL.youPassed or "")
    elseif request and request.answer == "Sent" then
      row.text = ns.Requests.COUNCIL.wanted
    elseif request and request.answer == "Passed" then
      row.text = MembersLoot.COUNCIL.passed
    elseif request then
      row.text = ns.Requests.COUNCIL.ask
    else
      local ok, why = ns.CanUse.Check(listing.item)
      local words = ok == false and ns.CanUse.Words(why)
      if why and why.tag then row.pills[#row.pills + 1] = { tag = why.tag } end
      row.text = MembersLoot.COUNCIL.deciding .. (words and (" " .. words) or "")
    end
    if request and not fight then
      row.request = request
      -- Vote is the pop-up's: the row is where it leads.
      for _, spec in ipairs(request.buttons) do
        if spec.id ~= "vote" then row.buttons[#row.buttons + 1] = spec end
      end
    end
  elseif held.call then
    row.called = true
    row.pills[#row.pills + 1] = { tone = "neutral", word = "Rolling", dot = true }
    row.text = callText(held, request)
    if request and not fight then
      row.request = request
      if not request.answer then row.buttons = request.buttons end
    end
  else
    row.text = reserveText(listing)
  end
  return row
end

local function requestsByCopy()
  local by = {}
  for _, request in ipairs(ns.Requests.List()) do
    if (request.kind == "roll" or request.kind == "council") and not request.info then
      by[request.session .. ";" .. request.copy] = request
    end
  end
  return by
end

local function reservesLine(rows)
  local words, seen = {}, {}
  for _, row in ipairs(rows) do
    local id = row.item .. ":" .. tostring(row.mine)
    if row.mine and not seen[id] then
      seen[id] = true
      words[#words + 1] = (describe(row.item)) .. " (" .. row.mine .. ")"
    end
  end
  if #words == 0 then return nil end
  return "Your reserves that dropped tonight: " .. table.concat(words, ", ") .. "."
end

-- The section as data.
function MembersLoot.View()
  heard()
  local owner = watch.owner
  local fight = ns.Window.InBossFight()
  local view = { master = owner, fight = fight, rows = {}, welcome = nil }
  if not owner then
    view.state = "no-lm"
    return view
  end
  capture()
  local member = ns.Requests.OnCouncil()
  view.onCouncil = member
  if removed then
    local by, words = firstOf(owner), MembersLoot.COUNCIL
    view.removed = { lead = words.off, text = removed.voted
      and words.offVote:format(by, removed.at, (describe(removed.item)))
      or words.offAt:format(by, removed.at) }
  end
  local requests = requestsByCopy()
  local sessions = sessionsOf(owner)
  for _, session in ipairs(sessions) do
    for _, held in ipairs(session.copies) do
      view.rows[#view.rows + 1] = rowOf(session, held, requests, fight, member)
    end
  end
  if #view.rows > 0 then
    view.state = "list"
    view.welcome = watch.welcome and not watch.dismissed and watch.welcome or nil
    local entries, waiting = {}, 0
    for _, row in ipairs(view.rows) do
      if row.request and not row.request.answer then
        waiting = waiting + 1
        entries[#entries + 1] = row
      end
    end
    for _, row in ipairs(view.rows) do
      if row.won and row.time then
        local coming = { key = "coming;" .. row.key, item = row.item, done = true, won = true,
          time = row.time,
          pills = { { tone = "ok", word = "Won", dot = true } }, buttons = {},
          text = coloured(owner) .. " will trade it to you." }
        entries[#entries + 1] = coming
      end
    end
    view.card = { waiting = waiting, entries = entries,
      heading = waiting > 0 and MembersLoot.CARD.waiting:format(waiting) or MembersLoot.CARD.none,
      reserves = #entries == 0 and reservesLine(view.rows) or nil }
  elseif summary(owner) then
    view.state = "empty"
  elseif GetTime() - watch.since < MembersLoot.CATCH_WAIT then
    view.state = "catching"
  elseif ns.Presence.Version(owner) then
    view.state = "not-officer"
  else
    view.state = "no-addon"
  end
  return view
end

-- Whether Window shows this in Loot: a copy without raid reserves whose player isn't the loot master.
function MembersLoot.Active()
  return not ns.Roles.IsOfficerMode() and not ns.Popup.IsLootMaster()
end

-- OK on the welcome note.
function MembersLoot.Dismiss()
  watch.dismissed = true
  ns.Window.Refresh()
end

-- Drawing --------------------------------------------------------------------------------------------

local drawn -- { body, notes, card, list, empty, pieces (the row pool), cardPieces }

-- Vote (#325): the row of key (owner;sid;copy) is scrolled into view at the next lay, once it is
-- listed. Window.Open("loot") opens the section first.
function MembersLoot.Focus(key)
  if not drawn then return end
  drawn.focus = key
  ns.Window.Refresh()
end

-- Sets a note bar's words and fits its height; called once the fonts have loaded.
local function fitNote(note)
  if not Kit.Width(note.text) then return false end
  note.text:SetWidth(CONTENT - 2 * NOTE_SIDES - (note.button and note.button:GetWidth() + NOTE_SIDES or 0))
  local tall = math.ceil(note.text:GetStringHeight())
  if note.button then tall = math.max(tall, Kit.size.buttonSmall.height) end
  note:SetHeight(tall + 2 * NOTE_TOP)
end

local function noteWords(note, sentence, lead)
  note.text:SetText(lead and ("|cff" .. Kit.color.warn.hex:sub(2) .. lead .. "|r " .. sentence) or sentence)
end

local function pillOf(p, spec)
  local id = spec.tone .. ":" .. spec.word .. ":" .. tostring(spec.dot)
  p.pills[id] = p.pills[id] or Kit.Pill(p.frame, spec.tone, spec.word, spec.dot)
  return p.pills[id]
end

local function tagOf(p, words)
  p.tags[words] = p.tags[words] or Kit.Tag(p.frame, words)
  return p.tags[words]
end

local function buttonOf(p, spec)
  local look = spec.look or (spec.primary and "primary" or "secondary")
  local id = look .. ":" .. spec.words
  if not p.buttons[id] then
    p.buttons[id] = KitControls.Button(p.frame, look, spec.words, {
      small = true, ground = p.ground,
      onClick = function(self) ns.Requests.Press(self.requestKey, self.buttonId) end })
  end
  return p.buttons[id]
end

-- A row or card entry, made once and reused: width wide, on the ground colour behind it. A row has an
-- inset under it for the council table (withInset).
local function newPiece(parent, width, ground, lineColour, withInset)
  local p = { pills = {}, tags = {}, buttons = {}, width = width, ground = ground }
  p.frame = CreateFrame("Frame", nil, parent)
  p.frame:SetWidth(width)
  p.line = Kit.Line(p.frame, lineColour, width, 1)
  p.line:SetPoint("TOPLEFT", p.frame, "TOPLEFT", 0, 0)
  p.icon = p.frame:CreateTexture(nil, "ARTWORK")
  p.icon:SetSize(ICON, ICON)
  p.name = Kit.Text(p.frame, "strong")
  p.name:SetWordWrap(false)
  p.text = Kit.Text(p.frame, "body", "fg-2")
  p.text:SetWordWrap(false)
  p.time = Kit.Text(p.frame, "strong")
  p.toTrade = Kit.Text(p.frame, "help")
  Kit.SetText(p.toTrade, "to trade")
  if withInset then
    p.inset = CreateFrame("Frame", nil, p.frame)
    p.inset:SetWidth(width - INSET_LEFT - SIDES)
    p.inset.box = Kit.BorderedBox(p.inset, Kit.radius.control, "line", "ink-850")
    p.inset:Hide()
  end
  return p
end

local TIME_TONES = { stop = "stop", warn = "warn" }

local function fillPiece(p, model, first)
  p.model = model
  p.line:SetShown(not first)
  local name, rgb, icon = describe(model.item)
  p.icon:SetTexture(icon)
  Kit.SetText(p.name, name)
  if rgb then p.name:SetTextColor(rgb[1], rgb[2], rgb[3]) else p.name:SetTextColor(Kit.Color("fg")) end
  for _, each in pairs(p.pills) do each:Hide() end
  for _, each in pairs(p.tags) do each:Hide() end
  for _, each in pairs(p.buttons) do each:Hide() end
  p.marks = {}
  for _, spec in ipairs(model.pills) do
    p.marks[#p.marks + 1] = spec.tag and tagOf(p, spec.tag) or pillOf(p, spec)
  end
  if model.tag then
    -- The copy tag follows a reserve pill, before the status.
    local at = (model.mine and 1 or 0)
    table.insert(p.marks, at + 1, tagOf(p, model.tag))
  end
  for _, each in ipairs(p.marks) do each:Show() end
  p.text:SetText(model.text)
  p.text:SetTextColor(Kit.Color(model.done and "fg-3" or "fg-2"))
  p.time:SetShown(model.time ~= nil)
  p.toTrade:SetShown(model.time ~= nil)
  if model.time then
    Kit.SetText(p.time, model.time.value)
    p.time:SetTextColor(Kit.Color(TIME_TONES[model.time.tone] or "fg-2"))
  end
  p.live = {}
  for _, spec in ipairs(model.buttons) do
    local b = buttonOf(p, spec)
    b.requestKey, b.buttonId = model.request and model.request.key, spec.id
    b:Show()
    p.live[#p.live + 1] = b
  end
  if p.inset then
    if model.council then
      p.table = p.table or ns.CouncilTable.New(p.inset)
      ns.CouncilTable.Fill(p.table, model.council)
    elseif p.table then
      ns.CouncilTable.Hide(p.table)
    end
    p.inset:SetShown(model.council ~= nil)
  end
  p.frame:Show()
end

-- Lays a piece out at (x, y) in its parent, height high; returns false until the fonts have loaded.
local function layPiece(p, x, y, height)
  local f = p.frame
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", f:GetParent(), "TOPLEFT", x, -y)
  f:SetHeight(height)
  local middle = -height / 2
  local right = p.width - SIDES
  if p.time:IsShown() then
    if not Kit.Width(p.time) then return false end
    p.time:ClearAllPoints()
    p.time:SetPoint("TOPRIGHT", f, "TOPLEFT", right, middle + 9)
    p.toTrade:ClearAllPoints()
    p.toTrade:SetPoint("TOPRIGHT", f, "TOPLEFT", right, middle - 8)
    right = right - TIME
  end
  for k = #p.live, 1, -1 do
    local b = p.live[k]
    if b:GetWidth() <= 0 then return false end
    b:ClearAllPoints()
    b:SetPoint("RIGHT", f, "TOPLEFT", right, middle)
    right = right - b:GetWidth() - GAP
  end
  local room = right - SIDES - (#p.live > 0 and 6 or 0)
  local marks = 0
  for _, mark in ipairs(p.marks) do
    if mark:GetWidth() <= 0 then return false end
    marks = marks + PILL_GAP + mark:GetWidth()
  end
  local line1 = -(TOP + 10)
  p.icon:ClearAllPoints()
  p.icon:SetPoint("LEFT", f, "TOPLEFT", SIDES, line1)
  local nameRoom = math.max(room - ICON - GAP - marks, 1)
  p.name:SetWidth(0)
  local w = Kit.Width(p.name)
  if not w then return false end
  p.name:SetWidth(math.max(math.min(w, nameRoom), 1))
  p.name:ClearAllPoints()
  p.name:SetPoint("LEFT", f, "TOPLEFT", SIDES + ICON + GAP, line1)
  local x2 = SIDES + ICON + GAP + p.name:GetWidth()
  for _, mark in ipairs(p.marks) do
    x2 = x2 + PILL_GAP
    mark:ClearAllPoints()
    mark:SetPoint("LEFT", f, "TOPLEFT", x2, line1)
    x2 = x2 + mark:GetWidth()
  end
  p.text:SetWidth(math.max(room, 1))
  p.text:ClearAllPoints()
  p.text:SetPoint("TOPLEFT", f, "TOPLEFT", SIDES, -(TOP + 20 + 3))
  -- The council table under the row, in its inset.
  if p.inset and p.inset:IsShown() then
    local h = ns.CouncilTable.Lay(p.table, p.inset:GetWidth(), INSET_SIDES)
    if not h then return false end
    p.inset:SetHeight(h)
    p.inset:ClearAllPoints()
    p.inset:SetPoint("TOPLEFT", f, "TOPLEFT", INSET_LEFT, -(height - 1))
    height = height - 1 + h + SIDES
    f:SetHeight(height)
  end
  return height
end

-- Builds the section's part of Loot: its notes, the For you card, the list and its empty state.
-- Window calls it once, after Loot's own build.
function MembersLoot.Build(section)
  local body = CreateFrame("Frame", nil, section.frame)
  body:SetSize(CONTENT, 0)
  section.memberBody = body
  local d = { body = body, section = section, pieces = {}, cardPieces = {}, notes = {} }
  drawn = d
  MembersLoot.drawn = d
  d.fight = Kit.NoteBar(body, "warn", CONTENT, MembersLoot.FIGHT[2], MembersLoot.FIGHT[1])
  d.removed = Kit.NoteBar(body, "warn", CONTENT, "", "")
  d.council = Kit.NoteBar(body, "info", CONTENT, MembersLoot.COUNCIL.on)
  d.master = Kit.NoteBar(body, "warn", CONTENT, "", "")
  d.welcome = Kit.NoteBar(body, "info", CONTENT, "", nil,
    { MembersLoot.OK, function() MembersLoot.Dismiss() end })
  d.notes = { d.fight, d.removed, d.council, d.master, d.welcome }
  -- The For you card and the rows scroll together in one list (design C's content scrolls whole).
  d.list = Kit.ScrollList(body, CONTENT, 100)
  d.width = d.list.content:GetWidth()
  d.card = CreateFrame("Frame", nil, d.list.content)
  d.card:SetWidth(d.width - 2 * LIST_PAD)
  d.card.box = Kit.BorderedBox(d.card, Kit.radius.card, "line-strong", "ink-850")
  d.card.eyebrow = Kit.Text(d.card, "eyebrow")
  Kit.SetText(d.card.eyebrow, MembersLoot.CARD.eyebrow)
  d.card.heading = Kit.Text(d.card, "help")
  d.card.reserves = Kit.Text(d.card, "help")
  d.card.reserves:SetWidth(d.card:GetWidth() - 2 * (CARD_SIDES + 1))
  d.empty = Kit.EmptyState(body, CONTENT, EMPTY_HEIGHT, "", "")
  body:Hide()
end

-- Fills the section for the moment; lays it out once the fonts have loaded.
function MembersLoot.Refresh(section)
  local d = drawn
  if not d then return end
  local view = MembersLoot.View()
  d.view = view
  local owner = view.master
  d.fight:SetShown(view.fight)
  d.removed:SetShown(view.removed ~= nil)
  if view.removed then noteWords(d.removed, view.removed.text, view.removed.lead) end
  d.council:SetShown(view.onCouncil == true)
  local note = view.state == "no-addon" and MembersLoot.NO_ADDON or view.state == "not-officer"
    and MembersLoot.NOT_OFFICER or nil
  d.master:SetShown(note ~= nil)
  if note then noteWords(d.master, note[2], note[1]:format(plain(owner))) end
  d.welcome:SetShown(view.welcome ~= nil)
  if view.welcome then
    local bosses = view.welcome == 1 and "boss" or (view.welcome .. " bosses")
    noteWords(d.welcome, MembersLoot.WELCOME:format(bosses))
  end
  local list = view.state == "list"
  d.card:SetShown(list)
  d.list:SetShown(list)
  d.empty:SetShown(not list)
  for _, piece in ipairs(d.pieces) do piece.frame:Hide() end
  for _, piece in ipairs(d.cardPieces) do piece.frame:Hide() end
  d.card.reserves:SetShown(false)
  if list then
    local card = view.card
    Kit.SetText(d.card.heading, card.heading)
    for i, model in ipairs(card.entries) do
      d.cardPieces[i] = d.cardPieces[i]
        or newPiece(d.card, d.card:GetWidth() - 2 * (CARD_SIDES + 1), "ink-850", "line")
      fillPiece(d.cardPieces[i], model, i == 1)
    end
    d.card.reserves:SetShown(card.reserves ~= nil)
    if card.reserves then Kit.SetText(d.card.reserves, card.reserves) end
    for i, model in ipairs(view.rows) do
      d.pieces[i] = d.pieces[i]
        or newPiece(d.list.content, d.width, "ink-900", "line-faint", true)
      fillPiece(d.pieces[i], model, i == 1)
    end
  else
    local words = MembersLoot.EMPTY[view.state]
    Kit.SetText(d.empty.title, words[1])
    Kit.SetText(d.empty.sentence, words[2])
  end
  -- A time left counts down: look again in a minute.
  local counting = false
  for _, model in ipairs(view.rows) do counting = counting or model.time ~= nil end
  if counting and not d.looking then
    d.looking = true
    C_Timer.After(60, function()
      d.looking = false
      ns.Window.Refresh()
    end)
  end
  local request = {}
  d.request = request
  Kit.AfterFonts(function()
    if d.request ~= request then return end
    return MembersLoot.Lay(section)
  end)
end

-- Places the notes, the card, then the list or the empty state, under Window's heading and notes.
function MembersLoot.Lay(section)
  local d = drawn
  local view = d.view
  local top = section.head:GetHeight() + Kit.space.section
  for _, note in ipairs({ section.fight, section.practice }) do
    if note:IsShown() then top = top + note:GetHeight() + NOTE_GAP end
  end
  local y = 0
  for _, note in ipairs(d.notes) do
    if note:IsShown() then
      if fitNote(note) == false then return false end
      note:ClearAllPoints()
      note:SetPoint("TOPLEFT", d.body, "TOPLEFT", 0, -y)
      y = y + note:GetHeight() + NOTE_GAP
    end
  end
  if view.state == "list" then
    local card = view.card
    local inner = CARD_TOP
    d.card.eyebrow:ClearAllPoints()
    d.card.eyebrow:SetPoint("LEFT", d.card, "TOPLEFT", 1 + CARD_SIDES, -(CARD_TOP + 8))
    local eyebrow = Kit.Width(d.card.eyebrow)
    if not eyebrow then return false end
    d.card.heading:ClearAllPoints()
    d.card.heading:SetPoint("LEFT", d.card, "TOPLEFT", 1 + CARD_SIDES + eyebrow + 10, -(CARD_TOP + 8))
    inner = inner + CARD_HEAD
    for i = 1, #card.entries do
      local piece = d.cardPieces[i]
      if layPiece(piece, 1 + CARD_SIDES, inner, FY) == false then return false end
      inner = inner + FY
    end
    if card.reserves then
      if not Kit.Width(d.card.reserves) then return false end
      d.card.reserves:ClearAllPoints()
      d.card.reserves:SetPoint("TOPLEFT", d.card, "TOPLEFT", 1 + CARD_SIDES, -inner)
      inner = inner + math.ceil(d.card.reserves:GetStringHeight()) + 4
    end
    d.card:SetHeight(inner + CARD_TOP)
    d.card:ClearAllPoints()
    d.card:SetPoint("TOPLEFT", d.list.content, "TOPLEFT", LIST_PAD, -LIST_PAD)
    local content = d.card:GetHeight() + 2 * LIST_PAD
    local focus
    for i = 1, #view.rows do
      if d.focus and view.rows[i].key == d.focus then focus = content end
      local h = layPiece(d.pieces[i], 0, content, ROW)
      if not h then return false end
      content = content + h
    end
    d.list.content:SetHeight(content)
    local room = section.frame:GetHeight() - top - y
    d.list:SetHeight(math.max(math.min(content + 2, room), ROW + 2))
    d.list.scroll:SetHeight(d.list:GetHeight() - 2)
    d.list.track:SetHeight(d.list:GetHeight() - 2 * Kit.size.scrollBar.inset)
    Kit.ScrollTo(d.list, focus and math.max(focus - LIST_PAD, 0) or d.list.scroll:GetVerticalScroll())
    if focus then d.focus = nil end
    d.list:ClearAllPoints()
    d.list:SetPoint("TOPLEFT", d.body, "TOPLEFT", 0, -y)
    y = y + d.list:GetHeight()
  else
    d.empty:ClearAllPoints()
    d.empty:SetPoint("TOPLEFT", d.body, "TOPLEFT", 0, -y)
    y = y + d.empty:GetHeight()
  end
  d.body:SetHeight(y)
end

-- The window redraws when a session message, a roll or a Pass changes what waits, or presence does.
ns.On("ADDON_LOADED", function(name)
  if name ~= ns.name then return end
  ns.Requests.OnChange(function()
    heard()
    ns.Window.Refresh()
  end)
  ns.Presence.OnChange(function() ns.Window.Refresh() end)
  -- An E ends a catch-up (Session keeps it and changes nothing else the window hears).
  local summarised = ns.Session.onSummary
  ns.Session.onSummary = function(...)
    summarised(...)
    heard()
    ns.Window.Refresh()
  end
end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED" }) do
  ns.On(event, function() follow() end)
end
ns.On("GET_ITEM_INFO_RECEIVED", function() ns.Window.Refresh() end)
-- Every change the loot session hears: the council's tables are kept as they stand, before an award
-- drops their votes, and a newer council is compared with the last (#326).
ns.Session.OnChange(function() capture() end)
