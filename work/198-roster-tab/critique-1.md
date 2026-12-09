## **FIXES**

1. **Make the raid picker actually choose either raid, and keyboard-accessible.**  
   - **Evidence / rule:** `work/198-roster-tab/roster.js`, `rtPicker()`; checklist 5 (prototype contract) and brief “pick-open.” The selected Molten Core menu item has `data-goto="invite-start"`, but Onyxia’s item has no action at all. Both are non-focusable `<div role="option">` elements, with no keyboard handler. The recorded offline proof only establishes that the picker opens, not that another raid can be chosen.  
   - **Observed problem:** An officer cannot test the defining promise that the picker changes *only this tab* to Onyxia’s roster.  
   - **Smallest correction:** Make both options real keyboard-operable controls (or focus-managed options), implement selection of Onyxia and its state/URL marker, and record offline proof for selecting it and for Escape/second-click close. Preserve the stated guarantee that `Selection` is unchanged.

2. **Keep Version C’s stand-by scroller above the footer in the full-raid state.**  
   - **Evidence / rule:** `/tmp/design-review-RKEXRq/versions/c-full-default-1440.png`; checklist 3–4 (content extremes, clipping/overflow); brief `full` and `crowded`. The Stand-by heading is followed by a first row that is visibly cut off behind the officers-window footer. The maximum-content alternative promises “stand-by scrolls”; the screenshot instead leaves almost no usable visible scroll region once the raid-full note is present.  
   - **Observed problem:** The 12-person stand-by list cannot be read or reliably acted on in this required state.  
   - **Smallest correction:** Reserve a minimum whole-row viewport for the stand-by scroll area after note bars, with its scrollbar visible/reachable; re-capture `c-full` and `c-crowded` at both widths.

### Checklist summary

| Check | Result |
|---|---|
| 1. Brief | Purpose, audience, task, exact state wording, Covers and boundaries are complete. |
| 2. Authority | **Pass.** All versions preserve the approved WoW window, tab, list, badge, button, note-bar and dropdown language. The alternatives are substantive layouts, not recolours. |
| 3. Coverage | **Fix 2.** Manifest has all 144 required version × state × width entries and all were readable; Version C fails its full-content presentation. |
| 4. Usability | **Fix 2.** A and B remain legible with intentional scrolling. C’s compact grid is a valid density trade-off, but the full state clips stand-by content. |
| 5. Prototype contract | **Fix 1.** The sources are editable/self-contained and recorded proof supports offline assets, Skip, opening the picker, and Invite roster’s first transition. Alternative raid selection and picker keyboard use are not implemented/proved. |
| 6. Safety / decisions | **Pass.** Sample identities only; no secrets or production calls found. The sole open decision remains the three layouts; I have not selected one. |

### Manifest inspection

`manifest.json` declares 3 versions × 24 states × 1 theme × 2 widths = **144 images**. All 144 files exist and were opened; `✓` means readable and consistent with the stated state, `F2` means the clipping issue above.

| Version | State | Theme | 390 image | 1440 image |
|---|---|---|---|---|
| A | invite-start | default | ✓ `a-invite-start-default-390.png` | ✓ `a-invite-start-default-1440.png` |
| A | auto-party | default | ✓ `a-auto-party-default-390.png` | ✓ `a-auto-party-default-1440.png` |
| A | auto-raid | default | ✓ `a-auto-raid-default-390.png` | ✓ `a-auto-raid-default-1440.png` |
| A | click-party | default | ✓ `a-click-party-default-390.png` | ✓ `a-click-party-default-1440.png` |
| A | click-raid | default | ✓ `a-click-raid-default-390.png` | ✓ `a-click-raid-default-1440.png` |
| A | typical | default | ✓ `a-typical-default-390.png` | ✓ `a-typical-default-1440.png` |
| A | skip-off | default | ✓ `a-skip-off-default-390.png` | ✓ `a-skip-off-default-1440.png` |
| A | unmatched | default | ✓ `a-unmatched-default-390.png` | ✓ `a-unmatched-default-1440.png` |
| A | stopped | default | ✓ `a-stopped-default-390.png` | ✓ `a-stopped-default-1440.png` |
| A | refused | default | ✓ `a-refused-default-390.png` | ✓ `a-refused-default-1440.png` |
| A | done | default | ✓ `a-done-default-390.png` | ✓ `a-done-default-1440.png` |
| A | full | default | ✓ `a-full-default-390.png` | ✓ `a-full-default-1440.png` |
| A | crowded | default | ✓ `a-crowded-default-390.png` | ✓ `a-crowded-default-1440.png` |
| A | norights | default | ✓ `a-norights-default-390.png` | ✓ `a-norights-default-1440.png` |
| A | norights-party | default | ✓ `a-norights-party-default-390.png` | ✓ `a-norights-party-default-1440.png` |
| A | fight | default | ✓ `a-fight-default-390.png` | ✓ `a-fight-default-1440.png` |
| A | pick-open | default | ✓ `a-pick-open-default-390.png` | ✓ `a-pick-open-default-1440.png` |
| A | pick-tie | default | ✓ `a-pick-tie-default-390.png` | ✓ `a-pick-tie-default-1440.png` |
| A | pasted | default | ✓ `a-pasted-default-390.png` | ✓ `a-pasted-default-1440.png` |
| A | no-raid | default | ✓ `a-no-raid-default-390.png` | ✓ `a-no-raid-default-1440.png` |
| A | no-lists-paste | default | ✓ `a-no-lists-paste-default-390.png` | ✓ `a-no-lists-paste-default-1440.png` |
| A | no-lists-helper | default | ✓ `a-no-lists-helper-default-390.png` | ✓ `a-no-lists-helper-default-1440.png` |
| A | empty-roster | default | ✓ `a-empty-roster-default-390.png` | ✓ `a-empty-roster-default-1440.png` |
| A | empty-standby | default | ✓ `a-empty-standby-default-390.png` | ✓ `a-empty-standby-default-1440.png` |
| B | invite-start | default | ✓ `b-invite-start-default-390.png` | ✓ `b-invite-start-default-1440.png` |
| B | auto-party | default | ✓ `b-auto-party-default-390.png` | ✓ `b-auto-party-default-1440.png` |
| B | auto-raid | default | ✓ `b-auto-raid-default-390.png` | ✓ `b-auto-raid-default-1440.png` |
| B | click-party | default | ✓ `b-click-party-default-390.png` | ✓ `b-click-party-default-1440.png` |
| B | click-raid | default | ✓ `b-click-raid-default-390.png` | ✓ `b-click-raid-default-1440.png` |
| B | typical | default | ✓ `b-typical-default-390.png` | ✓ `b-typical-default-1440.png` |
| B | skip-off | default | ✓ `b-skip-off-default-390.png` | ✓ `b-skip-off-default-1440.png` |
| B | unmatched | default | ✓ `b-unmatched-default-390.png` | ✓ `b-unmatched-default-1440.png` |
| B | stopped | default | ✓ `b-stopped-default-390.png` | ✓ `b-stopped-default-1440.png` |
| B | refused | default | ✓ `b-refused-default-390.png` | ✓ `b-refused-default-1440.png` |
| B | done | default | ✓ `b-done-default-390.png` | ✓ `b-done-default-1440.png` |
| B | full | default | ✓ `b-full-default-390.png` | ✓ `b-full-default-1440.png` |
| B | crowded | default | ✓ `b-crowded-default-390.png` | ✓ `b-crowded-default-1440.png` |
| B | norights | default | ✓ `b-norights-default-390.png` | ✓ `b-norights-default-1440.png` |
| B | norights-party | default | ✓ `b-norights-party-default-390.png` | ✓ `b-norights-party-default-1440.png` |
| B | fight | default | ✓ `b-fight-default-390.png` | ✓ `b-fight-default-1440.png` |
| B | pick-open | default | ✓ `b-pick-open-default-390.png` | ✓ `b-pick-open-default-1440.png` |
| B | pick-tie | default | ✓ `b-pick-tie-default-390.png` | ✓ `b-pick-tie-default-1440.png` |
| B | pasted | default | ✓ `b-pasted-default-390.png` | ✓ `b-pasted-default-1440.png` |
| B | no-raid | default | ✓ `b-no-raid-default-390.png` | ✓ `b-no-raid-default-1440.png` |
| B | no-lists-paste | default | ✓ `b-no-lists-paste-default-390.png` | ✓ `b-no-lists-paste-default-1440.png` |
| B | no-lists-helper | default | ✓ `b-no-lists-helper-default-390.png` | ✓ `b-no-lists-helper-default-1440.png` |
| B | empty-roster | default | ✓ `b-empty-roster-default-390.png` | ✓ `b-empty-roster-default-1440.png` |
| B | empty-standby | default | ✓ `b-empty-standby-default-390.png` | ✓ `b-empty-standby-default-1440.png` |
| C | invite-start | default | ✓ `c-invite-start-default-390.png` | ✓ `c-invite-start-default-1440.png` |
| C | auto-party | default | ✓ `c-auto-party-default-390.png` | ✓ `c-auto-party-default-1440.png` |
| C | auto-raid | default | ✓ `c-auto-raid-default-390.png` | ✓ `c-auto-raid-default-1440.png` |
| C | click-party | default | ✓ `c-click-party-default-390.png` | ✓ `c-click-party-default-1440.png` |
| C | click-raid | default | ✓ `c-click-raid-default-390.png` | ✓ `c-click-raid-default-1440.png` |
| C | typical | default | ✓ `c-typical-default-390.png` | ✓ `c-typical-default-1440.png` |
| C | skip-off | default | ✓ `c-skip-off-default-390.png` | ✓ `c-skip-off-default-1440.png` |
| C | unmatched | default | ✓ `c-unmatched-default-390.png` | ✓ `c-unmatched-default-1440.png` |
| C | stopped | default | ✓ `c-stopped-default-390.png` | ✓ `c-stopped-default-1440.png` |
| C | refused | default | ✓ `c-refused-default-390.png` | ✓ `c-refused-default-1440.png` |
| C | done | default | ✓ `c-done-default-390.png` | ✓ `c-done-default-1440.png` |
| C | full | default | **F2** `c-full-default-390.png` | **F2** `c-full-default-1440.png` |
| C | crowded | default | ✓ `c-crowded-default-390.png` | ✓ `c-crowded-default-1440.png` |
| C | norights | default | ✓ `c-norights-default-390.png` | ✓ `c-norights-default-1440.png` |
| C | norights-party | default | ✓ `c-norights-party-default-390.png` | ✓ `c-norights-party-default-1440.png` |
| C | fight | default | ✓ `c-fight-default-390.png` | ✓ `c-fight-default-1440.png` |
| C | pick-open | default | ✓ `c-pick-open-default-390.png` | ✓ `c-pick-open-default-1440.png` |
| C | pick-tie | default | ✓ `c-pick-tie-default-390.png` | ✓ `c-pick-tie-default-1440.png` |
| C | pasted | default | ✓ `c-pasted-default-390.png` | ✓ `c-pasted-default-1440.png` |
| C | no-raid | default | ✓ `c-no-raid-default-390.png` | ✓ `c-no-raid-default-1440.png` |
| C | no-lists-paste | default | ✓ `c-no-lists-paste-default-390.png` | ✓ `c-no-lists-paste-default-1440.png` |
| C | no-lists-helper | default | ✓ `c-no-lists-helper-default-390.png` | ✓ `c-no-lists-helper-default-1440.png` |
| C | empty-roster | default | ✓ `c-empty-roster-default-390.png` | ✓ `c-empty-roster-default-1440.png` |
| C | empty-standby | default | ✓ `c-empty-standby-default-390.png` | ✓ `c-empty-standby-default-1440.png` |

### Acceptable trade-offs

- The 390 captures intentionally scale the fixed PC-game window instead of redesigning it for touch; that matches the brief and earlier revisions.
- **A** makes roles and full state hints most immediately scannable, at the cost of one scroll surface.
- **B** exposes roster and stand-by together; long character names truncate visually, but the prototype retains each full name as a title attribute. This is acceptable for this pre-choice mock-up.
- **C** is legitimately more compact rather than merely decorative: it fits the 40-person roster and gives words as well as coloured marks. Its dense scan pattern is a valid decision option once Fix 2 is resolved.

**Model:** `gpt-5.6-terra`.  
**Evidence limits:** This was a read-only pre-choice review. I inspected `brief.md`, `decisions.md`, `design.json`, the affected prototype sources, the approved revision-1 authority, the four design/build issues and comments, `AGENTS.md`, and the cited Impeccable standards. `PRODUCT.md` and `DESIGN.md` do not exist, as both the current brief and revision-1 brief state. I relied on the recorded offline proof and source inspection for interactions; I did not launch a browser or claim unrecorded runtime behaviour. Approval still requires Robert’s “merge.”
Unchanged: /git/bureaucracy-forever-addon is as the command found it.
