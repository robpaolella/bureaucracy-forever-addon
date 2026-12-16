-- Rolls: the roll-off engine (#13). Calls a roll in raid chat, reads the players' /roll lines, and
-- returns the roll-off as data (Rolls.Result) for the screens to draw (#90). A roll-off is keyed by
-- its item copy: a held drop's record id (Rolls.StartCopy, #242), or the old pop-up's loot-window
-- slot and item (Rolls.Start); every function taking (slot, item) takes a drop's id alone too. A
-- player may Pass (Rolls.Pass, from the loot session): they are marked passed, and a roll they make
-- after it still counts. It draws nothing and records nothing: the pick and the roll recorded with
-- the award are #90's. A held copy's roll-off is saved, rolls counted included, so it carries on
-- after a /reload or logout (#316); rolls made while the add-on wasn't running may be missing, so
-- the loot master is told and may call it again (Result's interrupted).
local _, ns = ...

local Rolls = {}
ns.Rolls = Rolls

local LINE_LIMIT = 255 -- the game's limit for a chat line, in bytes (links count in full)
local EARLY_LIMIT = 20 -- rolls kept from before any call
local MODE_WORDS = { hr = "hard reserve", sr = "soft reserve" }
local REASON_NOT_ELIGIBLE = "not eligible"
local REASON_NOT_TIED = "not in the tie"
local REASON_SECOND = "second roll, the first counts"
local REASON_RANGE = "not a 1-100 roll"
local REASON_RANGE_OPEN = "not a 1-100 or 1-99 roll"
local REASON_EARLY = "rolled before the call"
local REASON_VOIDED = "not counted by the loot master"

local bare = ns.Rules.Bare

local offs = {} -- roll-offs by key, so a result can be read later
local current -- the roll-off now reading rolls: the newest one not over
local early = {} -- rolls seen while none was reading, kept to show with the next call
local calls = 0 -- each call and re-roll's number, kept with the saved roll-offs
-- BureaucracyForeverDB.session.rolls: { offs = the held copies' roll-offs by drop id (the same
-- tables), current = the drop id of the one reading rolls, calls }.
local saved

-- A drop's id is its roll-off's key; a loot-window slot's is its slot and item.
local function keyOf(slot, item)
  if type(slot) == "string" then return slot end
  return slot .. ":" .. tostring(item)
end

-- A held copy's roll-off whose copy is no longer listed waiting for an award (Loot.Waiting): no Stop
-- or Award is left to end it, so it must not hold up every other call (#379). It is ended on the next
-- drops change, and until then reads as over. A corpse copy's is never this.
local function orphaned(off)
  return off.drop ~= nil and not ns.Loot.Waiting(off.drop)
end

-- The roll-off reading rolls, or nil: an orphaned one is ended here, so another may start.
local function reading()
  if current and not current.over and orphaned(current) then Rolls.End(current.key) end
  return current and not current.over and current or nil
end

-- Rolls.OnChange(fn): fn runs after any change to a roll-off: a call, a re-roll, a roll read, a Pass
-- or an end (the loot session, #242).
local hooks = {}
function Rolls.OnChange(fn) hooks[#hooks + 1] = fn end
local function changed()
  if saved then
    local kept = {}
    for key, off in pairs(offs) do
      if off.drop then kept[key] = off end
    end
    if next(kept) then ns.Session.Keep() end
    saved.offs, saved.calls, saved.current = kept, calls, current and current.drop
  end
  for _, fn in ipairs(hooks) do fn() end
end

-- Restores the held copies' roll-offs; the one that was reading rolls reads them again, marked
-- interrupted.
ns.On("ADDON_LOADED", function(addon)
  if addon ~= ns.name then return end
  local db = ns.Session.saved
  if type(db.rolls) ~= "table" then db.rolls = {} end
  saved = db.rolls
  calls = tonumber(saved.calls) or 0
  for id, off in pairs(type(saved.offs) == "table" and saved.offs or {}) do offs[id] = off end
  local off = saved.current and offs[saved.current]
  if not (off and not off.over) then return end
  -- One whose copy has left the list, gone or awarded since, is over (#379). An unresolved copy needs
  -- the bags, read later: the drops' check at login ends it then if its copy has gone.
  local drop = ns.Drops.Get(off.drop)
  local state = drop and not drop.key and drop.state
  if state == "held" or state == "taken" or state == "unresolved" then
    current, off.interrupted = off, true
  else
    off.over = true
  end
end)

-- Tells the loot master, at login or /reload, about a roll-off that carried on.
ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  if not (isLogin or isReload) or not (current and current.interrupted) or current.over then return end
  ns.Print("the roll-off for " .. current.link .. " carries on with the rolls counted before you"
    .. " reloaded or logged out. Rolls made in between may be missing: call it again if anyone's is.")
end)

-- Whether practice mode is on (#17): the calls then start with "[Practice] ".
function Rolls.IsPractice() return ns.Practice() end

local function contains(list, name)
  for _, n in ipairs(list) do
    if bare(n) == bare(name) then return true end
  end
  return false
end

-- "A", "A and B", "A, B and C".
local function joined(names)
  if #names <= 1 then return names[1] or "" end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- Builds a line that fits the game's limit: build(namesText) gets the names that fit, and "and N
-- more" after them when some don't. Returns the line, or nil when not even no names fit.
local function fit(names, build)
  local prefix = Rolls.IsPractice() and "[Practice] " or ""
  for shown = #names, 0, -1 do
    local text
    if shown == #names then
      text = joined(names)
    elseif shown > 0 then
      text = table.concat(names, ", ", 1, shown) .. " and " .. (#names - shown) .. " more"
    else
      text = #names .. " players"
    end
    local line = prefix .. build(text)
    if #line <= LINE_LIMIT then return line end
  end
end

-- The raid warning when the player may post one, else raid chat (party chat outside a raid).
local function post(line)
  local channel = "PARTY"
  if IsInRaid() then
    local rights = UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
    channel = rights and "RAID_WARNING" or "RAID"
  end
  C_ChatInfo.SendChatMessage(line, channel)
  return channel
end

-- Starts reading rolls for a call just posted: off is the new roll-off, everyone the names a
-- hidden open roll lists. Rolls typed before it are listed as such.
local function begin(off, everyone)
  calls = calls + 1
  off.round, off.call, off.counted, off.ignored, off.passed, off.hidden = 1, calls, {}, {}, {}, false
  off.voided = {}
  off.at = time()
  off.everyone = everyone
  for _, e in ipairs(early) do
    off.ignored[#off.ignored + 1] = { name = e.name, roll = e.roll, reason = REASON_EARLY }
  end
  early = {}
  offs[off.key] = off
  current = off
  changed()
  return Rolls.Result(off.key)
end

function Rolls.CallLine(link, kind, names)
  if kind == "open" then
    return fit({}, function()
      return "Open roll for " .. link .. ": /roll for main spec, /roll 99 for off spec"
    end)
  end
  return fit(names, function(text)
    return "Roll for " .. link .. ": " .. text .. " (" .. MODE_WORDS[kind] .. ")"
  end)
end

-- The officer clicked a row's Call roll or Call open roll: posts the call and starts reading
-- rolls for it. slot and item are what the clicked button showed. forKey is a not confirmed award's
-- key, for its give-else list's Call open roll (#118): an open roll for the row of that award, its
-- result marked with forKey. open: an open roll whatever the reserves say (the loot list's Start an open
-- roll instead, #298). Returns the roll-off's result (see Rolls.Result), or nil and why: "fight"
-- (chat is locked), "not ready", "changed", "not a roll", "another roll" (another row's roll-off is
-- still reading: End it first, or wait for its hand-out) or "line too long".
function Rolls.Start(slot, item, forKey, open)
  if ns.Popup.ChatLocked() then return nil, "fight" end
  local model = ns.Popup.Build()
  local row
  for _, r in ipairs(model and model.rows or {}) do
    if r.slot == slot then row = r end
  end
  if not row then return nil, "not ready" end
  -- Rolls can't be told apart by item, so one roll-off reads at a time (the same row may call again).
  local busy = reading()
  if busy and busy.key ~= keyOf(slot, item) then return nil, "another roll" end
  if row.item ~= item then return nil, "changed" end
  local nc = row.notConfirmed
  if forKey then
    if not (nc and nc.key == forKey) then return nil, "changed" end
  elseif nc or (not open and row.action ~= "roll" and row.action ~= "openroll") then
    return nil, "not a roll"
  end
  local kind = (forKey or open or row.action == "openroll") and "open" or row.mode
  local eligible
  if kind ~= "open" then
    eligible = {}
    for i, name in ipairs(row.contenders) do eligible[i] = name end
  end
  local line = Rolls.CallLine(row.link, kind, eligible)
  if not line then return nil, "line too long" end
  post(line)
  local off = { slot = slot, item = item, link = row.link, kind = kind, eligible = eligible,
    key = keyOf(slot, item), forKey = forKey, guid = (ns.LootWindow.SourceInfo(slot)) }
  local everyone
  if kind == "open" then
    everyone = {}
    for i = 1, 40 do
      local name = ns.LootWindow.Candidate(slot, i)
      if not name then break end
      everyone[#everyone + 1] = name
    end
  end
  return begin(off, everyone)
end

-- The loot master calls a roll-off for a held copy (#242, for the loot list, #298): its drop's id,
-- and open to call an open roll whatever the reserves say. The copy's answer is the loot list's
-- (Loot.Rows). Returns the result, or nil and why: "fight", "not ready" (no such copy waiting for
-- an award, or the add-on can't tell its copies apart), "not a roll" (one winner: award it),
-- "another roll" or "line too long".
function Rolls.StartCopy(id, open)
  if ns.Popup.ChatLocked() then return nil, "fight" end
  local row
  for _, r in ipairs(ns.Loot.Rows()) do
    if r.drop == id then row = r end
  end
  if not row or row.unresolved then return nil, "not ready" end
  local busy = reading()
  if busy and busy.key ~= id then return nil, "another roll" end
  local kind = (open or row.kind == "open") and "open" or (row.kind == "hrroll" and "hr")
    or (row.kind == "srroll" and "sr") or nil
  if not kind then return nil, "not a roll" end
  local eligible
  if kind ~= "open" then
    eligible = {}
    for i, name in ipairs(row.names) do eligible[i] = name end
  end
  local link = row.link or select(2, ns.GetItemInfo(row.item)) or ("item " .. row.item)
  local line = Rolls.CallLine(link, kind, eligible)
  if not line then return nil, "line too long" end
  post(line)
  return begin({ drop = id, item = row.item, link = link, kind = kind, eligible = eligible, key = id },
    kind == "open" and ns.Popup.Roster() or nil)
end

-- An open roll's main spec roll (1-100) beats every off spec one (1-99); a roll counted without a
-- spec (an HR or SR roll-off, or a re-roll within a group) ranks as main spec.
local function rank(r) return r.spec == "OS" and 0 or 1 end

-- The tie, if any: the names that share the highest counted roll in the top group (two or more), that
-- roll, and the group's spec.
local function topOf(off)
  local best, names, group = 0, {}, nil
  for _, r in ipairs(off.counted) do
    local higher = group == nil or rank(r) > group or (rank(r) == group and r.roll > best)
    if higher then best, names, group = r.roll, { r.name }, rank(r)
    elseif rank(r) == group and r.roll == best then names[#names + 1] = r.name end
  end
  return best, names, group and (group == 0 and "OS" or "MS") or nil
end

-- The tie line a re-roll posts, with the roll-off and the tied names, or nil and why: "no roll-off",
-- "no tie" or "line too long". Chat lock is not checked.
local function tieLine(slot, item)
  local off = offs[keyOf(slot, item)]
  if not off then return nil, "no roll-off" end
  local _, tied = topOf(off)
  if off.hidden or #tied < 2 then return nil, "no tie" end
  local line = fit(tied, function(text) return "Tie for " .. off.link .. ": " .. text .. ", roll again" end)
  if not line then return nil, "line too long" end
  return line, off, tied
end

-- The line Rolls.Reroll would post now, or nil and why (as tieLine).
function Rolls.RerollLine(slot, item)
  local line, why = tieLine(slot, item)
  if not line then return nil, why end
  return line
end

-- The officer re-rolls a tie: posts the tie line and counts only the tied players' new rolls.
-- Returns the result, or nil and why: "fight", "no roll-off", "no tie", "line too long".
function Rolls.Reroll(slot, item)
  if ns.Popup.ChatLocked() then return nil, "fight" end
  local line, off, tied = tieLine(slot, item)
  if not line then return nil, off end
  post(line)
  calls = calls + 1
  local _, _, group = topOf(off)
  off.tieSpec = group
  off.round, off.counted, off.eligible, off.tiedOnly = off.round + 1, {}, tied, true
  off.voided = {}
  off.over, off.call, off.passed, off.interrupted = false, calls, {}, nil
  off.at = time()
  current = off
  changed()
  return Rolls.Result(slot, item)
end

-- The key of the roll-off now reading rolls (a drop's id, or the old pop-up's slot and item), or nil.
function Rolls.Reading()
  if current and not current.over and orphaned(current) then return nil end
  return current and not current.over and current.key or nil
end

-- A roll-off's data for the screens: { slot or drop (its copy), item, link, kind ("hr", "sr" or
-- "open"), round, call (its number this session: a new one for each call and re-roll), at (when it
-- was called or last re-rolled, the clock's seconds), over (it no
-- longer reads rolls), entries (each: name, roll or nil while waiting, passed; for an open roll, the
-- players who rolled), rolled, total (nil for an open roll), passed (the names that passed this call),
-- ignored (each: name, roll, reason; a roll the loot master voided is here too), voided (the names
-- whose latest roll was voided and who have no counted one: their entries carry voided and the voided
-- roll), winner (the highest roll, main spec before off spec on an open
-- roll, whose entries carry spec "MS" or "OS" and which gives topSpec, the winning group; nil on a tie
-- or when hidden), tie
-- (the tied names, or nil), hidden (a roll arrived hidden: pick from entries), forKey (the not
-- confirmed award it was called for, or nil), interrupted (it carried on after a /reload or logout
-- since its call: rolls made in between may be missing) }, or nil.
function Rolls.Result(slot, item)
  local off = offs[keyOf(slot, item)]
  if not off then return nil end
  local result = { slot = off.slot, drop = off.drop, item = off.item, link = off.link, kind = off.kind,
    round = off.round, call = off.call, at = off.at, over = off.over == true, entries = {},
    rolled = #off.counted, ignored = {}, passed = {}, hidden = off.hidden, forKey = off.forKey,
    interrupted = off.interrupted == true, voided = {} }
  for _, name in ipairs(off.passed) do result.passed[#result.passed + 1] = name end
  for i, e in ipairs(off.ignored) do result.ignored[i] = e end
  local byName, specOf, voidedOf = {}, {}, {}
  for _, r in ipairs(off.counted) do
    byName[bare(r.name)] = r.roll
    specOf[bare(r.name)] = r.spec
  end
  for _, r in ipairs(off.voided or {}) do
    result.ignored[#result.ignored + 1] = { name = r.name, roll = r.roll, reason = REASON_VOIDED }
    if not byName[bare(r.name)] then
      voidedOf[bare(r.name)] = r
      result.voided[#result.voided + 1] = r.name
    end
  end
  local names = off.eligible
  if not names then
    names = {}
    if off.hidden then
      for _, n in ipairs(off.everyone) do names[#names + 1] = n end
    else
      for _, r in ipairs(off.counted) do names[#names + 1] = r.name end
      for _, r in ipairs(off.voided or {}) do
        if voidedOf[bare(r.name)] == r then names[#names + 1] = r.name end
      end
    end
  end
  for _, name in ipairs(names) do
    local v = voidedOf[bare(name)]
    result.entries[#result.entries + 1] = { name = name, roll = byName[bare(name)] or (v and v.roll),
      spec = specOf[bare(name)] or (v and v.spec), passed = contains(off.passed, name) or nil,
      voided = v and true or nil }
  end
  if off.eligible then result.total = #off.eligible end
  if not off.hidden then
    local top, tied, group = topOf(off)
    if #tied == 1 then result.winner = tied[1]
    elseif #tied > 1 then result.tie = tied end
    result.top = top > 0 and top or nil
    if off.kind == "open" then result.topSpec = group end
  end
  return result
end

-- The roll the player counted in this item's roll-off, or nil (no roll-off was read for it, or they
-- didn't roll). For the question after a hand-out from the game's own menu.
function Rolls.RollOf(item, name)
  for _, off in pairs(offs) do
    if off.item == item then
      for _, r in ipairs(off.counted) do
        if bare(r.name) == bare(name) then return r.roll end
      end
    end
  end
end

-- A player passes on a held copy's roll-off, named by its drop's id (an X the loot session accepted,
-- or the loot master's own Pass): they are marked passed on its current call, and a roll they make
-- after it still counts. Returns true, or nil and why: "no roll-off" (none, or it is over) or "not
-- in it" (an eligible list that doesn't name them).
function Rolls.Pass(id, name)
  local off = offs[id]
  if not off or off.over then return nil, "no roll-off" end
  if off.eligible and not contains(off.eligible, name) then return nil, "not in it" end
  if not contains(off.passed, name) then off.passed[#off.passed + 1] = bare(name) end
  changed()
  return true
end

-- The loot master does not count one player's roll in a held copy's or a slot's roll-off (its key, as
-- off.key: a drop's id, or "slot:item"): the roll moves to the voided list, so it is left out of the
-- winner, the tie and the top roll, and the player may roll again. Returns true, or nil and why: "no
-- roll-off", "awarded" (it is over, or its copy is no longer waiting), "hidden" (the rolls are typed
-- in) or "no roll" (nothing counted for them).
function Rolls.Void(key, name)
  local off = offs[key]
  if not off then return nil, "no roll-off" end
  if off.over or orphaned(off) then return nil, "awarded" end
  if off.hidden then return nil, "hidden" end
  for i, r in ipairs(off.counted) do
    if bare(r.name) == bare(name) then
      table.remove(off.counted, i)
      off.voided = off.voided or {}
      for j, v in ipairs(off.voided) do
        if bare(v.name) == bare(name) then table.remove(off.voided, j) break end
      end
      off.voided[#off.voided + 1] = r
      changed()
      return true
    end
  end
  return nil, "no roll"
end

-- Counts a voided roll again. Returns true, or nil and why: "no roll-off", "awarded", "no roll" (none
-- voided for them) or "already counted" (they have another counted roll).
function Rolls.Unvoid(key, name)
  local off = offs[key]
  if not off then return nil, "no roll-off" end
  if off.over or orphaned(off) then return nil, "awarded" end
  for _, r in ipairs(off.counted) do
    if bare(r.name) == bare(name) then return nil, "already counted" end
  end
  for i, v in ipairs(off.voided or {}) do
    if bare(v.name) == bare(name) then
      table.remove(off.voided, i)
      off.counted[#off.counted + 1] = v
      changed()
      return true
    end
  end
  return nil, "no roll"
end

-- The officer is done with a row's roll-off (the item went another way): it stops reading rolls and
-- the next call may start. Its result stays readable until its item leaves the loot window (a held
-- copy's, for this session).
function Rolls.End(slot, item)
  local off = offs[keyOf(slot, item)]
  if off and not off.over then
    off.over = true
    changed()
  end
end

local function handleRoll(text)
  if issecretvalue and issecretvalue(text) then
    -- A hidden system message may be a roll: the officer has to read it in the chat window.
    if current and not current.over and not current.hidden then
      current.hidden = true
      changed()
    end
    return
  end
  if type(text) ~= "string" then return end
  local name, roll, low, high = text:match("^(.-) rolls (%d+) %((%d+)%-(%d+)%)$")
  if not name then return end
  roll = tonumber(roll)
  local off = current
  if not off or off.over then
    early[#early + 1] = { name = name, roll = roll }
    if #early > EARLY_LIMIT then table.remove(early, 1) end
    return
  end
  local reason
  low, high = tonumber(low), tonumber(high)
  -- An open roll takes main spec (1-100) and off spec (1-99); a re-roll's group rolls either way and
  -- stays in its group. Whether the game prints "(1-99)" for RandomRoll(1, 99) is not checked in WoW
  -- Forever (#383).
  local open = off.kind == "open"
  local spec
  if open then spec = high == 99 and "OS" or "MS" end
  if low ~= 1 or not (high == 100 or (open and high == 99)) then
    reason = open and REASON_RANGE_OPEN or REASON_RANGE
  elseif off.eligible and not contains(off.eligible, name) then
    reason = off.tiedOnly and REASON_NOT_TIED or REASON_NOT_ELIGIBLE
  else
    for _, r in ipairs(off.counted) do
      if bare(r.name) == bare(name) then reason = REASON_SECOND end
    end
  end
  if reason then
    off.ignored[#off.ignored + 1] = { name = name, roll = roll, reason = reason }
  else
    off.counted[#off.counted + 1] = { name = name, roll = roll, spec = open and (off.tieSpec or spec) or nil }
  end
  changed()
end

ns.On("CHAT_MSG_SYSTEM", handleRoll)

-- A hand-out the game confirmed, gave up on or confirmed late, ends the roll-off for that slot:
-- later rolls are for the next one.
local function handedOut(attempt)
  if current and current.slot == attempt.slot then Rolls.End(current.key) end
end
ns.Tracking.On("confirmed", handedOut)
ns.Tracking.On("unconfirmed", handedOut)
ns.Tracking.On("late", handedOut)

-- A hand-out from the game's own loot menu ends the roll-off of its item too: the rolls stay readable
-- for the question about it (Rolls.RollOf), but the next call may start.
ns.Tracking.On("outside", function(info)
  local item = info.link and tonumber(info.link:match("item:(%d+)"))
  for _, off in pairs(offs) do
    if off.slot and off.item == item then Rolls.End(off.key) end
  end
end)

-- A held copy's roll-off ends once the copy is no longer listed waiting for an award: awarded, gone,
-- put back on the corpse, or unresolved with no copy of it left in the bags (#379). The next call may
-- start.
ns.Drops.OnChange(function()
  for id, off in pairs(offs) do
    if not off.over and orphaned(off) then Rolls.End(id) end
  end
end)

-- Closing the loot window doesn't end a roll-off: rolls are still counted while it is shut, and
-- reopening the corpse's loot brings the roll-off back at the slot its item sits in now (matched by
-- item and loot source). A roll-off whose item isn't there any more (handed out, or another corpse's
-- loot) ends, and when none is left the early rolls go too. A Test drop's window takes its roll-offs
-- with it.
local windowIsTest = false

ns.On("LOOT_OPENED", function()
  windowIsTest = ns.LootWindow.fake ~= nil
  local old, kept = {}, {}
  for key, off in pairs(offs) do
    if off.slot then
      old[#old + 1] = { slot = off.slot, item = off.item, guid = off.guid, off = off }
    else
      kept[key] = off -- a held copy's: not in the window
    end
  end
  table.sort(old, function(a, b) return a.slot < b.slot end)
  local moved = ns.Popup.MatchSlots(old, ns.Popup.LootItems(), ns.Popup.previousWindow)
  offs = kept
  for i, o in ipairs(old) do
    local off = o.off
    if moved[i] then
      off.slot = moved[i]
      off.key = keyOf(off.slot, off.item)
      offs[off.key] = off
    elseif current == off then
      current = nil
    end
  end
  if not next(offs) then early = {} end
end)

ns.On("LOOT_CLOSED", function()
  if not windowIsTest then return end
  for key, off in pairs(offs) do
    if off.slot then offs[key] = nil end
  end
  if current and current.slot then current = nil end
  early = {}
end)
