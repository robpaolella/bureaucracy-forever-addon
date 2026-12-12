# Design: what members and council members see (design C)

- Design issue: #214
- Revision: 1
- Replaces: none. Builds on design A (`design/212-addon-look`, the style authority) and
  design B (`design/213-loot`, merged in #295: the loot row, the council table, the
  `boss-fight` and `council-change` rules).
- Source plan: #206 (members' points 14–20, comment 7602318443; council points 27–33 and
  Q10–Q12, comment 7602535018); how this brief fits design B: #214 comment 7647239270.

## Job and audience
Every guild member now runs the add-on (Robert: "an add-on that we give to the entire
guild […] the other parts kind of are hidden from this"). A raider in a WoW Forever raid
mostly has the add-on's window closed: they fight, and the add-on tells them when
something needs them ("if we do like a roll-off or whatever, like it'll tell people like,
you know, what to roll"). So the job is:
- answer a roll-off they are in (Roll or Pass), and an item sent to the loot council
  (Want it or Pass), from a small pop-up, without opening the window;
- learn they won something, and that the loot master will trade it to them before its
  trade time runs out;
- look up tonight's drops and what happened to each, with their own reserves marked.

A council member also votes ("I think there should be council voting inside the addon"):
they see, for each person who wants an item, their class, what they wear now, what they've
won tonight and their reserve, vote for one, and can change the vote until the award.
Votes are open to the council; only the award goes to the site (Q12).

Success: nobody misses a roll-off or a council item they wanted, no winner misses their
trade, and the council can vote without leaving the add-on.

## Covers
| Build issue | Part of this feature | Out of scope |
| --- | --- | --- |
| #232 | Members' Loot section (states `drops`, `passed`, `crowded`, `empty`, `no-lm`, `lm-no-addon`, `lm-not-officer`, `catching-up`, `caught-up`, `boss-fight`); the pop-up for roll-offs and open rolls (`roll-popup`, `rolled`, `open-roll`), the win (`won`), several requests at once (`several`), a closed pop-up and the minimap count (`popup-closed`); the update notice (`update-notice`) | Want it / Pass and council voting (#233); Need/Greed |
| #233 | The council's side: Want it / Pass (`council-popup`, `wanted`, `awarded-first`, and the council rows in `several` and `popup-closed`); a council member's pop-up with Vote (`council-popup-council`); the voting view, design B's council inset without the loot master's actions (`council-vote`, `council-voted`, `council-awarded`); taken off the council mid-vote (`council-removed`) | The loot master's council row (design B); keeping votes on the site |

## Boundaries and visual authority
- **No PRODUCT.md:** product authority is `AGENTS.md`, plan #206 and its approved points,
  `docs/roles.md`, the conductor's decision on #214 (comment 7647239270) and this issue.
- **Style:** design A's `design/212-addon-look/DESIGN.md` (tokens, toolkit, Limits) and
  design B's loot pieces, reused verbatim (`work/214-members-council/src/style.css`,
  `shell.css`, `loot.css` are copies of `work/213-loot/src/`). Limits hold: no ▾ ✓ symbols,
  no shadows, glow or dashes, text 10 or larger, status always a dot and a word.
- **Unchanged:** the window (880 × 580 at 100%), its header (members' mode: Loot and
  Settings, no Group; the role pill Member or Council), the empty state, the notice,
  design B's two-line row, its pills and its council table's columns, header line and
  vote marks (so #233 builds one table for both designs), design A's update notice.
- **From the conductor's decision (#214 comment 7647239270), not reopened:** members' Loot
  is design B's Drops list (one list, oldest first, no boss headings, no sub-tabs, no award
  actions); the council view is design B's council inset without Award, Add someone by
  hand and Take it back; a removed council member's vote stops counting and their view
  becomes a raider's; council requests and roll-offs reach members when a boss fight ends.
- **What the game can draw:** part one results (AGENTS.md, Watch out for). **Part two is
  assumed to pass** (Robert, #213 comment 7627345363: "Just assume that BFA30 is going to
  work fine and we can fix it later if needed."). Screens that rely on it are listed in
  decisions.md; the fallback kept is "Typing /roll counts too", in every Roll pop-up.
- **The data members' copies get** (ADDON-SPEC section 10, site#769, not written yet): the
  design assumes the loot master's drops message carries each copy's answer (who reserved
  it, as hard or soft reserve), its roll call and its result, so a member's copy can show
  the answer sentence and mark the player's own reserves. If #769 settles otherwise, the
  row's sentence shrinks to what it carries; that goes to Robert as a question.
- **New kinds of element** Robert is asked to approve (named in decisions.md): the
  members' pop-up (design A's 300-wide small pop-up, given its contents), its "You wear"
  line, the stacked or one-at-a-time form for several requests, and version B's For you
  card.
- Wording is real draft copy for raiders. The game's frames (chat, minimap, action bar)
  are plain stand-ins, labelled as the game's.

## States, themes and content
One theme, `default`. Every state works in both versions. The player is **Sefa Oakhollow**
(a shaman raider) or, in the council states, **Maelis Thornbury** (a druid on the
council); the loot master is **Ashla Brightwater**, as in design B.

| State slug | Role / situation | Content and wording | Actions / feedback |
| --- | --- | --- | --- |
| drops | Member, window open | 11 copies: 4 done ("Awarded to Odalys Fenwick (hard reserve).", "Disenchant/bank: to Doran Fairweather.", "You won it (soft reserve, roll 87). Ashla Brightwater will trade it to you." with "24 min to trade"), 7 waiting ("Soft reserve roll-off: you, Tessaly Quill and Doran Fairweather. Waiting for the loot master to call it."); "Your SR"/"Your HR" pills, Won pill | B: the For you card above (for council members too: they are raiders as well) |
| roll-popup | Member, window closed, a roll-off they're in | Pop-up "Roll-off", Doomforged Gauntlets, Your SR, "Soft reserve roll-off for you, Tessaly Quill and Doran Fairweather.", "Roll is the same as typing /roll, which counts too." | Pass, Roll, × |
| rolled | After Roll | "You rolled 87, the highest so far. 2 of 3 have rolled." "This closes when the loot master awards it." Chat shows the roll lines | × |
| passed | After Pass, window open | The pop-up closed; the row: "You passed. Soft reserve roll-off for Tessaly Quill and Doran Fairweather." | — |
| open-roll | Open roll | "Open roll", Felbark Bracers, "Nobody reserved it, so anyone can roll." | Pass, Roll |
| won | Any award to the player (Robert's answer 1) | "You won", Won pill, "Ashla Brightwater will trade it to you.", "Trade time left 1 h 58 min", "Stay near Ashla when they open a trade with you, then click Trade." | OK |
| awarded-first | Awarded before the player answered | "Awarded to Wilhelminaar Thistlewoode before you answered." | OK |
| council-popup | Council item | "Loot council", Nightmare Cloak, Back tag, "Ashla sent this to the loot council. Do you want it?", "You wear Stormweave Cloak", "Want it sends what you wear in this slot to the council." | Pass, Want it |
| wanted | After Want it | Sent pill, "You want it. The council sees it with your Stormweave Cloak." | Pass instead |
| boss-fight | In a fight | Boss fight pill; "Boss fight. Roll-offs and loot council requests reach you when it ends."; no pop-up, no buttons in rows | — |
| several | After the fight: a roll-off and two council items | A: one pop-up "For you · 3 waiting", each with its buttons, answered ones fold to a line. B: "Roll-off · 1 of 3" with "Next: Nightmare Cloak, Mantle of the Dreadlord" | Each answer; B moves on |
| popup-closed | Pop-up closed with × (Robert's answer 2) | Minimap count 2, tooltip "2 waiting for your answer."; the rows keep Pass/Roll and Pass/Want it (A: amber bar; B: in the For you card) | Answer in the row |
| council-popup-council | Council member's pop-up (Robert's answer 3) | As council-popup, with "You're on the council: Vote opens Loot at this item." | Vote, Pass, Want it |
| council-vote | Council member, not voted | Council pill and note "You're on the loot council tonight…"; design B's inset: 3 want it, votes 2 of 4, "Vote for one person. Doran and you haven't voted. Votes are open to the council. Ashla awards: usually the most votes, and a tie is their call." | Vote on each row |
| council-voted | Voted | "Your vote" on Ivo Marchbank, "Maelis (you)" mark, votes 3 of 4, "You can change your vote until the award." | Vote on the others moves it |
| council-awarded | The loot master awards | "Ashla awarded it to Wilhelminaar Thistlewoode at 21:58"; the table greyed, no Vote; "Voting is over…" | Close |
| council-removed | Taken off mid-vote | Member pill; warn "You're off the loot council. Ashla took you off at 21:57. Your vote on Nightmare Cloak no longer counts." | — |
| no-lm | No master loot | Empty state "No loot master yet" | — |
| lm-no-addon | Loot master without the add-on | Warn note: watch raid chat, type /roll; "Nothing to show" | — |
| lm-not-officer | Loot master's copy has no reserves loaded (members' mode sends nothing, docs/roles.md) | Warn note naming Brannoc Hale | — |
| catching-up | Joined late or `/reload` | Empty state "Getting tonight's loot": "Getting tonight's drops so far from Ashla Brightwater. They show here in a moment." | — |
| caught-up | Caught up, a roll-off still open | Note "Caught up… you joined after 2 bosses" and the roll-off pop-up | OK, Roll, Pass |
| update-notice | The loot master's version is newer | Design A's notice: "The loot master, Ashla Brightwater, has version 2.1.0 of the add-on; you have 2.0.0…", the Releases link to copy | OK |
| empty | Nothing yet | "No loot yet tonight" | — |
| crowded | Onyxia's Lair, 40 | Longest item name, 3 copies, 7 soft reserves ("you, Aurelianthe Castellmoore and 5 more") | — |
| council-cant-use | A council item the player can't use (Dreadforged Pauldrons, plate; Sefa is a shaman) | No pop-up; the row: Loot council and Plate tags, "The loot council is deciding. Not for shamans (plate)." | — |

No loading state beyond `catching-up` (the add-on reads its data at login or `/reload`).
No-permission: members see no award actions at all (not greyed: they never had them), and
a council member's table has no Award, Add or Take back. Sample data is made up; the
boss and item names are sample names, not checked for WoW Forever.

**Widths.** As designs A and B: no phone or desktop width. The stage is a 1440 × 900-unit
game screen, one unit one CSS pixel at window size 100%; the 390 capture is the same
screen scaled down.

**Keyboard.** In the game, add-on frames get no keyboard focus (design A's DESIGN.md,
Accessibility in the game), so Roll, Pass, Want it, Vote and × are clicks there; Esc closes
the top layer (the notice, then the pop-up, then the window), and typing /roll in chat
counts as Roll, as every Roll pop-up says. In the prototype the buttons also take Tab and
Enter; that is the prototype's own access for checking it, not a promise for the game.

## Host snapshot and offline proof
**Exception: no web host,** as designs A and B: a game add-on has no page to snapshot. The
versions reuse design A's and B's toolkit code with the probe's six static TTFs
(`spec/probe/BFProbe/Media/`), the site's `public/brand/wordmark.png` and `mark.png`
(`/git/bureaucracy-forever` at `ac394c2`) and `Media/Logo.tga`, all inlined.

- Source: `work/214-members-council/` (`src/style.css`, `shell.css`, `loot.css` copied from
  design B, `src/members.css` this design's pieces, `src/app.js` states and sample data,
  `src/page.html`). `python3 work/214-members-council/build.py` writes `versions/{a,b}.html`.
- Offline: each version is one file with no external URL; `design.ts shots` opens them by
  `file://` with the network off.
- Captures: `node /git/maestro/scripts/design.ts shots design/214-members-council --out <dir>`
  (100 images: 2 versions × 25 states × 1 theme × 2 widths). Each 1440 image is 1440 × 968:
  the game screen under the prototype controls bar.
- Keyboard and offline proof: `node work/214-members-council/keyboard-proof.mjs "$PWD/design/214-members-council"`.
- Host parts used: none (no host file).

## Confirmed decisions
Robert's answers in the design tab, 2026-12-12:
1. **Every win pops up**, whatever the method: "You won [item]. Ashla Brightwater will
   trade it to you." with the time left, OK closes it. Robert: "I am okay with your
   recommendation here."
2. **× only hides a pop-up**: Roll/Pass and Want it/Pass stay in the item's row in Loot
   until it's awarded, and the minimap button counts what waits for an answer. Robert:
   "Sounds good."
3. **Council members get the same Want it/Pass pop-up plus Vote**, which opens Loot at the
   item's voting table; no separate voting pop-up. Robert: "Yeah, this sounds good to me."

4a. **Wording speaks as the guild, not as software** (Robert, 2026-12-12: "The wording for
   this full design is far too explanatory … It feels so software like instead of like it's
   part of the game/guild."). His lines: "The loot council is deciding on this item. Would
   you like it?" and, after Want it, a line like "The council has been notified of your
   interest in this item." (used: "The council has been told you'd like it."). Every
   string was rewritten to short in-game lines; the versions' text is the wording
   authority and the quotes in the States table above may be older.
4b. **Only players who can use a council item are asked** (Robert, 2026-12-12): not when the
   item lists classes and theirs isn't one ("Classes: Shaman, Warlock, Warrior"), when
   their class can't use its weapon type (a two-handed weapon), or its armour type (leather
   for a cloth wearer). Their row says so ("Not for shamans (plate).") with no buttons, and
   they get no pop-up (`council-cant-use`). Which classes use which armour and weapon types
   is not checked for WoW Forever yet; the build checks it (e.g. wago.tools data).

Decided by this session (Robert may change any when the versions are shown):
4. Members' Loot lists every copy tonight, done ones too (dimmed, with their result), since
   members look up what happened; design B's Drops holds only waiting ones.
5. The player's own reserves show as "Your HR" / "Your SR" pills; others' reserves are in
   the sentence, as in design B.
6. Pass closes the pop-up; after Roll or Want it it stays to show the answer until the
   award. Want it can be changed to Pass until the award ("Pass instead").
7. The pop-up sits right of the window under the minimap by default; movable, its place
   remembered (design A) On a 1440-wide screen at window size 100% the 300-wide pop-up
   overlaps an open window's right edge by 40 units and draws over it (`caught-up`); the
   window is mostly closed when a pop-up comes, and the player can move it.
8. A council member answers Want it or Pass too; the sample shows Maelis having passed.
   A council member who wants an item can still vote (votes are open, so the council sees
   it); flagged in Open decisions.

## Real-site experiment
None.

## Open decisions
Asked when the versions are shown:
- (i) Several requests at once: one pop-up that stacks them (a) or one at a time, "1 of 3" (b).
- (ii) Where a member's own business sits in Loot: marks and an amber bar on their rows (a)
  or a For you card above the list (b).
- (iii) May a council member vote when they want the item themselves? Recommended: yes,
  since votes are open to the council.
