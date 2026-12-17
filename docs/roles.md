# Roles: who sees, sends and accepts what

Every guild member can run the add-on (#206). This page is the rule for what each role's copy does with the
officers' hidden sync messages (`BFLOOT1`: `O`, `Q`, `H`, `C`, `D`, `P`, `S`), as ADDON-SPEC 10.2a sets it.
`Modules/Roles.lua` holds the mode, the officer check and the loot master; `Modules/Hub.lua` applies them.
The loot session's messages (`BFSESS1`) have their own rules, below, the loot council's included.

## The two modes

- **Officer mode**: the copy holds at least one loaded raid snapshot. Only officers can get one (the helper on an
  officer's key, or the site's officer-only Copy reserves).
- **Members' mode**: it holds none.

`Roles.Mode()` gives `"officer"` or `"member"`; nothing is saved, it is read from the loaded raids each time.

## Who is an officer

A raid's officers are its snapshot's `officers` list. The list holds officers and in-guild Raid Leads together, with no rank (ADDON-SPEC, "Officers"), so the add-on treats them alike and its words say "officer or Raid Lead" (the header's role pill reads "Officer or Raid Lead"). The sender of a message is the name the game reports for it
(`CHAT_MSG_ADDON`'s sender), never a name written inside it; names match as "First Last", with any `-Realm` dropped
(`Rules.Bare`), the same way a sender is matched to the group. `Roles.IsOfficer(name, raidId)` answers it.

- **A snapshot with no list** (absent or empty) trusts any group member for its raid, as before the list existed.
  The log says so once per raid each session.
- **A raid not loaded** trusts no one: its messages are ignored anyway.

## The matrix

| Role | Sees | Sends | Accepts |
| --- | --- | --- | --- |
| Officer's copy (officer mode) | The window, the pop-up, the Awards, Reserves and Sync tabs for its loaded raids; the loot master's status when they aren't on the list | `P;1` and `H` at login, `/reload` and on joining a group; `O` for its own operations; `C`, `D`, `Q`, `P;0`, `H` and `S` in answer to accepted messages; `S` for its own choice | Each message only from a sender the raid's list names (below) |
| Member's copy (members' mode) | What it shows with no raid loaded; never the raid question: it is never the chooser (`Hub.Chooser()` gives nil), as it takes no `P` of `BFLOOT1` (Robert's decision on #220; a "load a raid first" prompt for officers is #248); the update notice when the game-named loot master's session `P` names a newer version | Nothing of `BFLOOT1`: no `O`, `H`, `C`, `D`, `P`, `Q` or `S`; the session's `P` (presence, below) | Nothing: every sync message is ignored, logged once until a snapshot loads |
| Loot master | Their copy's mode, plus handing out loot (see Overlaps) | As their copy's mode | As their copy's mode |
| Council member | What their copy's mode shows, plus the council requests' relays and the votes the loot master's tally shows (screens: #233) | As their copy's mode, plus `V` votes, whispered to the loot master (`Council.Vote`) | As their copy's mode; their votes count only while they are on the loot master's council and in the group (below) |

**Overlaps.** The loot master and council roles add to a copy's mode, never replace it:
- An officer who is loot master is an officer's copy that also hands out loot.
- A member who is loot master (master loot given to someone not on the list) runs a member's copy: it sends no
  awards, and officers' copies keep it as a status (`Roles.LootMasterNotOfficer()`, for the window to show) and log
  it once each time it happens. The check uses the selected raid's list, or every loaded raid's when none is
  selected.
- A copy in officer mode whose player isn't on the raid's list (taken off it after loading the snapshot) still
  sends, but other officers' copies refuse its messages.

## What an officer's copy accepts

| Message | Acted on only if | Raid checked |
| --- | --- | --- |
| `O` | its `author` is on the list; when the sender isn't the author (a catch-up forward, stored as `via`), the sender is too | the raid its header names |
| `C`, `H` | the sender is on the list | the raid it names |
| `D` | the sender is on the list | the raid of the `C` this copy sent with that `reqid`; none held: ignored |
| `Q` | the sender is on the list | the raid of the `O` or `C` this copy sent with that `msgid`; none held: ignored |
| `P`, `S` | the sender is on at least one loaded raid's list; any loaded raid with no list lets every group member pass | every loaded raid |

The check runs before a chunk is kept for assembly and before any answer, so a refused sender costs nothing and
gets no reply. Each refusal is logged (`/bf log`) with the kind, the sender and why; nothing shows in chat. The
group check (a sender outside the group is ignored) and the version check run first, as before.

## The loot session (`BFSESS1`)

Every copy, in members' and officer mode alike, takes the loot session's messages (ADDON-SPEC 10.8 to 10.10;
`Modules/Session.lua`, kept in `Modules/SessionStore.lua`). The `officers` list plays no part: the loot master is
the one the game names (`Roles.LootMaster()`; none with master loot off), and each sender is the name the game
reports, never one inside the message. A message that fails its rule is ignored and logged, never shown. Nothing
in a session becomes an award operation: awards still travel as `BFLOOT1` `O` messages.

| Message | Who may send it | A copy acts on it only if |
| --- | --- | --- |
| `B` drops, `L` call, `R` result | The game-named loot master | it came on the group channel from the game-named loot master, for a session that sender owns (a session is known by its owner and `sid`) and that hasn't ended |
| `E` sessions summary | The game-named loot master | it came on the group channel from the game-named loot master |
| `X` Pass | A group member, for themselves | it was whispered to this copy while its player is the loot master; the sender is in the group and may answer the call (named in it, or anyone in the group for an `OPEN` or `LC` call); `call` is the copy's open call |
| `C` catch-up request | Any group member | it was whispered to this copy while its player is the loot master, by a group member; at most one per sender every 30 seconds |
| `P` presence | Any copy in the group; any guild member on `GUILD` | on the group channel, the sender is in the group; on `GUILD`, any sender (the game delivers it only from the player's guild); never as a whisper |
| `K` chunk | The game-named loot master | it came from the game-named loot master; the whole message is then checked as its kind |
| `U` council | The game-named loot master | it came on the group channel from the game-named loot master |
| `A` who wants it, `T` tally | The game-named loot master | as `B`, `L` and `R`: on the group channel from the game-named loot master, for a session that sender owns and that hasn't ended |
| `W` Want it | A group member, for themselves | as `X`, and the call is a council request (mode `LC`) |
| `V` vote | A council member | it was whispered to this copy while its player is the loot master; the sender is in the group and on the loot master's council now, and the vote's `council` is at or after the `U` that last added them; `call` is the copy's open council request; it is for someone who wants it (an `A` of `W` or `H`) or for no one |

The council's kinds (#225; ADDON-SPEC 10.8 to 10.10) are kept as the session's are. A copy keeps each loot master's
newest `U`, and for each council request each person's newest `A` and the newest `T`; an `A` or `T` that comes
before its call is kept until the call arrives, and one for a call that has closed is ignored. A newer call or a
result drops the earlier calls' answers, relays and tally. The votes a copy shows are worked out afresh from the
newest `T` and the newest `U`: a vote shows only if its voter is on that `U` and was last added at or before the
`T`'s council, so `U` and `T` may arrive in any order. The loot master's copy applies its own `U`, `A` and `T` to
its store as they leave, and checks each `V` against them. When the game names another loot master, or master loot
goes off, every copy forgets the previous one's council with their sessions. Choosing the council, sending a copy to
it, Want it, the relays, the votes and the tally are `Modules/Council.lua`'s (#342, #253, below).

**Votes** (#253; ADDON-SPEC 10.9, 10.10). The loot master's copy counts an accepted `V` for the sender the game
names, never a name inside it: each council member's newest vote per council request, by its `at` (a lower or equal
one changes nothing); a vote with no `for` withdraws theirs. A vote stops counting, for good, when its voter is taken
off the council (a newer `U` without them, their earlier votes included), when they leave the group, or when the
person it is for is no longer listed (`A` of `-`: they passed, or the loot master took them off); the voter may vote
again, and put back on the council or back in the group they vote again: no old vote returns. The loot master's own
vote is counted on its copy and never sent. Votes are advice: the loot master awards (`LOOT_COUNCIL`, no roll), and
once that `R` has left the call's votes are dropped; votes, Want it and Pass are never in an award operation or
Awards out.

**What each copy sends** (#242; ADDON-SPEC 10.7). Only the game-named loot master's copy sends a session's own
messages, and only while it is in officer mode, in a guild run and out of practice mode: a loot master in members'
mode, or in practice mode, sends none, and a message still waiting when that changes is dropped unsent. A session
is the held copies of one corpse.

| Message | Sent by | When |
| --- | --- | --- |
| `B` drops | The loot master's copy, to the group | For each copy once it is held and waits for an award; again when its boss, its answer or its session's count of copies changes |
| `L` call | The loot master's copy, to the group | Each roll call and tie re-roll, as it is called in chat; a council request (mode `LC`) when the loot master puts a listed copy to the council (`Council.Request`, once a council is set; refused while a roll-off is open or once awarded); an award or a roll-off called on the copy ends the request |
| `R` result | The loot master's copy, to the group | Each award, reassignment and undo of a listed copy; a result of none when a call ends without an award (a council request ended with `Council.EndRequest` included) |
| `U` council | The loot master's copy, to the group | Each time the loot master sets the council (`Council.Set`): the loot master always first, then the group members chosen; each member keeps the `since` they had on the council held when it leaves, and one added gets its `rev`. The last council set is remembered for the next raid and offered ticked for those still in the group (`Council.Remembered`). One lost in the queue to a `/reload` is sent again |
| `A` who wants it | The loot master's copy, to the group | For an open council request: `W` for each accepted Want it, `-` for a Pass after it, `H` for someone the loot master adds by hand (`Council.Add`) and `-` when it takes them off (`Council.Remove`), each with the person's class from the snapshot (empty when it has none), their reserve on the item, what they wear (from their Want it) and the item ids they've won this raid (the selected raid's awards, voided and practice ones left out, the latest 20). One lost in the queue to a `/reload`, or refused when the queue is full, is sent again |
| `T` tally | The loot master's copy, to the group | For each open council request, whenever what it would say differs from the tally sent last: when the request opens, after a counted vote changes, after an answer or a relay changes the counts or who wants it, after each `U` (built under that `U`), and when the group or who has the add-on changes. `council` is the `U` held; `passed` counts the group's Passes, `waiting` those with no answer who weren't added by hand, `noaddon` those of them whose add-on hasn't been heard (presence); `votes` the votes that count, in the council's order. It is built as it leaves, so only one per request waits in the queue, and one the queue lost to a `/reload` is sent again |
| `V` vote | A council member's copy, whispered to the loot master | When its player votes for someone who wants it, changes it or withdraws it (`Council.Vote`), with `council` the `U` that last added them; the loot master's own vote is counted on its copy and never sent. Whispered again after a `/reload` while its call is open and they are still on the council that vote was given under |
| `W` Want it | Any copy, whispered to the loot master | When its player answers Want it on an open council request (`Council.Want`), with the item links worn in the item's slot or slots; the loot master's own is applied on its copy and never sent. A Pass after it, or a Want it after a Pass, is the newer answer, and each is whispered again after a `/reload` while its call is open |
| `X` Pass | Any copy, whispered to the loot master | When its player passes on an open call that names them (anyone in the group for an open roll or a council request); the loot master's own Pass is applied on its copy and never sent |
| `C` catch-up request | Any copy in a group, whispered to the game-named loot master (never by the loot master's own copy, nor with master loot off or in practice mode) | At login or `/reload` in a group; on joining a group; when a chunked message from the loot master stays incomplete for 10 seconds; 10 seconds after it finds a session lacking a copy (a call or result with no listing, or fewer listings than the session's count) or an `E` whose digest differs from its own, once the loot master's messages have stopped for 10 seconds and it still differs. At most one every 30 seconds: a later reason waits for the 30 seconds to pass |
| Catch-up answer | The loot master's copy, to the group | On an accepted `C`, one answer at a time: each listed copy of its live sessions, its `B` and its newest `L` or `R`, unchanged (the `rev` it was last sent with); open calls first, then the rest newest session first; then an `E`. At most 50 of it wait in the queue at once. A `C` while one waits to start (in a boss fight it starts once the fight ends) is covered by it; one while it is being sent queues one more after it. The council's `U` held goes first, and an open council request's `A` and newest `T` held go after its `L` |
| `E` sessions summary | The loot master's copy, to the group | At the end of each catch-up answer, and every 2 minutes while it holds a live session; it names the council's `rev` (a member's copy that holds another council asks after the second look, like a digest that differs) |
| `P` presence | Every copy, members' and officers' (#243): to the group, and on `GUILD` when in a guild | Group: `P;1` 2 seconds after login or `/reload` while grouped and after joining a group; `P;0` after a random 2–5 seconds in answer to a group `P;1` (one answer covers every ask heard before it goes), at most one group `P` every 10 seconds. `GUILD`: `P;1` 10 seconds after login or `/reload`, not on joining a group; `P;0` after a random 5–30 seconds in answer to a `GUILD` `P;1`, at most one `GUILD` `P` every 60 seconds (kept through a `/reload`). Held through a boss fight like every message |

The loot master's own messages are applied to its own copy of the session as they leave, so a Pass is checked
against the call as sent, and an accepted Pass marks the player passed in the roll-off (a roll they make after it
still counts). Like the catch-up, the loot master's copy sends none of this in members' mode, in practice mode or
outside a guild run.

**Kept through `/reload` and logout** (#316; ADDON-SPEC 10.7, 10.14). Every copy saves the sessions it holds, the
answers and votes held on the loot master's copy, the newest `E` of each loot master, its player's Passes, Want its
and vote (each whispered again after a `/reload` or logout while its call is open, in case the queue lost it) and each stamp sequence's
last stamp in `BureaucracyForeverDB.session`; the loot master's copy also saves its own sessions and the
roll-offs of its held copies, with the rolls counted so far. A message it had queued but not sent goes after the
`/reload`. At login or `/reload` a copy ends every saved session whose owner isn't the game-named loot master (a
change it missed while away), its player's own included; one logged in out of a group starts with none. An `E`
ends the sessions of its loot master opened at or before it that it doesn't list, and a later `B` for one of them
is ignored.

**An interrupted roll-off.** When the loot master `/reload`s or logs out while a roll-off reads rolls, it carries
on afterwards with the rolls counted before, still reading rolls, and its call isn't sent again. Rolls made while
the add-on wasn't running were never read, so they may be missing: chat tells the loot master so, the roll-off's
result is marked interrupted, and the loot master may call it again, which starts it afresh.

## Transitions

- **A snapshot loaded mid-raid**: the first one switches the copy to officer mode; in a group it then sends `P;1`
  and its `H`, as on joining. Later ones send only their `H`.
- **The last snapshot removed mid-raid**: the copy switches to members' mode. What was queued to send, the
  messages being assembled and the roster are dropped, and it ignores sync messages from then on. Other officers'
  copies keep it in their roster until it leaves the group (no message says it stopped).
- **A raid's officer list changes** (its snapshot loaded again): from then on its messages are checked against
  the new list. A message still being assembled from someone no longer allowed is dropped instead of asked for
  again, and a queued whisper to someone no longer on the list (a `C`, `D`, `O`, `Q` or `H` for that raid, or a
  `P;0` or `S` when they are on no loaded raid's list) isn't sent; both are logged.
- **The loot master changes mid-raid** (or master loot is given to someone not on the list): checked when the loot
  method or the group changes and when a snapshot loads; the status follows, and each new non-officer loot master
  is logged.
- **Two loaded raids with different lists**: each `O`, `H` and `C` is checked against its own raid's list only;
  `P` and `S` by the rule above.
- **A council member removed while voting** (a newer `U` without them): a vote from them is refused, and one made
  under a council from before they were last added stays refused once they are put back; a copy no longer shows
  their votes from the newest `T`, and the loot master's copy sends a fresh `T` straight after that `U`. A member who
  leaves the group has their votes refused, and their counted vote dropped, until they rejoin and vote again.
- **The loot master changes, or master loot goes off** (ADDON-SPEC 10.10): every copy that sees it ends the previous
  loot master's sessions: their open calls close, their listings and results stay on show, and the answers held for
  them are dropped. The previous loot master's copy ends its own and sends nothing more for them; its copies still
  waiting for an award join a new session if it becomes loot master again. The new loot master doesn't take them
  over. Leaving the group forgets every session.
