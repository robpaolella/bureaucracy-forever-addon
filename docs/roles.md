# Roles: who sees, sends and accepts what

Every guild member can run the add-on (#206). This page is the rule for what each role's copy does with the
officers' hidden sync messages (`BFLOOT1`: `O`, `Q`, `H`, `C`, `D`, `P`, `S`), as ADDON-SPEC 10.2a sets it.
`Modules/Roles.lua` holds the mode, the officer check and the loot master; `Modules/Hub.lua` applies them.
The loot session's messages (`BFSESS1`) have their own rules, below; council voting (#225) adds its rows.

## The two modes

- **Officer mode**: the copy holds at least one loaded raid snapshot. Only officers can get one (the helper on an
  officer's key, or the site's officer-only Copy reserves).
- **Members' mode**: it holds none.

`Roles.Mode()` gives `"officer"` or `"member"`; nothing is saved, it is read from the loaded raids each time.

## Who is an officer

A raid's officers are its snapshot's `officers` list. The sender of a message is the name the game reports for it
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
| Council member | (The council tasks add this row: they vote; votes from a member taken off the council stop counting.) | | |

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

The council's kinds (`U`, `W`, `A`, `V`, `T`) add their rows with #225.

**What each copy sends** (#242; ADDON-SPEC 10.7). Only the game-named loot master's copy sends a session's own
messages, and only while it is in officer mode, in a guild run and out of practice mode: a loot master in members'
mode, or in practice mode, sends none, and a message still waiting when that changes is dropped unsent. A session
is the held copies of one corpse.

| Message | Sent by | When |
| --- | --- | --- |
| `B` drops | The loot master's copy, to the group | For each copy once it is held and waits for an award; again when its boss, its answer or its session's count of copies changes |
| `L` call | The loot master's copy, to the group | Each roll call and tie re-roll, as it is called in chat |
| `R` result | The loot master's copy, to the group | Each award, reassignment and undo of a listed copy; a result of none when a call ends without an award |
| `X` Pass | Any copy, whispered to the loot master | When its player passes on an open call that names them (anyone in the group for an open roll); the loot master's own Pass is applied on its copy and never sent |
| `C` catch-up request | Any copy in a group, whispered to the game-named loot master (never by the loot master's own copy, nor with master loot off or in practice mode) | At login or `/reload` in a group; on joining a group; when a chunked message from the loot master stays incomplete for 10 seconds; 10 seconds after it finds a session lacking a copy (a call or result with no listing, or fewer listings than the session's count) or an `E` whose digest differs from its own, once the loot master's messages have stopped for 10 seconds and it still differs. At most one every 30 seconds: a later reason waits for the 30 seconds to pass |
| Catch-up answer | The loot master's copy, to the group | On an accepted `C`, one answer at a time: each listed copy of its live sessions, its `B` and its newest `L` or `R`, unchanged (the `rev` it was last sent with); open calls first, then the rest newest session first; then an `E`. At most 50 of it wait in the queue at once. A `C` while one waits to start (in a boss fight it starts once the fight ends) is covered by it; one while it is being sent queues one more after it. (The council's `U`, `A` and `T` join it with #225.) |
| `E` sessions summary | The loot master's copy, to the group | At the end of each catch-up answer, and every 2 minutes while it holds a live session |
| `P` presence | Every copy, members' and officers' (#243): to the group, and on `GUILD` when in a guild | Group: `P;1` 2 seconds after login or `/reload` while grouped and after joining a group; `P;0` after a random 2–5 seconds in answer to a group `P;1` (one answer covers every ask heard before it goes), at most one group `P` every 10 seconds. `GUILD`: `P;1` 10 seconds after login or `/reload`, not on joining a group; `P;0` after a random 5–30 seconds in answer to a `GUILD` `P;1`, at most one `GUILD` `P` every 60 seconds (kept through a `/reload`). Held through a boss fight like every message |

The loot master's own messages are applied to its own copy of the session as they leave, so a Pass is checked
against the call as sent, and an accepted Pass marks the player passed in the roll-off (a roll they make after it
still counts). Like the catch-up, the loot master's copy sends none of this in members' mode, in practice mode or
outside a guild run.

**Kept through `/reload` and logout** (#316; ADDON-SPEC 10.7, 10.14). Every copy saves the sessions it holds, the
answers held on the loot master's copy, the newest `E` of each loot master, its player's Passes (each whispered
again after a `/reload` or logout while its call is open, in case the queue lost it) and each stamp sequence's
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
- **A council member removed while voting**: their new votes stop counting (the council tasks build this).
- **The loot master changes, or master loot goes off** (ADDON-SPEC 10.10): every copy that sees it ends the previous
  loot master's sessions: their open calls close, their listings and results stay on show, and the answers held for
  them are dropped. The previous loot master's copy ends its own and sends nothing more for them; its copies still
  waiting for an award join a new session if it becomes loot master again. The new loot master doesn't take them
  over. Leaving the group forgets every session.
