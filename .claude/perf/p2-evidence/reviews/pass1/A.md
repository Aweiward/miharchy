## Findings

### 1. [critical] The webtoon-blank gate cannot fail, and the native blank counter is the item grading itself
**Location**: gates.json `strip-2000w.stripScroll.blankSamples`; steps/prelude.js `B.blankPages`; native/src/pagesurface.cpp `blankInView`, `RenderSide::beforeRendering`; decisions.tsv rows 101, 106; draft section 4 Targets ("webtoon blanks, 0 ... Met. The gate is weak").
**Finding**: The brief asks for "webtoon blanks 0" as a gate that fails the build. Row 101 shows the strip scenario never crosses a page fetch. Row 106 promised "add a fling-speed strip run so the webtoon blank target can fail". gates.json has no such key. The `slices` fixture, scenario and `fixture-slices.py` exist, but no key gates them. Two more weaknesses stack on top of that:
1. On the native path, `blankPages()` calls `surface.blankInView()`, a count the surface under test keeps itself.
2. `beforeRendering` runs `up.insert(c.id)` for every queued commit even when `rhi && cb` is false and no upload was recorded (pagesurface.cpp:356-372). A tile can therefore count as "up" with no pixels on the GPU.
The draft itself says the QML view "draws nothing, and its blank counter says 0" for a 29,000 px page, so the counter has already been wrong once.
**Evidence**: [measured] p2-s2fx-gate-on strip-2000w: `stripScroll.native.decodes` 2 (2-3), `blankSamples` 0 on every rep, so the scroll decodes two pages. [measured] gates.json has 52 keys and none names a slices or fling scenario. [inferred] The `up`-without-upload path comes from reading the code; no run was made to trigger it.
**Suggestion**: Gate the slices fling run. Count blanks from a pixel readback or screenshot, not from the item. Set `up` only after a recorded upload.

### 2. [critical] "Passes every gate" is true only because native-only keys were set at achieved values. The default flip and several "Met" rows rest on it
**Location**: decisions.tsv rows 183, 190; gates.json `native: true` rules; draft section 4 "Targets" table.
**Finding**: Row 183 flips the default to native because the "flag-on gate passes". The brief allowed that only once the surface "passes every gate" and every target becomes a gate. Row 190 set the native keys "at the best measured numbers plus a margin", and it gates "targets out of reach ... at the real number". So the gate is a regression bound, not the target. Against the targets:

| target | HEAD data (p2-s2fx-gate-on, n=5) | gate bound, median / worst |
|---|---|---|
| turn p99 <= 1 ms | 1.22 / 1.32 / 1.29 ms (ltr / rtl / vertical) | 1.5 / 8 |
| worst-of-15 <= 4 ms | worst per-mode p99 2.38 / 2.48 / 2.18 | 8 (twice the target, 3x the observed) |
| webtoon first page < 60 ms | opentrace-webtoon `shown` median 62 (57-69) | 65 / 90 |
| paged window RSS | 375 MB, the same as QML (381) | 430 / 490 |
| paged VRAM | 228 MB | 240 / 260 |

The draft's targets table calls the webtoon first page "Met at the bound. Borderline at 60". A median of 62 does not meet "< 60", so that row is wrong. It reports the worst-of-15 as "Met for rtl only" using stale `int3` numbers (4.70 / 3.79 / 7.31). The HEAD gate data above gives 2.2-2.5 for every mode, so the draft contradicts its own final gate. The draft's "every mode: Met" row is true only at gate bounds.
**Evidence**: [measured] The `summarize.py p2-s2fx-gate-on --gate gates.json` output gives the values above. [measured] gates.json `paged-*.turns.paced.p99` native rule `{max:1.5}` and `{max:8, of:worst}`.
**Suggestion**: State beside each native row: target, measured, gate bound. Do not say "every gate" for the default flip. Say which targets are unmet and ask the owner for the flip. The brief puts QML's end of life in the owner's hands, and the flip is its precondition.

### 3. [critical] First-start targets are ungated, and their "Met" status at HEAD is unmeasured
**Location**: draft section 3 "Where the targets stand"; gates.json; draft notes 10, 18; decisions.tsv rows 49, 104, 115, 136.
**Finding**: The brief's item 3 targets are chapter open <= 201/85 ms, core RSS <= 321 MB, zero blank covers while scrolling, and Updates at 226 <= 163 ms. Only the last has a key (`updates-226`). gates.json has no first-start key for chapter open, core RSS or blank covers. Every gate key uses the `*w` grid-file fixtures, so the first-start fixtures (lib-2000, lib-5000) are not gated.
The draft marks chapter open "Met" with `p2-s3n-l1`, a tree from before the native, cold-start and Updates merges. Draft note 10 admits "None is a HEAD run". Two of the four targets are admitted unmet (RSS 484 vs 321, blanks 98 of 99), and a build never fails on them.
**Evidence**: [measured] p2-r2-* and p2-s3-*: core RSS paged 506-547 MB against base-v2 338, and blank samples 98 in every arm against 17 for base-v2. Base-v2's 17 is an artefact: it takes 17 samples because its p99 frame is 407 ms. [measured] gates.json has no key on any `*-2000` or `*-5000` size without the `w`.
**Suggestion**: Add first-start keys at least as non-regression bounds. Re-run the first-start rows on HEAD before the report says "Met".

### 4. [warning] The gate record does not cover the stack, and the stack's own file is missing a pass row and a fail row
**Location**: .claude/perf/gate-runs.tsv (p2-s2); decisions.tsv rows 73, 107, 128-131, 162-163, 185, 188; gate-of.sh.
**Finding**: I recomputed gate-of.sh's code and bench hashes for the 84 commits in e327a78..HEAD with the HEAD formula, read through `git ls-tree`, and matched them against every passing row in the p2-s2 and phase2 files. 75 of 84 commits have no matching passing row. They include the whole cold-start, Updates, key-path and native stage 1-3 span. Only d16c2d6..dc4c09f, 84c48dc, 00dba33, 92dd0a6, 0ef20da and a8897f5 match.
HEAD is covered only with `BENCH_NATIVE=1`. The QML page view has no passing row at HEAD. Its last row, `p2-int4-gate-off` at 8584ed8, fails 4 keys, three of them jank keys, and was run on an older bench hash.
The stack's committed gate-runs.tsv also lacks two rows that decisions.tsv cites:
- `p2-gate-1c57b3c`, a pass at 84c48dc (row 107), exists only in phase2/.claude/perf/gate-runs.tsv.
- `p2-gate-d29cf9c`, a fail with 2 failed keys (row 162), exists only in worktree p2-c3s/.claude/perf/gate-runs.tsv.
Neither is in p2-s2. The record that ships omits the failing gate on the stack's tip at the time, and its pass row.
**Evidence**: [measured] Python reimplementation of gate-of.sh. It reproduced 8e18121b6777 and 7736d1188810 for 0ef20da, which match the p2-s2fx row. The three `gate-runs.tsv` files were diffed.
**Suggestion**: Either state "gated at chosen points" in the report, or copy all rows into the committed file. Run a QML-mode gate at HEAD, or declare the QML fallback un-gated.

### 5. [warning] Updates "< 100 ms" is the first frame with 30 rows. The whole list takes 167-169 ms, and the author kept the trade that the library head lost
**Location**: decisions.tsv rows 158, 171, 173-175; gates.json `updates-2000w.updates.ms` / `updates.full`; draft "Your calls" 7.
**Finding**: `updates.ms` = 95-96 with `updates.rows` 30 of 5,498. The full list lands at 167-169 ms (the key allows 200 median, 230 worst). Without the head the first frame is 119 ms and the whole list 104 ms by signal (123 ms by frame). The 100 ms target is met only with the head. Row 174 says dropping it is "a taste call, not mine", yet the head stays on the stack. The library head, the same trade (earlier rows, later whole list), was moved off the stack to the owner's branch in row 156. The Updates head also leans on `Model.listChanges`' growth path, which the author's own revert removed. It cost 465 ms until a full-list key found it (rows 173, 178).
The whole numbers mix metrics. 167 is `fullSignal`. For head=0, 104 is `fullSignal` and 119-126 is the frame-based `full`. Row 174's "63 ms later" is 44 ms on frame-based numbers.
**Evidence**: [measured] p2-h0f-head-{a,b}: first 95-102, fullSignal 165-174. p2-h0f-h0-{a,b}: first 116-122, full 119.5-126, fullSignal 101-107. p2-upd4-r6-d: `updates.rows` 30.
**Suggestion**: Apply one policy to both heads, either both on the owner's branch or both kept with the same disclosure. Quote one metric for both arms.

### 6. [warning] Cold-start numbers are measured with a warm QML cache and a warm core list cache. The user's first launch pays neither saving
**Location**: bench.sh:197, 218, 189; gates.json `coldstart-*`; decisions.tsv rows 34, 105, 129; draft section 5.
**Finding**: Reps 1..n start with the compiled-QML cache filled by rep 0. The cache lives in `$XDG_RUNTIME_DIR` (tmpfs), so every login starts empty, and the first launch of a session is the "empty cache" row. Row 105 itself says "empty cache on tmpfs = today (642/877)". The warm "498 / 724" and the gated firstFrame 249 ms (target 320) apply to a second or later launch.
Core's list cache is also warmed (`api library.list` before t0), though row 34 measured that "the first open after login or after reading is a miss". There, rows were 1,004 (base) and 1,000 (HEAD), and fd49064's gain was gone.
None of this appears in a gate. The first-frame ceiling of 320 ms would fail on an empty cache, where the first frame is 375-382.
**Evidence**: [measured] p2-s5c2-{today,warm,empty}-*: rows 646 / 498 / 642 and firstFrame 374-380 / 234-242 / 376-381. p2-s2fx-gate-on coldstart-2000w firstFrame 249 (247-290).
**Suggestion**: Gate (or at least report) the empty-cache first launch next to the warm one. State in the report which one "cold start" means.

### 7. [warning] Step 5 cold-start work that stayed has no measurable benefit. The 300 ms target is missed by 220 ms at HEAD
**Location**: decisions.tsv rows 129, 156, 165; draft section 5 "Cold start rows in 300 ms".
**Finding**: After the head-of-rows commits left the stack, `b216db0` ("request first") is the only rows change kept. Row 165 measured base 532, b216db0 527, tip 524 in one session. A 5-8 ms gain sits inside the 522-561 range (n=3 x 2). HEAD rows are 523 (522-530) against a 300 ms target. The only large rows gain, the 646 -> 498 cache lane (row 105), needs a warm cache (finding 6). Row 129's headline "493 -> 376" was the trio that has since been reverted.
**Evidence**: [measured] p2-csb-*: rows 539/529 (upd), 528/522 (b216), 524/523 (tip). p2-s2fx-gate-on rows 523.
**Suggestion**: Say plainly that HEAD's cold-start rows are about at e327 plus cache. Do not attribute gains to b216db0.

### 8. [warning] Row 117 / 124 conclude "numbers equal" from data that shows a shift
**Location**: decisions.tsv rows 117, 124 (p2-bfix-old vs p2-bfix-new).
**Finding**: Row 117 says "no number moves beyond run-to-run noise" and row 124 says "numbers equal". Its own figures give a paged ltr `open.ms` median of 77 against 115 ms (+38 ms, +49%). The turn p99 median is 1.85 against 2.63 (+42%). The ranges overlap (72-138 vs 91-136), but n=5 on a bimodal metric (71-76 against 135-138) cannot show equality. A bench fix "must not change what it measures". The sampler change touches only `bench.sh` and `collect.py`, so a +38 ms shift deserved an explanation or a bigger n.
**Evidence**: [measured] p2-bfix-old open.ms 75.7, 138.4, 76.8, 71.8, 138.3. p2-bfix-new 115.0, 135.9, 91.3, 104.0, 126.7. Same rev 0e6041d.
**Suggestion**: Re-run n=10 interleaved, or word the row as "no shift shown at n=5".

### 9. [warning] The committed report's section 1 describes the fsync guard that 4f164f5 replaced. The guard sees only core's own fsync
**Location**: 04-phase2.md section 1 item 3; collect.py:49-57; summarize.py `fsync.window`; bench.sh:222 (window-fsync.tsv).
**Finding**: Section 1 (committed) says the check "fails any run whose core fsync reaches 50 ms. This check is the proof that no flush lands in a measured window". Since 4f164f5 it fails only a core fsync that overlaps t0..t1. A 53 ms core fsync before the window is a note. The "proof" wording overreaches. The shim sees only core's fsync and fdatasync calls. It does not see the window's own fsyncs (`window-fsync.tsv` is written and never read), Qt's cache writes, or a btrfs commit triggered by other writers. Positive controls exist (row 192: 87.5 ms and 3,303 ms fire), but each has n=1.
The scoping argument itself holds. [measured] In p2-s2fx-gate-on, every core fsync >= 30 ms starts 1.4-1.76 s before t0.
**Evidence**: [measured] runs/p2-s2fx-gate-on/*/core/fsync.tsv against t0. [measured] results/p2-bfx-ctl{1,2,3}: fsync.window 87.5 / 9.9 / 3303.
**Suggestion**: Reword section 1. Read `window-fsync.tsv` in `collect.py`, or drop the claim that the window is covered.

### 10. [warning] Memory claims: the native surface does not lower reading RSS, and the VRAM "floor" proof is weaker than stated
**Location**: decisions.tsv rows 166, 176, 187; draft section 4 "The memory floor", "Targets".
**Finding**: Row 166 says "best real reading number stays the native surface's". At HEAD, paged window RSS is 375 MB native against 381-383 QML (-2%). Core is 217 MB. VRAM is 228 MB against 196-203 (+26 MB). Window plus core is about 590 MB while the floor sum is about 300 MB. The proven floor (Qt window 122 MB + idle JVM core 178 MB) only shows 100 MB is out of reach. The product sits 290 MB above its own floor, and the "release the library while reading" lever (row 166's "structural" next step) was not tried.
On VRAM, the measured empty-window floor is 90.9 MiB (86.9 by memfloor2, 105.6 by memfloor), which is under 100. "Out of reach" rests on the library view (145 MiB), the 32 MiB atlas and slabs, and a native demo with no library at 177 MiB. Atlas size (-13 MiB) and spare nodes (-11 MiB) are "next levers", not trials. That shows the product does not reach 100. It does not prove the target unreachable. The rows also mix MB and MiB (finding 14).
**Evidence**: [measured] p2-s2fx-gate-on paged-*: rss.max 372-376 MB, vram.max 227-229 MB, core.max 212-220 MB. p2-trim-s2 (QML, d80b447) sweep rss 373 MB.
**Suggestion**: Report the native-vs-QML RSS delta as about -2%. Label the VRAM claim "not reached by this structure", not "unreachable".

### 11. [warning] `QV4_GC_TIMELIMIT=1` ships process-wide with thin evidence, and survives a Qt upgrade onto the slower QML path
**Location**: window/native.sh; window/miharchy `window_env`; decisions.tsv rows 160, 167; draft "Your calls" 8 / known gap.
**Finding**: native.sh exports the variable whenever the module's qmldir exists, so it covers the whole Quickshell window. Outside the reader it was measured once, "one pair n=3 (coldstart, library scroll) found no cost". It is not on the owner's-calls list as a call. Row 167: on the QML view it moves chapter open from 70-73 to 93-110 ms (n=5). After a Qt upgrade the module is refused (`builtQt != runtimeQt`), the QML view draws, and the variable stays exported until Setup rebuilds. Those users get the +35 ms open and none of the native benefit. The launcher does not compare Qt versions.
The same decision also says to drop the idle `gc()` because its gain was "a cost moved out of view". Yet `a7f5b6a` keeps an explicit `gc()` after the first library on burst-p99 evidence of n=6 (4.38 [1.18-5.97] -> 1.69 [1.13-2.58]), with wide overlapping ranges.
**Evidence**: [measured] p2-dec2-ctl2 vs p2-dec2-tl1 open.ms 135.4, 69.6, 72.4, 72.9, 70.1 vs 138.1, 92.9, 107.1, 109.9, 108.9.
**Suggestion**: Have the launcher compare `NativeInfo`'s built Qt (a file written at build time) with `qmake -v` before exporting. List the process-wide GC change as an owner call.

### 12. [warning] No native run on Hyprland, the user's compositor. The default shipped on headless sway
**Location**: draft section 4 "Not checked" and draft note 17; verdicts.md ("Vulkan, Hyprland untested"); `window/miharchy` (special-workspace toggling).
**Finding**: Every native number comes from the bench's headless sway with the GL renderer. Vulkan has one run. Hyprland has none. The Miharchy window is shown and hidden through `special:miharchy`, which exercises the scene-graph release path (`texturesLost`, `Root::~Root`). ASan runs covered hide/show on sway. The default flip (row 183) did not wait for that.
**Evidence**: [measured] Reading verdicts.md, sg2-report and draft note 17. No Hyprland run exists in the sources.
**Suggestion**: Make the flip conditional on one Hyprland run, or put it on the owner's list.

### 13. [warning] Gate bounds are fitted to what two trees measured, so most keys detect drift and not target misses
**Location**: decisions.tsv row 85 (`worstbounds.py`: 1.25 x the worst rep seen); gates.json.
**Finding**: Worst-rep bounds were set from the e327a78 and phase2 runs. The QML turn p99 bound is 16 ms against an observed 1.8-2.4 (8x slack). `paced.max <= 50` has 20-40x slack. A QML regression from 2 ms to 15 ms passes. Native `transition.ms` is bound at 20/25 against 3.76 (3.63-18). The per-mode worst jank bounds are 18, 19 and 23, tuned to the worst rep each mode showed that day. Row 85 says the user "asked for worst-rep checks on every gate". Slack that large does not check anything.
**Evidence**: [measured] gates.json against p2-s2fx-gate-on and p2-e327.
**Suggestion**: Bound the native keys at 1.5x the observed worst. Leave QML-mode keys as a coarse tripwire and say so.

### 14. [nit] Report claims worth correcting, and the "decisions" trail has small gaps
- Draft note 18: "the 52 native gate keys". gates.json has 52 keys in total, 16 with a native rule (32 native rules of 108).
- Row 177 mixes units: window RSS in KB/1000 (373.6) and core in KiB/1024 (218.0 = 223,276 KB). The report prints both as "MB".
- 04-phase2.md section 1 says "Every gate runs 6 reps", which is 1 warm-up and 5 measured. The slow-save arena rows (p2-ss-*) are rep 0 of five labels, not 5 reps of one.
- Row 83: the stray WAL/shm files in fixtures lib-2000 and lib-2000w were written by the author's own `sqlite3 -readonly`. 18 p2-e327 runs copied them. The author removed them later (row 88), so the fixtures are consistent again. They were still polluted while the baseline runs were taken.
- Row 102: a lane deleted its own bench labels from runs/ and results/ (irreversible). Rows 91, 100 and 132 ran lanes at sonnet@xhigh and opus where pstack-models says sonnet@high. Row 91 discloses the departure and gives its reason.
- The bench hash (gate-of.sh `--bench`) covers bench-miharchy and gates.json. The bench runs `verify-miharchy/scripts/patch-window.py`, and the code hash excludes `shell/`. A change to either leaves every gate row valid.
- Decisions-row evidence for "suites at every commit" (rows 73, 95, 137-141, 152, 163, 180, 188) sits in uncommitted scratchpad logs. The top-level logs name 14 of 84 commits. Rows 163, 180 and 188 give suite results for the merge tips only. [inferred] The rail "both suites at every commit" is not demonstrated in the repo.
- docs/agents/plugin.md still says the launcher finds the pid with `quickshell list -j -p window`; the launcher now uses `-p shell`.

### 15. [nit] Row 92: Up next's tie order changed, decided by the author
**Location**: decisions.tsv row 92; UpNext.kt.
**Finding**: Ranking ties now break by (title, id). The old QML `Array.sort` was unstable ([measured] stable=false), so the old order was nondeterministic, which supports the change. The rails say no behaviour change without a test or measurement. UpNextTest and the golden match are that test. It still changes what a user sees at the head of Up next for exact ties, and it was decided inside the lane. It should appear under "Your calls".

### 16. [nit] Core: FFM turbojpeg path has no size cap, and its JDK floor is unaddressed
**Location**: core/.../Thumbnail.kt `turboDecode`, `pinMallocThresholds`.
**Finding**: `pixels = allocate(w*h*3)` comes from a remote source's JPEG header. At the smallest DCT scale a hostile 65535 px image would allocate hundreds of MB of native memory outside `-Xmx` (this guard is `multiplyExact` only: it catches int overflow, not size). The old ImageIO path read with subsampling. `java.lang.foreign` is preview in JDK 21 and final in 22, while the README promises "JDK 21+" and row 177 uses that very floor to reject `TrimNativeHeapInterval`. Failures fall back silently to ImageIO, so there is no crash, only a silent loss of the fast path. [guess] on both counts; no run made.
**Suggestion**: Cap w*h before the allocation. Put the FFM floor in the same "JDK floor" call as row 177.

## Rows checked
Checked against raw data (results/, runs/, source) or code. "ok" means the cited number reproduces and the conclusion follows.
- 5 ok (base-v2 Updates 2000 errors, 8.2-11.7 s on p2-base)
- 40 unchecked
- 45 ok (blanks 14 (0-19) -> 0 on gate-final / strip-synced)
- 57 ok (bench.sh:209-213)
- 66 ok (recomputed from p2-ss-*: 4045 / 6956 / 2.3 / 6.0 / 8.6 and 6125 / 11547 / 2.0 / 5.6 / 13.2; e327 3998; B 1991 / 4040)
- 73 unsupported (no per-commit gate rows for 75 of 84 commits; see finding 4)
- 78 ok
- 80 ok
- 84 ok (gate-runs 04:03:27Z fail 8 / pass)
- 85 ok but fitted (finding 13)
- 100 ok (verdicts.md)
- 104 ok
- 105 ok (rows 646 / 498 / 642; 866 / 724 / 877)
- 107 unsupported in p2-s2's gate-runs.tsv (row exists only in phase2's)
- 109 ok
- 114 ok (639 / 652 / 672)
- 117 numbers ok, conclusion unsupported (finding 8)
- 118 ok
- 124 unsupported (see 117)
- 129 superseded by 156 (wording stays; table of 129 is the reverted trio)
- 142 ok
- 151 ok
- 156 ok (c3m2: whole 538 / 534; rows 413 / 412)
- 158 ok (201 -> 124, 85 -> 52)
- 159 ok (389 -> 334 on rss.all; 9.4 -> 11 p99)
- 162 ok (frames >= 17.8 in 6 of 10 gate reps; 2 of 5 ctl)
- 165 ok
- 166 ok on numbers; the "best real reading number" conclusion is unsupported (finding 10)
- 167 ok (open.ms 70,70,72,73,135 -> 93,107,109,110,138)
- 171 ok (121 (125) -> 95 (101))
- 172, 174 numbers ok, metric mixed (finding 5)
- 175 ok (p2-base updates-2000 state error)
- 177 ok (units mixed)
- 182 unchecked
- 186 unchecked (GC counts not recomputed)
- 189 ok (offsets -1480 to -1760 ms before t0 in p2-s2fx-gate-on)
- 190 ok (gates.json keys read)
- 192 ok (87.5 / 9.9 / 3303 ms; n=1 each)
- 193, 194 internal consistency only
