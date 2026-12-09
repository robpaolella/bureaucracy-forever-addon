# Design: the Roster tab and its invites

- Design issue: #198
- Revision: 1
- Replaces: none. A new, fourth tab in the officers' window; every other screen stays on [`design/9-loot-ui/`](../9-loot-ui/) (revision 1), the Sync tab on [`design/44-sync-raids/`](../44-sync-raids/) (revision 2) and Pick winner on [`design/115-pick-winner/`](../115-pick-winner/) (revision 3).
- Source plan: #195 (Robert's answers: https://github.com/robpaolella/bureaucracy-forever-addon/issues/195#issuecomment-7567346821; critique: https://github.com/robpaolella/bureaucracy-forever-addon/issues/195#issuecomment-7567465005).

## Job and audience
Whoever runs the add-on and is forming the raid: usually the raid leader or an assistant, at the
start of a raid night, standing in town or at the instance. Today they invite the site's roster
by hand, name by name. The Roster tab shows the raid's roster and stand-by as the site had them
when the snapshot was made, each person's invite state, and invites the roster in a click or
two, and stand-by people one at a time (Robert, #195 Q1: "I can choose who to invite").

Success: the group forms from the site's roster without typing names; the leader sees at a glance
who is in, who is waiting, who said no and who can't be reached, and can re-invite one person.

Product facts:
- The lists travel in the raid's snapshot (#760, ADDON-SPEC 3.1): `roster` and `standby`, each `{ user, char, role }`, `role` = tank, healer or dps. Roster in the raid page's order; stand-by in the officers' place-in-line order, roles in raid order. An absent list (older snapshot, or a helper that didn't ask) is not the same as an empty one. No class or online data.
- The add-on can't reach the site: the lists are as fresh as the last /reload or paste, so the tab says when the snapshot was made (`generated`).
- Which raid: the group's chosen raid (`Selection`) if loaded; otherwise the loaded raid under way, else the one starting soonest; a tie or none means nothing is pre-picked. The tab's picker never changes the group's raid and sends nothing.
- Invites (#200): anyone the game lets invite (alone, party leader, raid leader or assistant). Skips people in the group, the player and invites still waiting. A party holds 5, a raid 40 (Classic values, unverified for Forever until the probe, #197). Alone or in a party with more than 5 to fit: invite up to the party's free places, convert to a raid once the party has another member, then invite the rest by themselves or on a second click, as the probe decides. Past 40: "raid full". Invites expire after the probe's measured time, or 2 minutes. No chat lines or whispers.
- Game facts not yet checked for Forever: every invite call, message text and limit above waits on the probe (#196, #197). The message text shown in `unmatched` is a Classic-style sample, not a Forever string.

## Covers
| Build issue | Part of this feature | Out of scope |
| --- | --- | --- |
| #199 | The tab, its raid picker and "as of" line; the roster and stand-by rows with "in the group", "not in group" and "you"; the empty and missing states (`pick-open`, `pick-other`, `pick-other-open`, `pick-tie`, `pasted`, `no-raid`, `no-lists-paste`, `no-lists-helper`, `empty-roster`, `empty-standby`, and the in-group marks in every state) | Inviting |
| #200 | The states and flows the engine must produce: who can invite and why not, the capacity rule, party to raid (both flows), each invite's state, unmatched messages, stopped batches, raid full, and the Skip people who declined rule (`invite-start` to `fight`) | The tab's buttons and drawing (#201) |
| #201 (via #200) | Invite roster and its label and greyed reasons, Skip people who declined, each row's Invite, each row's state, the note bars | Engine rules (#200) |

## Boundaries and visual authority
- **Authority:** revision 1's brief and approved `index.html` (WoW's standard window style, the game's interface art, a Friz Quadrata lookalike). This repo has no `PRODUCT.md` or `DESIGN.md`.
- **Reuse:** the officers' window, its tabs and footer; `table.list` rows and group headings (the Awards tab's boss headings); the `.mode` badges (as "Not confirmed"); note bars; the red buttons, tiny buttons and greyed buttons; the game dropdown and its menu (Sync's Copy awards raid picker); the footer's checkbox art (Practice mode). New: a fourth tab, a role heading or role column, and (version C only) a coloured state mark with a legend.
- **Must not change:** the other tabs, the footer, the group's raid choice (ADDON-SPEC 2.1).
- **The real window** is 640×420 (content about 616×354); the mock-ups draw it at revision 1's 840-wide scale, so about 14 rows show at once in a scrolling list, as in the game.

## States, themes and content
Theme `default` only. Designed at 1440×900; the 390×844 capture shows the same game window scaled down (a PC game, as in revisions 1–3).

Sample data (made up): Molten Core, Thu 10 Dec, roster as of 19:28 from the helper; Onyxia's Lair, Thu 10 Dec, starting 22:00, also loaded. The player is Konvett Konvett, a tank on the roster. Typical: 32 on the roster (4 tanks, 8 healers, 20 DPS), 5 on stand-by. Minimum: an empty roster or stand-by. Maximum (`crowded`, `full`): 40 on the roster and 12 on stand-by, names up to 12+12 letters ("Bartholomewe Featherstone").

Each person's state (badge, then hint): Not in group; Invited ("waiting for an answer"); In group; Declined; No answer ("the invite ran out after 2 min"); Not found ("offline, or no one by that name"); In another group; Raid full ("no place left"); You.

| State slug | Situation | Content and wording | Actions / feedback |
| --- | --- | --- | --- |
| invite-start | Alone, nothing sent | "Invite roster (31)"; "You're not in a group"; everyone Not in group, own row You | Invite roster → `auto-party` |
| auto-party | Pressed, alone (if invites carry on by themselves) | First 4 Invited; note: "Invited 4: a party holds 5. When the first one joins, the party becomes a raid and the other 27 are invited." Button greyed: "27 more are invited as soon as the party is a raid." | Row Invites greyed |
| auto-raid | The party became a raid | Good note: "The party is now a raid. The other 27 have been invited." Rows Invited, In group, one Declined | |
| click-party | Pressed, alone (if it takes a second click) | First 4 Invited; note ends "then press Invite the rest." Button greyed "Invite the rest (27)": "Ready when the party is a raid." | |
| click-raid | The party became a raid | Good note: "The party is now a raid. Press Invite the rest to invite the other 27." Button "Invite the rest (27)", lit | Press → `typical` |
| typical | Mid-raid, raid of 26 | Every state on some row; "Invite roster (4)"; stand-by: one Invited, one In group, three Not in group with Invite | Row Invite / Invite again |
| skip-off | As typical, Skip people who declined off | "Invite roster (5)": the person who declined is counted | Checkbox toggles between the two |
| unmatched | A game message matched no one | Note: `The game said "Cannot find player 'Vey'." It didn't match anyone on this list.` | Clear |
| stopped | A batch stopped | Warning: "Invites stopped: you're no longer the raid leader or an assistant. 4 people weren't invited." Other reasons, same form: "you picked another raid", "you left the group" | Button greyed with the rights reason |
| refused | The game didn't convert the party | Bad note: "The game didn't turn the party into a raid, so the other 27 weren't invited. Turn it into a raid from the game's party menu, then press Invite roster again." | |
| done | Nothing left | Button greyed: "Everyone is in the group or has an invite waiting, except 1 who declined." | Declined row keeps Invite again |
| full | Raid full | Warning: "The raid is full: 38 in the group (3 of them not on this roster) and 2 invites waiting make 40. 3 people weren't invited." Rows Raid full; button greyed "The raid is full." | |
| crowded | Maximum content | 40 + 12, long names, every state | Scrolls (A, B); C fits the roster, stand-by scrolls |
| norights | Raid member without assist | Button and row Invites greyed: "Only the raid leader or an assistant can invite." | |
| norights-party | Party member, not the leader | "Only the party leader can invite."; "Party: 3 of 5" | |
| fight | Boss fight, only if the probe shows invites are blocked | "Invites wait until the boss fight ends." | |
| pick-open | Raid picker open (from typical) | "Show the roster of": Molten Core "· the group's raid" (ticked), Onyxia's Lair "· starts 22:00"; "Only changes what this tab shows. The group's raid stays as it is." | Each raid is a button (Tab, Enter); Escape or a second click on the dropdown closes it |
| pick-other | Showing Onyxia's Lair's roster | Dropdown "Onyxia's Lair, Thu 10 Dec"; "Roster as of 19:31, from the helper. /reload for the latest." then, in amber, "Not the group's raid: the group's raid is still Molten Core, Thu 10 Dec." | Invites follow the shown raid |
| pick-other-open | Picker open while showing Onyxia's Lair | As pick-open, Onyxia's Lair ticked | Pick, Escape or a second click closes |
| pick-tie | Two raids, none picked | Dropdown "Choose a raid"; "Two raids are loaded for tonight. Choose which roster to show." | Button greyed "No roster loaded." |
| pasted | A pasted copy | "Roster as of 19:28, pasted 19:42. Paste again from the site for the latest." (helper: "Roster as of 19:28, from the helper. /reload for the latest.") | |
| no-raid | Nothing loaded | "No raids loaded" / "Start the desktop helper and type /reload, or paste a raid's reserves on the Sync tab." | Go to Sync |
| no-lists-paste | Pasted copy without the lists | "This copy of Molten Core, Thu 10 Dec has no roster" / "It was pasted before rosters were added. On the guild site, open the raid, choose **Copy reserves** and paste it again on the Sync tab." | Go to Sync |
| no-lists-helper | Helper's copy without the lists | "The helper's copy of Molten Core, Thu 10 Dec has no roster" / "Type /reload to load it again. If it still has no roster, update the desktop helper." | |
| empty-roster | Roster empty | "No one is on the roster yet."; button greyed "No one is on the roster." | Stand-by still listed |
| empty-standby | Stand-by empty | "No one is on stand-by." | |

Not applicable: loading (nothing loads over a network; the lists arrive with the snapshot), locked (none beyond who can invite). Roles: anyone the game lets invite gets live buttons; everyone else sees them greyed with the reason.

Keyboard: the game window closes with Escape; the dropdown menu closes on a second click or Escape; prototype controls are keyboard-accessible.

## Host snapshot and offline proof
No web host (revision 1's exception: a game add-on). The host is revision 1's approved `design/9-loot-ui/index.html`, copied to `host.html` while designing. `work/198-roster-tab/build.py` builds each version from it, adding `roster.js` and `roster.css`. Host parts used, in `index.html`: `windowFrame()` (window, tabs, footer; gains a Roster tab), `frame()`, `btn()`, `mode()`, `minimap()`, `ASSET.check`/`checkUp`, the `GROUPS`/`LABELS` switcher, `boot()` (its click handler gains the checkbox toggle), and the `.note-bar`, `table.list`, `tr.group`, `.mode`, `.dd`, `.menu`, `.btn`, `.hint` classes.

Offline proof (versions), 2026-12-09: each of `versions/a.html`, `b.html`, `c.html` opened from disk in Chrome (chrome-devtools-axi, session `d198off`) with every request sent to a dead proxy (`--proxy-server=127.0.0.1:9`). No resource requests besides the file itself; 2/2 fonts loaded, no broken images. In each, Skip people who declined turned off changed "Invite roster (4)" to "(5)", the dropdown opened the raid picker (`?state=pick-open`), and Invite roster from `invite-start` moved to `?state=auto-party&theme=default`. The only console error is Chrome's notice that `file:` pages are unique origins when the page rewrites its own URL.

After critique fix 1 (session `d198off2`, same dead proxy): in each version the dropdown opened the menu (`pick-open`), the two raids are focusable buttons, choosing Onyxia's Lair showed its roster with "Not the group's raid: the group's raid is still Molten Core, Thu 10 Dec." (`?state=pick-other&theme=default`), reopening gave `pick-other-open`, and Escape closed it back to `pick-other` with focus on the dropdown. No resource requests; 2 fonts loaded.

## Confirmed decisions
Interview on #198, 2026-12-09 (https://github.com/robpaolella/bureaucracy-forever-addon/issues/198#issuecomment-7567931840). The session's draft decisions stood unchanged:
1. Roster is a fourth tab, after Sync.
2. At the top: a raid picker (Sync's dropdown) and "Roster as of <time>". The picker only changes what the tab shows.
3. Each row: the character, the role, a state badge (with a hint where it helps); the player's own row says You.
4. "Invite roster (N)" above the list; with nobody left it is greyed with why; greyed with the reason when this player can't invite or no roster is loaded.
5. Stand-by after the roster in the site's order, each with its own Invite.
6. Unmatched game messages and stopped batches show as note bars.
7. Both after-raid flows are designed (the probe decides).
8. Three layouts (below).

Robert's answers:
- Q1 Group members not on the roster: **not shown**. "I really only want to see people on the roster or on stand-by, no one else." They still take places, so the raid full note counts them.
- Q2 Roster rows get their own Invite too: **yes**. It shows on a row out of the group with no invite waiting ("Invite"; "Invite again" after a decline, no answer, not found or another group).
- Q3 Invite roster skipping people who declined: **"That should be a toggle-able option."** A checkbox by the button, "Skip people who declined", on by default and remembered between sessions (the session's choice). This changes #200's "Inviting again" rule; its re-prep reconciles it.

## Real-site experiment
None.

## Open decisions
- How the roster and stand-by are laid out (the versions' one difference): A one scrolling list with role headings; B roster and stand-by side by side with a role column; C a compact role grid with coloured marks that fits 40 without scrolling.
