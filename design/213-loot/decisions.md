# Design decisions: the Loot section for the loot master (design B)

- Design issue: #213; covered build issues: #229, #230, #231, #233 (with #245, #246,
  #247, #248 through their parents)
- Revision: 1; replaces: the loot master's screens in `design/9-loot-ui`
- Maker: anthropic/claude-opus-5-5 (two sessions, `design-213`, handed off at #213
  comment 7643454170)

## Choice and approval
Pending. The versions differ on two independent decisions, asked one by one:

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| i | Where per-item work happens | a, c: in the row, an inset opening under it; b: a list on the left and the chosen item's detail on the right | Pending |
| ii | Where To trade sits | a, b: its own sub-tab; c: the top of one "Tonight" page, then To award, then a folded Done tonight | Pending |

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
Pending Robert's choice.

## Independent critique
Pending.

## Comments and changes
| ID / source | Version / element | Original note | Agreed change and verification | Resolved |
| --- | --- | --- | --- | --- |

## Experiment
None.

## Open items
- Decisions i and ii above.

## Build handoff
Merged folder/revision is the feature authority; design A's DESIGN.md governs the look.
Reconcile issues and paused branches in prep before marking ready. Later revisions use
new issues/PRs.
