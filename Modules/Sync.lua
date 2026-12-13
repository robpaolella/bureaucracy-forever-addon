-- Sync: reserves in and awards out, by pasted text, the helper's inbox and officers' add-ons.
local _, ns = ...

local Sync = {}
ns.Sync = Sync

-- The site's pasted reserves text (spec 3.2): every line pasted so far, as a string or a list.
-- Returns the validated snapshot and the update notice (nil when none), or nil and an error
-- for the officer. Stores nothing: the caller loads it (Raids.Load).
function Sync.ReadPasted(pasted)
  local Snapshot = ns.Snapshot
  local text, err = Snapshot.Assemble(pasted)
  if not text then return nil, err end
  local tree
  tree, err = Snapshot.Parse(text)
  if tree == nil then return nil, err end
  local snapshot
  snapshot, err = Snapshot.Validate(tree, ns.version)
  if not snapshot then return nil, err end
  return snapshot, Snapshot.UpdateNotice(snapshot.addon, ns.version)
end

-- Whether the operation is, or names, a practice award: these are never copied out (spec 12).
local function isPractice(op)
  if op.practice then return true end
  local award = op.key and ns.Records.Get(op.key)
  return award ~= nil and award.practice == true
end

-- The copy-out text for a raid, loaded or with its details kept (Raids.Keep) (spec 12): the
-- header, one operation text per line in the order they happened, and E;<count>. Returns the
-- text and the number of operation lines, or nil and why. Practice records are left out and not
-- counted.
function Sync.CopyOut(raidId)
  if raidId == nil then
    return nil, "Awards made with no raid can't be copied until they are attached to a raid."
  end
  local snapshot = ns.Raids.Info(raidId)
  if not snapshot then
    return nil, "That raid isn't loaded, so its code and environment are unknown."
  end
  local lines = { string.format("BFOUT1;%s;%s;%s", ns.OpText.Escape(raidId),
    ns.OpText.Escape(snapshot.code), ns.OpText.Escape(snapshot.env)) }
  for _, op in ipairs(ns.Records.Ops(raidId)) do
    if not isPractice(op) then lines[#lines + 1] = ns.OpText.Encode(ns.Records.Export(op)) end
  end
  local count = #lines - 1
  if count == 0 then return nil, "Nothing to copy: this raid has no awards to send." end
  lines[#lines + 1] = "E;" .. count
  return table.concat(lines, "\n"), count
end

-- Officers' sync messages (spec 10.2, 10.3). The game sends the prefix apart from the body, and
-- counts both, with a separator, against its 255 bytes.
Sync.VERSION = 1
Sync.PREFIX = "BFLOOT" .. Sync.VERSION
local PIECE = 160
local MSGID_CHARS = "abcdefghijklmnopqrstuvwxyz0123456789"

-- A new msgid: six lower-case letters or digits.
function Sync.NewMsgId()
  local chars = {}
  for i = 1, 6 do
    local n = math.random(#MSGID_CHARS)
    chars[i] = MSGID_CHARS:sub(n, n)
  end
  return table.concat(chars)
end

-- Where the next piece of text, from byte first, ends: at most 160 bytes, never inside a UTF-8
-- character or a %XX escape.
local function pieceEnd(text, first)
  local last = math.min(first + PIECE - 1, #text)
  while last < #text and text:byte(last + 1) >= 0x80 and text:byte(last + 1) <= 0xBF do
    last = last - 1
  end
  if last < #text then
    if text:sub(last, last) == "%" then last = last - 1
    elseif text:sub(last - 1, last - 1) == "%" then last = last - 2 end
  end
  return last
end

local function cut(text)
  local pieces, first = {}, 1
  while first <= #text do
    local last = pieceEnd(text, first)
    pieces[#pieces + 1] = text:sub(first, last)
    first = last + 1
  end
  return pieces
end
-- The loot session cuts its K chunks by the same rule (spec 10.8).
Sync.Cut = cut

-- An operation's O message bodies, in order (spec 10.2): "O;msgid;n/N;raid;author;piece".
-- raid is the raid code, author the officer who made it ("First Last"); msgid is new by default.
function Sync.EncodeOp(op, raid, author, msgid)
  local pieces = cut(ns.OpText.Encode(ns.Records.Export(op)))
  msgid = msgid or Sync.NewMsgId()
  local Escape = ns.OpText.Escape
  local bodies = {}
  for n, piece in ipairs(pieces) do
    bodies[n] = string.format("O;%s;%d/%d;%s;%s;%s", msgid, n, #pieces, Escape(raid), Escape(author),
      piece)
  end
  return bodies
end

-- One O message body's fields: { msgid, n, total, raid, author, piece }, raid and author
-- unescaped, piece as sent (its operation text is decoded once whole). Nil and "malformed" for
-- another type, missing fields, a bad msgid, n/N out of range (n from 1 to N; N of at most three
-- digits, far above the longest operation's chunks), or a bad escape.
function Sync.ParseChunk(body)
  local msgid, n, total, raid, author, piece =
    body:match("^O;([^;]*);(%d%d?%d?)/(%d%d?%d?);([^;]*);([^;]*);(.+)$")
  if not msgid or not msgid:find("^[a-z0-9][a-z0-9][a-z0-9][a-z0-9][a-z0-9][a-z0-9]$") then
    return nil, "malformed"
  end
  n, total = tonumber(n), tonumber(total)
  raid, author = ns.OpText.Unescape(raid), ns.OpText.Unescape(author)
  if n < 1 or n > total or not raid or raid == "" or not author or author == "" then
    return nil, "malformed"
  end
  return { msgid = msgid, n = n, total = total, raid = raid, author = author, piece = piece }
end

-- A catch-up request's C message bodies, in order (spec 10.2): "C;reqid;raid;n/N;piece", the ids
-- held, comma-separated, cut like an O. Holding none is one chunk with an empty piece.
function Sync.EncodeRequest(ids, raid, reqid)
  local pieces = cut(table.concat(ids, ","))
  if #pieces == 0 then pieces[1] = "" end
  local bodies = {}
  for n, piece in ipairs(pieces) do
    bodies[n] = string.format("C;%s;%s;%d/%d;%s", reqid, ns.OpText.Escape(raid), n, #pieces, piece)
  end
  return bodies
end

-- One C message body's fields, as ParseChunk's ({ msgid = the reqid, n, total, raid, piece }), or
-- nil and "malformed". The piece holds only id characters and commas.
function Sync.ParseRequest(body)
  local reqid, raid, n, total, piece =
    body:match("^C;([a-z0-9]+);([^;]*);(%d%d?%d?)/(%d%d?%d?);([%w_,%-]*)$")
  if not reqid or #reqid ~= 6 then return nil, "malformed" end
  n, total, raid = tonumber(n), tonumber(total), ns.OpText.Unescape(raid)
  if n < 1 or n > total or not raid or raid == "" then return nil, "malformed" end
  return { msgid = reqid, n = n, total = total, raid = raid, piece = piece }
end

-- The ids of a whole C's text, or nil when one isn't a valid id.
function Sync.ParseIds(text)
  local ids = {}
  if text == "" then return ids end
  for id in (text .. ","):gmatch("([^,]*),") do
    if not ns.Records.ValidId(id) then return nil end
    ids[#ids + 1] = id
  end
  return ids
end

-- The Sync tab's status and raid list, and the minimap tooltip, as data to draw (#218). Texts
-- hold the game's colour and texture codes as they are shown; nothing here draws.
-- Sync.Status(pasted): kind ("good" or "warn") and text. pasted is { raid, at }, the selection
--   this officer's last paste made, or nil.
-- Sync.RaidList(): { rows, off }. rows, soonest start first, each { choice (the raid id),
--   selected, removable (a pasted copy is held), cells = { name, when, instance, counts, awards,
--   pasted }, tip (lines) }; off, the Not a guild run row: { choice = "off", selected, text, tip }.
--   With no raid loaded, rows is empty and off is nil.
-- Sync.HelperLine(), Sync.WhereLine(): the helper's line and where the player is, as text.
-- Sync.RaidLine(): the tooltip's raid line. Sync.TooltipLines(): { { text, kind }, ... }, kind
--   "title", "text", "warning" or "hint".
-- Pieces the other drawing code shares: Sync.Plain(text) (shows "|" as typed), Sync.Clock(at),
--   Sync.Plural(count, one, many), Sync.RaidName(raid), Sync.GoneName(gone), Sync.When(raid),
--   Sync.ReserveCounts(snapshot) (players, reserves) and Sync.LootMaster() (a name, or nil when
--   master loot is off).
-- The Sync tab's actions, as data to draw and to ask (#219). A question is { title, text, yes, no,
--   apply }: what the dialog shows and its two buttons; apply() does what Yes confirms.
-- Sync.Agree(count, one, many): one for a count of 1, else many.
-- Sync.PasteResult(raidId, notice): the paste result { kind ("good" or "bad"), text, link (the
--   text needs a newer add-on) }; raidId nil is a refused text, with notice its error.
-- Sync.Load(text): pastes the reserves text (Selection.Paste). Returns { result (PasteResult),
--   raid (the loaded raid id, nil when refused), before (the selection's time before), question
--   (when the raid has to be confirmed first, else nil) }. Sync.PasteNote(raidId, before): the
--   selection { raid, at } when the paste made it, else nil.
-- Sync.Choose(choice): chooses a raid id, or "off" for Not a guild run. Returns a question when
--   leaving the selected raid's awards needs confirming (nothing changed yet), else nil.
-- Sync.Remove(raidId): removes a pasted raid. Returns a question when it has awards, else nil.
-- Sync.AwardsOut(pick): { offered = { { raid, id, name, text, awards, undos }, ... } (loaded
--   raids first, then those with details kept), picked (the entry for pick, else the selected
--   raid's, else nil), countText }.
-- Sync.NoRaid(choice): the awards made with no raid { awards, raids (loaded), picked (the raid
--   choice names while loaded, else the selected one, else nil), attach (enabled), attachWhy (the
--   reason when not), discard (enabled) }. Sync.Attach(choice) moves them to that raid and sends
--   them on; returns whether it did. Sync.DiscardQuestion(): the question, nil with none; its
--   count is held in the question, and apply() throws them away only if none was added since,
--   returning false then so the question is asked again.
local WHITE, GREY, AMBER = "|cffffffff%s|r", "|cff808080%s|r", "|cffffa020%s|r"
local OFF_TEXT = "Not a guild run " .. GREY:format("· the add-on stays off until you leave the group")

function Sync.Agree(count, one, many) return count == 1 and one or many end
local agree = Sync.Agree

function Sync.Plain(text) return (text:gsub("|", "||")) end
function Sync.Clock(at) return date("%H:%M", at) end
function Sync.Plural(count, one, many)
  return count .. " " .. (count == 1 and one or many)
end
local plain, clock, plural = Sync.Plain, Sync.Clock, Sync.Plural

function Sync.RaidName(raid) return plain(ns.Raids.Label(raid.name, raid.startsAt)) end
local raidName = Sync.RaidName

-- The raid that left the list, by name and day, or by its code for a choice saved without them.
function Sync.GoneName(gone)
  return gone.name and raidName(gone) or "The selected raid (" .. plain(gone.code or gone.raid) .. ")"
end

function Sync.When(raid)
  local now, ends = time(), raid.startsAt + raid.durationMin * 60
  if now < raid.startsAt then return "Starts " .. clock(raid.startsAt) end
  if now < ends then return "Under way since " .. clock(raid.startsAt) end
  return "Ended " .. clock(ends)
end

function Sync.ReserveCounts(snapshot)
  local users, players, total = {}, 0, 0
  for _, holders in pairs(snapshot.reserves) do
    for _, h in ipairs(holders) do
      if not users[h.user] then players = players + 1 end
      users[h.user] = true
      total = total + 1
    end
  end
  return players, total
end

function Sync.LootMaster()
  if not (C_PartyInfo and C_PartyInfo.GetLootMethod) then return nil end
  local method, partyIndex, raidIndex = C_PartyInfo.GetLootMethod()
  if method ~= "master" and not (Enum and Enum.LootMethod and method == Enum.LootMethod.Masterlooter) then
    return nil
  end
  if partyIndex == 0 then return ns.PlayerName() end
  if IsInRaid() then return raidIndex and raidIndex > 0 and (GetRaidRosterInfo(raidIndex)) or nil end
  return partyIndex and ns.UnitName("party" .. partyIndex)
end

-- Who chose: "you", or the officer's name, marked when they are the loot master.
local function chooser(name)
  if name == ns.PlayerName() then return "you" end
  if not name then return "an officer" end
  local master, bare = Sync.LootMaster(), ns.Rules.Bare
  local tag = master and bare(master) == bare(name) and " (loot master)" or ""
  return plain(name) .. tag
end

function Sync.Status(pasted)
  local raids, status = ns.Raids.Status()
  local snapshot = ns.Raids.Get(status.activeRaid)
  if snapshot then
    local players, total = Sync.ReserveCounts(snapshot)
    local awards = #ns.Raids.Awards(status.activeRaid)
    local how
    if pasted and pasted.raid == status.activeRaid and pasted.at == status.at then
      how = "Chosen when you pasted its reserves at " .. clock(status.at) .. "."
    else
      how = "Chosen by " .. chooser(status.chosenBy) .. " at " .. clock(status.at)
        .. ". Awards from this group go to this raid."
    end
    return "good", WHITE:format(raidName(snapshot)) .. " · " .. plural(players, "player", "players") .. " · "
      .. plural(total, "reserve", "reserves") .. " · " .. plural(awards, "award", "awards")
      .. "\n" .. how
  end
  if status.activeBy == "off" then
    local by = chooser(status.chosenBy)
    return "warn", "Not a guild run. The add-on is off for this group: no loot pop-up, no chat lines, "
      .. "nothing recorded. It turns back on when you leave the group.\n"
      .. (by == "you" and "You chose" or by .. " chose") .. " this at " .. clock(status.at) .. "."
  end
  if status.waiting then
    return "warn", "The chosen raid (" .. plain(status.code) .. ") isn't loaded here yet. Awards are held as "
      .. "\"no raid\" until it loads.\nChosen by " .. chooser(status.chosenBy) .. " at " .. clock(status.at)
      .. ". It applies here once the raid loads: from the helper at login or /reload, or by pasting its "
      .. "reserves below."
  end
  local gone = ns.Selection.Gone()
  if gone then
    return "warn", "No raid chosen. " .. Sync.GoneName(gone) .. " has left the helper's list. Awards are "
      .. "held as \"no raid\" until a raid is chosen."
  end
  if #raids == 0 then
    return "warn", "No raids loaded. The pop-up still works, but every item is an open roll."
  end
  return "warn", "No raid chosen yet. Awards are held as \"no raid\" until you choose one."
end

-- The name for a table cell: the name, and the day in grey when the name doesn't hold it.
local function nameCell(raid)
  local label = ns.Raids.Label(raid.name, raid.startsAt)
  return plain(raid.name) .. (label ~= raid.name and " " .. GREY:format(label:sub(#raid.name + 2)) or "")
end

local function raidRow(raid, selected)
  local players, total = Sync.ReserveCounts(ns.Raids.Get(raid.id))
  local awards = #ns.Raids.Awards(raid.id)
  local pastedAt = raid.origin == "pasted" and "Pasted " .. clock(raid.loadedAt) or "Pasted"
  return {
    choice = raid.id, selected = selected, removable = raid.pasted == true,
    cells = {
      name = nameCell(raid),
      when = Sync.When(raid),
      instance = raid.instance and tostring(raid.instance) or AMBER:format("None"),
      counts = players .. " · " .. total,
      awards = awards > 0 and tostring(awards) or GREY:format("-"),
      pasted = raid.pasted and GREY:format(pastedAt) or "",
    },
    tip = { raidName(raid), Sync.When(raid) },
  }
end

function Sync.RaidList()
  local raids, status = ns.Raids.Status()
  local list = { rows = {} }
  for i, raid in ipairs(raids) do list.rows[i] = raidRow(raid, raid.id == status.activeRaid) end
  if #raids > 0 then
    list.off = { choice = "off", selected = status.activeBy == "off", text = OFF_TEXT,
      tip = { "Not a guild run: the add-on stays off until you leave the group" } }
  end
  return list
end

function Sync.HelperLine()
  local inbox = ns.Inbox.Status()
  if inbox.present then
    return "|TInterface\\COMMON\\Indicator-Green:12|t Desktop helper in use: raid events read at "
      .. clock(inbox.readAt) .. " (they update at login or /reload), and awards go to the site live."
  end
  return "|TInterface\\COMMON\\Indicator-Gray:12|t Desktop helper not running: paste reserves in and copy "
    .. "awards out below."
end

function Sync.WhereLine()
  local name, kind, _, _, _, _, _, id = GetInstanceInfo()
  if kind == nil or kind == "none" then return "You're not in an instance." end
  return "You're in " .. plain(name) .. " (instance " .. tostring(id) .. ")."
end

function Sync.RaidLine()
  local raids, status = ns.Raids.Status()
  local snapshot = ns.Raids.Get(status.activeRaid)
  if snapshot then return raidName(snapshot) end
  if status.activeBy == "off" then return "Not a guild run." end
  if #raids == 0 then return "No raids loaded." end
  return "No raid chosen yet."
end

function Sync.TooltipLines()
  local lines = {
    { "Bureaucracy Forever", "title" },
    { Sync.RaidLine(), "text" },
  }
  local count = #ns.Tracking.Pending()
  if count > 0 then
    local noun = count == 1 and " hand-out" or " hand-outs"
    lines[#lines + 1] = { count .. noun .. " not confirmed", "warning" }
  end
  lines[#lines + 1] = { "Click: open the window", "hint" }
  lines[#lines + 1] = { "Drag: move the button", "hint" }
  return lines
end

-- The paste result for one outcome: a refused text keeps the box; a newer add-on's text links.
function Sync.PasteResult(raidId, notice)
  if not raidId then
    local newer = notice:find("newer version of the add-on", 1, true) ~= nil
    if newer then
      notice = "This text needs a newer version of the add-on (you have " .. ns.version .. ")."
    end
    return { kind = "bad", link = newer, text = notice .. " Nothing was loaded; your raids are unchanged." }
  end
  local snapshot = ns.Raids.Get(raidId)
  return { kind = "good", text = "Loaded " .. raidName(snapshot) .. ". Copied from the site "
    .. clock(snapshot.generated) .. ", loaded " .. clock(time()) .. "."
    .. (notice and " " .. notice or "") }
end

-- Asks before moving the selection from current, which has awards, to raidId.
local function switchQuestion(raidId, current)
  local keep, n = plain(ns.Raids.Get(current).name), #ns.Raids.Awards(current)
  return {
    title = "Switch the raid to " .. WHITE:format(raidName(ns.Raids.Get(raidId))) .. "?",
    text = string.format("You have %s for %s. %s with that raid and %s still sent to the site. Every "
      .. "officer in the group switches too.", plural(n, "award", "awards"), keep,
      agree(n, "It stays", "They stay"), agree(n, "is", "are")),
    yes = "Switch", no = "Keep " .. keep,
    apply = function() ns.Selection.ChooseRaid(raidId, true) end,
  }
end

function Sync.Load(text)
  local held = ns.Selection.Status()
  local before, current = held.at, held.activeRaid
  local raidId, notice, waiting = ns.Selection.Paste(text)
  local loaded = { result = Sync.PasteResult(raidId, notice), raid = raidId, before = before }
  if raidId and waiting then loaded.question = switchQuestion(raidId, current) end
  return loaded
end

function Sync.PasteNote(raidId, before)
  local status = ns.Selection.Status()
  if status.activeRaid == raidId and status.at ~= before then
    return { raid = raidId, at = status.at }
  end
end

function Sync.Choose(choice)
  if choice == "off" then
    ns.Selection.ChooseOff()
    return nil
  end
  local current = ns.Selection.Status().activeRaid
  local _, why = ns.Selection.ChooseRaid(choice)
  if why == "needs confirmation" then return switchQuestion(choice, current) end
end

function Sync.Remove(raidId)
  local snapshot, n = ns.Raids.Get(raidId), #ns.Raids.Awards(raidId)
  local _, why = ns.Raids.Remove(raidId)
  if why == "needs confirmation" then
    return {
      title = "Remove " .. WHITE:format(raidName(snapshot)) .. "?",
      text = string.format("Its %s %s saved.", plural(n, "award", "awards"), agree(n, "stays", "stay")),
      yes = "Remove", no = "Cancel",
      apply = function() ns.Raids.Remove(raidId, true) end,
    }
  end
end

-- The count line's numbers from a copy-out text: an award is an A or R line, an undo a V or R
-- line (a replace is both); confirmations are not counted.
local function copyCounts(text)
  local awards, undos = 0, 0
  for kind in text:gmatch("\n(%u);") do
    if kind == "A" or kind == "R" then awards = awards + 1 end
    if kind == "V" or kind == "R" then undos = undos + 1 end
  end
  return awards, undos
end

-- The raids whose awards give copy-out text. Raids no longer loaded, with their details kept,
-- follow the loaded ones (#187).
function Sync.AwardsOut(pick)
  local raids, status = ns.Raids.Status()
  local all = {}
  for _, raid in ipairs(raids) do all[#all + 1] = raid end
  for _, raid in ipairs(ns.Raids.Unloaded()) do all[#all + 1] = raid end
  local offered, picked, selected = {}, nil, nil
  for _, raid in ipairs(all) do
    local text = Sync.CopyOut(raid.id)
    if text then
      local awards, undos = copyCounts(text)
      local entry = { raid = raid, id = raid.id, name = raidName(raid), text = text, awards = awards,
        undos = undos }
      offered[#offered + 1] = entry
      if raid.id == pick then picked = entry end
      if raid.id == status.activeRaid then selected = entry end
    end
  end
  picked = picked or selected
  local countText
  if picked then
    countText = plural(picked.awards, "award", "awards") .. ", " .. plural(picked.undos, "undo", "undos")
      .. ". Practice awards are never included."
  else
    countText = #offered > 0 and "Choose a raid to copy." or "Nothing to copy yet."
  end
  return { offered = offered, picked = picked, countText = countText }
end

function Sync.NoRaid(choice)
  local raids, status = ns.Raids.Status()
  local picked
  for _, raid in ipairs(raids) do
    if raid.id == choice then picked = raid end
  end
  if not picked then
    for _, raid in ipairs(raids) do
      if raid.id == status.activeRaid then picked = raid end
    end
  end
  local held = ns.Raids.RealNoRaidAwards()
  local attach, why = true, nil
  -- Not a guild run records nothing new, so Attach waits; Discard only removes what was never sent.
  if not picked then
    attach, why = false, "Choose a raid to attach them to."
  elseif ns.Selection.IsQuiet() then
    attach, why = false, "Not a guild run records nothing new."
  end
  return { awards = held, raids = raids, picked = picked, attach = attach, attachWhy = why,
    discard = #held > 0 }
end

function Sync.Attach(choice)
  local state = Sync.NoRaid(choice)
  if not (state.attach and state.picked) then return false end
  local _, moved = ns.Records.Attach(state.picked.id)
  for _, op in ipairs(moved or {}) do ns.Hub.SendOwn(op, "recorded") end
  return true
end

function Sync.DiscardQuestion()
  local n = #ns.Raids.RealNoRaidAwards()
  if n == 0 then return nil end
  return {
    title = "Discard " .. WHITE:format(plural(n, "award", "awards")) .. " that "
      .. agree(n, "isn't", "aren't") .. " linked to a raid?",
    text = "They were never sent to the site. This can't be undone.", yes = "Discard", no = "Cancel",
    apply = function()
      -- An award made while the question was open was not asked about: ask again.
      if #ns.Raids.RealNoRaidAwards() ~= n then return false end
      ns.Records.Discard()
      return true
    end,
  }
end
