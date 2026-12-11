# Design decisions: the add-on's look, window and Settings (design A)

- Design issue: #212; covered build issues: #226, #227, #228 (and #244 through #228)
- Revision: 1; replaces: `design/9-loot-ui` (revision 1) as the add-on's visual authority
- Maker: anthropic/claude-opus-5-5

## Choice and approval
Robert approved version A on 2026-12-11 in the design tab: asked "Do you approve A as it
is?", he answered "Yes", with the footer note below, which was then applied. Only his
"merge" on the design PR approves it for building.

Version A, for both decisions: Robert liked it "better all around". With one change he
suggested at approval: no footer; the run sits under Loot's and Group's titles (see
Comments and changes). The versions differ on two independent decisions, asked one by one:

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| 1 | Navigation and status | a: the site's header, section links with the sand underline, a footer with this run and the loot master; b: a side rail with the sections, this run and the loot master at its foot | | a, against the session's recommendation of b. Robert, 2026-12-11, in the design tab: "I like versio A better all around." |
| 2 | Settings layout | a: one scrolling page of three cards; b: each card its own page under Settings | | a, as recommended. Same message. |

## Alternatives
| Version | What differs / why rejected or chosen | Only this version had (lost) | Robert's OK to drop | Evidence |
| --- | --- | --- | --- | --- |
| a | Chosen: the site's header, one Settings page | — | — | [approved manifest](screenshots/approved/manifest.json) |
| b | Rejected: Robert liked A "better all around" | The side rail of sections (room for more sections); the run's full start time on every section (A shows it on Loot and Group); each Settings card on its own page | "Do whatever." (2026-12-11, herdr, answering whether these can go) | [all-version manifest](screenshots/all/manifest.json), `screenshots/all/b-*.png` |

All-version captures (84: 2 versions × 21 states × default × 390 and 1440) were taken
after the final change and before `versions/` was removed. Approved captures: 42 (21
states × default × 390 and 1440). Offline proof of `index.html`: chrome-headless-shell
with `--proxy-server=127.0.0.1:9` over `file://`; fonts and images render, no external
URLs. The 390 captures are the 1440 × 900 game screen scaled down (brief.md, Widths).
After the freeze, the PR review found DESIGN.md's pressed button state wasn't shown; a
pressed specimen was added to each button row of `kit-controls` and the approved captures
retaken, so `screenshots/approved/` shows it and `screenshots/all/` (taken before) doesn't.
No other state changed.

## Independent critique
Maker anthropic/claude-opus-5-5; reviewer openai/gpt-5.6-terra, thinking medium (route:
`node /git/maestro/routing/route.ts role checker --maker opus-5-5`), 2026-12-11.
Command: `node /git/maestro/scripts/read-only-run.ts "$PWD" review
/git/maestro/skills/design-feature/reviewer-prompt.md "<design folder, evidence, maker>" --
--model openai/gpt-5.6-terra --thinking medium`. Evidence: 84 captures (2 versions × 21
states × default × 390 and 1440) from `node /git/maestro/scripts/design.ts shots`, all
opened by the maker and the reviewer.

First verdict: **FIXES**.
1. No `PRODUCT.md`. Fixed: brief.md records that the repo has none and names the product
   authority (AGENTS.md, #206 and its decisions, #212).
2. The versions pair two independent decisions. Fixed: brief.md records the pairing, the
   skill's rule that picks from different versions are combined into one version before
   approval, and that a header with Settings sub-pages would be a new design point.
3. No visible theme control; the disabled checkbox was focusable. Fixed: the prototype bar
   shows Theme (default only); disabled toggles and checkboxes have tabindex -1,
   aria-disabled and no action, and clicks on them are ignored. Offline proof re-run.

Re-check of the three fixes only: **PASS**, 2026-12-11.

## Comments and changes
| ID / source | Version / element | Original note | Agreed change and verification | Resolved |
| --- | --- | --- | --- | --- |
| herdr, 2026-12-11 | A / footer | "putting the selected raid on the footer persistent across all tabs suggests that the addon will only ever be used for raids tied to raid events since it shows up everywhere. It might make more sense for it to be tucked into the Loot and Group tabs in case we add another tab for professions or something like that. Just a thought." | Footer removed. Loot and Group show the raid (eyebrow), its start and who chose it, and the loot master at the heading's right; members and council the loot master only; Boss fight moved to the header beside the role. Settings shows the run in Raid sync. DESIGN.md's window section updated. Checked: a-loot-officer, a-boss-fight, a-practice, a-loot-council, a-settings-sync, a-scale-60 at 1440 and 390; B's captures unchanged. A relocation of existing content, no new behaviour, so the critique isn't repeated (design-feature step 6). | 2026-12-11 |

Before the critique, the maker's own checks of the captures fixed: the wordmark size,
B's duplicate mark, footer gaps, Practice moved into This add-on, the kit menu overlapping
its caption, the roll-off pop-up's timer bar removed (design C decides it), a script error,
B's Loaded raids table clipping its last column (raid names now cut at 220, 150 beside the
rail), Cinzel eyebrows reading "11" as "II" (eyebrows now hold no numbers), a "Not a guild
run" sentence repeating its pill, and "/bf practice" breaking across lines.

## Experiment
None.

## Open items
None affecting the approved scope.

## Build handoff
Merged folder/revision is the feature authority; DESIGN.md/live site govern site-wide
look. Reconcile issues and paused branches in prep before marking ready. Without a
conductor, the design session owns that follow-up. Later revisions use new issues/PRs.
