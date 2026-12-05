# After: perf/instant-reader against base-v2

Before is base-v2 (61a02ae) on the 2000 and 5000 fixtures. After is HEAD 8ea79af's gate run (`gate-final`) on the
same libraries with grid files made (2000w, 5000w): base never reads grid files, so its numbers hold for both.
Medians of 5 reps (min-max). Covers by path is the `perf/covers-by-path` branch, an ADR 0010 amendment.

| metric | size | base-v2 (61a02ae) | after (HEAD) | covers by path |
|---|---|---|---|---|
| cold start, rows on screen (ms) | 2000 | 837 (833-841) | 800 (798-815) | 749 (739-761) |
| cold start, rows on screen (ms) | 5000 | 1412 (1394-1414) | 1102 (1101-1115) | n/a |
| cold start, covers in view (ms) | 2000 | 3334 (3331-3340) | 1037 (1029-1040) | 1009 (993-1022) |
| cold start, covers in view (ms) | 5000 | 3800 (3797-3828) | 1324 (1322-1336) | n/a |
| library scroll, frame p99 (ms) | 2000 | 403 (375-508) | 10 (9-10) | 7 |
| library scroll, frame p99 (ms) | 5000 | 436 (419-498) | 10 (10-11) | 7 |
| library scroll, dropped frames | 2000 | 101 (88-107) | 17 (11-17) | 2 (1-3) |
| library scroll, dropped frames | 5000 | 110 (106-116) | 24 (23-25) | 3 (2-4) |
| library scroll, window RSS max (MB) | 2000 | 3158 (3025-3351) | 422 (420-424) | 298 (298-300) |
| library scroll, window RSS max (MB) | 5000 | 3283 (3138-3373) | 567 (565-574) | 375 (375-377) |
| chapter open to first page, paged ltr (ms) | 2000 | 373 (183-754) | 102 (76-116) |  |
| chapter open to first page, webtoon (ms) | 2000 | 88 (84-297) | 81 (80-82) |  |
| page turn to shown, paced p99 ltr/rtl/vertical (ms) | 2000 | 3 (2-5) / 2 (2-3) / 2 (2-5) | 110 (3-685) / 3 (2-10) / 2 (2-499) |  |
| frame p99 around a turn, ltr/rtl/vertical (ms) | 2000 | 14 (13-17) / 13 (13-15) / 13 (13-14) | 14 (12-16) / 13 (13-14) / 14 (13-14) |  |
| webtoon scroll, frame p99 (ms) | 2000 | 7 | 7 |  |
| webtoon scroll, dropped frames | 2000 | 3 (3-5) | 6 (2-6) |  |
| reading 200 pages, window RSS max (MB) | 2000 | 546 (535-550) | 373 (368-380) |  |
| reading 200 pages, window RSS median (MB) | 2000 | 503 (497-505) | 356 (354-358) |  |
| reading 200 pages, VRAM max (MB) | 2000 | 200 (194-202) | 198 (196-199) |  |
| reading 200 pages, core RSS max (MB) | 2000 | 327 (318-354) | 222 (215-226) |  |
| reading the webtoon, window RSS max (MB) | 2000 | 888 (879-930) | 860 (618-879) |  |
| Updates at 2,000 manga (ms) | 2000 | 10042 (7736-13276) | 753 (748-759) |  |

More rows, each from its own runs:

| metric | before | after | runs |
|---|---|---|---|
| cold start with core's list not cached, rows / covers (ms) | 1,004 / 3,521 | 1,000 / 1,332 | coldmiss-base, coldmiss |
| first frame of the window, 2000 (ms) | 474 | 803 | coldtrace (af398e5 era) |
| chapter transition, three downloaded chapters (ms) | 102 (preload off) | 60 | transition-2000n, gate-final |
| reopen a source chapter, MangaDex (ms) | 614 | 172 | source |
| Up next at 2,000 manga | core out of heap after 14 s | 606 entries in 9.6 s (window) | upnext |
| page turn stalls (turn 4, since about 10:00) | none in morning runs | 59-1,154 ms in 2-5 of 5 reps, also on 1ce7ba9 and with no scan | t4-ctrl, t4-plain, gate-final |
| core install / jars | 39.8 MB / 49 | 39.9 MB / 49 | build/install |
| window QML and JS files / lines | 68 / 20,315 | 68 / 20,426 | git ls-files |

Stack arms: the smallest paged reader on each stack, the same 200 pages and turn schedule, 5 reps.

| arm | first page (ms) | paced turn p99 (ms) | RSS max (MB) | PSS max (MB) | VRAM (MB) |
|---|---|---|---|---|---|
| Quickshell QML, pages at DPR 2 | 264 | 3 | 263 | 184 | 235 |
| Quickshell QML, pages at 1.25x | 221 | 2 | 221 | 142 | 178 |
| plain Qt qml6, pages at DPR 2 | 237 | 4 | 320 | 244 | 235 |
| native C + SDL3 + libturbojpeg | 60 | 1 | 139 | 92 | 98 |
| full Miharchy window (HEAD), reading | 102 open | 3 | 373 | | 198 |
