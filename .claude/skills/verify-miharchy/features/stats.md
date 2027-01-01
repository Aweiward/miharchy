# Statistics

The Statistics overlay (#451, Mihon's Stats screen): seven figures over History.

## Sub-features
- In library, Completed, Chapters read, Chapters downloaded, Tracked, Mean score, Read time. Counts cover library manga only; Read time sums every `history.read_duration`. "Counting" shows while it loads.
- `r` counts again; `Esc`, `Backspace`, `q` or `s` close it.
- Core's `stats.get` answers `{ libraryCount, completedCount, readCount, downloadCount, trackedCount, meanScore, readDuration }` (`meanScore` null with no score, `readDuration` ms). `Stats.js` formats them ("2d 3h 15m", "8.00" or "–").

## How to get to it (user POV)
History (`3`), then `s`. Or the palette's "Statistics" (`root.run("stats.open")`).

## Seeding varied state
The core seed plus read chapters (`chapter.update` with `isRead` and `lastPageRead`). Read time: `"readDurationDelta":480000` in the `chapter.update` body (ms, added to the chapter's), or `UPDATE history SET read_duration=480000` in `$RUN/core/data/core.db`. Tracked and mean score: a `manga_track` row (SKILL.md), score on the tracker's own scale (AniList 0–100: a score of 8 reads as "0.80"). Downloads: `download.enqueue`.

## Driving it with drive.sh
```js
[
 [3000, function() { root.run("view.history") }],
 [1500, function() { key("s") }],
 [2500, function() { log("stats", [stats.open, stats.phase, stats.line, stats.rows.map(function(r) { return [r.label, r.value] })]); grab("stats") }],
 [500, function() { key("r") }],
 [2000, function() { log("recount", stats.rows.map(function(r) { return r.value })); key("Esc") }],
 [500, function() { log("closed", [stats.open, root.view]); done() }]
]
```
Read back: `core.sh api stats.get '{}'` must match the logged values. Run on 2026-12-12 (4 library manga, 2 read chapters at 480000 ms each, one AniList track at score 8): `{"libraryCount":4,"completedCount":0,"readCount":2,"downloadCount":0,"trackedCount":1,"meanScore":0.8,"readDuration":1440000}` and the overlay showed 4, 0, 2, 0, 1, "0.80", "24m" (the `UPDATE` also set a third history row, from a page read without `isRead`: it counts in Read time, not in Chapters read).

## Gotchas
- The handle is `stats` (Main.qml), not `statsView`.
