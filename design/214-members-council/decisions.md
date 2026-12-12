# Design decisions: what members and council members see (design C)

- Design issue: #214; covered build issues: #232, #233
- Revision: 1; replaces: none. Builds on design A (`design/212-addon-look`) and design B
  (`design/213-loot`).
- Maker: anthropic/claude-opus-5-5 (two sessions, `design-214`, handed off at #214
  comment 7657990738)

## Choice and approval
Robert picked per decision (below); his picks come from different versions, so version C
combines them: version A's stacked pop-up with version B's For you card, and no marks on
the rows in the list (B's way, since the card holds the player's own business). It adds no
behaviour neither version had, so no new critique (design-feature step 6).

**Approved: version C** (now `index.html`). Robert, 2026-12-12: "C is approved. Let's get it
going." Reason: it holds his pick on each decision below.

| # | Decision | Options (version) | Robert's pick and why |
| --- | --- | --- | --- |
| i | Several requests at once (after a boss fight) | a: one pop-up that stacks them, each with its buttons, answered ones folding to a line; b: one at a time, "Roll-off · 1 of 3", with "Next: …" under it | **a.** Robert, 2026-12-12: "I think A is fine, it should never be too many at once." |
| ii | Where a member's own business sits in Loot | a: their rows marked, waiting ones with design B's amber bar; b: a For you card above the list (waiting answers and items coming to them, with time left) | **b.** Robert, 2026-12-12: "B is fine." |
| iii | May a council member vote when they want the item themselves? | Both versions: yes (votes are open to the council) | **Yes.** Robert, 2026-12-12: "Yes." |

**Each decision has its own states**, so Robert can judge one without the other: decision i
is the pop-up alone, with the window closed (`several`); decision ii is the window alone,
with no pop-up (`drops`, `popup-closed`, `passed`, `boss-fight`, `crowded`,
`council-removed`). No state shows a version's several-request pop-up together with its
Loot list, so any pairing (a for i with b for ii, or the other way) is the two parts side
by side, and step 6 asks them one by one; a mixed pick is combined into one version then.

Robert's decisions already made in the design tab, 2026-12-12 (brief.md, Confirmed
decisions 1–3): every win pops up; × only hides a pop-up and the row keeps the buttons,
with the minimap count; council members get the same Want it/Pass pop-up plus Vote.

## Part two assumption
Robert, 2026-12-11 (#213 comment 7627345363): "Just assume that BFA30 is going to work
fine and we can fix it later if needed." These screens rely on part two passing:
- **The Roll button** (`RandomRoll` from a click in the pop-up and the row: `roll-popup`,
  `rolled`, `open-roll`, `several`, `popup-closed`, `caught-up`). Fallback kept in every
  Roll pop-up: "Roll is the same as typing /roll, which counts too."
- **Hidden messages after a boss fight**: roll-offs and council requests reach members
  when it ends (`boss-fight`, `several`).
- **Worn item links by slot** for "You wear" (confirmed in part one).

## New kinds of element
Each is built from design A's toolkit and design B's pieces; Robert's "merge" of the
design PR approves them.
1. The members' pop-up: design A's 300-wide small pop-up, right of the window under the
   minimap, holding one request (eyebrow, item and pill, sentence, small hint, buttons).
2. Its "You wear" line (and "Trade time left" in the won pop-up): a label and an item or
   time in a sunken box.
3. Several requests: the stacked pop-up (version A's, picked).
4. The For you card above the Loot list (version B's, picked).
5. The "Your SR" / "Your HR" pills (design B's reserve pills, worded for the player).

## Alternatives
Rejected versions, kept as evidence in `screenshots/all/` (`a-*`, `b-*`; version C's
images there match `screenshots/approved/`):
- **Version A** (`screenshots/all/a-*`): only it had the amber bar and marks on the
  player's own rows in the list.
- **Version B** (`screenshots/all/b-*`): only it had the one-at-a-time pop-up for several
  requests ("Roll-off · 1 of 3" with "Next: …").

Robert was told what each loses before approving (2026-12-12: "Approving also drops A and
B, which loses two things you already decided against: A's amber marks on your own rows in
the list; B's \"1 of 3\" pop-up"), and answered "C is approved."

## Independent critique
- **Reviewer:** GPT-5.6 Terra (openai/gpt-5.6-terra, thinking medium), routed by
  `route.ts role checker --maker opus-5-5`; maker anthropic/claude-opus-5-5. Command:
  `read-only-run.ts <repo> review /git/maestro/skills/design-feature/reviewer-prompt.md
  "<design folder, evidence /tmp/design-review-upTKfM/versions, maker, source and proof>"
  -- --model openai/gpt-5.6-terra --thinking medium`, run 2026-12-12 on commit 3ed7879.
- **First verdict: FIXES**, two items. All 100 images read and passed on sight; brief,
  coverage, usability and safety passed.
  1. Decisions i and ii change together between the versions, so a preference for one
     whole version doesn't show a preference on each. Answered with evidence rather than
     two more versions (the design-feature skill: "Don't add versions to separate them"):
     the two decisions sit on different surfaces and no state shows both; the states for
     each are listed under Choice and approval, and step 6 asks them one by one.
  2. The brief promised Tab and Enter on buttons, but design A's DESIGN.md says add-on
     frames get no keyboard focus in the game. Fixed in brief.md: in the game the buttons
     are clicks, Esc closes the top layer and typing /roll counts as Roll; Tab and Enter are
     the prototype's own access for checking it.
- **Re-check: PASS** on both (commit 609b625, same command as a fixes-only re-check,
  2026-12-12); it reran the keyboard proof offline.
- Before the critique, this session fixed on sight: `passed` now scrolls to the row that
  says so; `caught-up` and `council-removed` keep their note at the top in view;
  `catching-up` no longer says the same thing twice; version B's For you card shows for
  council members too (they are raiders as well), with Maelis's own reserves.

## Comments and changes
| ID / source | Version / element | Original note | Agreed change and verification | Resolved |
| --- | --- | --- | --- | --- |
| herdr, 2026-12-12 | a, b / council pop-up | "\"Ashla sent this to the loot council. Do you want it?\" … strange wording. I'd prefer it to say, \"The loot council is deciding on this item. Would you like it?\"" | Pop-up and row use his line. Checked a/b council-popup, several, popup-closed at 1440. | Yes |
| herdr, 2026-12-12 | a, b / council items | Don't ask a player who can't use the item (class list, 2H weapon, armour type) | New state `council-cant-use`: no pop-up, row "The loot council is deciding. Not for shamans (plate)."; rule in brief 4b; keyboard proof checks it. | Yes |
| herdr, 2026-12-12 | a, b / after Want it | "should say something like \"The council has been notified of your interest in this item.\"" | "The council has been told you'd like it." in pop-up and row. | Yes. Robert, 2026-12-12: "The language is fine now." |
| herdr, 2026-12-12 | a, b / all wording | "far too explanatory … so software like instead of like it's part of the game/guild" | Every string rewritten to short in-game lines (brief 4a). Checked won, council-voted, popup-closed, several, drops at 1440; keyboard proof 35 ok. | Yes. Robert, 2026-12-12: "The language is fine now." |
| herdr, 2026-12-12 | c (new) | Picks: i a, ii b | Version C built from the same source (`STACK`, `CARD`, `MARKS` flags in `app.js`): A's stacked pop-up, B's For you card, no row marks. Keyboard proof 52 ok on a, b, c, offline; 156 shots; c `several`, `drops`, `popup-closed` checked at 1440 and 390. | Yes |
| PR review, 2026-12-12 | approved (c) / council inset | Reviewer (GPT-5.6 Terra, NOT READY): the inset dropped "Votes are open to the council.", required by the conductor's decision (#214 comment 7647239270) | Line restored in `council-vote` and `council-voted` (all versions); 8 states' captures refreshed and inspected at 1440. | Yes |

## Experiment
None.

## Open items
None affecting the approved scope. Carried to the build from the brief: the members' messages spec (site#769) is
not written; the design assumes the drops message carries each copy's answer. The boss
and item names are sample names, not checked for WoW Forever. Which classes use which
armour and weapon types (brief 4b) is not checked for WoW Forever; the build checks it.

## Build handoff
Merged folder/revision is the feature authority; design A's DESIGN.md governs the look.
Reconcile issues and paused branches in prep before marking ready. Later revisions use
new issues/PRs.
