# Lifecycle lane (section 4), condensed by the parent from the lane's hand-back

The lane could not write its file. Its full text is in the session transcript (agent ab18201a983ed02c0). Files here: `viewrefs.py` (the lever), `probe.js` (draft bench step, a probe ladder), `libreturn.js` (draft bench step, the return to the library). Marks: [M] measured, [I] inferred, [G] guess. The lever's counts are parent-checked; the rest is not.

## Summary

1. `Main.qml` creates 19 views at window start (`Main.qml:848-1238`). None uses a `Loader`; each hides with `visible` or `open`. [I]
2. The lever counts 207 references in window code, all unguarded: 149 in `Main.qml` (18 on line 51, which passes every view to `Overlays.top`) and 58 in `Overlays.js`. The bench and verify drivers add 61. [M, parent ran it]
3. `libraryView` has 24 references. Two run on every key, page turns included: `Main.qml:527` (`.keyed(id)`) and the `overlay` binding through `Overlays.js:62-97`.
4. The library grid stays visible and alive under the reader: `LibraryView.visible` does not read `reader.open` (`Main.qml:851`). It holds about 100 to 150 delegates and 18 to 27 MiB of decoded covers. [I]
5. The library unload frees about 25 to 40 MiB of window RSS and at most about 5 MiB of VRAM. The covers sit in the 32 MiB scene graph atlas, which stays allocated. [I, VRAM from lane gcp +4.7 MiB n=1]
6. No measurement splits the 167 MiB gap between the product (366.5 MiB) and the native demo (199.6 MiB). Phase 2's claim that the library explains it is inferred. The demo also lacks the 18 other views, the JS modules and `root.connection`.
7. VRAM 91 MiB is an empty window. Any shown page adds 26 MiB (QML) or 50 MiB (native) plus the 54 MiB scene, so 91 cannot be reached while a page shows. [M, gcp]

## Designs

Data shape: core (persists) -> `root.connection` (window lifetime, `Main.qml:41`) -> library state (`library`, `was`, editing, field text, scroll `contentY`) -> the view (rebuildable: GridView, delegates, Covers, pixmaps, RowModel rows).

| | A: Loader around LibraryView, state hoisted | B: view stays; grid and list drop delegates and rows | C: covers only |
|---|---|---|---|
| change | Loader inactive while reading; hoist state; guard 12 Main sites and `Overlays.js` | a `live` property (`!reader.open`, deferred); `grid.model: live && !listed ? rows : []`; `rows.items: live ? manga : []`; save and restore `contentY` | `url: live ? ... : ""` in `Cover` |
| frees RSS | 30 to 50 MiB [I/G] | 25 to 40 MiB [I/G] | 18 to 27 MiB [I] |
| frees VRAM | 5 MiB at most | same | same |
| return rows | 120 to 160 ms [I] | 80 to 100 ms [I] | about 0 |
| return covers | 150 to 400 ms after rows [I/G] | same | same |
| guard work | 24 references, 2 hot | 0 outside the view | 0 |
| diff | 80 to 150 lines | 15 to 25 lines | 6 to 10 lines |

Today's return to the library takes about 1 frame, because nothing is unloaded.

## Recommendation: probe before building

Run a bench-only probe ladder that frees one thing at a time under the reader: p0 reading, p1 no covers, p2 hidden, p3 no cells, p4 no rows, p5 no data (`connection` emptied), p6 `QQuickWindow.releaseResources()`.

Rules fixed in advance ("freed" = drop in the median window RSS of the rung's phase, then the median over reps):
- Build B if p0 - p4 is at least 20 MiB in the base or the `dirty_decay_ms:0` arm.
- Build C instead if p0 - p1 is at least 80% of p0 - p4.
- Build nothing on the library if p0 - p4 is under 10 MiB even with `MALLOC_CONF=dirty_decay_ms:0,muzzy_decay_ms:0`.
- If p6 frees at least 20 MiB of VRAM, propose `releaseResources` while reading as its own lever.
- Stub experiment (s5c3's `stubviews.py`, 14 views stubbed): if it reads at least 30 MiB under the real window at p0, the other views go on the list for design A, with `viewrefs.py --lazy <ids>` as the checklist.

Design B ships only if: return rows median <= 521 ms and covers <= 837 ms (worst <= 544 and <= 870); state unchanged in 5 of 5 reps; reading-phase window RSS drops at least 15 MiB on both fixtures; the gate passes with no key changed.

## Reading progress

A page turn restarts a 1 s `saveTimer` (`ReaderView.qml:518-523`, `880-884`). `close()` saves before `reader = null` and before `closed(id)` (365-378). Core commits in one transaction on the writer with WAL (`Library.kt:139-160`, `Database.kt:27`). The unload is not between a turn and its save. The rebuild on close is the risk: a synchronous rebuild of 80 to 160 ms in the same turn as `Session.send` holds the save's bytes back. Rule: rebuild through `Qt.callLater` or on the save's reply. Prove it: `kill -9` the window 50 ms after Esc, then read `chapter.list` back.

## The lever

`viewrefs.py <window dir> [--ids a,b] [--lazy a,b] [--extra path ...] [--summary] [--self-test]`. Exit 1 when an unguarded reference names a `--lazy` id. It strips comments and strings, skips each view's own block, follows the keys `Main.qml` passes to modules. It cannot see dynamic lookups (`B.all(libraryView, ...)`), command-id strings routed by `run(id)`, closures that capture a view, and its guard heuristic can be wrong in two cases. A JS port of about 60 lines in `window/tests/qml.test.js` fits the repo when the first lazy view lands, because `.claude/` is left out of `stable`.

## Memory profile plan

Window: `/proc/<pid>/smaps` grouped by mapping at each rung; jemalloc stats; `QV4_MM_STATS=1` with `gc()` first; `QSG_INFO=1` and the atlas size arm (`QSG_ATLAS_WIDTH/HEIGHT=1024`); `fdinfo` `drm-memory-*`. Core: `jcmd GC.heap_info`, `GC.class_histogram`, `-XX:NativeMemoryTracking=summary`, one heap dump in a profile rep. Profile labels are never timed.

## Experiments (5 reps each, labels `p3-lc-*`)

1. Covers-by-path on the phase 3 base: `coldstart 2000w` on P3 and on P3 plus `1307c5f` and `88369bc`. It read +31 MiB VRAM at coldstart in phase 2; check whether that is a tree effect.
2. The probe ladder on P3, on P3 with covers-by-path, and with `MALLOC_CONF=dirty_decay_ms:0,muzzy_decay_ms:0`.
3. The 14-view stub against the real window, QML arm.
4. `libreturn` today (baseline) with and without covers-by-path.
5. Design B: `libreturn`, `paged 2000w` and `paged 2000`, then the gate.
6. Profile reps.
