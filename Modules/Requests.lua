-- Requests: what waits for this player's answer (#232), as design C shows it (design/214-members-council:
-- the roll-popup, rolled, open-roll, several and popup-closed states). A request is data the screens read:
-- the members' pop-up (RollPopup), the minimap count and, in later parts, the Loot section's For you card,
-- its rows and the "You won" pop-up. Each request kind names its requests and what each button does
-- (Requests.RegisterKind); Roll / Pass is the first kind, and the loot council's Want it / Pass (#325) adds
-- its own. A request is { kind, key, item (the item id), eyebrow, pill = { tone, word, dot }, tag (a plain
-- label), text, hint (a line under the text), stackHint (the same line, when stacked with others),
-- wear or time = { label, value, icon } (a line in a sunken box; icon, the worn item's), row (the Loot
-- row's key, owner;sid;copy), buttons = { { id, words, primary, look ("quiet"), closes (the pop-up
-- closes after it) } }, answer (nil while it waits for the player; the word of the pill it shows once
-- answered) }. It draws nothing and sends nothing but through the kind's buttons.
-- Only what the game-named loot master sent asks (Session.View's sessions of their own, not ended).
-- Assumed, not seen in WoW Forever: RandomRoll(1, 100) from a click rolls for the player, as part one's
-- run showed from a click (#206); a hand-typed /roll counts the same. An open call also takes main spec
-- (1-100) and off spec (1-99, #383): that the game prints "(1-99)" for RandomRoll(1, 99) is likewise
-- not checked in WoW Forever.
local _, ns = ...

local Requests = {}
ns.Requests = Requests

local kinds, order = {}, {}
local hooks = {}

-- Requests.RegisterKind(name, { collect = function() -> list of requests, press = function(request,
-- button) -> true, or nil and why }). Kinds are listed in the order they were registered.
function Requests.RegisterKind(name, def)
  if not kinds[name] then order[#order + 1] = name end
  kinds[name] = def
end

-- Requests.OnChange(fn): fn runs after anything that may change what waits: a session message, a roll
-- read, a button pressed.
function Requests.OnChange(fn) hooks[#hooks + 1] = fn end
function Requests.Changed()
  for _, fn in ipairs(hooks) do fn() end
end

-- Every request now open for the player, waiting or answered, kind by kind.
function Requests.List()
  local list = {}
  for _, name in ipairs(order) do
    for _, request in ipairs(kinds[name].collect()) do
      request.kind = name
      list[#list + 1] = request
    end
  end
  return list
end

-- The ones still waiting for the player's answer (a request with `info` only tells, like "You won").
function Requests.Waiting()
  local list = {}
  for _, request in ipairs(Requests.List()) do
    if not request.answer and not request.info then list[#list + 1] = request end
  end
  return list
end

function Requests.Find(key)
  for _, request in ipairs(Requests.List()) do
    if request.key == key then return request end
  end
end

-- Presses a request's button: returns true, or nil and why ("gone" when the request has closed, "no
-- button", or the kind's own reason).
function Requests.Press(key, id)
  local request = Requests.Find(key)
  if not request then return nil, "gone" end
  local found
  for _, button in ipairs(request.buttons) do
    if button.id == id then found = button end
  end
  if not found then return nil, "no button" end
  local ok, why = kinds[request.kind].press(request, id)
  Requests.Changed()
  return ok, why
end

-- Roll / Pass ------------------------------------------------------------------------------------------

local MODES = { HR = "hard reserved", SR = "soft reserved" }
local MORE_FROM = 4 -- past this many others, two are named and the rest counted

local function plain(name) return (tostring(name):gsub("|", "||")) end
local function coloured(name) return ns.Window.ClassColour(name) .. plain(name) .. "|r" end
local function strong(words) return "|cff" .. ns.Kit.color.fg.hex:sub(2) .. words .. "|r" end

-- "You, A and B": the player first, then the others named in the call.
local function who(call)
  local names = { "You" }
  local others = {}
  for _, name in ipairs(call.names) do
    if not ns.IsPlayer(name) then others[#others + 1] = name end
  end
  if #others >= MORE_FROM then
    names[2], names[3] = coloured(others[1]), coloured(others[2])
    names[4] = (#others - 2) .. " more"
  else
    for _, name in ipairs(others) do names[#names + 1] = coloured(name) end
  end
  if #names == 1 then return names[1] end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- What the player's own roll and the others' show, per request key (a re-roll is a new call, so a new
-- key): { mine, others = { [bare name] = their first roll } }. Like the loot master's count, a player's
-- first roll on a call is the one that counts. Kept for this session.
local rolls = {}
local clicked = {} -- by key: Roll was pressed and the game's roll line hasn't come yet

local function keyOf(owner, sid, copy, call) return table.concat({ owner, sid, copy, call }, ";") end

-- " Waiting on A and B.": those the call names who haven't rolled (their first names; past two, the rest
-- counted). A Pass by someone else isn't told to a member's copy, so a player who passed still counts.
local function waitingOn(call, seen)
  local left = {}
  for _, name in ipairs(call.names) do
    if not ns.IsPlayer(name) and not (seen.others or {})[ns.Rules.Bare(name)] then
      left[#left + 1] = name
    end
  end
  if #left == 0 then return "" end
  local words = {}
  for i = 1, math.min(#left, #left > 3 and 2 or 3) do
    words[i] = ns.Window.ClassColour(left[i]) .. plain(left[i]:match("^%S+")) .. "|r"
  end
  if #left > 3 then words[3] = (#left - 2) .. " more" end
  local last = table.remove(words)
  return " Waiting on " .. (#words > 0 and table.concat(words, ", ") .. " and " or "") .. last .. "."
end

-- One copy's open call as a request, or nil when the player isn't in it or it isn't a roll call.
local function rollRequest(session, held)
  local call = held.call
  if not (call and held.canPass and (call.mode == "HR" or call.mode == "SR" or call.mode == "OPEN")) then
    return nil
  end
  local key = keyOf(session.owner, session.sid, held.copy, call.rev)
  local request = { key = key, item = held.listing.item, session = session.sid, copy = held.copy,
    call = call, eyebrow = call.mode == "OPEN" and "Open roll" or "Roll-off",
    hint = "Or type /roll.", stackHint = "Or type /roll for the roll-off.",
    buttons = { { id = "pass", words = "Pass" }, { id = "roll", words = "Roll", primary = true } } }
  if call.mode == "OPEN" then
    request.hint = "Or type /roll (main spec) or /roll 99 (off spec)."
    request.stackHint = "Or type /roll (main spec) or /roll 99 (off spec)."
    request.buttons = { { id = "pass", words = "Pass" }, { id = "rollos", words = "Roll OS" },
      { id = "roll", words = "Roll MS", primary = true } }
  end
  if call.mode ~= "OPEN" then
    request.pill = { tone = call.mode == "HR" and "hr" or "sr", word = "Your " .. call.mode }
  end
  local seen = rolls[key]
  -- A roll made after a Pass still counts on the loot master's copy, so it shows over the Pass.
  if seen and seen.mine then
    request.answer, request.buttons, request.hint, request.stackHint = "Rolled", {}, nil, nil
    request.pill = { tone = "neutral", word = "Rolled", dot = true }
    local words = "You rolled " .. strong(seen.mine)
    if call.mode == "OPEN" then
      request.text = words .. " for " .. (seen.spec == "OS" and "off spec" or "main spec") .. ". Good luck!"
    else
      local best = 0
      for _, roll in pairs(seen.others or {}) do best = math.max(best, roll) end
      request.text = words .. (seen.mine >= best and ", the highest so far." or ".")
        .. waitingOn(call, seen)
    end
  elseif held.passed then
    request.answer, request.buttons, request.hint, request.stackHint = "Passed", {}, nil, nil
    request.pill = { tone = "neutral", word = "Passed", dot = true }
    request.text = "You passed."
  elseif call.mode == "OPEN" then
    request.text = "Nobody reserved it. Anyone can roll."
  elseif call.round > 1 then
    request.text = who(call) .. " tied. Roll again!"
  else
    request.text = who(call) .. " " .. MODES[call.mode] .. " it. Roll for it!"
  end
  return request
end

local function collectRolls()
  local list = {}
  local master = ns.Roles.LootMaster()
  if not master then return list end
  for _, session in ipairs(ns.Session.View()) do
    if session.owner == master and not session.ended then
      for _, held in ipairs(session.copies) do
        list[#list + 1] = rollRequest(session, held)
      end
    end
  end
  -- Oldest call first, so a hand-typed /roll counts for the newest and the list reads in order.
  table.sort(list, function(a, b)
    if a.call.rev ~= b.call.rev then return a.call.rev < b.call.rev end
    return a.key < b.key
  end)
  return list
end

local function pressRoll(request, id)
  if id == "pass" then
    local ok, why = ns.Session.Pass(request.session, request.copy)
    if not ok then return nil, why end
    return true
  end
  if clicked[request.key] then return nil, "already rolled" end
  clicked[request.key] = true
  RandomRoll(1, id == "rollos" and 99 or 100)
  return true
end

Requests.RegisterKind("roll", { collect = collectRolls, press = pressRoll })

-- A roll line from the game (a click's or a typed /roll, the player's or another's): counted on the open
-- roll calls it belongs to. The player's own goes to the request whose Roll was pressed, else the newest
-- call, and only if that hasn't been rolled on yet. A line the game hid is ignored (the pop-up isn't
-- shown in a fight).
ns.On("CHAT_MSG_SYSTEM", function(text)
  if issecretvalue and issecretvalue(text) then return end
  if type(text) ~= "string" then return end
  local name, roll, low, high = text:match("^(.-) rolls (%d+) %((%d+)%-(%d+)%)$")
  high = tonumber(high)
  if not name or tonumber(low) ~= 1 or (high ~= 100 and high ~= 99) then return end
  roll = tonumber(roll)
  local spec = high == 99 and "OS" or "MS"
  local open = collectRolls()
  -- A 1-99 roll is off spec, which only an open call counts.
  if spec == "OS" then
    local only = {}
    for _, request in ipairs(open) do
      if request.call.mode == "OPEN" then only[#only + 1] = request end
    end
    open = only
  end
  if ns.IsPlayer(name) then
    -- The call whose Roll was pressed, else the newest call: a roll counts once on a call, as on the
    -- loot master's copy (a Pass doesn't stop it).
    local target = open[#open]
    for _, request in ipairs(open) do
      if clicked[request.key] and request.answer ~= "Rolled" then target = request end
    end
    if target and target.answer == "Rolled" then target = nil end
    if target then
      clicked[target.key] = nil
      rolls[target.key] = rolls[target.key] or {}
      rolls[target.key].mine = roll
      rolls[target.key].spec = spec
    end
  else
    for _, request in ipairs(open) do
      local named = request.call.mode == "OPEN"
      for _, each in ipairs(request.call.names) do
        if ns.Rules.Bare(each) == ns.Rules.Bare(name) then named = true end
      end
      if named then
        local seen = rolls[request.key] or {}
        rolls[request.key] = seen
        seen.others = seen.others or {}
        seen.others[ns.Rules.Bare(name)] = seen.others[ns.Rules.Bare(name)] or roll
      end
    end
  end
  Requests.Changed()
end)

-- You won ----------------------------------------------------------------------------------------------
-- Design C's `won` state (#324): every award to the player from the game-named loot master, whatever the
-- method, tells them once. An info request: it asks nothing, and its OK (or a /reload after it) puts it
-- away for good, kept in db.wonSeen. A member's copy never holds the item, so it can't read the game's
-- trade-time line (ADDON-SPEC 10.8's R and B carry none): the time left is counted from the session's
-- `at` (when the loot master took the drops) against the trade window's length. The 2 hours is not
-- checked in the game for WoW Forever. Once it is over there is nothing to trade, so nothing shows.
Requests.TRADE_SECONDS = 2 * 60 * 60

local wonSeenNow = {} -- when ns.db isn't there yet

-- The keys put away; read without making the saved table, which only an OK makes.
local function wonSeen(make)
  if not ns.db then return wonSeenNow end
  if make then ns.db.wonSeen = ns.db.wonSeen or {} end
  return ns.db.wonSeen or wonSeenNow
end

-- "1 h 58 min", "1 h 05 min" (as design C writes it), "12 min" or "under 1 min".
function Requests.TimeWords(seconds)
  local minutes = math.floor(seconds / 60)
  if minutes < 1 then return "under 1 min" end
  if minutes < 60 then return minutes .. " min" end
  return ("%d h %02d min"):format(math.floor(minutes / 60), minutes % 60)
end

local function collectWon()
  local list = {}
  local master = ns.Roles.LootMaster()
  -- Nothing to trade when the player is the loot master themself.
  if not master or ns.IsPlayer(master) then return list end
  local seen = wonSeen()
  for _, session in ipairs(ns.Session.View()) do
    if session.owner == master then
      for _, held in ipairs(session.copies) do
        local stage = held.stage
        if stage and stage.kind == "R" and stage.outcome == "A" and stage.winner
          and ns.IsPlayer(stage.winner) then
          local key = "won;" .. keyOf(session.owner, session.sid, held.copy, stage.rev)
          local left = session.at and (session.at + Requests.TRADE_SECONDS - time())
          if not seen[key] and not (left and left <= 0) then
            local first = plain(master:match("^%S+"))
            local request = { key = key, item = held.listing.item, info = true, eyebrow = "You won",
              pill = { tone = "ok", word = "Won", dot = true },
              text = "Congratulations! " .. coloured(master) .. " will trade it to you.",
              buttons = { { id = "ok", words = "OK", primary = true } } }
            if left then
              request.time = { label = "Time left to trade", value = Requests.TimeWords(left) }
              request.hint = "Counted from when " .. first .. " picked it up. Stay near " .. first
                .. " and accept the trade."
            else
              request.hint = "Stay near " .. first .. " and accept the trade."
            end
            list[#list + 1] = request
          end
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.key < b.key end)
  return list
end

local function pressWon(request)
  wonSeen(true)[request.key] = true
  return true
end

Requests.RegisterKind("won", { collect = collectWon, press = pressWon })

-- Want it / Pass ---------------------------------------------------------------------------------------
-- Design C's council-popup, wanted, awarded-first and council-popup-council (#325): a copy the game-named
-- loot master put to the loot council (an open call of mode LC) asks the player Want it or Pass, unless
-- CanUse knows their class can't use it (council-cant-use: no request, the row says why). Want it sends
-- what the player wears in the item's slots (Council.Want) and shows "The council has been told you'd
-- like it." with Pass instead until the award; Pass sends once and closes. A council member's has Vote
-- too, which opens Loot at the item's row. Once awarded the request is gone, and a player who was asked
-- and hadn't answered is told who got it, once (its OK puts it away for good, as You won's). Which
-- copies were asked and not answered is known for this session only: after a /reload nothing is told.

Requests.COUNCIL = {
  eyebrow = "Loot council", ask = "The loot council is deciding on this item. Would you like it?",
  wanted = "The council has been told you'd like it.", passed = "You passed.", wear = "You wear",
  gave = "The council gave it to %s.",
}

-- The slot an equip location fills, as the item's tag.
Requests.SLOTS = {
  INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_BODY = "Shirt",
  INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs",
  INVTYPE_FEET = "Feet", INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands", INVTYPE_FINGER = "Finger",
  INVTYPE_TRINKET = "Trinket", INVTYPE_CLOAK = "Back", INVTYPE_WEAPON = "One-Hand",
  INVTYPE_2HWEAPON = "Two-Hand", INVTYPE_WEAPONMAINHAND = "Main Hand", INVTYPE_WEAPONOFFHAND = "Off Hand",
  INVTYPE_SHIELD = "Off Hand", INVTYPE_HOLDABLE = "Held In Off-hand", INVTYPE_RANGED = "Ranged",
  INVTYPE_RANGEDRIGHT = "Ranged", INVTYPE_THROWN = "Thrown", INVTYPE_RELIC = "Relic",
  INVTYPE_TABARD = "Tabard",
}

local asked = {} -- owner;sid;copy -> put to the player, not answered yet
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

local function slotOf(item)
  local info = C_Item and C_Item.GetItemInfoInstant
  return info and Requests.SLOTS[select(4, info(item))] or nil
end

-- The first item the player wears in the item's slots: its name in its quality's colour, and its icon.
local function wearing(item)
  local text = ns.Council.Worn(item)[1]
  if not text then return nil end
  local name, _, quality, _, _, _, _, _, _, icon = ns.GetItemInfo(text)
  if not name then
    name, _, quality, _, _, _, _, _, _, icon = ns.GetItemInfo(tonumber(text:match("^item:(%d+)")))
  end
  if not name then return nil end
  local rgb = ({ [2] = "uncommon", [3] = "rare", [4] = "epic" })[quality or -1]
  rgb = rgb and ns.KitData.QUALITY[rgb]
  if not rgb then return plain(name), icon end
  return ("|cff%02x%02x%02x"):format(rgb[1] * 255 + 0.5, rgb[2] * 255 + 0.5, rgb[3] * 255 + 0.5)
    .. plain(name) .. "|r", icon
end

-- Whether the player is on the game-named loot master's council.
function Requests.OnCouncil()
  for _, name in ipairs(ns.Council.Members()) do
    if ns.IsPlayer(name) then return true end
  end
  return false
end

local function councilRequest(session, held, member)
  local call, item = held.call, held.listing.item
  local copyKey = keyOf(session.owner, session.sid, held.copy)
  local words = Requests.COUNCIL
  local request = { key = "council;" .. keyOf(session.owner, session.sid, held.copy, call.rev), item = item,
    session = session.sid, copy = held.copy, call = call, row = copyKey, eyebrow = words.eyebrow,
    buttons = {} }
  if member then request.buttons[1] = { id = "vote", words = "Vote", look = "quiet", closes = true } end
  if held.wanted then
    asked[copyKey] = nil
    request.answer, request.text = "Sent", words.wanted
    request.pill = { tone = "ok", word = "Sent", dot = true }
    request.buttons[#request.buttons + 1] = { id = "pass", words = "Pass instead", look = "quiet" }
  elseif held.passed then
    asked[copyKey] = nil
    request.answer, request.text, request.buttons = "Passed", words.passed, {}
    request.pill = { tone = "neutral", word = "Passed", dot = true }
  else
    if ns.CanUse.Check(item) == false then
      asked[copyKey] = nil
      return nil
    end
    asked[copyKey] = true
    request.text, request.tag = words.ask, slotOf(item)
    local worn, icon = wearing(item)
    if worn then request.wear = { label = words.wear, value = worn, icon = icon or QUESTION_MARK } end
    request.buttons[#request.buttons + 1] = { id = "pass", words = "Pass" }
    request.buttons[#request.buttons + 1] = { id = "want", words = "Want it", primary = true }
  end
  return request
end

-- A copy the player was asked about and the council awarded before they answered: told once.
local function awardedFirst(session, held)
  local stage = held.stage
  local copyKey = keyOf(session.owner, session.sid, held.copy)
  if not asked[copyKey] or held.call then return nil end
  -- Ended with no award, or awarded some other way: the council's question is over, untold.
  if not (stage and stage.kind == "R" and stage.outcome == "A" and stage.method == "LOOT_COUNCIL") then
    if stage and stage.kind == "R" then asked[copyKey] = nil end
    return nil
  end
  if not stage.winner or ns.IsPlayer(stage.winner) then return nil end
  local key = "gone;" .. keyOf(session.owner, session.sid, held.copy, stage.rev)
  if wonSeen()[key] then return nil end
  return { key = key, item = held.listing.item, info = true, row = copyKey,
    eyebrow = Requests.COUNCIL.eyebrow,
    pill = { tone = "neutral", word = "Awarded", dot = true },
    text = Requests.COUNCIL.gave:format(coloured(stage.winner)),
    buttons = { { id = "ok", words = "OK", primary = true } } }
end

local function collectCouncil()
  local list = {}
  local master = ns.Roles.LootMaster()
  if not master then return list end
  local member = Requests.OnCouncil()
  for _, session in ipairs(ns.Session.View()) do
    if session.owner == master and not session.ended then
      for _, held in ipairs(session.copies) do
        local copyKey = keyOf(session.owner, session.sid, held.copy)
        if held.call and held.call.mode == "LC" and held.canPass then
          list[#list + 1] = councilRequest(session, held, member)
        elseif held.call then
          -- Called again as a roll-off: the council's question is over.
          asked[copyKey] = nil
        else
          list[#list + 1] = awardedFirst(session, held)
        end
      end
    end
  end
  table.sort(list, function(a, b)
    if a.info ~= b.info then return not a.info end
    if a.call and b.call and a.call.rev ~= b.call.rev then return a.call.rev < b.call.rev end
    return a.key < b.key
  end)
  return list
end

local function pressCouncil(request, id)
  if id == "ok" then
    wonSeen(true)[request.key] = true
    asked[request.row] = nil
    return true
  end
  if id == "vote" then
    ns.Window.Open("loot")
    ns.MembersLoot.Focus(request.row)
    return true
  end
  local ok, why
  if id == "want" then
    ok, why = ns.Council.Want(request.session, request.copy, request.call.rev)
  else
    ok, why = ns.Session.Pass(request.session, request.copy)
  end
  if not ok then return nil, why end
  return true
end

Requests.RegisterKind("council", { collect = collectCouncil, press = pressCouncil })

-- What the loot session holds changed: a call, a result, a Pass, a new loot master. The council's
-- questions are looked at first, so a copy awarded at once still knows it was asked.
ns.Session.OnChange(function()
  collectCouncil()
  Requests.Changed()
end)
-- The game now has an item's data: its class list may say who can use it.
ns.On("GET_ITEM_INFO_RECEIVED", function() Requests.Changed() end)
