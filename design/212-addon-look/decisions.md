# Design decisions: the add-on's look, window and Settings (design A)

- Design issue: #212; covered build issues: #226, #227, #228 (and #244 through #228)
- Revision: 1; replaces: `design/9-loot-ui` (revision 1) as the add-on's visual authority
- Maker: anthropic/claude-opus-5-5

## Choice and approval
Version A, for both decisions. The versions differ on two independent decisions, asked one by one:

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| 1 | Navigation and status | a: the site's header, section links with the sand underline, a footer with this run and the loot master; b: a side rail with the sections, this run and the loot master at its foot | | a, against the session's recommendation of b. Robert, 2026-12-11, in the design tab: "I like versio A better all around." |
| 2 | Settings layout | a: one scrolling page of three cards; b: each card its own page under Settings | | a, as recommended. Same message. |

## Alternatives
To fill at freeze.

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

Before the critique, the maker's own checks of the captures fixed: the wordmark size,
B's duplicate mark, footer gaps, Practice moved into This add-on, the kit menu overlapping
its caption, the roll-off pop-up's timer bar removed (design C decides it), a script error,
B's Loaded raids table clipping its last column (raid names now cut at 220, 150 beside the
rail), Cinzel eyebrows reading "11" as "II" (eyebrows now hold no numbers), a "Not a guild
run" sentence repeating its pill, and "/bf practice" breaking across lines.

## Experiment
None.

## Open items
The two decisions above.

## Build handoff
Merged folder/revision is the feature authority; DESIGN.md/live site govern site-wide
look. Reconcile issues and paused branches in prep before marking ready. Without a
conductor, the design session owns that follow-up. Later revisions use new issues/PRs.
