# Design system: the Bureaucracy Forever add-on

The add-on's style rules: the guild site's design language ("The Guild Standard",
`/git/bureaucracy-forever/DESIGN.md` and `app/tokens.css`, read at site commit `ac394c2`),
mapped to what WoW Forever draws. Every rule names the site token or rule it comes from, in
the form `site: <token or section>`. Designs B, C and D and every screen build follow this
file. Where it and the site disagree, the site wins on the look and this file wins on what
the game can draw (its Limits section).

What the game can draw comes from BF Probe v7 part one, client 1.60.1.71346
(https://github.com/robpaolella/bureaucracy-forever-addon/issues/206#issuecomment-7627038659).
Anything marked **untested** hasn't been seen in Forever and uses its fallback until it is.

## Units and scale

- Sizes are in game units at window size 100%. One unit is one pixel in this folder's
  prototypes.
- The whole window is scaled with `SetScale`, from 0.6 to 1.4 (the Window size setting:
  60%, 80%, 100%, 120%, 140%; default 100%). Layouts are fixed and never reflow; text and
  lines scale with the window. Source: OneForAll's fixed window scaled as a whole (an idea
  only), and the part one result that 1-unit lines show at 0.6, 1.0 and 1.4.
- The window at 100% is **880 × 580** (Robert, #212 Q1, 2026-12-11). On Robert's screen
  (3024 × 1964, UI scale 0.64: the screen is about 1848 × 1200 units) that is about half
  its width and height. At 60% it's 528 × 348; at 140% it's 1232 × 812.
- Keep any two parallel lines at least 3 units apart: at 0.6, lines 2 units apart merge
  (part one).

## Limits, and what to do instead

| Can't (or untested) | Instead | Source |
| --- | --- | --- |
| Symbols `▾ ▸ ● ○ → ← ✓ ✕ ★ ⋯ ⏱` in any of the fonts | Small white images tinted with `SetVertexColor`: `Media/Icons/Caret.tga` (down; turned for right), `Tick.tga`, and `Circle.tga` for dots; or a word | Part one, 1 |
| — | `× · … – — « » •` draw in every font; `↑ ↓` in Archivo only. `×` is the close mark | Part one, 1 |
| Letter spacing (the game's font strings have none; untested) | Plain spacing. The site's tracked uppercase labels (site: `label`, `label-field`, `eyebrow-section`) are set without tracking | — |
| Shadows and blur (untested) | None. Floating parts (menus, tooltips, notices, pop-ups) get the strong line and a raised fill, which is how the site separates them anyway | site: Elevation & Depth |
| Dashed lines (untested) | A solid 1-unit line (the site's empty state is dashed) | site: `EmptyState` |
| Hover glow with additive blending (not seen) | A brighter fill | Part one, 3 |
| The game's ScrollBox list (drew no rows) | The add-on's own scroll frame | Part one, 4 |
| A 9-piece box whose middle pieces are sized 0 (drew wrong) | Hide pieces that would be 0; never size a texture 0 | Part one, 2 |
| Measuring text the first time a font is used in a session | Use each font file once at login; measure (truncation, column widths) only after | Part one, 1 |
| Item quality before the game has the item's data | Draw the name in the common colour, then recolour when its data arrives | Part one, 6 |
| Opening the Options page from code (not seen) | Settings live in the add-on's own window | Part one, 5 |
| Gradients | Allowed by the game (part one), but not used: the site has none | site: Overview |

## Colours

The site's colour tokens, unchanged (site: frontmatter `colors`, `app/tokens.css`). Set
with `SetColorTexture` for fills and lines, `SetVertexColor` for tinted images, and
`SetTextColor` for text.

| Token | Hex | Use in the add-on | Site role it keeps |
| --- | --- | --- | --- |
| `ink-950` | `#06080B` | The window's ground | page ground |
| `ink-900` | `#0A0D12` | Header, table bodies | header bar, table body |
| `ink-850` | `#0E1219` | Cards, table headers, empty states | card surface |
| `ink-800` | `#141922` | Hover fill; menus, tooltips, notices, pop-ups; read-only fields | raised surface, row hover, popover, modal |
| `ink-700` | `#1B222E` | Text fields, toggle and checkbox off, disabled buttons, tags | input fill, small button fill |
| `line` | `#232B38` | Card and section borders, the header's line | hairline border |
| `line-strong` | `#323C4C` | The window's border, controls' borders, floating parts' borders, scroll thumb | divider, button border, popover border |
| `line-faint` | `#141922` | Lines between rows | table row separator |
| `fg` | `#E8EDF7` | Main text | primary text |
| `fg-2` | `#A3AFC2` | Body copy, unselected navigation | secondary |
| `fg-3` | `#6F7C90` | Help, captions, table headers, disabled text | captions, labels |
| `fg-muted` | `#8D97A8` | Neutral pills | closed/web badges |
| `sand` | `#E4C08A` | Primary buttons, the selected header link's underline, eyebrows, Officer and HR pills | primary, accolade, officer emphasis, eyebrows |
| `sand-dim` / `sand-wash` | `#8A7350` / `#241E14` | Officer and HR pills' line and fill; the minimap button's hover line | accolade surfaces |
| `sand-hover` | `#EDD0A5` | A primary button's hover fill | the site's `brightness(1.1)` hover on sand, as a colour (the game has no filter) |
| `teal` | `#6FC8DC` | Selection, toggles on, checkbox ticked, SR pills, focused field line | interaction, selection, focus |
| `teal-dim` / `teal-wash` / `teal-line` / `teal-text` | `#2A6B7C` / `#0E2830` / `#1B4450` / `#A8DCE8` | Toggle track on, selected text highlight; selected rows and menu items; info notes; Council pill | informational panels, selected menu links |
| `ok` `warn` `stop` with `-wash` and `-line` | see the site | Status pills and note bars, always with a word | status |

- Status colour never stands alone: every status pill has a dot and a word, every note bar
  a sentence (site: The Labelled State Rule).
- Class and item-quality colours are for text only, never fills (site: Colors, Neutral;
  `lib/design/class-colors.ts` and `item-quality.ts`). The add-on uses the site's `onInk`
  values, which lift Shaman (`#3A9BE8`), Warlock (`#9C8BD8`), Rare (`#3A9BE8`) and Epic
  (`#B866F5`) for contrast on ink; the other values equal the game's.

## Type

Six static font files ship in `Media/Fonts/`, each family with its OFL text, made from the
site's fonts as BF Probe v7 made them (`spec/probe/BFProbe/Media/make-media.sh`). Not the
variable Archivo: it draws as semibold (part one).

| Role | File | Size | Colour | Site source |
| --- | --- | --- | --- | --- |
| Section title | Newsreader-Regular | 24 | `fg` | `headline-section` (Newsreader 500), scaled down |
| Notice title | Newsreader-Regular | 20 | `fg` | `Modal` title, Newsreader 22 |
| Card title | Newsreader-SemiBold | 16 | `fg` | Configured title type (20/1.3), scaled down |
| Eyebrow | Cinzel-SemiBold | 10, upper case; words only, never numbers or dates (Cinzel's 1 reads as I) | `sand` | `eyebrow-section` (Cinzel 600, 11) |
| Header links | Archivo-Medium | 14 | `fg-2`; selected `fg` | Header links, Archivo 14/500 |
| Body | Archivo-Regular | 13 | `fg-2` | `small` (13); the site's 16 body is too large for a game window |
| Strong body, setting names | Archivo-Medium | 13 | `fg` | — (weight 500 as on header links) |
| Button labels | Archivo-SemiBold | 13 (12 small) | per button | `Button.tsx` small: 13 semibold |
| Help, captions, hints | Archivo-Regular | 12 | `fg-3` | Field hints, 12 |
| Labels and table headers | Archivo-SemiBold | 11, upper case | `fg-3` (field labels `fg-2`) | `label-field` (12/600), table headers 11 |
| Pills | Archivo-SemiBold | 11 | per pill | `StatusPill`, 12 semibold |

- Nothing smaller than 10 at 100%.
- Line spacing: wrapped lines are 1.5 × the type size apart (the prototype's `.body`), 1.4 ×
  inside the paste box (`.input.area`), set with `Kit.SetSpacing`: the game's `SetSpacing` adds to the
  font's own line height, taken as 1.2 × the size (not measured in the game). Decided in #293.
- Newsreader's weight 500 isn't shipped (part one tested 400 and 600): titles use Regular.
- Times, counts and rolls line up: the fonts' numbers are close to even widths, and numeric
  columns are right-aligned (site: tabular numerals, `DataTable`).

## Shapes, lines and images

- **Rounded boxes** are one white image, `Media/RoundedSquare.tga` (64 × 64, corner radius
  12), cut in 9 pieces and tinted (part one, 2). The corner pieces are drawn at the radius
  wanted, so the drawn radius equals the corner size.

| Radius | Used for | Site token |
| --- | --- | --- |
| 2 | Tags, checkboxes, menu items, item and class icons | `rounded.tag` |
| 4 | Buttons, fields, pickers, segmented buttons, menus, tooltips, note bars, tables' frame | `rounded.control` |
| 8 | The window, cards, empty states, notices, pop-ups | `rounded.card` (the site's application dialogs use it, not the 14 modal) |
| Full (height ÷ 2) | Pills, toggles, dots, the minimap button | Tailwind `rounded-full` |

- A full-round box 18 high has corners of 9, so its middle vertical pieces would be 0:
  **hide them** (Limits). Boxes smaller than 48 × 32 are untested; the toolkit's check in
  game (#227) is the first time they're seen.
- **A bordered box** is two tinted boxes: the line colour, and the fill inset by 1 unit.
  Square-cornered lines (rows, the header's line) are 1-unit `SetColorTexture` fills
  (site: borders usually 1px).
- **The selected header link** has a 2-unit sand line under it (site: Navigation, Sand
  underline).
- **Images** (32-bit TGA with alpha, power-of-two sizes; part one, 2):
  - `Media/Wordmark.tga` from the site's `public/brand/wordmark.png`. Ship it at 512 × 128:
    the probe's 256 × 64 would be soft at 140%.
  - `Media/Mark.tga` from `mark.png` (empty states, at 28% opacity: site `EmptyState`).
  - `Media/Logo.tga`, today's round guild logo, for the minimap button.
  - `Media/RoundedSquare.tga`, `Media/Circle.tga` (dots, toggle knobs, the round icon
    mask), and the new `Media/Icons/Tick.tga` and `Media/Icons/Caret.tga` (white shapes,
    tinted to their text colour).
  - The game's own class icons (`classicon-<class>`), role icons and item icons are drawn
    as the game gives them (part one, 6); the prototypes show a stand-in square.

## Spacing and sizes

A 4-unit scale, as the site's Tailwind scale (site: Layout).

| Piece | Size |
| --- | --- |
| Window padding (content) | 20 top, 24 sides |
| Gaps | 4 inside a group, 8 between controls, 12 between cards, 16 inside a card and before a new section |
| Button | 28 high, 14 sides (small: 24 high, 10 sides) |
| Text field and picker | 28 high, 10 sides; paste box 56 high |
| Table | header 24, rows 32, 10 sides |
| Menu item | 28 high |
| Toggle | 36 × 20, knob 14 |
| Checkbox | 16 |
| Pill | 18 high, 8 sides; dot 6 |
| Segmented button | 28 high, 10 sides, 4 apart |
| Scroll bar | 4 wide, 4 from the edge |
| Minimap button | 32, the logo at 30 |

The site's 44-pixel targets (site: Buttons) are for touch; a game window clicked with a
mouse uses 28, as the site's compact `DataTable` cells (36) do for dense tools.

## Components (the toolkit)

Every piece, with its states. Hover is a brighter fill, never a glow (Limits). Changes are
immediate: the site's 120 ms fades aren't needed in the game.

- **Buttons** (site: `Button.tsx`): Primary: `sand` fill, `ink-950` label; hover
  `sand-hover`. Secondary: no fill, `line-strong` line, `fg` label; hover `ink-800` fill.
  Quiet (site: ghost): `fg-2` label; hover `ink-800` fill and `fg`. Danger: `stop` label and
  `stop-line` line; hover `stop-wash`. Disabled: `ink-700` fill, `fg-3` label, no line, and
  always a reason, in a 12 `fg-3` line under it or in its tooltip. Pressed moves the label
  down 1. Sizes: normal and small.
- **Pills** (site: `StatusPill`, `RankBadge`, the loot pages' HR and SR pills): full round,
  line and wash in the tone's colours. Status: ok, warn, stop, neutral (dot and word). Role:
  Officer or Raid Lead (sand), Council (teal), Member (neutral). HR (sand) and SR (teal), as on the site's
  reserves. Practice: warn with a dot.
- **Tag** (site: `Tag`): radius 2, `ink-700` fill, `line-strong` line, `fg-2` 11 semibold.
  For plain labels such as "Disenchant/bank"; never an action.
- **Table** (site: `DataTable`): frame `line` at radius 4 on `ink-900`; header `ink-850`
  with 11 upper-case `fg-3` labels; rows 32 with `line-faint` lines; hover `ink-800`;
  selected `teal-wash`; numbers right-aligned. Long text is cut with `…` at a set width (a raid name at 220), and hovering it shows the whole text in a tooltip.
- **A list that scrolls**: the add-on's own scroll frame, with a 4-unit `ink-800` track and
  a `line-strong` thumb, shown only when the content is taller than the list.
- **Toggle** (site: `Toggle.tsx`): off `ink-700` with a `line-strong` line and an `fg-3`
  knob; on `teal-dim` with a `teal` knob; disabled at half opacity; the word On or Off
  beside it, so the state isn't shown by colour alone.
- **Checkbox** (site: `Choice`): 16, radius 2; off `ink-700` with `line-strong`; ticked
  `teal` with the tick image in `ink-950`; disabled at half opacity.
- **Segmented control** (site: `SegmentedControl.tsx`): buttons 4 apart; unselected
  `ink-800` with `line-strong` and `fg-2`; hover `ink-700`; selected `teal` line on
  `teal-wash`, `fg` text.
- **Text field** (site: `Field.tsx`): `ink-700`, `line-strong`, radius 4; placeholder
  `fg-3`; typing: `teal` line (site: focus is teal); not valid: `stop` line on `stop-wash`,
  and the error in `stop` under it replacing the hint; to copy (read-only): `ink-800` with
  `line`, its text selected (`teal-dim`) and "Press Ctrl+C to copy." under it. Label above
  in 11 upper-case `fg-2`. Paste box: the same, 56 high.
- **Picker and menu** (site: `Select`, Navigation menus): the picker looks like a field
  with the caret image; open, its line is `teal`. The menu: `ink-800`, `line-strong`,
  radius 4, padding 4; items 28 high; hover `ink-700`; selected `teal-wash` with the tick
  image; not available in `fg-3`; separators `line`. Esc or a click outside closes it.
- **Tooltip**: `ink-800`, `line-strong`, radius 4, padding 8 × 10; a 13 semibold `fg` first
  line, then 12 `fg-2`, then 12 `fg-3`.
- **Note bar**: a sentence across the content, radius 4, in the tone's wash and line:
  info (teal, `teal-text`), warn (warn wash, `fg` text with its first words in `warn`),
  stop. It can carry one quiet small button.
- **Notice** (site: `Modal`, application dialogs): in the middle of the screen, 420 wide,
  `ink-800`, `line-strong`, radius 8, padding 20; a 20 Newsreader title; actions on the
  right, the main one primary; × at the top right. Held until a boss fight ends (as today's
  `Notice.Raise`).
- **Small pop-up outside the window**: 300 wide, `ink-800`, `line-strong`, radius 8,
  padding 12 × 14; an eyebrow, the item, a sentence, and its buttons on the right. Movable,
  place remembered. Its contents belong to designs B and C.
- **Empty state** (site: `EmptyState`): `ink-850`, a solid `line-strong` line (Limits),
  radius 8; the mark at 28%; a 15 semibold `fg` title and a 13 `fg-2` sentence.
- **Minimap button**: the round logo at 30 in a 32 circle with a `line-strong` ring; hover:
  `sand-dim` ring and a brighter logo. Its tooltip: "Bureaucracy Forever", "Click to open or
  close the window.", "Drag to move this button."
- **Close**: `×` in Archivo 20, `fg-2`, in a 28 square; hover `ink-800` fill and `fg`.

## The window

- 880 × 580 at 100%, scaled 60% to 140%; moved by dragging its top bar; place and size
  kept through `/reload`. Esc closes it; `/bf` opens or closes it; the minimap button
  opens or closes it. A 1-unit `line-strong` border on `ink-950`, radius 8, no shadow.
- Sections: Loot, Group, Settings, with room for more. Members' mode hides Group.
  The header shows the player's role (Officer or Raid Lead, Council or Member) and Practice when it's on.
- **Navigation**, the site's header (Robert's pick, 2026-12-11): a 52 `ink-900` header with
  the wordmark (30 high) and the section links, Archivo Medium 14, `fg-2`, the selected one
  `fg` with a 2-unit `sand` underline (site: Navigation, 72 header scaled down). On the
  right: Boss fight and Practice when on, the role pill, and ×.
- **No footer.** The run belongs to Loot and Group, not to every section (Robert: a section
  such as professions may come later): their headings show the raid as the eyebrow and, at
  the right, a 12 `fg-3` line with its start and who chose it, and the loot master's line.
  Members and council see the loot master's line only. Settings shows the run inside Raid
  sync. (site: `SectionHead`, the section's context as its `eyebrow-section` over
  `headline-section`.)
- **Settings** is one scrolling page of cards: Site connection, Raid sync (officers), This
  add-on (site: Card, stacked on one page).

## Voice

The site's (site: PRODUCT.md and Do's): plain, confident, full sentences, no exclamation
marks or emoji, written to the player, never to a developer. Name things as the site does:
**Copy reserves**, **Import awards**, hard reserve (HR), soft reserve (SR). Every disabled
control says why.

## Accessibility in the game

- Status by word as well as colour; contrast from the site's tested pairs (`fg-3` is the
  lowest text colour on ink).
- Text no smaller than 10 at 100%; the Window size setting lets a player grow everything.
- The game gives add-on frames no keyboard focus except text fields: Esc closes menus, then
  notices, then the window; Tab moves between text fields; Enter in a paste box loads it.
