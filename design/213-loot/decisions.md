# Design decisions: the Loot section for the loot master (design B)

- Design issue: #213; covered build issues: #229, #230, #231, #233 (with #245, #246,
  #247, #248 through their parents)
- Revision: 1; replaces: the loot master's screens in `design/9-loot-ui`
- Maker: anthropic/claude-opus-5-5 (two sessions, `design-213`, handed off at #213
  comment 7643454170)

## Choice and approval
**Version A, approved.** Robert's picks on the two decisions both lead to A, which is now
`index.html`. His confirmation, 2026-12-11, after being told what only B and C had:
"Yes, go." Only his "merge" on the design PR approves it for building, and with it the
new kinds of element listed below.

The versions differed on two independent decisions, asked one by one:

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| i | Where per-item work happens | a, c: in the row, an inset opening under it; b: a list on the left and the chosen item's detail on the right | **a/c, in the row.** Robert, 2026-12-11: "I think A/C is best for this." |
| ii | Where To trade sits | a, b: its own sub-tab; c: the top of one "Tonight" page, then To award, then a folded Done tonight | **a/b, its own sub-tab.** Robert, 2026-12-11: "I agree, A/B is fine for this." |

## Part two assumption
Robert, 2026-12-11 (#213 comment 7627345363): "Just assume that BFA30 is going to work
fine and we can fix it later if needed." These screens rely on part two passing as the
probe's steps on #197 describe it:
- **Take all by itself** on opening a corpse (`take-all-done`, `settings-loot`).
- **Items placed in the trade window** by the add-on (`trade-placed`, the To trade hint,
  the reminder's text). Fallback kept: `trade-by-hand`.
- **Hidden messages after a boss fight**: council requests and sync sent when it ends
  (`boss-fight`).
- **The Roll button** (`RandomRoll`) and roll lines read in chat (`roll-called` to
  `roll-tie`). Fallback kept: `roll-hidden`, rolls typed in.

## New kinds of element
Each is built from design A's toolkit; Robert's "merge" of the design PR approves them.
1. Loot's sub-tabs: the toolkit's segmented control, each part with its count (a count
   due for trading in amber).
2. The two-line loot row (the item and its pills; the answer sentence), its actions on
   the right, and the inset that opens under it for a roll-off, the council, an unknown
   group or an unresolved copy. A row needing attention has a 3-unit amber or red bar on
   its left edge.
3. The time-left column on To trade: a word and a colour (red under 10 min, amber under
   30), "Ran out", "Unknown", "Can't trade".
4. The minimap count badge: a small sand pill on the logo button's corner.
5. The wider notice (640) for the start question, the council picker and the hand-out
   question; the radio option rows; the 3-column picker with "You" and "No add-on".
6. The small pop-up (design A's 300-wide toolkit piece) beside the game's trade window.
7. The Take all panel under the game's loot window.
8. Two Settings toggles in This add-on: "Take all when I open a corpse", "Open this
   window after Take all".

## Alternatives
Rejected versions, kept in `screenshots/all/` (`b-*` and `c-*`, every state at both
widths). Robert confirmed dropping both ("Yes, go.", 2026-12-11) after being told what
only each had:
- **B, list and detail** (`screenshots/all/b-*`): a list of copies on the left and the
  chosen copy's detail on the right; a short "Check" flag in that list. Lost: the
  list-and-detail layout. Why not: the 880-wide window leaves the detail pane too narrow
  for the council table and the award menu.
- **C, one page by urgency** (`screenshots/all/c-*`): one "Tonight" page with To trade
  first, then To award (with Take all's notes at its top), then a folded "Done tonight:
  8 awards, 3 handed over" line. Lost: the single page and that folded summary. Why not:
  trading is a separate job between pulls, and C pushes new drops below the fold.

## Independent critique
- **Reviewer:** GPT-5.6 Terra (openai/gpt-5.6-terra, thinking medium), routed by
  `route.ts role checker --maker opus-5-5`; maker anthropic/claude-opus-5-5. Command:
  `read-only-run.ts <repo> review /git/maestro/skills/design-feature/reviewer-prompt.md
  "<design folder, evidence /tmp/design-review-7Qf0kz/versions, maker>" -- --model
  openai/gpt-5.6-terra --thinking medium`, run 2026-12-11 on commit a890d79.
- **First verdict: FIXES**, two items. All 222 images read and judged as passing on sight;
  brief, authority, usability and safety passed.
  1. The manifest records the 1440 captures as 1440 × 900, but they are 1440 × 968 (the
     prototype controls bar sits above the game screen). Fixed by recording that in
     brief.md; the manifest is the shared helper's and is left as it is.
  2. Keyboard and local actions: menu items weren't reachable by Tab, several buttons
     (Award, Disenchant/bank, Handed over, Undo) did nothing, and no focus ring showed.
     Fixed in `work/213-loot/src`: menu items take Tab and act, those buttons take the
     row off its list, a keyboard-opened menu takes the focus, a teal `:focus-visible`
     ring. Also fixed on the way: `awardMenu`'s position argument was hidden by a local
     list, and B's award menu now scrolls inside the window. Proof:
     `work/213-loot/keyboard-proof.mjs` (34 checks, network off, real key presses).
- **Re-check: PASS** on both fixes (commit bbf5c57, refreshed images and manifest).
- **Its observations, not must-fixes:** A is fastest for "award and move on"; B is a
  calmer review mode whose council view needs the detail pane to scroll; C makes
  expiring trades stand out but puts new drops below the owed list. Decisions i and ii
  are left to Robert.

## Comments and changes
| ID / source | Version / element | Original note | Agreed change and verification | Resolved |
| --- | --- | --- | --- | --- |
| herdr, 2026-12-11 | all / Drops, To trade | "I don't think it matters what boss each item dropped from insomuch as it's separate out. The item is what the item is." | Drops is one list, oldest drop first, with no boss headings (A and C rows, B's left list); the boss and kill time leave B's detail line and To trade's rows. Kept: the boss on each award in Awards (the night's record, as sent to the site) and in the group-not-known note, which is about one kill. Checked in a, b, c drops, eligibility-unknown, to-trade, crowded at 1440; keyboard proof 34 ok. | Yes |

## Experiment
None.

## Open items
None affecting the approved scope. Carried from the brief: the boss and item names are
sample names, not checked for WoW Forever, and the screens built on part two of the
probe (Take all by itself, items placed in the trade window, hidden messages after a
fight, the Roll button) rest on Robert's word that it will pass.

## Build handoff
Merged folder/revision is the feature authority; design A's DESIGN.md governs the look.
Reconcile issues and paused branches in prep before marking ready. Later revisions use
new issues/PRs.
