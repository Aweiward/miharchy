# Report: ui/reader-zero-tax

The four targets are met on both surfaces. Every "after" number is a run of `fd0e745`, the last code commit, with a clean tree. Every "before" number is the product code of 20e2c71 (`baseline.md`). The window is 2752x1152 in headless sway.

- Start HEAD: 20e2c71. Last code commit: fd0e745. The commit with this report adds only files under `.claude/`.
- Nothing is pushed.

```
/home/ethos/Projects/miharchy                   24a453e [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work fd0e745 [ui/reader-zero-tax]
```

## Blank frames while a page decodes again

32 changes, 6 runs a surface, synthetic pages. Labels `rzt-b2-re-*` and `rzt-z-re-*`.

| surface | before | after |
| --- | --- | --- |
| native | 497 of 14847 | 0 of 14853 |
| QML | 751 of 14685 | 0 of 14687 |

- No saved frame is missing, and no frame is off its settled layout.
- Real pages, native, 3 runs (`rzt-z-real-ng`): the surface counts 0 blank frames in 14559. This run saves no pictures. Three of its changes (strip wider, strip narrower, strip levels) decoded nothing, so they prove nothing there. The synthetic run covers them.
- `redecode-native.png` shows frames during the re-decode and after the upload, before and after the change.
- The QML report also prints a surface count of 1395. That number counts frames where an `Image` says it is loading. The saved frames show a picture in all of them.

How it works: a slot keeps its last textures until every new tile in view is up. Then it swaps and frees them.

Limits:

- A page that was never loaded still needs its first load. When a wide page shrinks in the QML strip, such a page can take 2 to 6 frames to appear. 20e2c71 did the same or worse.
- A split can show a 1-pixel seam for about 3 frames.

## Filter VRAM

Peak MiB, median and range, 6 reps an arm. Labels `rzt-b-f-*` and `rzt-z-f-*`.

| | before, off | before, on | after, off | after, on |
| --- | --- | --- | --- | --- |
| QML paged | 198.4 | 248.6 | 208.3 (196.4 to 218.1) | 196.4 (196.4 to 198.4) |
| QML strip | 408.1 | 453.2 | 407.1 (404.1 to 408.1) | 408.1 (406.1 to 408.1) |
| native paged | 227.0 | 230.9 | 236.6 (225.1 to 236.9) | 231.9 (224.9 to 236.6) |
| native strip | 178.1 | 178.2 | 178.1 (176.1 to 198.4) | 176.1 (176.1 to 178.1) |

The jump was one offscreen layer the size of the view. The shader now reads each page's own texture, so that layer is gone. The lower "on" value for QML paged is not a gain from filters: the "off" arm moves between 196 and 218.

Pixel check (`rzt-z-look-*`): 0 failures. No sample is more than 1 of 255 from the expected color on either surface.

## Turn time and memory with filters

| | before, off | before, on | after, off | after, on |
| --- | --- | --- | --- | --- |
| QML paced p99, ms | 1.74 | 1.75 | 1.74 | 1.72 (p=0.20) |
| native paced p99, ms | 1.76 | 1.74 | 1.76 | 1.72 (p=0.26) |
| QML worst turn of the sweep, ms | 4.44 | 6.43 | 5.00 | 7.18 (p=0.26) |
| native worst turn of the sweep, ms | - | - | 1.20 | 1.01 (p=0.34) |
| QML window RSS, paged, MiB | 349.7 | 355.9 | 350.6 | 350.7 |
| native window RSS, paged, MiB | 334.8 | 331.9 | 336.4 | 332.7 |

One cost is left. The worst single frame of a QML strip scroll is 45.8 ms with filters on and 43.2 ms with them off (p<0.01). At 20e2c71 it was 41.6 on and 43.9 off. The strip's p99 is 6.07 ms on and 6.06 off, with 2 dropped frames in each arm. I did not find the cause.

## Page requests

One 40-page chapter, the real core route, a mock site that answers in 150 ms, 5 reps. Labels `rzt-b-net-*` and `rzt-z-net-*`.

| | native before | native after | QML before | QML after |
| --- | --- | --- | --- | --- |
| requested again, forward | 2 | 0 | 0 | 0 |
| requested again, 10 back | 10 | 0 | 8 | 0 |
| requested again, reopen | 5 | 0 | 4 | 0 |
| back turn p50, ms | 172.4 | 17.0 | 1.1 | 1.1 |
| back turn max, ms | 189.9 | 34.3 | 5.9 | 6.0 |
| reopen, ms | 189.9 | 36.8 | 195.6 | 40.3 |
| open, ms | 428.5 | 427.8 | 441.8 | 445.6 |
| window RSS max, MiB | 365.1 | 356.8 | 365.2 | 369.8 |
| VRAM max, MiB | 210.1 | 210.1 | 188.4 | 183.3 |
| core RSS max, MiB | 250.2 | 247.7 | 248.4 | 250.3 |

B01 and B03 were still open at 20e2c71. The "back" phase still shows 13 or 14 requests. Those are first requests for later pages, made by the background fill.

How it works: core keeps page files on disk, 512 MiB, least recently used out first. It fills outward from the page being read, one page at a time, and the reader's own request goes first. One chapter may use half the cap. The fill stops 30 s after the last page request.

Limits:

- The page list is in memory. After core restarts, a reopen asks for the list once.
- A source that signs its image URLs anew gives a new key, so the page is fetched again.
- Opening a chapter now downloads the rest of it, up to 256 MiB.
- Pages read in incognito mode also stay in this cache, in a folder only the user can read. I did not change that.
- Core starts about 25 ms later with 1500 files in the cache (953 to 964 ms against 931 to 945).

## Clickproof

Labels `rzt-z-cp-ng` and `rzt-z-cp-qml`. Both surfaces give the same counts.

| | native | QML |
| --- | --- | --- |
| records right | 3008 of 3008 | 3008 of 3008 |
| zoomed MENU records right (12 in each paged mode) | 36 of 36 | 36 of 36 |
| those records that fail when pass-through is broken | 36 of 36 | 36 of 36 |
| all records that fail in the broken build | 1045, all unarmed | 1045, all unarmed |
| webtoon armed control presses | 336 of 336 | 336 of 336 |
| webtoon with the HUD hidden | 36 of 36 | 36 of 36 |

- The layout x inversion matrix ran in paged-ltr, paged-rtl, paged-vertical and webtoon: 360 armed and 360 unarmed records in each paged mode, 336 and 336 in webtoon.
- Webtoon armed: 14 controls, 24 presses each.
- Grok's old finding 1 is closed. A zoomed MENU click must now hide the HUD and fire no control.

## Native gate

`rzt-z-ng`, 5 reps: 0 hard failures. 10 close lines in the first pass and 9 after the rerun, against 10 at 20e2c71. The gate still exits 1, as it did at 20e2c71, because close lines remain.

| close line | 20e2c71 | fd0e745 | rerun |
| --- | --- | --- | --- |
| coldstart-2000w rows, median > 560 | 616 | 618 | 610 |
| coldstart-2000w rows, 5 of 5 reps > 585 | yes | yes | yes |
| coldstart-5000w covers, median > 1150 | 1205 | 1205 | 1214 |
| coldstart-5000w covers, reps > 1200 | 4 of 5 | 5 of 5 | 5 of 5 |
| coldstart-5000w rows, median > 800 | 942 | 947 | 950 |
| coldstart-5000w rows, 5 of 5 reps > 845 | yes | yes | yes |
| paged-ltr-2000w paced p99 > 1.5 | 1.74 | 1.78 | 1.78 |
| paged-rtl-2000w paced p99 > 1.5 | 1.77 | 1.72 | 1.74 |
| paged-vertical-2000w paced p99 > 1.5 | 1.80 | 1.72 | 1.73 |
| opentrace-ltr-2000w shown, median > 60 | 50, not close | 68 | 50, clean |
| paged-ltr-2000 core RSS | close | clean | not rerun |

The open-time line is new, so I checked it. Opens have a slow mode near 70 ms, where the page list arrives about 20 ms late. The baseline gate shows it in 9 of 68 opens, the final gate in 8 of 68. The first pass drew it in 3 of 6 left-to-right opens. Another 31 opens on fd0e745 (`rzt-z-open30-ng`) give a median of 50 ms, with 3 over 60.

## Open, cold start, tests

| | before | after |
| --- | --- | --- |
| QML cold start, 2000 titles, rows, ms | 611 (608 to 617) | 618 (609 to 621) |
| QML cold start, covers, ms | 890 (881 to 893) | 893 (878 to 904) |
| QML open to a page shown, paged-ltr, ms | 62 (62 to 64) | 65 (62 to 66) |
| window tests | 1121 of 1121 | 1121 of 1121 |
| `lint:qml` warnings | 136 | 136 |

The ranges overlap, but QML rows and QML open both moved up, by 7 and 3 ms. Five reps cannot tell a cost that small from noise.

## Review

Grok read `304b612` (`review-grok.md`, 11 findings). Its fixes are in f0fec7f and fd0e745.

Fixed:

- 5: the fill asked again for a page it cannot keep. While fixing this I found that the fill also forgot its size budget when it restarted.
- 7: the blank-frame report passed on missing pictures and on a wrong layout.
- 8: the request report never failed.
- 9: the clickproof had no webtoon records with the HUD hidden, and a missing control did not fail it.
- 10: `stats()` did not count the old textures.

Rejected:

- 1, a leaked `PageLook`: disproved by a run. The number of `PageLook` items equals the number of live pages at 9 scroll stops.
- 2, a hole when a change lands during a page's first load: real, but that part of the page was already blank. It is a first load, not a re-decode.
- 3, an old picture that never leaves: this needs a cut worker that never returns, and nothing shows that happening.
- 4, a cut GIF or AVIF kept as whole: okhttp throws when a body is shorter than its declared length, and FF D9 cannot occur inside JPEG image data. A server that declares no length could still get past this for GIF, AVIF and JXL.
- 6, a page evicted while it is read: it costs one request, only at the cap.
- 11, levels before or after the texture filter: the pixel check has 0 failures.

Blast radius: the filter shader draws nothing under Qt's software renderer, so a filtered page there now shows plain (304b612). At 20e2c71 it was empty. A split or rotated wide page in the strip is still empty there.

There was no advisor tool in this session, so grok's review is the only second opinion.

## Taste calls for Kevin

1. Disk cache: 512 MiB, least recently used, no age limit. Mihon keeps 100 MiB. Also decide if incognito pages may stay in it, and if a chapter may fill in the background without a setting.
2. Brightness above normal is still multiplicative. Additive or gamma is the other choice.
3. The `s` settings panel is still one list. Mihon uses tabs.
