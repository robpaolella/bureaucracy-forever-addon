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
-- from a boss fight (Owed.PostWaiting), and a copy with no boss asks for it first. Roll-off buttons and
-- Start an open roll instead are #298's. To trade (#230) lists the owed ledger's copies, most
-- urgent first (Loot.TradeRows): the winner, why, and the time left as a word and a colour, with
-- Handed over, Undo and a More menu that gives the copy to someone else (Loot.TradeAct, Loot.ElseList);
-- the pop-up beside the game's trade window (Loot.TradeView, Loot.RefreshTrade) is drawn from
-- Trade.State whether or not the window is open. Awards and Reserves show an empty state until their
-- builds (#246, #247).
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
  awards = { "No awards to show yet", "Tonight's awards show here in a later update." },
  reserves = { "No reserves to show yet", "The raid's reserves show here in a later update." },
  notOfficer = { "Nothing to show",
    "%s isn't an officer, so their drops, awards and trades don't reach your add-on." },
}

-- Design B's notes, in its words.
Loot.FIGHT = { "Boss fight.", "Awards you make now are announced in raid chat when it ends, and items"
  .. " you send to the loot council reach it then. Roll-offs wait for the end of the fight." }
Loot.NO_SNAPSHOT = "No reserves are loaded, so every item is an open roll and awards stay on this"
  .. " computer: they aren't sent to the other officers or the site. Load the raid's reserves in Settings"
  .. " to send them."
-- Until the loot master's drops reach other officers (#310), the officers' note says so (conductor's
-- decision on #229).
Loot.VIEWER = "%s is the loot master; only they can award. The drops they hold show only on their"
  .. " add-on for now."
Loot.NOT_OFFICER = { "%s is the loot master but isn't an officer.",
  "Their awards aren't recorded or sent to the site. Ask the raid leader to make an officer the loot"
    .. " master." }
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
Loot.ELIGIBILITY = "The game only lets you trade this to someone who was there. If the trade is"
  .. " refused, award it again to someone else."

local CONTENT = Kit.size.window.width - 2 - 2 * Kit.space.padSides
local ROW, SIDES, TOP, LINE1, LINE_GAP, ICON, ICON_GAP, PILL_GAP = 54, 10, 7, 20, 3, 18, 6, 8
local ACTIONS = 330 -- room on the right of a row for its actions
local ACTION_GAP, NOTE_AT, NOTE_BELOW = 6, 48, 8 -- design B's gap between actions; a refusal's note
local BAR, INSET_LEFT, INSET_SIDES, INSET_TOP, INSET_GAP = 3, 40, 12, 10, 8
local NOTE_SIDES, NOTE_TOP, NOTE_GAP, TABS_GAP, COUNT_GAP, HINT_GAP = 12, 8, 14, 14, 6, 10
local ITEM_FONT, ITEM_SIZE = "Archivo-Medium", 16
local MAX_CANDIDATES, MORE_AFTER = 40, 3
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

-- A copy's answer as parts: what the rules say, with the winners in their class colours.
function Loot.AnswerParts(row)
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
  if cands then
    for _, name in ipairs(cands) do
      if name == "Unknown" then args.candidates = nil end -- a name not loaded skips nobody
    end
  end
  local resolved = ns.Rules.Resolve(args)
  local mode, names = resolved.mode, {}
  for i, h in ipairs(resolved.contenders) do names[i] = h.char end
  row.names = names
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
local function held()
  local list = {}
  for _, d in ipairs(ns.Drops.List()) do
    local waiting = d.state == "held" or d.state == "taken"
      or (d.state == "unresolved" and not d.key and #unclaimed(d.item) > 0)
    if waiting then list[#list + 1] = d end
  end
  return list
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
  if ns.LootWindow.fake or not masterLootOn() or ns.Selection.IsQuiet() then return list end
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
  local raidId = ns.Selection.Status().activeRaid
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
    state.byHand = not state.take and ns.LootWindow.NumItems() > 0 and not ns.LootWindow.fake
      and not ns.Selection.IsQuiet() and not masterLootOn() and ns.TakeAll.Count() > 0
  end
  return state
end

-- Actions ------------------------------------------------------------------------------------

-- A row's buttons, left to right as drawn: { key ("award", "pick", "db" or "more"), kind, words, reason
-- (why it is greyed, or nil), tip (an enabled button's tooltip), pick (Disenchant/bank's remembered
-- pick; with none it opens the award menu) }. A roll-off or open roll shows no main button until #298.
-- lootMaster: the player is the loot master, who alone may award.
function Loot.Actions(row, lootMaster)
  local list = {}
  local reason = not lootMaster and Loot.ONLY_LM or nil
  if row.unresolved then
    if row.drop then list[1] = { key = "pick", kind = "primary", words = Loot.PICK, reason = reason } end
  elseif row.kind == "hr" or row.kind == "sr" then
    list[1] = { key = "award", kind = "primary", words = Loot.AWARD, reason = reason }
  end
  local pick = ns.Popup.DBPick(row.raid)
  local db = { key = "db", kind = "secondary", words = Loot.DB,
    reason = reason or (row.unresolved and Loot.PICK_FIRST) or nil }
  if not db.reason and pick then db.tip, db.pick = Loot.DB_TIP:format(pick), pick end
  list[#list + 1] = db
  list[#list + 1] = { key = "more", kind = "quiet", words = "", reason = reason, tip = Loot.MORE_TIP }
  return list
end

-- More's menu for a row, as drawn: { key ("someone" or "leave"), words, sub, reason (why it is greyed)
-- } and Kit.SEPARATOR. Start an open roll instead is #298's.
function Loot.MoreChoices(row)
  return { { key = "someone", words = Loot.SOMEONE, reason = row.unresolved and Loot.PICK_FIRST or nil },
    Kit.SEPARATOR, { key = "leave", words = Loot.LEAVE, sub = Loot.LEAVE_SUB } }
end

-- The reserve holders of an item in a raid, by bare name: trial and blocked holders don't count.
local function holdersOf(raidId, item)
  local snapshot = raidId and ns.Raids.Get(raidId)
  local reserves = snapshot and snapshot.reserves or {}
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
  local holders = holdersOf(row.raid, row.item)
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
-- Popup.GiveCouncil. A refusal records nothing and leaves its note in the row (Loot.Note).
function Loot.Act(key, action, boss, expect, char)
  ns.Owed.PostWaiting()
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

-- A time left as design B writes it: "6 min", "1 h 05 min".
local function timeWords(left)
  local minutes = math.floor(left / 60)
  if minutes < 1 then return "under 1 min" end
  if minutes < 60 then return minutes .. " min" end
  return string.format("%d h %02d min", math.floor(minutes / 60), minutes % 60)
end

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

-- The boss list a click asks from (Loot.BossMenu), drawn as a menu under its button, headed by the
-- pop-up's question; picking a boss carries on with the click. Made again only when its bosses change.
local asking, bossMenu, bossMenuOf = nil, nil, nil
local function askBoss(anchor, key, action, meant, char)
  local boss = Loot.BossMenu(key)
  if not boss then return end
  local items, sig = { { words = boss.title, disabled = true } }, {}
  for _, b in ipairs(boss.menu) do
    items[#items + 1] = { words = b.name, sub = b.killed and ("killed " .. b.killed) or nil, id = b.id }
    sig[#sig + 1] = b.id .. "=" .. b.name .. "=" .. tostring(b.killed)
  end
  sig = table.concat(sig, ";")
  if bossMenuOf ~= sig then
    if bossMenu then Kit.CloseMenu(bossMenu) end
    bossMenu = Kit.Menu(list.body, items, function(item)
      if asking then Loot.Act(asking.key, asking.action, item.id, asking.meant, asking.char) end
    end)
    bossMenuOf = sig
  end
  asking = { key = key, action = action, meant = meant, char = char }
  Kit.OpenMenu(bossMenu, anchor)
  Loot.bossMenu = bossMenu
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
    cached.menu = Kit.Menu(list.body, items, function(item) cached.onPick(item) end, width, most)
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
  local _, why, meant = Loot.Act(row.key, button.action)
  if why == "boss" then askBoss(button, row.key, button.action, meant) end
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
  row.answer = Kit.Text(row, "body")
  row.pick = KitControls.Button(row, "primary", Loot.PICK, { small = true, onClick = function(self)
    ns.Owed.PostWaiting()
    local key = self:GetParent().key
    open[key] = not open[key] or nil
    ns.Window.Refresh()
  end })
  row.award = KitControls.Button(row, "primary", Loot.AWARD, { small = true, onClick = onAction })
  row.award.action = "award"
  row.db = KitControls.Button(row, "secondary", Loot.DB, { small = true, onClick = onAction })
  row.db.action = "db"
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
    if not first then return end
    Kit.ShowTooltip(first, lines)
    Kit.sharedTooltip:ClearAllPoints()
    Kit.sharedTooltip:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 0, -Kit.space.group)
    self.tip = true
  end)
  row:SetScript("OnLeave", function(self)
    if self.tip then Kit.HideTooltip() end
    self.tip = nil
  end)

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

-- What a row's inset says: the group at its kill, or which copy is which.
local function insetWords(row, model)
  local inset = row.inset
  for _, button in ipairs(inset.copies) do button:Hide() end
  inset.picks = {}
  if model.unresolved then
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
    row.actions[#row.actions + 1] = button
  end
  for _, key in ipairs({ "pick", "award", "db", "more" }) do row[key]:SetShown(shown[key] == true) end
end

-- Fills a row from its model; its sizes are fitted in layRow.
local function fillRow(row, model, first, lootMaster)
  row.model, row.key = model, model.key
  row.line:SetShown(not first)
  row.bar:SetShown(model.group ~= nil or model.unresolved ~= nil)
  paintIcon(row.icon, model)
  row.hr:SetShown(model.kind == "hr" or model.kind == "hrroll")
  row.sr:SetShown(model.kind == "sr" or model.kind == "srroll")
  row.tag:SetShown(model.copy ~= nil)
  if model.copy then tagWords(row.tag, model.copy) end
  row.group:SetShown(model.group ~= nil)
  row.which:SetShown(model.unresolved ~= nil)
  fillActions(row, model, lootMaster)
  row.note:SetShown(notes[model.key] ~= nil)
  if notes[model.key] then Kit.SetText(row.note, notes[model.key]) end
  row.inset:SetShown(open[model.key] == true and (model.group ~= nil or model.unresolved ~= nil))
  if row.inset:IsShown() then insetWords(row, model) end
  row:Show()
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
  for _, pill in ipairs({ row.hr, row.sr, row.tag, row.group, row.which }) do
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
    elseMenu = Kit.Menu(list.body, items, function(item)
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
  loot.hint = Kit.Text(body, "help")
  loot.hint:SetWidth(CONTENT)
  Kit.SetText(loot.hint, Loot.TRADE_HINT)
  loot.list = Kit.ScrollList(body, CONTENT, 100)
  loot.rows, loot.tradeRows = {}, {}
  list = loot
end

-- Shows a sub-tab: drops, trade, awards or reserves. Returns false for any other.
function Loot.SelectTab(key)
  if not Loot.TAB_NAMES[key] then return false end
  tab = key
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
  local rows = shownLists and Loot.Rows() or {}
  local trade, due = shownLists and Loot.TradeRows() or {}, false
  for _, model in ipairs(trade) do due = due or model.due end
  loot.count = #rows
  -- A note goes with its row.
  local keys = {}
  for _, models in ipairs({ rows, trade }) do
    for _, model in ipairs(models) do keys[model.key] = true end
  end
  for key in pairs(notes) do
    if not keys[key] then notes[key] = nil end
  end
  -- The boss list closes once its copy has left the list (another corpse, a hand-out elsewhere).
  if asking and not keys[asking.key] then
    asking = nil
    if bossMenu then Kit.CloseMenu(bossMenu) end
  end
  -- So do More's menu and the award menu.
  if menuOf and not keys[menuOf] then
    menuOf = nil
    for _, cached in pairs(made) do Kit.CloseMenu(cached.menu) end
  end
  tabWords(loot.tabs, { drops = #rows, trade = #trade }, due)
  local models = tab == "drops" and rows or tab == "trade" and trade or {}
  local pool = tab == "trade" and loot.tradeRows or loot.rows
  local fill, make = fillRow, newRow
  if tab == "trade" then fill, make = fillTradeRow, newTradeRow end
  local showRows = state.lists and #models > 0
  loot.list:SetShown(showRows)
  loot.hint:SetShown(showRows and tab == "trade")
  loot.pool, loot.layRow = pool, tab == "trade" and layTradeRow or layRow
  for _, rowList in ipairs({ loot.rows, loot.tradeRows }) do
    for _, row in ipairs(rowList) do row:Hide() end
  end
  if showRows then
    for i, model in ipairs(models) do
      pool[i] = pool[i] or make(loot.list.content)
      fill(pool[i], model, i == 1, state.lootMaster)
    end
  end
  empty:SetShown(not showRows)
  if state.lists and (tab == "awards" or tab == "reserves" or (tab == "trade" and #trade == 0)) then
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
    loot.byHand }) do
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
    y = y + Kit.size.segment.height + TABS_GAP
  end
  if loot.hint:IsShown() then
    if not Kit.Width(loot.hint) then return false end
    loot.hint:ClearAllPoints()
    loot.hint:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
    y = y + math.ceil(loot.hint:GetStringHeight()) + HINT_GAP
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
for _, event in ipairs({ "LOOT_OPENED", "LOOT_CLOSED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED",
  "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "ADDON_RESTRICTION_STATE_CHANGED", "ENCOUNTER_START",
  "ENCOUNTER_END" }) do
  ns.On(event, function() ns.Window.Refresh() end)
end
