# Phase 2: the reader never waits

Branch `perf/phase2`, from `e327a78`. Baselines: base-v2 (`61a02ae`) and `e327a78`. Every number below comes from
the fixed bench (section 1) unless a row says "old harness". Raw runs: `~/.cache/miharchy-bench/results/<label>/`.

## 1. The bench

### What was wrong

`bench.sh run` hard-linked the fixture's `covers/` and `downloads/` into each run. Each run added one link per inode,
and `runs/` keeps every run, so the fixture's inodes gathered hundreds of links (lib-2000w: up to 761; lib-2000 covers:
up to 35,218). A fresh copy also adds thousands of new directory entries. SQLite fsyncs the data folder when core's
first commit creates the WAL file. On btrfs that fsync must log every new entry no transaction commit has written yet.
With the dosed fixture it took 2.7 to 4.0 s. `ca7f193` added `sync -f`, which hid the cost but kept the shared inodes.

### What the bench does now (commit `39d1f96`)

1. Each run gets its own reflinked copy (`cp -RP --reflink=always`). Every file has one link, and the bench asserts it.
2. The bench reads the copy once (warm page cache), then runs `sync -f` before core starts.
3. An `LD_PRELOAD` shim logs every fsync of core and of the window, with its start and its duration. The bench stamps
   the window's launch and its exit. The harness check fails any run in which a core fsync of 50 ms or more overlaps
   that span (`4f164f5`). This check is the proof that no flush lands in a measured window: it watches the flush
   itself, not a symptom. A slow core fsync before the window starts prints a note and does not fail the run. At HEAD
   that fsync is migration 0008 building its index on the older fixtures, once per fresh copy. Two controls prove the
   scoped check still fails: an 80 ms fsync delay switched on inside the window fails the run (`p2-bfx-ctl1`, 87 ms),
   and the legacy hard-linked copy on e327a78 fails it (`p2-bfx-ctl3`, 3,303 ms).
4. Steps time with `CLOCK_MONOTONIC` through a small QML module, not `Date.now()`.
5. One lock (`~/.cache/miharchy-bench/.lock`) serializes bench runs, fixture builds, gradle and npm test. A result label
   is written once.
6. `bench.sh grid <size> <tree>` builds `lib-<size>w`: the same database with every grid cover made. `lib-226w` is new,
   so Updates at 226 has a first-start row (`lib-226`) and a steady-state row (`lib-226w`).
7. `gate.sh` records each verdict with the hash of `window/` + `core/` (tests excluded) and of the bench.

### Why trees from 2602fdd paid the flush inside the measured turns

Experiment: `exp/flush-2602fdd.sh`, the old copy (`BENCH_COPY=legacy`), paged rtl on lib-2000wx (each inode given 450
extra links), 3 rounds x 3 reps of 6 conditions, btrfs `commit_stats` sampled every 20 ms. Analysis:
`exp/flush-2602fdd.py`.

Conditions: `dd3` dd3cc91; `260` 2602fdd; `260late` 2602fdd with the paced turns 2.4 s later (`BENCH_SETTLE_MS`);
`260d0` 2602fdd on a fixture with one link per file; `wdd3c260` dd3cc91's window with 2602fdd's core; `w260cdd3`
2602fdd's window with dd3cc91's core. The table is the output of `exp/flush-2602fdd.py`, unedited. A folder fsync of 0
means under 0.5 ms.

| condition | runs | runs with a stalled paced turn | chapter open ms (each run) | folder fsync ms (each run) | first save, ms after page 0 shown | commits between core start and first save |
|---|---|---|---|---|---|---|
| 260 | 9 | 6 | 126 129 154 156 141 171 172 140 167 | 3251 3089 0 3300 2737 4014 2952 3371 0 | -80 -83 -108 -107 -95 -122 -126 -93 -108 | 0 0 1 0 0 0 0 0 1 |
| 260d0 | 9 | 0 | 171 154 173 171 131 141 130 164 138 | 0 79 74 68 64 62 63 67 0 | -111 -110 -126 -111 -81 -95 -82 -117 -92 | 1 0 0 0 0 0 0 0 1 |
| 260late | 9 | 7 | 129 159 136 193 175 127 141 186 203 | 2964 3826 3909 0 3351 2900 2853 5 3315 | -85 -111 -89 -146 -118 -80 -93 -123 -156 | 0 0 0 1 0 0 0 0 0 |
| dd3 | 9 | 0 | 3399 3435 3266 4372 3439 3341 3033 2977 3018 | 3169 3241 3056 3307 3190 3105 2852 2808 2845 | -3356 -3391 -3221 -4322 -3393 -3295 -2989 -2929 -2972 | 0 0 0 0 0 0 0 0 0 |
| w260cdd3 | 9 | 0 | 160 202 164 164 199 212 173 151 203 | 0 0 0 0 0 0 0 0 0 | -113 -148 -117 -116 -151 -163 -126 -101 -155 | 2 2 2 3 2 2 2 2 2 |
| wdd3c260 | 9 | 1 | 216 183 205 3019 196 3984 2985 134 3109 | 5 0 7 2792 0 3792 2806 2948 2911 | -171 -132 -153 -2967 -153 -3944 -2941 -85 -3059 | 1 2 1 0 1 0 0 0 0 |

`w260cdd3` is not a valid cross. 2602fdd's window asks dd3cc91's core for covers at a width it does not serve, and the
first save comes 63 s after core start, so 2 or 3 btrfs commits land first in every run and the flush never happens.

The answer, in three parts:

1. **Every tree pays the flush.** It is core's first commit after the copy, and it costs seconds unless a btrfs
   transaction commit (every 30 s here) lands between core start and that commit, or is running when it starts. This
   rule holds in 45 of 45 dosed runs. In one run a 277 ms btrfs commit was running as the save began: the WAL fsync
   waited 245 ms for it, and the folder fsync then cost 5 ms.
2. **Both trees make that commit at the same moment.** The reader saves progress as the pages load, 44 to 57 ms after
   the chapter open starts, on dd3cc91 and on 2602fdd alike.
3. **The tree decides what waits for it.** The page route reads `download_path` on core's one database thread. On
   dd3cc91 the save reaches that thread first. Pages 0 to 3 reach the window at +3,308 ms, after the fsync ends, so
   the 3 s lands in the chapter open, which no gate watched. The turns stay clean. On 2602fdd pages 0 to 3 reach the
   window at +29 ms, before the save. The chapter open is fast, and the 3 s fsync then holds the database thread while
   the paced turns fetch their pages. 6 of 9 runs stall a turn. The other 3 had a btrfs commit first.

The crossed runs say the window decides the order: the dd3cc91 window with the 2602fdd core waits in the open in 4 of
the 5 runs that paid the flush. 2602fdd changed one thing in the window: the grid asks for covers at their drawn width.
Its covers still arrive in the 2 s before the open, about 95 of them. On dd3cc91 they all arrive 3.5 s before it.
**Guess, not measured:** that traffic changes which request reaches the database thread first. The order itself is
measured (page images in the window's fsync log against core's first commit). Why the order flips is not traced per
request. The product no longer depends on it: section 2 takes page reads off the database thread. The bench no longer
makes the flush: 2602fdd on the dosed fixture with the new copy: paced p99 (the slowest of 30 turns) 1.7 to 4.3 ms over 5
reps, slowest core fsync 7.6 ms (`p2-proof-260`). On the old copy the same tree stalled turn 4 in 6 of 9 runs, by 147 to 1,236 ms.

### The benchmark checklist, gate by gate

Every gate runs 6 reps. Rep 0 is a warm-up and is dropped. Each rep is a fresh window, a fresh core and a fresh
reflinked copy. Every gate now bounds its median and its worst rep (`0a7d567`). The worst bound is the larger of the
median bound and 1.25 x the worst rep seen, rounded to 2 significant figures (`exp/worstbounds.py`). Failure counts are
gates too: `turns.failed`, `blankSamples`, `updates.rows`, `upnext.entries`, `transition.ready`, `slowsave fetches.n`.
They prove that the work happened. Every run also fails on a core fsync of 50 ms or more inside the window's span.

Values below: median (min to max) of 5 reps, from `exp/gatestats.py gates.json p2-e327 p2-gate-2f10b59`. "Measured" means a
run in this trail or in 03 traced the limiter. "Inferred" means the number fits it, but no trace isolates it.

| gate | e327a78 | perf/phase2 | what limits it |
|---|---|---|---|
| cold start rows, 2000w / 5000w ms | 794 (790-809) / 1099 (1096-1114) | 800 (791-810) / 1106 (1093-1116) | Measured (03): Quickshell compiles 68 QML and JS files per launch, and the first paint waits for the library list. Rows grow 305 ms from 2,000 to 5,000 manga. |
| cold start covers, 2000w / 5000w ms | 1024 (1016-1036) / 1329 (1316-1341) | 1026 (1022-1041) / 1328 (1320-1336) | Measured (03): each cover goes XHR, then a tmpfs file, then an Image decode. |
| library scroll frame p99, 2000w / 5000w ms | 9.5 (9.2-9.7) / 10.5 (9.9-10.5) | 9.4 (9.2-9.7) / 10.2 (10.0-10.5) | Measured (03): delegates and cover decodes on the GUI thread, at 6.1 ms a frame. Blank samples: 0 in every rep. |
| library scroll window RSS, 2000w / 5000w MB | 431 / 578 | 434 / 579 | Inferred: Qt and Quickshell take 140 MB empty; decoded covers take the rest. |
| chapter open, ltr / webtoon ms | 127 (90-156) / 89 (86-95) | 125 (75-144) / 91 (90-104) | Measured per rep: the ltr spread is the page-0 border scan, 20 to 87 ms on a cold scanner worker. |
| paced turn p99, ltr / rtl / vertical ms | 2.4 / 2.3 / 1.8 | 1.8 / 2.4 / 2.3 | Measured (03): the stack's floor. Quickshell alone shows 3 ms. Worst turn of 15 runs: 3.4 ms. |
| turn jank p99, ltr / rtl / vertical ms | 13.1 / 13.4 / 13.3 | 14.1 / 13.4 / 14.0 | Inferred: two refreshes at 166 Hz are 12 ms, so a turn misses one frame. |
| paged sweep window RSS MB | 382 | 383 | Measured (03): six decoded slots at DPR 2, over Qt's 140 MB. |
| strip open ms / scroll frame p99 ms | 79 / 6.09 | 80 / 6.07 | The scroll is at the display's floor: p50 is the 6.02 ms refresh. Blank samples: 0. |
| chapter transition ms | 66 (49-78) | 53 (49-70) | Inferred: the next chapter's page list, then its first page. |
| Updates at 2,000, ms | 748 (744-753) | 751 (746-756) | Measured (03): one core call. |
| page fetch during a 4 s save, p99 / max ms | 3998 / 3998 | 5.9 / 8.3 | Section 2: e327 waits for the save; phase2 reads on its own connection. |
| Up next, ms | not gated (9,675 on the old window) | 155 (153-160), `p2-s5u-after2` | Measured by the lane: one grouped count per group of chapter choices, 130 ms warm. |

The paced turn rows show spreads of 32% to 102%. These are spreads of a 2 ms number: 1.7 to 3.4 ms in absolute terms,
against a 16 ms bound. The chapter open ltr spread (55%) is the border scan above.

## 2. Pages never wait on the database (decision 5)

Arena of two lanes from `e327a78`, judged by a different model (Opus) on a rubric, and measured.

- Lane A (`arena/pages-off-db`): a second, read-only SQLite connection on its own thread. Every read on the page route
  uses it: `download_path`, the page-list row, `source_id`, the Local folder and FlareSolverr settings. The page count
  write after a page-list fetch leaves the page route.
- Lane B (`arena/sync-normal`): `PRAGMA synchronous = NORMAL`, so a WAL commit does not fsync. A kill -9 property test.

Measurement: `exp/slowsave.py`, 5 alternating rounds. Each round starts core on a fresh lib-2000w copy with the fsync
shim delaying every fsync of `core.db*` by 2 s while a flag is on. A client fetches page images in a loop: idle, during
a progress save, and during a save that checkpoints the WAL.

| tree | idle fetch p50 / p99 / max ms | during the save: save ms, fetches, p50 / p99 / max ms | during a checkpointing save: save ms, fetches, p50 / p99 / max ms |
|---|---|---|---|
| e327a78 | 3.7 / 9.4 / 9.4 | 4047, 5, 3998.0 / 3999.0 / 3999.0 | 6141, 30, 8.9 / 6051.7 / 6051.7 |
| lane A | 3.7 / 9.4 / 9.4 | 4045, 6956, 2.3 / 6.0 / 8.6 | 6125, 11547, 2.0 / 5.6 / 13.2 |
| lane B | 3.5 / 8.8 / 8.8 | 2041, 5, 1991.2 / 1992.7 / 1992.7 | 4129, 31, 9.3 / 4040.0 / 4040.0 |

Idle columns: worst rep of 5 x 60 fetches. The others: all fetches of the 5 reps pooled.

Lane A wins. A 4 s save adds nothing to the fetch distribution: p50 and p99 sit below idle. The one 13.2 ms fetch is
the slowest of 11,547, against a 9.4 ms slowest of 300 idle fetches. Lane B halves the save, but its first commit still
fsyncs, and every page fetch still waits for it: 1,991 ms added. A checkpoint fsyncs in both modes. The judge also
scored B down on durability: NORMAL can drop every commit since the last checkpoint on a power loss, for every write
core makes, not only progress.

Kept from lane B: the kill -9 property test (`ProgressCrashTest`). It is the rail for "reading progress survives kill -9
at any point". It cannot tell FULL from NORMAL: a process kill loses no committed write in either mode.

Changed after the judge: lane A also read the chapter open's saved page from the read connection. A chapter reopened
during a slow save would then resume at the page before it. The open's read state went back to the database thread,
so it still waits for a save in flight, as on `e327a78`. A test holds that (red on the read connection, green after).

## 5. The rest of the list

### Up next ranked in core (`8d0b5a1`, `9a02cd5`, `ac52c6a`)

Up next now ranks in core, on route `upNext.list`. The window sends one request, in place of 16 `chapter.list` batches
and a ranking in JavaScript.

| upnext, 2000w, 5 reps | before (`p2-s5u-before`) | after (`p2-s5u-after2`) |
|---|---|---|
| ranking call ms, median / worst | 9,675 / 9,723 | 155 / 160 |
| entries | 606 | 606 |
| next-chapters menu ms | 9,697 / 9,772 | 139 / 141 |
| peek ms (the list, then the reader opens) | 9,634 / 9,679 | 207 / 211 |

1. The gate bounds the ranking call: 200 ms, median and worst. The peek adds the reader opening after the list, so it
   is reported, not gated.
2. What limits it: SQLite counts the chapters of 2,000 manga, one grouped query per group of manga with the same chapter
   choices, 130 ms warm. Reading the 316,000 chapter rows one by one through JDBC took 250 to 400 ms.
3. Correctness: `UpNextTest` holds the window's ranking cases, and a golden file of 30 random libraries that the old
   window ranked. Core matches all 94 golden entries. The cases cover history, History clears, hidden manga, uninstalled
   sources, Downloaded only and excluded scanlators.
4. One change in order: on the bench fixture, the first entry moved from manga 1988 to 219. The fixture has no history,
   so every started manga ties. The old window sorted with QML's `Array.sort`, which is not stable (measured: 600 items
   in 3 keys came back out of input order). Core breaks ties by the library's order.
5. Suites: core 135 to 150 tests, window 810 to 799. The window's ranking tests moved to core.
6. Up next reads on the read connection, so a save never waits for it. During a save in flight, the list can miss that
   save. The chapter that peek opens still reads its saved page on the database thread.
