-- CouncilTable: the loot council's table (#233), as design B's council state draws it inside the loot
-- master's row (design/213-loot, revision 1) and design C's council view shows it to a council member
-- (design/214-members-council, revision 1; #326): the heading with when it was sent and the counts,
-- each person who wants the item (their class icon, what they wear, what they've won this raid, their
-- reserve, the votes for them with the voters' first names), a Vote button for a council member, and a
-- hint. Built once: with the loot master's actions (actions = true) it adds Add someone by hand and
-- Take it back under the table, and clicking a person picks them for the row's award; without, neither
-- shows, and a council member's hint is design C's. CouncilTable.Over turns a council member's last
-- view into design C's council-awarded: greyed, no Vote, the award line and a Close.
-- CouncilTable.View is the model, from Council.Seen, Council.Votes and Council.Members; New, Fill and
-- Lay draw it into a frame the caller places (Loot's row inset).
local _, ns = ...

local Kit, KitControls = ns.Kit, ns.KitControls

local CouncilTable = {}
ns.CouncilTable = CouncilTable

-- Design B's words.
CouncilTable.HEADING = "Loot council"
CouncilTable.COLUMNS = { "Wants it", "Wears now", "Won tonight", "Reserve", "Votes" }
CouncilTable.VOTE, CouncilTable.YOURS = "Vote", "Your vote"
CouncilTable.ADD, CouncilTable.BACK = "Add someone by hand", "Take it back"
CouncilTable.OPEN = "Votes are open to the council."
CouncilTable.YOU_AWARD = "You award: usually the most votes, and a tie is your call."
CouncilTable.NONE = "None"
-- Not drawn in design B (#233's decisions, in the PR): nobody wanting it yet, everyone voted, a
-- request waiting in the queue, and the award button's reasons.
CouncilTable.NOBODY = "Nobody wants it yet."
CouncilTable.ALL_VOTED = "Everyone on the council has voted."
CouncilTable.WAITING_FIGHT = "goes to the council when the fight ends"
CouncilTable.WAITING = "sending to the council"
CouncilTable.TIE = "A tie: pick a name in the table to award."
CouncilTable.ADD_TITLE = "Add to who wants it"
-- Design C's, for a council member (council-vote, council-voted, council-awarded).
CouncilTable.WANTED = "Wanted it"
CouncilTable.FINAL = "%s makes the final call."
CouncilTable.CHANGE = "You can change yours until %s decides."
CouncilTable.OVER, CouncilTable.YOU_VOTED = "Voting is over.", "You voted for %s."
CouncilTable.AWARDED = "%s awarded it to %s at %s"
CouncilTable.CLOSE = "Close"

local bare = ns.Rules.Bare
local plain = ns.Sync.Plain

-- The table's columns (x from the inner left; Won tonight is right-aligned at its x), row heights and
-- text inset, as Loot's roll-off table.
local COL = { wears = 220, won = 426, reserve = 444, votes = 518 }
local MINI = { head = 22, row = 28, sides = 8 }
local TOP, GAP, CHIP_GAP, COUNT_GAP, ADD_MENU = 10, 8, 4, 6, 260

local ICON, ICON_GAP = 14, 6 -- the game's class icon before a name (atlas classicon-<class>)

-- The names the loot master picked to award, by sid;copy;call: saved in BureaucracyForeverDB.session,
-- so a /reload keeps the pick; a call no longer open is forgotten at the next pick.
local function picks()
  local saved = ns.Session.saved
  if type(saved.councilPicked) ~= "table" then saved.councilPicked = {} end
  return saved.councilPicked
end

local function firstOf(name) return name:match("^(%S+)") or name end
local function me() return bare(ns.PlayerName() or "") end
local function hex(name) return "|cff" .. Kit.color[name].hex:sub(2) end

-- A worn item's name from its item:... text, as the game knows it, else "Item <id>".
local function itemName(text)
  local id = tonumber(text:match("item:(%d+)"))
  local name = id and ns.GetItemInfo(id)
  return name or ("Item " .. tostring(id))
end

-- "A", "A and B", "A, B and C".
local function listOf(names)
  if #names <= 1 then return names[1] or "" end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- The table of the game-named loot master's council request for a copy (sid, copy), or nil when the
-- copy has none open and none waiting (requested: the loot master's own request still in the queue).
-- actions: the loot master's view. { sid, copy, call, pending (the request hasn't left yet), summary
-- (the heading's line), people = { { name, class, worn (words), won, reserve ("HR", "SR" or nil), votes,
-- voters = { { words, mine } }, mine (the player's vote is for them), top } } (most votes first),
-- canVote (the player is on the council), held (set by the caller: Vote hidden, as in a boss fight), hint,
-- actions, winner (the person Award goes to: the one
-- picked, else the single most votes), tie }.
function CouncilTable.View(sid, copy, options)
  options = options or {}
  local view = { sid = sid, copy = copy, actions = options.actions == true, people = {} }
  local votes = ns.Council.Votes(sid, copy)
  if not votes then
    if not options.requested then return nil end
    view.pending = true
    view.summary = ns.Window.InBossFight() and CouncilTable.WAITING_FIGHT or CouncilTable.WAITING
    return view
  end
  view.call = votes.call
  local council = ns.Council.Members()
  local onCouncil = {}
  for _, name in ipairs(council) do onCouncil[name] = true end
  view.canVote = onCouncil[me()] == true
  -- Each voter's vote, the player's own as this copy gave it (the tally may not carry it yet).
  local byVoter = {}
  for _, vote in ipairs(votes.votes) do byVoter[vote.voter] = vote.person end
  -- After a late join this copy hasn't given the vote itself: the tally's is the player's.
  local myVote = votes.mine
  if view.canVote then
    if not votes.given then myVote = byVoter[me()] end
    byVoter[me()] = myVote
  end
  local byName = {}
  for _, seen in ipairs(ns.Council.Seen(sid, copy, votes.call)) do
    local worn = {}
    for i, text in ipairs(seen.worn or {}) do worn[i] = itemName(text) end
    local person = { name = seen.name, class = seen.class,
      worn = #worn > 0 and table.concat(worn, ", ") or CouncilTable.NONE,
      won = #(seen.won or {}), reserve = seen.reserve, votes = 0, voters = {},
      mine = myVote == seen.name }
    byName[seen.name] = person
    view.people[#view.people + 1] = person
  end
  local cast = 0
  for _, voter in ipairs(council) do
    local person = byName[byVoter[voter] or ""]
    if person then
      cast = cast + 1
      person.votes = person.votes + 1
      local mine = voter == me()
      local words = firstOf(voter) .. (mine and " (you)" or "")
      -- The player's own chip first, as design B draws it.
      table.insert(person.voters, mine and 1 or #person.voters + 1, { words = words, mine = mine })
    end
  end
  table.sort(view.people, function(a, b)
    if a.votes ~= b.votes then return a.votes > b.votes end
    return a.name < b.name
  end)
  -- The award: the name picked, else the single most votes.
  local key = table.concat({ sid, copy, votes.call }, ";")
  local top = view.people[1]
  local pick = picks()[key]
  if view.actions and pick and byName[pick] then
    view.winner = byName[pick]
  elseif top and not (view.people[2] and view.people[2].votes == top.votes) then
    view.winner = top
  end
  view.tie = top ~= nil and view.winner == nil
  for _, person in ipairs(view.people) do
    person.top = (view.actions and person == view.winner) or (not view.actions and person.mine) or nil
  end
  -- The heading's line: sent at, who wants it and the answers' counts (from the tally), the votes.
  local parts = { "sent at " .. date("%H:%M", votes.call) }
  local counts = { #view.people .. (#view.people == 1 and " wants it" or " want it") }
  if votes.passed then
    counts[#counts + 1] = votes.passed .. " passed"
    if votes.waiting > 0 then
      counts[#counts + 1] = votes.waiting .. (votes.waiting == 1 and " hasn't" or " haven't") .. " answered"
        .. (votes.noaddon > 0 and (" (" .. votes.noaddon .. " without the add-on)") or "")
    end
  end
  parts[2] = table.concat(counts, ", ")
  parts[3] = "votes: " .. cast .. " of " .. #council
  view.summary = table.concat(parts, " · ")
  view.cast, view.size = cast, #council
  -- The hint: who hasn't voted, that votes are open, and for the loot master who awards; a council
  -- member's in design C's words, with who decides.
  local missing, you = {}, false
  for _, voter in ipairs(council) do
    if not byName[byVoter[voter] or ""] then
      if voter == me() then you = true else missing[#missing + 1] = firstOf(voter) end
    end
  end
  local hint
  if view.actions or not view.canVote then
    if you then table.insert(missing, 1, "You") end
    hint = { #missing == 0 and CouncilTable.ALL_VOTED or (listOf(missing)
      .. ((#missing == 1 and not you) and " hasn't voted." or " haven't voted.")), CouncilTable.OPEN }
    if view.actions then hint[#hint + 1] = CouncilTable.YOU_AWARD end
  else
    if you then missing[#missing + 1] = "you" end
    local waiting = CouncilTable.ALL_VOTED
    if #missing == 1 then
      waiting = "Waiting on " .. (you and "your" or (missing[1] .. "'s")) .. " vote."
    elseif #missing > 1 then
      waiting = "Waiting on votes from " .. listOf(missing) .. "."
    end
    local master = firstOf(ns.Roles.LootMaster() or "")
    hint = { waiting, CouncilTable.OPEN,
      (myVote and CouncilTable.CHANGE or CouncilTable.FINAL):format(master) }
  end
  if #view.people == 0 then hint[1] = CouncilTable.NOBODY end
  view.hint = table.concat(hint, " ")
  return view
end

-- A council member's last view of a request (View, without actions) as it reads once the loot master
-- awarded it (stage, the copy's R) to the winner: design C's council-awarded, everyone greyed but the
-- winner, no Vote, the award line and "Voting is over. You voted for X." (the vote left out when the
-- player hadn't voted), with Close. by: the loot master. A new view; the one given is unchanged.
function CouncilTable.Over(last, stage, by)
  local view = { sid = last.sid, copy = last.copy, call = last.call, over = true, actions = false,
    canVote = false, people = {}, cast = last.cast, size = last.size, winner = stage.winner,
    by = firstOf(by), at = date("%H:%M", stage.rev) }
  local voted
  for i, person in ipairs(last.people) do
    local copy = {}
    for k, v in pairs(person) do copy[k] = v end
    copy.top = person.name == stage.winner or nil
    view.people[i] = copy
    if person.mine then voted = person.name end
  end
  view.summary = CouncilTable.AWARDED:format(view.by, stage.winner or "", view.at)
    .. " · votes: " .. (last.cast or 0) .. " of " .. (last.size or 0)
  view.hint = CouncilTable.OVER .. (voted and (" " .. CouncilTable.YOU_VOTED:format(voted)) or "")
  return view
end

-- The loot master picks name in the table to award instead of the most votes; picking them again lets
-- go. Returns true, or false when the copy has no open request or name doesn't want it.
function CouncilTable.Pick(sid, copy, name)
  local votes = ns.Council.Votes(sid, copy)
  if not votes then return false end
  for _, seen in ipairs(ns.Council.Seen(sid, copy, votes.call)) do
    if seen.name == bare(name) then
      local saved, master = picks(), ns.Roles.LootMaster()
      for key in pairs(saved) do
        local s, c, call = key:match("^(%w+);(%d+);(%d+)$")
        local open = master and ns.SessionStore.OpenCall(master, s, tonumber(c))
        if not (open and open.rev == tonumber(call)) then saved[key] = nil end
      end
      local key = table.concat({ sid, copy, votes.call }, ";")
      ns.Session.Keep()
      saved[key] = saved[key] ~= seen.name and seen.name or nil
      ns.Window.Refresh()
      return true
    end
  end
  return false
end

-- The names Add someone by hand offers: the group less those already wanting it.
function CouncilTable.AddList(sid, copy)
  local wanting = {}
  for _, seen in ipairs(ns.Council.Seen(sid, copy)) do wanting[seen.name] = true end
  local list = {}
  for _, name in ipairs(ns.Popup.Roster()) do
    if name and not wanting[bare(name)] then list[#list + 1] = bare(name) end
  end
  table.sort(list)
  return list
end

-- Drawing ----------------------------------------------------------------------------------------

local function newLine(part)
  local parent = part.parent
  local line = CreateFrame("Button", nil, parent)
  line.fill = Kit.Line(line, "teal-wash", 10, 10, "BACKGROUND")
  line.sep = Kit.Line(line, "line-faint", 10, 1)
  line.icon = line:CreateTexture(nil, "ARTWORK")
  line.icon:SetSize(ICON, ICON)
  line.name = Kit.Text(line, "body", "fg-2")
  line.wears = Kit.Text(line, "help", "fg-3")
  line.won = Kit.Text(line, "body", "fg-2")
  line.hr, line.sr = Kit.Pill(line, "hr", "HR"), Kit.Pill(line, "sr", "SR")
  line.none = Kit.Text(line, "help", "fg-3")
  Kit.SetText(line.none, CouncilTable.NONE)
  line.count = Kit.Text(line, "strong", "fg")
  line.chips = {}
  line.more = Kit.Tag(line, "+1") -- the votes that don't fit, named in the line's tooltip
  -- Hovering a line gives what its cut parts leave out: the whole of what they wear, and every voter
  -- when some don't fit.
  line:SetScript("OnEnter", function(self)
    local lines = {}
    if self.wears.cut then lines[1] = "Wears " .. self.wears.whole end
    if self.hidden and self.hidden > 0 then
      for _, voter in ipairs(self.person.voters) do lines[#lines + 1] = voter.words end
    end
    if #lines == 0 then return end
    Kit.ShowTooltip(self.wears.cut and self.wears or self.more, lines)
    self.tip = true
  end)
  line:SetScript("OnLeave", function(self)
    if self.tip then Kit.HideTooltip() end
    self.tip = nil
  end)
  line.yours = Kit.Text(line, "help", "fg-3")
  Kit.SetText(line.yours, CouncilTable.YOURS)
  line.vote = KitControls.Button(line, "quiet", CouncilTable.VOTE, { small = true, ground = "ink-850",
    onClick = function()
      local view = part.view
      local ok, why = ns.Council.Vote(view.sid, view.copy, line.person.name)
      if not ok then ns.Log("Council table: vote refused: " .. tostring(why)) end
      ns.Window.Refresh()
    end })
  line:SetScript("OnClick", function()
    local view = part.view
    if view and view.actions and line.person then CouncilTable.Pick(view.sid, view.copy, line.person.name) end
  end)
  part.lines[#part.lines + 1] = line
  return line
end

-- A vote chip: a tag, teal for the player's own.
local function chip(line, i)
  if not line.chips[i] then line.chips[i] = Kit.Tag(line, "") end
  return line.chips[i]
end

-- The add menu: the group less those who want it; choosing one adds them by hand.
local function openAdd(part, anchor)
  local view = part.view
  local items = { { words = CouncilTable.ADD_TITLE, disabled = true } }
  for i, name in ipairs(CouncilTable.AddList(view.sid, view.copy)) do
    items[#items + 1] = { words = ns.Window.ClassColour(name) .. plain(name) .. "|r", id = i, name = name }
  end
  if part.menu then Kit.CloseMenu(part.menu) end
  -- Made on the window, not in the table: Loot's list would cut it off (#380).
  part.menu = Kit.Menu(ns.Window.frame, items, function(item)
    local ok, why = ns.Council.Add(view.sid, view.copy, item.name)
    if not ok then ns.Log("Council table: add refused: " .. tostring(why)) end
    ns.Window.Refresh()
  end, ADD_MENU, 300)
  Kit.OpenMenu(part.menu, anchor)
  part.menu:ClearAllPoints()
  part.menu:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, Kit.space.group)
end

-- Makes the table's pieces in parent (a frame the caller sizes and places), hidden until filled.
function CouncilTable.New(parent)
  local part = { parent = parent, lines = {}, cols = {} }
  part.title = Kit.Text(parent, "buttonSmall", "fg-2")
  part.title:SetWordWrap(false)
  for i = 1, #CouncilTable.COLUMNS do part.cols[i] = Kit.Text(parent, "label", "fg-3") end
  part.rule = Kit.Line(parent, "line", 10, 1)
  part.hint = Kit.Text(parent, "help", "fg-3")
  part.add = KitControls.Button(parent, "quiet", CouncilTable.ADD, { small = true, ground = "ink-850",
    onClick = function(self) openAdd(part, self) end })
  part.back = KitControls.Button(parent, "quiet", CouncilTable.BACK, { small = true, ground = "ink-850",
    onClick = function()
      local ok, why = ns.Council.EndRequest(part.view.sid, part.view.copy)
      if not ok then ns.Log("Council table: take back refused: " .. tostring(why)) end
      ns.Window.Refresh()
    end })
  -- The awarded view's Close: the view's onClose puts it away.
  part.close = KitControls.Button(parent, "quiet", CouncilTable.CLOSE, { small = true, ground = "ink-850",
    onClick = function()
      local view = part.view
      if view and view.onClose then view.onClose() end
    end })
  CouncilTable.Hide(part)
  return part
end

-- Hides every piece.
function CouncilTable.Hide(part)
  part.view = nil
  for _, piece in ipairs({ part.title, part.rule, part.hint, part.add, part.back, part.close }) do
    piece:Hide()
  end
  for _, col in ipairs(part.cols) do col:Hide() end
  for _, line in ipairs(part.lines) do line:Hide() end
  if part.menu then Kit.CloseMenu(part.menu) end
end

-- Fills the pieces from a view (CouncilTable.View); Lay places them.
function CouncilTable.Fill(part, view)
  part.view = view
  local summary = hex("fg-3") .. plain(view.summary) .. "|r"
  if view.over then
    -- The winner in their class colour, as design C draws the award line.
    summary = hex("fg-3") .. plain(view.by) .. " awarded it to |r" .. ns.Window.ClassColour(view.winner or "")
      .. plain(view.winner or "") .. "|r" .. hex("fg-3") .. " at " .. view.at .. " · votes: " .. view.cast
      .. " of " .. view.size .. "|r"
  end
  Kit.SetText(part.title, plain(CouncilTable.HEADING) .. "  " .. summary)
  part.title:Show()
  local listed = #view.people > 0
  for i, col in ipairs(part.cols) do
    col:SetShown(listed)
    Kit.SetText(col, (i == 1 and view.over) and CouncilTable.WANTED or CouncilTable.COLUMNS[i])
  end
  part.rule:SetShown(listed)
  for i, person in ipairs(view.people) do
    local line = part.lines[i] or newLine(part)
    line.person = person
    line.fill:SetShown(person.top == true)
    line.sep:SetShown(i < #view.people)
    Kit.SetText(line.name, ns.Window.ClassColour(person.name) .. plain(person.name) .. "|r")
    if person.class then line.icon:SetAtlas("classicon-" .. person.class) end
    line.icon:SetShown(person.class ~= nil)
    Kit.SetText(line.wears, person.worn)
    Kit.SetText(line.won, tostring(person.won))
    -- Once voting is over, everyone but the winner is greyed.
    local grey = view.over and not person.top
    line.won:SetTextColor(Kit.Color(grey and "fg-3" or "fg-2"))
    line.count:SetTextColor(Kit.Color(grey and "fg-3" or "fg"))
    line.hr:SetShown(person.reserve == "HR")
    line.sr:SetShown(person.reserve == "SR")
    line.none:SetShown(person.reserve == nil)
    Kit.SetText(line.count, tostring(person.votes))
    for j, voter in ipairs(person.voters) do
      local tag = chip(line, j)
      Kit.SetText(tag.text, voter.words)
      Kit.Tint(tag.box.line, voter.mine and "teal-line" or "line-strong")
      Kit.Tint(tag.box.fill, voter.mine and "teal-wash" or "ink-700")
      tag.text:SetTextColor(Kit.Color(voter.mine and "teal-text" or "fg-2"))
      tag:Show()
    end
    for j = #person.voters + 1, #line.chips do line.chips[j]:Hide() end
    line.yours:SetShown(view.canVote and person.mine)
    line.vote:SetShown(view.canVote and not person.mine and not view.held)
    line:Show()
  end
  for i = #view.people + 1, #part.lines do part.lines[i]:Hide() end
  Kit.SetText(part.hint, view.hint or "")
  part.hint:SetShown(view.hint ~= nil)
  part.add:SetShown(view.actions and not view.pending)
  part.back:SetShown(view.actions)
  part.close:SetShown(view.over == true)
end

-- Lays the filled pieces out in width from the parent's top, inset by sides. Returns the height used,
-- or false to try again once the fonts have loaded.
function CouncilTable.Lay(part, width, sides)
  local parent, view = part.parent, part.view
  local inner = width - 2 * sides
  local function place(text, x, y, right)
    text:ClearAllPoints()
    text:SetJustifyH(right and "RIGHT" or "LEFT")
    text:SetPoint(right and "RIGHT" or "LEFT", parent, "TOPLEFT", sides + x, y)
  end
  part.title:SetWidth(inner)
  part.title:ClearAllPoints()
  part.title:SetPoint("TOPLEFT", parent, "TOPLEFT", sides, -TOP)
  local h = TOP + Kit.type.buttonSmall.size + GAP
  if #view.people > 0 then
    local at = { { MINI.sides }, { COL.wears }, { COL.won, true }, { COL.reserve }, { COL.votes } }
    for i, col in ipairs(part.cols) do place(col, at[i][1], -(h + MINI.head / 2), at[i][2]) end
    part.rule:SetWidth(inner)
    part.rule:ClearAllPoints()
    part.rule:SetPoint("TOPLEFT", parent, "TOPLEFT", sides, -(h + MINI.head))
    h = h + MINI.head + 1
  end
  local voteWidth = Kit.Width(part.lines[1] and part.lines[1].vote.label or part.add.label)
  if not voteWidth then return false end
  voteWidth = voteWidth + 2 * Kit.size.buttonSmall.sides
  for i = 1, #view.people do
    local line = part.lines[i]
    line:SetSize(inner, MINI.row)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", sides, -h)
    line.fill:SetSize(inner, MINI.row)
    line.fill:ClearAllPoints()
    line.fill:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
    line.sep:SetWidth(inner)
    line.sep:ClearAllPoints()
    line.sep:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 0, 0)
    local function at(text, x, right)
      text:ClearAllPoints()
      text:SetJustifyH(right and "RIGHT" or "LEFT")
      text:SetPoint(right and "RIGHT" or "LEFT", line, "LEFT", x, 0)
    end
    line.icon:ClearAllPoints()
    line.icon:SetPoint("LEFT", line, "LEFT", MINI.sides, 0)
    at(line.name, MINI.sides + ICON + ICON_GAP)
    at(line.wears, COL.wears)
    Kit.SetCutText(line.wears, line.person.worn, COL.won - 40 - COL.wears)
    at(line.won, COL.won, true)
    for _, pill in ipairs({ line.hr, line.sr }) do
      pill:ClearAllPoints()
      pill:SetPoint("LEFT", line, "LEFT", COL.reserve, 0)
    end
    at(line.none, COL.reserve)
    at(line.count, COL.votes)
    local count = Kit.Width(line.count)
    if not count then return false end
    -- The chips after the count, as many as fit before the Vote column; the rest are "+n", whose
    -- names the line's tooltip gives.
    local start, room = COL.votes + count + COUNT_GAP, inner - MINI.sides - voteWidth - GAP
    local n, ends, x = #line.person.voters, {}, start
    for j = 1, n do
      local tag = line.chips[j]
      local w = Kit.Width(tag.text)
      if not w then return false end
      tag:SetWidth(w + 12)
      tag:ClearAllPoints()
      tag:SetPoint("LEFT", line, "LEFT", x, 0)
      x = x + tag:GetWidth()
      ends[j] = x
      x = x + CHIP_GAP
    end
    local fit = n
    if n > 0 and ends[n] > room then
      Kit.SetText(line.more.text, "+" .. n)
      local more = Kit.Width(line.more.text)
      if not more then return false end
      more = more + 12 + CHIP_GAP
      fit = 0
      while fit < n and ends[fit + 1] + more <= room do fit = fit + 1 end
    end
    for j = 1, n do line.chips[j]:SetShown(j <= fit) end
    line.hidden = n - fit
    line.more:SetShown(line.hidden > 0)
    if line.hidden > 0 then
      Kit.SetText(line.more.text, "+" .. line.hidden)
      local w = Kit.Width(line.more.text)
      if not w then return false end
      line.more:SetWidth(w + 12)
      line.more:ClearAllPoints()
      line.more:SetPoint("LEFT", line, "LEFT", fit > 0 and ends[fit] + CHIP_GAP or start, 0)
    end
    line.vote:SetWidth(voteWidth)
    line.vote:ClearAllPoints()
    line.vote:SetPoint("RIGHT", line, "RIGHT", -MINI.sides, 0)
    line.yours:ClearAllPoints()
    line.yours:SetJustifyH("RIGHT")
    line.yours:SetPoint("RIGHT", line, "RIGHT", -MINI.sides, 0)
    h = h + MINI.row
  end
  -- The hint, with Add someone by hand and Take it back at the right.
  local widths = 0
  for _, button in ipairs({ part.add, part.back, part.close }) do
    if button:IsShown() then
      local w = Kit.Width(button.label)
      if not w then return false end
      button:SetWidth(w + 2 * Kit.size.buttonSmall.sides)
      widths = widths + button:GetWidth() + Kit.space.controls
    end
  end
  part.hint:SetWidth(inner - widths)
  if not Kit.Width(part.hint) then return false end
  local buttons = part.back:IsShown() or part.close:IsShown()
  local band = math.max(math.ceil(part.hint:GetStringHeight()), buttons and Kit.size.buttonSmall.height or 0)
  if part.hint:IsShown() or buttons then
    h = h + GAP + 2
    part.hint:ClearAllPoints()
    part.hint:SetPoint("LEFT", parent, "TOPLEFT", sides, -(h + band / 2))
    part.back:ClearAllPoints()
    part.back:SetPoint("RIGHT", parent, "TOPRIGHT", -sides, -(h + band / 2))
    part.add:ClearAllPoints()
    part.add:SetPoint("RIGHT", part.back, "LEFT", -Kit.space.controls, 0)
    part.close:ClearAllPoints()
    part.close:SetPoint("RIGHT", parent, "TOPRIGHT", -sides, -(h + band / 2))
    h = h + band
  end
  return h + TOP
end
