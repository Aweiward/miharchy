# Tails lane (section 5), condensed by the parent from the lane's hand-back

The lane could not write its file. Its full text is in the session transcript (agent a1c296c5a1c057cd1). Marks: [M] measured, [I] inferred, [G] guess.

## Part 1. Turn p99 1.19 ms against 1 ms

- `B.stats` takes `s[min(n-1, floor(p*n))]` (`steps/prelude.js:65-70`). With 30 paced turns, p99 is the max of 30. [M, parent checked]
- Parent check on `fc94ee2-gate-on`, `-r2`, `-r3` (45 reps, 2000w): the max sits at turn index 3 in 29 reps and index 0 in 12. Median by index: 1.09, 0.75, 0.76, 1.17, then 0.69. Median of index 4 to 29 is 0.71 ms. [M]
- So the steady turn already meets 1 ms. The gate key reads a first-call excess of about 0.4 ms at index 0 and 3. Lane kp1 named them: first compile (index 0), baseline JIT on call 4 (index 3). [I, lane]
- The bench `key()` calls `root.handleKey` directly (`verify-miharchy/scripts/driver.qml.part:7`). Wayland and Qt key delivery is in no bench number. [M, parent checked]
- kp1 split (us): dispatch 24, keyed 22, go.assign 371, panelRows 1; handled to frame 0.24 to 0.29 ms. Routing keys to C++ removes dispatch + keyed + the JS call, about 50 to 60 us of 700. [I]
- Path: Main.qml:787-794 Keys.onPressed -> Main.qml:523 handleKey -> Commands.dispatch (Commands.js:417) -> libraryView.keyed (LibraryView.qml:203) -> run(id) (Main.qml:~546) -> ReaderView.qml:630 run -> act (:750) -> Reader.action (Reader.js:517) -> go (ReaderView.qml:518) -> Reader.reduce (Reader.js:399) -> bindings -> nativeShow (qml:117-139) -> pageSurface.setLayout (pagesurface.cpp:483) -> plan (cpp:665) -> update.
- saveTimer restarts on each turn, interval 1000 ms (ReaderView.qml:522, :880-884). A kill inside that second already loses the last turns today. Leave and quit call save() first (ReaderView.qml:446, :540).
- Options: A surface keyPressEvent (QML catch-up in the same event-loop turn), B window event filter, C Shortcut (not worth it), D keep QML first and cut the first-call cost (warm-up of 4 pure dry calls after the first page; less allocation in `sized`, ReaderView.qml:209-216).
- Experiments: E1.1 diag split on HEAD (3 modes x 3 rounds x 5 reps); E1.2 warm-up arm (rule: paced max <= 1.0 ms in 13 of 15 reps per mode, open.ms moves <= 3 ms); E1.3 `QV4_FORCE_INTERPRETER=1` and `QV4_JIT_CALL_THRESHOLD=0` as diagnostics; E1.4 a real-key driver (inject a QKeyEvent) to measure Qt's delivery cost; E1.5 option A prototype only if E1.4 shows >= 0.2 ms to gain.

## Part 2. Worst turn of 15

- `p2-fin-f2-head`: rtl rep 3 is turn index 25, 4.32 ms (neighbours 0.68, 0.79). Vertical rep 2 is index 0, 4.18 ms. The frame interval stayed one refresh, so the time was inside the key handler. [M]
- Current code: the three turns over 3 ms are all index 0, all in `-r3` (3.21, 5.81, 4.57 ms). [M]
- Size match: one V4 `DoSweep` step is 4.0 to 4.3 ms median at 2,000 manga (`runs/p2-kp1-gc-on2000`, `p2-kp1-gc-tl1-on2000`). `QV4_GC_TIMELIMIT=1` splits MarkDrain, not DoSweep. [M size, I match]
- Other slow turns (over 1.4 ms) sit at index 15 to 28, none at 4 to 14: a count-driven event with a random start. [I]
- Trace plan: an untimed `ttrace` scenario (diag.js plus start and handled marks per turn), `QT_LOGGING_RULES='qt.qml.gc.stepExecution=true;qt.qml.gc.stateTransitions=true'`, 15 reps x 3 modes. Rule: a DoSweep or MarkDrain line between a slow turn's marks, within 0.5 ms of its excess, means GC. Also E2.3 GC limit arms (unset, 1, 0.5), E2.4 allocation arm.

## Part 3. Cold start rows 521 ms against 300

- 244 + 146 = 390 is the head-of-rows tree. HEAD (whole list) adds filter 13 + sort 23 + RowModel 11 + about 53 ms of model-change work (RowModel.qml:16-21 appends 2,004 rows) + bindings 5. No trace of HEAD itself exists. [M traces of older trees, I arithmetic]
- HEAD labels: rows 518, 521, 520; first frame 244, 246, 251. [M]
- Levers with no owner call: a skip an ordered sort (up to 36), b array model for the first load (up to 53, unproven), c lazy views (-49 as a stub bound), e cached reply bytes in core (14 to 23), f request before runtimeChecked (about 5). Owner calls, measure only: head of rows (376 measured), ServerImage out of the first frame (36), launcher prefetch.
- Lane arithmetic: without the head about 324 ms at every upper bound; with it about 285. [G, additive]
- Experiments: E3.1 traced HEAD cold start with marks (rule: within 15 ms of an untraced control), E3.2 split the 53 ms, E3.3 floor ladder (empty window, LibraryView no rows, views stubbed, 100 baked rows and no core), E3.4 lever arms n=15 (counts at >= 15 ms).

## Part 4. First-start core RSS

- 403 MiB is `rss.phases.sweep.core.max`. The gate key `paged-ltr-2000.rss.all.core.max` reads 421,460 / 422,156 / 426,072 KB on the three current-code labels. [M]
- `9876559` changes one line: `-Xmx256m` to `-Xmx128m` in `core/server/build.gradle.kts` `applicationDefaultJvmArgs`. Not an ancestor of HEAD.
- Measure without a commit: `BENCH_CORE_ENV='JAVA_OPTS=-Xmx128m'` (start script appends JAVA_OPTS after the defaults; `bench.sh:70`). Prove with `MIHARCHY_CORE_OPTS=-XX:+PrintCommandLineFlags` (MaxHeapSize in core.log). [I]
- Risks to read in the same runs: OutOfMemoryError under the 64 MiB decode cap (Thumbnail.kt:75-81), slowsave fetch p99 and max, Up next, Updates, coldstart covers, 5000w.
- Arms: none, x128, x192, interleaved 5 rounds x 3 counted reps, paged 2000 ltr; plus the risk scenarios. Report only; the call is the owner's.
