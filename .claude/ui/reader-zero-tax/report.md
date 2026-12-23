# Report: ui/reader-zero-tax

Blank frames, page requests and filter VRAM meet their targets on both surfaces, and the clickproof passes. One extra check of mine fails: see "A jump on a tall page". Every "after" number is a run of `7f103b2` with a clean tree. The last product change is b9764d9. Every "before" number is the product code of 20e2c71 (`baseline.md`). The window is 2752x1152 in headless sway.

- Start HEAD: 20e2c71. Final runs: 7f103b2. The commit with this report changes only files under `.claude/`.
- Nothing is pushed.

```
/home/ethos/Projects/miharchy                   24a453e [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work 7f103b2 [ui/reader-zero-tax]
```

## Blank frames while a page decodes again

32 changes, 6 runs a surface, synthetic pages. Labels `rzt-b2-re-*` and `rzt-y-re-*`.

| surface | before | after |
| --- | --- | --- |
| native | 497 of 14847 | 0 of 14841 |
| QML | 751 of 14685 | 0 of 14675 |

- No saved frame is missing, and no frame is off its settled layout.
- Real pages, native, 3 runs (`rzt-y-real-ng`): the surface counts 0 blank frames in 14560. This run saves no pictures. Only 6 of its 24 changes decoded a page again: strip crop, zoom in, zoom reset, fit screen, paged crop and uncrop. The other 18 prove nothing there, and the report script exits 1 for that reason. The synthetic run covers them.
- `redecode-native.png` shows frames during the re-decode and after the upload, before and after the change.
- The QML report also prints a surface count of 1650, tall page included. That number counts frames where an `Image` says it is loading. The saved frames show a picture in all of them.

### A jump on a tall page

Grok's second review found this case. My first pages were all shorter than the view, so the proof could not show it.

On native, a tall page is cut into slabs, and slabs far from the view are dropped. While the page decoded again, no slab was cut. A jump back to a dropped slab then stayed blank until the new decode was up. b9764d9 cuts those slabs from the last decode, which is still in memory.

Blank frames after a jump of 7 view heights:

| | fd0e745, 3 runs | 7f103b2, 6 runs |
| --- | --- | --- |
| native, jump alone | 4 | 4 |
| native, jump during a levels change | 69 | 4 to 5 |
| native, jump during a width change | 34 to 35 | 5 to 6 |
| QML, all three | not measured | 0 |

- The 4 frames of the jump alone are the wait for a cut and an upload. That is not a re-decode, and this branch does not change it.
- A width change adds 1 frame, and 2 in one run of six. My check allows 1, so `redecode-report.py rzt-y-re-ng` exits 1. I did not loosen the check, and I did not find where that frame goes.
- I did not run the tall page on 20e2c71.

How it works: a slot keeps its last textures until every new tile in view is up. Then it swaps and frees them.

Limits:

- A page that was never loaded still needs its first load. When a wide page shrinks in the QML strip, such a page can take 2 to 6 frames to appear. 20e2c71 did the same or worse.
- A split can show a 1-pixel seam for about 3 frames.

## Filter VRAM

Peak MiB, median and range, 6 reps an arm. Labels `rzt-b-f-*` and `rzt-y-f-*`.

| | before, off | before, on | after, off | after, on |
| --- | --- | --- | --- | --- |
| QML paged | 198.4 | 248.6 | 201.7 (196.4 to 213.0) | 198.4 (197.8 to 207.0) |
| QML strip | 408.1 | 453.2 | 408.1 (408.1 to 424.3) | 407.1 (404.1 to 408.1) |
| native paged | 227.0 | 230.9 | 235.6 (225.1 to 236.9) | 235.6 (225.1 to 236.9) |
| native strip | 178.1 | 178.2 | 177.1 (176.1 to 178.1) | 178.1 (176.1 to 178.2) |

The jump was one offscreen layer the size of the view. The shader now reads each page's own texture, so that layer is gone. No off and on pair differs beyond noise (p is 0.15 or more in all four).

Pixel check (`rzt-y-look-*`): 0 failures. No sample is more than 1 of 255 from the expected color on either surface.

## Turn time and memory with filters

| | before, off | before, on | after, off | after, on |
| --- | --- | --- | --- | --- |
| QML paced p99, ms | 1.74 | 1.75 | 1.69 (1.68 to 1.76) | 1.84 (1.65 to 2.72) (p=0.34) |
| native paced p99, ms | 1.76 | 1.74 | 1.78 (1.66 to 1.98) | 1.73 (1.66 to 2.28) (p=0.52) |
| QML worst turn of the sweep, ms | 4.44 | 6.43 | 5.07 | 4.57 (p=0.52) |
| native worst turn of the sweep, ms | - | - | 0.80 | 1.89 (p=0.42) |
| QML window RSS, paged, MiB | 349.7 | 355.9 | 352.1 | 355.1 |
| native window RSS, paged, MiB | 334.8 | 331.9 | 334.8 | 334.6 |

One cost is left. The worst single frame of a QML strip scroll is 46.5 ms with filters on and 43.7 ms with them off (p<0.01). The run on fd0e745 showed the same: 45.8 and 43.2. At 20e2c71 it was 41.6 on and 43.9 off. The strip's p99 is 6.06 ms on and 6.05 off, with 2 dropped frames in each arm. I did not find the cause.

## Page requests

One 40-page chapter, the real core route, a mock site that answers in 150 ms, 5 reps. Labels `rzt-b-net-*` and `rzt-y-net-*`.

| | native before | native after | QML before | QML after |
| --- | --- | --- | --- | --- |
| requested again, forward | 2 | 0 | 0 | 0 |
| requested again, 10 back | 10 | 0 | 8 | 0 |
| requested again, reopen | 5 | 0 | 4 | 0 |
| back turn p50, ms | 172.4 | 16.8 | 1.1 | 1.1 |
| back turn max, ms | 189.9 | 34.4 | 5.9 | 6.0 |
| reopen, ms | 189.9 | 36.5 | 195.6 | 40.8 |
| open, ms | 428.5 | 429.9 | 441.8 | 446.9 |
| window RSS max, MiB | 365.1 | 359.7 | 365.2 | 365.4 |
| VRAM max, MiB | 210.1 | 210.1 | 188.4 | 183.3 |
| core RSS max, MiB | 250.2 | 246.4 | 248.4 | 251.9 |

B01 and B03 were still open at 20e2c71. The "back" phase still shows 13 or 14 requests. Those are first requests for later pages, made by the background fill.

How it works: core keeps page files on disk, 512 MiB, least recently used out first. It fills outward from the page being read, one page at a time, and the reader's own request goes first. One chapter may use half the cap. The fill stops 30 s after the last page request.

Limits:

- The page list is in memory. After core restarts, a reopen asks for the list once.
- A source that signs its image URLs anew gives a new key, so the page is fetched again.
- Opening a chapter now downloads the rest of it, up to 256 MiB.
- Pages read in incognito mode also stay in this cache, in a folder only the user can read. I did not change that.
- Core starts about 25 ms later with 1500 files in the cache (953 to 964 ms against 931 to 945).

## Clickproof

Labels `rzt-y-cp-ng` and `rzt-y-cp-qml`. Both surfaces give the same counts.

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

`rzt-y-ng`, 5 reps: 0 hard failures. 10 close lines, and the same 10 after the rerun. 20e2c71 also had 10, the same ones by name. The gate exits 1 on both commits because close lines remain.

| close line | 20e2c71 | 7f103b2 | rerun |
| --- | --- | --- | --- |
| coldstart-2000w rows, median > 560 | 616 | 611 | 607 |
| coldstart-2000w rows, reps > 585 | 5 of 5 | 5 of 5 | 5 of 5 |
| coldstart-5000w covers, median > 1150 | 1205 | 1205 | 1200 |
| coldstart-5000w covers, reps > 1200 | 4 of 5 | 3 of 5 | 4 of 5 |
| coldstart-5000w rows, median > 800 | 942 | 944 | 946 |
| coldstart-5000w rows, reps > 845 | 5 of 5 | 5 of 5 | 5 of 5 |
| paged-ltr-2000 core RSS, median > 465000 kB | 504676 | 497764 | 488628 |
| paged-ltr-2000w paced p99, median > 1.5 | 1.74 | 1.76 | 1.72 |
| paged-rtl-2000w paced p99, median > 1.5 | 1.77 | 1.74 | 1.71 |
| paged-vertical-2000w paced p99, median > 1.5 | 1.80 | 1.74 | 1.77 |

The gate on fd0e745 (`rzt-z-ng`) had one more close line, `opentrace-ltr-2000w` shown at 68 ms. It is an old slow mode, where the page list arrives about 20 ms late: 9 of 68 opens at 20e2c71, 8 of 68 at fd0e745. On 7f103b2 the median is 50 ms, as at 20e2c71.

## Open, cold start, tests

| | before | after |
| --- | --- | --- |
| QML cold start, 2000 titles, rows, ms | 611 (608 to 617) | 604 (596 to 611) |
| QML cold start, covers, ms | 890 (881 to 893) | 877 (866 to 884) |
| QML open to a page shown, paged-ltr, ms | 62 (62 to 64) | 63 (62 to 66) |
| window tests | 1121 of 1121 | 1121 of 1121 |
| `lint:qml` warnings | 136 | 136 |

The ranges overlap, so nothing here is a change.

## Review

Two grok sessions reviewed the branch.

The first read `304b612`, with 11 findings (`git show 0e31432:.claude/ui/reader-zero-tax/review-grok.md`). Its fixes are in f0fec7f and fd0e745.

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

The second read `0e31432`, with 7 findings (`review-grok.md` now).

- 1, no slabs during a re-decode: held up, reproduced and fixed (b9764d9). It also covers a slab still being cut when the change starts, which I had rejected as finding 2 of the first review.
- 2, a cut GIF, AVIF or JXL: not fixed, for the reason above. The README claimed more than the code does, and now does not.
- 3, incognito pages stay in the cache: true. It is a taste call below.
- 4, the blank-frame report passed when a label had no results: fixed, and so is the request report (b0fdb8c).
- 5, a saved frame can carry the name of the frame before it: rejected. Each frame is still saved and checked, and the method caught 497 blank frames at 20e2c71.
- 6, a page evicted while it is read: rejected, as before.
- 7, this report named too few real-page changes that decoded nothing: corrected.

Blast radius: the filter shader draws nothing under Qt's software renderer, so a filtered page there now shows plain (304b612). At 20e2c71 it was empty. A split or rotated wide page in the strip is still empty there.

There was no advisor tool in this session, so the two grok reviews are the only second opinion.

## Taste calls for Kevin

1. Disk cache: 512 MiB, least recently used, no age limit. Mihon keeps 100 MiB. Also decide if incognito pages may stay in it, and if a chapter may fill in the background without a setting.
2. Brightness above normal is still multiplicative. Additive or gamma is the other choice.
3. The `s` settings panel is still one list. Mihon uses tabs.
