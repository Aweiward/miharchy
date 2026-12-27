# Report: library search and display modes

## Result

The library search now has Mihon v0.21.3's grammar. All the display targets are in the window. A keystroke over 5,000 titles changes the grid's rows in 12 to 22 ms. Before this work it took 92 to 989 ms. These times do not include the draw of the frame.

The 1 ms target is met for the five benchmark queries on text with a natural vocabulary, in the search engine alone. It is not met on every path. The generated queries of the property test take 1.44 ms p99 in Qt's engine. The table "Targets" lists each miss. Typing many searches can grow the window to about 900 MB. The base commit does the same (see "Memory").

The regression gate passed on the final code commit: exit 0, 0 failures, 0 close lines, no rerun. No limit changed. Cold start at 5,000 titles is under 650 ms, and library scroll holds 165 Hz.

## Targets

| Target | Result |
|---|---|
| Mihon search grammar (C62-C64) | Done. 3,000 of 3,000 queries give the answers of Mihon's own code, in Node and in Qt's engine. |
| No match offers every source (C70) | Done. `Enter` or one click. Both were driven in the real window. |
| Display modes, columns, badges, tabs, sort, random (C01-C42) | Done. See "Already present and added". |
| Search engine under 1 ms p99, natural-vocabulary text | Met. 0.83 ms or less for the five queries. |
| Search engine under 1 ms p99, forty-word text | **Not met** for two queries: 1.47 ms and 2.81 ms. |
| Evaluation with the result list built, under 1 ms p99 | **Not met.** Up to 1.42 ms on natural text, up to 3.73 ms on forty-word text. |
| Property test under 1 ms p99 | Met in Node: 0.80 ms, best of 7 for each query. **Not met** in Qt's engine: 1.44 ms. |
| 0 ms added to cold start | Met. Cold start got about 30 ms shorter. |
| Cold start at 5,000 titles 650 ms or less | Met. 624 ms median, 608 to 645 ms, over 10 reps back to back. 616 ms in the gate. |
| Regression gate exit 0, 0 close lines | Met. |
| Tests | 1,138 window tests pass. 219 core tests pass. `lint:qml` has 136 warnings, the same as before. |

## Search times in the real window

Commit `ed39dfc`, label `lib-after3-search`, 5 reps, 5,004 titles, native pages on. Descriptions are about 800 characters. Times are in ms.

"Engine" is `Search.find` alone. "Evaluate" is the engine plus the view building the result list. Each p50 and p99 is the median of the 5 reps. Worst is the worst of all runs.

Natural vocabulary (6,000 words, Zipf frequencies):

| Query | Titles found | Engine p50 | Engine p99 | Engine worst | Evaluate p50 | Evaluate p99 | Evaluate worst | Keystroke to rows p50 |
|---|---|---|---|---|---|---|---|---|
| `magic` | 897 | 0.53 | 0.55 | 0.67 | 0.75 | 0.94 | 1.19 | 18 |
| 4 clauses | 2124 | 0.27 | 0.49 | 0.61 | 1.11 | 1.42 | 1.83 | 14 |
| `zzzzqqq` | 0 | 0.03 | 0.04 | 0.05 | 0.17 | 0.19 | 0.24 | 12 |
| nested | 69 | 0.72 | 0.83 | 1.57 | 0.87 | 0.96 | 1.17 | 12 |
| `-description:ingthe -notes:xyzzy` | 5004 | 0.09 | 0.11 | 0.23 | 0.58 | 1.01 | 1.13 | 14 |

Forty-word vocabulary (the hard case):

| Query | Titles found | Engine p50 | Engine p99 | Engine worst | Evaluate p50 | Evaluate p99 | Evaluate worst | Keystroke to rows p50 |
|---|---|---|---|---|---|---|---|---|
| `magic` | 4317 | 1.30 | 1.47 | 1.59 | 2.49 | 3.73 | 7.16 | 22 |
| 4 clauses | 2124 | 0.26 | 0.31 | 0.38 | 1.25 | 1.37 | 1.60 | 14 |
| `zzzzqqq` | 0 | 0.03 | 0.04 | 0.05 | 0.17 | 0.24 | 0.36 | 12 |
| nested | 69 | 2.49 | 2.81 | 28.49 | 2.65 | 3.01 | 3.26 | 14 |
| `-description:ingthe -notes:xyzzy` | 5004 | 0.08 | 0.09 | 0.20 | 1.14 | 1.38 | 1.91 | 14 |

The queries in full:

- 4 clauses: `(genre:action || genre:drama) -source:comick unread>3 title:a`
- nested: `desc:"the sword" || notes:revenge -genre:horror total>=1 added>=2020-01-01`

### Generated queries (the property test's set)

400 generated queries over 5,000 titles, engine only, times in ms. The descriptions in this set are about 180 characters.

| Where and how | p50 | p99 | worst |
|---|---|---|---|
| Node, best of 7 for each query (the test's check, plus 6 named queries) | 0.03 | 0.80 | 1.18 |
| Node, every sample | 0.04 | 0.99 | |
| Qt's engine, every sample | 0.23 | 1.44 | 1.93 |
| Qt's engine, `gc()` before each | 0.25 | 1.72 | 2.17 |
| Qt's engine, with the result list | 0.63 | 2.04 | 2.83 |

The Qt rows are the median of 5 runs (Qt's `qml6`, offscreen, final code). The best of 7 in Qt is 1.30 ms p99, 1.87 ms worst, with 16 of 400 queries over 1 ms. The slowest ones join several `||` branches with quoted text and negation, and find 1,300 to 5,000 titles. I did not isolate which part costs most.

### What limits the two misses

1. The engine compares each title that the index cannot rule out. The index holds runs of 1, 2 and 3 letters. A longer term needs a comparison in the text.
2. In the forty-word text, `magic` is in 4,317 descriptions. All 4,317 need a comparison.
3. In the same text, 3,697 descriptions hold every 3-letter run of `the sword`. None holds the phrase. Each comparison then reads the full description. This is the nested description case.
4. In the natural text the same numbers are 897 for `magic`, and 344 and 69 for `the sword`.
5. The rest of "Evaluate" is `Search.matching`. It walks the 5,004 titles and builds the result list.

`Search.matching` timed alone (label `diag-list`, 3 reps, same code, natural text, p50 ms):

| Query | Titles found | Engine | Result list | Evaluate |
|---|---|---|---|---|
| `zzzzqqq` | 0 | 0.03 | 0.14 | 0.17 |
| nested | 69 | 0.72 | 0.15 | 0.87 |
| `magic` | 897 | 0.54 | 0.19 | 0.74 |
| 4 clauses | 2124 | 0.26 | 0.27 | 1.52 |
| `-description:ingthe -notes:xyzzy` | 5004 | 0.08 | 1.26 | 1.39 |

The walk costs 0.14 ms. Building a list of 2,000 to 5,000 manga costs from 0.1 to more than 1 ms on top. **That cost is not stable, and I do not know why.** The same 5,004-title list took 0.50 to 1.26 ms in different parts of one run. `gc()` moved it in both directions. For the 4-clause query, the parts do not add up to "Evaluate". So the 1 ms miss with the list built is only partly explained.

### The index

| | Natural vocabulary | Forty words |
|---|---|---|
| Fetch of descriptions and notes, ms | 27 | 27 |
| Time to build the index, ms | 1775 | 1563 |
| Longest stall during the build, ms | 108 | 17 |
| Index memory, MB | 12.4 | 7.3 |

- The build runs 4 ms at a time on a timer. Cold start does nothing for it. A search before the build ends compares every title and gives the same answers.
- The index arrays are not the whole memory cost. See "Memory".
- **Known limit: a second build in the same window can stall about 100 ms.** The benchmark builds the natural-vocabulary index second. When I swapped the order, the stall moved to the second build. I think that the stall is Qt collecting the first index and the benchmark's own text. I did not prove this. A library reload during an open search builds a second index.

## Memory

Window RSS over 5,000 titles, MB, median. These are diagnostic runs, not gate runs.

**One search** (label `diag-mem`, 5 reps, natural text, each step read after `gc()` and 8 s idle):

| Step | RSS | Added |
|---|---|---|
| Library open | 330 | |
| Descriptions and notes held | 337 | 8 |
| Index built | 353 | 16 |
| After 200 keystrokes of the five benchmark queries | 482 | 130 |

The last 130 MB stays after `gc()`. It comes from changing the rows, and the base commit does the same:

**Typing on both trees**, with the same queries and the same rows shown (label `diag-kp`, 3 reps):

| | Base (`bbbdf73`, the copy of `64542e7`) | Final code |
|---|---|---|
| Library open | 325 | 324 |
| After 100 keystrokes | 363 | 424 |
| After 200 keystrokes | 727 | 750 |
| Peak | 909 | 921 |
| Time for the first 100 keystrokes, s | 10 | 2 |

- The queries were `silver`, `tide`, `velvet`, `summit` and `1`. They find 250 to 2,084 titles.
- **The growth to about 900 MB is in the base too.** This work did not cause it and did not fix it. It is worth its own issue.
- The new code grows sooner: 61 MB more after 100 keystrokes. After 200 the difference is 23 MB, near the size of the index. I did not find why it grows sooner.
- When each query finds all titles or none, memory stays at 300 to 390 MB on both trees (label `diag-kb`).
- The search benchmark's own peak went from 591 MB (`lib-base-search`) to 1,188 MB (`lib-after3-search`). The two runs did different work: the new one makes two text sets, builds two indexes and times thousands of searches. Do not read it as the cost of the change.

## Keystroke time: the cause and the fix

`Model.listChanges` compares the rows on screen with the new rows. Qt's `Map` and `Set` look through every entry. The comparison was quadratic, about 210 ms for 5,000 rows with no change. A second quadratic step in the same function cost more when rows moved. It now takes about 5 ms. This function feeds every row list in the window, not only the Library.

## Baseline and after

Baseline is `64542e7`. The old search did not read descriptions, so it found no title for four of these queries. The after numbers come from the harder task.

| Query | Old evaluate p99, ms | New evaluate p99, ms (natural text) | Old keystroke p50, ms | New keystroke p50, ms |
|---|---|---|---|---|
| `magic` | 105 | 0.94 | 104 | 18 |
| 4 clauses | 95 | 1.42 | 101 | 14 |
| `zzzzqqq` | 94 | 0.19 | 92 | 12 |
| nested | 93 | 0.96 | 94 | 12 |
| worst | 113 | 1.01 | 989 | 14 |

## Gate and cold start

Both gates ran `BENCH_NATIVE=1 gate.sh <label> . 5`. Median of 5 reps, range in brackets. MB is 1,000 KB.

| Number | `lib-base`, `64542e7` | `lib-final`, `ed39dfc` |
|---|---|---|
| Gate | exit 0, 0 failed | exit 0, 0 failed, 0 close |
| Cold start 5,000: first frame, ms | 266 (260-269) | 263 (262-266) |
| Cold start 5,000: rows, ms | 666 (650-673) | 616 (605-618) |
| Cold start 5,000: covers, ms | 932 (908-939) | 876 (856-881) |
| Cold start 2,000: rows, ms | 500 (491-508) | 496 (482-501) |
| Library scroll 5,000: frame interval p50, ms | 6.02 | 6.02 |
| Library scroll 5,000: frame interval p99, ms | 6.10 (6.09-6.13) | 6.12 (6.07-6.26) |
| Library scroll 5,000: dropped frames of 1651 | 2 (0-2) | 2 |
| Library scroll 5,000: peak RSS, MB | 333 (310-336) | 329 (327-329) |
| Library scroll 5,000: peak VRAM, MB | 180 (155-182) | 182 (180-201) |

The two gates ran hours apart. So I ran cold start again, base and final in turn (A, B, A, B), 10 reps each, 0 errors:

| Number | Base | Final |
|---|---|---|
| First frame, ms | 266 (262-274) | 267 (263-276) |
| Rows, ms | 654 (632-1144) | 624 (608-645) |
| Covers, ms | 922 (885-1414) | 882 (860-895) |

One base rep was an outlier at 1144 ms. The two base medians are 645 and 660 ms. The two final medians are 618 and 625 ms.

I think that the saving comes from the row comparison fix. The old first fill built a `Set` of 5,004 ids, and that call takes 29 ms in Qt's engine. I did not remove only that line to prove it.

This also means that the base commit sits at the 650 ms line: 645 to 666 ms, depending on the run.

- Cold start run in turn: base is `bbbdf73`, a scratch git copy of `64542e7` with the same tree (`7950599`). Labels `diag-cold-A3`, `A4` (base) and `B3`, `B4` (`ed39dfc`).

## Proof

- Property test: `window/tests/search.test.js`. Library seed 20261226. Its time check runs in Node, on the engine alone, with each query's best of 7. 3,000 generated queries against answers from Mihon v0.21.3's own code (`tools/search-golden`). 600 queries with and without the index. 20,000 random strings (seed 7) and very long inputs never throw.
- Qt's engine: the same 3,000 queries with the index and 300 without it. 0 differences.
- Real window: a scratch core with 14 local manga. It drove the search, the no-match handoff to global search, all display modes, columns 3 and 7, hidden tabs that a search shows, per-category sort after a new window, random manga in a full and an empty category, and the stored preferences. Core logged 0 refused routes. A second drive clicked the Random control and the no-match offer: a manga opened, and global search showed the query.
- Screenshots: `.claude/ui/library-search-modes/screenshots/`. `w<width>-<mode>.png` for widths 1440, 1100, 820 and 560, height 900. The other 8 files show single features. All covers are generated placeholders.

## Already present and added

| Row | Behaviour | Before | Now |
|---|---|---|---|
| C01, C03, C05 | compact, cover-only, comfortable grid, list | present | unchanged |
| C29 | sort per category | present | unchanged |
| C09 | columns 1 to 10, 0 is automatic | missing | added |
| C12 | unread badge toggle | missing | added |
| C15 | local manga badge | missing | added |
| C25 | hide category tabs, a search shows them | missing | added |
| C31 | remember the last category | missing | added |
| C41 | random sort with a new seed | part | each pick gets a new seed |
| C42 | open a random manga | palette only | `z`, or one click |
| C62-C64 | search grammar | part | Mihon's grammar |
| C70 | global search on no match | missing | added |

## Behaviour that changed

- `genre:` now finds a part of a genre name. Before, it needed the whole name.
- A plain word now also looks in the description, the source name and the notes. More titles match.
- Quotes and unfinished input now read as Mihon reads them.
- The view asks core for `library.texts`, a new route. A core from before this change refuses it. The search then works without descriptions and notes, and shows the error. Users need the new core build.

## Choices that you can change

1. The random key is `z`. `o` already means "open link".
2. The default grid stays comfortable. Cover-only shows the unread badge, because the badge toggle is on by default.
3. The syntax hint shows in the hint bar while the search field is open.
4. I added `OR`, `AND` and `unread:>3`. Mihon knows only `||`, `&&` and `unread>3`.
5. 1 or 2 columns on a wide window make a cell taller than the window. Mihon allows it, so I did too.
6. Under 700 px the random control shows only `z`, as the filter control shows only `F`.

## Before you push

- **Squash the branch.** Commit `5bb4e71` holds 159 Gradle build files by my mistake. Commit `76cb5bb` removes them. They are still in the history. At least one of them, `.gradle/9.8.0/executionHistory/executionHistory.bin`, holds a `/home/` path with the user name.
- I fixed a race in `window/tests/tst_settings_login.qml`. The base commit fails it under CPU load too (1 of 15 runs).

## Commits and worktrees

Start HEAD `64542e7`. Final code HEAD `ed39dfc`. The commit after it holds this report, the screenshots and the gate record.

```
~/Projects/miharchy                                               954c8ce [verify-skill/maintain-2026-12-26]
~/.cache/miharchy-bench/trees/fix-cover-oom                       aee9ac8 [fix/cover-decode-oom]
~/.cache/miharchy-bench/trees/ui-work                             01a69eb [perf/gate-exit-zero]
~/.t3/worktrees/miharchy/ui-library-search-modes-42eca6bce0510523 ed39dfc [ui/library-search-modes]
```
