# Baseline: library search and display modes

Code: `64542e7`, clean. Machine: 16 threads, headless sway 3440x1440 at 165 Hz. Native pages on. 5 reps, rep 0 left out.

## Audit of the code against the target rows

`.claude/perf/parity/C-library.md` is from `61a02ae`. Much of it is stale.

| Row | Behaviour | State at `64542e7` |
|---|---|---|
| C01, C03, C05 | compact, cover-only, comfortable grid and list | present (`GRID_STYLES`, `DISPLAYS`) |
| C09 | fixed column count 1-10 | missing |
| C12 | unread badge toggle | missing |
| C15 | local manga badge | missing |
| C25 | hide category tabs | missing |
| C29 | per-category sort | present (`libraryPerCategorySort`) |
| C31 | remember last category | missing |
| C41 | random sort with a fresh seed | partial: only a re-pick reseeds |
| C42 | open random manga | partial: command palette only, no key or click |
| C62-C64 | Mihon search grammar | partial: words, `-`, quotes, 4 field prefixes |
| C70 | global search when nothing matches | missing |

## Regression gate

`BENCH_NATIVE=1 gate.sh lib-base . 5`: exit 0, 0 failures, no close rerun. Row in `.claude/perf/gate-runs.tsv`.

| Number | Median | Range |
|---|---|---|
| cold start 5000: first frame, ms | 266 | 260-269 |
| cold start 5000: rows, ms | 666 | 650-673 |
| cold start 5000: covers, ms | 932 | 908-939 |
| cold start 2000: rows, ms | 500 | 491-508 |
| library scroll 5000: frame interval p50, ms | 6.02 | 6.01-6.02 |
| library scroll 5000: frame interval p99, ms | 6.10 | 6.09-6.13 |
| library scroll 5000: dropped frames of 1650 | 2 | 0-2 |
| library scroll 5000: peak RSS, MB | 333 | 310-336 |
| library scroll 5000: peak VRAM, MB | 180 | 154-182 |

**The 650 ms cold start target is already missed here.** The rows take 666 ms in the median with no change from this work. The gate's own limit is 800 ms. The `gate-exit-zero` report measured 640-650 ms on `168b8d0`. I did not find what moved it.

## Search before the change

Step `search.js`, fixture `lib-5000w`, label `lib-base-search`. The fixture's descriptions are 16 characters, and the old search does not read them.

| Query | Evaluate p50, ms | p99, ms | Worst, ms | Keystroke to rows p50, ms | Titles found |
|---|---|---|---|---|---|
| `magic` | 39.8 (39.6-41.0) | 105 | 119 | 104 | 0 |
| 4 clauses, read as plain words | 31.2 (31.0-36.0) | 95 | 109 | 101 | 0 |
| `zzzzqqq` | 30.0 (29.7-34.1) | 94 | 102 | 92 | 0 |
| nested, read as plain words | 29.3 (29.1-33.6) | 93 | 106 | 94 | 0 |
| `-description:ingthe -notes:xyzzy` | 44.1 (43.9-50.5) | 113 | 121 | 989 | 5004 |

Evaluate is the old predicate over the 5,004 manga, 300 runs a rep. Keystroke to rows is the query changing to the grid's rows changing, 20 runs a rep, with no frame drawn. Each p50 is the median of the 5 reps (with range), p99 the median of the reps' p99, worst the worst of all.

The last row keeps all 5,004 rows. I first blamed the sort. That was wrong. The time is in `Model.listChanges`, which compares the old rows with the new rows. Qt's `Map` and `Set` look through every entry, so the comparison was quadratic. See `report.md`.
