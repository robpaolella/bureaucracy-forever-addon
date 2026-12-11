# bureaucracy-forever-addon

In-game officer add-on for the Bureaucracy guild's loot system: when an item drops, officers see who hard- and soft-reserved it, and awards flow back to the guild site. It runs in the WoW Forever game client, used by guild officers.

## Stack
A World of Warcraft add-on in Lua 5.1, for the WoW Forever client: build 1.60.1.70374, `## Interface: 16001`, project id 18 (checked in the beta, robpaolella/bureaucracy-forever-addon#3 and #41). Lint with luacheck, test with busted, both on Lua 5.1.

## Checks
Run both from the repo root before any PR; CI runs them on every PR.
- `luacheck .`
- `busted`

To install the tools (Debian or Ubuntu; CI does the same):
```
sudo apt-get install -y lua5.1 liblua5.1-0-dev luarocks
sudo luarocks --lua-version=5.1 install luacheck 1.2.0-1
sudo luarocks --lua-version=5.1 install busted 2.3.0-1
```

## Run locally
- Outside the game: the tests run the add-on in a stand-in for the game (`spec/support/wow.lua`).
- In the game: make a folder `Interface\AddOns\BureaucracyForever` in the WoW Forever folder, and copy into it `BureaucracyForever.toc`, `Core.lua`, `Inbox.lua` and the `Modules` and `Media` folders. The folder name must match the `.toc` name. Log in and type `/bf version`: chat shows the add-on's version (`/bf` opens the officers' window).
- After changing a file, `/reload` picks it up. A file new to the `.toc`, or a new image in `Media`, needs a full restart of the game.

## Layout
- `BureaucracyForever.toc`: the game's list of the add-on's files, in load order, its version and its saved data (`BureaucracyForeverDB`).
- `Core.lua`: the shared namespace (`ns`), the log (`ns.Log(text)`, the last 50 entries this session), the names (`ns.PlayerName()`, `ns.UnitName(unit)`, `ns.IsPlayer(name)`: WoW Forever's `UnitName("player")` is the first name alone, so every use of a unit's name goes through these; `ns.FullSelf` makes a first-name-only sender full) and the event hub (`ns.On(event, handler)`) and the `/bf` command (`/bf` toggles the window, `/bf version`, `/bf minimap`, `/bf log` prints the log, `/bf practice` toggles practice mode). Every file gets `local ADDON_NAME, ns = ...`.
- `Media/`: the add-on's own images (`Logo.tga`, the guild logo on the minimap button: 64x64, 32-bit TGA with alpha, round), shipped in the zip by `release/build.sh`; not listed in the `.toc`.
- `Modules/`: one file per part, each adding its table to `ns`: `Rules` (who should get each drop), `Records` (award records), `Tracking` (hand-outs until the game confirms them), `Snapshot` (the site's reserves text read and checked as data, never run), `Raids` (the loaded raids' snapshots, kept between sessions), `Selection` (the group's raid selection: which raid awards go to, or not a guild run; and the raid to suggest for the instance the player is in), `Drops` (one saved record per physical drop, from the corpse to its delivery, kept through `/reload` and logout: `Drops.Record`, `Take`, `Award`, `Unaward`, `Deliver` and `Pick` move it, each move made once; it is checked against the bags at login, `/reload` and after bag changes, by each copy's own id, and is unresolved where the copies can't be told apart; it also keeps the group at each guild-run boss kill, once per kill (`kills[raidId][bossRowId]`, from `Attribution.Boss(encounterId, name)`, the selected raid's id and the matched boss row or nil), read as `Drops.Group(id)` and `Drops.AtKill(id, name)` (true, false or nil for unknown), and each held copy's trade time from its tooltip line (`Drops.ReadTradeTime`, `Drops.TimeLeft(id)`: tradeable with seconds left, expired, untradeable or missing); built on the assumptions named in its header, untested in the game), `Sync` (reserves in, awards out), `Roles` (officer mode with a snapshot loaded, members' mode with none; `Roles.IsOfficer(name, raidId)` by the raid's `officers` list, and `Roles.LootMaster()`; the role matrix is [docs/roles.md](docs/roles.md)), `Hub` (officers' hidden sync messages in and out, in officer mode only, each acted on only from a sender on its raid's officer list (docs/roles.md): checks each one, rebuilds multi-part messages and records their awards; `Hub.SendOp(op, raidId)` sends an operation made on this add-on, as `Records` returns it, through a paced queue held during boss fights, and the same queue sends resend requests and answers them; for catch-up it sends `H` (what it holds for each loaded raid) at login or `/reload`, on joining a group, on loading a snapshot and in answer to `P;1`, answers a differing `H` with a whispered `C` of every operation id held, and answers a whole `C` (`Hub.onCatchUp`) by whispering the operations its sender lacks, under their authors (`Records.Author`), then `D;reqid;count`: only whole operations that fit the queue, and when some don't, an `H` after the `D` so the sender asks again; an operation whose author isn't its sender came forwarded this way and is recorded with the sender as `via`), `Digest` (the `H` digest: a CRC-32 in plain arithmetic, summed over the operation ids held), `Inbox` (reads the helper's inbox at login or `/reload`: its raids, their catch-ups, whether the helper is present), `Rolls` (roll-offs: `Rolls.Start(slot, item)` posts the call for a pop-up row, reads `/roll` lines and returns the roll-off as data through `Rolls.Result`; `Rolls.Reroll` re-rolls a tie; `Rolls.End` stops one reading, since only one roll-off reads at a time; `Rolls.IsPractice` returns the practice mode switch), `Practice` (practice mode's made-up reserves: `ns.PracticeReserves.Generate(members, drop)` returns one drop's holders, roster, candidates and copies from the group's names), `UI` (the pop-up and the officers' window), `AwardsTab` (the Awards tab: the selected raid's awards grouped by boss, and the footer's loot master line; on a not confirmed row the loot master gets the pop-up's three choices (`Popup.Choices`, `Popup.Choose`, the pop-up's give-else list from `PopupFrame.DrawList`), other officers see them greyed), `TakeAll` (Take all: `TakeAll.Run(onDone)` gives every slot at or above the loot threshold to the loot master, one at a time, recording each as a drop and taking it as it is given (`Drops.Untake` puts it back if the give fails); failures (`UI_ERROR_MESSAGE`) are reported per item and leave it on the corpse; `TakeAll.Refusal()` says why it can't run (not a guild run, boss fight, master loot off, not the loot master, nothing to take, already running); with `db.takeAllAuto` on it also runs on opening a corpse, and items the loot master loots themself become taken drops; assumes the probe's loot tests pass, named in its header), `Notice` (the shared notice window: `Notice.Raise(key, view)` draws a notice, held until a boss fight ends; raises the update notice when a loaded snapshot names a newer add-on), `StartQuestion` (the raid question: on entering a raid instance in a raid group, or a dungeon (any instance type but `none`, with an instance number) in any group with a loaded raid for it, the chooser is asked after 5 seconds which raid this run is, or that it is not a guild run; asked again only in a different instance; `StartQuestion.AskGone()` opens it from the notice that the selected raid left the list), `OutsideHandout` (the question after a hand-out from the game's own loot menu: how it was won, pre-filled from the reserves, with the boss from the open loot window (`Popup.WindowBoss`) or asked with the pop-up's boss list (`Popup.BossMenu`); answering records a confirmed award, sends it and posts its line; `OutsideHandout.Ask(handout)` asks about one, one at a time and held through a boss fight, and `OutsideHandout.Unanswered()` lists this session's hand-outs put off with Later).
- `Inbox.lua`: written by the desktop helper, read at login or `/reload`. It ships as a one-line placeholder comment (the game reports a zero-byte file as an error at login) and stays in the `.toc`, because the game only finds a new file after a full restart.
- `spec/`: busted tests. `spec/support/wow.lua` is the game stand-in: it loads the add-on in `.toc` order and fakes the game calls the add-on uses (events, slash commands, loot window, master loot, chat, timers, the clock, the chat log, raid rights (`wow.state.leader`, `wow.state.assistant`), hidden values (`wow.secret`), the instance the player is in, boss fights (`wow.bossFight`), what sending a hidden message returns (`wow.state.sendResult`), and the helper's inbox: `wow.start({ inbox = ... })`, and the bags with each copy's id: `wow.state.bags`, `wow.setBag`). It blocks chat lines sent from a timer or event, to be safe: stricter than the game was seen to be (see Watch out for). Extend it as code needs more of the game.
- Game calls the add-on uses are listed in `.luacheckrc`; add each new one there.
- `release/`: the release tooling, not part of the add-on and not in the `.toc`. `Release.lua` works out the version and notes, `Draft.lua` creates or refreshes the draft, `build.sh` builds the zip, `main.lua` runs them for the workflow.

## Deploy
Releases are zips on GitHub Releases; see Releases. The game files never change on a merge alone: officers install a published release.

## Releases
- **What is released:** the add-on, as `BureaucracyForever-<version>.zip`. It holds one `BureaucracyForever` folder with the `.toc` and the files it lists, including the placeholder `Inbox.lua`, so a new install works. `release/build.sh` builds it.
- **Version rule:** Semantic Versioning, worked out from the pull requests merged since the last published release: `fix` gives a patch, `feat` a minor, `!` or a `BREAKING CHANGE:` footer a major; other types alone give no release. The first release is 1.0.0.
- **Where the version lives:** stamped into the zip's `.toc` (`## Version:`) at build time, and shown by `/bf version`. It is never edited by hand or committed: the `.toc` in git says `0.0.0-dev`.
- **Source:** each merged pull request's title and body, looked up through the GitHub API, not commit messages. A commit with no pull request counts by its subject.
- **Release note:** every PR body has a `Release note:` line: one plain-English sentence for officers. A `feat`, `fix` or breaking PR always has a real one; `Release note: none` is only for other types. A missing note falls back to the PR title, marked for Robert to reword.
- **The draft:** after each merge to main, the Release workflow (`.github/workflows/release.yml`) creates or refreshes the one draft release on the repo's Releases page, targeting the merged commit's SHA. A merge that changes nothing in the release leaves the draft, and any edits to it, as it is.
- **Publishing:** an agent publishes the draft once it is built and its zip and notes are checked (/git/maestro/docs/git-workflow.md, Releases, Drafts and publishing); a merge to main only refreshes the draft. Publishing creates the tag `v<version>`, which is never moved or reused: a bad release is fixed by a newer one. If Publish lands in the instant a refresh deletes the old draft, the published release is deleted; the run then fails and its error says how to restore it from the tag, which is kept.
- **Dry run:** the workflow also runs on every PR and by hand (Actions, Release, Run workflow): it builds the zip as a downloadable artifact and creates no release or draft.
- **Convention:** /git/maestro/docs/git-workflow.md, Releases. This section holds this repo's whole rule set, so it applies even where that file isn't at hand.

## Needs Robert's own merge
"Robert's own merge" means Robert says "merge" for it in chat and an agent then merges it;
he never presses Merge (docs/git-workflow.md, Merging). Agents merge reviewed PRs into a
`package/*` branch or a Building branch below without his word, except these, which wait
for it. Every PR into a Live branch waits for his word too.
- Any change to `AGENTS.md` or `CLAUDE.md`. A `risk:high` PR is merged by an agent only
  after the `risky-review` role has passed it; in a package, the walkthrough marks steps
  Robert follows himself before he says "merge" for the package.
- Changes that reach beyond their branch: real data, live hosting or DNS settings, logins
  and secrets, outside accounts. On a Building branch, deploying this repo's own code from
  it is accepted.

In Robert's own repos (a blank Client column in /git/maestro/docs/projects.md; #820) agents
merge everything above once it is reviewed, Live branches and releases included, and changes
to `AGENTS.md`, `CLAUDE.md` or the `paths` list once `risky-review` has passed them. Only a
change that could lose real data for good, secrets and logins, and hosting, DNS or
outside-account settings wait for him there, as questions; the other lines are checked by
`risky-review` (docs/git-workflow.md, Robert's own repos). This add-on is one of them.

Each branch's stage, read from this file on `main`. Building: its work reaches no one yet,
so agents merge into it. Live: people rely on it, so every merge into it waits for Robert's
word. A branch not
listed counts as Live. The standing `release` branch counts as Building unless the repo's `stages` list names it; then the list wins, Live or Building. One line per branch, `<branch>: Building` or `<branch>: Live`, with
an exact name (no patterns, no `package/` branches); lines starting with `#` are skipped.
```stages
main: Building
```

A PR that changes a file matching a line below, read from this file on `main`, waits for
Robert's word (in Robert's own repos, for a `risky-review` pass instead). Paths start at the repo root; `**` crosses
folders, `*` and `?` stay within one folder; end a folder with `/**`.
```paths
.github/workflows/**
release/**
```

## Watch out for
- Every game fact or advice must be true for WoW Forever, not assumed from Classic or retail: character names, items, bosses, instances, levels, the add-on API and client limits. Check against the Forever client, its beta results, or a Forever source (wago.tools data for a Forever build, Wowhead's Forever pages, foreverchanges.pro); say when a fact has not been checked for Forever. For example, character names are a first and last name separated by a space (the site's rule: 2–12 letters each), not a single word.
- WoW add-ons can't make web requests. Reserves get in and awards get out only through files written on logout or `/reload` (SavedVariables), copy-paste export strings, or the desktop helper.
- In a boss fight the game hides chat from add-ons and blocks their chat lines. What the beta showed (dungeon test, The Hall of Thanes, https://github.com/robpaolella/bureaucracy-forever-addon/issues/3#issuecomment-6151079785): during the boss encounter the Encounter and Chat limits were on, and the one system message in the fight (a `/roll`) arrived hidden (`<secret>`); both limits switched off the moment the boss died. Chat lines sent from a click worked in party chat inside the instance, but none was sent during a boss fight, so blocked chat lines in a boss fight were not tested.
- Timer-sent chat lines (from `C_Timer.After`, 3 seconds after the command, no click behind them) were tested in the open world (Eastern Kingdoms), out of combat, with no chat lockdown: a party line, a raid line and a raid warning as raid leader, and a raid line as a non-leader all arrived, with no `ADDON_ACTION_BLOCKED`. An earlier test (BF Probe v3, 2026-10-13, open world, alone, an earlier client build) had a `/say` line sent from a timer blocked (`ADDON_ACTION_BLOCKED`, no line arrived; https://github.com/robpaolella/bureaucracy-forever-addon/issues/3#issuecomment-6152787273). The two tests differ in channel and client build, so the `/say` block was not shown to apply to party and raid lines. A raid warning as a non-leader without assist was not tried. Timer-sent lines in boss fights, instances and chat lockdown were not tested. Results: robpaolella/bureaucracy-forever-addon#41 (https://github.com/robpaolella/bureaucracy-forever-addon/issues/41#issuecomment-6161604207).
- The stand-in still blocks any chat line sent from a timer or event, as a cautious choice.
- Drawing in WoW Forever, confirmed on client 1.60.1.71346 (BF Probe v7 part one, open world, out of combat; run https://github.com/robpaolella/bureaucracy-forever-addon/issues/208#issuecomment-7626881314, results and evidence https://github.com/robpaolella/bureaucracy-forever-addon/issues/206#issuecomment-7627038659):
  - Works: the site's fonts as `.ttf` (Archivo regular, medium, semibold; Newsreader regular, semibold; Cinzel semibold) at 11 to 24 px; TGA images; a rounded square cut in 9 tinted pieces (at 96x48 and 160x64); 1-unit lines at window scales 0.6 to 1.4; `SetGradient`; a round mask on an icon; `SetClipsChildren`; class and role atlases, item icons, quality and class colours; a page in Options, AddOns; window scale and place kept across `/reload`; `RandomRoll` from a click (the roll line arrives readable); worn item links by slot.
  - Symbols: every font draws `× · … – — « » •`, Archivo also `↑ ↓`; none draws `▾ ▸ ● ○ → ← ✓ ✕ ★ ⋯ ⏱` (use small images or words). The variable Archivo draws as semibold; ship the static files.
  - The first use of a font file in a game session: `SetFont` returns false and a width measured at once is the fallback font's, though the text then draws in the right font. Measure text only after the fonts have loaded (inferred from the log, not tested on its own).
  - A 9-piece box with 0-sized middle pieces (24x24 with 12-unit corners) drew as a large overlapping shape; inferred, not tested: a texture sized 0 draws at its image's own size, so hide empty pieces rather than size them 0.
  - Item quality is nil until the game has the item's data (`C_Item.GetItemQualityByID`); icon and equip location come at once. A slot takes more than one equip location (chest `INVTYPE_ROBE`, main hand `INVTYPE_2HWEAPON`, ranged `INVTYPE_RANGEDRIGHT`).
  - Unverified: the game's ScrollBox list drew no rows (maybe the probe's fault; use the add-on's own scroll frame), a hover glow with `SetBlendMode("ADD")`, and opening the Options page from code.

## Reference material
- Loot add-on plan and beta results: robpaolella/bureaucracy-forever-addon#3. The site's loot plan: robpaolella/bureaucracy-forever#89.
- Data formats shared with the site and the helper live in the site repo's `ADDON-SPEC.md` (`/git/bureaucracy-forever`, robpaolella/bureaucracy-forever#271). Any format change is agreed there first.
- Desktop helper: robpaolella/bureaucracy-forever-helper.
