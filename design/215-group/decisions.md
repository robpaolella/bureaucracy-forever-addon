# Design decisions: the Group section (design D)

- Design issue: #215; covered build issues: #200, #201
- Revision: 1; replaces: design A's Group placeholder (`design/212-addon-look`, `group-officer`)
- Maker: claude-bridge/claude-opus-5-5 (Claude Opus 5.5), thinking medium

## Choice and approval
Version A. The versions differed on two independent decisions:

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| 1 | Where stand-by sits | below the roster, as on the site's raid page (a, c); in its own column beside the roster (b) | a: below. Robert, 2026-12-11: "I like A overall." |
| 2 | Where Invite roster, the picker and the counts sit | a toolbar above the lists (a, b); a summary panel on the left with counts by state (c) | a: toolbar (same message) |

Design PR: linked on the design issue once opened. Only Robert's "merge" approves it
for building.

## Assumptions named for the build
- **Part two (#211):** Robert, 2026-12-11: "Just assume that BFA30 is going to work
  fine and we can fix it later if needed." (#215, comment 7627347275). Drawn: once the
  party becomes a raid, the rest of the roster is invited by itself (`auto-party`,
  `auto-raid`). Fallback if the test fails: a button "Invite the rest (N)"; not drawn.
- **Guild-wide presence:** the add-on column relies on a guild-channel hidden message,
  untested on WoW Forever; the conductor was asked to add a check to #211, an
  ADDON-SPEC change and #243's extension (#215, comment 7643433973).
- **Samples, not Forever strings:** the 2-minute invite expiry and "Cannot find player".
  Invites during a boss fight are assumed not blocked.

## Alternatives
Filled at freeze.

## Independent critique
Maker claude-bridge/claude-opus-5-5; reviewer openai/gpt-5.6-terra, thinking medium
(`route.ts role checker`), 2026-12-11. Command:
`node /git/maestro/scripts/read-only-run.ts "$PWD" review /git/maestro/skills/design-feature/reviewer-prompt.md "<design folder, evidence, maker>" -- --model openai/gpt-5.6-terra --thinking medium`.
Evidence: 138 captures (3 versions × 23 states × default × 390/1440), all opened.

First verdict **FIXES**:
1. Caret, tick and state dot are drawn as SVG and CSS, not the images DESIGN.md requires.
   Fixed by the reviewer's stated alternative: brief.md names them as browser stand-ins
   for `Media/Icons/Caret.tga`, `Tick.tga` and `Media/Circle.tga`, as approved design A's
   prototype does (same SVGs, `work/212-addon-look/src/app.js` lines 23–24).
2. Greyed-out buttons stayed in the tab order. Fixed: `btn()` adds `tabindex="-1"` with
   `aria-disabled`; checked in the rebuilt files (every greyed-out button in
   `auto-party` skips Tab, all three versions).

Fixes-only re-check: **PASS** (138/138 captures opened). Trade-offs it named, not
defects: A one whole-section scroll; B two scroll positions; C denser.

## Comments and changes
None yet.

## Experiment
None.

## Open items
Robert's OK to drop B and C (what only they had), then his approval.

## Build handoff
Merged folder/revision is the feature authority; design A's DESIGN.md governs the
add-on's look. Reconcile #200 and #201 (and #201's new raid pre-pick rule) in prep
before marking ready.
