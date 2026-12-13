-- Council: the loot council (ADDON-SPEC.md 10.7 to 10.10; #342), on the transport and store of #225.
-- The game-named loot master's copy chooses the council (U, the loot master always first; the last
-- one chosen is remembered in BureaucracyForeverDB.lastCouncil and offered again), puts one of its
-- listed copies to it (an L of mode LC, through Session.Request), and relays each person who wants it
-- (A): their Want it (W), someone it adds by hand (H), and no longer (-) after a Pass or when it takes
-- them off, with what the council sees: their class from the snapshot, what they wear, what they've
-- won this raid and their reserve. Every copy answers Want it (Session.Want, with what its player
-- wears in the item's slots) or Pass (Session.Pass), and shows the relays it holds (Council.Seen).
-- Nothing is sent outside the loot session's rules: practice mode, members' mode and a run that
-- isn't a guild run send no council message (Session.Running). Votes (#253): a council member votes
-- for one person who wants it (Council.Vote, a V whispered to the loot master, or applied on the loot
-- master's own copy); the loot master's copy counts each member's newest vote (Session.onVote) and
-- relays the votes that count, with the answers' counts, as the tally (T); every copy shows the
-- tally it holds (Council.Votes). The votes are advice: the loot master awards (Owed.Award, method
-- LOOT_COUNCIL), and the call's votes go once its R has left.
local _, ns = ...

local Council = {}
ns.Council = Council

local bare = ns.Rules.Bare
local MAX_WON = 20

local function me() return bare(ns.PlayerName() or "") end
local function log(text) ns.Log("Council: " .. text) end

-- The council request's relays the loot master's copy means to hold, by sid;copy;call, then by name:
-- "W", "H" or "-". Saved in BureaucracyForeverDB.session (Session.saved.relaying), so a relay the
-- queue lost to a /reload is sent again. pending: what was queued for each sid;copy;call;name and
-- hasn't left yet.
local relaying, pending = {}, {}
-- The votes, by owner;sid;copy;call. ballots, on the loot master's copy: by voter, their newest vote
-- { person (false when withdrawn or no longer counting), at, council }; mine, on every copy: the
-- player's own vote { person (false when withdrawn), council (the since it was given under) }. Both
-- saved in Session.saved (ballots, votes); a call's go once it is no longer open.
local ballots, mine = {}, {}
-- The calls (sid;copy;call) whose T waits in the queue: it is built as it leaves, so it carries the
-- newest tally, and no second one is queued.
local tallying = {}
-- The calls whose last T was built but the game hasn't yet taken all of: the token of that send.
-- Saved (Session.saved.tallyUnsent), so a /reload that loses it from the queue sends it again even
-- though this copy's store already holds it.
local unsent = {}
-- Seconds before a relay the full queue refused is tried again.
local RETRY = 5
local retrying = false
local relayAll

ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name then return end
  for _, field in ipairs({ "relaying", "ballots", "votes", "tallyUnsent" }) do
    if type(ns.Session.saved[field]) ~= "table" then ns.Session.saved[field] = {} end
  end
  relaying, ballots, mine = ns.Session.saved.relaying, ns.Session.saved.ballots, ns.Session.saved.votes
  unsent = ns.Session.saved.tallyUnsent
end)

-- Choosing the council ---------------------------------------------------------------------------

-- The names offered ticked when the loot master chooses the council: the player first, then the last
-- council chosen, as far as they are still in the group.
function Council.Remembered()
  local list = { me() }
  for _, name in ipairs(ns.db.lastCouncil or {}) do
    if not ns.IsPlayer(name) and ns.Hub.InGroup(name) then list[#list + 1] = name end
  end
  return list
end

-- The game-named loot master's council as this copy holds it (its newest U): their names, the loot
-- master first; empty with none.
function Council.Members()
  local master = ns.Roles.LootMaster()
  local list = {}
  for i, member in ipairs((master and ns.SessionStore.Council(master) or {}).members or {}) do
    list[i] = member.name
  end
  return list
end

-- The council set while its U waits in the queue (its names), saved in Session.saved.councilQueued so
-- a /reload that empties the queue sends it again; nil once it has left or been dropped. A request
-- may already count on it.
local function queued() return ns.Session.saved.councilQueued end
local function setQueued(list)
  ns.Session.Keep()
  ns.Session.saved.councilQueued = list
end
local send

-- The loot master sets the council to names (group members): the player is always on it, first.
-- Remembered for the next raid, and sent to the group as a U, whose since values are worked out as
-- it leaves from the council held then (a member already on it keeps theirs) and which is applied
-- to this copy's store then. Returns true, or nil and why: "not the loot master", "practice mode",
-- "not running" (members' mode or not a guild run), "not in the group: <name>" or Session.Send's.
function Council.Set(names)
  if not ns.IsPlayer(ns.Roles.LootMaster()) then return nil, "not the loot master" end
  if not ns.Session.Running() then return nil, ns.Practice() and "practice mode" or "not running" end
  local list, seen = { me() }, { [me()] = true }
  for _, name in ipairs(names or {}) do
    name = bare(name)
    if not seen[name] and not ns.IsPlayer(name) then
      if not ns.Hub.InGroup(name) then return nil, "not in the group: " .. name end
      seen[name] = true
      list[#list + 1] = name
    end
  end
  ns.db.lastCouncil = list
  local ok, why = send(list)
  if not ok then return nil, why end
  log("set the council: " .. table.concat(list, ", ") .. ".")
  return true
end

-- Queues the U of the council list (names, the loot master first).
send = function(list)
  local members = {}
  for i, name in ipairs(list) do members[i] = { name = name } end
  -- Marked before it is queued: the queue may send it at once.
  local before = queued()
  setQueued(list)
  local ok, why = ns.Session.Send("U", { members = members }, { stamps = { rev = "council" },
    still = function()
      local still = ns.Session.Running()
      if not still and queued() == list then setQueued(nil) end
      return still
    end,
    sent = function(values)
      local since, applied = {}, {}
      for _, member in ipairs((ns.SessionStore.Council(me()) or {}).members or {}) do
        since[member.name] = member.since
      end
      for i, member in ipairs(members) do
        member.since = since[member.name] or values.rev
        applied[i] = { name = member.name, since = member.since }
      end
      if queued() == list then setQueued(nil) end
      ns.SessionStore.Apply(me(), { kind = "U", rev = values.rev, members = applied })
    end })
  if not ok then setQueued(before) end
  return ok, why
end

-- At login or /reload: a council set whose U the queue lost goes again, while this copy still runs
-- the session; otherwise it is forgotten.
ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  local list = (isLogin or isReload) and queued()
  if not list then return end
  setQueued(nil)
  if ns.Session.Running() and list[1] == me() then send(list) end
end)

-- Sending a copy to the council ------------------------------------------------------------------

-- The loot master puts one of its listed copies to the council: Session.Request's LC call, once a
-- council is set. Returns true, or nil and why: "no council" or Session.Request's.
function Council.Request(sid, copy)
  if ns.Session.Running() and not ns.SessionStore.Council(me()) and not queued() then
    return nil, "no council"
  end
  return ns.Session.Request(sid, copy)
end

-- The loot master's own session copy a held drop (its id) is listed as: its sid and copy number, and
-- whether a council request is asked for it (sent, or still in the queue, as in a boss fight); nil
-- when it isn't listed (#233).
function Council.CopyOf(dropId)
  local entry = ((ns.Session.saved.own or {}).copies or {})[dropId]
  if not entry or entry.retired then return nil end
  return entry.sid, entry.copy, entry.council ~= nil
end

-- Ends the copy's council request with no award (Session.EndRequest).
function Council.EndRequest(sid, copy)
  return ns.Session.EndRequest(sid, copy)
end

-- Want it ----------------------------------------------------------------------------------------

-- The inventory slots an equip location fills (1 head to 19 tabard): both for a ring, a trinket or a
-- weapon (10.8). The equip locations are the game's; robe, two-handed weapon and wand were seen on
-- WoW Forever (#206), the rest are the usual ones, not checked there.
local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
  INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
  INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
  INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
  INVTYPE_2HWEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16, 17 }, INVTYPE_WEAPONOFFHAND = { 16, 17 },
  INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
  INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
}

-- What the player wears in the item's slot or slots: each worn item's item:... text, at most two;
-- empty for an item that isn't worn or one the game gives no equip location for.
function Council.Worn(item)
  local info = C_Item and C_Item.GetItemInfoInstant
  local equip = info and select(4, info(item))
  local list = {}
  for _, slot in ipairs(SLOTS[equip] or {}) do
    local link = GetInventoryItemLink("player", slot)
    local text = link and link:match("|H(item:[^|]+)|h")
    if text then list[#list + 1] = text end
  end
  return list
end

-- The player wants a copy the game-named loot master put to the council, wearing what Council.Worn
-- reads; call, when given, must be the copy's open call. Returns Session.Want's answer, or nil and
-- "no call". Pass is Session.Pass(sid, copy).
function Council.Want(sid, copy, call)
  local master = ns.Roles.LootMaster()
  local open = master and ns.SessionStore.OpenCall(master, sid, copy)
  if not open or (call and open.rev ~= call) then return nil, "no call" end
  local listing = ns.SessionStore.Get(master, sid).items[copy].listing
  return ns.Session.Want(sid, copy, Council.Worn(listing.item))
end

-- The relays, on the loot master's copy ----------------------------------------------------------

-- What the council sees of name for the item, from the selected raid's snapshot and awards: their
-- class (the roster's or stand-by's, nil when the snapshot lacks it), their reserve on the item (HR
-- over SR, nil for none) and the item ids of their awards this raid not voided, the latest 20.
local function about(name, item)
  local raidId = ns.db.activeRaid
  local snapshot = raidId and ns.Raids.Get(raidId) or {}
  local class, reserve
  for _, field in ipairs({ "roster", "standby" }) do
    for _, member in ipairs(snapshot[field] or {}) do
      if not class and bare(member.char) == name then class = member.class end
    end
  end
  for _, holder in ipairs((snapshot.reserves or {})[item] or {}) do
    if bare(holder.char) == name and reserve ~= "HR" then reserve = holder.kind end
  end
  local awards = {}
  for _, award in ipairs(raidId and ns.Raids.Awards(raidId) or {}) do
    if award.char and bare(award.char) == name and not award.voided and not award.practice then
      awards[#awards + 1] = award
    end
  end
  table.sort(awards, function(a, b) return (a.at or 0) < (b.at or 0) end)
  local won = {}
  for i = math.max(1, #awards - MAX_WON + 1), #awards do won[#won + 1] = awards[i].item end
  return class, reserve, won
end

-- The copy's open council request on the loot master's own copy, when its rev is call.
local function openRequest(sid, copy, call)
  local open = ns.SessionStore.OpenCall(me(), sid, copy)
  return open and open.mode == "LC" and (not call or open.rev == call) and open or nil
end

-- Queues the A that brings name's relay for the call to what the copy means to hold, unless that is
-- already held or queued. Its fields are read now; it is applied to this copy's store as it leaves,
-- and dropped unsent once the request closes or this copy stops running the session.
local function relay(sid, copy, call, name)
  local key = table.concat({ sid, copy, call }, ";")
  local answer = (relaying[key] or {})[name]
  if not answer then return end
  local slot = key .. ";" .. name
  local held = ns.SessionStore.Relays(me(), sid, copy, call)[name]
  local want = answer == "W" and ns.SessionStore.Answers(me(), sid, copy, call)[name]
  local worn = want and want.worn or {}
  -- The relay as compared: its answer and worn items, so a newer Want it wearing other items goes too.
  local meant = answer .. ";" .. table.concat(worn, ",")
  if meant == (pending[slot] or (held and held.answer .. ";" .. table.concat(held.worn, ","))) then return end
  local listing = ns.SessionStore.Get(me(), sid).items[copy].listing
  local class, reserve, won = about(name, listing.item)
  local fields = { kind = "A", sid = sid, copy = copy, call = call, name = name, answer = answer,
    class = class, reserve = reserve, worn = worn, won = won }
  local function forget()
    if pending[slot] == meant then pending[slot] = nil end
  end
  pending[slot] = meant
  local ok, why = ns.Session.Send("A", fields, { stamps = { rev = "copy:" .. sid .. ":" .. copy },
    still = function()
      local still = ns.Session.Running() and openRequest(sid, copy, call) ~= nil
      if not still then forget() end
      return still
    end,
    sent = function(values)
      forget()
      local applied = {}
      for field, value in pairs(fields) do applied[field] = value end
      applied.rev = values.rev
      ns.SessionStore.Apply(me(), applied)
    end })
  if not ok then
    forget()
    log("didn't relay " .. name .. ": " .. why .. ".")
    -- A full queue drains: it looks again in RETRY seconds, once at a time.
    if why == "the sending queue is full" and not retrying then
      retrying = true
      C_Timer.After(RETRY, function()
        retrying = false
        relayAll()
      end)
    end
  end
end

-- Forgets the relays meant for calls no longer open, and queues what any open one still lacks.
relayAll = function()
  for key, names in pairs(relaying) do
    local sid, copy, call = key:match("^(%w+);(%d+);(%d+)$")
    copy, call = tonumber(copy), tonumber(call)
    if not openRequest(sid, copy, call) then
      relaying[key] = nil
    elseif ns.Session.Running() then
      for name in pairs(names) do relay(sid, copy, call, name) end
    end
  end
end

-- Sets what the copy means to hold for name on the call, and relays it.
local function mean(sid, copy, call, name, answer)
  local key = table.concat({ sid, copy, call }, ";")
  ns.Session.Keep()
  relaying[key] = relaying[key] or {}
  relaying[key][name] = answer
  relay(sid, copy, call, name)
end

-- An answer the loot master's copy kept (a W or an X, from the player named by the game or its own
-- player): a Want it is relayed as W; a Pass after wanting it, or after being added by hand, as -.
-- An answer also changes the tally's counts.
local tallySoon, prune
ns.Session.onAnswer = function(fields, name)
  if not openRequest(fields.sid, fields.copy, fields.call) then return end
  local key = table.concat({ fields.sid, fields.copy, fields.call }, ";")
  local now = (relaying[key] or {})[name]
  if fields.kind == "W" then
    mean(fields.sid, fields.copy, fields.call, name, "W")
  elseif now and now ~= "-" then
    mean(fields.sid, fields.copy, fields.call, name, "-")
  end
  tallySoon()
end

-- The loot master adds name (a group member, such as someone without the add-on) to the copy's open
-- council request as wanting it (H). Returns true (with "already" when they want it themselves), or
-- nil and why: "not running", "no request" or "not in the group".
function Council.Add(sid, copy, name)
  if not ns.Session.Running() then return nil, "not running" end
  local open = openRequest(sid, copy)
  if not open then return nil, "no request" end
  name = bare(name)
  if not ns.IsPlayer(name) and not ns.Hub.InGroup(name) then return nil, "not in the group" end
  if (relaying[table.concat({ sid, copy, open.rev }, ";")] or {})[name] == "W" then
    return true, "already"
  end
  mean(sid, copy, open.rev, name, "H")
  return true
end

-- The loot master takes name off the copy's open council request (-). Returns true, or nil and why:
-- "not running", "no request" or "not listed" (they don't want it).
function Council.Remove(sid, copy, name)
  if not ns.Session.Running() then return nil, "not running" end
  local open = openRequest(sid, copy)
  if not open then return nil, "no request" end
  name = bare(name)
  local now = (relaying[table.concat({ sid, copy, open.rev }, ";")] or {})[name]
  if not now or now == "-" then return nil, "not listed" end
  mean(sid, copy, open.rev, name, "-")
  return true
end

-- What the council sees for a council request of the game-named loot master's, on any copy: each
-- person who wants it (an A of W or H held), by name, as { name, answer, class, reserve, worn, won }.
-- call defaults to the copy's open call.
function Council.Seen(sid, copy, call)
  local master = ns.Roles.LootMaster()
  if not master then return {} end
  if not call then
    local open = ns.SessionStore.OpenCall(master, sid, copy)
    call = open and open.rev
  end
  local list = {}
  for name, fields in pairs(call and ns.SessionStore.Relays(master, sid, copy, call) or {}) do
    if fields.answer ~= "-" then
      list[#list + 1] = { name = name, answer = fields.answer, class = fields.class, reserve = fields.reserve,
        worn = fields.worn, won = fields.won }
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

-- Votes ------------------------------------------------------------------------------------------

-- name's since on the owner's council held (the rev of the U that last added them), or nil when
-- they aren't on it.
local function sinceOn(owner, name)
  for _, member in ipairs((ns.SessionStore.Council(owner) or {}).members or {}) do
    if member.name == name then return member.since end
  end
end

-- Whether name wants the call's copy on the owner's copy as held: an A of W or H.
local function wants(owner, sid, copy, call, name)
  local held = ns.SessionStore.Relays(owner, sid, copy, call)[name]
  return held ~= nil and held.answer ~= "-"
end

-- The owner's open council request on the copy (its L fields), or nil.
local function councilCall(owner, sid, copy)
  local open = owner and ns.SessionStore.OpenCall(owner, sid, copy)
  return open and open.mode == "LC" and open or nil
end

-- The loot master's copy counts a vote from voter, the sender the game names or its own player: their
-- newest by at replaces their earlier one for the call (a lower or equal at changes nothing).
local function count(fields, voter)
  local key = table.concat({ fields.sid, fields.copy, fields.call }, ";")
  local earlier = (ballots[key] or {})[voter]
  if earlier and fields.at <= earlier.at then return end
  ns.Session.Keep()
  ballots[key] = ballots[key] or {}
  ballots[key][voter] = { person = fields["for"] or false, at = fields.at, council = fields.council }
  log(voter .. (fields["for"] and (" voted for " .. fields["for"]) or " withdrew their vote") .. ".")
  tallySoon()
end

-- A V that Session's sender rule accepted (10.9): counted for the sender the game names, never a
-- name inside it.
ns.Session.onVote = function(fields, sender)
  if not openRequest(fields.sid, fields.copy, fields.call) then return end
  count(fields, sender)
end

-- The player votes for person (nil withdraws the vote) on the game-named loot master's open council
-- request for the copy: whispered to the loot master as a V, under the council that last added the
-- player; on the loot master's own copy counted there and never sent. Changeable until the award.
-- Returns true (with "already" for the same vote again), or nil and why: "practice mode" (which sends
-- no loot session message), "no loot master", "no call" (no open council request), "not on the
-- council", "doesn't want it" or Session.Send's.
function Council.Vote(sid, copy, person)
  prune()
  if ns.Practice() then return nil, "practice mode" end
  local master = ns.Roles.LootMaster()
  if not master then return nil, "no loot master" end
  local open = councilCall(master, sid, copy)
  if not open then return nil, "no call" end
  local since = sinceOn(master, me())
  if not since then return nil, "not on the council" end
  person = person and bare(person) or nil
  if person and not wants(master, sid, copy, open.rev, person) then return nil, "doesn't want it" end
  local key = table.concat({ master, sid, copy, open.rev }, ";")
  local given = mine[key]
  if given and given.council == since and given.person == (person or false) then return true, "already" end
  local fields = { kind = "V", sid = sid, copy = copy, call = open.rev, council = since, ["for"] = person }
  -- Kept before it is queued (the queue may send it at once); it goes only while it is still the
  -- player's vote: a newer one, or the person no longer listed, drops it unsent.
  local entry = { person = person or false, council = since }
  ns.Session.Keep()
  mine[key] = entry
  if ns.IsPlayer(master) then
    fields.at = ns.Session.NextStamp("vote:" .. key)
    ns.Session.SetLastStamp("vote:" .. key, fields.at)
  else
    local ok, why = ns.Session.Send("V", fields, { to = master, stamps = { at = "vote:" .. key },
      still = function() return mine[key] == entry and not ns.Practice() end })
    if not ok then
      mine[key] = given
      return nil, why
    end
  end
  if ns.IsPlayer(master) then count(fields, me()) end
  ns.Session.Changed()
  return true
end

-- The tally, on the loot master's copy -----------------------------------------------------------

-- The group's bare names, the player first.
local function groupNames()
  local list = { me() }
  local function add(name)
    if name and not ns.IsPlayer(name) then list[#list + 1] = bare(name) end
  end
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do add((GetRaidRosterInfo(i))) end
  else
    for i = 1, GetNumGroupMembers() - 1 do add(ns.UnitName("party" .. i)) end
  end
  return list
end

-- The group's bare names, the player first: who the council can be chosen from (the start question's
-- and Loot's council pickers).
function Council.Group() return groupNames() end

-- Forgets the votes of calls no longer open, and stops counting (keeping its at, so a late V changes
-- nothing) each vote whose voter is off the council held, was last added after it, or has left the
-- group, or whose person no longer wants it (10.10): such a vote never comes back, and its voter may
-- vote again. On every copy, forgets the player's own votes on calls no longer open, and drops one for
-- someone no longer listed, which the loot master's copy no longer counts: voting for them again is
-- a new vote, a /reload never sends the old one again, and an older tally that still carries it isn't
-- read as the player's (it is kept as dropped, so Council.Votes says this copy gave the vote).
prune = function()
  for key, given in pairs(mine) do
    local owner, sid, copy, call = key:match("^(.+);(%w+);(%d+);(%d+)$")
    copy, call = tonumber(copy), tonumber(call)
    local open = owner and councilCall(owner, sid, copy)
    if not open or open.rev ~= call then
      mine[key] = nil
    elseif given.person and not wants(owner, sid, copy, call, given.person) then
      mine[key] = { person = false, council = given.council, dropped = true }
    end
  end
  for key in pairs(unsent) do
    local sid, copy, call = key:match("^(%w+);(%d+);(%d+)$")
    if not openRequest(sid, tonumber(copy), tonumber(call)) then unsent[key] = nil end
  end
  for key, voters in pairs(ballots) do
    local sid, copy, call = key:match("^(%w+);(%d+);(%d+)$")
    copy, call = tonumber(copy), tonumber(call)
    if not openRequest(sid, copy, call) then
      ballots[key] = nil
    else
      for voter, ballot in pairs(voters) do
        local since = sinceOn(me(), voter)
        local counts = since and since <= ballot.council and (ns.IsPlayer(voter) or ns.Hub.InGroup(voter))
          and wants(me(), sid, copy, call, ballot.person)
        if ballot.person and not counts then
          log(voter .. "'s vote for " .. ballot.person .. " no longer counts.")
          ballot.person = false
        end
      end
    end
  end
end

-- The tally of the open council request as it stands: { council, passed, waiting, noaddon, votes =
-- { { voter, person } } in the council's order }. Of the group, passed counts those whose answer
-- held is a Pass; waiting those with no answer and not added by hand; noaddon those of them whose
-- add-on hasn't been heard (Presence).
local function tallyOf(sid, copy, call)
  prune()
  local council = ns.SessionStore.Council(me())
  local answers = ns.SessionStore.Answers(me(), sid, copy, call)
  local relays = ns.SessionStore.Relays(me(), sid, copy, call)
  local passed, waiting, noaddon = 0, 0, 0
  for _, name in ipairs(groupNames()) do
    local answer = answers[name]
    if answer and answer.kind == "X" then
      passed = passed + 1
    elseif not answer and not (relays[name] and relays[name].answer == "H") then
      waiting = waiting + 1
      if not ns.Presence.Version(name) then noaddon = noaddon + 1 end
    end
  end
  local votes, voters = {}, ballots[table.concat({ sid, copy, call }, ";")] or {}
  for _, member in ipairs(council and council.members or {}) do
    local ballot = voters[member.name]
    if ballot and ballot.person then votes[#votes + 1] = { voter = member.name, person = ballot.person } end
  end
  return { council = council and council.rev, passed = math.min(passed, 40), waiting = math.min(waiting, 40),
    noaddon = math.min(noaddon, 40), votes = votes }
end

-- A tally as compared: its council, counts and votes.
local function said(tally)
  local parts = { tostring(tally.council), tally.passed, tally.waiting, tally.noaddon }
  for _, vote in ipairs(tally.votes or {}) do parts[#parts + 1] = vote.voter .. "=" .. vote.person end
  return table.concat(parts, ";")
end

-- Queues the T of the copy's open council request when what it would say differs from the tally held
-- and none waits, or when the last one built hasn't wholly left (a /reload lost it): built as it
-- leaves, so it carries the tally of that moment, and applied to this copy's store then. Dropped
-- unsent once the request closes or this copy stops running the session.
local function sendTally(sid, copy, call)
  local key = table.concat({ sid, copy, call }, ";")
  if tallying[key] then return end
  local now = tallyOf(sid, copy, call)
  if not now.council then return end
  local held = ns.SessionStore.Tally(me(), sid, copy, call)
  if held and said(held) == said(now) and not unsent[key] then return end
  local fields = { kind = "T", sid = sid, copy = copy, call = call }
  for field, value in pairs(now) do fields[field] = value end
  tallying[key] = true
  local built
  local ok, why = ns.Session.Send("T", fields, { stamps = { rev = "copy:" .. sid .. ":" .. copy },
    still = function()
      local still = ns.Session.Running() and openRequest(sid, copy, call) ~= nil
      if not still then tallying[key] = nil end
      return still
    end,
    sent = function(values)
      tallying[key] = nil
      ns.Session.Keep()
      built = values.rev
      unsent[key] = built
      for field, value in pairs(tallyOf(sid, copy, call)) do fields[field] = value end
      local applied = {}
      for field, value in pairs(fields) do applied[field] = value end
      applied.rev = values.rev
      ns.SessionStore.Apply(me(), applied)
    end,
    left = function()
      if unsent[key] == built then unsent[key] = nil end
    end })
  if not ok then
    tallying[key] = nil
    log("didn't send the tally: " .. why .. ".")
    if why == "the sending queue is full" and not retrying then
      retrying = true
      C_Timer.After(RETRY, function()
        retrying = false
        relayAll()
        tallySoon()
      end)
    end
  end
end

-- Sends the tally of every open council request on the loot master's own copy that it no longer
-- matches: after a vote, an answer, a relay, a council (U) or the group changes, and when a request
-- opens. One the queue lost to a /reload is sent again then.
local function tallyAll()
  prune()
  if not ns.Session.Running() then return end
  for _, session in ipairs(ns.SessionStore.List()) do
    if session.owner == me() and not session.ended then
      for copy in pairs(session.items) do
        local open = councilCall(me(), session.sid, copy)
        if open then sendTally(session.sid, copy, open.rev) end
      end
    end
  end
end

-- tallyAll once the moment's changes are done: never from inside a message leaving the queue, which
-- a T queued there would send again.
local due = false
tallySoon = function()
  if due then return end
  due = true
  C_Timer.After(0, function()
    due = false
    tallyAll()
  end)
end

-- What the council sees of the votes on the game-named loot master's open council request for the
-- copy, on any copy, from the newest T and U held (SessionStore.Votes): { call, votes = { { voter,
-- person } }, counts = { [person] = votes }, passed, waiting, noaddon (nil before any T), mine (the
-- player's own vote as this copy sent or counted it, nil for none; shown whether the T agrees yet or
-- not), given (this copy gave, withdrew or dropped a vote under the player's present place on the
-- council: false after a late join, when only the T knows their vote) }. Nil with no open council
-- request.
function Council.Votes(sid, copy)
  local master = ns.Roles.LootMaster()
  local open = councilCall(master, sid, copy)
  if not open then return nil end
  local votes, counts = {}, {}
  for i, vote in ipairs(ns.SessionStore.Votes(master, sid, copy, open.rev)) do
    votes[i] = { voter = vote.voter, person = vote.person }
    counts[vote.person] = (counts[vote.person] or 0) + 1
  end
  local tally = ns.SessionStore.Tally(master, sid, copy, open.rev) or {}
  local given = mine[table.concat({ master, sid, copy, open.rev }, ";")]
  local since = sinceOn(master, me())
  return { call = open.rev, votes = votes, counts = counts, passed = tally.passed, waiting = tally.waiting,
    noaddon = tally.noaddon,
    mine = given and given.person and since == given.council and given.person or nil,
    given = given ~= nil and since == given.council }
end

-- At login or /reload: the player's own vote the /reload may have caught in the queue is whispered
-- again while its call is open and they are on the council under which they gave it (put back on
-- since, they vote again), out of practice mode.
ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  if not (isLogin or isReload) or ns.Practice() then return end
  local master = ns.Roles.LootMaster()
  for key, given in pairs(mine) do
    local owner, sid, copy, call = key:match("^(.+);(%w+);(%d+);(%d+)$")
    copy, call = tonumber(copy), tonumber(call)
    local open = owner == master and not ns.IsPlayer(master) and councilCall(master, sid, copy)
    if open and open.rev == call and sinceOn(master, me()) == given.council and not given.dropped then
      ns.Session.Send("V", { sid = sid, copy = copy, call = call, council = given.council,
        ["for"] = given.person or nil },
        { to = master, stamps = { at = "vote:" .. key },
          still = function() return mine[key] == given and not ns.Practice() end })
    end
  end
end)

ns.Session.OnChange(relayAll)
-- At once, so a vote for someone no longer listed stops counting even if they are listed again
-- before the next look.
ns.Session.OnChange(function() prune() end)
ns.Session.OnChange(tallySoon)
ns.On("PLAYER_ENTERING_WORLD", relayAll)
ns.On("PLAYER_ENTERING_WORLD", tallySoon)
ns.On("GROUP_ROSTER_UPDATE", tallySoon)
-- Presence loads after this file.
ns.On("ADDON_LOADED", function(addon)
  if addon == ns.name then ns.Presence.OnChange(tallySoon) end
end)
