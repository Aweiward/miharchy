# gate-exit-zero report

Four of the five goals are met on `168b8d0`. The fifth is not fully met.

| Goal | Result |
|---|---|
| Native gate | Met. Exit 0 twice in a row, 0 hard failures, 0 close lines, no limit changed |
| Tall-page jump | Met. 0 blank frames |
| Real pages | Met. 24 of 24 changes re-decode, 0 blank frames |
| Incognito disk | Met. A read writes no byte to the disk caches. See "What 0 bytes means" |
| QML strip worst frame | Not fully met. No fix. The floor is only partly proven |

## Tree

```
/home/ethos/Projects/miharchy                         dd37913 [main]
/home/ethos/.cache/miharchy-bench/trees/fix-cover-oom aee9ac8 [fix/cover-decode-oom]
/home/ethos/.cache/miharchy-bench/trees/ui-work       168b8d0 [perf/gate-exit-zero]   (at the final runs)
```

- Start: `dd37913`. The brief said `808cbd5`. A history rewrite replaced it, and you approved `dd37913`.
- Final code commit: `168b8d0`. The commits after it change only the bench skill and `.claude/`. Every "final" number below is a run of this commit. `window/`, `core/`, `native/` and `shell/` were clean. The gate log and this folder were not committed during the runs.

## The 10 close lines

The baseline gate on `dd37913` had the same 10 close lines as the old report. The cover fix did not move them.

Each cell is the median of 5 reps, or the worst of 5 reps for a "worst rep" line.

| # | Close line | Limit | `dd37913` | `g2-final` | `g2-final-b` | Cause |
|---|---|---|---|---|---|---|
| 1 | cold start 2000, rows ms | 560 | 614 | 502 | 497 | 1 |
| 2 | cold start 2000, rows ms, worst rep | 585 | 622 | 512 | 507 | 1 |
| 3 | cold start 5000, covers ms | 1150 | 1201 | 906 | 896 | 1 |
| 4 | cold start 5000, covers ms, worst rep | 1200 | 1206 | 914 | 908 | 1 |
| 5 | cold start 5000, rows ms | 800 | 940 | 642 | 640 | 1 |
| 6 | cold start 5000, rows ms, worst rep | 845 | 944 | 650 | 644 | 1 |
| 7 | paged ltr, paced p99 ms | 1.5 | 1.71 | 1.11 | 1.11 | 2 |
| 8 | paged rtl, paced p99 ms | 1.5 | 1.73 | 1.06 | 1.05 | 2 |
| 9 | paged vertical, paced p99 ms | 1.5 | 1.75 | 1.15 | 1.05 | 2 |
| 10 | paged ltr, core RSS MB | 465 | 504 | 420 | 435 | 3 |

What limits the cold-start numbers now:

- The window draws its first frame at about 260 ms at both library sizes. This branch did not change that.
- The rows follow 219 ms later at 2000 manga (was 334), and 381 ms later at 5000 (was 680). I did not split this time further.
- The covers follow the rows by about 270 ms at both sizes.

Causes and fixes:

1. **Cold start, 6 lines.** The window did too much filter and sort work before the first rows.
   - The category tab bar gave all tabs to its `Repeater`. Qt converted every tab's manga list to draw the tab names. This was the largest cost.
   - The shown tab was sorted twice.
   - Unused search and tracker filters did work for each manga.
   - Each sort lowercased each title many times.
2. **Paged p99, 3 lines.** The first key in a view built the command list from the whole table, about 1 ms. The window now builds it when the view shows.
3. **Core RSS, 1 line.** SerialGC let cover-thumbnail garbage fill the 256 MB heap. Core now uses G1 with a small heap.
   - Cost: with covers already made, the peak is about 42 MB higher than with SerialGC. No gate rule reads that case. See taste call 6.

## The close line that was new

The first full final run (`f141009`) had one close line that was not in the 10: `transition-2000n.transition.ms`, median 16.8 against 13. The rerun was clean. The final gates on `168b8d0` had medians of 7.4 and 11.1 ms, with 0 of 10 reps over 17 ms.

- **Not from this branch.** A/B, 24 reps a side: `dd37913` 11.5 ms, `168b8d0` 10.6 ms, p = 0.32.
- **Old.** 7 of 51 older native runs would be close or worse. The median rose from about 4 ms to about 12 ms before this branch. I did not look for the commit.
- **Not app work, in the reps I timed.** Polish took 0 ms, sync at most 5 ms and each render stage at most 6 ms. The total still ran from 6.7 to 13.6 ms, so the change is in the wait between frames. None of these 8 reps was over 17 ms.
- I changed nothing and left the limit. This line can close a later gate again.

## Tall-page jump

Blank frames per run. The limit was 5.

| Jump | `dd37913` (8 runs) | Final (8 runs) |
|---|---|---|
| alone | 4 in 8 of 8 | 0 in 8 of 8 |
| with a levels change | 4 in 8 of 8 | 0 in 8 of 8 |
| with a width change | 5 to 6 in 8 of 8 | 0 in 8 of 8 |

- **Cause.** The jump goes past the slabs that are up. The new slabs need a cut on a worker and then an upload.
- **Fix.** Each tall strip page keeps a small copy of the whole page, at most 1 MiB. It draws only while a slab in view is missing.
- **VRAM.** The median peak went from 229.5 MiB to 229.8 MiB on the tall page.
- **Latency.** The time to a sharp picture did not change. The frames that were blank now show the soft copy: 4 frames alone, 5 to 6 with a width change.
- **The floor for sharp.** A sharp picture in the same frame needs a cut and an upload on the GUI thread. That stalls the frame, so I did not do it.

## Real-page re-decodes

- Baseline: 6 of 24 setting changes decoded again.
- Final: 24 of 24 decode again in 8 of 8 runs. 0 blank frames in the whole run (42,772 saved frames), jumps included.
- **Caveat.** The new scenario also changes the page size with each setting. It proves 0 blank frames across 24 real re-decodes. It does not prove that each setting alone causes a re-decode.
- The old pixel-blank check read the wrong pixels, because saved frames are 1.25x the assumed size. It never checked the bottom 20%. It is fixed, and both baselines were measured again.

## Incognito

```
window ──chapter.pages {private}──► core ──"memory" flag──► host ──no-store──► source
   │                                  │
   └──page/<ch>/<idx>/private───────► │ memory only: no pages/, no page fill
   └──close: page.forget ───────────► drops the pages
```

| 10-page read, then close | `pages/` | host `downloads/` | host HTTP cache | page images left |
|---|---|---|---|---|
| `dd37913` | 23,718,849 B | 23,718,849 B | 23,732,597 B | 49 |
| `168b8d0` | 0 B | 0 B | 0 B | 0 |

All 6 of 6 incognito runs wrote nothing (`g2-disk-incognito`).

Normal mode after the change, 5 reps: 0 refetches on open, forward, back and reopen. The back turn is 16.9 ms at p50 (16.6 to 17.6). The reopen is 36.5 ms (30.4 to 43.4).

An incognito reopen fetches the pages again: 10 refetches, 236 ms. That is the intent.

**What "0 bytes" means here.** The count starts when the reader opens. The host writes the 36-byte header of its empty HTTP cache when it starts, before any read, and that file stays. It holds no page. It was first written 19 ms after the reader opened, because the host built its HTTP client on the first source call. `168b8d0` builds it at start.

What an incognito read can still write:

- `core.db`: the chapter's page count.
- `host/files/`: cookies and user agents.
- A page fill from an earlier normal read can finish the one page it is on. That page is from the normal read.
- The QML page view and the smart background write page files to `$XDG_RUNTIME_DIR/miharchy/images/`. That folder is RAM (tmpfs), and the disk count does not see it. Measured on incognito reads, 6 runs a view. The native view writes no page file. In the QML view the folder rose from 1,464,808 B of covers to 5,121,935 B, and returned to 1,464,808 B when the reader closed. The smart background was not on in these runs.
- A source that builds its own HTTP client from nothing does not get the no-store header. Sources normally build from the shared client.

## QML strip worst frame, color filters on

| | off | on |
|---|---|---|
| `dd37913`, ms, median (range), 12 runs | 44.30 (43.01-45.32) | 48.29 (46.65-51.39) |
| `168b8d0`, ms, median (range), 8 runs | 45.05 (43.24-48.72) | 46.42 (45.98-46.99) |

The gap fell from 4.0 ms to 1.4 ms (p = 0.01). No commit targets this frame, so I do not count it as a fix, and I do not know why it fell. The run on `f141009` gave 1.3 ms (p = 0.25).

The native strip is 6.16 ms with the filters off and on. The QML strip uses 408.08 MiB of VRAM in both, so the filters cost about 0.

One other QML metric differed: paged vertical sweep p99, 4.36 against 6.44 ms (p = 0.01). The table compares about 50 pairs, and paged ltr shows no rise (4.36 against 4.18). I did not test it further.

No fix. This is a limit, with one part not proven. The probes below ran before the final commit.

- The slow frame is the swap after the first tall page's texture upload.
- Polish, sync and animations take 0 ms in that frame. No QML allocation or rebind is in it.
- A plain `ShaderEffect` costs the same as the filter shader (47.5 ms and 47.6 ms, against 44.6 ms with no effect). The shader math is not the cost.
- `blending: false` does not help (48.7 ms).
- Not proven: I did not separate GPU time from the compositor wait.

## Other checks

- Core: `./gradlew installDist test`, 241 tests, 0 failures.
- Window: `npm --prefix window test`, 1123 of 1123. `lint:qml`, 136 warnings, the same as `dd37913`.
- Clickproof: 3008 of 3008 on the QML view and on the native view.
- Pixel check, QML view against native view: 0 failures.
- The gates, the refetch runs and the filter runs counted 0 errors.

## Blast radius

**The one fact.** An incognito read writes no page byte to disk. A write log in core and the host counts it (`writeshim.c`, `disk-report.py`): 6 of 6 reps wrote nothing on `168b8d0`.

Risks:

- **New window, old core.** An old core has no `/private` page route, so incognito pages would fail until core is built again (inferred, not run). Setup marks core "out of date" after an update (`window/Setup.js:658`). Low.
- **Memory with covers made.** +42 MB peak (measured). See taste call 6.
- **G1 on a small machine.** `ParallelGCThreads=4` and `ConcGCThreads=1` are fixed. I measured only on 16 cores.

Cleared:

- A cached lowercase title could make equal manga rows compare as different. I found it and fixed it (`73efdc1`), with a test.
- The fallback copy draws under a slab only while a slab is missing. No frame was off its settled layout in the jump or real-page runs.

## Review

Grok 4.7 read the diff. It gave 6 findings.

| # | Finding | Result |
|---|---|---|
| 1 | A page fill from a normal read went on during incognito | Fixed, `baaec2e`, test `f141009`. The one page in flight can still land |
| 2 | QML view and smart background write page files | Reported: the folder is RAM |
| 3 | A source with its own client skips the no-store header | Reported, not fixed |
| 4 | The real-page scenario also changes the size | Accepted as a caveat above |
| 5 | The disk report checked only three folders | Fixed, `aa6f222`: a write after the reader opens, outside an allow list, now fails |
| 6 | G1 may break the core RSS gate | Rejected: the gate's covers case measured 420 and 435 MB (median) against 465 MB |

A second pass read the later commits, the raw logs and this report. It gave 7 findings.

| # | Finding | Result |
|---|---|---|
| 1 | The finished runs were `f141009`, and the head had moved to `168b8d0` | Fixed: every final run was done again |
| 2 | The first gate had 2 close lines on `transition-2000n` | See "The close line that was new" |
| 3 | The 36-byte cache header stays on disk | Accepted: the meaning of "0 bytes" is now stated |
| 4 | The page in flight can still be written during incognito | Accepted: stated, not fixed. The normal read asked for it |
| 5 | The disk report does not see the runtime image folder | Measured instead: see Incognito |
| 6 | The 369 MB figure was not the final gate's | Accepted: it came from an earlier A/B. The gate's own figure is used now |
| 7 | The jump table said 7 runs, the log has 8 | Fixed |

The commit security review also found one leak: the page list and image URL requests went to the host's HTTP cache. My mock source skipped its client, so the count did not see it. Fixed in `af6138e` and `d65b97a`.

## Harness faults fixed

- Each bench folder had its own lock, but all runs shared one headless screen. Tall-page runs overlapped other runs. All runs now take one lock.
- The redecode pixel check read the wrong pixels.
- The mock source did not fetch through its own client.
- With the one lock, the clickproof would deadlock. Each shard now has its own lock (`7d1909c`).
- The harness did not match an incognito page address in the QML view, so each turn timed out. It now does.

## Problems that were here before

- `bench.sh` uses the fixed path `/tmp/miharchy-bench`. Another local user could make that folder first. Not changed.
- `omarchy plugin validate .` fails on the tracked symlink `site/tools/trailer/assets/img`. It is on `main` and not on `stable`.
- The window's first-library `gc()` never runs, because `manga` starts as `[]` (`window/Main.qml:616`).
- On the "Reading" category tab, covers are blank and the side pane shows another manga. `dd37913` does the same.

## Screenshots with real manga

Art from real manga is still tracked. It is already on `origin/main` (local ref, not fetched). `origin/stable` has only the logo images. I removed nothing.

| Path | Files | Shows |
|---|---|---|
| `.claude/ui/detail-pane/screenshots` | 32 | real covers |
| `.claude/ui/reader-hud-panes/screenshots` | 32 | real pages and covers |
| `.claude/ui/reader-tapzones/screenshots` | 24 | a real page, a suggestive one |
| `.claude/ui/reader-clickproof/screenshots` | 16 | a real page |
| `site/img` | 8 of 10 | real covers and pages |
| `site/img/trailer.mp4` | 1 | real covers and pages in some shots |

## Taste calls for you

1. Disk cache cap: 512 MiB now, Mihon uses 100 MiB.
2. Whether chapter preload (up to 256 MiB) gets a toggle.
3. Brightness curve: multiplicative, or additive or gamma.
4. `s` panel: tabs or one list.
5. Whether to remove the real-manga screenshots before a push. This needs a history rewrite and a force push.
6. Core's collector: small G1 or SerialGC with heap ratios. In the A/B, G1 peaked at 369 to 394 MB while covers are made, and +42 MB over SerialGC after. Heap ratios peaked at 455 MB, and +14 MB. In the final gates G1 peaked at 420 and 435 MB (median), at most 448 MB, so its margin under 465 MB is smaller than the A/B showed. I have not explained the difference.
