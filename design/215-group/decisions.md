# Design decisions: the Group section (design D)

- Design issue: #215; covered build issues: #200, #201
- Revision: 1; replaces: design A's Group placeholder (`design/212-addon-look`, `group-officer`)
- Maker: claude-bridge/claude-opus-5-5 (Claude Opus 5.5), thinking medium

## Choice and approval
Version A, stacked like the site's raid page: it keeps the site's order, which Robert
chose for the rows, and gives the lists the window's full width. The versions differed
on two independent decisions, asked as separate questions:

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| 1 | Where stand-by sits | below the roster, as on the site's raid page (a, c); in its own column beside the roster (b) | a: below. Robert, 2026-12-11: "I like A overall." |
| 2 | Where Invite roster, the picker and the counts sit | a toolbar above the lists (a, b); a summary panel on the left with counts by state (c) | a: toolbar (same message) |

Approval: asked "OK to drop B and C?" and "Do you approve A as the Group design?",
Robert, 2026-12-11: "Yes and yes." Design PR: linked on the design issue once opened.
Only Robert's "merge" approves it for building.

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
| Version | What differs / why rejected or chosen | Only this version had (lost) | Robert's OK to drop | Evidence |
| --- | --- | --- | --- | --- |
| a | Chosen: role cards stacked like the raid page, toolbar above, the whole section scrolls | — | — | [approved manifest](screenshots/approved/manifest.json) |
| b | Rejected: roster pane with role bands, stand-by in a 268-wide column beside it | Stand-by beside the roster; each list scrolling on its own | "Yes and yes." (2026-12-11) | [all-version manifest](screenshots/all/manifest.json), `screenshots/all/b-*.png` |
| c | Rejected: summary panel on the left, one list on the right | The counts by state (In group, Invited, Declined, No answer…) in a side panel | "Yes and yes." (2026-12-11) | [all-version manifest](screenshots/all/manifest.json), `screenshots/all/c-*.png` |

All-version captures (138: 3 versions × 23 states × default × 390/1440) were taken and
checked against the manifest before `versions/` was removed; they are the reviewed build.
Approved captures: 46 (23 states × default × 390/1440), each identical, pixel for pixel,
to version A's in `screenshots/all/`. Offline proof: `index.html` opened by `file://`
with the network blocked (Chrome, `--proxy-server=127.0.0.1:9`); fonts and images draw,
and the file holds no external URLs. The 390 captures are the game screen scaled down.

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
No Open Design comments (checked 2026-12-11). Changes in herdr: Robert's answers on
#215 (comment 7643433621), recorded in brief.md, Confirmed decisions.

## Experiment
None.

## Open items
None affecting the approved scope. Outside it, for the conductor: the guild-channel
presence check is in part two's probe (#280) and waits for its run (#211); the
ADDON-SPEC change and #243's extension are still to do (#215, comment 7643433973).

## Build handoff
Merged folder/revision is the feature authority; design A's DESIGN.md governs the
add-on's look. Reconcile #200 and #201 (and #201's new raid pre-pick rule) in prep
before marking ready.
