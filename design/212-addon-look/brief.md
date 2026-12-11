# Design: the add-on's look, window and Settings (design A)

- Design issue: #212
- Revision: 1
- Replaces: `design/9-loot-ui` (revision 1) as the add-on's visual authority; its screens
  are replaced by designs A to D
- Source plan: #206 (round-1 decisions: #206, comment 7601393417)

## Job and audience
Guild officers and members open the add-on in the WoW Forever client, mostly during a
raid. Robert: "When someone opens our addon, I want it to feel just like our website",
organised like OneForAll ("everything's placed in an area that makes so much sense"), but
not its theme. Today's window (`BasicFrameTemplateWithInset`, 640 × 420, flat dark-red
buttons drawn in four files) is crowded and its buttons aren't understood (Robert's
screenshots on #206).

This design sets the add-on's style rules (`DESIGN.md`, each rule naming its site token),
the shared toolkit every screen is built from, the window and its navigation, and the
Settings section. It is the style authority for designs B, C and D (#213, #214, #215).

## Covers
| Build issue | Part of this feature | Out of scope |
| --- | --- | --- |
| #226 | The toolkit (every piece in the `kit-*` states and DESIGN.md's Toolkit) and its `/bf toolkit` sample page | Screens that use it |
| #227 | Robert's in-game check of the toolkit against this folder's screenshots at 60%, 100% and 140% (`scale-60`, `loot-officer`, `scale-140`, the `kit-*` states) | Any change to the rules; a failed check is a new revision |
| #228 | The window: size and scaling, header and navigation, footer, sections by role, `/bf`, Esc, the minimap button; and Settings | Loot, Group, members' and council screens (designs B, C, D) |
| #244 (through #228) | The Settings section: site connection, raid sync, this add-on | The Loot and Group sections' content |

## Boundaries and visual authority
- **No PRODUCT.md:** the add-on repo has none. Product authority is the repo's
  `AGENTS.md` (what the add-on does, the game's limits), the plan #206 and its round-1
  decisions, and this design issue, #212.
- Site design language: `/git/bureaucracy-forever/DESIGN.md` and `app/tokens.css`, read
  at site commit `ac394c2`. DESIGN.md in this folder maps each token to what the game
  draws; the site wins on the look, DESIGN.md's Limits win on what the game can draw.
- What the game can draw: BF Probe v7 part one, client 1.60.1.71346 (#206, comment
  7627038659). Only pieces it shows working are used, or the fallback it names.
- Ideas only, never code or art, from OneForAll (GPL-3.0) and RCLootCouncil (LGPL-3.0).
- New kinds of element Robert is asked to approve: the whole toolkit (it replaces
  every Blizzard frame piece), the window shell, and the Settings layout.
- Wording is real draft copy, written for officers and members, never for developers.
  The `kit-*` states are the `/bf toolkit` sample page, which exists only for #227.

## States, themes and content
One theme, `default`. Every state works in both versions.

| State slug | Role / situation | Content and wording | Actions / feedback |
| --- | --- | --- | --- |
| loot-officer | Officer, raid chosen | Empty Loot: "No loot yet tonight" | Section links, ×, Esc |
| group-officer | Officer | Empty Group: "No group yet" | — |
| loot-member | Member (no reserves loaded) | Loot and Settings only; Group hidden | — |
| loot-council | Council member | Note: on the loot council tonight | — |
| practice | Officer, practice on | Practice pill in the header; warn note with Turn off | Turn off |
| boss-fight | Officer, boss fight | Warn note: messages wait until it ends; Boss fight pill in the status | — |
| scale-60, scale-140 | Officer, window size 60% / 140% | Same window scaled whole (528 × 348, 1232 × 812) | — |
| closed | Window closed | Minimap button with its tooltip | Click opens the window |
| update-notice | Member | Notice: "A newer version is out", the download address selected | OK, × |
| settings-connection | Officer, helper running | "Connected as an officer", what the helper read | — |
| settings-sync | Officer, in sync | This run, chosen by, instance, officers; Loaded raids; Awards out | Change raid menu, Not a guild run |
| settings-addon | Officer | Practice mode, minimap button, window size, version | Toggles, size buttons |
| settings-paste | Officer, no helper | Reserves pasted; Awards out copied and selected | Load, Copy awards |
| settings-member | Member | Not connected; "For officers: run the helper, or paste Copy reserves from the raid page" | Load |
| settings-paste-error | Member, bad paste | "This isn't reserves from the site. On the raid page, choose Copy reserves and paste all of it here." | — |
| settings-crowded | Officer, maximum | 4 raids (a long Barrow Deeps name, cut with … and a tooltip; a pasted alt run with Remove); 3 awards not linked to a raid, with a 12+12-letter name | Attach, Discard |
| settings-not-guild | Officer, not a guild run | Off for this group | "It's a guild run after all" |
| kit-controls, kit-data, kit-overlays | Toolkit sample page | Every toolkit piece in each of its states | — |

Sample data is made up: Forever's raids (Onyxia's Lair, Hyjal Summit, Barrow Deeps),
"First Last" names up to 12 + 12 letters, all nine classes, made-up item names.
No loading state: the add-on reads its data at login or `/reload`, before the window
opens. No-permission states are the members' and council views; a disabled button
always gives its reason in a tooltip (kit-controls, kit-overlays).

**Widths.** The add-on has no phone or desktop width. The stage is a 1440 × 900-unit
game screen, one unit one CSS pixel at window size 100%; narrower pages shrink the
whole stage to fit, so the 390 capture is the same screen scaled down. Robert's screen
is about 1848 × 1200 units. Keyboard: the prototype's section links and controls take
Tab; in the game, Esc closes the window and `/bf` toggles it.

## Host snapshot and offline proof
**Exception: no web host.** This is a game add-on, as in designs #9, #44 and #115, so
there is no page to snapshot. The versions are built from the site's real tokens and
components instead (DESIGN.md names each), with the six static TTFs the probe showed
working (`spec/probe/BFProbe/Media/`), the site's `public/brand/wordmark.png` and
`mark.png` (`git show origin/main:` in `/git/bureaucracy-forever`, commit `ac394c2`) and
`Media/Logo.tga`, all inlined.

- Source: `work/212-addon-look/` (`src/style.css` the toolkit, `src/shell.css` the two
  shells, `src/app.js` states and sample data, `src/page.html` the template).
  `python3 work/212-addon-look/build.py` writes `versions/a.html` and `versions/b.html`.
- Offline proof: chrome-headless-shell with `--proxy-server=127.0.0.1:9`, each version
  opened by `file://`; fonts and images render, and the versions contain no external URLs.
- Captures: `node /git/maestro/scripts/design.ts shots design/212-addon-look --out <dir>`
  (84 images: 2 versions × 21 states × 1 theme × 2 widths).
- Host parts used: none (no host file).

## Confirmed decisions
Recorded on #212 (comment 7627425551), 2026-12-11:
1. The window is 880 × 580 at 100%, with Window size 60%–140%, remembered: "Sure that's fine."
2. Members' Settings shows Site connection, so an officer with no reserves loaded can
   paste: "Sure."
3. The session's own decisions, listed to Robert and unchanged: the site's dark look with
   the fonts that drew in part one, no Blizzard frame art, × to close; missing symbols as
   small images or words, the add-on's own scroll frame, a brighter fill on hover; Loot,
   Group, Settings with room for more, Group hidden from members, the role and Practice
   in the header; Esc closes, `/bf` toggles, place and size kept through `/reload`;
   officers' Settings holds site connection, raid sync (all of today's Sync tab),
   practice mode, minimap button, window size and version; each section has a plain
   empty state.

## Real-site experiment
None.

## Open decisions
For Robert in step 6, each its own question:
1. Navigation and status: A, the site's header (section links with the sand underline,
   a footer with this run and the loot master); or B, a side rail (sections down the
   left, this run and the loot master at its foot). Recommendation: B.
2. Settings layout: A, one scrolling page of three cards; or B, each card its own page
   under Settings. Recommendation: A's one page.

The prototypes pair these (A: header and one page; B: rail and own pages). If Robert's
picks come from different versions, they are combined into one version in `versions/`
before approval (design-feature, step 6). A header with Settings sub-pages would need a
sub-navigation that neither version has, so that pairing is a new design point to ask
about, not a mechanical combination.
