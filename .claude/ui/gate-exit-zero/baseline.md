# Baseline: dd37913 (clean tree)

The brief said `808cbd5`. That commit was rewritten away; `dd37913` is the same code plus the WebP cover fix.
Gate: `BENCH_NATIVE=1 gate.sh g0-base . 5` exit 1, 0 hard failures, 10 close lines: the same 10 as the reader-zero-tax report.

## Close lines, both gate passes

| line | run | rev | reps 1-5 | median | spread | limit | over the worst-rep limit |
|---|---|---|---|---|---|---|---|
| coldstart-2000w rows ms | g0-base | dd37913 | 608 619 612 614 622 | 614 | 608-622 | 560 | 5/5 > 585 |
| coldstart-2000w rows ms | g0-base-rerun | dd37913 | 608 594 619 609 595 | 608 | 594-619 | 560 | 5/5 > 585 |
| coldstart-5000w covers ms | g0-base | dd37913 | 1198 1201 1196 1206 1204 | 1201 | 1196-1206 | 1150 | 3/5 > 1200 |
| coldstart-5000w covers ms | g0-base-rerun | dd37913 | 1199 1193 1186 1194 1189 | 1193 | 1186-1199 | 1150 | 0/5 > 1200 |
| coldstart-5000w rows ms | g0-base | dd37913 | 937 943 935 940 944 | 940 | 935-944 | 800 | 5/5 > 845 |
| coldstart-5000w rows ms | g0-base-rerun | dd37913 | 945 939 933 941 924 | 939 | 924-945 | 800 | 5/5 > 845 |
| paged-ltr-2000w paced p99 ms | g0-base | dd37913 | 1.69 1.69 1.77 1.71 1.73 | 1.71 | 1.69-1.77 | 1.5 | n/a |
| paged-ltr-2000w paced p99 ms | g0-base-rerun | dd37913 | 1.77 1.80 1.71 1.72 1.72 | 1.72 | 1.71-1.80 | 1.5 | n/a |
| paged-rtl-2000w paced p99 ms | g0-base | dd37913 | 1.73 1.70 1.75 1.73 1.70 | 1.73 | 1.70-1.75 | 1.5 | n/a |
| paged-rtl-2000w paced p99 ms | g0-base-rerun | dd37913 | 1.76 1.76 1.77 1.77 1.71 | 1.76 | 1.71-1.77 | 1.5 | n/a |
| paged-vertical-2000w paced p99 ms | g0-base | dd37913 | 1.79 1.74 1.75 1.75 1.92 | 1.75 | 1.74-1.92 | 1.5 | n/a |
| paged-vertical-2000w paced p99 ms | g0-base-rerun | dd37913 | 1.68 1.82 2.15 1.81 1.72 | 1.81 | 1.68-2.15 | 1.5 | n/a |
| paged-ltr-2000 core RSS kB | g0-base | dd37913 | 432736 501252 515788 503844 511852 | 503844 | 432736-515788 | 465000 | n/a |
| paged-ltr-2000 core RSS kB | g0-base-rerun | dd37913 | 502116 509172 509968 505020 507008 | 507008 | 502116-509968 | 465000 | n/a |

## Grouped by root cause

| lines | group | cause | evidence |
|---|---|---|---|
| 6: cold-start rows (2000w, 5000w: median and worst), covers (5000w: median and worst) | startup, QML/JS | The library is filtered and sorted on the GUI thread. The shown tab is sorted twice (since #443). The unused search and tracker filters do per-manga work. Each sort lowercases both titles on every comparison. | `cp-probe*` timings, `sort-*` A/B |
| 3: paged ltr, rtl, vertical paced p99 | first key in a view | `Commands.dispatch` builds the view's command list from the whole table on the first key: 1.0 ms against 0.03 ms after. p99 of 30 turns is the slowest one, and that is turn 1. | `g0-diag`, `g0-probe` |
| 1: paged-ltr-2000 core RSS | core JVM heap | SerialGC lets cover-thumbnail garbage fill the 256 MB heap (live data about 50 MB). | `diag-nmt`, `diag-jfr` |

Variance: every line is over its limit in all or most reps, in both passes. None is a single-rep outlier.

## Tall-page jump, blank frames (8 reps, `g0-jump3`)

| jump | frames |
|---|---|
| alone | 4 in 8 of 8 |
| with a levels change | 4 in 8 of 8 |
| with a width change | 5 to 6 in 8 of 8 |

## Real pages (`g0-real-old`, `g0-real2`)

- Old step: 6 of 24 setting changes decode again, 0 blank frames.
- New step on the unchanged tree (pixel check fixed): jumps blank 0 alone, 1 to 2 with levels, 2 with width.

## Incognito read of 10 pages, then close (`g0-disk-inc`, 3 reps)

Core's `pages/` 23,718,849 B, the host's `downloads/` 23,718,849 B, the host's HTTP cache 23,732,597 B; 49 page images left.

## QML strip worst frame, color filters off and on (`g1-f`, 12 reps a side)

| | off | on |
|---|---|---|
| worst frame ms, median (range) | 44.30 (43.01-45.32) | 48.29 (46.65-51.39) |
| p99 ms | 6.06 | 6.05 |

## Harness faults found while measuring

1. Bench folders had separate locks but one headless screen, so a tall-page run could overlap another run and tile both
   windows at half width. `overlaps.py` finds such pairs. The gate baseline and every number above are clean.
2. The redecode pixel check sampled the wrong pixels: saved frames are 1.25x the size it assumed.
