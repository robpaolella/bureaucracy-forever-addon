# 372 — Dungeon rehearsal

## Ask
Prepare a short, one-page checklist for Robert, Run, Feral, Goj and Mat Fraser to rehearse the 2.0.0 release candidate in Hall of Thanes on the live site tonight, before the 2026-12-15 guild raid.

## Starting point
The 2.0.0 draft release and the full-raid checklist already exist. The production helper API answered its unauthenticated probe with the expected `401 bad-key`, proving the feature gate is on; production templates and their data remain visible only to a signed-in officer. Hall of Thanes is a recorded WoW Forever dungeon (instance 3065, four bosses and 13 listed items), but this task does not newly verify its live loot table.

## Done means
- `checklist.html` gives Robert a short, usable sequence with an expected result for each step.
- It covers every raid-test item a five-player dungeon can exercise, once.
- It warns about the unavoidable production Discord raid post and directs Robert to preserve real records by using Undo, not deletion.
- The readiness evidence and any gaps are recorded on issue #372.
