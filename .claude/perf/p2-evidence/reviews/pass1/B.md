## Findings

### 1. [critical] Worst-of-15 is called "out of reach", but HEAD meets it by the trail's own definition; the gate admits 2x; burst and sweep turns have no key
**Location**: decisions.tsv line 190; draft sections.md:178 and :186; gates.json `paged-*-2000w.turns.paced.p99` (native worst 8)
**Finding**: The trail defines worst-of-15 at todo.md:47 as the worst per-run paced p99 over 3 modes x 5 reps. By that definition, all four native gate labels at HEAD's code meet the target of 4 ms. Row 190 still lists "worst-of-15 <=4" with the targets that are out of reach. It sets the native worst bound at 8 ms, which lets a 2x regression pass. The draft :178 says "Met for rtl only". It cites `int3` (a0c16f8, two stages before HEAD) and uses a different statistic: the worst turn of any kind per mode. Its ltr 4.70 and 5.65 are sweep maxima. Its rtl 3.79 and vertical 7.31 are paced maxima. By that composite, HEAD still meets 4 ms in 3 of 4 labels; int4-gate-on ltr reads 4.33. Burst and sweep turns have no gate key. Stages int1 and int2 regressed exactly there: burst p99 6.91 against 1.42, and worst of 20 7.18 against 1.77 (draft :160-161). Draft :186 has a {FINAL} cell for HEAD pending. But the verdict at :178 and row 190's choice of bound are already firm.
**Evidence** (measured):
- Trail definition (paced p99), worst over 15 reps, at code hash 8e18121b6777:
  - int4-gate-on 2.41.
  - on2 3.63.
  - on3 3.96.
  - s2fx 2.48.
  - All 20 reps: 3.96.
  - int3-gate-on: 3.98.
- Composite (max of paced, burst and sweep `.max`), per label as ltr / rtl / vertical:
  - int4-gate-on: 4.33 / 3.36 / 2.89.
  - on2: 3.29 / 3.15 / 3.96.
  - on3: 3.96 / 3.16 / 3.69.
  - s2fx: 3.64 / 2.86 / 2.18.
- The draft's ltr 4.70 is p2-int3-w15-r3 rep 4 `sweep.max` 4.696. Its 5.65 is w15-r1 rep 2 `sweep.max` 5.648. No native run has a paced p99 of 4.70 or 5.65. A search over every p2-* result, p2-fin-* left out, found none.
- Row 190 cites int3, on2 and on3 itself.
- `paced.p99` equals `paced.max` in every w15 rep (30 turns), so "turn p99 <= 1 ms" is a statement about the slowest turn.
**Suggestion**: Pick one definition and write it down. Report HEAD as met (trail definition) or borderline (composite: ltr 4.33 in 1 of 4 labels). Gate the worst rep at about 5 ms on max(paced, burst, sweep), not at 8 on paced only. Stop citing int3 for HEAD.

### 2. [critical] The webtoon-blanks gate passes while it measures nothing, and the draft calls the target "Met"
**Location**: steps/strip.js (SPEED 2500, SECONDS 10); gates.json `strip-2000w.stripScroll.blankSamples`; decisions.tsv lines 101, 106; draft :182-183
**Finding**: The gated strip scroll never reaches a page that still has to arrive, so blankSamples is 0 by construction. Row 101 found this and asked for "an honest webtoon scenario". Row 106 promised a fling-speed run. Neither became a gate key. `strip-slices-2000s` exists only in the p2-sl-* and p2-int3-sl-* labels. The draft still marks webtoon blanks "Met" and every mode "Met". Continuous vertical, spreads and zoom have no gate scenario at all.
**Evidence** (measured): every rep of p2-s2fx-gate-on and p2-int4-gate-on2 strip-2000w shows `pagesInView [0,1]`, `native.decodes` 2-3 and `fetches` 3. The 99 samples are all 0. That the decodes happen at open is inferred: the counters are totals for the run. gates.json has no `strip-slices` key and no fling scenario. The bench steps folder has no fling step.
**Suggestion**: Gate strip-slices-2000s (native decodes 8 in p2-int3-sl-on) and add a fling speed. Until then, mark the target "not gated", not "Met".

### 3. [critical] The rail "all gates at every commit" does not hold, and the report does not say so; HEAD's QML fallback has no passing row
**Location**: gate-runs.tsv; gate-of.sh; decisions.tsv lines 131, 169, 185, 188
**Finding**: Under the current gate-of.sh, 8 of the 84 commits in e327a78..HEAD match a passing row: d16c2d6, 0a7d567, 03de300, dc4c09f, 00dba33, 92dd0a6, 0ef20da and a8897f5. Each change to the hash formula, such as adding native/ and the native suffix line, cut off the older rows. Example: p2-int3-gate-on's recorded code hash 374769cd975a matches neither of today's hashes for a0c16f8 (402449534db2 native, ab77e7cce1e1 QML). Rows 131, 169 and 185 replaced the rail with "one gate at the tip" to save lock time. The owner was not asked. Also, `gate-of.sh <rev>` without `BENCH_NATIVE=1` computes the QML hash, and no QML row passes at HEAD's bench. The shipped fallback (no module, Qt mismatch, or `MIHARCHY_NATIVE_PAGES=0`) therefore has no pass at HEAD. The draft (:163) and rows 186 and 193 do say that the flag-off gate fails. Neither 04-phase2.md nor the draft says how many commits are covered, or that the per-commit rail was relaxed.
**Evidence** (measured):
- The only pass at bench 7736d1188810 is p2-s2fx-gate-on (native). p2-int4-gate-off and p2-s2m3-gate-off fail on the jank keys.
- A paced jank frame of 16 ms or more falls on turn index 9 in 22 of 45 QML reps on d29cf9c, f284cb2 and 8584ed8. One more rep (d29cf9c rtl rep 5) hits only index 28. Base-v2 has 0 of 15. e327 has 0 of 15 at index 9; its one hit is at turn 1.
- QML gate-off jank p99 medians: 18 / 14 / 17 ms. e327: 13 / 13 / 13.
- I recomputed the hashes read-only and ran no gate-of.sh.
**Suggestion**: State per-commit coverage in the report, and put the relaxation to the owner as a call. Run the final QML gate at HEAD's bench before the fallback is called kept.

### 4. [warning] Gate bounds come from the runs they then judge, and most of the owner's targets have no key
**Location**: gates.json; decisions.tsv lines 188, 190; draft :76, :180, :201-202
**Finding**: Row 190 sets the native keys at "the best measured numbers plus a margin" from int3, on2 and on3. It then reports "keys pass on int3/on2/on3". For those three labels the check is circular. p2-s2fx-gate-on is the only independent pass. Row 188 merged stage 4 because the surface "passed every gate key". Those were the QML-era keys; the native keys came in the same minute (21:03:07Z). gate-runs.tsv records all four int4 rows as `fail`.
The following owner targets have no key:
- First-start chapter open (<= 201/85 ms): no non-w paged or strip key.
- Core RSS (<= 321 MB): no key anywhere. The draft :76 shows 484 MB.
- Blank covers at first start.
- Updates at lib-226w.
- A native paged window RSS key: native shares the QML bound of 430k/490k kB.
Several keys sit well above their targets: cold start rows 600/650 (target 300), library p99 10.5/11 (target 8), Updates at 2,000 worst 115 (target < 100), slowsave max 50 (idle max is about 8). Some of these are owner calls (ADR 0010, head of rows). The rail is "every target fails the build", not "gate at the real number".
**Evidence** (measured): gates.json key list. Paged sweep window RSS: native 371-375 MB against QML 372-374 MB on the same tree (int4 on2/on3/s2fx against gate-off); e327 382-384. Paged VRAM: native 227-229 MB against QML 203-205 MB. So for paged reading the surface saves no RAM, and a native regression of +50 MB passes the gate. The draft does not say that paged RSS is equal; it says only that strips are lower.
**Suggestion**: Add first-start, core-RSS and native-paged-RSS keys. Mark keys that cannot meet their target as such in gates.json, so a reader cannot take them for the target.

### 5. [warning] Page reads queue behind Up next and Updates on one reader thread; the report says "a save never waits" but not this
**Location**: core/.../Database.kt:48 (`read` = `readers[0]`); Browse.kt:357 `archive()` (every page fetch), Browse.kt:376 `pageList`; Library.kt:96-102 (`upNext`); Updates.kt:109, 122; 04-phase2.md:165; decisions.tsv line 93
**Finding**: Every page fetch runs a `db.read` lookup on the same single-thread reader that ranks Up next and reads update.list. The Up next ranking takes about 155 ms. `readParts` uses all 4 readers; `read` uses only reader 0. A page fetch that arrives during the ranking (peek, the `n` key at the catch-up stop, the next-chapters menu) waits for it. The comment at Library.kt:96 says "It reads on its own connection, so a save never waits for it". That is not true: it shares the page route's connection. slowsave uses one sequential keep-alive client and only `/api/page` during a save, so it cannot see this contention. The native surface keeps up to 4 fetches in flight (kMaxFetch).
**Evidence** (inferred from the code; not measured): the code path above. p2-s5u-after2 measures upnext at 155 ms (152.9-159.7, n=5).
**Suggestion**: Give page lookups their own reader, or cache `download_path`. Correct the comment and section 5 of the report.

### 6. [warning] Chapter open and next chapter still wait on the writer behind a save
**Location**: Browse.kt:362 `readState` (`db.run`); Browse.kt:348 (`pageList(id, fresh = false)`, `awaitCount` defaults to true); Browse.kt:401-402
**Finding**: `chapter.pages` always reads the saved page on the writer. For a source chapter whose page count changed, it also writes the count on the writer before it replies. A 2 s save therefore adds up to 2 s to an open or a transition. Row 67 chose this for correct resume, and that choice is defensible. But no scenario measures it: slowsave times only `/api/page`. The headline "pages never wait on the database" is read as covering opens.
**Evidence** (inferred from the code).
**Suggestion**: Pass `awaitCount = false` from chapter.pages. State the open-during-save cost in the report, or time it in slowsave.

### 7. [warning] Row 189 gets the cause wrong: the start-up fsyncs come from migration 0008 on stale fixtures, and the guard's positive control cannot fire at HEAD
**Location**: decisions.tsv lines 189, 192; commit 4f164f5; core/.../db/0008-chapter-upload-index.sql (f65a030)
**Finding**: Row 189 blames "core's start/warm-up commit". The fsyncs start with f65a030 (CREATE INDEX). The fixtures predate that migration, so every run on HEAD builds the index and commits at core start, before t0. That start-up commit absorbs the folder flush. This is why p2-bfx-ctl2 (a legacy copy on HEAD) produces only a "note". The control for the very failure the owner asked about (the 2602fdd flush) is therefore untested on HEAD. The guard change was motivated by this harness artifact.
**Evidence** (measured):
- In the 6 named gate labels, 79 core fsyncs of 30 ms or more land 1.18-1.70 s before the first rss sample (median 1.49 s). The row says 1.2-1.5 s.
- p2-gate-1c57b3c (84c48dc, no 0008): no core fsync.tsv in updates-2000w-2 or coldstart-2000w-2.
- p2-gate-d29cf9c (has f65a030): 5 core fsyncs in each, up to 23 ms.
- p2-s2fx coldstart-5000w-2: 53 ms on the WAL about 1.4 s before t0.
- Row 110's base and +index arms (the same bench): p2-s5d2-b1 (no index) has no core fsync.tsv in any updates-2000w rep. p2-s5d2-a1 (+index) has 5 core fsyncs in every rep, up to 31.5 ms.
**Suggestion**: Rebuild the fixtures at the current schema and rerun ctl2. Correct the cause given in row 189.

### 8. [warning] GATE_SKIP_RUN stamps one tree's hashes on runs made by other revisions; one gate label mixes revisions
**Location**: gate.sh (GATE_SKIP_RUN); gate-runs.tsv rows for p2-gate-2f10b59; decisions.tsv lines 73, 77, 84
**Finding**: In p2-gate-2f10b59, 12 scenarios ran at a573ddc (19:38-21:06 local). slowsave ran at 03de300 (23:01). The label was then rejudged to cover d16c2d6 (22:49), 0a7d567 (22:53) and dc4c09f (23:03). gate.sh writes the current tree's code and bench hashes, and nothing checks the reps' `rev` or bench against them. A row can claim "this tree passes" for a tree that no run used.
**Evidence** (measured): the `rev` field of each scenario's 1.json and the file mtimes; gate.sh source.
**Suggestion**: Make gate.sh refuse when a rep's `rev` or bench hash differs from the hashes it stamps.

### 9. [warning] summarize.py judges whatever reps exist
**Location**: scripts/summarize.py:56, :65, :97, :108-123
**Finding**:
- No check compares n with the label's rep count.
- `_errors` is printed but never fails a gate. Examples: "no memory samples", a missed phase.
- `agg` drops reps that lack a key, so a worst-of bound may be judged on 4 of 5 reps, or on 1.
- `transition-` has native rules (20/25) but no surface-drew check, unlike paged-, strip- and opentrace-.
**Evidence** (measured): the source lines above.
**Suggestion**: Fail when n < reps or when errors > 0. Add transition- to `drew`.

### 10. [warning] Committed 04-phase2.md is stale in four places
**Location**: 04-phase2.md:20-22, :82, :89, :26-27, :165
**Finding**:
- Lines 20-22 and 82: "fails any run whose core fsync reaches 50 ms". Since 4f164f5 the check covers only fsyncs that overlap t0..t1.
- Line 89: cold start rows 794/800 (p2-e327, p2-gate-2f10b59) are the driver-tick metric (row 97). The frame-exact metric reads 682 ms for e327 (p2-cs3-e327, 2000w) and 634-641 ms for later heads (row 118). The file never mentions it; a grep for "driver" finds nothing. The draft :273 notes it; the committed file does not.
- Lines 26-27 promise a steady-state lib-226w Updates row. There is no `updates-226w` key. The scenario runs only in lane labels (p2-e327, p2-s5d-*, p2-s5d2-*, p2-upd3-*, p2-upd4-*) and never in a gate run.
- Line 165: see finding 5.
**Evidence** (measured): grep and summarize.py.

### 11. [warning] The QML view runs with QV4_GC_TIMELIMIT=1 after a Qt update, and no gate covers it
**Location**: window/native.sh:7-8; ReaderView.loadSurface (exact Qt version match); decisions.tsv line 167; draft :239
**Finding**: native.sh exports TL1 whenever the qmldir exists. After a Qt patch update, the module is refused, so the QML view draws with TL1. Row 167 measured QML open at 93-110 ms with TL1, against 70-73 ms without. The draft :239 names the gap. No gate arm runs the "module present, refused" state.
**Evidence** (inferred from the code; the open times are measured in row 167).

### 12. [nit] Row 162's "always paced turn 9" is wrong once
**Location**: decisions.tsv line 162
**Evidence** (measured): in p2-gate-d29cf9c ltr and rtl, index 9 is hit in 5 reps. A 6th hit is at index 28 (rtl rep 5, 19.0 ms). p2-dec-ctl reps 3 and 4 at 18.2 and 18.5 match the row.

### 13. [nit] Mixed MB units across rows
**Location**: decisions.tsv lines 159 and 166 (kB/1000: 389, 382.7) against lines 136, 171 and 177 (KiB/1024: 484, 212, 218.0)
**Finding**: The two units differ by 2.4%. That matters next to the 321 MB target and the kB bounds in gates.json. The draft also mixes "MB" and "MiB" (:195-196).
**Evidence** (measured): I recomputed each figure from rss.all/sweep maxima.

### 14. [nit] The first-page end point differs by about one frame between the paths, against native
**Location**: steps/prelude.js:60 (`B.pageShown`); pagesurface.cpp:366 (`up.insert` in beforeRendering)
**Finding**: Native becomes true once frame N has recorded the upload, and the waiter sees it at frame N+1's afterAnimating. QML becomes true when Image is Ready, at the frame that will draw it. So native is timed about 6 ms later. The native claims are conservative, but the 60/60 native open bound is that much tighter than it looks.
**Evidence** (inferred from the code).

### 15. [nit] On a JDK 21 runtime, the core's FFM levers may switch off without a sign (unverified)
**Location**: core/.../Thumbnail.kt:57-66, :74-91, :104-140; window/Setup.js:549 (Java >= 21); core/server/build.gradle.kts:34-39
**Finding**: Thumbnail.kt uses `java.lang.foreign`. That API is preview in JDK 21 and final in JDK 22. Setup accepts JDK 21. The build here runs on JDK 27. If JDK 21 refuses the preview API without `--enable-preview`, the code catches the error and returns null. turbojpeg covers and `mallopt` (the first-start memory fix) would then be off, with no log line. No bench runs JDK 21. Row 177 already doubts JDK 21 for another flag.
**Evidence** (guess). Unknown: whether JDK 21 rejects preview FFM calls from Kotlin-compiled classes that carry no preview flag. Nothing here tested it.
**Suggestion**: Raise the floor to 22, or test once on JDK 21 and log the fallback.

### 16. [nit] Native strip: dropped fetches keep running; the delegate has no null guard
**Location**: pagesurface.cpp:780-792 (`cancel` clears `live` only; the QNetworkReply runs to the end); ReaderView.qml:1010 (`Component.onDestruction` calls `view.pageSurface.placeStrip` without a null check)
**Evidence** (inferred from the code).

## Rows checked
57 ok
58 ok
66 ok
73 ok
77 ok
78 ok
83 ok
84 ok
86 ok
94 ok
101 ok
103 ok
109 ok
110 ok
114 ok
117 ok
118 ok
136 ok
151 ok
155 ok
156 ok
159 ok
162 wrong
166 ok
167 ok
171 ok
172 ok
173 ok
174 ok
177 ok
186 ok
188 unsupported
189 wrong
190 wrong
192 ok

Not spot-checked: lines 2-54, which predate phase 2. Lines 119-150 have only row 136.

Notes on the rows:
- Row 86's numbers match p2-ff2. Its "first frame" is the driver-tick metric, which row 118 supersedes.
- Row 101: I checked the scroll distance and the decodes at HEAD, not the page sizes, because those live in the fixtures, which are out of bounds.
- Row 117: rss.all.rss.max medians are 406.6 and 398.9 MB, which match the row's 407/399.
- Row 188: the row discloses "one harness line each". It is unsupported as proof that the surface met the owner's condition: the keys it passed carry no native bound (those came in the same minute, row 190), and gate-runs.tsv records all four int4 rows as `fail`.
