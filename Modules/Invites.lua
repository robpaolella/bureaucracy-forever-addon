-- Invites: the invite engine behind the Group section (#200; design D, design/215-group). It has no
-- UI of its own: the section tells it the raid shown (Invites.SetRaid), asks who may invite and why
-- not, sends invites for the roster (InviteRoster) or one name (InviteOne), and reads each name's
-- state, the latest batch and the notes. Nothing else goes out: no chat lines, no hidden messages,
-- no records. Only the Skip people who declined option is saved (db.inviteSkipDeclined); every
-- invite's state is this session's, so /reload forgets them.
--
-- The game's invite facts (BF Probe v7 part two, #211; AGENTS.md, Watch out for):
-- - C_PartyInfo.InviteUnit("First Last") works from a click, a timer and an event. Inviting while
--   not in a group forms the group at once and resets loot to Group Loot (Batch().formsGroup).
-- - C_PartyInfo.ConvertToRaid() works from a click and a timer (from an event: untested), so it is
--   called from a timer; IsInRaid() turns true 0.3 to 0.4 s later, with GROUP_ROSTER_UPDATE.
-- - A party holds 5: the game offered to convert at a sixth. A raid holds 40 (unverified).
-- - The replies are matched by the literal English texts the probe saw (the game's global strings
--   weren't recorded), each naming the player as "First Last".
local _, ns = ...

local Invites = {}
ns.Invites = Invites

Invites.PARTY_SIZE = 5
Invites.RAID_SIZE = 40      -- unverified for WoW Forever
Invites.PACE = 1            -- seconds between invites: two quick ones weren't throttled, more untried
Invites.EXPIRY = 70         -- seconds until a waiting invite is "no answer" (one measured at about 61)
Invites.CONVERT_DELAY = 0   -- the conversion runs from a timer, never from the roster event itself
Invites.CONVERT_WAIT = 3    -- seconds the game has to make the party a raid before it counts as refused

-- Each state's word, as design D draws it: nine words; "already invited" is drawn as Invited.
Invites.LABELS = {
  out = "Not in group", invited = "Invited", already = "Invited", ["in"] = "In group",
  declined = "Declined", noanswer = "No answer", notfound = "Offline or not found",
  other = "In another group", full = "Raid full", you = "You",
}

-- Why the buttons can't be used, in design D's words.
Invites.REASONS = {
  raid = "Only the raid leader or an assistant can invite.",
  party = "Only the party leader can invite.",
  full = "The raid is full.",
  empty = "No one is on the roster.",
  busy = "Invites are being sent.",
}

-- The game's replies to an invite (#211), by what each says of the person named.
local REPLIES = {
  { "^You have invited (.+) to join your group%.$", "invited" },
  { "^You have suggested that (.+) join your group%.$", "invited" },
  { "^Cannot find player '(.+)'%.$", "notfound" },
  { "^(.+) declines your group invitation%.$", "declined" },
  { "^(.+) is already in a group%.$", "busy" },
}

local WAITING = { invited = true, already = true }

local invites = {}   -- [name] = { state, token, confirmed }: this session's invites from this add-on
local batch          -- the latest batch, finished or not
local strays = {}    -- notes on game replies tied to no one
local shown          -- the raid whose lists are shown
local listeners = {}
local tokens = 0
local lastSent       -- when the latest invite went, so every batch keeps the pace
local step           -- sends a batch's next invite, or moves it on (below)
local fullNote       -- writes a batch's Raid full note (below)

local bare = ns.Rules.Bare
local function secret(value) return issecretvalue ~= nil and issecretvalue(value) end

local function changed()
  for _, fn in ipairs(listeners) do fn() end
end

-- fn() runs after any change to a state, the batch or the notes.
function Invites.OnChange(fn) listeners[#listeners + 1] = fn end

local function plural(n, one, many) return n == 1 and one or many end
local function people(n)
  return n .. plural(n, " person wasn't", " people weren't") .. " invited"
end

-- The group now: a set of its readable names, and how many it holds (the player alone counts 1).
-- A hidden or unread name still counts.
local function group()
  local set = {}
  local function add(name)
    if type(name) == "string" and not secret(name) and name ~= "" then set[bare(name)] = true end
  end
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do add((GetRaidRosterInfo(i))) end
  else
    for i = 1, GetNumGroupMembers() - 1 do
      local unit = "party" .. i
      local first = UnitName(unit)
      if not secret(first) then add(ns.UnitName(unit)) end
    end
  end
  return set, math.max(1, GetNumGroupMembers())
end

local function waiting(name, inGroup)
  local entry = invites[name]
  return entry ~= nil and WAITING[entry.state] == true and not inGroup[name]
end

-- Places used: the people in the group and this add-on's invites still waiting; and the places
-- there are.
local function places(except)
  local inGroup, count = group()
  for name in pairs(invites) do
    if name ~= except and waiting(name, inGroup) then count = count + 1 end
  end
  return count, IsInRaid() and Invites.RAID_SIZE or Invites.PARTY_SIZE, inGroup
end

-- Who may invite: anyone not in a group, the party leader, or in a raid the leader or an assistant
-- (an assistant's invite is sent by the game as a suggestion). Returns true, or false and the reason.
function Invites.Rights()
  if IsInRaid() then
    if UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") then return true end
    return false, Invites.REASONS.raid
  end
  if IsInGroup() and not UnitIsGroupLeader("player") then return false, Invites.REASONS.party end
  return true
end

-- A name's state: one of the keys of LABELS.
function Invites.State(name)
  name = bare(name)
  if ns.IsPlayer(name) then return "you" end
  local inGroup = group()
  if inGroup[name] then return "in" end
  return invites[name] and invites[name].state or "out"
end

function Invites.SkipDeclined()
  return not (ns.db and ns.db.inviteSkipDeclined == false)
end

-- Turns Skip people who declined on or off; kept between sessions.
function Invites.SetSkipDeclined(on)
  ns.db.inviteSkipDeclined = on and true or false
  changed()
end

local function lists(raidId)
  local snapshot = raidId and ns.Raids.Get(raidId)
  return snapshot and snapshot.roster or {}, snapshot and snapshot.standby or {}
end

-- The roster's names a batch would invite now, and how many it skips as declined.
local function eligible()
  local roster = lists(shown)
  local names, declined = {}, 0
  local inGroup = group()
  local skip = Invites.SkipDeclined()
  for _, member in ipairs(roster) do
    local name = bare(member.char)
    local state = invites[name] and invites[name].state
    -- Skipped: the player, anyone in the group, and anyone with an invite waiting.
    local skipped = ns.IsPlayer(name) or inGroup[name] or waiting(name, inGroup)
    if not skipped and state == "declined" and skip then
      declined = declined + 1
    elseif not skipped then
      names[#names + 1] = name
    end
  end
  return names, declined
end

-- How many names Invite roster would invite now (its label's count).
function Invites.RosterCount() return #(eligible()) end

local function running()
  local status = batch and batch.status
  return status == "sending" or status == "party" or status == "converting"
end

-- The reason while a batch waits for the raid, or (rows aside) is still sending.
local function busyReason(row)
  if not running() then return nil end
  if #batch.rest > 0 then
    return string.format("The other %d %s invited as soon as the party is a raid.", #batch.rest,
      plural(#batch.rest, "is", "are"))
  end
  return not row and Invites.REASONS.busy or nil
end

local function raidFull()
  if not IsInRaid() then return false end
  local used, cap = places()
  return used >= cap
end

-- Why Invite roster can't be used now, or nil.
function Invites.RosterRefusal()
  local ok, why = Invites.Rights()
  if not ok then return why end
  if #(lists(shown)) == 0 then return Invites.REASONS.empty end
  local busy = busyReason()
  if busy then return busy end
  if raidFull() then return Invites.REASONS.full end
  local names, declined = eligible()
  if #names == 0 then
    if declined > 0 then
      return string.format("Everyone on the roster is in the group or has an invite waiting, except %d who "
        .. "declined.", declined)
    end
    return "Everyone on the roster is in the group or has an invite waiting."
  end
  return nil
end

-- Why a row's own Invite can't be used now, or nil.
function Invites.RowRefusal()
  local ok, why = Invites.Rights()
  if not ok then return why end
  local busy = busyReason(true)
  if busy then return busy end
  if raidFull() then return Invites.REASONS.full end
  return nil
end

-- Whether inviting now would form a new group, which resets loot to Group Loot (#211).
function Invites.WouldFormGroup() return not IsInGroup() end

-- The notes to show, newest batch's first: { kind = "info" | "warn" | "stop", lead, text }.
function Invites.Notes()
  local out = {}
  for _, note in ipairs(batch and batch.notes or {}) do
    if note.owner then fullNote(note.owner) end
    out[#out + 1] = note
  end
  for _, note in ipairs(strays) do out[#out + 1] = note end
  return out
end

function Invites.Dismiss(note)
  for _, list in ipairs({ batch and batch.notes or {}, strays }) do
    for i, n in ipairs(list) do
      if n == note then
        table.remove(list, i)
        changed()
        return
      end
    end
  end
end

-- The latest batch, or nil: { raidId, names (pinned), status ("sending", "party" (waiting for
-- someone to join), "converting", "done", "stopped", "refused"), why (when stopped: "rights",
-- "left", "raid" or "nobody"), sent, left (the names not invited: held after a refused conversion,
-- or not sent when stopped; the "N still to invite"), full (names marked Raid full), formsGroup,
-- single }.
function Invites.Batch()
  if not batch then return nil end
  local b = batch
  return { raidId = b.raidId, names = b.names, status = b.status, why = b.why, sent = b.sent,
    left = #b.queue + #b.rest, full = b.full, formsGroup = b.formsGroup, single = b.single }
end

local function expire(name, token)
  local entry = invites[name]
  if not entry or entry.token ~= token or not WAITING[entry.state] then return end
  local inGroup = group()
  if inGroup[name] then return end
  entry.state = "noanswer"
  changed()
  if batch and batch.status == "party" then step(batch) end
end

local function send(name)
  tokens = tokens + 1
  local token = tokens
  local old = invites[name]
  invites[name] = { state = "invited", token = token,
    confirmed = old ~= nil and WAITING[old.state] and old.confirmed or nil }
  local ok, err = pcall(C_PartyInfo.InviteUnit, name)
  if not ok then ns.Log("Invites: inviting " .. name .. " failed: " .. tostring(err)) end
  C_Timer.After(Invites.EXPIRY, function() expire(name, token) end)
end

fullNote = function(b)
  local used, cap, inGroup = places()
  local count = math.max(1, GetNumGroupMembers())
  local roster, standby = lists(b.raidId)
  local listed = {}
  for _, l in ipairs({ roster, standby }) do
    for _, member in ipairs(l) do listed[bare(member.char)] = true end
  end
  local others = 0
  inGroup[bare(ns.PlayerName() or "")] = true
  for name in pairs(inGroup) do if not listed[name] then others = others + 1 end end
  local text = count .. " in the group"
  if others > 0 then text = text .. " (" .. others .. " of them not on these lists)" end
  local waits = used - count + #b.queue -- the batch's invites still to send fit the raid
  if waits > 0 then
    text = string.format("%s and %d %s waiting make %d", text, waits, plural(waits, "invite", "invites"), cap)
  end
  text = text .. ", so " .. people(#b.full) .. "."
  if not b.fullNote then
    b.fullNote = { kind = "warn", lead = "The raid is full.", owner = b }
    b.notes[#b.notes + 1] = b.fullNote
  end
  b.fullNote.text = text
end

local function markFull(b, name)
  local entry = invites[name]
  invites[name] = { state = "full", token = entry and entry.token, confirmed = nil }
  b.full[#b.full + 1] = name
end

-- Replaces the batch's notes with this one, keeping its full note unless it was dismissed.
local function setNote(b, note)
  local keep
  for _, n in ipairs(b.notes) do
    if n.owner then keep = n end
  end
  b.notes = { note, keep }
end

local STOPS = {
  rights = "You're no longer the raid leader or an assistant",
  rightsParty = "You're no longer the party leader",
  left = "You're no longer in a group",
  raid = "Another raid's lists are shown now",
  nobody = "No one joined the party",
}

local function stop(b, why, detail)
  local left = #b.queue + #b.rest
  b.status, b.why = left > 0 and "stopped" or "done", left > 0 and why or nil
  if left > 0 then
    setNote(b, { kind = "warn", lead = "Invites stopped.",
      text = STOPS[detail or why] .. ", so " .. people(left) .. "." })
  end
  changed()
end

-- Why the batch must stop now, or nil.
local function stopReason(b)
  if b.raidId ~= shown then return "raid" end
  if IsInGroup() then b.grouped = true elseif b.grouped then return "left" end
  local ok = Invites.Rights()
  if not ok then return "rights", IsInRaid() and "rights" or "rightsParty" end
  if b.status == "party" and GetNumGroupMembers() < 2 then
    local inGroup = group()
    for name in pairs(invites) do
      if waiting(name, inGroup) then return nil end
    end
    return "nobody"
  end
  return nil
end

-- Runs step after delay, once: a second call while one is due does nothing.
local function kick(b, delay)
  if b.due then return end
  b.due = true
  C_Timer.After(delay, function()
    b.due = false
    if batch == b then step(b) end
  end)
end

local function finish(b)
  b.status = "done"
  if b.converted and not b.single and b.restSent > 0 then
    setNote(b, { kind = "info", text = string.format("The party is now a raid. The other %d %s been invited.",
      b.restSent, plural(b.restSent, "has", "have")) })
  end
  changed()
end

local function refuse(b)
  b.status = "refused"
  local n = #b.rest
  local text
  if b.single then
    text = string.format("The game didn't turn the party into a raid, so %s wasn't invited. Make it a raid "
      .. "from the game's party menu, then invite them again.", b.rest[1])
  else
    text = string.format("The game didn't turn the party into a raid, so the other %d %s invited. Make it "
      .. "a raid from the game's party menu, then press Invite roster again.", n,
      plural(n, "wasn't", "weren't"))
  end
  setNote(b, { kind = "stop", text = text })
  ns.Log("Invites: the game didn't make the party a raid; " .. n .. " held.")
  changed()
end

local function convert(b)
  if batch ~= b or b.status ~= "party" then return end
  b.status = "converting"
  local ok, err = pcall(C_PartyInfo.ConvertToRaid)
  if not ok then ns.Log("Invites: making the party a raid failed: " .. tostring(err)) end
  C_Timer.After(Invites.CONVERT_WAIT, function()
    if batch ~= b or b.status ~= "converting" then return end
    if IsInRaid() then step(b) else refuse(b) end
  end)
  changed()
end

-- Sends the next invite, or moves the batch on.
step = function(b)
  if batch ~= b or not running() then return end
  local why, detail = stopReason(b)
  if why then return stop(b, why, detail) end
  if b.status == "converting" then
    if not IsInRaid() then return end
    b.status, b.converted = "sending", true
    for _, name in ipairs(b.rest) do b.queue[#b.queue + 1] = { name = name, rest = true } end
    b.rest = {}
  end
  local since = lastSent and GetTime() - lastSent
  if #b.queue > 0 and since and since < Invites.PACE then return kick(b, Invites.PACE - since) end
  while #b.queue > 0 do
    local item = table.remove(b.queue, 1)
    local used, cap, inGroup = places(item.name)
    -- Someone who joined, or was invited, since the batch began needs nothing sent.
    local done = inGroup[item.name] or (waiting(item.name, inGroup) and not item.single)
    if done then
      ns.Log("Invites: " .. item.name .. " is in the group or invited already; skipped.")
    elseif used >= cap and IsInRaid() then
      markFull(b, item.name)
      fullNote(b)
      changed()
    elseif used >= cap then
      table.insert(b.rest, 1, item.name)
    else
      send(item.name)
      b.sent, lastSent = b.sent + 1, GetTime()
      b.grouped = b.grouped or IsInGroup()
      if item.rest then b.restSent = b.restSent + 1 end
      changed()
      if #b.queue > 0 then return kick(b, Invites.PACE) end
      break
    end
  end
  if #b.rest == 0 then return finish(b) end
  if IsInRaid() then
    -- made a raid by someone else meanwhile: the rest go now
    b.status = "converting"
    return step(b)
  end
  b.status = "party"
  if GetNumGroupMembers() >= 2 then
    C_Timer.After(Invites.CONVERT_DELAY, function() convert(b) end)
  else
    local w, d = stopReason(b)
    if w then return stop(b, w, d) end
  end
  changed()
end

local function start(names, single)
  local b = { raidId = shown, names = names, queue = {}, rest = {}, full = {}, notes = {}, sent = 0,
    restSent = 0, status = "sending", single = single, formsGroup = not IsInGroup(), grouped = IsInGroup() }
  local used, cap = places(single and names[1])
  local free = cap - used
  for i, name in ipairs(names) do
    if i <= free then
      b.queue[#b.queue + 1] = { name = name, single = single }
    elseif IsInRaid() then
      markFull(b, name)
    else
      b.rest[#b.rest + 1] = name
    end
  end
  -- A row's own Invite keeps the notes of the batch before it, unless it makes its own.
  if single and batch then b.notes = batch.notes end
  batch = b
  if #b.full > 0 then fullNote(b) end
  if #b.rest > 0 and not single and GetNumGroupMembers() < 2 then
    setNote(b, { kind = "info", text = string.format("Invited %d: a party holds %d. When the first of them "
      .. "joins, the party becomes a raid and the other %d %s invited.", #b.queue, Invites.PARTY_SIZE,
      #b.rest, plural(#b.rest, "is", "are")) })
  end
  step(b)
  changed()
  return Invites.Batch()
end

-- Sends invites to the shown raid's roster: everyone not in the group, not the player, with no
-- invite waiting, and (with Skip people who declined on) who didn't decline. Past a party's 5
-- places it invites what fits, makes the party a raid once someone else is in it, then invites the
-- rest, one a second. Returns the batch, or nil and why not.
function Invites.InviteRoster()
  local why = Invites.RosterRefusal()
  if why then return nil, why end
  return start((eligible()))
end

-- Sends one invite, whatever the name's earlier answer; a full party is made a raid first.
-- Returns true, or false and why not.
function Invites.InviteOne(name)
  name = bare(name)
  if ns.IsPlayer(name) or Invites.State(name) == "in" then return false end
  local why = Invites.RowRefusal()
  if why then return false, why end
  if running() then
    -- A batch is sending: the row's invite joins its queue, at the same pace.
    table.insert(batch.queue, { name = name, single = true })
    step(batch)
  else
    start({ name }, true)
  end
  return true
end

-- The raid whose lists are shown. A change stops a running batch.
function Invites.SetRaid(raidId)
  shown = raidId
  if running() and batch.raidId ~= raidId then step(batch) end
end

local function lookup(name)
  if invites[name] then return name end
  local lower = name:lower()
  for key in pairs(invites) do
    if key:lower() == lower then return key end
  end
end

local function onLists(name)
  local lower = name:lower()
  local roster, standby = lists(shown)
  for _, l in ipairs({ roster, standby }) do
    for _, member in ipairs(l) do
      if bare(member.char):lower() == lower then return true end
    end
  end
  return false
end

-- A game reply about an invite.
local function reply(kind, name, text)
  name = bare(name)
  local key = lookup(name)
  local inGroup = group()
  if not key then
    if kind ~= "invited" and not inGroup[name] and not onLists(name) then
      strays[#strays + 1] = { kind = "info",
        text = "The game said \"" .. text .. "\" It doesn't match anyone on these lists." }
      changed()
    end
    return
  end
  if inGroup[key] then return end
  local entry = invites[key]
  if kind == "invited" then
    entry.confirmed = true
  elseif kind == "busy" then
    -- "is already in a group.": an invite the game had confirmed is still waiting, so this is the
    -- "already invited" reply; with none, they are in another group (#200, the decided record).
    entry.state = (WAITING[entry.state] and entry.confirmed) and "already" or "other"
  else
    entry.state = kind
  end
  changed()
  if batch and batch.status == "party" then step(batch) end
end

ns.On("CHAT_MSG_SYSTEM", function(text)
  if secret(text) or type(text) ~= "string" then return end
  for _, r in ipairs(REPLIES) do
    local name = text:match(r[1])
    if name then return reply(r[2], name, text) end
  end
end)

-- The game's group always wins: a name in the group has no invite waiting.
local function onRoster()
  local inGroup = group()
  for name in pairs(invites) do
    if inGroup[name] then invites[name] = nil end
  end
  if running() then
    local b = batch
    local why, detail = stopReason(b)
    if why then
      stop(b, why, detail)
    elseif b.status == "party" and GetNumGroupMembers() >= 2 then
      C_Timer.After(Invites.CONVERT_DELAY, function() convert(b) end)
    elseif b.status == "converting" and IsInRaid() then
      step(b)
    end
  end
  changed()
end

ns.On("GROUP_ROSTER_UPDATE", onRoster)
ns.On("PARTY_LEADER_CHANGED", onRoster)
