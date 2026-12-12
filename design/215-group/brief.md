# Design: the Group section (design D)

- Design issue: #215
- Revision: 1
- Replaces: design A's Group placeholder ("No group yet", `design/212-addon-look`,
  state `group-officer`), and the stopped Roster tab design (#198, branch
  `docs/198-design-roster-tab`, unmerged, reference only)
- Source plan: #206 (Q9: the Group section is "the Roster tab's settled points plus
  class colours and who has the add-on, nothing more for now")

## Job and audience
Officers form the raid in the WoW Forever client from the site's roster and stand-by
list, before the raid starts (and sometimes during it, to fill a gap). Today the add-on
can't invite: officers type names by hand. The Group section shows the chosen raid's
roster and stand-by with each person's state, lets the officer invite the whole roster
in one press or anyone on either list one at a time, and shows who has the add-on.
Success: the raid is formed from the site's lists without typing a name, and the officer
can see at a glance who hasn't answered, who declined and who needs to update.

Product facts: the snapshot's `roster` and `standby` lists (site repo `ADDON-SPEC.md` 3.1,
read in #199 with each character's class); the invite engine's states (#200); Robert's
settled points from #198 (comment 7567931840); his answers on this issue (comment
7643433621).

## Covers
| Build issue | Part of this feature | Out of scope |
| --- | --- | --- |
| #200 | The invite engine's states, notes and flows as shown: each person's state (Not in group, Invited, In group, Declined, No answer, Offline or not found, In another group, Raid full, You); Invite roster's count and Skip people who declined; inviting 4 into a party, then the rest on its own once the party is a raid; a batch that stops (lost the right to invite), a refused raid conversion, a full raid, a game message tied to no one; greyed-out buttons with their reasons | Subgroups, whispers, No response or Absent people (#206 out of scope) |
| #201 | The Group section: the raid picker and its pre-pick rule, the "as of" line, the roster and stand-by rows in the raid page's order, the add-on column, notes, missing and empty lists | The window, header and Settings (design A); Loot (designs B, C) |
| (#243, extended; ADDON-SPEC change) | The add-on column's data: a guild-wide presence message, so it is known for anyone online with the add-on | The message format (agreed in the site repo's ADDON-SPEC first) |

## Boundaries and visual authority
- **No PRODUCT.md:** product authority is the repo's `AGENTS.md`, plan #206 and this issue.
- **Visual authority:** design A, `design/212-addon-look/DESIGN.md` (tokens, toolkit,
  window 880 × 580, header navigation, no footer) and its `index.html`. The heading
  (raid as eyebrow, "Group", the run and the loot master on the right) is design A's,
  unchanged. Every piece is a design A toolkit piece: picker (menu), buttons
  (primary, secondary, quiet), checkbox, notes (info, warn, stop), pills, tooltips,
  the empty state, the add-on's own scroll bar, class colours on names.
- **What the game can draw:** BF Probe v7 part one (#206, comment 7627038659). As in
  design A's prototype, the caret, tick and state dot are drawn in the browser as
  stand-ins for the images DESIGN.md names: `Media/Icons/Caret.tga`,
  `Media/Icons/Tick.tga` and `Media/Circle.tga`, tinted; never a `▾`, `✓` or `●`
  character.
- **New kinds of element for Robert's approval:** the person row (name in class colour,
  state word with dot, add-on mark, own Invite) and the section's layout (the version
  question). Everything else is design A's.
- **Must not change:** Robert's settled points from #198: only people on the roster or
  stand-by are shown; every row has its own Invite; Invite roster sits beside "Skip
  people who declined", on by default and remembered; the raid picker and the "as of"
  line stay.
- Wording is real draft copy for officers.

## States, themes and content
One theme, `default`. Every state works in every version.

| State slug | Role / situation | Content and wording | Actions / feedback |
| --- | --- | --- | --- |
| invite-start | Officer alone, no raid chosen for a group; roster pre-picked (they're on it) | Roster 32, stand-by 5; "You're not in a group"; Invite roster (31) | Invite roster → auto-party |
| auto-party | Pressed | 4 Invited; info: "Invited 4: a party holds 5. When the first of them joins, the party becomes a raid and the other 27 are invited." Invite roster and rows greyed: "The other 27 are invited as soon as the party is a raid." | — |
| auto-raid | The first joined | info: "The party is now a raid. The other 27 have been invited." | Invite again on Declined |
| typical | Forming, raid of 26 | Every state at once; "29 of 36 have the add-on · 2 out of date" | Invite roster (4), row Invite / Invite again |
| skip-off | Skip box off | Invite roster (5) counts the one who declined | Toggle |
| row-tips | Hover | "Declined / They declined the invite. / Invite again sends a new invite."; "Not seen / They're offline, or don't have the add-on." | — |
| unmatched | Game message tied to no one | info: "The game said "Cannot find player 'Thorn'." It doesn't match anyone on these lists." | Dismiss |
| stopped | Lost assist mid-batch | warn: "Invites stopped. You're no longer the raid leader or an assistant, so 4 people weren't invited." Buttons greyed: "Only the raid leader or an assistant can invite." | — |
| refused | The game didn't convert the party | stop: "The game didn't turn the party into a raid, so the other 27 weren't invited. Make it a raid from the game's party menu, then press Invite roster again." | Invite roster (27) |
| done | Everyone answered | Invite roster greyed: "Everyone on the roster is in the group or has an invite waiting, except 1 who declined." | Stand-by Invite |
| full | 38 in, 2 waiting | warn: "The raid is full. 38 in the group (3 of them not on these lists) and 2 invites waiting make 40, so 3 people weren't invited." Raid full rows; buttons greyed "The raid is full." | — |
| crowded | Maximum | 40 on the roster, 12 on stand-by, names up to 12 + 12 letters | — |
| norights | Raid member without assist | Greyed: "Only the raid leader or an assistant can invite." | — |
| norights-party | Party member, not the leader | Greyed: "Only the party leader can invite." | — |
| boss-fight | Boss fight | Header pill; warn: "Boss fight. The game hides answers to invites until it ends. People who join still show at once." | Invites still work (assumed) |
| pick-open | Picker open | Onyxia's Lair "Thu 20:00 · the group's raid · you're on it", Barrow Deeps "Thu 20:00", Hyjal Summit "Fri 19:30 · you're on stand-by"; "Only changes the lists shown here. The group's raid stays as it is." | Pick |
| pick-other | Another raid shown | warn: "Not the group's raid. These are Barrow Deeps's lists; the group's raid is Onyxia's Lair. Invites go to the people shown." | Show Onyxia's Lair |
| pick-tie | Two raids at 20:00, on neither, no group raid | Empty: "Choose a raid / Onyxia's Lair and Barrow Deeps both start at 20:00, and you're on neither roster. Choose whose lists to show." | Picker |
| pasted | Pasted copy | "As of 19:28, pasted at 19:42. Paste it again from the site for the latest." (helper copy: "As of 19:28, from the helper. Type /reload for the latest.") | — |
| no-lists-paste | Pasted before rosters existed | Empty: "This copy of Onyxia's Lair has no roster / It was pasted before rosters were added. On the raid page, choose Copy reserves and paste it again in Settings." | Go to Settings |
| no-lists-helper | Helper's copy has none | Empty: "The helper's copy of Onyxia's Lair has no roster / Type /reload to load it again. If it still has none, update the desktop helper." | — |
| empty-roster | Roster empty | "No one is on the roster yet."; Invite roster greyed "No one is on the roster." | Stand-by Invite |
| empty-standby | Stand-by empty | "No one is on stand-by." | — |

Sample data is made up: Forever's raids (Onyxia's Lair, Barrow Deeps, Hyjal Summit; two
at the same time, as Robert said can happen), "First Last" names up to 12 + 12 letters,
all nine classes. No loading state: the lists load at login or `/reload`, before the
window opens. No "no raid loaded" state: Group is hidden from members (no snapshot),
per design A. Each disabled button gives its reason in a tooltip, and Invite roster's
reason also shows under it.

**Widths.** As design A: the add-on has no phone or desktop width. The stage is a
1440 × 900-unit game screen; the 390 capture is the same screen scaled down. Keyboard:
the prototype's controls take Tab, Enter or Space (greyed-out buttons are skipped;
the reason shows under Invite roster and in each button's tooltip); Esc closes the
picker, then the window.

**Assumptions, not yet true for WoW Forever:**
- Part two (#211) not in yet. Robert: "Just assume that BFA30 is going to work fine"
  (comment 7627347275). Drawn: after the party becomes a raid, invites carry on by
  themselves. If the test fails, the fallback is a button "Invite the rest (N)"; it is
  not drawn.
- Guild-wide presence (who has the add-on) is untested on Forever.
- The invite's 2-minute expiry and the "Cannot find player" text are samples, not
  checked Forever strings. Invites in a boss fight are assumed not blocked.

## Host snapshot and offline proof
**Exception: no web host,** as design A (#212): a game add-on has no page to snapshot.
Built from design A's toolkit and window, which take the site's real tokens and
components, with the six static TTFs (`spec/probe/BFProbe/Media/`), the site's
`public/brand/wordmark.png` and `mark.png` (site commit `ac394c2`) and `Media/Logo.tga`,
all inlined.

- Source: `work/215-group/` (`build.py`; `src/group.css` what the section adds,
  `src/app.js` states, sample data and the three layouts, `src/page.html`), plus design
  A's `work/212-addon-look/src/style.css` and `shell.css`.
  `python3 work/215-group/build.py` wrote `versions/a.html`, `b.html`, `c.html` while
  Robert chose; since approval it writes `index.html` (version A).
- Offline proof: each version opened by `file://` with network off; fonts and images
  render and the files hold no external URLs.
- Captures: `node /git/maestro/scripts/design.ts shots design/215-group --out <dir>`
  (138 images of the three versions in `screenshots/all/`; 46 of the approved
  `index.html` in `screenshots/approved/`).
- Host parts used: none (no host file).

## Confirmed decisions
Recorded on #215 (comment 7643433621), 2026-12-11:
1. The session's draft decisions stand (design A's window and heading; picker and "as
   of" line under the heading; rows with name, state, add-on mark and own Invite;
   Invite roster with Skip people who declined; the automatic flow after the party
   becomes a raid; note bars; missing-list wording), with one change: **no class
   icons**: the character name in its class colour, as on the site.
2. Design A's "No group yet" placeholder goes; Group always shows the lists: "Yes."
3. Rows in the raid page's order: Tanks, Healers, DPS, then stand-by in place-in-line
   order: "Yes, I like it following the site for consistency."
4. Who has the add-on is shown guild-wide; online without the add-on looks like
   offline ("–", "Not seen"): "Yes."
5. Raid pre-pick: (1) the group's chosen raid; (2) else the loaded raid whose roster or
   stand-by has the player; (3) on several or none, the one under way, else the soonest.
   The picker changes it; a warn note says when it isn't the group's raid: "This sounds
   good in this order." (Changes #201's rule; its re-prep reconciles.)
6. Layout: version A, stand-by below the roster and the actions in a toolbar: "I like
   A overall." Dropping B and C and approving A: "Yes and yes." (2026-12-11)

## Real-site experiment
None.

## Open decisions
None. Robert chose version A for both layout questions: stand-by below the roster, and
the actions in a toolbar above the lists (decisions.md).
