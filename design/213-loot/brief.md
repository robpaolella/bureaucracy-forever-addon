# Design: the Loot section for the loot master (design B)

- Design issue: #213
- Revision: 1
- Replaces: the loot master's pop-up and Awards tab in `design/9-loot-ui`, for the screens
  listed under Covers. Design A (`design/212-addon-look`, merged in #271) stays the style
  authority.
- Source plan: #206 (approved flow: comments 7601982869, 7602318443, 7602535018)

## Job and audience
The loot master, an officer, runs loot in a WoW Forever raid. Robert: "in a true loot
council situation, all the items just get immediately pulled into my inventory and then
the loot window from the add-on is part of the add-on window itself. And I just have all
the options there for each piece. […] I have to stay at the boss in order to distribute
loot, and I need to be moving on to help with trash."

So the job is: take everything at the corpse in one go, then award each copy from the
add-on's window wherever the raid is, run roll-offs and the council from the row, and
trade every awarded item to its winner before its trade time runs out. Success: every
drop is awarded and traded, nothing is lost on `/reload`, and the site gets the awards.
Other officers see the same list read-only.

## Covers
| Build issue | Part of this feature | Out of scope |
| --- | --- | --- |
| #229 (and #245) | Take all at the corpse (by itself, by click, failed, loot by hand); the Drops list: each copy's answer, Award, Loot council, Disenchant/bank, the More menu, Award to someone else; roll-offs in the row; eligibility unknown; unresolved copies; boss fight; practice; no reserves; the officers' read-only view; the 40-player case | What members and council members see (design C, #214) |
| #230 (and #246, #247) | To trade: every row kind, time left, Handed over, Undo, give to someone else; the trade pop-up beside the game's trade window (placed, by hand, wrong person); the reminder notice; the minimap count; Awards (tonight's history, with Not confirmed's three choices, Pick winner, Answer, Undo); Reserves | The owed ledger's logic (#223), filling the trade window (#241) |
| #231 (and #248) | The start-of-raid question with the council picker, its not-a-guild-run choice, changing the council mid-raid; the hand-out question; the handover and gone notices; the two new Settings toggles | The update notice (design A's `update-notice`, unchanged) |
| #289 (and #290, #291 through it) | Reloading for newer reserves, always from a click: the reload notice for each reason (the lock with the helper, the lock with a pasted snapshot, nothing newer after a reload, another officer's raid with and without the helper, a click at an unsafe moment, "Type /reload" when a click can't reload); when the chosen raid's reserves were loaded in the raid question, with Reload when the helper is present; Settings' Site connection card with Reload, and without the helper | The lock check, the safe-moment check and the reload itself (#289's logic); prompts for site changes made after the raid starts |
| #233 | The loot master's council row: who wants it, what they wear, won tonight, reserve, votes, the loot master's own vote, Add someone by hand, Take it back, Award | Council members' voting screen (design C) |

## Boundaries and visual authority
- **No PRODUCT.md:** product authority is `AGENTS.md`, the plan #206 and its approved
  flow, `docs/roles.md` (the role matrix) and this issue.
- **Style:** design A's `design/212-addon-look/DESIGN.md` (tokens, toolkit, Limits) and
  its toolkit code (`work/212-addon-look/src/app.js`), reused verbatim in
  `work/213-loot/src/`. Its Limits hold: no ▾ ✓ symbols (Caret and Tick images), no
  shadows, glow or dashes, text 10 or larger, eyebrows hold no numbers, status is always a
  dot and a word.
- **Unchanged from design A:** the window (880 × 580 at 100%), its header (Loot, Group,
  Settings; the role pill; ×), Loot's heading (raid eyebrow, start time, who chose it, the
  loot master), the empty state, the notice, the menu, the table, the pills and buttons.
- **What the game can draw:** part one results (AGENTS.md, Watch out for). **Part two is
  assumed to pass** (Robert, 2026-12-11, #213 comment 7627345363: "Just assume that BFA30
  is going to work fine and we can fix it later if needed."). Screens that rely on it:
  Take all by itself on opening a corpse; the add-on placing owed items in the trade
  window; hidden messages (council, sync) sent after a boss fight; the Roll button
  (`RandomRoll`) for roll-offs. The failure fallbacks the flow names are kept: items to
  place by hand, the loot master looting by hand, rolls typed in when a fight hid them.
- **New kinds of element** Robert is asked to approve (named in decisions.md): Loot's
  sub-tabs (the toolkit's segmented control with counts), the two-line loot row with an
  inset that opens under it, the time-left column, the minimap count badge, the wider
  notice (640) for the start question, the council picker and the hand-out question, the
  radio option rows, the small pop-up beside the game's trade window, the Take all panel
  under the game's loot window, and two Settings toggles in This add-on.
- Wording is real draft copy for officers. The game's own frames (loot window, trade
  window, chat, minimap, action bar) are plain stand-ins, labelled as the game's.
- Ideas only, never code or art, from RCLootCouncil (LGPL-3.0) and OneForAll (GPL-3.0).

## States, themes and content
One theme, `default`. Every state works in all three versions.

| State slug | Role / situation | Content and wording | Actions / feedback |
| --- | --- | --- | --- |
| drops | Loot master, 7 copies from 2 bosses | "Hard reserve: Maelis Thornbury. Award?", "Soft reserve roll-off: Sefa Oakhollow, Tessaly Quill and Doran Fairweather.", "Nobody reserved it. Open roll?"; Copy 1 of 2 | Award / Start roll-off / Start open roll, Loot council, Disenchant/bank, More |
| take-all-corpse | Take all by itself off | The game's loot window; under it the add-on's Take all and "Take all by itself is off in Settings." | Take all moves the drops to the list |
| take-all-done | Take all ran by itself | The window opened by itself; note "Took 3 items from Kaz'rogal…" ; chat line | OK dismisses the note |
| take-all-failed | Bags full | "Took 1 of 3 items from Kaz'rogal. 2 are still on the corpse: your bags are full…"; the corpse keeps 2 | Take all again |
| loot-by-hand | Master loot off | "Master loot is off, so Take all can't run. Loot the items yourself…"; looted items appear | — |
| roll-called / roll-done / roll-tie / roll-hidden | Soft reserve roll-off | Rolls as they arrive; the highest; a tie at 87; rolls hidden by a boss fight typed in | Award to Sefa, Re-roll the tie, Call again, Stop |
| council | Council item | 3 want it, 9 passed, 8 haven't answered (3 without the add-on), votes 3 of 4; the loot master's own vote | Award to Wilhelminaar, Vote, Add someone by hand, Take it back |
| more-menu / award-menu | Menus | Award to someone else; Start an open roll instead; Leave it for now; the group by who was at the kill (not at the kill greyed) | — |
| eligibility-unknown | 18 of 20 recorded at the kill | Inset explains the trade may be refused | — |
| unresolved | Two copies not told apart | "The add-on can't tell the two copies apart. Pick one."; Bag 1, slot 4 / Bag 3, slot 12 | Pick the copy |
| boss-fight | In a fight | Note: awards announced, council requests sent, roll-offs start when it ends; Start roll-off greyed with its reason | — |
| practice | Practice on | Note with Turn off; Practice pill; Loot council greyed | Turn off |
| no-snapshot | No reserves loaded (members' mode) | Member pill, no Group; every item an open roll; awards stay on this computer | — |
| officer-view | Another officer | "Corwin Ashdown is the loot master…"; every button greyed with "Only the loot master can award." | — |
| lm-not-officer | Officer's view, loot master not an officer | Warn note; "Nothing to show" | — |
| crowded | Onyxia's Lair, 40 | Long item names, 3 copies, 7 soft reserves ("… and 5 more"), 24-letter names | — |
| empty | Nothing yet | Design A's "No loot yet tonight" | — |
| to-trade / to-trade-menu | Owed items | Ran out, 6 min (red), 24 min (amber), 1 h 05 min; Unknown; Can't trade; Which copy?; give to someone else menu | Handed over, Undo / Undo award, Pick the copy, More |
| trade-placed / trade-by-hand / trade-wrong | Trade open | The pop-up beside the game's trade window: placed, place by hand (bag and slot), wrong person ("This is owed to Odalys Fenwick, not Hollis Grey…") | — |
| reminder | 30 and 10 min left | Notice "Trades running out", all items due | Later, Open To trade |
| minimap-count | Window closed | Badge: items to award plus to trade; tooltip with both counts | Click opens |
| awards | History | By boss: time, item, winner, how, roll, status; Not confirmed's three choices under its row | Undo, Pick winner, Answer, Try again, Someone else, Not handed out |
| reserves | Reserves | Each player's HR and SRs, won items marked | Player filter |
| start-question / start-not-guild | Entering a raid | "Is this a guild run?", the raids and Not a guild run as radio rows; the council picker (60 names at 40) | Decide later, Start |
| council-change | 40 players | Picker with 5 chosen | Cancel, Save council |
| handout-question | Hand-out from the game's menu | "How was it won?" with the five choices, boss, roll | Later, Record and announce |
| notice-handover / notice-gone | Notices | "You're now the loot master"; "Hyjal Summit has left the list" | OK / Open Loot; Later / Choose a raid |
| settings-loot | Settings | "Take all when I open a corpse", "Open this window after Take all" | Toggles |
| reload-lock | Reserves locked at 19:00 after the helper loaded them at 18:12 | Notice "Reserves have locked": "Reserves for Hyjal Summit locked at 19:00. You loaded them at 18:12. Reload to load the final list." "Your drops and awards are kept through a reload." | Later, Reload |
| reload-lock-paste | The same, pasted and no helper | "…You pasted them at 18:12. On Hyjal Summit's raid page, choose Copy reserves and paste it in Settings, under Site connection." | Later, Open Settings |
| reload-same | A reload brought nothing newer | Notice "The final reserves haven't arrived": the helper still has the 18:12 reserves; check it's running; "Once it is, Reload from Settings, under Site connection." | Later, Open Settings |
| reload-other-raid / reload-other-raid-paste | Another officer chose a raid not loaded here | Notice "Onyxia's Lair isn't loaded here": "Corwin Ashdown set this group to Onyxia's Lair, but its reserves aren't in your add-on." Then Reload from the helper, or the paste ask | Later, Reload / Later, Open Settings |
| reload-unsafe / reload-unsafe-combat / -takeall / -roll / -trade | Reload clicked at an unsafe moment: the loot window open, combat, Take all running, a roll-off reading rolls, the trade window open (the other-raid notice) | The notice with a red note, one per reason, e.g. "Not reloaded: the loot window is open. Close it, then Reload." (all six in decisions.md, The reload states, 3) | Reload again once safe |
| reload-type | A click can't reload in Forever (#287) | The lock notice ends "Type /reload in chat to load the final list."; no Reload button | Later |
| start-question (changed) / start-question-pasted | The raid question | Under the raids: "Hyjal Summit's reserves were loaded at 18:12." with a small Reload; without the helper "Hyjal Summit's reserves were pasted at 18:12.", no Reload. Hidden when Not a guild run is picked | Reload |
| settings-connection / settings-connection-unsafe / settings-connection-paste | Settings, Site connection (design A's card) | "Through the desktop helper. It read 2 raids when you logged in at 18:12." and "Reload for the newest reserves and raids from the site." with Reload; in a boss fight "Not reloaded: a boss fight is on. Reload once it ends."; without the helper, the paste field "Paste reserves" with "A newer Copy reserves replaces that raid's reserves. Another raid is added." | Reload; Load |

No loading state (the add-on reads its data at login or `/reload`). No-permission states
are officer-view and lm-not-officer; every greyed button gives its reason in a tooltip.
Sample data is made up: Hyjal Summit (20) with bosses Rage Winterchill, Anetheron and
Kaz'rogal, and Onyxia's Lair (40). **The boss and item names are sample names, not
checked for WoW Forever.** Names are "First Last", up to 12 + 12 letters
("Wilhelminaar Thistlewoode"), all nine classes.

**Widths.** As design A: no phone or desktop width. The stage is a 1440 × 900-unit game
screen, one unit one CSS pixel at window size 100%; the 390 capture is the same screen
scaled down. Keyboard: tabs, rows, buttons and menus take Tab and Enter; Esc closes the
top layer (menu, then notice, then the window).

## Host snapshot and offline proof
**Exception: no web host,** as design A: a game add-on has no page to snapshot. The
versions reuse design A's toolkit and window code with the probe's six static TTFs
(`spec/probe/BFProbe/Media/`), the site's `public/brand/wordmark.png` and `mark.png`
(`/git/bureaucracy-forever` at `ac394c2`) and `Media/Logo.tga`, all inlined.

- Source: `work/213-loot/` (`src/style.css` and `src/shell.css` copied from design A,
  `src/loot.css` this design's pieces, `src/app.js` states and sample data,
  `src/page.html`). `python3 work/213-loot/build.py` writes `versions/{a,b,c}.html`.
- Offline: each version is one file with no external URL; `design.ts shots` opens them by
  `file://` with the network off.
- Captures: `node /git/maestro/scripts/design.ts shots design/213-loot --out <dir>`
  (222 images: 3 versions × 37 states × 1 theme × 2 widths, before the reload states were
  added; the approved capture has 52 states, 104 images). Each 1440 image is 1440 × 968: the
  1440 × 900 game screen under the 68-pixel prototype controls bar. The helper's
  manifest records the 1440 × 900 viewport it asked for, not that bar.
- Approved: `index.html` is version A as `build.py` wrote it (`versions/a.html`), copied
  at the choice; `versions/` is gone. Rebuilding writes `versions/` again.
- Keyboard and offline proof: `node work/213-loot/keyboard-proof.mjs "$PWD/design/213-loot" [index.html]`
  opens each version in headless Chrome with the network off and uses real key presses:
  URL state, markers and switcher agree; Tab reaches the switcher and the window, with a
  focus ring; Enter on More opens its menu and focuses its first choice, Tab moves
  through the choices, Esc closes it; awarding from the menu or Award, and Handed over
  in To trade, take the row off its list; Reload in each unsafe state keeps the notice
  with its reason, and at a safe moment closes it; no request leaves the computer.
- Host parts used: none (no host file).

## Confirmed decisions
Robert's answers in the design tab, 2026-12-11 (handoff: #213 comment 7643454170).
The reload states come from the conductor's request (#213 comment 7644636160, from plan
#276, which Robert approved): reloading is always a click, never automatic, and Later
silences that raid and reason for the session.
1. Game sizes only, no phone width.
2. Loot has four parts: Drops, To trade, Awards (tonight's history, all of the old
   Awards tab), Reserves.
3. Take all runs by itself on opening a boss corpse; a Take all button under the game's
   loot window covers it being off or failing. Robert: "Yeah, just want to make sure that
   "Take all" feature is toggleable." So: Settings, This add-on, "Take all when I open a
   corpse".
4. No loot-master pop-up at the corpse; the small pop-up is used only beside the game's
   trade window. (Robert asked: "So that means the loot trade process is going to be
   fairly automated?" Answered when the versions are shown.)
5. One Award click, no confirm: at the corpse with the loot window open it hands over,
   otherwise the item goes to To trade; announced in raid chat; Undo until traded.
6. One roll-off at a time; rolls in the row, the highest picked, a tie gets Re-roll,
   rolls hidden by a fight typed in.
7. Council: the loot master is always on it and votes; the row shows who wants it, votes
   and count; the loot master awards (a tie is their call).
8. An officer who isn't the loot master sees the list read-only, greyed buttons saying
   why.
9. Reminders: one notice at 30 and 10 minutes left, listing all items due, never in a
   boss fight; the minimap count always on. Robert: "Yes, that's fine." (#223's
   reminder points.)
10. Expired trade time: stays on To trade marked "Ran out", with Handed over and Undo
    award. Robert: "Yes, also fine."
11. After Take all the window opens by itself, with a Settings toggle "Open this window
    after Take all". Robert: "I think it would make more sense to pop open the addon
    window for handling loot once the items are taken. Again, this should be a
    toggleable setting." The minimap count also counts items waiting for an award.

## Real-site experiment
None.

## Open decisions
The two questions the versions differ on, asked when they are shown:
- (i) Where per-item work happens: in the row (a, c) or a detail pane (b).
- (ii) Whether To trade is its own tab (a, b) or the top of one page (c).
