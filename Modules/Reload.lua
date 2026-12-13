-- Reload: when a /reload is safe, and the one reload the add-on makes, from a Reload button's click
-- (#289; plan #276; design B, design/213-loot/decisions.md, The reload states). The prompts that show
-- the button are #290's and #291's.
--
-- A reload loses what the add-on holds only in memory: a Take all run going, a roll-off reading rolls
-- from a corpse, the loot window's hand-outs and the trade window's offer. Drops, awards and owed trades
-- are saved data and are kept. The game blocks ReloadUI from a timer or an event and allows it from a
-- click (BF Probe v8, #287), so nothing here calls it but Click.
local _, ns = ...

local Reload = {}
ns.Reload = Reload

-- Whether a click reloads (#287: it does on client 1.60.1.71346). Off, the prompts ask the officer to
-- type /reload instead, and Click reloads nothing.
Reload.button = true
-- What Click returns with the button off.
Reload.TYPE = "type /reload"
-- Seconds between checks while a callback waits: Take all and a roll-off end with no game event.
Reload.checkEvery = 1

-- The reasons, in the design's words, and the note a refused click shows (decisions.md, The reload
-- states, 3).
Reload.COMBAT = "you're in combat"
Reload.BOSS_FIGHT = "a boss fight is on"
Reload.TAKE_ALL = "Take all is still running"
Reload.ROLL_OFF = "a roll-off is reading rolls"
Reload.LOOT = "the loot window is open"
Reload.TRADE = "the trade window is open"
local AFTER = {
  [Reload.COMBAT] = "Reload once it ends.",
  [Reload.BOSS_FIGHT] = "Reload once it ends.",
  [Reload.TAKE_ALL] = "Reload once it's done.",
  [Reload.ROLL_OFF] = "Award it or end it, then Reload.",
  [Reload.LOOT] = "Close it, then Reload.",
  [Reload.TRADE] = "Close it, then Reload.",
}

-- "Not reloaded: <reason>. <what to do>", the red note under a refused Reload.
function Reload.Note(reason)
  return "Not reloaded: " .. reason .. ". " .. AFTER[reason]
end

local lootOpen, tradeOpen = false, false

-- nil when now is safe for a reload, else the reason (one of the six above).
function Reload.Check()
  if ns.TakeAll.InBossFight() then return Reload.BOSS_FIGHT end
  if InCombatLockdown() then return Reload.COMBAT end
  if ns.TakeAll.Running() then return Reload.TAKE_ALL end
  if ns.Rolls.Reading() then return Reload.ROLL_OFF end
  if lootOpen then return Reload.LOOT end
  if tradeOpen then return Reload.TRADE end
end

-- The callbacks waiting for a safe moment, and whether a check is due on the timer.
local waiting, ticking = {}, false

-- Checked again before each one: a callback may make now unsafe (open a window) for the next.
local function runWaiting()
  while #waiting > 0 and not Reload.Check() do
    local ok, why = pcall(table.remove(waiting, 1))
    if not ok then ns.Log("Reload: a callback waiting for a safe moment failed: " .. tostring(why)) end
  end
end

local function tick()
  ticking = false
  runWaiting()
  if #waiting > 0 then
    ticking = true
    C_Timer.After(Reload.checkEvery, tick)
  end
end

-- Runs fn once now is safe: at once if it is, else once the last unsafe state ends. fn runs from a
-- timer or an event, so it can't reload: the reload still needs a click.
function Reload.WhenSafe(fn)
  if not Reload.Check() then return fn() end
  waiting[#waiting + 1] = fn
  if not ticking then
    ticking = true
    C_Timer.After(Reload.checkEvery, tick)
  end
end

-- A Reload button's click: reloads when safe. Else it reloads nothing and returns why (a reason
-- above), or Reload.TYPE with the button off.
function Reload.Click()
  if not Reload.button then return Reload.TYPE end
  local why = Reload.Check()
  if why then return why end
  ReloadUI()
end

-- The windows, and the game's events that may end an unsafe state sooner than the next check.
-- TRADE_SHOW and TRADE_CLOSED arrived in BF Probe v7 part two (AGENTS.md); this check's use of them is
-- untested in the game.
ns.On("LOOT_OPENED", function() lootOpen = true end)
ns.On("LOOT_CLOSED", function()
  lootOpen = false
  runWaiting()
end)
ns.On("TRADE_SHOW", function() tradeOpen = true end)
ns.On("TRADE_CLOSED", function()
  tradeOpen = false
  runWaiting()
end)
for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "ENCOUNTER_END", "ADDON_RESTRICTION_STATE_CHANGED" }) do
  ns.On(event, runWaiting)
end
