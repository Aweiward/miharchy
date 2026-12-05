# After: perf/instant-reader against base-v2

All runs use the synced harness (ca7f193). Before is base-v2 (61a02ae) on the 2000 and 5000 fixtures. After is HEAD's
gate run (`gate-synced`, ca7f193, gate exit 0) on the same libraries with grid files made (2000w, 5000w), which is
the steady state after a first start: base never reads grid files. First start is HEAD on the plain fixtures, before
core has made a grid file (`head-first`). Covers by path is the `perf/covers-by-path` branch, an ADR 0010 amendment,
measured at 09:42 before the harness fix. Medians of 5 reps (min-max).

| metric | size | base-v2 (61a02ae) | after (HEAD) | HEAD, first start | covers by path |
|---|---|---|---|---|---|
| cold start, rows on screen (ms) | 2000 | 862 (851-919) | 804 (789-815) | 694 (692-731) | 749 (739-761) |
| cold start, rows on screen (ms) | 5000 | 1424 (1418-1432) | 1110 (1102-1123) |  | n/a |
| cold start, covers in view (ms) | 2000 | 3392 (3361-3516) | 1037 (1025-1041) | 3047 (3021-3067) | 1009 (993-1022) |
| cold start, covers in view (ms) | 5000 | 3849 (3816-3856) | 1332 (1330-1338) |  | n/a |
| library scroll, frame p99 (ms) | 2000 | 429 (393-484) | 10 (9-10) | 7 | 7 |
| library scroll, frame p99 (ms) | 5000 | 440 (405-465) | 10 (10-11) |  | 7 |
| library scroll, frames drawn in 10 s (1,650 at 165 Hz) | 2000 | 238 (231-242) | 1651 | 1651 | 1651 (1650-1651) |
| library scroll, frames drawn in 10 s (1,650 at 165 Hz) | 5000 | 255 (242-256) | 1651 |  | 1651 |
| library scroll, blank cover samples | 2000 | 17 (17-18) | 0 | 98 (98-99) | 0 |
| library scroll, blank cover samples | 5000 | 17 (16-18) | 0 |  | 0 |
| library scroll, window RSS max (MB) | 2000 | 3222 (2871-3255) | 423 (415-425) | 320 (315-321) | 298 (298-300) |
| library scroll, window RSS max (MB) | 5000 | 3403 (3332-3439) | 564 (561-570) |  | 375 (375-377) |
| chapter open to first page, paged ltr (ms) | 2000 | 201 (183-221) | 97 (74-158) | 352 (338-369) |  |
| chapter open to first page, webtoon (ms) | 2000 | 85 (84-126) | 80 (79-84) | 346 (318-359) |  |
| page turn to shown, paced p99 ltr/rtl/vertical (ms) | 2000 | 4 (2-10) / 3 (2-8) / 2 (2-11) | 2 (2-4) / 2 (2-4) / 2 (2-7) | 2 (2-6) / n/a / n/a |  |
| frame p99 around a turn, ltr/rtl/vertical (ms) | 2000 | 13 (13-16) / 15 (13-19) / 13 | 14 (13-15) / 13 (13-14) / 14 (13-17) | 14 (13-14) / n/a / n/a |  |
| webtoon scroll, frame p99 (ms) | 2000 | 7 | 7 | 7 |  |
| webtoon scroll, dropped frames | 2000 | 4 (3-5) | 3 (2-3) | 3 |  |
| webtoon scroll, blank samples | 2000 | 0 | 0 | 0 |  |
| reading 200 pages, window RSS max (MB) | 2000 | 543 (540-548) | 378 (370-378) | 372 (364-381) |  |
| reading 200 pages, window RSS median (MB) | 2000 | 504 (502-508) | 355 (353-359) | 355 (351-357) |  |
| reading 200 pages, VRAM max (MB) | 2000 | 200 (194-216) | 196 (196-214) | 200 (195-218) |  |
| reading 200 pages, core RSS max (MB) | 2000 | 321 (309-345) | 221 (216-233) | 487 (478-505) |  |
| reading the webtoon, window RSS max (MB) | 2000 | 897 (860-915) | 617 (615-622) | 582 (575-586) |  |
| Updates at 2,000 manga (ms) | 2000 | 11686 (6802-15960) | 755 (751-756) | 961 (937-980) |  |
| Updates at 2,000 manga, rows | 2000 | 0 | 5498 | 5498 |  |

Base's Updates at 2,000 manga ends in an error in 5 of 5 reps (core out of heap), so its time is time to failure.

## The six targets

| target | goal | HEAD, steady state | status | what caps it |
|---|---|---|---|---|
| page turn | next page decoded and on the GPU, input to pixel under 16 ms, no spinner | paced p99 2 ms in ltr, rtl and vertical; worst turn 7 ms in 15 reps | met on the bench | The stack's floor: arm A (Quickshell alone) shows 3 ms. A page reply waits behind any commit on core's one database thread: before ca7f193 a 3 s commit held pages 4-7. |
| cold start | interactive library under 300 ms | rows on screen 804 ms (2000), 1,110 ms (5000) | not met | Quickshell compiles 68 QML and JS files each launch, and the first frame comes at 803 ms. An empty Quickshell window draws at 113-115 ms: a floor for this stack, not a proven ceiling for this window. |
| library | 5,000 entries at refresh rate, p99 under 8 ms | 1,651 of 1,650 frames in 10 s; p99 10 ms | frame rate met, p99 not met | Delegates and cover decodes on the GUI thread. Covers by path reaches 7 ms, on older code and the old harness. |
| chapter open | under 100 ms from cache, under 1 s cold from source | paged ltr 97 ms (74-158), webtoon 80 ms (79-84); from source 956 ms (879-1,186), reopen 172 ms | median met from cache, worst rep not; source at the edge | Reader setup, one chapter call, then the first fetch and decode at DPR 2. The source open waits on MangaDex: base takes 961 ms. |
| memory | 10x less than base while reading 200 pages | 378 MB max against 543 MB: 1.4x less | not met | 10x is 54 MB. The smallest arm (C, SDL3, turbojpeg) reads the same pages in 139 MB RSS, 92 MB PSS. No arm reaches 54 MB. |
| code | half the files, no behavior lost | 68 files, 20,315 -> 20,426 lines | not attempted | |

## First start

On the first start after this branch lands, core has no grid files yet. It makes them in the background, two at a
time, whenever no request has run for a second: 1,911 files took 2 min 41 s on an idle core (the lib-2000w build).
Until then the grid shows blank covers while it scrolls (98 of 99 samples), a chapter opens in about 350 ms instead of
about 90-200 ms, core holds 487 MB while reading, and Updates takes longer (226 manga: 658 ms, against 163 ms before
1ce7ba9 and 892 ms on base). After that the after column holds; Updates at 226 with grid files is not measured, as no
lib-226w fixture exists.

## More rows

| metric | before | after | runs |
|---|---|---|---|
| open to first page drawn, trace, ltr / webtoon (ms) | | 105 / 93 | gate-synced opentrace |
| chapter transition, three downloaded chapters (ms) | 102 (preload off) | 67, next chapter ready and ahead in 5 of 5 | nopreload8, gate-synced |
| Updates at 226 manga, first start (ms) | 892 (base, same harness) | 658; dd3cc91 163, 1ce7ba9 about 690 | upd226-synced(-base), upd-<rev> |
| Updates at 2,000 manga, first start / with grid files (ms) | error | 961 / 755 | head-first, gate-synced |
| cold start with core's list not cached, rows / covers (ms) | 1,004 / 3,521 | 1,000 / 1,332 | coldmiss-base, coldmiss (old harness) |
| window first frame, 2000 (ms) | 474 | 803 | coldtrace (old harness) |
| reopen a source chapter, MangaDex (ms) | 614 | 172 | source (old harness) |
| Up next at 2,000 manga | core out of heap after 14 s | 606 entries in 9.6 s, in the window | upnext (old harness) |
| core install / jars | 39.8 MB / 49 | 39.9 MB / 49 | build/install |
| window QML and JS files / lines | 68 / 20,315 | 68 / 20,426 | git ls-files |

## Stack arms

The smallest paged reader on each stack: the same 200 pages and turn schedule, 5 reps, before the harness fix (no core,
so no fsync). The native arm decodes each page to the window's 1,280 px height with turbojpeg's DCT scaling; the QML
arms decode at DPR 2, about 2,000 px. The 1.25x arm shows what that difference costs on Quickshell: 42 MB of RSS.

| arm | first page (ms) | paced turn p99 (ms) | RSS max (MB) | PSS max (MB) | VRAM (MB) |
|---|---|---|---|---|---|
| Quickshell QML, pages at DPR 2 | 264 | 3 | 263 | 184 | 235 |
| Quickshell QML, pages at 1.25x | 221 | 2 | 221 | 142 | 178 |
| plain Qt qml6, pages at DPR 2 | 237 | 4 | 320 | 244 | 235 |
| native C + SDL3 + libturbojpeg | 60 | 1 | 139 | 92 | 98 |
| the Miharchy window (HEAD), reading | 97 open | 2 | 378 | | 196 |

## What limits each number now

| number | limit, and the evidence |
|---|---|
| cold start, rows | Quickshell compiles the window's 68 QML and JS files on every launch. An empty Quickshell window takes 113-115 ms to its first frame (stack arm A). The window's first frame now comes at 803 ms, after the library list, because fd49064 answers the list from memory before the first paint. |
| covers in view | Each cover goes XHR, then a tmpfs file, then an Image decode (ADR 0010). Reading core's grid file by its path (perf/covers-by-path) skips the XHR and the copy. |
| library scroll p99 | Delegates and cover decodes on the GUI thread at 165 Hz (6.1 ms a frame). The covers-by-path branch reaches 7 ms. |
| page turn p99 | At the stack's floor. Stack arm A (Quickshell, nothing else) shows 3 ms, the window shows 2 ms. Core serves pages from the same single database thread that commits progress, so a slow commit holds every page reply. |
| chapter open | Reader setup, one core call for the chapter, then the first page's fetch and decode at DPR 2. |
| reading RSS | Qt and Quickshell take 140 MB empty. Six decoded slots at DPR 2 take most of the rest: arm A at 1.25x uses 43 MB less than at DPR 2. |
| core RSS | The JVM at -Xmx256m. |
| Updates, Up next | Updates asks core once (753 ms). Up next ranks in the window over 16 chapter.list batches (9.6 s at 2,000 manga): the ranking belongs in core. |

## The harness fix (ca7f193)

From about 10:15 on the run day, turn 4 stalled for 59-1,154 ms and the webtoon showed blank samples. The cause was the bench's own copy. Each run hard-links about 4,000 fixture files, and by the afternoon each inode carried about 450 links from the day's runs. Core's first fsync, in the reader's first progress save, paid to commit them: 1.5 s of CPU in COMMIT, then btrfs_sync_log. Core's one database thread held every page reply behind that save. bench.sh now syncs the copy before core starts. The main table comes from runs after that fix, except the covers-by-path column (09:42, before the stall began). The More rows table names the runs from before it.

Under the old harness, base and dd3cc91 did not stall and every tree from 2602fdd on did. The fix removed the
condition, not the difference: dd3cc91's database thread stayed idle through the same turns, its cover route writes
nothing to the database, and why the newer trees paid the flush inside the measured turns is not pinned.
