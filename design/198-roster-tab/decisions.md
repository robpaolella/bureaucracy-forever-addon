# Design decisions: the Roster tab and its invites

- Design issue: #198; covered build issues: #199, #200 (and #201 through #200)
- Revision: 1; replaces: none
- Maker: claude-bridge/claude-opus-5-5

## Choice and approval
Pending: Robert hasn't chosen yet.

The versions differ on one decision:

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| 1 | How the roster and stand-by are laid out | a: one scrolling list with Tanks, Healers, DPS and Stand-by headings; b: roster and stand-by side by side, each scrolling, with a role column; c: a compact role grid with a coloured mark and short word per person that fits 40 without scrolling, stand-by in a strip below | Pending |

Everything else is the same in all three: the raid picker and "as of" line, the Invite roster button and its states, Skip people who declined, each row's Invite, the states, the note bars and every empty state. B and C label every row button "Invite" for room; A says "Invite again" after a decline, no answer, not found or another group.

## Interview
2026-12-09, on #198: https://github.com/robpaolella/bureaucracy-forever-addon/issues/198#issuecomment-7567931840. Summary in brief.md, Confirmed decisions.

## Alternatives
Pending the choice.

## Independent critique
Round 1, 2026-12-09. Maker claude-bridge/claude-opus-5-5; checker routed by `node /git/maestro/routing/route.ts role checker --maker claude-bridge/claude-opus-5-5`: OpenAI GPT-5.6 Terra, thinking medium, a different company.
Command: `node /git/maestro/scripts/read-only-run.ts "$PWD" review /git/maestro/skills/design-feature/reviewer-prompt.md "Design: …/design/198-roster-tab. Images and manifest: /tmp/design-review-RKEXRq/versions. Maker: claude-bridge/claude-opus-5-5. …" -- --model openai/gpt-5.6-terra --thinking medium` (exit 0, tree unchanged). Evidence: 144 captures, 3 versions × 24 states × default × 390/1440. Full text: `work/198-roster-tab/critique-1.md`.
Verdict: **FIXES**, two:
1. The raid picker couldn't choose the other raid and wasn't keyboard-usable. Fixed: both raids are buttons; choosing Onyxia's Lair shows its roster with "Not the group's raid: the group's raid is still Molten Core, Thu 10 Dec." (new states `pick-other`, `pick-other-open`); Escape closes the menu. Offline proof in brief.md.
2. Version C's stand-by list was cut off behind the footer in `full`. Fixed: the legend moved into the stand-by heading row and the stand-by strip keeps at least 3 rows visible.

Fixes-only re-check, same model and command form, 156 captures (26 states): **PASS**. Full text: `work/198-roster-tab/critique-1-recheck.md`.

## Comments and changes
| ID / source | Version / element | Original note | Agreed change and verification | Resolved |
| --- | --- | --- | --- | --- |

## Offline proof (versions)
See brief.md, Host snapshot and offline proof.

## Experiment
None.

## Open items
- The layout (Choice and approval, decision 1).

## Build handoff
Merged folder/revision is the feature authority; revision 1's brief governs the add-on's look. Reconcile #199, #200 and #201 in prep before marking them ready; #200's "Inviting again" rule gains the Skip people who declined option. Later revisions use new issues/PRs.
