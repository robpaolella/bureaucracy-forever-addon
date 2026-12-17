-- Loot: the Loot section's sub-tabs and its Drops list (#229), as design B draws them
-- (design/213-loot, revision 1: the drops, unresolved, eligibility-unknown, boss-fight, no-snapshot,
-- officer-view, lm-not-officer, crowded and empty states), built from the toolkit alone. Window
-- builds it into its Loot section (Loot.Build) and redraws it with the window (Loot.Refresh).
-- The list is one row per copy waiting for an award, oldest drop first: every copy the loot master
-- holds (a drop held, being taken, or unresolved and awarded to no one), then, while the game's loot
-- window is open with master loot on, the corpse's copies that no Take all has failed on (those are
-- named by Take all's own notes, #297). Each row's answer comes from the same rules as the pop-up's
-- (Rules.Resolve, a single winner's earlier copies counted as received). Its buttons (#245): Award on a
-- copy with one winner, Pick the copy on one the add-on can't tell apart, Disenchant/bank and More on
-- every copy; only the loot master's are enabled. More's menu (#312) holds Award to someone else, which
-- opens the award menu (the group by who was at the kill, Loot.AwardList), and Leave it for now;
-- Disenchant/bank with no pick remembered opens the same award menu, and the name chosen becomes the
-- raid's pick. A held copy is awarded through the owed ledger (Owed), a corpse copy handed over as the
-- pop-up does (Popup.Give, Popup.GiveDB, Popup.GiveCouncil); each click first posts the lines waiting
-- from a boss fight (Owed.PostWaiting), and a copy with no boss asks for it first. A copy whose answer
-- is a roll-off or an open roll has Start roll-off or Start open roll (#298; More adds Start an open
-- roll instead), one roll-off reading rolls at a time: the row then shows the rolls arriving in an inset
-- (Loot.Roll: called, done, tie, hidden), Award to the highest (or the name picked in the table), Re-roll
-- the tie, Call again and Stop, and rolls the game hid are typed in (Loot.TypeRoll). Practice mode's
-- made-up reserves answer the corpse's copies, and a Test drop's made-up copies are listed like a real
-- loot window's, their awards and roll-offs working as practice. To trade (#230) lists the owed ledger's
-- copies, most urgent first (Loot.TradeRows): the winner, why, and the time left as a word and a colour, with
-- Handed over, Undo and a More menu that gives the copy to someone else (Loot.TradeAct, Loot.ElseList);
-- the pop-up beside the game's trade window (Loot.TradeView, Loot.RefreshTrade) is drawn from
-- Trade.State whether or not the window is open. Awards (#246) lists the selected raid's awards by boss
-- (Loot.AwardsView), with Undo, Not confirmed's three choices, Pick winner and Answer, all greyed for
-- anyone but the loot master. Reserves (#247) lists each player's hard and soft reserves from the
-- selected raid's snapshot (Loot.ReservesView), won items marked, with a player filter.
-- Announce loot (#382) posts the waiting copies to raid chat from one click (Loot.Announce, its lines
-- Loot.AnnounceLines), at most 8 lines, held back 10 seconds after a full post. Add an item (#386),
-- beside it, makes a bag copy the add-on didn't see a held drop (Loot.AddList, Loot.Add, Drops.Adopt).
-- Assumed, not seen in the game: the item name in Archivo Medium 16 (design B's rows), set on a
-- strong text after the fonts have loaded; the menus' widths fit their longest words (not measured).
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local Loot = {}
ns.Loot = Loot

Loot.TABS = { "drops", "trade", "awards", "reserves" }
Loot.TAB_NAMES = { drops = "Drops", trade = "To trade", awards = "Awards", reserves = "Reserves" }

-- The sub-tabs whose builds are still to come show an empty state.
Loot.EMPTY = {
  trade = { "Nothing to trade", "Items you award show here until they're traded." },
  awards = { "No awards yet tonight",
    "Items you award show here with the time, boss, winner and how they won." },
  reserves = { "No raid chosen yet", "Choose the raid in Settings, under Raid sync, to see its reserves." },
  noReserves = { "No reserves in this raid", "Nobody has reserved an item for %s. Load the raid's latest"
    .. " reserves in Settings, under Site connection." },
  notOfficer = { "Nothing to show",
    "%s isn't an officer or Raid Lead, so their drops, awards and trades don't reach your add-on." },
}

-- Design B's notes, in its words.
Loot.FIGHT = { "Boss fight.", "Awards you make now are announced in raid chat when it ends, and items"
  .. " you send to the loot council reach it then. Roll-offs wait for the end of the fight." }
Loot.NO_SNAPSHOT = "No reserves are loaded, so every item is an open roll and awards stay on this"
  .. " computer: they aren't sent to the other officers and Raid Leads or the site. Load the raid's reserves"
  .. " in Settings"
  .. " to send them."
-- Another officer's note over the loot master's drops, in design B's officer-view words (#310).
Loot.VIEWER = "%s is the loot master. You see what they see; only they can award."
Loot.NOT_OFFICER = { "%s is the loot master but isn't an officer or Raid Lead.",
  "Their awards aren't recorded or sent to the site. Ask the raid leader to make an officer or Raid Lead"
    .. " the loot master." }
-- Take all's panel and note when master loot is off, in design B's words (#297).
Loot.BY_HAND = "Master loot is off, so Take all can't run. Loot the items yourself: each shows here once"
  .. " it's in your bags, ready to award."
Loot.TAKE_OFF = "Take all by itself is off in Settings."
Loot.TAKE_ALL, Loot.TAKE_OK = "Take all", "OK"
Loot.UNRESOLVED = "The add-on can't tell the %s copies apart. Pick one."
Loot.PICK = "Pick the copy"
Loot.AWARD, Loot.DB = "Award", "Disenchant/bank"
-- Why a row's button is greyed, and Disenchant/bank's tooltip naming the raid's pick.
Loot.ONLY_LM = "Only the loot master can award."
Loot.ANNOUNCE = "Announce loot"
Loot.ANNOUNCE_NOTHING = "Nothing is waiting for an award."
Loot.ANNOUNCE_QUIET = "This isn't a guild run, so nothing is posted."
Loot.ANNOUNCE_FIGHT = "Chat is hidden in a boss fight. Announce when it ends."
Loot.ANNOUNCE_AGAIN = "Already announced a moment ago."
Loot.ANNOUNCE_PARTIAL = "Posted %d of %d lines: the game refused the rest."
Loot.ANNOUNCE_GAP = 10 -- seconds before the list may be announced again
Loot.ANNOUNCE_LINES = 8 -- most lines one announcement posts
Loot.ANNOUNCE_LIMIT = 255 -- the game's limit for a chat line, in bytes (links count in full)
-- Add an item (#386): a bag copy the add-on didn't see becomes a held drop.
Loot.ADD = "Add an item"
Loot.ADD_PRACTICE = "Not in practice mode: only real drops can be added."
Loot.ADD_QUIET = "This isn't a guild run, so there's no raid to add it to."
Loot.ADD_NO_RAID = "Choose the raid first, in Settings, under Raid sync."
Loot.ADD_FIGHT = "Wait for the boss fight to end."
Loot.ADD_NONE = "Nothing in your bags to add."
Loot.ADD_UNREAD = "Your bags can't be read yet. Try again in a moment."
Loot.ADD_REFUSALS = { already = "That item is already in the list.",
  gone = "That item can't be added now: it has left your bags or can no longer be traded.",
  unread = Loot.ADD_UNREAD, changed = "The raid changed. Add the item again." }
Loot.PICK_FIRST = "Pick which copy it is first."
Loot.DB_TIP = "Award to the raid's disenchant/bank pick, %s."
-- More's menu and the award menu, in design B's words; Disenchant/bank's title is the pop-up's.
Loot.MORE_TIP = "More choices"
Loot.SOMEONE, Loot.LEAVE, Loot.LEAVE_SUB = "Award to someone else", "Leave it for now", "stays in Drops"
Loot.AWARD_TITLE, Loot.AWAY = "Award to: who was at the kill", "not at the kill"
Loot.DB_TITLE = "Disenchant/bank: choose the character to give to."
-- A refused action's note in the row: the pop-up's words for why, else these.
Loot.COULDNT = "It couldn't be done."
Loot.FIGHT_REFUSAL = "Chat is locked in the boss fight. Hand it out when the fight ends."
Loot.GROUP_PILL, Loot.WHICH_PILL = "Group not fully known", "Which copy?"
-- Roll-offs (#298), in design B's words.
Loot.START_ROLL, Loot.START_OPEN, Loot.OPEN_INSTEAD = "Start roll-off", "Start open roll",
  "Start an open roll instead"
Loot.REROLL, Loot.CALL_AGAIN, Loot.STOP = "Re-roll the tie", "Call again", "Stop"
Loot.DONT_COUNT, Loot.COUNT_IT, Loot.NOT_COUNTED = "Don't count", "Count it", "Not counted by you"
Loot.ROLL_FIGHT = "Rolls are hidden in a boss fight. Start it when the fight ends."
Loot.ROLL_FIGHT_AGAIN = "Rolls are hidden in a boss fight. Call it again when the fight ends."
Loot.ROLL_BUSY = "Another roll-off is reading rolls. Finish or stop it first."
Loot.ROLL_NONE = "Nobody has rolled yet."
Loot.ROLL_NONE_TYPED = "Type at least one roll first."
Loot.ROLL_SAME = "Two of the typed rolls are the same. Change one, or call it again."
Loot.ROLL_BAD = "A typed roll must be a whole number from 1 to 100."
Loot.ROLL_HIDDEN = "The boss fight hid these rolls. Type them in as chat showed them."
Loot.ROLL_HINTS = {
  called = "Rolls show as they arrive. You can award before everyone has rolled.",
  done = "Award goes to the highest roll. Pick another name in the table to award them instead.",
  tie = "Re-roll posts a new call for the %s tied players only.",
  hidden = "Chat showed the rolls as hidden in the fight. Type each one in; the highest is chosen. A roll"
    .. " you leave empty counts as not rolled.",
}
Loot.ROLL_HEADINGS = { hr = "Hard reserve roll-off", sr = "Soft reserve roll-off", open = "Open roll" }
Loot.ROLL_PILLS = { called = { "neutral", "Rolling" }, done = { "neutral", "Rolled" },
  tie = { "warn", "Tie" }, hidden = { "warn", "Rolls hidden" } }
Loot.ROLL_REFUSALS = { ["another roll"] = Loot.ROLL_BUSY, ["line too long"] = "The call is too long for a"
  .. " chat line.", ["no tie"] = "Nobody is tied now.", ["no roll-off"] = "That roll-off has ended.",
  ["awarded"] = "That roll-off has ended.", ["already counted"] = "Already has a counted roll.",
  ["hidden"] = "The rolls are hidden: clear the box instead.", ["no roll"] = "There is no roll to change." }
-- Loot council (#233), in design B's words; the waiting and refusal lines aren't drawn there.
Loot.COUNCIL = "Loot council"
Loot.COUNCIL_PRACTICE = "Not in practice mode: nothing is sent to the council."
Loot.COUNCIL_NO_SNAPSHOT = "Needs reserves loaded: the council is chosen with the raid."
Loot.COUNCIL_CORPSE = "Take it first: only items in your bags go to the council."
Loot.COUNCIL_WITH = "With the loot council: %d %s, %d of %d voted."
Loot.COUNCIL_WAITING = "It goes to the loot council when the fight ends."
Loot.COUNCIL_SENDING = "Sending it to the loot council…"
Loot.COUNCIL_NOT_YET = "It isn't ready for the council yet. Try again in a moment."
Loot.ELIGIBILITY = "The game only lets you trade this to someone who was there. If the trade is"
  .. " refused, award it again to someone else."

local CONTENT = Kit.size.window.width - 2 - 2 * Kit.space.padSides
local ROW, SIDES, TOP, LINE1, LINE_GAP, ICON, ICON_GAP, PILL_GAP = 54, 10, 7, 20, 3, 18, 6, 8
local ACTIONS = 360 -- room on the right of a row for its actions
local ACTION_GAP, NOTE_AT, NOTE_BELOW = 6, 48, 8 -- design B's gap between actions; a refusal's note
local BAR, INSET_LEFT, INSET_SIDES, INSET_TOP, INSET_GAP = 3, 40, 12, 10, 8
local NOTE_SIDES, NOTE_TOP, NOTE_GAP, TABS_GAP, COUNT_GAP, HINT_GAP = 12, 8, 14, 14, 6, 10
local ITEM_FONT, ITEM_SIZE = "Archivo-Medium", 16
local MAX_CANDIDATES, MORE_AFTER = 40, 3
-- The inset's table: its header and row heights (a row with a field is taller), its text's inset from the
-- sides and a field's width.
local MINI = { head = 22, row = 28, field = 32, sides = 8, fieldWidth = 52 }

local MORE_WIDTH = 28 -- More: a square with the caret
-- The menus' widths, and the award menu's greatest height (design B's), past which it scrolls.
local MORE_MENU, MORE_MENU_WHY, AWARD_MENU, DB_MENU, AWARD_MOST = 240, 350, 280, 360, 300
local QUALITY = { [2] = "uncommon", [3] = "rare", [4] = "epic" }

local plain = ns.Sync.Plain

local tab = "drops" -- the sub-tab shown, this session
local open = {}     -- row key -> its inset is open
local notes = {}    -- row key -> why its last action was refused, in the row's words

-- Text ---------------------------------------------------------------------------------------

local function hex(name) return "|cff" .. Kit.color[name].hex:sub(2) end
local function rgbHex(rgb)
  return string.format("|cff%02x%02x%02x", rgb[1] * 255 + 0.5, rgb[2] * 255 + 0.5, rgb[3] * 255 + 0.5)
end

-- The letters of a text (UTF-8), so a cut never splits one.
local function letters(words)
  local list = {}
  for letter in words:gmatch("[%z\1-\127\194-\244][\128-\191]*") do list[#list + 1] = letter end
  return list
end

-- A text's words from parts ({ words, colour code or nil }), keeping only the first keep letters.
local function render(parts, keep)
  local out, used = {}, 0
  for _, part in ipairs(parts) do
    local words = part[1]
    if keep then
      local list = letters(words)
      if used + #list > keep then
        words = table.concat(list, "", 1, math.max(keep - used, 0)):gsub("%s+$", "")
      end
      used = used + #list
    end
    if words ~= "" then out[#out + 1] = part[2] and (part[2] .. plain(words) .. "|r") or plain(words) end
    if keep and used >= keep then break end
  end
  return table.concat(out)
end

local function wholeOf(parts)
  local out = {}
  for i, part in ipairs(parts) do out[i] = part[1] end
  return table.concat(out)
end

-- Sets a one-line text from parts, cut with … to fit width; called once the fonts have loaded.
-- Returns false when the text can't be measured yet.
local function fit(text, parts, width)
  text:SetWordWrap(false)
  text:SetText(render(parts))
  text.whole, text.cut = wholeOf(parts), false
  local whole = Kit.Width(text)
  if not whole then return false end
  if whole <= width then return end
  local keep = #letters(text.whole)
  repeat
    keep = keep - 1
    text:SetText(render(parts, keep) .. "…")
  until keep <= 0 or text:GetStringWidth() <= width
  text.cut = true
end

-- A name in its class colour from the roster, as the heading draws it.
local function who(name) return { name, ns.Window.ClassColour(name) } end

-- "A", "A and B", "A, B and C"; past three for a soft reserve roll-off, "A and B and 5 more".
local function nameParts(names, cap)
  local parts = {}
  local shown = names
  if cap and #names > MORE_AFTER then shown = { names[1], names[2] } end
  for i, name in ipairs(shown) do
    if i > 1 then parts[#parts + 1] = { i == #shown and " and " or ", " } end
    parts[#parts + 1] = who(name)
  end
  if #shown < #names then parts[#parts + 1] = { " and " .. (#names - #shown) .. " more" } end
  return parts
end

-- The answer -------------------------------------------------------------------------------------

-- A held copy's council table as the loot master sees it (CouncilTable.View), or nil when it isn't
-- with the loot council (#233).
local function councilOf(row)
  if not row.drop or row.unresolved then return nil end
  local sid, copy, requested = ns.Council.CopyOf(row.drop)
  if not requested then return nil end
  return ns.CouncilTable.View(sid, copy, { actions = true, requested = true })
end
Loot.Council = councilOf

-- A copy's answer as parts: what the rules say, with the winners in their class colours.
function Loot.AnswerParts(row)
  local roll = not row.unresolved and Loot.Roll(row)
  if roll then return roll.parts end
  local council = councilOf(row)
  if council and council.pending then
    return { { ns.Window.InBossFight() and Loot.COUNCIL_WAITING or Loot.COUNCIL_SENDING } }
  elseif council then
    local n = #council.people
    return { { Loot.COUNCIL_WITH:format(n, n == 1 and "wants it" or "want it", council.cast, council.size) } }
  end
  if row.unresolved then
    return { { Loot.UNRESOLVED:format(row.unresolved == 2 and "two" or row.unresolved) } }
  end
  local parts
  if row.kind == "hr" or row.kind == "sr" then
    parts = { { row.kind == "hr" and "Hard reserve: " or "Soft reserve: " }, who(row.names[1]),
      { ". Award?" } }
  elseif row.kind == "hrroll" or row.kind == "srroll" then
    parts = { { row.kind == "hrroll" and "Hard reserve roll-off: " or "Soft reserve roll-off: " } }
    for _, part in ipairs(nameParts(row.names, row.kind == "srroll")) do parts[#parts + 1] = part end
    parts[#parts + 1] = { "." }
  else
    parts = { { "Nobody reserved it. Open roll?" } }
  end
  return parts
end

-- The answer's words, without colours.
function Loot.Answer(row) return wholeOf(Loot.AnswerParts(row)) end

-- The rules' answer for one copy, the same as the pop-up's: earlier holds the winners assumed for
-- the item's earlier copies, counted as received.
local function resolve(row, ctx, earlier, cands)
  local awards = {}
  for _, a in ipairs(ctx.awards) do awards[#awards + 1] = a end
  for _, a in ipairs(earlier) do awards[#awards + 1] = a end
  local args = { item = row.item, reserves = ctx.reserves, awards = awards, roster = ctx.roster,
    candidates = cands }
  -- Practice: the made-up group and reserves stand in for the corpse's, as the pop-up's do.
  local made = row.slot and ns.Practice() and ns.Popup.MadeUp(row.item)
  if made then
    args.reserves, args.roster, args.candidates, cands = { [row.item] = made.holders }, made.roster,
      made.candidates, nil
  end
  if cands then
    for _, name in ipairs(cands) do
      if name == "Unknown" then args.candidates = nil end -- a name not loaded skips nobody
    end
  end
  local resolved = ns.Rules.Resolve(args)
  local mode, names = resolved.mode, {}
  for i, h in ipairs(resolved.contenders) do names[i] = h.char end
  row.names, row.users = names, {}
  for _, h in ipairs(resolved.contenders) do row.users[ns.Rules.Bare(h.char)] = h.user end
  if mode == "hr-single" or (mode == "sr" and #names == 1) then
    row.kind = mode == "sr" and "sr" or "hr"
    row.user = resolved.contenders[1].user
    earlier[#earlier + 1] = { item = row.item, user = resolved.contenders[1].user }
  elseif mode == "hr-multi" then
    row.kind = "hrroll"
  elseif mode == "sr" then
    row.kind = "srroll"
  else
    row.kind = "open"
  end
end

-- What the rules read for a raid: its reserves and awards, or none.
local function context(raidId, roster)
  local snapshot = raidId and ns.Raids.Get(raidId)
  local ctx = { reserves = {}, awards = {}, roster = roster, snapshot = snapshot }
  if snapshot then
    ctx.reserves = snapshot.reserves
    for _, a in ipairs(snapshot.awards) do ctx.awards[#ctx.awards + 1] = a end
    for _, a in ipairs(ns.Raids.Awards(raidId)) do ctx.awards[#ctx.awards + 1] = a end
  end
  return ctx
end

-- Which copies are listed --------------------------------------------------------------------------

local function itemOf(link) return link and tonumber(link:match("item:(%d+)")) end

-- The item's name, quality colour and icon, from what the game knows, else from its link.
local function describe(row, quality)
  local name, _, known, _, _, _, _, _, _, icon = ns.GetItemInfo(row.item)
  row.name = name or (row.link and row.link:match("%[(.-)%]")) or ("Item " .. row.item)
  row.icon = icon
  local q = QUALITY[known or quality or -1]
  local linkColour = row.link and row.link:match("^|c(%x%x%x%x%x%x%x%x)")
  if q then
    row.colour = rgbHex(ns.KitData.QUALITY[q])
  elseif linkColour then
    row.colour = "|c" .. linkColour
  else
    row.colour = hex("fg")
  end
end

-- The bag copies of an item no held or owed drop claims, by its id.
local function unclaimed(item)
  local list = {}
  for _, c in ipairs(ns.Drops.Copies(item) or {}) do
    if not (c.guid and ns.Drops.Find(c.guid)) then list[#list + 1] = c end
  end
  return list
end

-- The held copies waiting for an award: held, being taken, or unresolved and awarded to no one
-- while a copy of its item is in the bags.
local function waits(d)
  return d.state == "held" or d.state == "taken"
    or (d.state == "unresolved" and not d.key and #unclaimed(d.item) > 0)
end
local function held()
  local list = {}
  for _, d in ipairs(ns.Drops.List()) do
    if waits(d) then list[#list + 1] = d end
  end
  return list
end

-- Whether a held copy (its drop's id) is listed waiting for an award (Loot.Rows), where its roll-off
-- can be stopped or awarded (#379).
function Loot.Waiting(id)
  local d = ns.Drops.Get(id)
  return d ~= nil and waits(d)
end

local function masterLootOn()
  if not (C_PartyInfo and C_PartyInfo.GetLootMethod) then return false end
  local method = C_PartyInfo.GetLootMethod()
  return method == "master" or (Enum and Enum.LootMethod and method == Enum.LootMethod.Masterlooter) or false
end

-- How many copies of each corpse's item the latest Take all failed to take.
local function failedTakes()
  local failed = {}
  local run = ns.TakeAll.Last()
  for _, it in ipairs(run and run.items or {}) do
    if it.status == "failed" then
      local key = tostring(it.corpse) .. ";" .. tostring(it.link)
      failed[key] = (failed[key] or 0) + 1
    end
  end
  return failed
end

-- The open loot window's copies to list: at or above the threshold, with master loot on, on a guild
-- run, none of a give in flight, none a Take all failed to take. { slot, item, link, quality, source
-- (the corpse), cands }.
local function corpse()
  local list = {}
  local fake = ns.LootWindow.fake ~= nil
  if not fake and (not masterLootOn() or ns.Selection.IsQuiet()) then return list end
  local giving = {}
  for _, a in ipairs(ns.Tracking.Pending()) do
    if a.status == "pending" and not a.windowClosed then giving[a.slot] = true end
  end
  local failed, threshold = failedTakes(), ns.LootWindow.Threshold() or 0
  for slot = 1, ns.LootWindow.NumItems() do
    local link = ns.LootWindow.SlotLink(slot)
    local item = itemOf(link)
    local quality = select(5, ns.LootWindow.SlotInfo(slot))
    if item and quality and quality >= threshold and not giving[slot] then
      local source = ns.LootWindow.SourceInfo(slot)
      local key = tostring(source) .. ";" .. link
      if (failed[key] or 0) > 0 then
        failed[key] = failed[key] - 1
      else
        local cands = {}
        for i = 1, MAX_CANDIDATES do
          local name = ns.LootWindow.Candidate(slot, i)
          if not name then break end
          cands[#cands + 1] = name
        end
        list[#list + 1] = { slot = slot, item = item, link = link, quality = quality, source = source,
          cands = #cands > 0 and cands or nil }
      end
    end
  end
  return list
end

-- The boss's name in the drop's raid, or nil.
local function bossName(drop)
  local snapshot = drop.raid and ns.Raids.Get(drop.raid)
  for _, b in ipairs(snapshot and snapshot.bosses or {}) do
    if b.id == drop.boss then return b.name end
  end
end

-- Every copy waiting for an award, oldest drop first, as rows: { key, item, link, name, colour, icon,
-- kind ("hr", "sr", "hrroll", "srroll" or "open"), names, user (a single winner's), copy ("Copy 1 of
-- 2"), index (its copy number), raid, boss (a held copy's, when known), drop (its record's id) or slot
-- (on the corpse), unresolved (how many copies the add-on can't tell apart), group ({ boss, recorded,
-- size } when the group at its kill isn't fully known) }.
function Loot.Rows()
  local roster = ns.Popup.Roster()
  local contexts, earlier, rows = {}, {}, {}
  local function ctxOf(raidId)
    local key = raidId or false
    contexts[key] = contexts[key] or context(raidId, roster)
    return contexts[key]
  end
  local later = {}
  local function add(row, raidId, cands)
    rows[#rows + 1] = row
    later[#later + 1] = { row, raidId, cands, n = #rows }
  end
  for _, d in ipairs(held()) do
    local row = { key = d.id, drop = d.id, item = d.item, link = d.link, raid = d.raid, boss = d.boss }
    describe(row)
    if d.state == "unresolved" then row.unresolved = math.max(#unclaimed(d.item), 2) end
    local group = ns.Drops.Group(d.id)
    if group and not group.complete then
      local recorded = 0
      for _, name in ipairs(group.names) do
        if name:find(" ", 1, true) then recorded = recorded + 1 end
      end
      row.group = { boss = bossName(d), recorded = recorded, size = group.size }
    end
    add(row, d.raid)
  end
  -- A Test drop ignores the raid selection, as the pop-up did.
  local raidId = not ns.LootWindow.fake and ns.Selection.Status().activeRaid or nil
  for _, c in ipairs(corpse()) do
    local row = { key = "slot:" .. c.slot .. ":" .. tostring(c.source) .. ":" .. c.link, slot = c.slot,
      item = c.item, link = c.link, raid = raidId }
    describe(row, c.quality)
    add(row, raidId, c.cands)
  end
  -- The corpse's copies are answered first, as the pop-up answers them, so the hand-out it makes is
  -- the one the row shows; the held copies then go to the holders left (#245 review).
  table.sort(later, function(a, b)
    if (a[1].slot ~= nil) ~= (b[1].slot ~= nil) then return a[1].slot ~= nil end
    return a.n < b.n
  end)
  for _, entry in ipairs(later) do
    local row, raid = entry[1], entry[2]
    local ek = tostring(raid) .. ";" .. row.item
    earlier[ek] = earlier[ek] or {}
    resolve(row, ctxOf(raid), earlier[ek], entry[3])
  end
  local total, seen = {}, {}
  for _, row in ipairs(rows) do total[row.item] = (total[row.item] or 0) + 1 end
  for _, row in ipairs(rows) do
    if total[row.item] > 1 then
      seen[row.item] = (seen[row.item] or 0) + 1
      row.index = seen[row.item]
      row.copy = string.format("Copy %d of %d", row.index, total[row.item])
    end
  end
  return rows
end

-- Another officer's list (#310): the game-named loot master's live sessions' copies not yet awarded,
-- from the B listings the session store holds, answered as the loot master's own list words it (never
-- resolved again from this officer's reserves). Rows as Loot.Rows gives them, with no drop or slot:
-- { key, viewer (true), item, name, colour, icon, kind, names, copy, index, boss, sid, copyOf (the
-- session copy) }.
local KINDS = { HR = { "hr", "hrroll" }, SR = { "sr", "srroll" } }

function Loot.ViewerRows()
  local owner = ns.Roles.LootMaster()
  local rows = {}
  if not owner or ns.IsPlayer(owner) then return rows end
  local sessions = {}
  for _, session in ipairs(ns.Session.View()) do
    if session.owner == owner and not session.ended then sessions[#sessions + 1] = session end
  end
  table.sort(sessions, function(a, b)
    if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) < (b.at or 0) end
    return a.sid < b.sid
  end)
  for _, session in ipairs(sessions) do
    for _, entry in ipairs(session.copies) do
      local stage, listing = entry.stage, entry.listing
      if not (stage and stage.kind == "R" and stage.outcome == "A") then
        local pair = KINDS[listing.answer]
        local row = { key = table.concat({ owner, session.sid, entry.copy }, ";"), item = listing.item,
          viewer = true, boss = listing.boss, names = listing.names, copyOf = entry.copy, sid = session.sid,
          kind = pair and (#listing.names == 1 and pair[1] or pair[2]) or "open" }
        describe(row)
        rows[#rows + 1] = row
      end
    end
  end
  local total, seen = {}, {}
  for _, row in ipairs(rows) do total[row.item] = (total[row.item] or 0) + 1 end
  for _, row in ipairs(rows) do
    if total[row.item] > 1 then
      seen[row.item] = (seen[row.item] or 0) + 1
      row.index = seen[row.item]
      row.copy = string.format("Copy %d of %d", row.index, total[row.item])
    end
  end
  return rows
end

-- What Loot shows ------------------------------------------------------------------------------

-- The Loot section's state now: { lists (the loot master's list and sub-tabs show), master (the
-- loot master's name), lootMaster (the player is), notOfficer (another loot master who isn't an
-- officer), viewer (another officer's view), noSnapshot (the loot master with no reserves), fight }.
function Loot.State()
  local officer = ns.Roles.IsOfficerMode()
  local master = ns.Sync.LootMaster()
  local mine = ns.Popup.IsLootMaster() and true or false
  local state = { master = master, lootMaster = mine, officer = officer, fight = ns.Window.InBossFight() }
  local notOfficer = ns.Roles.LootMasterNotOfficer()
  if notOfficer and master and not ns.IsPlayer(master) then state.notOfficer = master end
  state.viewer = officer and master ~= nil and not mine and not state.notOfficer
  state.noSnapshot = mine and not officer
  state.lists = officer or mine
  if state.lists then
    state.take = ns.TakeAll.Result()
    state.byHand = ns.LootWindow.NumItems() > 0 and not ns.LootWindow.fake
      and not ns.Selection.IsQuiet() and not masterLootOn() and ns.TakeAll.Count() > 0
  end
  return state
end

-- Actions ------------------------------------------------------------------------------------

-- A row's buttons, left to right as drawn: { key ("award", "pick", "db" or "more"), kind, words, reason
-- (why it is greyed, or nil), tip (an enabled button's tooltip), pick (Disenchant/bank's remembered
-- pick; with none it opens the award menu) }. The main button of a roll-off or open roll is key "roll"
-- with its act ("start", "rollaward" or "reroll"; Loot.Roll's primary), and no Disenchant/bank while a
-- roll-off shows.
-- lootMaster: the player is the loot master, who alone may award.
function Loot.Actions(row, lootMaster)
  local list = {}
  local reason = not lootMaster and Loot.ONLY_LM or nil
  local roll = not row.unresolved and Loot.Roll(row)
  local more = { key = "more", kind = "quiet", words = "", reason = reason, tip = Loot.MORE_TIP }
  -- With the loot council: Award to the table's winner (none while the request waits to be sent), and
  -- More (#233).
  local council = not roll and councilOf(row)
  if council then
    if not council.pending then
      local w = council.winner
      list[1] = { key = "lcaward", kind = "primary",
        words = w and ("Award to " .. (w.name:match("^(%S+)") or w.name)) or Loot.AWARD,
        reason = reason or (not w and (council.tie and ns.CouncilTable.TIE or ns.CouncilTable.NOBODY))
          or nil }
    end
    list[#list + 1] = more
    return list
  end
  if row.unresolved then
    if row.drop then list[1] = { key = "pick", kind = "primary", words = Loot.PICK, reason = reason } end
  elseif roll then
    local a = roll.primary
    list[1] = { key = "roll", act = a.act, kind = "primary", words = a.words, reason = reason or a.reason }
  elseif row.kind == "hr" or row.kind == "sr" then
    list[1] = { key = "award", kind = "primary", words = Loot.AWARD, reason = reason }
  else
    list[1] = { key = "roll", act = "start", kind = "primary", reason = reason or Loot.StartReason(row),
      words = row.kind == "open" and Loot.START_OPEN or Loot.START_ROLL }
  end
  -- While a roll-off shows in a row, Loot council and Disenchant/bank aren't offered (More stays).
  if not roll then
    list[#list + 1] = { key = "council", kind = "secondary", words = Loot.COUNCIL, reason = reason
      or (ns.Practice() and Loot.COUNCIL_PRACTICE)
      or (not ns.Roles.IsOfficerMode() and Loot.COUNCIL_NO_SNAPSHOT)
      or (row.unresolved and Loot.PICK_FIRST) or (not row.drop and Loot.COUNCIL_CORPSE) or nil }
    local pick = ns.Popup.DBPick(row.raid)
    local db = { key = "db", kind = "secondary", words = Loot.DB,
      reason = reason or (row.unresolved and Loot.PICK_FIRST) or nil }
    if not db.reason and pick then db.tip, db.pick = Loot.DB_TIP:format(pick), pick end
    list[#list + 1] = db
  end
  list[#list + 1] = more
  return list
end

-- More's menu for a row, as drawn: { key ("someone" or "leave"), words, sub, reason (why it is greyed)
-- } and Kit.SEPARATOR. Start an open roll instead (#298) is there for a copy that isn't an open roll
-- already, with no roll-off showing.
function Loot.MoreChoices(row)
  local choices = { { key = "someone", words = Loot.SOMEONE,
    reason = row.unresolved and Loot.PICK_FIRST or nil } }
  if row.kind ~= "open" and not Loot.Roll(row) then
    choices[#choices + 1] = { key = "open", words = Loot.OPEN_INSTEAD,
      reason = row.unresolved and Loot.PICK_FIRST or Loot.StartReason(row) }
  end
  choices[#choices + 1] = Kit.SEPARATOR
  choices[#choices + 1] = { key = "leave", words = Loot.LEAVE, sub = Loot.LEAVE_SUB }
  return choices
end

-- The reserve holders of an item in a raid, by bare name: trial and blocked holders don't count.
local function holdersOf(raidId, item, slot)
  local snapshot = raidId and ns.Raids.Get(raidId)
  local reserves = snapshot and snapshot.reserves or {}
  -- Practice: a corpse copy's made-up reserves stand in for the raid's.
  if slot and ns.Practice() then reserves = { [item] = ns.Popup.MadeUp(item).holders } end
  local byName = {}
  for _, h in ipairs(reserves[item] or reserves[tostring(item)] or {}) do
    if not h.trial and not h.blocked then byName[ns.Rules.Bare(h.char)] = h end
  end
  return byName
end

-- A corpse copy's candidates by bare name, or nil when the game names none or one isn't loaded yet.
local function candidatesOf(slot)
  local found = {}
  for i = 1, MAX_CANDIDATES do
    local name = ns.LootWindow.Candidate(slot, i)
    if not name then break end
    if name == "Unknown" then return nil end
    found[ns.Rules.Bare(name)] = true
  end
  return next(found) and found or nil
end

-- Whom a row's copy can go to, for Award to someone else ("else") or Disenchant/bank with no pick
-- ("db"): { title, raid, near (at the kill), away (not at the kill) }, each by name, each name { char, mark
-- ("HR" or "SR": they reserved the item), method, user, roll }. A held copy reads who was at its kill
-- (Drops.AtKill), a corpse copy whom the game lets receive it; where that is unknown, no one is away.
-- The method is the name's reserve, else Open roll with the roll the add-on read, else Loot council
-- (the loot master's own choice), as To trade's Give to someone else.
local function awardList(row, action)
  local holders = holdersOf(row.raid, row.item, row.slot)
  local cands = row.slot and candidatesOf(row.slot)
  local list = { title = action == "db" and Loot.DB_TITLE or Loot.AWARD_TITLE, near = {}, away = {},
    raid = row.raid }
  for _, name in ipairs(ns.Popup.Roster()) do
    local bare = ns.Rules.Bare(name)
    local h, roll = holders[bare], ns.Rolls.RollOf(row.item, name)
    local entry = { char = name, mark = h and h.kind or nil,
      method = h and h.kind or roll and "OPEN_ROLL" or "LOOT_COUNCIL", user = h and h.user or nil }
    entry.roll = entry.method ~= "LOOT_COUNCIL" and roll or nil
    local at
    if row.drop then
      at = ns.Drops.AtKill(row.drop, name) ~= false
    else
      at = not cands or cands[bare] == true
    end
    local into = at and list.near or list.away
    into[#into + 1] = entry
  end
  local function byName(a, b) return a.char < b.char end
  table.sort(list.near, byName)
  table.sort(list.away, byName)
  return list
end

-- Why the row's last action was refused, in its words, or nil.
function Loot.Note(key) return notes[key] end

local function rowOf(key)
  for _, row in ipairs(Loot.Rows()) do
    if row.key == key then return row end
  end
end

-- The award menu's names for a row (key), for "else" or "db" (awardList), or nil with no such row.
function Loot.AwardList(key, action)
  local row = rowOf(key)
  return row and awardList(row, action) or nil
end

-- Whether the copy's boss must be asked first: a held copy with none recorded, or a corpse whose
-- items point to no one boss, in a loaded raid.
local function needsBoss(row)
  if row.slot and ns.LootWindow.fake then return false end -- a Test drop's boss is made up
  if row.drop then return not row.boss and row.raid ~= nil and ns.Popup.BossMenu(nil, row.raid) ~= nil end
  return ns.Popup.WindowBoss() == nil and ns.Popup.BossMenu(nil, row.raid) ~= nil
end

-- The boss list a copy with no boss asks from: the pop-up's, for the copy's raid, or nil.
function Loot.BossMenu(key)
  local row = rowOf(key)
  if not (row and needsBoss(row)) then return nil end
  return ns.Popup.BossMenu(nil, row.raid)
end

local function refusal(why)
  if why == "fight" then return Loot.FIGHT_REFUSAL end
  if why == "not sent yet" then return Loot.COUNCIL_NOT_YET end
  return ns.Popup.RefusalText(why) or Loot.COULDNT
end

-- The name chosen in a row's award menu, if it is there and at the kill.
local function chosen(row, action, char)
  for _, entry in ipairs(awardList(row, action).near) do
    if entry.char == char then return entry end
  end
end

-- The award a click makes: Owed.Award's fields, less the boss.
local function awardOf(row, action, entry)
  if action == "else" then
    return { char = entry.char, user = entry.user, method = entry.method, roll = entry.roll }
  end
  if action == "db" then return { method = "DISENCHANT_BANK" } end
  return { char = row.names[1], user = row.user, method = row.kind == "hr" and "HR" or "SR" }
end

-- The loot master clicked a row's Award ("award") or Disenchant/bank ("db"), or chose a name (char) in
-- Award to someone else ("else") or in Disenchant/bank's menu with no pick remembered ("db"): first the
-- lines waiting from a boss fight are posted. A held copy is awarded through the owed ledger, to the
-- answer's winner, the name chosen or the raid's disenchant/bank pick; a corpse copy is handed over as
-- the pop-up does. A name chosen for Disenchant/bank becomes the raid's pick as it is handed over. A
-- copy with no boss needs boss (a boss row id from Loot.BossMenu), and expect, what the click meant
-- (returned with "boss"): the boss list carries on only if who gets it hasn't changed meanwhile. Returns
-- the award operation or hand-out, or nil and why: "boss" (ask for the boss first, then expect),
-- "changed" (no such row now), "not ready" (the button is greyed or not shown, or a name is needed),
-- "not listed" (the name isn't in the menu, or wasn't at the kill), "answer changed", "pick changed"
-- (a menu's expect: the raid, or for Disenchant/bank the pick, changed while it was open) or
-- the refusals of Owed.Award, Popup.SetDBPick, Popup.PickBoss, Popup.Give, Popup.GiveDB and
-- Popup.GiveCouncil. A refusal records nothing and leaves its note in the row (Loot.Note). The
-- roll-off actions (#298: "start", "open", "call", "stop", "reroll" and "rollaward") are Rolls' and, for
-- "rollaward", the award's: it records, sends and announces once, as Award does, to the highest roll
-- (or the name picked), with the roll.
-- Loot council (#233): "council" puts a held copy to the council (with none set yet, the one Council
-- remembers, the loot master first); "lcaward" awards it to the table's winner as Loot council.
local function councilAct(row, action, boss, expect, refuse)
  if action == "council" then
    local sid, copy = ns.Council.CopyOf(row.drop)
    if not sid then return refuse("not sent yet") end
    if #ns.Council.Members() == 0 then
      local ok, why = ns.Council.Set(ns.Council.Remembered())
      if not ok then return refuse(why) end
    end
    local ok, why = ns.Council.Request(sid, copy)
    if not ok then return refuse(why == "not listed" and "not sent yet" or why) end
    notes[row.key] = nil
    ns.Window.Refresh()
    return ok
  end
  local view = councilOf(row)
  local w = view and view.winner
  if not w then return refuse("not ready") end
  local meant = table.concat({ tostring(row.raid), "lcaward", w.name }, ";")
  if expect and expect ~= meant then return refuse("answer changed") end
  if not boss and needsBoss(row) then return nil, "boss", meant end
  local done, why = ns.Owed.Award(row.drop, { char = w.name, method = "LOOT_COUNCIL", boss = boss })
  if not done then return refuse(why) end
  notes[row.key] = nil
  ns.Window.Refresh()
  return done, why
end

local rollAct, rollState
local ROLL_ACTS = { start = true, open = true, call = true, stop = true, reroll = true, rollaward = true }
function Loot.Act(key, action, boss, expect, char)
  ns.Owed.PostWaiting()
  if ROLL_ACTS[action] then return rollAct(key, action, boss, expect) end
  local row = rowOf(key)
  if not row then return nil, "changed" end
  local function refuse(why)
    notes[key] = refusal(why)
    ns.Log("Loot: " .. action .. " on " .. tostring(row.link) .. " refused: " .. tostring(why))
    ns.Window.Refresh()
    return nil, why
  end
  local button
  for _, b in ipairs(Loot.Actions(row, ns.Popup.IsLootMaster())) do
    if b.key == (action == "else" and "more" or action) and action ~= "pick" then button = b end
  end
  if not button or button.reason or (action == "else" and row.unresolved) then return refuse("not ready") end
  if action == "council" or action == "lcaward" then return councilAct(row, action, boss, expect, refuse) end
  local entry
  if char and action ~= "award" then
    entry = chosen(row, action, char)
    if not entry then return refuse("not listed") end
  elseif action == "else" or (action == "db" and not button.pick) or char then
    return refuse("not ready")
  end
  local pick = action == "db" and (button.pick or entry.char) or nil
  local meant = table.concat({ tostring(row.raid), action, tostring(pick
    or (action == "else" and entry.char) or (row.kind .. ":" .. row.names[1])) }, ";")
  if expect and expect ~= meant then return refuse(action == "db" and "pick changed" or "answer changed") end
  if not boss and needsBoss(row) then return nil, "boss", meant end
  local award = awardOf(row, action, entry)
  local done, why = true, nil
  if action == "db" and not button.pick then done, why = ns.Popup.SetDBPick(pick, row.raid) end
  if done and row.drop then
    award.boss = boss
    done, why = ns.Owed.Award(row.drop, award)
  elseif done then
    if boss then done, why = ns.Popup.PickBoss(boss) end
    if done and action == "db" then
      done, why = ns.Popup.GiveDB(row.slot, row.item, pick)
    elseif done and action == "else" then
      done, why = ns.Popup.GiveCouncil(row.slot, row.item, entry.char,
        { method = award.method, user = award.user, roll = award.roll })
    elseif done then
      done, why = ns.Popup.Give(row.slot, row.item, row.names[1])
    end
  end
  if not done then return refuse(why) end
  notes[key] = nil
  ns.Window.Refresh()
  return done, why
end

-- Roll-offs (#298) -----------------------------------------------------------------------------

-- rollState: row key -> { typed (bare name -> the roll typed in while the game hid the rolls), picked (the
-- name picked in the table to award instead of the highest) }.
rollState = { typed = {}, picked = {} }
do
local bareOf = ns.Rules.Bare
local ROLL_METHOD = { hr = "HR", sr = "SR", open = "OPEN_ROLL" }

local function rollKey(row) return row.drop or (row.slot .. ":" .. row.item) end
local function firstOf(name) return name:match("^(%S+)") or name end

-- Why a row's Start roll-off (or Start an open roll instead) is greyed: a boss fight hides the rolls,
-- and one roll-off reads at a time. Nil when it may start.
function Loot.StartReason(row)
  if ns.Popup.ChatLocked() then return Loot.ROLL_FIGHT end
  local reading = ns.Rolls.Reading()
  if reading and reading ~= rollKey(row) then return Loot.ROLL_BUSY end
end

-- A typed roll: a whole number from 1 to 100, or nil.
local function typedRoll(text)
  text = strtrim(text or "")
  local n = text:match("^%d+$") and tonumber(text)
  return n and n >= 1 and n <= 100 and n or nil
end

-- How many awards a player has won in the raid so far tonight (disenchant/bank and voided ones don't
-- count), or in a Test drop's no-raid list. An award in both the snapshot and the raid's own records
-- (same key) counts once, and a void in either cancels it, as the reserve marks do.
local function wonTonight(raidId, name)
  local snapshot = raidId and ns.Raids.Get(raidId)
  local byKey, loose = {}, {}
  for _, awards in ipairs({ snapshot and snapshot.awards or {},
    raidId and ns.Raids.Awards(raidId) or ns.Raids.NoRaidAwards() }) do
    for _, a in ipairs(awards) do
      if a.key then
        local before = byKey[a.key]
        byKey[a.key] = before and before.voided and { char = a.char, method = a.method, voided = true } or a
      else
        loose[#loose + 1] = a
      end
    end
  end
  local n = 0
  local function count(a)
    if a.char and not a.voided and a.method ~= "DISENCHANT_BANK" and bareOf(a.char) == bareOf(name) then
      n = n + 1
    end
  end
  for _, a in pairs(byKey) do count(a) end
  for _, a in ipairs(loose) do count(a) end
  return n
end
Loot.WonTonight = wonTonight

-- A row's roll-off as the row shows it, or nil when none reads for it: { key, result (Rolls.Result),
-- state ("called", "done", "tie" or "hidden"), heading, at (the call's time, "21:52"), chat, entries
-- (each: name, roll (read, or typed in while hidden), spec ("MS" or "OS" on an open roll, typed ones MS),
-- passed, text (what was typed), bad, mark (HR or SR), won, user), top (the entries sharing the highest
-- roll in the top group: main spec before off spec), best, bestSpec, winner (the entry "Award to" names:
-- the one picked in the table, else the single highest), parts (the row's answer), pill ({ tone, word }),
-- hint, again (why Call again is greyed, or nil), primary ({ act, words, reason }) }.
function Loot.Roll(row)
  if row.viewer then return nil end -- another officer's row: the loot master's roll-off isn't theirs
  local r = ns.Rolls.Result(row.drop or row.slot, row.item)
  if not r or r.over or r.forKey or r.item ~= row.item then return nil end
  local hidden = r.hidden
  local holders = holdersOf(row.raid, row.item, row.slot)
  local mine = rollState.typed[row.key] or {}
  local entries, best, top, anyBad, waiting = {}, 0, {}, false, false
  local bestRank = -1 -- an open roll's main spec beats every off spec roll (#383)
  local function rankOf(e) return e.spec == "OS" and 0 or 1 end
  for i, e in ipairs(r.entries) do
    local text = hidden and (mine[bareOf(e.name)] or "") or nil
    local roll = hidden and typedRoll(text) or e.roll
    local h = holders[bareOf(e.name)]
    local spec = roll and r.kind == "open" and (hidden and "MS" or e.spec) or nil
    local voided = not hidden and e.voided or nil
    local entry = { name = e.name, roll = roll, spec = spec, passed = e.passed, text = text, voided = voided,
      mark = h and h.kind or nil,
      won = wonTonight(row.raid, e.name), user = row.users and row.users[bareOf(e.name)] or nil }
    entry.bad = hidden and text ~= "" and roll == nil or nil
    anyBad = anyBad or entry.bad == true
    waiting = waiting or voided ~= nil or (roll == nil and not e.passed) -- a voided player may roll again
    -- A voided roll is left out of the winner, the tie and the top roll.
    local counts = roll and not voided
    if counts and (rankOf(entry) > bestRank or (rankOf(entry) == bestRank and roll > best)) then
      best, top, bestRank = roll, { entry }, rankOf(entry)
    elseif counts and rankOf(entry) == bestRank and roll == best then
      top[#top + 1] = entry
    end
    entries[i] = entry
  end
  if not hidden then
    local order = {}
    for i, e in ipairs(entries) do order[e] = i end
    table.sort(entries, function(a, b)
      if (a.roll ~= nil) ~= (b.roll ~= nil) then return a.roll ~= nil end
      if (a.voided ~= nil) ~= (b.voided ~= nil) then return a.voided == nil end
      if a.roll and rankOf(a) ~= rankOf(b) then return rankOf(a) > rankOf(b) end
      if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
      return order[a] < order[b]
    end)
  end
  local state = "called"
  if hidden then
    state = "hidden"
  elseif #top > 1 then
    state = "tie"
  elseif r.total and not waiting and best > 0 then
    state = "done"
  end
  local view = { key = row.key, result = r, state = state, heading = Loot.ROLL_HEADINGS[r.kind],
    at = date("%H:%M", r.at or time()), chat = ns.Popup.ChatName(), entries = entries, top = top, best = best,
    bestSpec = r.kind == "open" and bestRank == 0 and "OS" or nil,
    pill = Loot.ROLL_PILLS[state] }
  local locked = ns.Popup.ChatLocked()
  view.again = locked and Loot.ROLL_FIGHT_AGAIN or nil
  -- The winner: the name picked, else the single highest roll.
  local pick = rollState.picked[row.key]
  if state == "called" or state == "done" then
    for _, e in ipairs(entries) do
      if pick and e.roll and not e.voided and bareOf(e.name) == bareOf(pick) then view.winner = e end
    end
  end
  if not view.winner and #top == 1 then view.winner = top[1] end
  -- The row's words and its main button.
  local n = r.rolled
  if state == "called" then
    local at = view.at
    if r.total then
      view.parts = { { string.format("Roll-off called at %s: %d of %d have rolled.", at, n, r.total) } }
    else
      view.parts = { { string.format("Open roll called at %s: %d %s rolled.", at, n,
        n == 1 and "has" or "have") } }
    end
  elseif state == "done" then
    local tag = view.bestSpec and " (off spec)" or ""
    view.parts = { { "Everyone rolled. Highest: " }, who(top[1].name), { ", " .. best .. tag .. "." } }
  elseif state == "tie" then
    local names = {}
    for i, e in ipairs(top) do names[i] = e.name end
    view.parts = { { "A tie at " .. best .. (view.bestSpec and " (off spec)" or "") .. ": " } }
    for _, part in ipairs(nameParts(names)) do view.parts[#view.parts + 1] = part end
    view.parts[#view.parts + 1] = { "." }
  else
    view.parts = { { Loot.ROLL_HIDDEN } }
  end
  if state == "tie" then
    view.primary = { act = "reroll", words = Loot.REROLL, reason = locked and Loot.ROLL_FIGHT_AGAIN or nil }
    view.hint = Loot.ROLL_HINTS.tie:format(#top == 2 and "two" or #top)
  else
    local w = view.winner
    if w then
      view.primary = { act = "rollaward", words = "Award to " .. firstOf(w.name) }
    else
      view.primary = { act = "rollaward", words = Loot.AWARD, reason = not hidden and Loot.ROLL_NONE
        or anyBad and Loot.ROLL_BAD or #top > 1 and Loot.ROLL_SAME or Loot.ROLL_NONE_TYPED }
    end
    if hidden and w and anyBad then
      view.primary.reason = Loot.ROLL_BAD
    end
    view.hint = Loot.ROLL_HINTS[state]
  end
  return view
end

-- Types a roll in for a player while the game hides the rolls ("" clears it).
function Loot.TypeRoll(key, name, text)
  rollState.typed[key] = rollState.typed[key] or {}
  rollState.typed[key][bareOf(name)] = text
  ns.Window.Refresh()
end

-- Picks a name in a roll-off's table to award instead of the highest; picking it again lets go. Returns
-- true, or false when that row shows no roll-off, or the name hasn't rolled.
function Loot.PickRoll(key, name)
  local row = rowOf(key)
  local view = row and Loot.Roll(row)
  if not view or (view.state ~= "called" and view.state ~= "done") then return false end
  for _, e in ipairs(view.entries) do
    if e.roll and not e.voided and bareOf(e.name) == bareOf(name) then
      local same = rollState.picked[key] ~= nil and bareOf(rollState.picked[key]) == bareOf(name)
      rollState.picked[key] = not same and e.name or nil
      ns.Window.Refresh()
      return true
    end
  end
  return false
end

-- The loot master does not count (count false: counts again) a player's roll in a row's roll-off. Only
-- the loot master, and not while the rolls are hidden. Returns true, or nil and why, leaving the
-- refusal in the row.
function Loot.CountRoll(key, name, count)
  local row = rowOf(key)
  if not row then return nil, "changed" end
  local view = Loot.Roll(row)
  local done, why
  if not ns.Popup.IsLootMaster() then why = "not ready"
  elseif not view then why = "no roll-off"
  elseif view.state == "hidden" then why = "hidden"
  else
    local id = row.drop or (row.slot .. ":" .. row.item)
    if count then done, why = ns.Rolls.Unvoid(id, name) else done, why = ns.Rolls.Void(id, name) end
  end
  if done then
    local pick = rollState.picked[key]
    if not count and pick and bareOf(pick) == bareOf(name) then rollState.picked[key] = nil end
    notes[key] = nil
  else
    notes[key] = Loot.ROLL_REFUSALS[why] or refusal(why)
    ns.Log("Loot: " .. (count and "count" or "don't count") .. " on " .. tostring(row.link) .. " refused: "
      .. tostring(why))
  end
  ns.Window.Refresh()
  return done, why
end

-- A roll-off button was clicked ("start", "open" (More's Start an open roll instead), "call" (Call
-- again), "stop", "reroll" or "rollaward"); Loot.Act's refusals and boss question, as for an award.
rollAct = function(key, action, boss, expect)
  local row = rowOf(key)
  if not row then return nil, "changed" end
  local function refuse(why)
    notes[key] = Loot.ROLL_REFUSALS[why] or refusal(why)
    ns.Log("Loot: " .. action .. " on " .. tostring(row.link) .. " refused: " .. tostring(why))
    ns.Window.Refresh()
    return nil, why
  end
  local view = Loot.Roll(row)
  local id = row.drop or row.slot
  if not ns.Popup.IsLootMaster() or row.unresolved then return refuse("not ready") end
  local done, why
  if action == "start" or action == "open" or action == "call" then
    local instead = action == "open" or (action == "call" and view and view.result.kind == "open")
    if (action == "call") ~= (view ~= nil) or (action == "open" and (row.kind == "open")) then
      return refuse("not ready")
    end
    if action == "start" and (row.kind == "hr" or row.kind == "sr") then return refuse("not ready") end
    if row.drop then
      done, why = ns.Rolls.StartCopy(row.drop, instead)
    else
      done, why = ns.Rolls.Start(row.slot, row.item, nil, instead)
    end
    if done then rollState.typed[key], rollState.picked[key] = nil, nil end
  elseif action == "stop" then
    if not view then return refuse("not ready") end
    ns.Rolls.End(id, row.item)
    rollState.typed[key], rollState.picked[key], done = nil, nil, true
  elseif action == "reroll" then
    if not (view and view.state == "tie") then return refuse("not ready") end
    done, why = ns.Rolls.Reroll(id, row.item)
    if done then rollState.picked[key] = nil end
  else
    if not (view and view.primary.act == "rollaward") or view.primary.reason then
      return refuse("not ready")
    end
    local w = view.winner
    local meant = table.concat({ tostring(row.raid), "rollaward", w.name, tostring(w.roll) }, ";")
    if expect and expect ~= meant then return refuse("answer changed") end
    if not boss and needsBoss(row) then return nil, "boss", meant end
    local method = ROLL_METHOD[view.result.kind]
    if row.drop then
      done, why = ns.Owed.Award(row.drop, { char = w.name, user = w.user, method = method, roll = w.roll,
        boss = boss })
    else
      done = true
      if boss then done, why = ns.Popup.PickBoss(boss) end
      if done and view.result.hidden then
        done, why = ns.Popup.GiveHidden(row.slot, row.item, w.name, tostring(w.roll))
      elseif done then
        ns.Popup.PickWinner(row.slot, row.item, w.name)
        done, why = ns.Popup.Give(row.slot, row.item, w.name, w.roll)
      end
    end
    if done then rollState.typed[key], rollState.picked[key] = nil, nil end
  end
  if not done then return refuse(why) end
  notes[key] = nil
  ns.Window.Refresh()
  return done, why
end
end

-- To trade (#230) ----------------------------------------------------------------------------

-- Why each award method was used, in design B's words.
local HOW = { HR = "Hard reserve", SR = "Soft reserve", OPEN_ROLL = "Open roll",
  DISENCHANT_BANK = "Disenchant/bank", LOOT_COUNCIL = "Loot council" }
Loot.ONLY_CHANGE = "Only the loot master can change awards."
Loot.HANDED, Loot.UNDO, Loot.UNDO_AWARD = "Handed over", "Undo", "Undo award"
Loot.HANDED_TIP = "Mark it given, when it reached %s some other way."
Loot.UNDO_TIP = "Take the award back: posts an undo line in raid chat; the item stays with you."
Loot.TRADE_HINT = "Open a trade with the winner (right-click their portrait, Trade): the add-on puts their"
  .. " items in, and you both click Trade. Reminders come at 30 and 10 minutes left."
Loot.ELSE_TITLE, Loot.ELSE_EVERYONE, Loot.ELSE_MORE = "Give to someone else", "Everyone at the kill…",
  "More names…"
Loot.ELSE_NOBODY = "No one else to give it to"
local ELSE_PAGE = 10 -- names a menu of the group shows at once

local function firstName(name) return name:match("^(%S+)") or name end

local timeWords = ns.Owed.TimeWords

-- The red and amber points of the time column and the row's bar, in seconds left.
local RED, AMBER = 10 * 60, 30 * 60

-- The second line of a To trade row, as parts.
local function tradeParts(row, award)
  if row.unresolved then
    local copies = ns.Drops.Copies(row.item)
    return { { string.format("You hold %d of these. Pick which copy is %s's before you trade.",
      math.max(copies and #copies or 2, 2), firstName(row.char)) } }
  elseif row.state == "expired" then
    return { { "Trade time ran out, so " }, who(row.char), { " can't receive it now." } }
  elseif row.state == "missing" then
    return { { "Its trade time couldn't be read from the item. Trade it soon." } }
  elseif row.state == "untradeable" then
    return { { "This copy has no trade time: the game won't let you trade it." } }
  end
  local how = HOW[award and award.method] or HOW.OPEN_ROLL
  local roll = award and award.roll and award.method ~= "HR" and (", roll " .. award.roll) or ""
  return { { how .. roll } }
end

-- Every copy owed, most urgent first, as rows: { key and drop (the drop's id), item, link, name,
-- colour, icon, char (who it is owed to), state, left (Owed.List's), parts (the second line),
-- time ({ words, colour (a Kit colour) }), under ("left" with a countdown), tone ("stop" or "warn":
-- the row's bar, red under 10 minutes or ran out, amber under 30 or Which copy?), due (ran out, or
-- 30 minutes or less left), unresolved (a Which copy? copy) }.
function Loot.TradeRows()
  local rows = {}
  for _, e in ipairs(ns.Owed.List()) do
    local row = { key = e.id, drop = e.id, item = e.item, link = e.link, char = e.char or "", state = e.state,
      left = e.left, unresolved = e.unresolved }
    describe(row)
    row.parts = tradeParts(row, e.award)
    if e.state == "expired" then
      row.time, row.tone, row.due = { "Ran out", "stop" }, "stop", true
    elseif e.state == "missing" then
      row.time = { "Unknown", "fg-3" }
    elseif e.state == "untradeable" then
      row.time = { "Can't trade", "fg-3" }
    else
      local red, amber = e.left < RED, e.left < AMBER
      row.time = { timeWords(e.left), red and "stop" or amber and "warn" or "fg" }
      row.under = "left"
      row.tone = red and "stop" or amber and "warn" or nil
      row.due = e.left <= ns.Owed.POINTS[1]
    end
    if row.unresolved and not row.tone then row.tone = "warn" end
    rows[#rows + 1] = row
  end
  return rows
end

-- What the minimap button counts (#247): { drops (copies waiting for an award), trade (copies owed), first
-- (the most urgent counting-down owed copy's time left as words, "6 min", else nil) }.
function Loot.Counts()
  local trade = Loot.TradeRows()
  local first
  for _, row in ipairs(trade) do
    if row.under == "left" then
      first = timeWords(row.left)
      break
    end
  end
  -- The drops are counted as Rows lists them, without answering each: that needs the group's names.
  return { drops = #held() + #corpse(), trade = #trade, first = first }
end

-- A To trade row's buttons, left to right as drawn: { key ("pick", "done", "undo" or "more"), kind,
-- words, reason (why it is greyed, or nil), tip (an enabled button's tooltip) }. Only the loot master's
-- are enabled.
function Loot.TradeActions(row, lootMaster)
  local reason = not lootMaster and Loot.ONLY_CHANGE or nil
  local list = {}
  if row.unresolved then
    list[1] = { key = "pick", kind = "secondary", words = Loot.PICK, reason = reason }
  end
  local gone = row.state == "expired" or row.state == "untradeable"
  list[#list + 1] = { key = "done", kind = "quiet", words = Loot.HANDED, reason = reason,
    tip = Loot.HANDED_TIP:format(firstName(row.char)) }
  list[#list + 1] = { key = "undo", kind = "quiet", words = gone and Loot.UNDO_AWARD or Loot.UNDO,
    reason = reason, tip = Loot.UNDO_TIP }
  list[#list + 1] = { key = "more", kind = "quiet", words = "", reason = reason, tip = Loot.MORE_TIP }
  return list
end

local function tradeRowOf(id)
  for _, row in ipairs(Loot.TradeRows()) do
    if row.key == id then return row end
  end
end

-- The people an owed copy could go to instead, as three lists of { char, user, method, roll, kind }
-- (kind: "HR" or "SR" for a reserve holder): rolled (those who rolled for it, highest first), others
-- (reserve holders who didn't roll, hard reserves first) and everyone (the rest of the group). Only
-- people at the kill count (Drops.AtKill: the game won't let it be traded to anyone else), the
-- current winner never. The method is the holder's reserve, else Open roll with the roll the add-on
-- read, else Loot council (the loot master's own choice); a Loot council award stays Loot council.
function Loot.ElseList(id)
  local drop = ns.Drops.Get(id)
  local award = drop and drop.key and ns.Records.Get(drop.key)
  if not award or award.voided then return nil end
  local byName = holdersOf(award.raid, drop.item)
  local council = award.method == "LOOT_COUNCIL"
  local lists = { rolled = {}, others = {}, everyone = {} }
  local seen = { [ns.Rules.Bare(drop.char or "")] = true }
  for _, name in ipairs(ns.Popup.Roster()) do
    local bare = ns.Rules.Bare(name)
    if not seen[bare] and ns.Drops.AtKill(id, name) ~= false then
      seen[bare] = true
      local h, roll = byName[bare], ns.Rolls.RollOf(drop.item, name)
      local entry = { char = name, kind = h and h.kind, roll = roll, method = "LOOT_COUNCIL" }
      if not council then
        entry.method = h and h.kind or roll and "OPEN_ROLL" or "LOOT_COUNCIL"
        entry.user = entry.method ~= "LOOT_COUNCIL" and h and h.user or nil
      end
      local into = roll and lists.rolled or h and lists.others or lists.everyone
      into[#into + 1] = entry
    end
  end
  table.sort(lists.rolled, function(a, b)
    if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
    return a.char < b.char
  end)
  table.sort(lists.others, function(a, b)
    if a.kind ~= b.kind then return a.kind == "HR" end
    return a.char < b.char
  end)
  table.sort(lists.everyone, function(a, b) return a.char < b.char end)
  return lists
end

-- The loot master clicked a To trade row's Handed over ("done"), Undo ("undo") or a name in More's
-- menu ("else", with that name's entry from Loot.ElseList): the lines waiting from a boss fight are
-- posted first. Returns what the owed ledger returns, or nil and why: "changed" (no such row now),
-- "not ready" (greyed or unknown), or the ledger's refusals. A refusal records nothing and leaves its
-- note in the row (Loot.Note).
function Loot.TradeAct(id, action, entry)
  ns.Owed.PostWaiting()
  local row = tradeRowOf(id)
  if not row then return nil, "changed" end
  if not ns.Popup.IsLootMaster() then return nil, "not ready" end
  local done, why
  if action == "done" then
    done, why = ns.Owed.HandedOver(id)
  elseif action == "undo" then
    done, why = ns.Owed.Undo(id)
  elseif action == "else" and entry then
    done, why = ns.Owed.GiveElse(id, { char = entry.char, user = entry.user, method = entry.method,
      roll = entry.method ~= "LOOT_COUNCIL" and entry.roll or nil })
  else
    return nil, "not ready"
  end
  notes[id] = not done and refusal(why) or nil
  if not done then
    ns.Log("Loot: " .. action .. " on " .. tostring(row.link) .. " refused: " .. tostring(why))
  end
  ns.Window.Refresh()
  return done, why
end

-- Announce loot (#382) ---------------------------------------------------------------------------

Loot.announced = { note = nil, at = nil } -- the last click's note and time

-- Why Announce loot is greyed, or nil when it can post.
function Loot.AnnounceReason()
  if not ns.Popup.IsLootMaster() then return Loot.ONLY_LM end
  if not ns.Practice() and ns.Selection.IsQuiet() then return Loot.ANNOUNCE_QUIET end
  if ns.Popup.ChatLocked() then return Loot.ANNOUNCE_FIGHT end
  if #Loot.Rows() == 0 then return Loot.ANNOUNCE_NOTHING end
end

-- One copy as announced: its link, then "(HR: Name)" or "(SR: Name, Name)" when it is reserved.
function Loot.AnnounceEntry(row)
  local tag = (row.kind == "hr" or row.kind == "hrroll") and "HR"
    or (row.kind == "sr" or row.kind == "srroll") and "SR" or nil
  if tag and row.names and #row.names > 0 then
    local names = table.concat(row.names, ", ")
    -- A soft reserve roll-off's long list is cut as the row's answer cuts it.
    if row.kind == "srroll" and #row.names > MORE_AFTER then
      names = row.names[1] .. ", " .. row.names[2] .. " and " .. (#row.names - 2) .. " more"
    end
    return row.link .. " (" .. tag .. ": " .. names .. ")", row.link
  end
  return row.link, row.link
end

-- The lines that announce the waiting copies, as data: a header, then the copies packed several to a
-- line (each line at most the game's 255 bytes), at most 8 lines, the last ending "... and N more"
-- when copies are left out. Plain sentences, no codes.
function Loot.AnnounceLines()
  local rows = Loot.Rows()
  if #rows == 0 then return {} end
  local prefix = ns.Practice() and "[Practice] " or ""
  local limit = Loot.ANNOUNCE_LIMIT - #prefix
  local entries = {}
  for i, row in ipairs(rows) do
    local full, bare = Loot.AnnounceEntry(row)
    -- A line can't hold a long list of names: the bare link then.
    entries[i] = #full <= limit and full or bare
  end
  -- Pack the copies greedily: packed[n] is a line's text, counts[n] how many copies it holds.
  local packed, counts = {}, {}
  for _, entry in ipairs(entries) do
    local last = packed[#packed]
    if last and #last + 2 + #entry <= limit then
      packed[#packed] = last .. "; " .. entry
      counts[#counts] = counts[#counts] + 1
    else
      packed[#packed + 1], counts[#counts + 1] = entry, 1
    end
  end
  local lines = { prefix .. ("Loot to hand out (%d):"):format(#rows) }
  if 1 + #packed <= Loot.ANNOUNCE_LINES then
    for _, text in ipairs(packed) do lines[#lines + 1] = prefix .. text end
    return lines
  end
  -- Too many: the lines before the last as packed, then the last as full as it goes, then "and N more".
  local done = 0
  for n = 1, Loot.ANNOUNCE_LINES - 2 do
    lines[#lines + 1] = prefix .. packed[n]
    done = done + counts[n]
  end
  local left = #entries - done
  for take = left, 0, -1 do
    local more = "... and " .. (left - take) .. " more"
    local text = take == 0 and more or (table.concat(entries, "; ", done + 1, done + take) .. "; " .. more)
    if take == left then text = table.concat(entries, "; ", done + 1, #entries) end
    if #text <= limit then
      lines[#lines + 1] = prefix .. text
      break
    end
  end
  return lines
end

-- The loot master clicked Announce loot: posts the lines in raid chat (party chat in a party), all
-- inside this click. Returns the number of lines posted, or nil and why: "not ready" (greyed),
-- "again" (within 10 seconds of the last one) or "refused" (the game refused a line; the rest are not
-- sent and a new click isn't held back). The refusal's words are Loot.AnnounceNote().
function Loot.Announce()
  ns.Owed.PostWaiting()
  local function refuse(why, words)
    Loot.announced.note = words
    ns.Log("Loot: announce refused: " .. why)
    ns.Window.Refresh()
    return nil, why
  end
  local reason = Loot.AnnounceReason()
  if reason then return refuse("not ready", reason) end
  if Loot.announced.at and GetTime() - Loot.announced.at < Loot.ANNOUNCE_GAP then
    return refuse("again", Loot.ANNOUNCE_AGAIN)
  end
  local lines = Loot.AnnounceLines()
  for n, line in ipairs(lines) do
    local ok, err = ns.Owed.Send(line)
    if not ok then
      ns.Log("Loot: announce line " .. n .. " refused: " .. tostring(err))
      return refuse("refused", Loot.ANNOUNCE_PARTIAL:format(n - 1, #lines))
    end
  end
  Loot.announced.at, Loot.announced.note = GetTime(), nil
  ns.Log("Loot: announced " .. #lines .. " lines")
  ns.Window.Refresh()
  return #lines
end

-- The note under the sub-tabs about the last click, or nil.
function Loot.AnnounceNote() return Loot.announced.note end

-- Add an item (#386) ------------------------------------------------------------------------------

Loot.added = { note = nil } -- the last refused add's note

-- Why Add an item is greyed, or nil when the loot master can add a bag copy to the selected raid.
function Loot.AddReason()
  if not ns.Popup.IsLootMaster() then return Loot.ONLY_LM end
  if ns.Practice() then return Loot.ADD_PRACTICE end
  if ns.Selection.IsQuiet() then return Loot.ADD_QUIET end
  if not ns.Attribution.Raid() then return Loot.ADD_NO_RAID end
  if ns.TakeAll.InBossFight() then return Loot.ADD_FIGHT end
end

-- Add an item's menu as data: { items (each { guid, link, words (the item's name in its link's colour),
-- sub ("1 h 52 min left") }), empty (the greyed line's words when there are none) }.
function Loot.AddList()
  local copies = ns.Drops.Unseen()
  if not copies then return { items = {}, empty = Loot.ADD_UNREAD } end
  local items = {}
  for _, c in ipairs(copies) do
    local name = c.link and c.link:match("%[(.-)%]") or ("Item " .. c.item)
    local colour = c.link and c.link:match("^|c%x%x%x%x%x%x%x%x")
    items[#items + 1] = { guid = c.guid, link = c.link, words = colour and (colour .. name .. "|r") or name,
      sub = ns.Owed.TimeWords(c.left) .. " left" }
  end
  return { items = items, empty = #items == 0 and Loot.ADD_NONE or nil }
end

-- The boss list an added copy asks from: the pop-up's, for the selected raid, or nil when it lists none.
function Loot.AddBossMenu()
  local raid = ns.Attribution.Raid()
  return raid and ns.Popup.BossMenu(nil, raid) or nil
end

-- The loot master chose a bag copy (its id) in Add an item's menu: with the boss (a boss row id from
-- Loot.AddBossMenu) it becomes a held drop (Drops.Adopt) and shows in Drops. raid is the selected raid
-- when the menu opened: the boss list carries on only if it hasn't changed. Returns the drop's id, or
-- nil and why: "boss" (ask for the boss first), "not ready" (greyed), "changed" (the raid changed), or
-- Drops.Adopt's refusals, each leaving its note under the sub-tabs (Loot.AddNote).
function Loot.Add(guid, boss, raid)
  local function refuse(why, words)
    Loot.added.note = words or Loot.ADD_REFUSALS[why] or Loot.COULDNT
    ns.Log("Loot: add " .. tostring(guid) .. " refused: " .. tostring(why))
    ns.Window.Refresh()
    return nil, why
  end
  local reason = Loot.AddReason()
  if reason then return refuse("not ready", reason) end
  if raid ~= nil and raid ~= ns.Attribution.Raid() then return refuse("changed") end
  if not boss and Loot.AddBossMenu() then
    -- Asked only while the copy can still be added.
    local copies = ns.Drops.Unseen()
    if not copies then return refuse("unread") end
    for _, c in ipairs(copies) do
      if c.guid == guid then return nil, "boss" end
    end
    return refuse(ns.Drops.Find(guid) and "already" or "gone")
  end
  local id, why = ns.Drops.Adopt(guid, boss)
  if not id then return refuse(why) end
  Loot.added.note = nil
  ns.Window.Refresh()
  return id
end

-- The note under the sub-tabs about the last refused add, or nil.
function Loot.AddNote() return Loot.added.note end

-- Drawing ------------------------------------------------------------------------------------

-- Sets a note bar's words and fits its height; called once the fonts have loaded.
local function fitNote(note, width)
  if not Kit.Width(note.text) then return false end
  note.text:SetWidth(width - 2 * NOTE_SIDES - (note.button and note.button:GetWidth() + NOTE_SIDES or 0))
  local tall = math.ceil(note.text:GetStringHeight())
  if note.button then tall = math.max(tall, Kit.size.buttonSmall.height) end
  note:SetHeight(tall + 2 * NOTE_TOP)
end

local function noteWords(note, sentence, lead)
  note.text:SetText(lead and (hex("warn") .. lead .. "|r " .. sentence) or sentence)
end

-- The item's icon: the game's, in a 1-unit line in its quality colour, radius 2.
local function newIcon(parent)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(ICON, ICON)
  frame.box = Kit.BorderedBox(frame, Kit.radius.tag, "ink-700", "ink-700", "ARTWORK")
  frame.image = frame:CreateTexture(nil, "OVERLAY")
  frame.image:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
  frame.image:SetSize(ICON - 2, ICON - 2)
  return frame
end

local function paintIcon(frame, row)
  local r, g, b = tonumber(row.colour:sub(5, 6), 16), tonumber(row.colour:sub(7, 8), 16),
    tonumber(row.colour:sub(9, 10), 16)
  for _, piece in ipairs(frame.box.line.pieces) do piece:SetVertexColor(r / 255, g / 255, b / 255, 1) end
  frame.image:SetTexture(row.icon)
  frame.image:SetShown(row.icon ~= nil)
end

-- Sets a tag's words; its width is fitted with the row.
local function tagWords(tag, words) Kit.SetText(tag.text, words) end

local list -- the drawn list: { frame (the scroll list), rows (the pool) }

-- Where Loot's menus are made: the window itself, as Group's and Settings' are. Loot's section clips
-- what it holds (and its list scrolls), and the game cuts a menu made inside them off at their edges
-- and takes no clicks on the part cut off (#380), whatever the menu's strata.
local function menuParent() return ns.Window.frame end

-- The boss list a click asks from (Loot.BossMenu), drawn as a menu under its button, headed by the
-- pop-up's question; picking a boss carries on with the click. Made again only when its bosses change.
local asking, bossMenuOf = nil, nil -- the boss list itself is Loot.bossMenu
-- boss is the list to ask from; run(bossId) carries on with the click; key, the row asked for (nil for
-- one bound to no row, as Add an item's), closes the list once that row leaves.
local function openBoss(anchor, boss, run, key)
  local items, sig = { { words = boss.title, disabled = true } }, {}
  for _, b in ipairs(boss.menu) do
    items[#items + 1] = { words = b.name, sub = b.killed and ("killed " .. b.killed) or nil, id = b.id }
    sig[#sig + 1] = b.id .. "=" .. b.name .. "=" .. tostring(b.killed)
  end
  sig = table.concat(sig, ";")
  if bossMenuOf ~= sig then
    if Loot.bossMenu then Kit.CloseMenu(Loot.bossMenu) end
    Loot.bossMenu = Kit.Menu(menuParent(), items, function(item)
      if asking then asking.run(item.id) end
    end)
    bossMenuOf = sig
  end
  asking = { key = key, run = run }
  Kit.OpenMenu(Loot.bossMenu, anchor)
end

local function askBoss(anchor, key, action, meant, char)
  local boss = Loot.BossMenu(key)
  if not boss then return end
  openBoss(anchor, boss, function(id) Loot.Act(key, action, id, meant, char) end, key)
end

-- Add an item's menu (#386), under the button's right edge: the bag copies that can be added, or one
-- greyed line; choosing one asks for the boss, then adds it. Made again only when its items change.
function Loot.OpenAdd(anchor)
  local add = Loot.AddList()
  local items, sig = {}, {}
  for _, c in ipairs(add.items) do
    items[#items + 1] = { words = c.words, sub = c.sub, guid = c.guid }
    sig[#sig + 1] = c.guid .. "=" .. c.words .. "=" .. c.sub
  end
  if add.empty then
    items[1] = { words = add.empty, disabled = true }
    sig[1] = add.empty
  end
  sig = table.concat(sig, ";")
  local cached = Loot.addMenu and Loot.addMenu.sig == sig and Loot.addMenu
  if not cached then
    if Loot.addMenu then Kit.CloseMenu(Loot.addMenu) end
    cached = Kit.Menu(menuParent(), items, function(item)
      if not item.guid then return end
      local raid = ns.Attribution.Raid()
      local _, why = Loot.Add(item.guid, nil, raid)
      local boss = why == "boss" and Loot.AddBossMenu()
      if boss then
        openBoss(anchor, boss, function(id) Loot.Add(item.guid, id, raid) end)
        Loot.bossMenu:ClearAllPoints()
        Loot.bossMenu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -Kit.space.group)
      end
    end, AWARD_MENU, AWARD_MOST)
    cached.sig = sig
    Loot.addMenu = cached
  end
  Kit.OpenMenu(cached, anchor)
  cached:ClearAllPoints()
  cached:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -Kit.space.group)
end

local function nameWords(name) return ns.Window.ClassColour(name) .. plain(name) .. "|r" end

-- A row's menus, drawn under its button's right edge: More's, and the award menu (Award to someone
-- else, or Disenchant/bank with no pick). Each is made again only when its items or context (what its
-- choices act on) change; menuOf is
-- the row whose menu is open, so it closes once that row leaves the list.
local menuOf
local made = {} -- kind -> { menu, sig }

-- Whether a drawn row's menus open upward: from the last two rows, as design B's do, so the list's
-- foot doesn't cut them off.
function Loot.OpensUp(row)
  local shown, index = 0, nil
  for _, r in ipairs(list.rows) do
    if r:IsShown() then
      shown = shown + 1
      if r == row then index = shown end
    end
  end
  return index ~= nil and index >= shown - 1
end
local function openMenu(kind, anchor, key, items, onPick, width, most, about)
  local sig = { key, tostring(width), tostring(about) }
  for _, item in ipairs(items) do
    sig[#sig + 1] = item == Kit.SEPARATOR and "-" or (tostring(item.words) .. "=" .. tostring(item.sub)
      .. "=" .. tostring(item.disabled))
  end
  sig = table.concat(sig, ";")
  local cached = made[kind]
  if not cached or cached.sig ~= sig then
    if cached then Kit.CloseMenu(cached.menu) end
    cached = { sig = sig }
    cached.menu = Kit.Menu(menuParent(), items, function(item) cached.onPick(item) end, width, most)
    made[kind] = cached
  end
  cached.onPick = onPick -- this opening's: its row's button and what the choices act on
  Kit.OpenMenu(cached.menu, anchor)
  cached.menu:ClearAllPoints()
  if Loot.OpensUp(anchor:GetParent()) then
    cached.menu:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, Kit.space.group)
  else
    cached.menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -Kit.space.group)
  end
  menuOf = key
  return cached.menu
end

-- The award menu for a row: its names at the kill, then those who weren't, greyed; choosing one
-- awards the copy to them (action "else") or gives it to them for disenchant/bank ("db").
local function openAward(anchor, key, action)
  local names = Loot.AwardList(key, action)
  if not names then return end
  local items, choices = { { words = names.title, disabled = true } }, {}
  for _, entry in ipairs(names.near) do
    choices[#choices + 1] = entry.char
    items[#items + 1] = { words = nameWords(entry.char), sub = entry.mark, id = #choices }
  end
  if #names.away > 0 and #names.near > 0 then items[#items + 1] = Kit.SEPARATOR end
  for _, entry in ipairs(names.away) do
    items[#items + 1] = { words = plain(entry.char), sub = Loot.AWAY, disabled = true }
  end
  -- A choice made after the raid, or the disenchant/bank pick, changed is refused (Loot.Act's expect).
  local raid = tostring(names.raid)
  Loot.awardMenu = openMenu("award", anchor, key, items, function(item)
    local char = choices[item.id]
    if not char then return end
    local _, why, meant = Loot.Act(key, action, nil, table.concat({ raid, action, char }, ";"), char)
    if why == "boss" then askBoss(anchor, key, action, meant, char) end
  end, action == "db" and DB_MENU or AWARD_MENU, AWARD_MOST, raid .. ";" .. action)
end

-- More's menu for a row: Award to someone else opens the award menu; Leave it for now changes nothing.
local function openMore(anchor, key)
  local model = anchor:GetParent().model
  local items = {}
  for _, choice in ipairs(Loot.MoreChoices(model)) do
    items[#items + 1] = choice == Kit.SEPARATOR and choice or { words = choice.words,
      sub = choice.reason or choice.sub, disabled = choice.reason ~= nil, id = choice.key }
  end
  Loot.moreMenu = openMenu("more", anchor, key, items, function(item)
    if item.id == "someone" then openAward(anchor, key, "else") end
    if item.id == "open" then Loot.Act(key, "open") end
  end, model.unresolved and MORE_MENU_WHY or MORE_MENU)
end

-- A row's Award, Disenchant/bank or More was clicked. Disenchant/bank with no pick remembered opens
-- the award menu.
local function onAction(button)
  local row = button:GetParent()
  if button.action == "more" or (button.action == "db" and not button.pick) then
    ns.Owed.PostWaiting()
    if button.action == "more" then return openMore(button, row.key) end
    return openAward(button, row.key, "db")
  end
  local action = button.action == "roll" and button.act or button.action
  local _, why, meant = Loot.Act(row.key, action)
  if why == "boss" then askBoss(button, row.key, action, meant) end
end

-- A row's inset, made once with its row.
local function newInset(row, parent)
  local inset = CreateFrame("Frame", nil, row)
  row.inset = inset
  inset:SetWidth(parent:GetWidth() - INSET_LEFT - SIDES)
  inset.box = Kit.BorderedBox(inset, Kit.radius.control, "line", "ink-850")
  inset.title = Kit.Text(inset, "buttonSmall", "fg-2")
  inset.title:SetPoint("TOPLEFT", inset, "TOPLEFT", INSET_SIDES, -INSET_TOP)
  inset.text = Kit.Text(inset, "help", "fg-2")
  inset.text:SetWidth(inset:GetWidth() - 2 * INSET_SIDES)
  inset.note = Kit.Text(inset, "help")
  inset.note:SetWidth(inset:GetWidth() - 2 * INSET_SIDES)
  inset.copies = {}
end

-- A row frame, made once and reused.
-- Hovering a row shows the game's item tooltip beside it, with ItemTooltip's reserves lines: the whole
-- item name is its first line, and the whole words of any cut text are added under it. Returns false
-- when the row has no item the game can show, so the caller falls back to its own tooltip.
local function showItemTip(row, extra)
  local model = row.model
  local link = model and (model.link or (model.item and model.item > 0 and "item:" .. model.item or nil))
  if not link then return false end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink(link)
  for _, text in ipairs(extra or {}) do GameTooltip:AddLine(text, 1, 1, 1, true) end
  GameTooltip:Show()
  row.itemTip = true
  return true
end

local function hideItemTip(row)
  if row.itemTip then GameTooltip:Hide() end
  row.itemTip = nil
end

-- A row redrawn for another item, or hidden, while hovered drops its tooltip.
local function fillTip(row, key)
  if row.key ~= key then hideItemTip(row) end
end

local function newRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(parent:GetWidth(), ROW)
  row.line = Kit.Line(row, "line-faint", parent:GetWidth(), 1)
  row.line:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
  row.bar = Kit.Line(row, "warn", BAR, ROW - 1, "ARTWORK")
  row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
  row.icon = newIcon(row)
  row.name = Kit.Text(row, "strong")
  row.hr = Kit.Pill(row, "hr", "HR")
  row.sr = Kit.Pill(row, "sr", "SR")
  row.tag = Kit.Tag(row, "Copy 1 of 2")
  row.group = Kit.StatusPill(row, "warn", Loot.GROUP_PILL)
  row.which = Kit.StatusPill(row, "warn", Loot.WHICH_PILL)
  row.rollPills = {}
  for state, pill in pairs(Loot.ROLL_PILLS) do
    row.rollPills[state] = Kit.StatusPill(row, pill[1], pill[2])
  end
  row.answer = Kit.Text(row, "body")
  row.pick = KitControls.Button(row, "primary", Loot.PICK, { small = true, onClick = function(self)
    ns.Owed.PostWaiting()
    local key = self:GetParent().key
    open[key] = not open[key] or nil
    ns.Window.Refresh()
  end })
  row.award = KitControls.Button(row, "primary", Loot.AWARD, { small = true, onClick = onAction })
  row.award.action = "award"
  row.roll = KitControls.Button(row, "primary", Loot.START_ROLL, { small = true, onClick = onAction })
  row.roll.action = "roll"
  row.db = KitControls.Button(row, "secondary", Loot.DB, { small = true, onClick = onAction })
  row.db.action = "db"
  row.council = KitControls.Button(row, "secondary", Loot.COUNCIL, { small = true, onClick = onAction })
  row.council.action = "council"
  row.lcaward = KitControls.Button(row, "primary", Loot.AWARD, { small = true, onClick = onAction })
  row.lcaward.action = "lcaward"
  row.lcPill = Kit.Pill(row, "council", Loot.COUNCIL)
  row.more = KitControls.Button(row, "quiet", "", { small = true, onClick = onAction })
  row.more.action = "more"
  row.more.caret = Kit.Image(row.more, "Icons\\Caret.tga", 8, 8, "fg-2")
  row.more.caret:SetPoint("CENTER", row.more, "CENTER", 0, 0)
  -- Disenchant/bank names the raid's pick in its tooltip, More says More choices; a greyed button
  -- shows its reason instead.
  for _, button in ipairs({ row.db, row.more }) do
    button:HookScript("OnEnter", function(self)
      if self.reason or not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      if self == row.db then GameTooltip:AddLine(Loot.DB) end
      GameTooltip:AddLine(self.tip)
      GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function(self) if not self.reason then GameTooltip:Hide() end end)
  end
  row.note = Kit.Text(row, "help", "warn")
  row:SetScript("OnClick", function(self)
    if not self.model or not self.model.group then return end
    open[self.key] = not open[self.key] or nil
    ns.Window.Refresh()
  end)
  -- Hovering a row shows the whole words of a cut name or answer, as the table does.
  row:SetScript("OnEnter", function(self)
    local lines, first = {}, nil
    for _, text in ipairs({ self.name, self.answer }) do
      if text.cut then
        lines[#lines + 1] = text.whole
        first = first or text
      end
    end
    if showItemTip(self, { self.answer.cut and self.answer.whole or nil }) then return end
    if not first then return end
    Kit.ShowTooltip(first, lines)
    Kit.sharedTooltip:ClearAllPoints()
    Kit.sharedTooltip:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 0, -Kit.space.group)
    self.tip = true
  end)
  row:SetScript("OnLeave", function(self)
    if self.tip then Kit.HideTooltip() end
    self.tip = nil
    hideItemTip(self)
  end)
  row:HookScript("OnHide", hideItemTip)

  newInset(row, parent)
  return row
end

-- Picks the bag copy (its id) for an unresolved drop. Each copy is picked by the loot master, never
-- by elimination: a copy left over may be one of their own that was in the bags before (#229 review).
function Loot.Pick(id, guid)
  if not ns.Drops.Pick(id, guid) then return false end
  open[id] = nil
  return true
end

-- The inset's bag buttons: one per copy the loot master can pick.
local function copyButton(row, i)
  local inset = row.inset
  if not inset.copies[i] then
    inset.copies[i] = KitControls.Button(inset, "secondary", "Bag 1, slot 1", { small = true,
      ground = "ink-850", onClick = function(self)
        local id = row.model and row.model.drop
        if id and self.guid then Loot.Pick(id, self.guid) end
        ns.Window.Refresh()
      end })
  end
  return inset.copies[i]
end

-- The roll-off's part of an inset (design B's roll-called, roll-done, roll-tie and roll-hidden): a
-- small table of the players with their rolls (a field for each roll while the game hides them), then
-- the hint with Call again and Stop. Made once with its inset.
local function newRollLine(part, row)
  local inset = row.inset
  local line = CreateFrame("Button", nil, inset)
  line.fill = Kit.Line(line, "teal-wash", 10, 10, "BACKGROUND")
  line.sep = Kit.Line(line, "line-faint", 10, 1)
  line.name = Kit.Text(line, "body", "fg-2")
  line.hr, line.sr = Kit.Pill(line, "hr", "HR"), Kit.Pill(line, "sr", "SR")
  line.roll = Kit.Text(line, "body", "fg-2")
  line.ms, line.os = Kit.Tag(line, "MS"), Kit.Tag(line, "OS")
  line.won = Kit.Text(line, "body", "fg-2")
  line.voidTag = Kit.Text(line, "help", "fg-3")
  line.void = KitControls.Button(line, "quiet", Loot.DONT_COUNT, { small = true, ground = "ink-850",
    onClick = function()
      if line.entry then Loot.CountRoll(row.key, line.entry.name, line.entry.voided ~= nil) end
    end })
  line.field = KitControls.Field(line, MINI.fieldWidth, {})
  line.field:HookScript("OnTextChanged", function(self, byUser)
    if byUser and line.entry then Loot.TypeRoll(row.key, line.entry.name, self:GetText()) end
  end)
  line:SetScript("OnClick", function(self)
    if self.entry then Loot.PickRoll(row.key, self.entry.name) end
  end)
  part.lines[#part.lines + 1] = line
  return line
end

local function rollPart(row)
  local inset = row.inset
  if inset.rollPart then return inset.rollPart end
  local part = { lines = {}, cols = {} }
  for i = 1, 4 do part.cols[i] = Kit.Text(inset, "label", "fg-3") end
  part.rule = Kit.Line(inset, "line", 10, 1)
  part.hint = Kit.Text(inset, "help", "fg-3")
  part.call = KitControls.Button(inset, "quiet", Loot.CALL_AGAIN, { small = true, ground = "ink-850",
    onClick = function() Loot.Act(row.key, "call") end })
  part.stop = KitControls.Button(inset, "quiet", Loot.STOP, { small = true, ground = "ink-850",
    onClick = function() Loot.Act(row.key, "stop") end })
  inset.rollPart = part
  return part
end

local ROLL_COLS = { "Player", "Reserve", "Roll", "Won tonight" }

-- Fills the roll-off's part with its words: the heading, the table and the hint.
local function rollWords(row, roll)
  local inset, part = row.inset, rollPart(row)
  local hidden = roll.state == "hidden"
  Kit.SetText(inset.title, plain(roll.heading) .. hex("fg-3") .. " · called in " .. roll.chat .. " at "
    .. roll.at .. (roll.state == "tie" and " · tie re-rolls only the tied players" or "") .. "|r")
  inset.text:Hide()
  inset.note:Hide()
  part.shown = #roll.entries
  part.hidden = hidden
  for i, col in ipairs(part.cols) do
    local words = ROLL_COLS[i]
    if hidden then words = ({ ROLL_COLS[1], ROLL_COLS[3] })[i] end
    col:SetShown(words ~= nil)
    if words then Kit.SetText(col, words) end
  end
  for i, e in ipairs(roll.entries) do
    local line = part.lines[i] or newRollLine(part, row)
    line.entry = e
    local top = roll.winner == e
    if roll.state == "tie" then
      for _, t in ipairs(roll.top) do top = top or t == e end
    end
    line.fill:SetShown(top)
    line.sep:SetShown(i < #roll.entries)
    Kit.SetText(line.name, nameWords(e.name))
    line.hr:SetShown(not hidden and e.mark == "HR")
    line.sr:SetShown(not hidden and e.mark == "SR")
    line.roll:SetShown(not hidden)
    line.ms:SetShown(not hidden and e.spec == "MS")
    line.os:SetShown(not hidden and e.spec == "OS")
    line.won:SetShown(not hidden)
    local canVoid = not hidden and e.roll ~= nil
    line.void:SetShown(canVoid)
    line.voidTag:SetShown(canVoid and e.voided ~= nil)
    if canVoid then
      Kit.SetText(line.void.label, e.voided and Loot.COUNT_IT or Loot.DONT_COUNT)
      Kit.SetText(line.voidTag, Loot.NOT_COUNTED)
      local reason = not ns.Popup.IsLootMaster() and Loot.ONLY_LM or nil
      if reason then
        KitControls.DisableButton(line.void, reason, "tooltip")
      elseif line.void.reason then
        KitControls.EnableButton(line.void)
      end
    end
    -- A voided roll's entry is greyed whole, its Don't count note and button left as they are.
    local dim = e.voided and KitControls.DISABLED_ALPHA or 1
    for _, piece in ipairs({ line.name, line.hr, line.sr, line.roll, line.ms, line.os, line.won }) do
      piece:SetAlpha(dim)
    end
    line.field:SetShown(hidden)
    if hidden then
      if line.field:GetText() ~= e.text then line.field:SetText(e.text) end
    else
      Kit.SetText(line.roll, e.roll and tostring(e.roll) or (e.passed and "Passed" or "Not rolled yet"))
      line.roll:SetTextColor(Kit.Color(e.roll and not e.voided and "fg-2" or "fg-3"))
      Kit.SetText(line.won, tostring(e.won))
    end
    line:Show()
  end
  for i = #roll.entries + 1, #part.lines do part.lines[i]:Hide() end
  Kit.SetText(part.hint, roll.hint)
  if roll.again then
    KitControls.DisableButton(part.call, roll.again, "tooltip")
  elseif part.call.reason then
    KitControls.EnableButton(part.call)
  end
end

-- What a row's inset says: the roll-off, the group at its kill, or which copy is which.
local function insetWords(row, model, roll, council)
  local inset = row.inset
  for _, button in ipairs(inset.copies) do button:Hide() end
  inset.picks = {}
  inset.rolling = roll ~= nil
  inset.council = council
  local part = inset.rollPart
  if part and not roll then
    for _, piece in ipairs({ part.rule, part.hint, part.call, part.stop }) do piece:Hide() end
    for _, col in ipairs(part.cols) do col:Hide() end
    for _, line in ipairs(part.lines) do line:Hide() end
  end
  -- The council's table (#233), made with its first council.
  if council then
    inset.table = inset.table or ns.CouncilTable.New(inset)
    ns.CouncilTable.Fill(inset.table, council)
    for _, piece in ipairs({ inset.title, inset.text, inset.note }) do piece:Hide() end
    return
  end
  if inset.table then ns.CouncilTable.Hide(inset.table) end
  inset.title:Show()
  if roll then
    rollWords(row, roll)
  elseif model.unresolved then
    Kit.SetText(inset.title, "Which " .. plain(model.name) .. " is "
      .. (model.index and ("copy " .. model.index) or "this copy") .. "?")
    inset.text:Hide()
    local n = 0
    for _, c in ipairs(unclaimed(model.item)) do
      if c.guid then
        n = n + 1
        local button = copyButton(row, n)
        button.guid = c.guid
        Kit.SetText(button.label, string.format("Bag %d, slot %d", c.bag + 1, c.slot))
        button:Show()
        inset.picks[n] = button
      end
    end
    Kit.SetText(inset.note, "Both are the same item; picking one tells the add-on which copy goes to whom.")
    inset.note:Show()
  else
    local group = model.group
    Kit.SetText(inset.title, "The group at " .. plain(group.boss or "the kill") .. " isn't fully known.")
    local recorded
    if group.size and group.size > group.recorded then
      local missing = group.size - group.recorded
      recorded = string.format("The add-on recorded %d of %d players at the kill (%d %s out of range). ",
        group.recorded, group.size, missing, missing == 1 and "was" or "were")
    else
      recorded = string.format("The add-on recorded %d players at the kill; some names couldn't be read. ",
        group.recorded)
    end
    Kit.SetText(inset.text, recorded .. Loot.ELIGIBILITY)
    inset.text:Show()
    inset.note:Hide()
  end
end

-- Shows a row's buttons from Loot.Actions, each enabled or greyed with its reason.
local function fillActions(row, model, lootMaster)
  row.actions = {}
  local shown = {}
  for _, a in ipairs(Loot.Actions(model, lootMaster)) do
    local button = row[a.key]
    shown[a.key] = true
    if a.reason then
      KitControls.DisableButton(button, a.reason, "tooltip")
    elseif button.reason then
      KitControls.EnableButton(button)
    end
    button.tip, button.pick = a.tip, a.pick
    if a.key == "roll" or a.key == "lcaward" then
      button.act = a.act
      Kit.SetText(button.label, a.words)
    end
    row.actions[#row.actions + 1] = button
  end
  for _, key in ipairs({ "pick", "award", "roll", "lcaward", "council", "db", "more" }) do
    row[key]:SetShown(shown[key] == true)
  end
end

-- Fills a row from its model; its sizes are fitted in layRow.
local function fillRow(row, model, first, lootMaster)
  fillTip(row, model.key)
  row.model, row.key = model, model.key
  row.line:SetShown(not first)
  local roll = not model.unresolved and Loot.Roll(model) or nil
  row.bar:SetShown(model.group ~= nil or model.unresolved ~= nil
    or (roll ~= nil and (roll.state == "tie" or roll.state == "hidden")))
  paintIcon(row.icon, model)
  row.hr:SetShown(model.kind == "hr" or model.kind == "hrroll")
  row.sr:SetShown(model.kind == "sr" or model.kind == "srroll")
  row.tag:SetShown(model.copy ~= nil)
  if model.copy then tagWords(row.tag, model.copy) end
  row.group:SetShown(model.group ~= nil)
  row.which:SetShown(model.unresolved ~= nil)
  for state, pill in pairs(row.rollPills) do pill:SetShown(roll ~= nil and roll.state == state) end
  local council = not roll and councilOf(model) or nil
  row.lcPill:SetShown(council ~= nil)
  fillActions(row, model, lootMaster)
  row.note:SetShown(notes[model.key] ~= nil)
  if notes[model.key] then Kit.SetText(row.note, notes[model.key]) end
  row.inset:SetShown(roll ~= nil or council ~= nil or (open[model.key] == true and (model.group ~= nil
    or model.unresolved ~= nil)))
  if row.inset:IsShown() then insetWords(row, model, roll, council) end
  row:Show()
end

-- Lays the roll-off's part out inside its inset, from the heading down. Returns the inset's height, or
-- false to try again once the fonts have loaded.
local function layRollPart(inset)
  local part = inset.rollPart
  local inner = inset:GetWidth() - 2 * INSET_SIDES
  local h = INSET_TOP + Kit.type.buttonSmall.size + INSET_GAP
  local hidden = part.hidden
  -- The columns: Player, Reserve, Roll and Won tonight (right-aligned numbers), or Player and Roll.
  local rollRight = hidden and inner - MINI.sides or inner - 170
  local function place(text, x, y, right)
    text:ClearAllPoints()
    text:SetJustifyH(right and "RIGHT" or "LEFT")
    text:SetPoint(right and "RIGHT" or "LEFT", inset, "TOPLEFT", INSET_SIDES + x, y)
  end
  local at = { { MINI.sides }, { 300 }, { rollRight, true }, { inner - MINI.sides, true } }
  if hidden then at = { { MINI.sides }, { rollRight, true } } end
  for i, col in ipairs(part.cols) do
    if at[i] and col:IsShown() then place(col, at[i][1], -(h + MINI.head / 2), at[i][2]) end
  end
  part.rule:SetWidth(inner)
  part.rule:ClearAllPoints()
  part.rule:SetPoint("TOPLEFT", inset, "TOPLEFT", INSET_SIDES, -(h + MINI.head))
  part.rule:Show()
  h = h + MINI.head + 1
  local tall = hidden and MINI.field or MINI.row
  for i = 1, part.shown do
    local line = part.lines[i]
    line:SetSize(inner, tall)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", inset, "TOPLEFT", INSET_SIDES, -h)
    line.fill:SetSize(inner, tall)
    line.fill:ClearAllPoints()
    line.fill:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
    line.sep:SetWidth(inner)
    line.sep:ClearAllPoints()
    line.sep:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 0, 0)
    line.name:ClearAllPoints()
    line.name:SetPoint("LEFT", line, "LEFT", MINI.sides, 0)
    for _, pill in ipairs({ line.hr, line.sr }) do
      pill:ClearAllPoints()
      pill:SetPoint("LEFT", line, "LEFT", 300, 0)
    end
    if hidden then
      line.field:ClearAllPoints()
      line.field:SetPoint("RIGHT", line, "RIGHT", -MINI.sides, 0)
    else
      -- Don't count / Count it sits left of the spec tag, with its note to the left of it.
      local w = Kit.Width(line.void.label)
      if not w then return false end
      line.void:SetWidth(w + 2 * Kit.size.buttonSmall.sides)
      line.void:ClearAllPoints()
      line.void:SetPoint("RIGHT", line, "LEFT", rollRight - 90, 0)
      line.voidTag:ClearAllPoints()
      line.voidTag:SetPoint("RIGHT", line.void, "LEFT", -Kit.space.controls, 0)
      line.roll:ClearAllPoints()
      line.roll:SetJustifyH("RIGHT")
      line.roll:SetPoint("RIGHT", line, "LEFT", rollRight, 0)
      for _, tag in ipairs({ line.ms, line.os }) do
        tag:ClearAllPoints()
        tag:SetPoint("RIGHT", line.roll, "LEFT", -8, 0)
      end
      line.won:ClearAllPoints()
      line.won:SetJustifyH("RIGHT")
      line.won:SetPoint("RIGHT", line, "RIGHT", -MINI.sides, 0)
    end
    h = h + tall
  end
  -- The hint, with Call again and Stop at the right.
  local widths = 0
  for _, button in ipairs({ part.call, part.stop }) do
    local w = Kit.Width(button.label)
    if not w then return false end
    button:SetWidth(w + 2 * Kit.size.buttonSmall.sides)
    widths = widths + button:GetWidth() + Kit.space.controls
  end
  part.hint:SetWidth(inner - widths)
  if not Kit.Width(part.hint) then return false end
  local hintHeight = math.ceil(part.hint:GetStringHeight())
  local band = math.max(hintHeight, Kit.size.buttonSmall.height)
  h = h + INSET_GAP + 2
  part.hint:ClearAllPoints()
  part.hint:SetPoint("LEFT", inset, "TOPLEFT", INSET_SIDES, -(h + band / 2))
  part.hint:Show()
  part.stop:ClearAllPoints()
  part.stop:SetPoint("RIGHT", inset, "TOPRIGHT", -INSET_SIDES, -(h + band / 2))
  part.call:ClearAllPoints()
  part.call:SetPoint("RIGHT", part.stop, "LEFT", -Kit.space.controls, 0)
  part.stop:Show()
  part.call:Show()
  return h + band + INSET_TOP
end

-- Lays out what goes under a row's two lines: a refusal's note and the inset. Returns the row's
-- height, or false to try again.
local function layExtras(row, room)
  local top = ROW
  if row.note:IsShown() then
    row.note:SetWidth(room)
    if not Kit.Width(row.note) then return false end
    row.note:ClearAllPoints()
    row.note:SetPoint("TOPLEFT", row, "TOPLEFT", SIDES, -NOTE_AT)
    top = NOTE_AT + math.ceil(row.note:GetStringHeight()) + NOTE_BELOW
  end
  local height = top
  local inset = row.inset
  if inset:IsShown() then
    local h = INSET_TOP + Kit.type.buttonSmall.size + INSET_GAP
    local below = inset.text:IsShown() and inset.text or inset.note
    if inset.council then
      h = ns.CouncilTable.Lay(inset.table, inset:GetWidth(), INSET_SIDES)
      if not h then return false end
      inset:SetHeight(h)
      inset:ClearAllPoints()
      inset:SetPoint("TOPLEFT", row, "TOPLEFT", INSET_LEFT, -(top - 1))
      return top - 1 + h + SIDES
    end
    if inset.rolling then
      h = layRollPart(inset)
      if not h then return false end
      -- A roll-off's words are in its heading, whose width fits the inset.
      inset:SetHeight(h)
      inset:ClearAllPoints()
      inset:SetPoint("TOPLEFT", row, "TOPLEFT", INSET_LEFT, -(top - 1))
      return top - 1 + h + SIDES
    end
    if inset.text:IsShown() then
      if not Kit.Width(inset.text) then return false end
      inset.text:ClearAllPoints()
      inset.text:SetPoint("TOPLEFT", inset, "TOPLEFT", INSET_SIDES, -h)
      h = h + math.ceil(inset.text:GetStringHeight())
    else
      local bx = INSET_SIDES
      for _, button in ipairs(inset.picks) do
        local w = Kit.Width(button.label)
        if not w then return false end
        button:SetWidth(w + 2 * Kit.size.buttonSmall.sides)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", inset, "TOPLEFT", bx, -h)
        bx = bx + button:GetWidth() + Kit.space.controls
      end
      if #inset.picks > 0 then h = h + Kit.size.buttonSmall.height + Kit.space.controls end
      if not Kit.Width(below) then return false end
      below:ClearAllPoints()
      below:SetPoint("TOPLEFT", inset, "TOPLEFT", INSET_SIDES, -h)
      h = h + math.ceil(below:GetStringHeight())
    end
    h = h + INSET_TOP
    inset:SetHeight(h)
    inset:ClearAllPoints()
    inset:SetPoint("TOPLEFT", row, "TOPLEFT", INSET_LEFT, -(top - 1))
    height = top - 1 + h + SIDES
  end
  return height
end

-- Lays a row out once the fonts have loaded; returns its height, or false to try again.
local function layRow(row, y)
  local model = row.model
  local inner = row:GetWidth()
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", 0, -y)
  local mid = -(TOP + LINE1 / 2)
  row.icon:ClearAllPoints()
  row.icon:SetPoint("LEFT", row, "TOPLEFT", SIDES, mid)
  if row.name:SetFont(Kit.FontFile(ITEM_FONT), ITEM_SIZE, "") == false then return false end
  row.name:SetTextColor(1, 1, 1)
  local room = inner - 2 * SIDES - ACTIONS
  -- The pills after the name, each 8 apart, the tag's width fitted to its words.
  local pills, width = {}, 0
  if row.tag:IsShown() then
    local w = Kit.Width(row.tag.text)
    if not w then return false end
    row.tag:SetWidth(w + 12)
  end
  for _, pill in ipairs({ row.hr, row.sr, row.tag, row.lcPill, row.group, row.which, row.rollPills.called,
    row.rollPills.done, row.rollPills.tie, row.rollPills.hidden }) do
    if pill:IsShown() then
      if pill:GetWidth() <= 0 then return false end
      pills[#pills + 1] = pill
      width = width + PILL_GAP + pill:GetWidth()
    end
  end
  local nameRoom = room - ICON - ICON_GAP - width
  if fit(row.name, { { model.name, model.colour } }, nameRoom) == false then return false end
  local x = SIDES + ICON + ICON_GAP
  row.name:ClearAllPoints()
  row.name:SetPoint("LEFT", row, "TOPLEFT", x, mid)
  x = x + row.name:GetStringWidth()
  for _, pill in ipairs(pills) do
    x = x + PILL_GAP
    pill:ClearAllPoints()
    pill:SetPoint("LEFT", row, "TOPLEFT", x, mid)
    x = x + pill:GetWidth()
  end
  row.answer:ClearAllPoints()
  row.answer:SetPoint("TOPLEFT", row, "TOPLEFT", SIDES, -(TOP + LINE1 + LINE_GAP))
  if fit(row.answer, Loot.AnswerParts(model), room) == false then return false end
  -- The actions from the right edge, design B's 6 apart.
  local right = -SIDES
  for i = #row.actions, 1, -1 do
    local button = row.actions[i]
    local w = button == row.more and MORE_WIDTH or Kit.Width(button.label)
    if not w then return false end
    button:SetWidth(button == row.more and w or (w + 2 * Kit.size.buttonSmall.sides))
    button:ClearAllPoints()
    button:SetPoint("RIGHT", row, "TOPRIGHT", right, -(ROW - 1) / 2)
    right = right - button:GetWidth() - ACTION_GAP
  end

  local height = layExtras(row, room)
  if not height then return false end
  row:SetHeight(height)
  row.bar:SetHeight(height - 1)
  return height
end

-- The More menu's lists, drawn as menus under its button (design B's to-trade-menu): the people who
-- rolled (with their rolls), the other reserve holders, then Everyone at the kill… in pages of 10.
-- Made again only when its names change.
local elseMenu, elseSig = nil, nil

local function openElse(anchor, id, page)
  local lists = Loot.ElseList(id)
  if not lists then return end
  local items, choices = { { words = Loot.ELSE_TITLE, disabled = true } }, {}
  local function add(entry, sub)
    items[#items + 1] = { words = nameWords(entry.char), sub = sub, id = #choices + 1 }
    choices[#choices + 1] = entry
  end
  if page then
    local first = (page - 1) * ELSE_PAGE
    for i = first + 1, math.min(first + ELSE_PAGE, #lists.everyone) do add(lists.everyone[i]) end
    if #lists.everyone > ELSE_PAGE then
      items[#items + 1] = { words = Loot.ELSE_MORE, id = "more" }
    end
  else
    for _, entry in ipairs(lists.rolled) do add(entry, "rolled " .. entry.roll) end
    if #lists.rolled > 0 and #lists.others > 0 then items[#items + 1] = Kit.SEPARATOR end
    for _, entry in ipairs(lists.others) do add(entry) end
    if #lists.everyone > 0 then
      if #lists.rolled + #lists.others > 0 then items[#items + 1] = Kit.SEPARATOR end
      items[#items + 1] = { words = Loot.ELSE_EVERYONE, id = "everyone" }
    elseif #choices == 0 then
      items[#items + 1] = { words = Loot.ELSE_NOBODY, disabled = true }
    end
  end
  local sig = id .. ";" .. tostring(page)
  for _, item in ipairs(items) do sig = sig .. ";" .. tostring(item.words) .. "=" .. tostring(item.sub) end
  if elseSig ~= sig then
    if elseMenu then Kit.CloseMenu(elseMenu) end
    elseMenu = Kit.Menu(menuParent(), items, function(item)
      if item.id == "everyone" then return openElse(anchor, id, 1) end
      if item.id == "more" then
        return openElse(anchor, id, page * ELSE_PAGE >= #lists.everyone and 1 or page + 1)
      end
      if type(item.id) == "number" then Loot.TradeAct(id, "else", choices[item.id]) end
    end)
    elseSig = sig
  end
  Kit.OpenMenu(elseMenu, anchor)
  elseMenu:ClearAllPoints()
  elseMenu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -Kit.space.group)
  Loot.elseMenu = elseMenu
end

-- A To trade row's button was clicked.
local function onTradeAction(button)
  local row = button:GetParent()
  local action = button.action
  if action == "pick" then
    ns.Owed.PostWaiting()
    open[row.key] = not open[row.key] or nil
    ns.Window.Refresh()
  elseif action == "more" then
    ns.Owed.PostWaiting()
    openElse(button, row.key)
  else
    Loot.TradeAct(row.key, action)
  end
end

local function newTradeRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetSize(parent:GetWidth(), ROW)
  row.line = Kit.Line(row, "line-faint", parent:GetWidth(), 1)
  row.line:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
  row.bar = Kit.Line(row, "warn", BAR, ROW - 1, "ARTWORK")
  row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
  row.trade = Kit.Text(row, "strong")
  Kit.SetText(row.trade, "Trade")
  row.icon = newIcon(row)
  row.name = Kit.Text(row, "strong")
  row.to = Kit.Text(row, "strong")
  Kit.SetText(row.to, "to")
  row.winner = Kit.Text(row, "strong")
  row.which = Kit.StatusPill(row, "warn", Loot.WHICH_PILL)
  row.answer = Kit.Text(row, "body")
  row.time = Kit.Text(row, "buttonSmall")
  row.time:SetJustifyH("RIGHT")
  row.under = Kit.Text(row, "help")
  row.under:SetJustifyH("RIGHT")
  Kit.SetText(row.under, "left")
  row:SetScript("OnEnter", function(self)
    showItemTip(self, { self.answer.cut and self.answer.whole or nil })
  end)
  row:SetScript("OnLeave", hideItemTip)
  row:HookScript("OnHide", hideItemTip)
  for _, b in ipairs({ { "pick", "secondary", Loot.PICK }, { "done", "quiet", Loot.HANDED },
    { "undo", "quiet", Loot.UNDO }, { "more", "quiet", Loot.MORE_TIP } }) do
    row[b[1]] = KitControls.Button(row, b[2], b[3], { small = true, onClick = onTradeAction })
    row[b[1]].action = b[1]
  end
  row.more.caret = Kit.Image(row.more, "Icons\\Caret.tga", 8, 8, "fg-2")
  row.more.caret:SetPoint("CENTER", row.more, "CENTER", 0, 0)
  for _, key in ipairs({ "done", "undo", "more" }) do
    local button = row[key]
    -- A button's tooltip names what it does; a greyed one shows its reason instead.
    button:HookScript("OnEnter", function(self)
      if self.reason or not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.tipTitle)
      if self.tipTitle ~= self.tip then GameTooltip:AddLine(self.tip) end
      GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function(self) if not self.reason then GameTooltip:Hide() end end)
  end
  row.note = Kit.Text(row, "help", "warn")
  newInset(row, parent)
  return row
end

local function fillTradeRow(row, model, first, lootMaster)
  fillTip(row, model.key)
  row.model, row.key = model, model.key
  row.line:SetShown(not first)
  row.bar:SetShown(model.tone ~= nil)
  if model.tone then row.bar:SetColorTexture(Kit.Color(model.tone)) end
  paintIcon(row.icon, model)
  row.which:SetShown(model.unresolved ~= nil)
  Kit.SetText(row.time, model.time[1])
  row.time:SetTextColor(Kit.Color(model.time[2]))
  row.under:SetShown(model.under ~= nil)
  row.actions = {}
  local shown = {}
  for _, a in ipairs(Loot.TradeActions(model, lootMaster)) do
    local button = row[a.key]
    shown[a.key] = true
    Kit.SetText(button.label, a.words)
    if a.reason then
      KitControls.DisableButton(button, a.reason, "tooltip")
    elseif button.reason then
      KitControls.EnableButton(button)
    end
    button.tip, button.tipTitle = a.tip, a.words ~= "" and a.words or a.tip
    row.actions[#row.actions + 1] = button
  end
  for _, key in ipairs({ "pick", "done", "undo", "more" }) do row[key]:SetShown(shown[key] == true) end
  row.note:SetShown(notes[model.key] ~= nil)
  if notes[model.key] then Kit.SetText(row.note, notes[model.key]) end
  row.inset:SetShown(open[model.key] == true and model.unresolved ~= nil)
  if row.inset:IsShown() then insetWords(row, model) end
  row:Show()
end

local TIME_WIDTH, TIME_GAP = 84, 12

-- Lays a To trade row out; returns its height, or false to try again. Line 1 reads "Trade [icon]
-- item to winner", line 2 says why; from the right: the buttons, then the time left.
local function layTradeRow(row, y)
  local model = row.model
  local inner = row:GetWidth()
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", 0, -y)
  local mid = -(TOP + LINE1 / 2)
  -- The buttons from the right edge, 6 apart; More is a square with the caret.
  local right = -SIDES
  for i = #row.actions, 1, -1 do
    local button = row.actions[i]
    local w = button == row.more and MORE_WIDTH or Kit.Width(button.label)
    if not w then return false end
    button:SetWidth(button == row.more and w or (w + 2 * Kit.size.buttonSmall.sides))
    button:ClearAllPoints()
    button:SetPoint("RIGHT", row, "TOPRIGHT", right, -(ROW - 1) / 2)
    right = right - button:GetWidth() - ACTION_GAP
  end
  local timeRight = right + ACTION_GAP - TIME_GAP
  row.time:ClearAllPoints()
  row.time:SetPoint("RIGHT", row, "TOPRIGHT", timeRight, mid)
  row.under:ClearAllPoints()
  row.under:SetPoint("RIGHT", row, "TOPRIGHT", timeRight, -(TOP + LINE1 + LINE_GAP + 6))
  if not Kit.Width(row.time) then return false end
  row.time:SetWidth(TIME_WIDTH)
  local avail = inner + timeRight - TIME_WIDTH - TIME_GAP
  local room = avail - SIDES
  -- Line 1.
  row.icon:ClearAllPoints()
  row.trade:ClearAllPoints()
  row.trade:SetPoint("LEFT", row, "TOPLEFT", SIDES, mid)
  local tradeW, toW = Kit.Width(row.trade), Kit.Width(row.to)
  if not (tradeW and toW) then return false end
  row.icon:SetPoint("LEFT", row, "TOPLEFT", SIDES + tradeW + ICON_GAP, mid)
  for _, text in ipairs({ row.name, row.winner }) do
    if text:SetFont(Kit.FontFile(ITEM_FONT), ITEM_SIZE, "") == false then return false end
    text:SetTextColor(1, 1, 1)
  end
  local pill = 0
  if row.which:IsShown() then
    if row.which:GetWidth() <= 0 then return false end
    pill = PILL_GAP + row.which:GetWidth()
  end
  local x = SIDES + tradeW + ICON_GAP + ICON + ICON_GAP
  local names = avail - x - 2 * ICON_GAP - toW - pill
  -- The winner keeps what it needs up to a share of the room; the item takes the rest.
  if fit(row.winner, { who(model.char) }, names) == false then return false end
  local winnerW = row.winner:GetStringWidth()
  local itemRoom = math.max(names - winnerW, 120)
  if winnerW > names - itemRoom then
    if fit(row.winner, { who(model.char) }, math.max(names - itemRoom, 60)) == false then return false end
    winnerW = row.winner:GetStringWidth()
  end
  local nameRoom = math.max(names - winnerW, 60)
  if fit(row.name, { { model.name, model.colour } }, nameRoom) == false then return false end
  row.name:ClearAllPoints()
  row.name:SetPoint("LEFT", row, "TOPLEFT", x, mid)
  x = x + row.name:GetStringWidth() + ICON_GAP
  row.to:ClearAllPoints()
  row.to:SetPoint("LEFT", row, "TOPLEFT", x, mid)
  x = x + toW + ICON_GAP
  row.winner:ClearAllPoints()
  row.winner:SetPoint("LEFT", row, "TOPLEFT", x, mid)
  x = x + winnerW
  if row.which:IsShown() then
    row.which:ClearAllPoints()
    row.which:SetPoint("LEFT", row, "TOPLEFT", x + PILL_GAP, mid)
  end
  -- Line 2.
  row.answer:ClearAllPoints()
  row.answer:SetPoint("TOPLEFT", row, "TOPLEFT", SIDES, -(TOP + LINE1 + LINE_GAP))
  if fit(row.answer, model.parts, room) == false then return false end
  local height = layExtras(row, room)
  if not height then return false end
  row:SetHeight(height)
  row.bar:SetHeight(height - 1)
  return height
end

-- Awards (#246) ----------------------------------------------------------------------------------

-- The selected raid's awards by boss, as design B's awards state draws them: Time, Item, Winner, How,
-- Roll and Status, an action on the right, and under a row what needs saying or choosing (Not
-- confirmed's three choices). Loot.AwardsView is the model; Loot.AwardAct, Loot.TogglePicker,
-- Loot.PickChoice and Loot.PostCorrection are what a click does. Only the loot master's actions are
-- enabled. Pick winner's picker is drawn from Popup.Picker; design B doesn't show it, so it is built
-- from the toolkit's pickers, menus, fields and buttons, under its row.
Loot.AWARDS_HINT = "Every award for %s tonight, sent to the other officers and Raid Leads and, through the"
  .. " helper, to the site."
Loot.AWARDS_RUN = "this run"
Loot.STATUS = {
  trade = { "warn", "To trade" }, given = { "ok", "Handed over" }, notconf = { "warn", "Not confirmed" },
  winner = { "warn", "Needs a winner" }, answer = { "warn", "Needs an answer" },
  undone = { "neutral", "Undone" }, waiting = { "neutral", "Waiting for the game" },
}
Loot.UNDONE_AFTER, Loot.LOOT_MENU = "Undone after it left the corpse", "· loot menu"
Loot.NOT_CONFIRMED = "The game didn't confirm %s got it."
Loot.NOT_CONFIRMED_DB = "The game didn't confirm the hand-out."
Loot.CHOICES = { { "tryagain", "Try again" }, { "giveelse", "Someone else" },
  { "nothandedout", "Not handed out" } }
Loot.PICK_WINNER, Loot.ANSWER = "Pick winner", "Answer"
Loot.PRACTICE_GROUP, Loot.PRACTICE_NOTE = "Practice awards", "never sent to the guild site"
Loot.OTHER_BOSS = "Other"
Loot.PICK_NONE, Loot.PICK_SOMEONE, Loot.PICK_MEMBER = "Choose who has it now", "Someone else in the raid",
  "Choose a raid member"
Loot.PICK_AGAIN = "had it before: cancels the undo"
Loot.PICK_NOTE_WORDS, Loot.PICK_NOTE_HINT = "Note for the guild site", "Optional. Never posted in chat."
Loot.FIGHT_WAIT, Loot.BAD_ROLL = "waits for the fight to end", "A roll is 1 to 100."

local TBL_ROW, TBL_HEAD, GROUP_HEAD, GROUP_GAP, SUB_PAD = Kit.size.table.row, Kit.size.table.header, 30, 14, 8
local CELL = Kit.size.table.sides
-- The columns' widths (design B's, the item column the rest of the list's width) and their left edges.
local AW = { time = 56, item = 158, winner = 196, how = 128, roll = 44, status = 132, action = 104 }
local AX, ORDER = {}, { "time", "item", "winner", "how", "roll", "status", "action" }
do
  local x = 0
  for _, key in ipairs(ORDER) do AX[key], x = x, x + AW[key] end
end
local HOW_KIND = { HR = "hr", SR = "sr", LOOT_COUNCIL = "council", DISENCHANT_BANK = "tag" }
local HOW_WORDS = { hr = "HR", sr = "SR", council = "Loot council", tag = "Disenchant/bank" }

local openPractice = false -- the practice group's rows show only once it is opened
local picking              -- the open picker: { key, pick (Popup.Picker's pick) }
local unposted             -- a correction recorded but not posted: the window's note

local function codeRGB(code)
  local function part(from) return tonumber(code:sub(from, from + 1), 16) / 255 end
  return part(5), part(7), part(9)
end

local function awardBoss(snapshot, id)
  if id == nil then return Loot.OTHER_BOSS end
  for _, boss in ipairs(snapshot and snapshot.bosses or {}) do
    if boss.id == id then return plain(boss.name) end
  end
  return plain(id)
end

local function awardCount(n) return n .. (n == 1 and " award" or " awards") end

-- A row's greyed reason for an action only the loot master may take, or nil when it is enabled.
local function onlyMaster(allowed) return not allowed and Loot.ONLY_CHANGE or nil end

-- One award as a row: { key, at, time, boss, item (id), name, colour, icon, winner (plain), char, how =
-- { kind, words }, roll, status (a key of Loot.STATUS), voided, undo, pick, choices, sub = { text,
-- refusal }, winnerNote (instead of a winner) }; an action is { reason } (nil when enabled), choices
-- is { { action, words, reason } }.
local function awardRow(snapshot, award, practice, owed, me)
  local row = { key = award.key, at = award.at, boss = awardBoss(snapshot, award.boss), bossId = award.boss,
    item = award.item,
    practice = practice, voided = award.voided and true or false, char = award.char,
    winner = award.char and plain(award.char) or nil, roll = award.roll,
    time = date(practice and "%a %H:%M" or "%H:%M", award.at) }
  describe(row)
  local method = award.method
  local kind = HOW_KIND[method]
  row.how = kind and { kind } or { "text", HOW[method] or (method and plain(method)) or "" }
  local confirmed = award.state == "confirmed" or award.state == "manual"
  local notConfirmed = award.state == "not-confirmed" and not award.voided
  local copy = owed[award.key] -- the drop still owed to the winner, if any
  local undoable = (confirmed or copy ~= nil) and not award.voided
  local needsWinner = award.voided and award.state == "confirmed" and not award.replacedBy
  row.status = needsWinner and "winner" or notConfirmed and "notconf" or award.voided and "undone"
    or copy and "trade" or award.state == "announced" and "waiting" or "given"
  -- A Test drop's award has no raid: whoever made it may undo it.
  local mine = me or (award.practice and not award.raid)
  local sub = {}
  if needsWinner then
    row.winner, row.winnerNote, row.how, row.roll = nil, Loot.UNDONE_AFTER, nil, nil
    row.pick = { reason = onlyMaster(me) }
    if award.voidReason then sub.text = plain(award.voidReason) end
  elseif award.voided then
    sub.text = award.voidReason and plain(award.voidReason)
      or ("Undone " .. date("%H:%M", award.voidedAt or award.at))
  elseif award.replaces and (ns.Records.Get(award.replaces) or {}).state == "confirmed" then
    sub.text = "Corrected " .. date("%H:%M", award.at)
  end
  if undoable and copy then
    -- An owed copy's award is undone through the ledger, which holds a line a boss fight blocks.
    row.undo = { reason = onlyMaster(me), copy = copy }
  elseif undoable then
    local button = ns.Popup.UndoButton()
    local fight = not button.enabled and (button.tooltip or Loot.FIGHT_REFUSAL) or nil
    row.undo = { reason = onlyMaster(mine) or fight }
  end
  if notConfirmed then
    sub.text = award.char and Loot.NOT_CONFIRMED:format(firstName(award.char)) or Loot.NOT_CONFIRMED_DB
    row.choices = {}
    local given = me and ns.Popup.Choices(award.key).buttons
    for i, choice in ipairs(Loot.CHOICES) do
      local reason = onlyMaster(me)
      if given and not given[i].enabled then reason = given[i].tooltip or Loot.COULDNT end
      row.choices[i] = { action = choice[1], words = choice[2], reason = reason }
    end
  end
  if notConfirmed or undoable then sub.refusal = ns.Popup.Refusal(award.key) end
  if sub.text or sub.refusal then row.sub = sub end
  return row
end

local function byAt(a, b) return a.at < b.at end

-- What the Awards tab shows: { empty = true } with nothing to list, else { groups = { { heading, count,
-- practice, rows } } }, one group for each boss in the order of the kills (a boss's first award), then
-- the practice group: practice awards of the raid, and with practice mode on a Test drop's, whichever
-- raid is selected. A hand-out from the game's loot menu put off (OutsideHandout.Unanswered) is a row
-- with status "answer" and its `handout`. The open picker's model is the `picker` of its row.
function Loot.AwardsView()
  local raidId = ns.Selection.Status().activeRaid
  local snapshot = raidId and ns.Raids.Get(raidId)
  local me = ns.Popup.IsLootMaster() and true or false
  local owed = {}
  for _, e in ipairs(ns.Owed.List()) do owed[e.key] = e.id end
  local real, practice = {}, {}
  local sources = { { ns.Raids.Awards(raidId) } }
  if ns.Practice() then sources[2] = { ns.Raids.NoRaidAwards(), true } end
  for _, source in ipairs(sources) do
    for _, award in ipairs(source[1]) do
      if not source[2] or award.practice then
        local row = awardRow(snapshot, award, award.practice and true or nil, owed, me)
        local into = award.practice and practice or real
        into[#into + 1] = row
      end
    end
  end
  for i, h in ipairs(ns.OutsideHandout.Unanswered()) do
    if h.practice or (raidId and h.raid == raidId) then
      local row = { key = "handout:" .. i, at = h.at, boss = awardBoss(snapshot, h.boss or h.picked),
        bossId = h.boss or h.picked, item = h.item, winner = plain(h.winner), char = h.winner,
        winnerNote = Loot.LOOT_MENU, handout = h,
        status = "answer", practice = h.practice and true or nil,
        time = date(h.practice and "%a %H:%M" or "%H:%M", h.at) }
      describe(row)
      row.answer = { reason = onlyMaster(me or h.practice) }
      local into = h.practice and practice or real
      into[#into + 1] = row
    end
  end
  if #real == 0 and #practice == 0 then
    picking = nil
    return { empty = true, lootMaster = me }
  end
  local view = { groups = {}, lootMaster = me }
  table.sort(real, byAt)
  local byBoss, kills = {}, ((ns.db.drops or {}).kills or {})[raidId] or {}
  for _, row in ipairs(real) do
    local group = byBoss[row.boss]
    if not group then
      -- In the order of the kills: when the boss was killed, else when its first award was made.
      group = { heading = row.boss, rows = {}, at = (kills[row.bossId] or {}).at or row.at, n = #view.groups }
      byBoss[row.boss] = group
      view.groups[#view.groups + 1] = group
    end
    group.rows[#group.rows + 1] = row
  end
  table.sort(view.groups, function(a, b)
    if a.at ~= b.at then return a.at < b.at end
    return a.n < b.n
  end)
  if #practice > 0 then
    table.sort(practice, byAt)
    view.groups[#view.groups + 1] = { heading = Loot.PRACTICE_GROUP, practice = true, rows = practice }
  end
  local pickShown = false
  for _, group in ipairs(view.groups) do
    group.count = awardCount(#group.rows) .. (group.practice and (" · " .. Loot.PRACTICE_NOTE) or "")
    for _, row in ipairs(group.rows) do
      if picking and picking.key == row.key and row.pick and not row.pick.reason then
        row.picker = ns.Popup.Picker(row.key, picking.pick)
        pickShown = pickShown or row.picker ~= nil
      end
    end
  end
  -- The picker stays only while its row is there and still needs a winner.
  if picking and not pickShown then picking = nil end
  return view
end

-- Reserves (#247) -------------------------------------------------------------------------------

do
Loot.RESERVES_HINT = "%s's reserves from the site, read at %s. Won items are marked."
Loot.ALL_PLAYERS, Loot.NONE, Loot.WON, Loot.TRIAL = "All players", "None", " (won)", " (trial)"
local reserveFilter -- the player the Reserves list is cut to, or nil for all

-- When the add-on read the raid's copy in use ("19:42"), or nil.
local function readAt(raidId, snapshot)
  for _, copy in pairs(ns.db.raids and ns.db.raids[raidId] or {}) do
    if copy.snapshot == snapshot and copy.loadedAt then return date("%H:%M", copy.loadedAt) end
  end
end

local function holderKey(h) return h.user .. "/" .. h.char .. "/" .. h.kind end

-- What the Reserves sub-tab shows: { empty = "no-raid" } with no selected raid loaded; { empty =
-- "no-reserves", raid } for a raid nobody reserved in; else { raid, at (when the add-on read them),
-- filter (the character shown, nil for all), names (every character, sorted), rows }, one row for each
-- player (every reserve holder and everyone in the group, cut to the filter): { name, char, colour (their
-- class colour code), hr and sr (each a list of { item, words, won, trial }), won (awards won tonight) }.
-- An item the player has already received by the rules (Rules.Resolve) is won.
function Loot.ReservesView()
  local raidId = ns.Selection.Status().activeRaid
  local snapshot = raidId and ns.Raids.Get(raidId)
  if not snapshot then return { empty = "no-raid" } end
  local _, total = ns.Sync.ReserveCounts(snapshot)
  if total == 0 then return { empty = "no-reserves", raid = plain(snapshot.name) } end
  local awards = {}
  for _, source in ipairs({ snapshot.awards, ns.Raids.Awards(raidId) }) do
    for _, a in ipairs(source) do awards[#awards + 1] = a end
  end
  local byChar, chars = {}, {}
  for item, holders in pairs(snapshot.reserves) do
    local received = {}
    for _, skipped in ipairs(ns.Rules.Resolve({ item = item, reserves = snapshot.reserves,
      awards = awards }).skipped) do
      if skipped.reason == ns.Rules.RECEIVED then received[holderKey(skipped)] = true end
    end
    local named = { item = item }
    describe(named)
    for _, h in ipairs(holders) do
      local row = byChar[h.char]
      if not row then
        row = { name = plain(h.char), char = h.char, colour = ns.Window.ClassColour(h.char), hr = {}, sr = {},
          won = Loot.WonTonight(raidId, h.char) }
        byChar[h.char] = row
        chars[#chars + 1] = h.char
      end
      local into = h.kind == "HR" and row.hr or row.sr
      into[#into + 1] = { item = item, words = plain(named.name), won = received[holderKey(h)] or false,
        trial = h.trial and true or false }
    end
  end
  -- Everyone in the group is a row, with None for what they haven't reserved.
  for _, char in ipairs(ns.Popup.Roster()) do
    if type(char) == "string" and not byChar[char] then
      byChar[char] = { name = plain(char), char = char, colour = ns.Window.ClassColour(char), hr = {},
        sr = {}, won = Loot.WonTonight(raidId, char) }
      chars[#chars + 1] = char
    end
  end
  table.sort(chars)
  local view = { raid = plain(snapshot.name), at = readAt(raidId, snapshot), rows = {} }
  view.names = chars
  if reserveFilter and not byChar[reserveFilter] then reserveFilter = nil end
  view.filter = reserveFilter
  for _, char in ipairs(chars) do
    local row = byChar[char]
    for _, entries in ipairs({ row.hr, row.sr }) do
      table.sort(entries, function(a, b) return a.words < b.words end)
    end
    if not reserveFilter or reserveFilter == char then view.rows[#view.rows + 1] = row end
  end
  return view
end

-- Cuts the Reserves list to one player (a character name from ReservesView's names), or to all with nil.
function Loot.SetReserveFilter(char)
  reserveFilter = char
  ns.Window.Refresh()
end
end

local function awardRowOf(key)
  local view = Loot.AwardsView()
  for _, group in ipairs(view.groups or {}) do
    for _, row in ipairs(group.rows) do
      if row.key == key then return row end
    end
  end
end

-- The loot master clicked a row's Undo ("undo") or one of a Not confirmed row's choices ("tryagain",
-- "giveelse" with the char to give it to, "givedb" with the disenchant/bank pick, "nothandedout"): the
-- lines waiting from a boss fight are posted first. Returns what Popup.Choose returns, or nil and why:
-- "changed" (no such row now) or "not ready" (greyed or not offered), else the refusal, kept in the row.
function Loot.AwardAct(key, action, char)
  ns.Owed.PostWaiting()
  local row = awardRowOf(key)
  if not row then
    ns.Window.Refresh()
    return nil, "changed"
  end
  local button
  if action == "undo" then
    button = row.undo
  else
    for _, choice in ipairs(row.choices or {}) do
      if choice.action == (action == "givedb" and "giveelse" or action) then button = choice end
    end
  end
  if not button or button.reason then
    ns.Window.Refresh()
    return nil, "not ready"
  end
  if action == "undo" and button.copy then return Loot.TradeAct(button.copy, "undo") end
  local done, why = ns.Popup.Choose(key, action, char)
  ns.Window.Refresh()
  return done, why
end

-- Pick winner opens the picker under its row (one at a time), or closes it when it is open there. A new
-- picker takes the correction's ids now, so the line it shows is the line posted.
function Loot.TogglePicker(key)
  local row = awardRowOf(key)
  if not (row and row.pick) or row.pick.reason then return nil, "not ready" end
  if picking and picking.key == key then
    picking = nil
  else
    unposted = nil
    picking = { key = key, pick = { id = ns.Records.NewId("replace"), newKey = ns.Records.NewId("award") } }
  end
  ns.Window.Refresh()
  return true
end

-- The open picker's model (Popup.Picker), or nil with none open.
function Loot.PickerModel() return picking and ns.Popup.Picker(picking.key, picking.pick) end

-- A choice in the open picker: kind "holder" (with char), "roll" (someone else; member with Loot.PickMember),
-- "db" or "again".
function Loot.PickChoice(kind, char)
  if not picking then return nil, "changed" end
  picking.pick.kind, picking.pick.char = kind, char
  ns.Window.Refresh()
  return true
end

function Loot.PickMember(name)
  if not picking then return nil, "changed" end
  picking.pick.kind, picking.pick.member = "roll", name
  ns.Window.Refresh()
  return true
end

-- Post correction: records and posts (Popup.Correct). Once recorded the picker closes, and a line that
-- couldn't be posted leaves a note; a refusal keeps it open, saying why.
function Loot.PostCorrection()
  if not picking then return nil, "changed" end
  local op, text = ns.Popup.Correct(picking.key, picking.pick)
  if op then
    picking, unposted = nil, text
  end
  ns.Window.Refresh()
  return op, text
end

-- The roll and note as typed.
function Loot.PickTyped(field, text)
  if not picking then return end
  picking.pick[field] = text
  ns.Window.Refresh()
end

-- Pieces --------------------------------------------------------------------------------------------

-- A pill or tag of a row, made the first time it is needed.
local function pieceOf(row, key, make)
  local piece = row.pieces[key]
  if not piece then
    piece = make()
    row.pieces[key] = piece
  end
  return piece
end

local function cellAt(piece, row, column, extra)
  piece:ClearAllPoints()
  piece:SetPoint("LEFT", row, "LEFT", AX[column] + CELL + (extra or 0), 0)
end

local function newHead(parent)
  local head = CreateFrame("Button", nil, parent)
  head:SetSize(parent:GetWidth(), GROUP_HEAD)
  head.name = Kit.Text(head, "strong")
  head.count = Kit.Text(head, "help")
  head.count:SetPoint("LEFT", head.name, "RIGHT", PILL_GAP, 0)
  head.toggle = Kit.Text(head, "help")
  head.toggle:SetPoint("RIGHT", head, "RIGHT", -CELL, 0)
  head:SetScript("OnClick", function(self)
    if self.practice then
      openPractice = not openPractice
      ns.Window.Refresh()
    end
  end)
  return head
end

local function newCols(parent)
  local cols = CreateFrame("Frame", nil, parent)
  cols:SetSize(parent:GetWidth(), TBL_HEAD)
  cols.fill = Kit.Line(cols, "ink-850", parent:GetWidth(), TBL_HEAD, "BACKGROUND")
  cols.fill:SetPoint("TOPLEFT", cols, "TOPLEFT", 0, 0)
  cols.line = Kit.Line(cols, "line", parent:GetWidth(), 1)
  cols.line:SetPoint("BOTTOMLEFT", cols, "BOTTOMLEFT", 0, 0)
  cols.labels = {}
  for _, key in ipairs({ "time", "item", "winner", "how", "roll", "status" }) do
    local label = Kit.Text(cols, "label")
    label:SetPoint(key == "roll" and "RIGHT" or "LEFT", cols, "LEFT",
      key == "roll" and (AX.roll + AW.roll - CELL) or (AX[key] + CELL), 0)
    if key == "roll" then label:SetJustifyH("RIGHT") end
    Kit.SetText(label, key:sub(1, 1):upper() .. key:sub(2))
    cols.labels[key] = label
  end
  return cols
end

local function newAward(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(parent:GetWidth(), TBL_ROW)
  row.line = Kit.Line(row, "line-faint", parent:GetWidth(), 1)
  row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
  row.pieces, row.buttons = {}, {}
  row.time = Kit.Text(row, "body")
  row.icon = newIcon(row)
  row.name = Kit.Text(row, "strong")
  row.winner = Kit.Text(row, "strong")
  row.note = Kit.Text(row, "help")
  row.howText = Kit.Text(row, "body")
  row.roll = Kit.Text(row, "body")
  row.roll:SetJustifyH("RIGHT")
  row:EnableMouse(true)
  row:SetScript("OnEnter", function(self) showItemTip(self, { self.name.cut and self.name.whole or nil }) end)
  row:SetScript("OnLeave", hideItemTip)
  row:HookScript("OnHide", hideItemTip)
  return row
end

local function awardButton(row, key, kind, words, onClick)
  local button = row.buttons[key]
  if not button then
    button = KitControls.Button(row, kind, words, { small = true, onClick = onClick })
    row.buttons[key] = button
  end
  return button
end

local function setAction(button, action)
  if action.reason then
    KitControls.DisableButton(button, action.reason, "tooltip")
  elseif button.reason then
    KitControls.EnableButton(button)
  end
end

local AWARD_ACTIONS = {
  undo = { "quiet", Loot.UNDO, function(self) Loot.AwardAct(self:GetParent().key, "undo") end },
  pick = { "secondary", Loot.PICK_WINNER, function(self) Loot.TogglePicker(self:GetParent().key) end },
  answer = { "secondary", Loot.ANSWER, function(self)
    ns.OutsideHandout.Ask(self:GetParent().model.handout)
  end },
}

local function fillAward(row, model)
  fillTip(row, model.key)
  row.model, row.key = model, model.key
  local grey = model.voided
  local function tint(text, colour) text:SetTextColor(Kit.Color(grey and "fg-3" or colour)) end
  Kit.SetText(row.time, model.time)
  tint(row.time, "fg-2")
  paintIcon(row.icon, model)
  Kit.SetCutText(row.name, model.name, AW.item - 2 * CELL - ICON - ICON_GAP)
  row.name:SetTextColor(codeRGB(grey and hex("fg-3") or model.colour))
  row.winner:SetShown(model.winner ~= nil)
  row.note:SetShown(model.winnerNote ~= nil)
  if model.winner then
    local room = AW.winner - 2 * CELL - (model.winnerNote and 64 or 0)
    Kit.SetCutText(row.winner, model.winner, room)
    row.winner:SetTextColor(codeRGB(grey and hex("fg-3") or ns.Window.ClassColour(model.char)))
  end
  if model.winnerNote then
    Kit.SetCutText(row.note, model.winnerNote, AW.winner - 2 * CELL - (model.winner and 64 or 0))
    row.note:SetTextColor(Kit.Color("fg-3"))
  end
  -- How: a pill, a tag or words.
  for key, piece in pairs(row.pieces) do
    if key:sub(1, 4) == "how-" then piece:Hide() end
  end
  row.howText:SetShown(model.how ~= nil and model.how[1] == "text")
  if model.how and model.how[1] == "text" then
    Kit.SetText(row.howText, model.how[2])
    tint(row.howText, "fg-2")
  elseif model.how then
    local kind = model.how[1]
    local piece = pieceOf(row, "how-" .. kind, function()
      return kind == "tag" and Kit.Tag(row, HOW_WORDS.tag) or Kit.Pill(row, kind, HOW_WORDS[kind])
    end)
    cellAt(piece, row, "how")
    piece:Show()
  end
  Kit.SetText(row.roll, model.roll and tostring(model.roll) or "–")
  tint(row.roll, "fg-2")
  -- Status: one pill.
  for key, piece in pairs(row.pieces) do
    if key:sub(1, 7) == "status-" then piece:Hide() end
  end
  local status = Loot.STATUS[model.status]
  local pill = pieceOf(row, "status-" .. model.status, function()
    return Kit.StatusPill(row, status[1], status[2])
  end)
  cellAt(pill, row, "status")
  pill:Show()
  -- The action on the right: Undo, Pick winner or Answer.
  local wanted = model.undo and "undo" or model.pick and "pick" or model.answer and "answer" or nil
  row.actions = {}
  for key, button in pairs(row.buttons) do button:SetShown(key == wanted) end
  if wanted then
    local spec = AWARD_ACTIONS[wanted]
    local button = awardButton(row, wanted, spec[1], spec[2], spec[3])
    setAction(button, model[wanted])
    button:Show()
    row.actions[1] = button
  end
  row:Show()
end

local function layAward(row, y)
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", 0, -y)
  row.time:ClearAllPoints()
  row.time:SetPoint("LEFT", row, "LEFT", AX.time + CELL, 0)
  row.icon:ClearAllPoints()
  row.icon:SetPoint("LEFT", row, "LEFT", AX.item + CELL, 0)
  row.name:ClearAllPoints()
  row.name:SetPoint("LEFT", row, "LEFT", AX.item + CELL + ICON + ICON_GAP, 0)
  row.winner:ClearAllPoints()
  row.winner:SetPoint("LEFT", row, "LEFT", AX.winner + CELL, 0)
  row.note:ClearAllPoints()
  if row.winner:IsShown() then
    row.note:SetPoint("LEFT", row.winner, "RIGHT", 4, 0)
  else
    row.note:SetPoint("LEFT", row, "LEFT", AX.winner + CELL, 0)
  end
  cellAt(row.howText, row, "how")
  row.roll:ClearAllPoints()
  row.roll:SetPoint("RIGHT", row, "LEFT", AX.roll + AW.roll - CELL, 0)
  for _, button in ipairs(row.actions) do
    local w = Kit.Width(button.label)
    if not w then return false end
    button:SetWidth(w + 2 * Kit.size.buttonSmall.sides)
    button:ClearAllPoints()
    button:SetPoint("RIGHT", row, "RIGHT", -CELL, 0)
  end
  return TBL_ROW
end

local function openGive(anchor, key)
  local lists = ns.Popup.Choices(key).list
  local items, choices = { { words = lists.title, disabled = true } }, {}
  for _, p in ipairs(lists.people) do
    choices[#choices + 1] = { char = p.char }
    items[#items + 1] = { words = nameWords(p.char), id = #choices, disabled = not p.enabled,
      sub = p.available and (p.enabled and p.method or Loot.FIGHT_WAIT) or p.reason }
  end
  if #lists.people == 0 then items[#items + 1] = { words = lists.empty, disabled = true } end
  if lists.db then
    items[#items + 1] = Kit.SEPARATOR
    choices[#choices + 1] = { char = lists.db.pick, db = true }
    items[#items + 1] = { words = lists.db.label, sub = lists.db.pick and plain(lists.db.pick) or nil,
      id = #choices, disabled = not lists.db.enabled }
  end
  Loot.giveMenu = openMenu("give", anchor, key, items, function(item)
    local choice = choices[item.id]
    if choice then Loot.AwardAct(key, choice.db and "givedb" or "giveelse", choice.char) end
  end, AWARD_MENU, AWARD_MOST, key)
end

local function newSub(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(parent:GetWidth(), TBL_ROW)
  row.fill = Kit.Line(row, "ink-850", parent:GetWidth(), TBL_ROW, "BACKGROUND")
  row.fill:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
  row.line = Kit.Line(row, "line-faint", parent:GetWidth(), 1)
  row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
  row.text = Kit.Text(row, "help")
  row.refusal = Kit.Text(row, "help", "stop")
  row.choices = {}
  for i, choice in ipairs(Loot.CHOICES) do
    row.choices[i] = KitControls.Button(row, "quiet", choice[2], { small = true, ground = "ink-850",
      onClick = function(self)
        local key = self:GetParent().key
        if self.action == "giveelse" then
          ns.Owed.PostWaiting()
          openGive(self, key)
        else
          Loot.AwardAct(key, self.action)
        end
      end })
    row.choices[i].action = choice[1]
  end
  return row
end

local function fillSub(row, model)
  row.model, row.key = model, model.key
  local sub = model.sub
  row.text:SetShown(sub.text ~= nil)
  if sub.text then Kit.SetText(row.text, sub.text) end
  row.refusal:SetShown(sub.refusal ~= nil)
  if sub.refusal then Kit.SetText(row.refusal, sub.refusal) end
  for i, button in ipairs(row.choices) do
    local choice = model.choices and model.choices[i]
    button:SetShown(choice ~= nil)
    if choice then setAction(button, choice) end
  end
  row:Show()
end

local function laySub(row, y)
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", 0, -y)
  local right = -CELL
  local shownChoices = row.model.choices
  if shownChoices then
    for i = #row.choices, 1, -1 do
      local button = row.choices[i]
      local w = Kit.Width(button.label)
      if not w then return false end
      button:SetWidth(w + 2 * Kit.size.buttonSmall.sides)
      button:ClearAllPoints()
      button:SetPoint("TOPRIGHT", row, "TOPRIGHT", right, -(TBL_ROW - Kit.size.buttonSmall.height) / 2)
      right = right - button:GetWidth() - ACTION_GAP
    end
  end
  local room = row:GetWidth() + right - (AX.item + CELL) - ACTION_GAP
  local height = SUB_PAD
  for _, text in ipairs({ row.text, row.refusal }) do
    if text:IsShown() then
      text:SetWidth(room)
      if not Kit.Width(text) then return false end
      text:ClearAllPoints()
      text:SetPoint("TOPLEFT", row, "TOPLEFT", AX.item + CELL, -height)
      height = height + math.ceil(text:GetStringHeight()) + 4
    end
  end
  height = math.max(TBL_ROW, height + SUB_PAD - 4)
  row:SetHeight(height)
  row.fill:SetHeight(height)
  return height
end

-- The picker under a Needs a winner row ----------------------------------------------------------

local function pickerWords(model)
  local pick = picking.pick
  if pick.kind == "holder" then return plain(pick.char) end
  if pick.kind == "roll" then return Loot.PICK_SOMEONE end
  if pick.kind == "db" then return Loot.DB end
  if pick.kind == "again" and model.again then return plain(model.again.char) end
  return Loot.PICK_NONE
end

local function openChoices(anchor, key, model)
  local title = model.holders[1] and "Reserved it" or "Nobody else reserved it"
  local items, picks = { { words = title, disabled = true } }, {}
  local function add(entry) picks[#picks + 1] = entry; return #picks end
  for _, h in ipairs(model.holders) do
    items[#items + 1] = { words = nameWords(h.char), sub = h.available and h.method or h.reason,
      disabled = not h.available, id = add({ "holder", h.char }), selected = h.selected }
  end
  items[#items + 1] = Kit.SEPARATOR
  items[#items + 1] = { words = Loot.PICK_SOMEONE, sub = "open roll", id = add({ "roll" }),
    selected = model.roll.selected }
  items[#items + 1] = { words = Loot.DB, id = add({ "db" }), selected = model.db.selected }
  if model.again then
    items[#items + 1] = { words = nameWords(model.again.char), sub = Loot.PICK_AGAIN, id = add({ "again" }),
      selected = model.again.selected }
  end
  Loot.pickMenu = openMenu("pick", anchor, key, items, function(item)
    local pick = picks[item.id]
    if pick then Loot.PickChoice(pick[1], pick[2]) end
  end, MORE_MENU_WHY, AWARD_MOST, key)
end

local function openMembers(anchor, key, model)
  local items, names = { { words = "Who has it now?", disabled = true } }, {}
  for i, m in ipairs(model.roll.members) do
    names[i] = m.name
    items[#items + 1] = { words = nameWords(m.name), id = i, selected = m.selected }
  end
  Loot.memberMenu = openMenu("member", anchor, key, items, function(item)
    if names[item.id] then Loot.PickMember(names[item.id]) end
  end, AWARD_MENU, AWARD_MOST, key)
end

local function newPicker(parent)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(parent:GetWidth(), 100)
  box.fill = Kit.Line(box, "ink-850", parent:GetWidth(), 100, "BACKGROUND")
  box.fill:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  box.line = Kit.Line(box, "line-faint", parent:GetWidth(), 1)
  box.line:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
  box.intro = Kit.Text(box, "help")
  box.fight = Kit.Text(box, "help", "warn")
  box.choiceLabel = Kit.Text(box, "fieldLabel")
  Kit.SetText(box.choiceLabel, "Who has it now?")
  box.choice = Kit.Picker(box, 300, Loot.PICK_NONE)
  box.choice:SetScript("OnClick", function(self)
    local model = Loot.PickerModel()
    if model then openChoices(self, picking.key, model) end
  end)
  box.member = Kit.Picker(box, 220, Loot.PICK_MEMBER)
  box.member:SetScript("OnClick", function(self)
    local model = Loot.PickerModel()
    if model then openMembers(self, picking.key, model) end
  end)
  box.roll = KitControls.Field(box, 56, { label = "Roll" })
  box.roll:SetMaxLetters(3)
  box.note = KitControls.Field(box, 420, { label = Loot.PICK_NOTE_WORDS, placeholder = Loot.PICK_NOTE_HINT })
  box.note:SetMaxLetters(200)
  -- What the officer types is the picker's; a redraw's own text is not.
  for field, name in pairs({ [box.roll] = "roll", [box.note] = "note" }) do
    local before = field:GetScript("OnTextChanged")
    field:SetScript("OnTextChanged", function(self, byUser)
      before(self, byUser)
      if byUser then Loot.PickTyped(name, self:GetText()) end
    end)
  end
  box.headline = Kit.Text(box, "fieldLabel")
  box.preview = Kit.Text(box, "body")
  box.post = KitControls.Button(box, "primary", "Post correction", { small = true,
    onClick = function() Loot.PostCorrection() end })
  box.cancel = KitControls.Button(box, "quiet", "Cancel", { small = true, ground = "ink-850",
    onClick = function() if picking then Loot.TogglePicker(picking.key) end end })
  box.locked = Kit.Text(box, "help")
  box.refusal = Kit.Text(box, "help", "stop")
  return box
end

local function setEdit(field, text)
  if field:GetText() ~= text then field:SetText(text) end
end

local function fillPicker(box, model)
  local picker = model.picker
  box.model, box.key = model, model.key
  Kit.SetText(box.intro, picker.intro)
  box.fight:SetShown(picker.fight ~= nil)
  if picker.fight then Kit.SetText(box.fight, picker.fight) end
  Kit.SetText(box.choice.text, pickerWords(picker))
  box.member:SetShown(picker.roll.selected)
  box.roll:SetShown(picker.roll.selected)
  box.roll.label:SetShown(picker.roll.selected)
  if picker.roll.selected then
    Kit.SetText(box.member.text, picker.roll.member and plain(picker.roll.member) or Loot.PICK_MEMBER)
    setEdit(box.roll, picker.roll.roll)
    KitControls.SetFieldError(box.roll, picker.roll.bad and Loot.BAD_ROLL or nil)
  end
  setEdit(box.note, picker.note)
  Kit.SetText(box.headline, "Posts in " .. ns.Popup.ChatName())
  Kit.SetText(box.preview, picker.line or picker.text)
  box.preview:SetTextColor(Kit.Color(picker.line and "fg" or "fg-3"))
  if picker.post.enabled then
    if box.post.reason then KitControls.EnableButton(box.post) end
  else
    KitControls.DisableButton(box.post, picker.post.tooltip or picker.text or Loot.COULDNT, "tooltip")
  end
  box.locked:SetShown(picker.locked ~= nil)
  if picker.locked then Kit.SetText(box.locked, picker.locked) end
  box.refusal:SetShown(picker.refusal ~= nil)
  if picker.refusal then Kit.SetText(box.refusal, picker.refusal) end
  box:Show()
end

local function layPicker(box, y)
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", box:GetParent(), "TOPLEFT", 0, -y)
  local x = AX.item + CELL
  local room = box:GetWidth() - x - 2 * CELL
  local top = 12
  local function put(piece, atX, atY)
    piece:ClearAllPoints()
    piece:SetPoint("TOPLEFT", box, "TOPLEFT", atX, -atY)
  end
  local function textAt(text, atY)
    text:SetWidth(room)
    if not Kit.Width(text) then return false end
    put(text, x, atY)
    return atY + math.ceil(text:GetStringHeight()) + 8
  end
  top = textAt(box.intro, top)
  if not top then return false end
  if box.fight:IsShown() then
    top = textAt(box.fight, top)
    if not top then return false end
  end
  put(box.choiceLabel, x, top)
  top = top + 15
  put(box.choice, x, top)
  top = top + Kit.size.field.height + 10
  if box.member:IsShown() then
    top = top + 15
    put(box.member, x, top)
    put(box.roll, x + 232, top)
    top = top + Kit.size.field.height + 10 + (box.roll.error and 16 or 0)
  end
  top = top + 15
  put(box.note, x, top)
  top = top + Kit.size.field.height + 10
  put(box.headline, x, top)
  top = top + 15
  top = textAt(box.preview, top)
  if not top then return false end
  local post, cancel = box.post, box.cancel
  for _, button in ipairs({ post, cancel }) do
    local w = Kit.Width(button.label)
    if not w then return false end
    button:SetWidth(w + 2 * Kit.size.buttonSmall.sides)
  end
  put(post, x, top)
  cancel:ClearAllPoints()
  cancel:SetPoint("LEFT", post, "RIGHT", ACTION_GAP, 0)
  if box.locked:IsShown() then
    box.locked:ClearAllPoints()
    box.locked:SetPoint("LEFT", cancel, "RIGHT", ACTION_GAP + 4, 0)
  end
  top = top + Kit.size.buttonSmall.height + 8
  if box.refusal:IsShown() then
    top = textAt(box.refusal, top)
    if not top then return false end
  end
  top = top + 4
  box:SetHeight(top)
  box.fill:SetHeight(top)
  return top
end

local AWARD_KINDS = {
  head = { new = newHead },
  cols = { new = newCols },
  award = { new = newAward, fill = fillAward, lay = layAward },
  sub = { new = newSub, fill = fillSub, lay = laySub },
  pick = { new = newPicker, fill = fillPicker, lay = layPicker },
}

-- The heading of a boss's group, with the practice group's heading a button that opens it.
local function fillHead(head, entry)
  local group = entry.group
  head.practice = group.practice
  head.name:ClearAllPoints()
  head.name:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", CELL, 4)
  Kit.SetText(head.name, group.heading)
  Kit.SetText(head.count, group.count)
  head.toggle:SetShown(group.practice == true)
  if group.practice then Kit.SetText(head.toggle, openPractice and "Hide" or "Show") end
  head:Show()
end

local function layHead(head, y, entry)
  head:ClearAllPoints()
  head:SetPoint("TOPLEFT", head:GetParent(), "TOPLEFT", 0, -y)
  local height = GROUP_HEAD + (entry.first and 0 or GROUP_GAP)
  head:SetHeight(height)
  return height
end

local function layCols(cols, y)
  cols:ClearAllPoints()
  cols:SetPoint("TOPLEFT", cols:GetParent(), "TOPLEFT", 0, -y)
  return TBL_HEAD
end

AWARD_KINDS.head.fill, AWARD_KINDS.head.lay = fillHead, layHead
AWARD_KINDS.cols.fill, AWARD_KINDS.cols.lay = function(cols) cols:Show() end, layCols

-- Fills the pooled pieces for a list of entries, in order; returns them, in order.
local function drawPieces(loot, entries)
  local used, ordered = {}, {}
  for _, entry in ipairs(entries) do
    local kind = AWARD_KINDS[entry.kind]
    local pool = loot.awardPool[entry.kind]
    used[entry.kind] = (used[entry.kind] or 0) + 1
    local piece = pool[used[entry.kind]]
    if not piece then
      piece = kind.new(loot.list.content)
      pool[used[entry.kind]] = piece
    end
    piece.entry = entry
    kind.fill(piece, entry.model or entry)
    ordered[#ordered + 1] = piece
  end
  return ordered
end

-- The Awards view's pieces.
local function drawAwards(loot, view)
  local entries = {}
  for g, group in ipairs(view.groups) do
    entries[#entries + 1] = { kind = "head", group = group, first = g == 1 }
    if not group.practice or openPractice then
      entries[#entries + 1] = { kind = "cols" }
      for _, row in ipairs(group.rows) do
        entries[#entries + 1] = { kind = "award", model = row }
        if row.sub then entries[#entries + 1] = { kind = "sub", model = row } end
        if row.picker then entries[#entries + 1] = { kind = "pick", model = row } end
      end
    end
  end
  return drawPieces(loot, entries)
end

do
-- Reserves' pieces: the header and one row for each player. A row draws its hard and soft reserves as
-- chips, each an HR or SR pill and the item; the chips that don't fit the column are left off, the last
-- one cut with …. "None" stands for a column with no reserves.
local RW = { player = 214, hr = 250, won = 96 }
RW.sr = CONTENT - RW.player - RW.hr - RW.won
local RX = { player = 0, hr = RW.player, sr = RW.player + RW.hr, won = RW.player + RW.hr + RW.sr }
local CHIP_GAP, CHIP_ROOM, CHIP_MAX = 6, 40, 6
local RESERVE_COLS = { { "player", "Player" }, { "hr", "Hard reserve" }, { "sr", "Soft reserves" },
  { "won", "Won tonight" } }
local CHIP_KIND = { hr = { "hr", "HR" }, sr = { "sr", "SR" } }

local function newReserveCols(parent)
  local cols = CreateFrame("Frame", nil, parent)
  cols:SetSize(parent:GetWidth(), TBL_HEAD)
  cols.fill = Kit.Line(cols, "ink-850", parent:GetWidth(), TBL_HEAD, "BACKGROUND")
  cols.fill:SetPoint("TOPLEFT", cols, "TOPLEFT", 0, 0)
  cols.line = Kit.Line(cols, "line", parent:GetWidth(), 1)
  cols.line:SetPoint("BOTTOMLEFT", cols, "BOTTOMLEFT", 0, 0)
  for _, col in ipairs(RESERVE_COLS) do
    local label = Kit.Text(cols, "label")
    if col[1] == "won" then
      label:SetPoint("RIGHT", cols, "LEFT", RX.won + RW.won - CELL, 0)
      label:SetJustifyH("RIGHT")
    else
      label:SetPoint("LEFT", cols, "LEFT", RX[col[1]] + CELL, 0)
    end
    Kit.SetText(label, col[2])
  end
  return cols
end

local function newReserve(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(parent:GetWidth(), TBL_ROW)
  row.line = Kit.Line(row, "line-faint", parent:GetWidth(), 1)
  row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
  row.name = Kit.Text(row, "strong")
  row.won = Kit.Text(row, "body")
  row.won:SetJustifyH("RIGHT")
  row.chips, row.none, row.more = { hr = {}, sr = {} }, {}, {}
  -- Hovering a row whose name, hard reserves or soft reserves are cut shows them whole.
  row:EnableMouse(true)
  row:SetScript("OnEnter", function(self)
    local model, cut = self.model, self.name.cut
    for _, key in ipairs({ "hr", "sr" }) do
      cut = cut or (self.more[key] and self.more[key]:IsShown())
      for _, chip in ipairs(self.chips[key]) do cut = cut or (chip.entry ~= nil and chip.text.cut) end
    end
    if not cut then return end
    local lines = { model.name }
    for _, key in ipairs({ "hr", "sr" }) do
      for _, entry in ipairs(model[key]) do
        lines[#lines + 1] = CHIP_KIND[key][2] .. " " .. entry.words .. (entry.trial and Loot.TRIAL or "")
          .. (entry.won and Loot.WON or "")
      end
    end
    Kit.ShowTooltip(self.name, lines)
    Kit.sharedTooltip:ClearAllPoints()
    Kit.sharedTooltip:SetPoint("TOPLEFT", self.name, "BOTTOMLEFT", 0, -Kit.space.group)
    self.tip = true
  end)
  row:SetScript("OnLeave", function(self)
    if self.tip then Kit.HideTooltip() end
    self.tip = nil
  end)
  for _, key in ipairs({ "hr", "sr" }) do
    row.none[key] = Kit.Text(row, "help")
    row.none[key]:SetTextColor(Kit.Color("fg-3"))
    Kit.SetText(row.none[key], Loot.NONE)
  end
  return row
end

local function fillChips(row, key, entries)
  local chips = row.chips[key]
  row.none[key]:SetShown(#entries == 0)
  for i = 1, math.max(#chips, math.min(#entries, CHIP_MAX)) do
    local chip, entry = chips[i], entries[i]
    if entry and i <= CHIP_MAX then
      if not chip then
        chip = { pill = Kit.Pill(row, CHIP_KIND[key][1], CHIP_KIND[key][2]), text = Kit.Text(row, "body") }
        chips[i] = chip
      end
      chip.entry = entry
      chip.words = entry.words .. (entry.trial and Loot.TRIAL or "") .. (entry.won and Loot.WON or "")
      chip.text:SetTextColor(Kit.Color(entry.won and "fg-3" or "fg"))
      Kit.SetText(chip.text, chip.words)
    elseif chip then
      chip.entry = nil
    end
  end
end

local function fillReserve(row, model)
  row.model = model
  Kit.SetCutText(row.name, model.name, RW.player - 2 * CELL)
  row.name:SetTextColor(codeRGB(model.colour))
  fillChips(row, "hr", model.hr)
  fillChips(row, "sr", model.sr)
  Kit.SetText(row.won, tostring(model.won))
  row.won:SetTextColor(Kit.Color("fg-2"))
  row:Show()
end

-- Lays a column's chips from its left edge; false when the fonts aren't ready. A chip with less than
-- CHIP_ROOM left for its words is left off and a lone … says so; one that is cut carries its own.
local function layChips(row, key)
  local x, limit = RX[key] + CELL, RX[key] + RW[key] - CELL
  local stopped, ellipsis = false, false
  for _, chip in ipairs(row.chips[key]) do
    local shown = chip.entry ~= nil and not stopped
    if shown then
      local pw, tw = Kit.Width(chip.pill.text), Kit.Width(chip.text)
      if not pw or not tw then return false end
      pw = pw + 2 * Kit.size.pill.sides
      local room = limit - x - pw - CHIP_GAP
      if room < CHIP_ROOM then
        shown, stopped, ellipsis = false, true, true
      else
        chip.pill:ClearAllPoints()
        chip.pill:SetPoint("LEFT", row, "LEFT", x, 0)
        chip.text:ClearAllPoints()
        chip.text:SetPoint("LEFT", row, "LEFT", x + pw + CHIP_GAP, 0)
        Kit.SetCutText(chip.text, chip.words, room)
        stopped = tw > room
        x = x + pw + CHIP_GAP + math.min(tw, room) + 2 * CHIP_GAP
      end
    end
    chip.pill:SetShown(shown)
    chip.text:SetShown(shown)
  end
  if #row.model[key] > CHIP_MAX and not stopped then ellipsis = true end
  local more = row.more[key]
  if not more then
    more = Kit.Text(row, "body")
    more:SetTextColor(Kit.Color("fg-3"))
    Kit.SetText(more, "…")
    row.more[key] = more
  end
  more:SetShown(ellipsis)
  more:ClearAllPoints()
  more:SetPoint("LEFT", row, "LEFT", math.min(x, limit - 10), 0)
  row.none[key]:ClearAllPoints()
  row.none[key]:SetPoint("LEFT", row, "LEFT", RX[key] + CELL, 0)
  return true
end

local function layReserve(row, y)
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", 0, -y)
  row.name:ClearAllPoints()
  row.name:SetPoint("LEFT", row, "LEFT", RX.player + CELL, 0)
  row.won:ClearAllPoints()
  row.won:SetPoint("RIGHT", row, "LEFT", RX.won + RW.won - CELL, 0)
  if not layChips(row, "hr") or not layChips(row, "sr") then return false end
  return TBL_ROW
end

local function layReserveCols(cols, y)
  cols:ClearAllPoints()
  cols:SetPoint("TOPLEFT", cols:GetParent(), "TOPLEFT", 0, -y)
  return TBL_HEAD
end

AWARD_KINDS.rcols = { new = newReserveCols, fill = function(cols) cols:Show() end, lay = layReserveCols }
AWARD_KINDS.rrow = { new = newReserve, fill = fillReserve, lay = layReserve }

-- The Reserves view's pieces: the header, then a row for each player.
function Loot.DrawReserves(loot, view)
  local entries = { { kind = "rcols" } }
  for _, row in ipairs(view.rows) do entries[#entries + 1] = { kind = "rrow", model = row } end
  return drawPieces(loot, entries)
end
end

-- Lays one of the pooled pieces out at y.
local function layAwardPiece(piece, y)
  return AWARD_KINDS[piece.entry.kind].lay(piece, y, piece.entry)
end

-- The sub-tabs' counts (Drops and To trade), To trade's amber when something is due.
local function tabWords(control, counts, due)
  for _, segment in ipairs(control.segments) do
    local key = segment.key
    segment.count:SetShown(counts[key] ~= nil)
    if counts[key] then
      Kit.SetText(segment.count, tostring(counts[key]))
      segment.count:SetTextColor(Kit.Color(key == "trade" and due and "warn"
        or key == tab and "teal-text" or "fg-3"))
    end
  end
end

Loot.FILTER_WIDTH = 200 -- Reserves' player filter

-- The filter's menu, made again only when the players change.
function Loot.FillFilter(loot, view)
  local picker = loot.filter
  local sig = table.concat(view.names, ";")
  if picker.sig ~= sig then
    if picker.menu then Kit.CloseMenu(picker.menu) end
    local items = { { words = Loot.ALL_PLAYERS } }
    for _, char in ipairs(view.names) do items[#items + 1] = { words = plain(char), id = char } end
    picker.menu = Kit.Menu(menuParent(), items, function(item) Loot.SetReserveFilter(item.id) end,
      Loot.FILTER_WIDTH, AWARD_MOST)
    picker.sig = sig
  end
  Kit.SetText(picker.text, view.filter and plain(view.filter) or Loot.ALL_PLAYERS)
end

local function layTabs(control)
  local s = Kit.size.segment
  local x = 0
  for _, segment in ipairs(control.segments) do
    local w = Kit.Width(segment.label)
    if not w then return false end
    local width = s.sides + w + s.sides
    segment.label:ClearAllPoints()
    segment.label:SetPoint("LEFT", segment, "LEFT", s.sides, 0)
    if segment.count:IsShown() then
      local c = Kit.Width(segment.count)
      if not c then return false end
      segment.count:ClearAllPoints()
      segment.count:SetPoint("LEFT", segment, "LEFT", s.sides + w + COUNT_GAP, 0)
      width = width + COUNT_GAP + c
    end
    segment:SetWidth(width)
    segment:ClearAllPoints()
    segment:SetPoint("TOPLEFT", control, "TOPLEFT", x, 0)
    x = x + width + s.gap
  end
  control:SetWidth(math.max(x - s.gap, 0))
end

-- The council line at the right of the sub-tabs: { text ("Council: 4", or "Council: none"), change
-- (the loot master alone can change it) }, or nil with no guild run to have a council in.
function Loot.CouncilLine()
  if ns.Selection.IsQuiet() or not ns.Raids.Get(ns.Selection.Status().activeRaid) then return nil end
  local n = #ns.Council.Members()
  return { text = "Council: " .. (n > 0 and n or "none"), change = ns.IsPlayer(ns.Roles.LootMaster()) }
end

-- Builds Loot's part of the section, under its heading and Window's notes: design B's notes, the
-- sub-tabs and the list. Window's own Boss fight note on Loot says design B's words.
function Loot.Build(section)
  local body = CreateFrame("Frame", nil, section.frame)
  body:SetSize(CONTENT, 0)
  section.body = body
  local loot = { body = body, section = section }
  Loot.drawn = loot
  loot.noSnapshot = Kit.NoteBar(body, "info", CONTENT, Loot.NO_SNAPSHOT)
  loot.viewer = Kit.NoteBar(body, "info", CONTENT, Loot.VIEWER:format(""))
  loot.notOfficer = Kit.NoteBar(body, "warn", CONTENT, Loot.NOT_OFFICER[2], Loot.NOT_OFFICER[1]:format(""))
  -- Take all's notes, under the others: what it just did (with OK), what it left, and master loot off.
  loot.takeDone = Kit.NoteBar(body, "info", CONTENT, "", nil,
    { Loot.TAKE_OK, function() ns.TakeAll.Dismiss() end })
  loot.takeFailed = Kit.NoteBar(body, "stop", CONTENT, "")
  loot.byHand = Kit.NoteBar(body, "info", CONTENT, Loot.BY_HAND)
  local names = {}
  for i, key in ipairs(Loot.TABS) do names[i] = Loot.TAB_NAMES[key] end
  loot.tabs = KitControls.Segmented(body, names, Loot.TAB_NAMES[tab], function(value)
    for _, key in ipairs(Loot.TABS) do
      if Loot.TAB_NAMES[key] == value then Loot.SelectTab(key) end
    end
  end)
  for i, segment in ipairs(loot.tabs.segments) do
    segment.key = Loot.TABS[i]
    segment.count = Kit.Text(segment, "pill", "fg-3")
  end
  -- "Council: 4" and, for the loot master, Change, at the right end of the sub-tabs' row (#248).
  loot.council = Kit.Text(body, "help")
  loot.change = KitControls.Button(body, "quiet", "Change", { small = true,
    onClick = function() ns.StartQuestion.ChangeCouncil() end })
  -- Announce loot (#382), to the left of the council line on Drops, for the loot master.
  loot.announce = KitControls.Button(body, "quiet", Loot.ANNOUNCE, { small = true,
    onClick = function() Loot.Announce() end })
  loot.announceNote = Kit.NoteBar(body, "info", CONTENT, "")
  -- Add an item (#386), to the left of Announce loot.
  loot.add = KitControls.Button(body, "quiet", Loot.ADD, { small = true,
    onClick = function(self) Loot.OpenAdd(self) end })
  loot.addNote = Kit.NoteBar(body, "info", CONTENT, "")
  loot.hint = Kit.Text(body, "help")
  loot.hint:SetWidth(CONTENT)
  Kit.SetText(loot.hint, Loot.TRADE_HINT)
  loot.filter = Kit.Picker(body, Loot.FILTER_WIDTH, Loot.ALL_PLAYERS)
  loot.filter:SetScript("OnClick", function(self)
    if self.menu then
      Kit.OpenMenu(self.menu, self)
      self.menu:ClearAllPoints()
      self.menu:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -Kit.space.group)
    end
  end)
  loot.list = Kit.ScrollList(body, CONTENT, 100)
  loot.unposted = Kit.NoteBar(body, "warn", CONTENT, "")
  loot.rows, loot.tradeRows = {}, {}
  loot.awardPool = { head = {}, cols = {}, award = {}, sub = {}, pick = {}, rcols = {}, rrow = {} }
  loot.awardPools = {}
  for _, kind in ipairs({ "head", "cols", "award", "sub", "pick", "rcols", "rrow" }) do
    loot.awardPools[#loot.awardPools + 1] = loot.awardPool[kind]
  end
  list = loot
end

-- Shows a sub-tab: drops, trade, awards or reserves. Returns false for any other.
function Loot.SelectTab(key)
  if not Loot.TAB_NAMES[key] then return false end
  tab = key
  Loot.announced.note, Loot.added.note = nil, nil
  if list then KitControls.SelectSegment(list.tabs, Loot.TAB_NAMES[key]) end
  ns.Window.Refresh()
  return true
end

function Loot.Tab() return tab end

-- Fills Loot's part for the moment, under the heading and Window's notes; lays it out once the fonts
-- have loaded.
function Loot.Refresh(section)
  local loot = list
  if not loot then return end
  local state = Loot.State()
  local empty = section.empty
  loot.state = state
  loot.noSnapshot:SetShown(state.noSnapshot)
  loot.viewer:SetShown(state.viewer)
  if state.viewer then noteWords(loot.viewer, Loot.VIEWER:format(plain(state.master))) end
  loot.notOfficer:SetShown(state.notOfficer ~= nil)
  if state.notOfficer then
    noteWords(loot.notOfficer, Loot.NOT_OFFICER[2], Loot.NOT_OFFICER[1]:format(plain(state.notOfficer)))
  end
  local take = state.take
  loot.takeDone:SetShown(take ~= nil and take.kind == "done")
  loot.takeFailed:SetShown(take ~= nil and take.kind == "failed")
  loot.byHand:SetShown(state.byHand == true)
  if take then
    noteWords(take.kind == "done" and loot.takeDone or loot.takeFailed, ns.TakeAll.Words(take).note)
  end
  loot.tabs:SetShown(state.lists)

  local shownLists = state.lists and not state.notOfficer
  local rows = {}
  if shownLists then rows = state.viewer and Loot.ViewerRows() or Loot.Rows() end
  local trade, due = shownLists and Loot.TradeRows() or {}, false
  for _, model in ipairs(trade) do due = due or model.due end
  loot.count = #rows
  local awards = shownLists and tab == "awards" and Loot.AwardsView() or nil
  local reserves = shownLists and tab == "reserves" and Loot.ReservesView() or nil
  -- A note goes with its row.
  local keys = {}
  for _, models in ipairs({ rows, trade }) do
    for _, model in ipairs(models) do keys[model.key] = true end
  end
  -- An award's menus stay only while its row still has the choices or the picker they belong to.
  for _, group in ipairs(awards and awards.groups or {}) do
    for _, model in ipairs(group.rows) do
      if model.choices or model.picker then keys[model.key] = true end
    end
  end
  for _, kept in ipairs({ notes, rollState.typed, rollState.picked }) do
    for key in pairs(kept) do
      if not keys[key] then kept[key] = nil end
    end
  end
  -- The boss list closes once its copy has left the list (another corpse, a hand-out elsewhere).
  if asking and asking.key and not keys[asking.key] then
    asking = nil
    if Loot.bossMenu then Kit.CloseMenu(Loot.bossMenu) end
  end
  -- So do More's menu and the award menu.
  if menuOf and not keys[menuOf] then
    menuOf = nil
    for _, cached in pairs(made) do Kit.CloseMenu(cached.menu) end
  end
  tabWords(loot.tabs, { drops = #rows, trade = #trade }, due)
  local council = state.lists and Loot.CouncilLine() or nil
  loot.council:SetShown(council ~= nil)
  loot.change:SetShown(council ~= nil and council.change)
  if council then Kit.SetText(loot.council, council.text) end
  local showAnnounce = state.lists and state.lootMaster and tab == "drops"
  loot.announce:SetShown(showAnnounce)
  if showAnnounce then
    local reason = Loot.AnnounceReason()
    if reason then
      KitControls.DisableButton(loot.announce, reason, "tooltip")
    else
      KitControls.EnableButton(loot.announce)
    end
  end
  local note = showAnnounce and Loot.AnnounceNote() or nil
  loot.announceNote:SetShown(note ~= nil)
  if note then noteWords(loot.announceNote, note) end
  loot.add:SetShown(showAnnounce)
  if showAnnounce then
    local reason = Loot.AddReason()
    if reason then
      KitControls.DisableButton(loot.add, reason, "tooltip")
      if Loot.addMenu then Kit.CloseMenu(Loot.addMenu) end
    else
      KitControls.EnableButton(loot.add)
    end
  end
  local addNote = showAnnounce and Loot.AddNote() or nil
  loot.addNote:SetShown(addNote ~= nil)
  if addNote then noteWords(loot.addNote, addNote) end
  local models = tab == "drops" and rows or tab == "trade" and trade or {}
  local pool = tab == "trade" and loot.tradeRows or loot.rows
  local fill, make = fillRow, newRow
  if tab == "trade" then fill, make = fillTradeRow, newTradeRow end
  local showReserves = reserves ~= nil and not reserves.empty
  local showRows = state.lists and (#models > 0 or (awards ~= nil and not awards.empty) or showReserves)
  loot.list:SetShown(showRows)
  loot.hint:SetShown(showRows and (tab == "trade" or tab == "awards" or showReserves))
  loot.filter:SetShown(showRows and showReserves)
  loot.hint:SetWidth(showReserves and CONTENT - Loot.FILTER_WIDTH - NOTE_GAP or CONTENT)
  if showReserves then
    Loot.FillFilter(loot, reserves)
    Kit.SetText(loot.hint, Loot.RESERVES_HINT:format(reserves.raid, reserves.at or "?"))
  elseif tab == "awards" then
    local snapshot = ns.Raids.Get(ns.Selection.Status().activeRaid)
    Kit.SetText(loot.hint, Loot.AWARDS_HINT:format(snapshot and plain(snapshot.name) or Loot.AWARDS_RUN))
  else
    Kit.SetText(loot.hint, Loot.TRADE_HINT)
  end
  loot.pool, loot.layRow = pool, tab == "trade" and layTradeRow or layRow
  for _, rowList in ipairs({ loot.rows, loot.tradeRows, unpack(loot.awardPools or {}) }) do
    for _, row in ipairs(rowList) do row:Hide() end
  end
  if showRows and awards then
    loot.pool, loot.layRow = drawAwards(loot, awards), layAwardPiece
  elseif showRows and reserves then
    loot.pool, loot.layRow = Loot.DrawReserves(loot, reserves), layAwardPiece
  elseif showRows then
    for i, model in ipairs(models) do
      pool[i] = pool[i] or make(loot.list.content)
      fill(pool[i], model, i == 1, state.lootMaster)
    end
  end
  empty:SetShown(not showRows)
  loot.unposted:SetShown(unposted ~= nil and tab == "awards")
  if unposted then noteWords(loot.unposted, unposted) end
  if state.lists and tab == "reserves" and reserves and reserves.empty == "no-reserves" then
    Kit.SetText(empty.title, Loot.EMPTY.noReserves[1])
    Kit.SetText(empty.sentence, Loot.EMPTY.noReserves[2]:format(reserves.raid))
  elseif state.lists and (tab == "awards" or tab == "reserves" or (tab == "trade" and #trade == 0)) then
    Kit.SetText(empty.title, Loot.EMPTY[tab][1])
    Kit.SetText(empty.sentence, Loot.EMPTY[tab][2])
  elseif state.notOfficer then
    Kit.SetText(empty.title, Loot.EMPTY.notOfficer[1])
    Kit.SetText(empty.sentence, Loot.EMPTY.notOfficer[2]:format(plain(state.notOfficer)))
  end

  local request = {}
  loot.request = request
  Kit.AfterFonts(function()
    if loot.request ~= request then return end
    return Loot.Lay(section)
  end)
end

-- Lays Loot's part out from top down: its notes, the sub-tabs, then the list or the empty state.
-- The list is as tall as its rows, up to the section's foot, and scrolls past it.
function Loot.Lay(section)
  local loot = list
  local body = loot.body
  -- Where the part starts: under the heading and Window's notes, as Window lays them.
  local top = section.head:GetHeight() + Kit.space.section
  for _, note in ipairs({ section.fight, section.practice }) do
    if note:IsShown() then top = top + note:GetHeight() + NOTE_GAP end
  end
  local y = 0
  for _, note in ipairs({ loot.noSnapshot, loot.viewer, loot.notOfficer, loot.takeDone, loot.takeFailed,
    loot.byHand, loot.unposted, loot.announceNote, loot.addNote }) do
    if note:IsShown() then
      if fitNote(note, CONTENT) == false then return false end
      note:ClearAllPoints()
      note:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
      y = y + note:GetHeight() + NOTE_GAP
    end
  end
  if loot.tabs:IsShown() then
    if layTabs(loot.tabs) == false then return false end
    loot.tabs:ClearAllPoints()
    loot.tabs:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
    local right = 0
    if loot.council:IsShown() then
      -- The council line: Change at the right end, its count to the left of it.
      if loot.change:IsShown() then
        loot.change:ClearAllPoints()
        local lift = (Kit.size.segment.height - Kit.size.buttonSmall.height) / 2
        loot.change:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -(y + lift))
        right = loot.change:GetWidth() + Kit.space.controls
      end
      loot.council:ClearAllPoints()
      loot.council:SetPoint("RIGHT", body, "TOPRIGHT", -right, -(y + Kit.size.segment.height / 2))
      right = right + loot.council:GetWidth() + Kit.space.controls
    end
    if loot.announce:IsShown() then
      loot.announce:ClearAllPoints()
      local lift = (Kit.size.segment.height - Kit.size.buttonSmall.height) / 2
      loot.announce:SetPoint("TOPRIGHT", body, "TOPRIGHT", -right, -(y + lift))
      right = right + loot.announce:GetWidth() + Kit.space.controls
    end
    if loot.add:IsShown() then
      loot.add:ClearAllPoints()
      local lift = (Kit.size.segment.height - Kit.size.buttonSmall.height) / 2
      loot.add:SetPoint("TOPRIGHT", body, "TOPRIGHT", -right, -(y + lift))
    end
    y = y + Kit.size.segment.height + TABS_GAP
  end
  if loot.hint:IsShown() then
    if not Kit.Width(loot.hint) then return false end
    loot.hint:ClearAllPoints()
    loot.hint:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
    local tall = math.ceil(loot.hint:GetStringHeight())
    if loot.filter:IsShown() then
      -- Reserves' filter sits on the hint's row, at the right.
      local field = Kit.size.field.height
      loot.filter:ClearAllPoints()
      loot.filter:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -y)
      loot.hint:ClearAllPoints()
      loot.hint:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(y + math.max(field - tall, 0) / 2))
      tall = math.max(tall, field)
    end
    y = y + tall + HINT_GAP
  end
  local empty = section.empty
  if empty:IsShown() then
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
    y = y + empty:GetHeight()
  end
  if loot.list:IsShown() then
    local content = 0
    for _, row in ipairs(loot.pool) do
      if row:IsShown() then
        local h = loot.layRow(row, content)
        if not h then return false end
        content = content + h
      end
    end
    loot.list.content:SetHeight(content)
    local room = section.frame:GetHeight() - top - y
    loot.list:SetHeight(math.max(math.min(content + 2, room), ROW + 2))
    loot.list.scroll:SetHeight(loot.list:GetHeight() - 2)
    loot.list.track:SetHeight(loot.list:GetHeight() - 2 * Kit.size.scrollBar.inset)
    Kit.ScrollTo(loot.list, loot.list.scroll:GetVerticalScroll())
    loot.list:ClearAllPoints()
    loot.list:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
    y = y + loot.list:GetHeight()
  end
  body:SetHeight(y)
end

-- The trade pop-up -------------------------------------------------------------------------------

-- Beside the game's trade window, whether or not the add-on's window is open (design B's
-- trade-placed, trade-by-hand and trade-wrong): from Trade.State, what the add-on put in, what is to
-- place by hand, and the copies in the offer owed to someone else. It blocks nothing.
Loot.TRADE_WORDS = {
  placed = { "The item is in the trade. Click Trade, and the award is confirmed when the trade completes.",
    "The items are in the trade. Click Trade, and the awards are confirmed when the trade completes." },
  byHand = { "The add-on couldn't put it in. Drag it from your bags into the trade, then click Trade.",
    "The add-on couldn't put them in. Drag them from your bags into the trade, then click Trade." },
  wrong = "This is owed to %s, not %s. Take it out of the trade, or the award stays open after it.",
  wrongMany = "These are owed to other people, not %s. Take them out of the trade, or their awards stay"
    .. " open after it.",
  nothing = "%s is owed nothing.",
}
Loot.TRADE_PILLS = { placed = { "ok", "Placed" }, byHand = { "warn", "Place by hand" },
  wrong = { "stop", "Wrong person" } }

local function tradeItem(entry, right, boxed)
  local drop = ns.Drops.Get(entry.id)
  local row = { id = entry.id, link = entry.link, item = drop and drop.item or itemOf(entry.link) or 0,
    right = right, boxed = boxed }
  describe(row)
  return row
end

-- The pop-up's content for the open trade, or nil when there is none to show: { kind ("placed",
-- "byHand" or "wrong"), tone, pill, partner (the name to show, or nil), items (each { link, name,
-- colour, icon, right (the words at its right), boxed (the tone of its box, or nil) }), text, help }.
function Loot.TradeView()
  local state = ns.Trade.State()
  if not state then return nil end
  local partner = state.partner or state.read
  local view = { partner = partner, items = {} }
  if #state.warnings > 0 then
    view.kind = "wrong"
    local same = true
    for _, w in ipairs(state.warnings) do
      view.items[#view.items + 1] = tradeItem(w, nil, "stop")
      same = same and w.winner == state.warnings[1].winner
    end
    local winner = state.warnings[1].winner
    if same then
      view.text = Loot.TRADE_WORDS.wrong:format(winner, state.partner)
      view.winner = winner
    else
      view.text = Loot.TRADE_WORDS.wrongMany:format(state.partner)
    end
    if not state.warnings[1].partnerOwed then view.help = Loot.TRADE_WORDS.nothing:format(state.partner) end
  elseif #state.copies > 0 then
    local byHand = 0
    for _, c in ipairs(state.copies) do
      local right, boxed
      if c.placed then
        right = c.state == "tradeable" and (timeWords(c.left) .. " left") or "Trade time unknown"
      elseif c.waiting then
        right = "Next trade"
      else
        boxed = "warn"
        byHand = byHand + 1
        right = c.bag and string.format("Bag %d, slot %d", c.bag + 1, c.slot) or "Not in your bags"
      end
      view.items[#view.items + 1] = tradeItem(c, right, boxed)
    end
    view.kind = byHand > 0 and "byHand" or "placed"
    local words = view.kind == "byHand" and Loot.TRADE_WORDS.byHand or Loot.TRADE_WORDS.placed
    view.text = words[(view.kind == "byHand" and byHand or #view.items) > 1 and 2 or 1]
  else
    return nil
  end
  view.tone, view.pill = Loot.TRADE_PILLS[view.kind][1], Loot.TRADE_PILLS[view.kind][2]
  return view
end

local TP_WIDTH, TP_PADX, TP_PADY, TP_ITEM, TP_BOXED, TP_GAP = Kit.size.popup, 14, 12, 24, 36, 4
local NOTE_TONE = { warn = { "warn-line", "warn-wash" }, stop = { "stop-line", "stop-wash" } }

local function newTradePopup()
  local popup = CreateFrame("Frame", "BureaucracyForeverTradePopup", UIParent)
  popup:SetWidth(TP_WIDTH)
  popup:SetFrameStrata("DIALOG")
  popup:EnableMouse(true)
  popup.box = Kit.BorderedBox(popup, Kit.radius.card, "line-strong", "ink-800")
  popup.eyebrow = Kit.Text(popup, "eyebrow")
  popup.eyebrow:SetPoint("LEFT", popup, "TOPLEFT", 1 + TP_PADX, -(1 + TP_PADY + Kit.size.pill.height / 2))
  Kit.SetText(popup.eyebrow, "Trade")
  popup.pills = {}
  for kind, def in pairs(Loot.TRADE_PILLS) do
    popup.pills[kind] = Kit.StatusPill(popup, def[1], def[2])
    popup.pills[kind]:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -(1 + TP_PADX), -(1 + TP_PADY))
  end
  popup.title = Kit.Text(popup, "strong")
  popup.rows = {}
  popup.text = Kit.Text(popup, "body")
  popup.text:SetWidth(TP_WIDTH - 2 - 2 * TP_PADX)
  popup.help = Kit.Text(popup, "help")
  popup.help:SetWidth(TP_WIDTH - 2 - 2 * TP_PADX)
  popup:Hide()
  return popup
end

local function newTradeItem(popup)
  local row = CreateFrame("Frame", nil, popup)
  row.box = Kit.BorderedBox(row, Kit.radius.control, "warn-line", "warn-wash")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(ICON, ICON)
  row.name = Kit.Text(row, "strong")
  row.right = Kit.Text(row, "help", "fg-2")
  return row
end

-- Draws the pop-up for the open trade, or hides it.
function Loot.RefreshTrade()
  local view = Loot.TradeView()
  local popup = Loot.tradePopup
  if not view then
    if popup then popup:Hide() end
    return
  end
  popup = popup or newTradePopup()
  Loot.tradePopup = popup
  popup.view = view
  for kind, pill in pairs(popup.pills) do pill:SetShown(kind == view.kind) end
  popup.title:SetText(view.partner and ("Trading with " .. ns.Window.ClassColour(view.partner)
    .. plain(view.partner) .. "|r") or "Trading")
  Kit.SetText(popup.text, view.text)
  popup.help:SetShown(view.help ~= nil)
  if view.help then Kit.SetText(popup.help, view.help) end
  -- A winner's name in the text is in the bright colour, as design B's bold.
  if view.winner then
    popup.text:SetText((view.text:gsub(view.winner:gsub("%p", "%%%0"),
      function() return hex("fg") .. plain(view.winner) .. "|r" end, 1)))
  end
  for i, item in ipairs(view.items) do
    local row = popup.rows[i] or newTradeItem(popup)
    popup.rows[i] = row
    row.model = item
    local tone = item.boxed and NOTE_TONE[item.boxed]
    Kit.Tint(row.box.line, tone and tone[1] or "ink-800", tone and 1 or 0)
    Kit.Tint(row.box.fill, tone and tone[2] or "ink-800", tone and 1 or 0)
    row.icon:SetTexture(item.icon)
    row.icon:SetShown(item.icon ~= nil)
    Kit.SetText(row.right, item.right or "")
    row:Show()
  end
  for i = #view.items + 1, #popup.rows do popup.rows[i]:Hide() end
  popup:ClearAllPoints()
  if TradeFrame then
    popup:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 8, 0)
  else
    popup:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
  popup:Show()
  local request = {}
  popup.request = request
  Kit.AfterFonts(function()
    if popup.request ~= request then return end
    return Loot.LayTrade(popup)
  end)
end

-- Lays the pop-up's parts out from the top down and fits its height.
function Loot.LayTrade(popup)
  local view = popup.view
  local inner = TP_WIDTH - 2 - 2 * TP_PADX
  local left, y = 1 + TP_PADX, 1 + TP_PADY + Kit.size.pill.height + 8
  if popup.title:SetFont(Kit.FontFile(ITEM_FONT), ITEM_SIZE, "") == false then return false end
  popup.title:ClearAllPoints()
  popup.title:SetPoint("TOPLEFT", popup, "TOPLEFT", left, -y)
  y = y + ITEM_SIZE + 10
  for i, item in ipairs(view.items) do
    local row = popup.rows[i]
    local height = item.boxed and TP_BOXED or TP_ITEM
    local pad = item.boxed and 9 or 0
    row:SetSize(inner, height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", popup, "TOPLEFT", left, -y)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", row, "LEFT", pad, 0)
    row.right:ClearAllPoints()
    row.right:SetPoint("RIGHT", row, "RIGHT", -pad, 0)
    local rightW = item.right and Kit.Width(row.right) or 0
    if not rightW then return false end
    if row.name:SetFont(Kit.FontFile(ITEM_FONT), item.boxed and Kit.type.strong.size or ITEM_SIZE, "")
      == false then
      return false
    end
    row.name:SetTextColor(1, 1, 1)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", pad + ICON + ICON_GAP, 0)
    local room = inner - 2 * pad - ICON - ICON_GAP - rightW - PILL_GAP
    if fit(row.name, { { item.name, item.colour } }, room) == false then return false end
    y = y + height + TP_GAP
  end
  y = y - TP_GAP + 10
  if not Kit.Width(popup.text) then return false end
  popup.text:ClearAllPoints()
  popup.text:SetPoint("TOPLEFT", popup, "TOPLEFT", left, -y)
  y = y + math.ceil(popup.text:GetStringHeight())
  if popup.help:IsShown() then
    if not Kit.Width(popup.help) then return false end
    popup.help:ClearAllPoints()
    popup.help:SetPoint("TOPLEFT", popup, "TOPLEFT", left, -(y + TP_GAP))
    y = y + TP_GAP + math.ceil(popup.help:GetStringHeight())
  end
  popup:SetHeight(y + TP_PADY + 1)
end

ns.Trade.OnChange(function() Loot.RefreshTrade() end)

-- Take all's panel -------------------------------------------------------------------------------

-- Under the game's loot window, whether or not the add-on's window is open (design B's take-all-corpse
-- and take-all-failed): shown to the loot master with master loot on, while Take all by itself is off,
-- after it left something on the corpse, or when a boss fight kept it from running. Never in
-- loot-by-hand: master loot off is the note's (Loot.State). Returns nil when there is no panel, else
-- { count, caption ("3 items to your bags" or "2 left: bags full"), line (what it says under the button,
-- or nil), tone ("stop" for a failure), refusal (why the button is greyed, or nil) }.
function Loot.TakeView()
  if ns.LootWindow.fake or ns.LootWindow.NumItems() == 0 or ns.Selection.IsQuiet() or not masterLootOn()
    or not ns.Popup.IsLootMaster() then
    return nil
  end
  local why, text = ns.TakeAll.Refusal()
  if why == "nothing" then return nil end
  local r = ns.TakeAll.Result()
  local failed = r and r.kind == "failed" and r or nil
  if not (failed or not ns.TakeAll.Auto() or ns.TakeAll.Skipped()) then return nil end
  local count = ns.TakeAll.Count()
  local view = { count = count, tone = failed and "stop" or nil }
  view.caption = failed and ns.TakeAll.Words(failed).short
    or string.format("%d %s to your bags", count, count == 1 and "item" or "items")
  if why then
    view.refusal = text:gsub("^%l", string.upper)
    view.line = why == "busy" and view.refusal or ("Take all can't run: " .. text)
  elseif failed then
    view.line = ns.TakeAll.Words(failed).help
  elseif not ns.TakeAll.Auto() then
    view.line = Loot.TAKE_OFF
  end
  return view
end

local TK_WIDTH, TK_PAD, TK_CAPTION_GAP = 230, 10, 8

local function newTakePanel()
  local panel = CreateFrame("Frame", "BureaucracyForeverTakeAllPanel", UIParent)
  panel:SetSize(TK_WIDTH, 60)
  panel:SetFrameStrata("DIALOG")
  panel:EnableMouse(true)
  panel.box = Kit.BorderedBox(panel, Kit.radius.card, "line-strong", "ink-800")
  panel.button = KitControls.Button(panel, "primary", Loot.TAKE_ALL, { ground = "ink-800",
    onClick = function()
      ns.TakeAll.Run()
      ns.Window.Refresh()
    end })
  panel.button:SetPoint("TOPLEFT", panel, "TOPLEFT", 1 + TK_PAD, -(1 + TK_PAD))
  panel.caption = Kit.Text(panel, "help")
  panel.caption:SetJustifyH("LEFT")
  panel.line = Kit.Text(panel, "help")
  panel.line:SetWidth(TK_WIDTH - 2 - 2 * TK_PAD)
  panel:Hide()
  return panel
end

local function layTake(panel)
  local view = panel.view
  if not Kit.Width(panel.caption) then return false end
  local button = panel.button
  -- The caption wraps in what the button leaves, so a long reason is read whole.
  panel.caption:SetWidth(TK_WIDTH - 2 - 2 * TK_PAD - button:GetWidth() - TK_CAPTION_GAP)
  local tall = math.max(button:GetHeight(), math.ceil(panel.caption:GetStringHeight()))
  panel.caption:ClearAllPoints()
  panel.caption:SetPoint("TOPLEFT", panel, "TOPLEFT", 1 + TK_PAD + button:GetWidth() + TK_CAPTION_GAP,
    -(1 + TK_PAD + (tall - math.ceil(panel.caption:GetStringHeight())) / 2))
  local y = 1 + TK_PAD + tall
  if view.line then
    if not Kit.Width(panel.line) then return false end
    panel.line:ClearAllPoints()
    panel.line:SetPoint("TOPLEFT", panel, "TOPLEFT", 1 + TK_PAD, -(y + 6))
    y = y + 6 + math.ceil(panel.line:GetStringHeight())
  end
  panel:SetHeight(y + TK_PAD + 1)
end

-- Draws the panel for the open loot window, or hides it.
function Loot.RefreshTake()
  local view = Loot.TakeView()
  local panel = Loot.takePanel
  if not view then
    if panel then panel:Hide() end
    return
  end
  panel = panel or newTakePanel()
  Loot.takePanel = panel
  panel.view = view
  Kit.SetText(panel.caption, view.caption)
  panel.caption:SetTextColor(Kit.Color(view.tone == "stop" and "fg-2" or "fg-3"))
  panel.line:SetShown(view.line ~= nil)
  if view.line then
    Kit.SetText(panel.line, view.line)
    panel.line:SetTextColor(Kit.Color(view.tone == "stop" and "stop" or "fg-3"))
  end
  if view.refusal then
    KitControls.DisableButton(panel.button, view.refusal, "tooltip")
  else
    KitControls.EnableButton(panel.button)
  end
  panel:ClearAllPoints()
  if LootFrame then
    panel:SetPoint("TOPLEFT", LootFrame, "BOTTOMLEFT", 0, -8)
  else
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
  panel:Show()
  local request = {}
  panel.request = request
  Kit.AfterFonts(function()
    if panel.request ~= request then return end
    return layTake(panel)
  end)
end

-- The list redraws on what changes it: the drops, the loot window, a Take all, the bags.
ns.Drops.OnChange(function() ns.Window.Refresh() end)
ns.Rolls.OnChange(function() ns.Window.Refresh() end)
ns.Session.OnChange(function() ns.Window.Refresh() end)
for _, event in ipairs({ "confirmed", "unconfirmed", "late" }) do
  ns.Tracking.On(event, function() ns.Window.Refresh() end)
end
for _, event in ipairs({ "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED",
  "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "ADDON_RESTRICTION_STATE_CHANGED", "ENCOUNTER_START",
  "ENCOUNTER_END" }) do
  ns.On(event, function() ns.Window.Refresh() end)
end
