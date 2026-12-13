-- ReloadPrompt: the notices that ask for a reload when one brings what the officer needs (#290; plan
-- #276; design B, design/213-loot/decisions.md, The reload states). Three reasons, each a notice keyed
-- by its reason and raid:
-- - the lock: a loaded raid's copy in use was made before its reserves locked (`reservesLockAt`), the
--   lock passed more than GRACE ago and the raid hasn't ended. With the helper present: Reload. Without
--   it: a fresh Copy reserves paste, with Open Settings.
-- - nothing newer: the lock prompt was shown for this same copy (`generated`) in an earlier session,
--   and the helper, present, still brought nothing newer. Saved per raid as
--   BureaucracyForeverDB.lockAsked[raidId] = generated when the lock prompt is first shown (#290's
--   decision), so it holds for a typed /reload too; a different copy clears it.
-- - another officer's raid: the group's chosen raid isn't loaded here (Selection.Status().waiting).
--   Reload with the helper present, the paste ask without it.
-- Each shows once per session, at a safe moment (Reload.WhenSafe) and held through a boss fight by
-- Notice; Later or the close mark leave it for the session. A Reload click at an unsafe moment keeps
-- the notice with the reason in red; with Reload.button off the notice says to type /reload. A notice
-- whose reason has gone (the raid loaded, a newer copy) is taken down. ReloadPrompt.Due() and
-- ReloadPrompt.View(prompt, why) give the prompts and their notices as data.
local _, ns = ...

local ReloadPrompt = {}
ns.ReloadPrompt = ReloadPrompt

-- Seconds after the lock before asking: the helper fetches every 30 seconds and writes a fresh inbox
-- once after each lock (robpaolella/bureaucracy-forever-helper#139).
ReloadPrompt.GRACE = 120
-- Seconds between checks, for a lock that passes while the game runs.
ReloadPrompt.checkEvery = 30

local raised = {}     -- keys shown this session
local pending = {}    -- keys due and not yet shown: waiting for a safe moment or their turn
local askedLock = {}  -- raid ids whose lock prompt was raised this session

local function plain(text) return (tostring(text):gsub("|", "||")) end
local function clock(at) return date("%H:%M", at) end

-- The saved lock prompts, put into the saved data only once one is shown.
local function asked() return ns.db.lockAsked or {} end

-- The loaded raids (Raids.Status), without putting an empty list into the saved data.
local function loaded()
  return ns.db.raids and ns.Raids.Status() or {}
end

-- The kept name of a raid with this code, for a chosen raid not loaded here; nil when none.
local function nameForCode(code)
  for _, info in pairs(ns.db.raidInfo or {}) do
    if type(info.code) == "string" and info.code:upper() == code then return info.name end
  end
end

-- The prompts due now, as data: { key, kind ("lock", "same" or "other"), helper, and for lock and same
-- raid, name, generated, lockAt, loadedAt, origin; for other code, name (nil when unknown), by }.
function ReloadPrompt.Due()
  local list = {}
  local helper = ns.Inbox.HelperPresent()
  local now = time()
  for _, raid in ipairs(loaded()) do
    local lock = raid.reservesLockAt
    if lock and raid.generated < lock and now > lock + ReloadPrompt.GRACE
      and now < raid.startsAt + raid.durationMin * 60 then
      local same = helper and asked()[raid.id] == raid.generated and not askedLock[raid.id]
      local kind = same and "same" or "lock"
      list[#list + 1] = { key = kind .. ":" .. raid.id, kind = kind, helper = helper, raid = raid.id,
        name = raid.name, generated = raid.generated, lockAt = lock, loadedAt = raid.loadedAt,
        origin = raid.origin }
    end
  end
  local selection = ns.Selection.Status()
  if selection.waiting and selection.code and selection.chosenBy and not ns.IsPlayer(selection.chosenBy) then
    list[#list + 1] = { key = "other:" .. selection.code, kind = "other", helper = helper,
      code = selection.code, name = nameForCode(selection.code), by = selection.chosenBy }
  end
  return list
end

local PASTE = "On %s's raid page, choose Copy reserves and paste it in Settings, under Site connection."
local UNNAMED_PASTE = "On that raid's page on the site, choose Copy reserves and paste it in Settings, "
  .. "under Site connection."

local raise, view

-- Opens Settings at Site connection, its first card: the page scrolled to the top.
local function openSettings()
  ns.Window.Open("settings")
  local page = ns.Settings.page
  if page and page.list then ns.Kit.ScrollTo(page.list, 0) end
end

-- The notice for a prompt (Notice.Raise's view); why, a reason from Reload.Check, adds the red
-- "Not reloaded: ..." note.
function ReloadPrompt.View(prompt, why)
  local title, text, small
  local reload = prompt.helper and prompt.kind ~= "same"
  local typeIt = reload and not ns.Reload.button
  if prompt.kind == "lock" then
    local name = plain(prompt.name)
    title = "Reserves have locked"
    text = "Reserves for " .. name .. " locked at " .. clock(prompt.lockAt) .. ". You "
      .. (prompt.origin == "pasted" and "pasted" or "loaded") .. " them at " .. clock(prompt.loadedAt) .. ". "
      .. (not reload and PASTE:format(name) or typeIt and "Type /reload in chat to load the final list."
        or "Reload to load the final list.")
    if reload and not typeIt then small = "Your drops and awards are kept through a reload." end
  elseif prompt.kind == "same" then
    title = "The final reserves haven't arrived"
    text = "You reloaded, but the helper still has " .. plain(prompt.name) .. "'s reserves from "
      .. clock(prompt.generated) .. ", before they locked at " .. clock(prompt.lockAt)
      .. ". Check that the helper is running on your computer."
    small = "Once it is, Reload from Settings, under Site connection."
  else
    -- With only the raid's code known, words that don't show the code (the conductor's decision on
    -- #290: https://github.com/robpaolella/bureaucracy-forever-addon/issues/290#issuecomment-7672436292).
    local name = prompt.name and plain(prompt.name)
    title = (name or "Their raid") .. " isn't loaded here"
    text = ns.Window.ClassColour(prompt.by) .. plain(prompt.by) .. "|r set this group to "
      .. (name and name .. ", but its" or "a raid whose") .. " reserves aren't in your add-on. "
      .. (not reload and (name and PASTE:format(name) or UNNAMED_PASTE) or typeIt
        and "Type /reload in chat to load them from the helper." or "Reload to load them from the helper.")
  end
  local actions = { { words = "Later" } }
  if not reload then
    actions[2] = { words = "Open Settings", primary = true, onClick = openSettings }
  elseif not typeIt then
    actions[2] = { words = "Reload", primary = true, keep = true, onClick = function()
      local refused = ns.Reload.Click()
      if refused then raise(prompt, refused ~= ns.Reload.TYPE and refused or nil) end
    end }
  end
  return { title = title, text = text, small = small, note = why and ns.Reload.Note(why) or nil,
    actions = actions }
end

local function find(key)
  for _, prompt in ipairs(ReloadPrompt.Due()) do
    if prompt.key == key then return prompt end
  end
end

-- Raises a due prompt by its key, unless its reason has gone.
local function raiseDue(key)
  local prompt = find(key)
  if prompt then return raise(prompt) end
  pending[key] = nil
end

-- Just before the notice is drawn: still due and safe now (else dropped, and raised again once safe),
-- then shown once a session, saving the lock prompt's copy for nothing newer, and drawn from the prompt
-- as it is now (a newer copy may have loaded while it waited). A notice raised again with a refused
-- click's note always shows as raised.
local function onShow(key)
  if raised[key] then return true end
  local prompt = find(key)
  if not prompt then
    pending[key] = nil
    return false
  end
  if ns.Reload.Check() then
    ns.Reload.WhenSafe(function() raiseDue(key) end)
    return false
  end
  pending[key], raised[key] = nil, true
  if prompt.kind == "lock" then
    askedLock[prompt.raid] = true
    ns.db.lockAsked = asked()
    ns.db.lockAsked[prompt.raid] = prompt.generated
  end
  return view(prompt)
end

view = function(prompt, why)
  local drawn = ReloadPrompt.View(prompt, why)
  drawn.onShow = function() return onShow(prompt.key) end
  return drawn
end

raise = function(prompt, why)
  ns.Notice.Raise(prompt.key, view(prompt, why))
end

-- Raises what is due (each at a safe moment), takes down what no longer is, and forgets a saved
-- lock prompt whose raid isn't loaded or has a different copy now.
function ReloadPrompt.Check()
  local copies = {}
  for _, raid in ipairs(loaded()) do copies[raid.id] = raid end
  local saved = asked()
  for raidId, generated in pairs(saved) do
    local raid = copies[raidId]
    if not raid or raid.generated ~= generated or not raid.reservesLockAt
      or generated >= raid.reservesLockAt then
      saved[raidId] = nil
    end
  end
  if ns.db.lockAsked and next(saved) == nil then ns.db.lockAsked = nil end
  local due = {}
  for _, prompt in ipairs(ReloadPrompt.Due()) do
    due[prompt.key] = true
    if not raised[prompt.key] and not pending[prompt.key] then
      pending[prompt.key] = true
      ns.Reload.WhenSafe(function() raiseDue(prompt.key) end)
    end
  end
  for _, keys in ipairs({ raised, pending }) do
    for key in pairs(keys) do
      if not due[key] then
        pending[key] = nil
        ns.Notice.Withdraw(key)
      end
    end
  end
end

local function tick()
  ReloadPrompt.Check()
  C_Timer.After(ReloadPrompt.checkEvery, tick)
end

ns.On("ADDON_LOADED", function(name)
  if name ~= ns.name then return end
  tick()
end)
ns.Raids.OnLoad(function() ReloadPrompt.Check() end)
ns.Raids.OnRemove(function() ReloadPrompt.Check() end)
ns.Selection.OnChange(function() ReloadPrompt.Check() end)
