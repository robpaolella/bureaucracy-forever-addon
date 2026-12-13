-- TakeAll: at a boss kill, every drop goes into the loot master's own bags in one step (#222; plan
-- #206, Q4), so the window can be closed and the awards made later. Each qualifying slot (at or above
-- the loot threshold) is recorded as a drop (Drops.Record), given to the loot master through
-- Tracking.Give, and taken (Drops.Take) as it is given, so the bags are read before its copy can
-- arrive; a failed give puts it back (Drops.Untake). The bag check makes a taken drop held.
-- The loot panel's button (Loot.RefreshTake, #297) calls TakeAll.Run. Taking by itself on opening a
-- corpse (TakeAll.Auto) and opening the add-on's window after a run (TakeAll.OpenAfter) are each on
-- unless set to false in the saved data; TakeAll.Result is the latest run's note for the Loot section.
--
-- Gives are made one at a time: the game's failure messages (UI_ERROR_MESSAGE) name no slot, so
-- each is read as the answer to the give in flight. A failed item stays on the corpse, its drop
-- goes back on the corpse in its record, and Run can be tried again.
--
-- Assumptions (Robert, 2026-12-11, #222: BF Probe v7 part two passes; not yet checked for WoW Forever).
-- Each is named "ASSUMPTION" where the code relies on it:
-- 1. (probe steps 13a, 13b) GiveMasterLoot to the loot master's own candidate index works from a
--    click and by itself on LOOT_OPENED. Fallback if not: the button alone, then the fallback by hand
--    (looted items that reach the bags become held records), which is built here too.
-- 2. (steps 15a to 15c) A failed give arrives as UI_ERROR_MESSAGE(code, text). The texts are matched
--    to the game's own named strings (ERROR_NAMES) where the client has them; any other text is shown
--    as the game's words with the item. No text is invented.
local _, ns = ...

local TakeAll = {}
ns.TakeAll = TakeAll

local MAX_CANDIDATES = 40

-- The game's named error strings and the reason each gives. A name the client lacks is skipped.
-- ASSUMPTION 2: a failed give's text is one of these (or arrives as other words).
local ERROR_NAMES = {
  { reason = "bags full", names = { "ERR_INV_FULL", "ERR_LOOT_MASTER_INV_FULL" } },
  { reason = "unique item already held", names = { "ERR_ITEM_MAX_COUNT", "ERR_LOOT_MASTER_UNIQUE_ITEM" } },
  { reason = "couldn't assign", names = { "ERR_LOOT_CANT_LOOT_THAT_NOW", "ERR_LOOT_MASTER_ERROR" } },
}

-- The reason in words for a failure text: a known one's, else the game's own words.
local function reasonFor(text)
  if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return "the game refused" end
  for _, group in ipairs(ERROR_NAMES) do
    for _, name in ipairs(group.names) do
      if type(_G[name]) == "string" and _G[name] == text then return group.reason end
    end
  end
  return text
end

-- Refusal texts, by reason, for the officer.
local REFUSALS = {
  quiet = "this isn't a guild run.",
  ["boss fight"] = "a boss fight is on.",
  ["no master loot"] = "master loot is off.",
  ["not loot master"] = "you aren't the loot master.",
  nothing = "there is nothing to take.",
  busy = "Take all is already running.",
  changed = "the loot window changed.",
}
TakeAll.REFUSALS = REFUSALS

local current -- the run in progress
local last    -- the latest run, finished or not
local runs = {} -- every run with an item still waiting for the game's answer, and the latest

-- Whether a boss fight is on: the Encounter limit, or the chat lockdown that comes with it. Shared
-- with Reload's safe-moment check.
local function inBossFight()
  local active = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
  local types = Enum and Enum.AddOnRestrictionType
  if active and types and types.Encounter ~= nil then
    local ok, on = pcall(active, types.Encounter)
    if ok and on then return true end
  end
  return ns.Popup.ChatLocked()
end
TakeAll.InBossFight = inBossFight

-- Why Take all can't run now, or nil. Order: guild run, boss fight, master loot, loot master. A
-- Test drop (practice) has no raid or loot method, so only the boss fight applies.
local function refusal()
  local test = ns.LootWindow.fake ~= nil
  if ns.Selection.IsQuiet() and not test then return "quiet" end
  if inBossFight() then return "boss fight" end
  if test then return nil end
  local method = C_PartyInfo and C_PartyInfo.GetLootMethod and C_PartyInfo.GetLootMethod()
  if method ~= "master" and not (Enum and Enum.LootMethod and method == Enum.LootMethod.Masterlooter) then
    return "no master loot"
  end
  if not ns.Popup.IsLootMaster() then return "not loot master" end
end

local function itemId(link) return link and tonumber(link:match("item:(%d+)")) end

-- The window's qualifying slots, in order: { slot, item, link, corpse, index } (index: which copy of
-- the item on that corpse this slot is). A copy already taken keeps its record, so a slot takes the
-- first index with no drop yet or one still on the corpse, each used once.
local function slots()
  local list, used, threshold = {}, {}, ns.LootWindow.Threshold() or 0
  local taken = {}
  for _, d in ipairs(ns.Drops.List()) do
    if d.state ~= "corpse" then taken[tostring(d.corpse) .. ":" .. d.item .. ":" .. d.index] = true end
  end
  for slot = 1, ns.LootWindow.NumItems() do
    local link = ns.LootWindow.SlotLink(slot)
    local item = itemId(link)
    local quality = select(5, ns.LootWindow.SlotInfo(slot))
    if item and quality and quality >= threshold then
      local corpse = (ns.LootWindow.SourceInfo(slot))
      local key, index = tostring(corpse) .. ":" .. item .. ":", 1
      while taken[key .. index] or used[key .. index] do index = index + 1 end
      used[key .. index] = true
      list[#list + 1] = { slot = slot, item = item, link = link, corpse = corpse, index = index }
    end
  end
  return list
end

-- The index of the player in the slot's candidates (the loot master gives to themself), or nil. A
-- Test drop's made-up list may not hold the player: its first name stands in.
local function selfIndex(slot)
  local first
  for i = 1, MAX_CANDIDATES do
    local name = ns.LootWindow.Candidate(slot, i)
    if not name then break end
    first = first or i
    if ns.IsPlayer(name) then return i end
  end
  return ns.LootWindow.fake and first or nil
end

local function record(item)
  local id = ns.Drops.Record({ item = item.item, link = item.link, corpse = item.corpse, index = item.index })
  return id
end

-- Settings ------------------------------------------------------------------------------------------

-- Each reads as on unless set to false. A change redraws the panel and the Loot section.
function TakeAll.Auto() return ns.db.takeAllAuto ~= false end
function TakeAll.OpenAfter() return ns.db.takeAllOpen ~= false end
function TakeAll.SetAuto(on)
  ns.db.takeAllAuto = on and true or false
  ns.Window.Refresh()
end
function TakeAll.SetOpenAfter(on) ns.db.takeAllOpen = on and true or false end

-- What a run did ------------------------------------------------------------------------------------

local result  -- the latest run's outcome, for the Loot section's note and the panel
local windowOpen -- the game's loot window is open (it can be open and empty)
local skipped -- a boss fight kept Take all by itself from running on the open corpse

-- A failure's reason as the note says it, after "still on the corpse:".
local REASON_NOTE = {
  ["bags full"] = "your bags are full",
  ["unique item already held"] = "you can't carry more of that item",
  ["couldn't assign"] = "the game wouldn't hand it over",
}
local function bare(why) return (why:gsub("^stopped: ", ""):gsub("%.$", "")) end
local function reasonNote(why) return REASON_NOTE[why] or bare(why) end

local function plural(n, one, many) return n == 1 and one or many end

-- Words joined as "a, b and c".
local function joined(list)
  if #list <= 1 then return list[1] or "" end
  return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- The boss whose corpse the loot window shows, when the raid's boss list names it.
local function bossOfWindow()
  local id = ns.Popup.WindowBoss and ns.Popup.WindowBoss()
  local snapshot = ns.Raids.Get(ns.Selection.Status().activeRaid)
  for _, b in ipairs(snapshot and snapshot.bosses or {}) do
    if id and b.id == id then return b.name end
  end
end

-- The words of a run's outcome: the chat line, the Loot note, and for a failure the panel's caption
-- (short) and the line under it (help). Each reason a copy failed for is said, in order.
function TakeAll.Words(r)
  local from = r.boss and (" from " .. r.boss) or ""
  if r.kind == "done" then
    return { chat = ("Took %d %s%s."):format(r.taken, plural(r.taken, "item", "items"), from),
      note = ("Took %d %s%s. Award them here, or close this window and award them later.")
        :format(r.taken, plural(r.taken, "item", "items"), from) }
  end
  local notes, shorts = {}, {}
  for i, why in ipairs(r.whys) do
    notes[i], shorts[i] = reasonNote(why), bare(why)
  end
  local reason = joined(notes)
  local bags = #r.whys == 1 and r.whys[1] == "bags full"
  local head = ("Took %d of %d %s%s. %d %s still on the corpse: %s."):format(r.taken, r.total,
    plural(r.total, "item", "items"), from, r.left, plural(r.left, "is", "are"), reason)
  return { chat = head, note = head .. (bags and " Make room, then choose Take all again."
      or " Choose Take all again."),
    short = ("%d left: %s"):format(r.left, joined(shorts)),
    help = bags and "Your bags are full. Make room, then Take all again."
      or (reason:gsub("^%l", string.upper) .. ". Then Take all again.") }
end

-- Says how a run went, once, in chat, and keeps it as the Loot section's note; opens the add-on's
-- window on Loot, Drops when it took something and the setting allows.
local function summary(run)
  local taken, left, whys, seen = 0, 0, {}, {}
  for _, it in ipairs(run.items) do
    if it.status == "taken" then
      taken = taken + 1
    else
      left = left + 1
      local why = it.status == "failed" and it.why or "the game didn't answer yet"
      if not seen[why] then
        seen[why] = true
        whys[#whys + 1] = why
      end
    end
  end
  local r = { kind = left == 0 and "done" or "failed", taken = taken, total = #run.items, left = left,
    whys = whys, boss = run.boss, run = run }
  result = r
  local words = TakeAll.Words(r)
  local opens = taken > 0 and TakeAll.OpenAfter()
  ns.Print(words.chat .. (r.kind == "done" and opens and " The window is open to award them." or ""))
  if opens then
    ns.Window.Open("loot")
    ns.Loot.SelectTab("drops")
  end
  ns.Window.Refresh()
end

-- How many of a failed run's copies are still to take: those not taken since, and while a corpse is
-- open, those it still holds.
local function remaining(r)
  local open, used, n = windowOpen, {}, 0
  for _, it in ipairs(r.run.items) do
    if it.status ~= "taken" then
      if not open then
        n = n + 1
      else
        for slot = 1, ns.LootWindow.NumItems() do
          if not used[slot] and ns.LootWindow.SlotLink(slot) == it.link
            and (ns.LootWindow.SourceInfo(slot)) == it.corpse then
            used[slot] = true
            n = n + 1
            break
          end
        end
      end
    end
  end
  return n
end

-- The latest run's outcome to show, or nil: none yet, dismissed with OK, or a failure with no copy
-- left to take (kept for good once it has none). { kind ("done" or "failed"), taken, total, left,
-- whys, boss }; a failure's left is as many as are still to take.
function TakeAll.Result()
  local r = result
  if not r or r.dismissed then return nil end
  if r.kind == "failed" then
    r.left = remaining(r)
    if r.left == 0 then
      r.dismissed = true
      return nil
    end
  end
  return r
end

function TakeAll.Dismiss()
  if result then result.dismissed = true end
  ns.Window.Refresh()
end

-- How many items the open window holds for Take all.
function TakeAll.Count() return #slots() end

-- Whether a boss fight kept Take all by itself from running on the corpse now open.
function TakeAll.Skipped() return skipped == true end

local function finish(run)
  if current == run then current = nil end
  run.done = true
  summary(run)
  if run.onDone then run.onDone(run) end
end

local advance

-- Closes the item in flight. Taken: its drop was taken when the give was made. Failed (why): the drop
-- goes back on the corpse.
local function settle(run, item, status, why)
  if item.status ~= "waiting" then return end
  item.status, item.why = status, why
  if status == "failed" and item.drop then ns.Drops.Untake(item.drop) end
  if run.index == item.n then advance(run) end
end

-- The next give. What allowed the run is checked again first: a boss fight or a change of loot master
-- since the last give stops the rest, each left on the corpse with the reason.
function advance(run)
  if run.done then return end
  run.index = run.index + 1
  local item = run.items[run.index]
  if not item then return finish(run) end
  -- The slot must still hold this item from this corpse: Tracking may settle a give while another
  -- window is opening, before this module hears of it.
  local stop = refusal()
  if not stop and (ns.LootWindow.SlotLink(item.slot) ~= item.link
    or (ns.LootWindow.SourceInfo(item.slot)) ~= item.corpse) then
    stop = "changed"
  end
  if stop then
    for n = run.index, #run.items do
      run.items[n].status, run.items[n].why = "failed", "stopped: " .. REFUSALS[stop]
    end
    return finish(run)
  end
  local index = selfIndex(item.slot)
  if not index then
    item.status, item.why = "failed", "couldn't assign"
    return advance(run)
  end
  -- The drop is taken before the give, so the bags are read before the copy can arrive (it may come
  -- before the slot clears); a failure puts it back.
  if item.drop then ns.Drops.Take(item.drop) end
  -- ASSUMPTION 1: this works from a click and by itself.
  local attempt, why = ns.Tracking.Give(item.slot, index)
  if not attempt then
    if item.drop then ns.Drops.Untake(item.drop) end
    item.status, item.why = "failed", why == "empty" and "already gone from the corpse" or "couldn't assign"
    return advance(run)
  end
  item.attempt, item.status = attempt, "waiting"
end

-- The loot window closed or another opened: slot numbers mean something else now, so the run ends.
-- Items not given yet stay on the corpse; one in flight is settled by its own answer.
local function endRun(reason)
  local run = current
  if not run then return end
  for n = run.index + 1, #run.items do
    run.items[n].status, run.items[n].why = "failed", "stopped: " .. reason
  end
  finish(run)
end

-- Takes every qualifying drop for the loot master. Returns the run: { items = { { slot, link, drop,
-- status ("waiting", "taken" or "failed"), why } }, done }; its onDone(run) is called when it
-- ends. Or nil and why: "quiet", "boss fight", "no master loot", "not loot master", "nothing" or
-- "busy" (text in TakeAll.REFUSALS). Nothing is given on a refusal.
function TakeAll.Run(onDone)
  local why = TakeAll.Refusal()
  if why then return nil, why end
  local list = slots()
  local run = { items = {}, index = 0, onDone = onDone, boss = bossOfWindow() }
  if result then result.dismissed = true end
  skipped = false
  for n, s in ipairs(list) do
    local drop = record(s)
    if drop then ns.Drops.Mark(drop) end -- the bags as they are now, before any copy can arrive
    run.items[n] = { n = n, slot = s.slot, link = s.link, corpse = s.corpse, drop = drop, status = "pending" }
  end
  current, last = run, run
  runs[#runs + 1] = run
  advance(run)
  return run
end

-- Why Take all can't run now (a reason, as Run returns it) and its text for the officer, or nil.
-- The button shows it.
function TakeAll.Refusal()
  local why = current and "busy" or refusal() or (#slots() == 0 and "nothing") or nil
  if why then return why, REFUSALS[why] end
end

function TakeAll.Last() return last end

-- Whether a run is going: given items it hasn't heard the game's answer to, or not given yet.
function TakeAll.Running() return current ~= nil end

-- The run and item whose give this attempt is. A run that ended with a give unanswered is still
-- searched until that give settles; the others are let go.
local function waitingItem(attempt)
  local kept, found, foundItem = {}, nil, nil
  for _, run in ipairs(runs) do
    local open = run == last
    for _, it in ipairs(run.items) do
      if it.attempt == attempt then found, foundItem = run, it end
      if it.status == "waiting" then open = true end
    end
    if open or run == found then kept[#kept + 1] = run end
  end
  runs = kept
  return found, foundItem
end

-- The game's answer to the give in flight: a clear (confirmed), or the end of the wait.
local function arrived(attempt)
  local run, item = waitingItem(attempt)
  if not run then return end
  if item.status == "failed" then
    -- A confirmation after a failure or the wait ran out still means the item is in the bags. The
    -- bags noted before the give are kept (Drops.Untake), so its copy is told apart even if it came first.
    item.status, item.why = "taken", nil
    if item.drop then ns.Drops.Take(item.drop) end
  else
    settle(run, item, "taken")
  end
end
ns.Tracking.On("confirmed", arrived)
ns.Tracking.On("late", arrived)
ns.Tracking.On("unconfirmed", function(attempt)
  local run, item = waitingItem(attempt)
  if run then settle(run, item, "failed", "the game didn't confirm it") end
end)

-- ASSUMPTION 2: a failed give is a UI_ERROR_MESSAGE while one is in flight. A message at any other
-- time is not ours.
ns.On("UI_ERROR_MESSAGE", function(_, text)
  if not current then return end
  local item = current.items[current.index]
  if item and item.status == "waiting" then settle(current, item, "failed", reasonFor(text)) end
end)

-- By hand ------------------------------------------------------------------------------------------

-- The open window's items as the loot master sees them are recorded as drops on the corpse (and the
-- bags noted, Drops.Mark), so an item they loot themself (or that Take all couldn't take) becomes a
-- taken drop and then held. An entry is { id, link, slot, cleared (when its slot cleared), done }.
-- A cleared one outlives its window for Tracking.confirmWait: its loot line and its copy can come
-- after the window closes or another opens.
local entries = {}

local function live(entry)
  if entry.done then return false end
  return entry.open or (entry.cleared ~= nil and GetTime() - entry.cleared <= ns.Tracking.confirmWait)
end

local function keepLive()
  local kept = {}
  for _, e in ipairs(entries) do
    if live(e) then kept[#kept + 1] = e end
  end
  entries = kept
end

local function loot()
  for _, e in ipairs(entries) do e.open = false end
  entries = {}
  if ns.LootWindow.fake or refusal() == "quiet" or not ns.Popup.IsLootMaster() then return end
  for _, s in ipairs(slots()) do
    local id = record(s)
    if id then
      ns.Drops.Mark(id)
      entries[#entries + 1] = { id = id, link = s.link, slot = s.slot, open = true }
    end
  end
end

ns.On("LOOT_OPENED", function()
  windowOpen = true
  endRun("another corpse was opened.")
  -- Cleared entries of the last window stay, to be matched by their late confirmations.
  local lingering = {}
  for _, e in ipairs(entries) do
    if e.cleared and not e.done then
      e.open = false
      lingering[#lingering + 1] = e
    end
  end
  loot()
  for _, e in ipairs(lingering) do entries[#entries + 1] = e end
  -- By itself: when the loot master opens a corpse, outside a boss fight (ASSUMPTION 1), unless
  -- turned off in Settings.
  skipped = false
  if TakeAll.Auto() and not ns.LootWindow.fake and not current then
    local why = refusal()
    if not why then
      TakeAll.Run()
    else
      skipped = why == "boss fight"
    end
  end
end)
ns.On("LOOT_CLOSED", function()
  windowOpen = false
  skipped = false
  endRun("the loot window closed.")
  for _, e in ipairs(entries) do e.open = false end
  keepLive()
end)
ns.On("LOOT_SLOT_CLEARED", function(slot)
  for _, e in ipairs(entries) do
    if e.open and e.slot == slot and not e.cleared then e.cleared = GetTime() end
  end
end)

-- A hand-out from the window leaves with the entry of its item: the one whose slot cleared (the
-- earliest first), else the one in its slot, else the first. Each one takes a different drop of the
-- item (identical copies are separate drops). Taken when it is the loot master's own hand-out to
-- themself, else only retired, so a later copy looted by hand is not matched to it. A hand-out in a
-- Take all run is retired too; its drop is settled above.
local function claim(link, slot, take)
  keepLive()
  local pick
  for _, e in ipairs(entries) do
    if e.link == link then
      local better = not pick
        or (e.cleared and (not pick.cleared or e.cleared < pick.cleared))
        or (not pick.cleared and not e.cleared and e.slot == slot and e.open)
      if better then pick = e end
    end
  end
  if pick then
    pick.done = true
    if take then ns.Drops.Take(pick.id) end
  end
end
ns.Tracking.On("outside", function(info)
  claim(info.link, nil, ns.IsPlayer(info.winner))
end)
for _, name in ipairs({ "confirmed", "late" }) do
  ns.Tracking.On(name, function(attempt)
    claim(attempt.link, attempt.slot, attempt.self and not waitingItem(attempt))
  end)
end
