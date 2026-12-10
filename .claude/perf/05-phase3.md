# Phase 3: the gate tells the truth, no unseen work, the reader owns the machine

Branch `perf/phase3` from `1df9de0` (the baseline). The code measured here is `590ac28` (26 commits from `1df9de0`). Two later commits hold only evidence, the trail and this report: `e579c28` and the commit that adds this file. Nothing was pushed, merged or rebased. The unapproved merge `8dace0e` is untouched.

Marks. [M] measured, [I] inferred, [G] guess. "Row N" means line N of `decisions.tsv` (the header is line 1). Rep 0 is the warm-up and is never counted. Memory is MiB (KB / 1,024) unless a cell says KB. Raw runs are in `~/.cache/miharchy-bench/results/<label>/` and `runs/<label>/`. Scripts and saved outputs are in `.claude/perf/p3-evidence/`.

## What to read first

### The verdict per target

| target | verdict | number, n, label |
|---|---|---|
| The gate gives the same verdict every run on an unchanged tree | Much better, not 20 of 20 | The old procedure fails 83% of runs of unchanged code by model, and 12 of 14 baseline runs failed [M]. The adopted procedure P3 fails 3.9% by model, so 20 of 20 identical verdicts has a probability of 0.45 [I]. P3 passes all 4 held-out baseline runs (r11 to r14) in replay [M]. Section 1 |
| The gate still catches the old 180 ms webtoon stall | Met | The 55-rep stall probe on `13ac3cf` fails with 3 of 55 opens over 150 ms, worst 236.7 ms (`p3-fin-stall-13ac3cf`) [M]. Model: caught in 99% of runs [I] |
| Zero decodes that finish for a page no longer wanted | Met | `decodesStale` 0 in every rep of every native label since `2f24fc9`, 80 + 30 + 15 reps (`p3-n1`, `p3-n2`) [M]. Webtoon open runs 2 decodes, not 3 [M] |
| In-view work always runs first (the general rule) | Not built | The cut thread of `fc94ee2` is a special case: in-view work can still wait behind off-screen work in 7 places (row 264) [I by lane, from code reading]. The scheduler was not built, on your choice of the cheaper path (row 287) |
| First page worst rep under 60 ms (ltr, rtl, vertical, webtoon) | Not met | Met on paged open, not met on page shown. Paged open worst rep of 15 (3 final runs): ltr 56.6, rtl 57.9, vertical 48.2 ms; baseline 60.1, 61.7, 64.3 ms over 70 reps [M]. Page shown worst rep: ltr 74.9 ms (baseline 81.3), webtoon 84.2 ms (baseline 84.8); strip-2000w open worst 59.6 ms (baseline 70.6) [M]. The slow page-shown reps wait on a late page list (section 2) [M] |
| First-start webtoon stalls still 0 | Met | The stall probe on HEAD: 0 of 165 first-start webtoon opens over 150 ms, worst 80.9 ms (3 final runs x 55) [M] |
| readState lead (Browse.kt:363) | Killed | Core `chapterPages` takes 4.35 to 6.36 ms in all 90 traced reps, and the writer wait is at most 0.55 ms (rows 290, 303). The slow opens lose 6 to 19 ms in the window's `reader.start` (row 290) [M] |
| #433: the QML-view gate green with no bound changed | Met | Jank paced p99 median 14.07 / 13.00 / 14.88 ms for ltr / rtl / vertical, bound 16 (row 286) [M]. In the final QML gate, 15.52 / 15.11 / 15.28 ms (`p3-fin-off-r01`) [M]. The bisect premise failed: #433 is a GC phase effect, not one commit (section 3) |
| Window + core RSS while reading toward 300 MiB | Partly | An open chapter at rest: window 366.5 → 280.1 MiB, core 205.8 → 202.0 MiB, so window + core 572 → 482 MiB (memprobe p0, row 291) [M]. While turning 200 pages: window sweep max 368 → 315 MiB (gate key, final runs) [M]. Both come from jemalloc decay 0, which broke library scroll, so the value is your call (section 9) |
| VRAM toward 91 MiB | Not moved | VRAM is 194 to 196 MiB at every rung of the probe ladder, so freeing the library frees no VRAM (row 291) [M] |
| Returning to the library no slower than today | Not tested | The library unload (design B) was not built, on your choice (row 292) |
| Turn p99 at most 1 ms (key routing) | Not tried | Key routing was skipped: dispatch and keyed take about 50 µs of a 700 µs turn, and the bench calls `handleKey` directly, so no bench number would show a change (rows 260, 293) [I by lane] |
| Cold start rows under 300 ms | Not tried | Cut by the cheaper finish you chose. HEAD rows 524.7 ms median, worst rep 546.3 (baseline 520.0, 561.8) [M] |
| First-start core RSS 321 MiB | Not met, even with `-Xmx128m` | `-Xmx128m` on HEAD `9c669bb`, paged-ltr-2000, 10 counted first starts per arm: core peak median 406.5 → 344.8 MiB, worst 431.7 → 366.1 [M]. Only the turning phase gets under 321: sweep max median 399.8 → 276.9 MiB (rows 293, 305) [M]. An earlier draft quoted the two warm-up reps (302.2, 352.4) and called the target met. Grok's review caught it |
| Cross-family review | Done | Grok 4.7 judged every row from 251 to 300 against the repository and the raw JSON: 30 supported, 15 weak, 5 wrong. Rows 301 to 307 record it and the corrections. The review is `p3-evidence/reviews/grok-4.7.md` [M] |

### Disclosures

1. **The final proof used 3 native gate runs and 1 QML gate run, not 5.** You chose this cheaper path. The 14 baseline runs and the model in section 1 carry the repeatability claim. The 3 live runs only check it.
2. **The first final chain went red, and the gate was right.** All 3 native runs and the QML run on `590ac28` failed one key family, library scroll interval p99 (median 10.3 to 11.2 ms against bounds 10.2 / 10.5). The cause was my commit `9ed9375` (jemalloc decay 0), proven by an interleaved A/B (section 4). Row 292 said "no turn or scroll cost". That was true for the reader's scroll and false for the library's scroll, which the A/B did not run. Two follow-up A/Bs tried gentler settings (section 4). Each one restores library scroll and loses most of the reading win, so each failed a rule written before it ran. The allocator value is now your call (section 9). HEAD keeps decay 0 and its red key.
3. **Gates per commit.** Each code commit was gated on the scenarios it touches, on your decision (row 275). The window and core suites ran at every code commit.
4. **Baseline noise.** Runs r01 and r02 shared the machine with five read-only lanes of this session (row 261).
5. **Pre-stated rules that failed.**
   1. The #433 fix failed its own rules 2 and 3 by under 1 ms each (row 285). You chose to gate first, the gate was green, and the fix was committed.
   2. The first section 2 A/B (`p3-n1`) failed rule 2: webtoon shown worst 74.5 → 86.6 ms and slices median 39.2 → 45.1 ms. The queued plan was replaced, and `p3-n2` passed (rows 287, 288).
   3. Both gentler allocator arms failed their rules, on memory and on timing (rows 297, 299, 304).
6. **Review corrections.** Grok 4.7 found 5 wrong rows and several overstated labels. Rows 301 to 307 correct them, and this report carries the corrected numbers.

## 1. A gate that gives the same answer every run

### Why the old gate flaked (rows 257, 271, 276)

The flake is rule arithmetic, not machine noise [M]. Each rule judges the median or the worst of 5 reps against a bound. Many bounds sit inside the spread of single reps. For the four worst-of rules that flake most, the run fail rate predicted from single reps as 1 - (1 - p)^5 matches the observed run fail rate (row 271). Not every rule fits. The rtl paced median rule predicts 0.041 and observes 0.118 (row 306) [M]. A bootstrap model built from 13 design runs predicts that the old procedure fails 83% of runs. 12 of 14 baseline runs failed (86%) [M].

The keys that fail sometimes, and why (row 271; 85 reps per key: the 14 baseline runs plus the 3 `fc94ee2` runs, `p3-evidence/gates/base14/rules.tsv`) [M]:

| key and rule | single reps over | predicted run fail | observed | cause |
|---|---|---|---|---|
| opentrace webtoon 2000w shown, worst ≤ 77 ms | 7 of 85 | 0.35 | 0.35 | a bound inside the spread; the slow reps are a late page list (section 2) |
| paged vertical open, worst ≤ 60 ms | 5 of 85 | 0.26 | 0.29 | a bound inside the spread |
| transition, worst ≤ 17 ms | 3 of 85 | 0.16 | 0.18 | a bound inside the spread |
| paged turn, worst ≤ 4 ms | 2 of 85 | 0.11 | 0.12 | a real tail in the code: first-call compile at turn 0 and GC (section 5) |
| harness fsync (one run, 138 ms) | 1 run | | | machine noise (row 257) |

A 1 Hz sidecar logged other processes during the baseline (`p3-evidence/noise/`). During r01 it shows other processes at 70 to 424 ms of CPU per second, 100 to 260 ms in 30 of 37 reps, mostly this session's own lanes (rows 261, 306) [M]. I did not join the sidecar against every failing rep, so machine noise is ruled in only for the fsync failure [M]. For the other keys the rep spread alone predicts the fail rate [M]. The per-key numbers are in `p3-evidence/gates/base14/rules.tsv` (85 reps) and `base14-only/rules.tsv` (70 reps, the baseline side of section 6), columns `predicted_fail`, `observed_fail`, `closest_margin_pct`. Two keys that failed once are not in the table above: r10 core RSS median 467,628 KB against 465,000, and r08 strip-2000w open 70.55 ms against 70.

### The candidates and why P3 won (rows 276 to 278)

You chose to score the candidate rules with one script on saved data, not an arena (row 273). The script is `p3-evidence/gates/rules.py`. Its output is `rules-out.txt` and `rules-ceil.txt`. Bounds are unchanged in every candidate.

| procedure | P(run fails), unchanged code | P(20 of 20 pass) | held-out r11 to r14 | old stall caught |
|---|---|---|---|---|
| P0, today: median of 5 and worst of 5 | 0.83 | 0.000 | 4 of 4 fail | 0.20 (strip-2000 only) |
| P1, rerun any failing scenario once | 0.35 | 0.000 | 2 of 4 fail | 0.04 |
| P2, worst rules: fail at once over 1.5x the bound, else fail on 2+ reps over | 0.40 | 0.000 | 2 of 4 fail | 0.17 |
| P3, P2 plus one rerun for a scenario under 1.5x that fails | 0.039 | 0.45 | 0 of 4 fail | 0.17 through strip-2000 |
| P3 with a 1.25x ceiling | 0.25 | 0.003 | 1 of 4 fail | 0.17 |
| P3 with a 2.0x ceiling | 0.039 | 0.45 | 0 of 4 fail | 0.17 |

P3 won because it is the only candidate that cuts the false-fail rate by 20x and still fails at once on a gross regression [M by model]. P1 hides the stall: a rerun lets a 1-in-20 stall pass. P3 is weaker than today on one kind of regression, one that slows 30% of reps by 20% [I, not computed by `rules.py`].

P3 has two more limits (Grok's review, row 307) [I]:
1. A median rule never fails at once. A median over its bound is close, and one clean rerun passes the run. A regression that lands a key just under its bound passes about as often as the rerun falls under it. Section 1's live proof shows one: decay 0 moved opentrace ltr shown from 56.3 to 59.7 ms, the bound is 60, and two final runs passed only on rerun.
2. The held-out replay used the next baseline run as each rerun, so it tests unchanged code only.

A fix is to compare a close key's median with the baseline distribution, not only with the bound. That is a rule change, so it is your call.

No rule can catch the old stall through today's scenarios. Only strip-2000 opens a webtoon on a first start, and the stall shows in 6 of 166 of its reps [M]. So you approved a new probe: 55 first-start webtoon opens, and any open over 150 ms fails (row 279). It costs about 14 minutes per gate run. The model says it catches the stall in 99% of runs (40 reps 97%, 70 reps 99.8%) [I]. That model uses 27 of 335 stalled opens. 75 of those reps come from a fixed run of `13ac3cf` that row 258 left out, so the rate is diluted. With the one live rate, 3 of 55, the catch would be about 95% [I]. The probe also sees only regressions over 150 ms, on first-start native webtoon opens.

P3 is built into the gate (`b9cf79a`). The judge sorts findings into hard (exit 1), close (exit 3) and note. `gate.sh` reruns a close scenario once as `<label>-rerun` and passes only on a clean rerun.

### The live proof

The final chain ran on `590ac28`: 3 native gate runs, 1 QML gate run, and the stall probe on the stalled tree `13ac3cf` [M].

| run | verdict | what failed first | the rerun |
|---|---|---|---|
| `p3-fin-on-r01` | fail | close: library scroll p99 2000w and 5000w medians, opentrace ltr shown median 60.1 against 60 | library scroll 2000w still close, so it fails |
| `p3-fin-on-r02` | fail | close: library scroll 2000w, opentrace ltr shown 60.2, opentrace webtoon 2000w shown 65.2 against 65 | library scroll 2000w still close |
| `p3-fin-on-r03` | fail | close: library scroll 2000w and 5000w | both still close |
| `p3-fin-off-r01` (QML) | fail | close: library scroll 2000w and 5000w (5000w: 5 of 5 reps over 11 ms) | both still close |
| stall probe on `13ac3cf` | fail, as it must | 3 of 55 opens over 150 ms, worst 236.7 ms | |

What this shows:
1. The verdict repeated in 4 of 4 runs, and every run named the same key family [M]. That key is a real 1.3 ms regression from `9ed9375`, proven by the A/B in section 4 [M].
2. Opentrace ltr went close in r01 and r02, and webtoon 2000w in r02. Each reran and passed [M]. Webtoon 2000w is a known noisy key (section 1). Opentrace ltr is not only noise. Decay 0 moved it from 56.3 to 59.7 ms in the interleaved A/B, onto its 60 ms bound [M]. So P3 passed a real 6% cost here, as limit 1 above describes.
3. The stall probe caught the old stall on its first try [M].
4. On HEAD the stall probe read 0 of 165 first-start webtoon opens over 150 ms, worst 80.9 ms [M].

Not shown live is 20 of 20 identical verdicts on an unchanged tree. The 4 live runs share one real regression, so they cannot show it. The evidence for repeatability is the model and the held-out replay above [I]. A clean live check needs HEAD green first, which waits on your allocator call. It would take 3 native runs (about 3.5 h).

## 2. No work the reader won't see

You chose the cheaper path: counters, and a cancel at the decode, then measure (row 287). The scheduler (design B) was built only if the targets were still missed. They were missed, but by a late page list or one late frame, which a scheduler does not fix [I]. So I recommend not building it.

| commit | what it does |
|---|---|
| `2f24fc9` | Counts decodes that finish for a page no longer wanted (`decodesStale`) and decodes stopped early (`decodesCancelled`) |
| `196dee5` | The opentrace step records the surface's stats 2 s after the page shows |
| `f5cbb7c` | A dropped page's decode stops at its next check and posts nothing. JPEG checks after the scan, before the bake and before the scale. PNG stops in its read callback |
| `47873bd`, `d724070` | Plans the strip once per pass, in the polish pass, after its delegates are placed. The first version (a queued call) cost one frame on the slices open and was replaced |

Results (`p3-n2`, 2 interleaved rounds x 5 reps, 1df9de0 against the polish-pass plan; counts also from `p3-n1`) [M]:
- `decodesStale` is 0 in all reps.
- Webtoon open runs 2 decodes and 2 fetches in 20 of 20 reps. The baseline runs 3 in 15 of 20.
- Paged open cancels 1 decode in 30 of 30 reps. That is the dropped page 2.
- Webtoon-2000 shown median 56.4 → 56.4 ms, worst 74.5 → 76.3 ms.
- Strip-slices open median 38.8 → 41.7 ms. Half of the queued plan's frame came back with the polish-pass plan. The rest stays (row 288).

**Is the cut thread the general rule?** No. It covers the strip slab cut only, and it picks the lane once, at enqueue. In-view work can still wait behind off-screen work in 7 places (row 264, `lanes/native/`) [I by lane, from code reading].

**The readState lead** (row 290). Three traced runs x 30 reps of opentrace ltr 2000w, on an instrumented scratch copy of HEAD [M]:
- Core `chapterPages` takes 4.35 to 6.36 ms in all reps. `readState` takes 0.46 to 1.29 ms. The writer wait is at most 0.55 ms (row 303).
- The slow reps (26 to 46 ms to the page list) have normal core time. The gap from the detail request to the page-list request grows from 7.5 ms to 13 to 28 ms.
- In the window, `reader.start` takes 1 ms in fast reps and 6 to 19 ms in the 5 slowest. No QML GC cycle starts before it ends, and window fsyncs are the same in fast and slow reps.
- Also seen: an `updateChapters` write (Library.kt:144) holds the writer 34 to 40 ms right after the open, in every counted rep (row 303).

The lead is killed. The root cause inside `reader.start` is not found. The next step is a QML profiler or `perf` trace of the GUI thread. The trace and its diff are in `lanes/readstate/`.

## 3. #433, the QML view's one bad frame

**The bisect** (row 281). The premise was that one commit introduced the frame. It failed. On the `1df9de0` core, the parent `cd38e73` also hits (2 of 8 reps with a paced turn 9 frame over 16 ms), `b216db0` hits 5 of 8, and `1df9de0` hits 2 of 8 [M]. Both `cd38e73` hits fell in arm a, so order may confound that count [M]. A bisect over window commits cannot localize the frame, because the core moves it too.

**The cause** (rows 282, 283). The frame is a 10 to 11 ms V4 GC on the GUI thread. It hurts a frame only when it starts inside a turn's frames, between the key and 3 frames after the page shows. Base runs 8 GC cycles per 30 paced turns, and none starts inside a turn (0 of 8 reps). `1df9de0` runs 2 cycles, and in 6 of 8 reps one starts inside turn 10 or 11 [M]. The QML view does draw worse than base, and where the GC starts is the cause, not how much it runs.

**The fix** (`ea32095`, rows 284 to 286). The reader fetches off-screen pages only after the shown page has drawn 2 frames. The allocation burst then lands between turns, not inside one [I].
- Turns with GC work: 0.75 to 1.0 per rep → 0. Reps with the turn-9 frame: 5 of 8 → 0 of 8 [M].
- The #433 gate key jank paced p99: median 17.9 → 14.3 ms, worst 18.5 → 14.8 ms (bound 16 / 18) [M].
- QML open.ms 110 → 62 ms, because the shown page no longer waits behind its neighbours [M].
- Pre-stated rules 2 and 3 failed: burst p99 median 2.07 → 3.06 ms and paced p99 median 1.77 → 2.52 ms. The rise sits in paced turn 0. Both are far below one frame [M].

## 4. The reader owns the machine

**The probe ladder** (row 291, `steps/memprobe.js`). Instead of building the unload first, a bench-only ladder frees one thing at a time under an open chapter. Window RSS / VRAM / core, MiB, median of 5 reps [M]:

| rung | jemalloc default | decay 0 |
|---|---|---|
| p0 reading | 366.5 / 195.9 / 205.8 | 280.1 / 193.9 / 202.0 |
| p1 no covers | 357.3 | 264.6 |
| p2 library hidden | 297.3 | 263.5 |
| p3 no cells | 289.0 | 238.0 |
| p4 no rows | 279.1 | 235.9 |
| p5 no data | 261.9 | 227.4 |
| p6 scene graph released | 251.9 | 214.7 |

The default arm's steps mix real frees with jemalloc's 10 s decay. The decay 0 arm gives the clean split. Freeing the whole library (p0 to p4) frees 44.2 MiB. Covers are 15.5 MiB of it. VRAM does not move at any rung. jemalloc's held pages alone are 86 MiB at p0, more than the whole library [M].

The pre-stated rule said build design B, the library unload (44 MiB). You chose option 1, the allocator setting only (row 292). The lever for B exists as a draft: `lanes/lifecycle/viewrefs.py` finds every reference to a view from outside it, and exits 1 when an unguarded one names a lazy view. Main.qml holds 19 views and 149 references (row 266).

**The allocator setting.** `9ed9375` sets jemalloc's decay to 0 in `window/native.sh`, which the launcher and the bench both source. Its first A/B (`p3-mc`, row 292) ran the reader only: paged sweep window RSS median 343.9 → 279.6 MiB, strip scroll 355.6 → 324.8 MiB, and no turn or reader-scroll cost [M]. The final gate then found a cost that A/B did not run: library scroll (section 1, live proof).

Four arms, 590ac28, 2 interleaved rounds x 5 reps each, medians (rows 295 to 299) [M]:

| measure | a, default | b, decay 0 (HEAD) | c, decay 1 s | d, decay 1 s + background thread |
|---|---|---|---|---|
| library scroll p99 2000w, ms | 9.17 / 9.20 | 10.48 | 9.16 | 9.16 |
| library scroll p99 5000w, ms | 9.37 / 9.22 | 10.59 | 9.34 | 9.38 |
| library scroll dropped frames | 9.5 | 20 | 10 | |
| paged sweep window RSS max, MiB | 364.3 / 362.3 | 315.4 | 359.9 | 352.9 |
| idle reader window RSS (memprobe p0), MiB | 366.5 (`p3-lc-probe`) | 279.6 | 358.4 | 282.3 (3 reps) |
| cold start first frame, ms | 244.1 / 260.9 | 244.0 | 250.2 | 236.9 |
| cold start covers, ms | 830.9 / 827.5 | 867.9 | 825.4 | 823.5 |
| updates 2000w, ms | 118.3 / 117.8 | 123.6 | 117.7 | 118.8 |
| opentrace ltr shown, ms | 56.3 / 57.1 | 59.7 | 56.8 | 56.9 |
| paced turn p99, ms | 1.183 / 1.20 | 1.261 | 1.249 (+5.6%, misses the 3% clause) | 1.22 |

Arm d's first frame is 9.2% faster than its paired arm a. The rule text was symmetric, so that also counts as outside 3% (row 304). Arm a's own first frame moved from 244.1 to 260.9 ms between two A/Bs an hour apart, so this key drifts by session [M].

Arm a ran in two A/Bs. Its cells give `p3-ls` or `p3-dc` first and `p3-dd` second. Labels: `p3-ls-*` (library scroll), `p3-dc-*` (a, b, c), `p3-dd-*` and `p3-dd-probe` (a, d).

What the arms show:
1. Decay 0 costs library scroll 1.3 ms of p99 and doubles its dropped frames. It also slows covers by 37 ms (4.4%), updates by 5.3 ms (4.5%), opentrace ltr shown by 3.4 ms (6%), and paced turn p99 by 0.08 ms (6.6%) [M]. The mechanism is a guess: the GUI thread hands pages back and faults them in again [G].
2. A 1 s decay keeps nothing at rest, because jemalloc purges only when the program allocates again. An idle window never purges [I, confirmed by arm d].
3. The background thread purges on a clock, so an idle chapter gets the full win (282 MiB). While pages turn, the 1 s window keeps the recently freed pages, so the sweep keeps only 20% of the cut [M].

Each gentler arm failed the rule written before it ran, on memory, and arm c on paced p99 too (rows 297, 299, 304). An earlier draft said both arms restored every timing key. Grok's review caught that, and row 304 withdraws it. Section 9 lists the three options.

**`-Xmx128m`** (row 293, your call, not committed). `p3-xmx`, paged ltr 2000, 2 interleaved rounds x 5 reps [M]:
- Core sweep max median 399.8 → 276.9 MiB, worst 407.4 → 285.7.
- First-start core peak, 10 counted reps: median 406.5 → 344.8 MiB, worst 431.7 → 366.1. That misses 321 MiB (row 305).
- Open median 45.5 → 44.8 ms. Paced p99 median 1.22 → 1.19 ms, worst 3.28 → 4.41 ms. No failed turns.
- Heavy core work (sync, backup, large Keiyoushi extensions) was not tested under 128 MiB.

**Where the floor is.** Measured rungs, window at rest with decay 0 [M]: reading 280.1 MiB, without the library (p4) 235.9 MiB, with the scene graph released too (p6) 214.7 MiB. VRAM stays at 194 to 196 MiB on every rung, against 91 MiB for an empty window [M]. So the reader's own textures and the window's scene hold the VRAM, not the library [I].

Window + core at rest is 482 MiB with decay 0. With design B it would be about 438 MiB [I, sum of rungs]. Reaching 300 MiB needs the core near 100 MiB too, and the core holds about 200 MiB at rest with the default heap [M]. `-Xmx128m` cuts the core's peak while turning pages to 277 MiB, and its first-start peak to 345 MiB [M]. So 300 MiB is not reachable with the window changes alone [I]. The heap dump and smaps split asked for in the brief were not run. The ladder gives the split by subtraction instead.

## 5. The tails

1. **Key routing** was skipped. The tails lane measured dispatch and keyed at about 50 µs of a 700 µs turn. The bench calls `handleKey` directly, so the change would not show in any bench number (rows 260, 293) [I by lane].
2. **Turn p99.** The gate's p99 of 30 paced turns is their max. The max sits at turn index 3 in 29 of 45 reps, or index 0 in 12 of 45 (row 260). The steady turn is 0.71 ms [M]. The excess is first-call compile at turns 0 and 3, and V4 GC sweeps [I].
3. **Worst turn of 15 over 4 ms.** The baseline shows turn 0 over 2.5 ms in 11 of 210 reps (row 289) [M]. Causes as in item 2 [I]. Not traced further.
4. **Cold start rows** and **library scroll** were not worked on. They were cut by the cheaper finish.

## 6. 1df9de0 against HEAD, every gate key

Each row is one gate key. "Base" is the 14 baseline runs of `1df9de0` (70 reps). "Final" is the 3 final runs of `590ac28` (15 reps). The value is the median of run medians. Worst rep is the slowest single rep in all runs. "Final runs breaking a rule" counts first-pass breaks, before P3's rerun. Only library scroll stayed broken after its rerun.

Suffix key [I, from the phase 2 report]: a bare size (`2000`) is a first start, `w` is steady (warm core), `n` is the next-chapter fixture, `s` is the slices fixture. RSS cells are KB.

Files: `p3-evidence/gates/table-native.md`, `table-qml.md`, built by `compare.py` from `keys.py` output.

### Native surface (`BENCH_NATIVE=1`)

| key | rules | base median of run medians | final | change | base worst rep | final worst rep | final runs breaking a rule |
|---|---|---|---|---|---|---|---|
| coldstart-2000w.coldstart.covers | median <= 900; worst <= 920 | 831.6 | 870.4 | +4.7% | 881.8 | 899.3 | 0 of 3 |
| coldstart-2000w.coldstart.firstFrame | median <= 310; worst <= 330 | 249.1 | 276.1 | +10.9% | 324.9 | 304.3 | 0 of 3 |
| coldstart-2000w.coldstart.rows | median <= 560; worst <= 585 | 520 | 524.7 | +0.9% | 561.8 | 546.3 | 0 of 3 |
| coldstart-5000w.coldstart.covers | median <= 1150; worst <= 1200 | 1050 | 1107 | +5.4% | 1120 | 1140 | 0 of 3 |
| coldstart-5000w.coldstart.firstFrame | median <= 300; worst <= 320 | 242.8 | 251 | +3.4% | 303.3 | 285 | 0 of 3 |
| coldstart-5000w.coldstart.rows | median <= 800; worst <= 845 | 742.4 | 755.2 | +1.7% | 787.3 | 793.5 | 0 of 3 |
| library-scroll-2000w.libraryScroll.blankSamples | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 3 |
| library-scroll-2000w.libraryScroll.interval.p99 | median <= 10.2; worst <= 11 | 9.146 | 10.58 | +15.7% | 10.41 | 11.13 | 3 of 3 |
| library-scroll-2000w.rss.all.rss.max | median <= 472000; worst <= 475000 | 4.378e+05 | 3.776e+05 | -13.7% | 4.426e+05 | 3.828e+05 | 0 of 3 |
| library-scroll-5000w.libraryScroll.blankSamples | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 3 |
| library-scroll-5000w.libraryScroll.interval.p99 | median <= 10.5; worst <= 11 | 9.133 | 10.51 | +15.1% | 9.729 | 11.37 | 2 of 3 |
| library-scroll-5000w.rss.all.rss.max | median <= 600000; worst <= 615000 | 5.599e+05 | 4.925e+05 | -12.0% | 5.772e+05 | 4.937e+05 | 0 of 3 |
| opentrace-ltr-2000w.opentrace.shown | median <= 150; worst <= 200; median <= 60 native; worst <= 77 native | 56.6 | 60.11 | +6.2% | 81.33 | 74.91 | 2 of 3 |
| opentrace-webtoon-2000w.opentrace.shown | median <= 120; worst <= 140; median <= 65 native; worst <= 77 native | 62.22 | 58.54 | -5.9% | 84.76 | 84.25 | 1 of 3 |
| paged-ltr-2000.open.ms | median <= 201; worst <= 221; median <= 60 native; worst <= 60 native | 44.81 | 45.24 | +0.9% | 50.72 | 48.42 | 0 of 3 |
| paged-ltr-2000.rss.all.core.max | median <= 465000; worst <= 515000 | 4.296e+05 | 4.182e+05 | -2.7% | 4.928e+05 | 4.323e+05 | 0 of 3 |
| paged-ltr-2000w.open.ms | median <= 60 native; worst <= 60 native | 44.85 | 45.93 | +2.4% | 60.11 | 56.58 | 0 of 3 |
| paged-ltr-2000w.rss.phases.sweep.rss.max | median <= 430000; worst <= 490000; median <= 402000 native; worst <= 416000 native | 3.768e+05 | 3.226e+05 | -14.4% | 4.002e+05 | 3.388e+05 | 0 of 3 |
| paged-ltr-2000w.rss.phases.sweep.vram.max | median <= 240000 native; worst <= 260000 native | 2.29e+05 | 2.29e+05 | +0.0% | 2.403e+05 | 2.339e+05 | 0 of 3 |
| paged-ltr-2000w.turns.burst.p99 | median <= 2 native; worst <= 5 native | 0.7606 | 0.7578 | -0.4% | 4.585 | 2.273 | 0 of 3 |
| paged-ltr-2000w.turns.failed | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 3 |
| paged-ltr-2000w.turns.jank.paced.p99 | median <= 16; worst <= 18; median <= 7 native; worst <= 10 native | 6.117 | 6.11 | -0.1% | 8.858 | 6.808 | 0 of 3 |
| paged-ltr-2000w.turns.paced.max | worst <= 50 | 1.552 | 1.534 | -1.2% | 5.4 | 4.023 | 0 of 3 |
| paged-ltr-2000w.turns.paced.p99 | median <= 16; worst <= 16; median <= 1.5 native; worst <= 4 native | 1.206 | 1.169 | -3.1% | 5.4 | 4.023 | 1 of 3 |
| paged-ltr-2000w.turns.sweep.p99 | median <= 2 native; worst <= 5 native | 1.072 | 0.82 | -23.5% | 3.645 | 1.544 | 0 of 3 |
| paged-rtl-2000w.open.ms | median <= 60 native; worst <= 60 native | 45.11 | 45.39 | +0.6% | 61.67 | 57.9 | 0 of 3 |
| paged-rtl-2000w.turns.burst.p99 | median <= 2 native; worst <= 5 native | 0.761 | 0.7577 | -0.4% | 2.088 | 1.854 | 0 of 3 |
| paged-rtl-2000w.turns.jank.paced.p99 | median <= 16; worst <= 19; median <= 7 native; worst <= 10 native | 6.129 | 6.091 | -0.6% | 8.666 | 7.024 | 0 of 3 |
| paged-rtl-2000w.turns.paced.max | worst <= 50 | 1.549 | 2.657 | +71.5% | 5.39 | 5.253 | 0 of 3 |
| paged-rtl-2000w.turns.paced.p99 | median <= 16; worst <= 16; median <= 1.5 native; worst <= 4 native | 1.177 | 1.23 | +4.5% | 5.39 | 5.253 | 1 of 3 |
| paged-rtl-2000w.turns.sweep.p99 | median <= 2 native; worst <= 5 native | 1.223 | 0.843 | -31.1% | 3.512 | 2.275 | 0 of 3 |
| paged-vertical-2000w.open.ms | median <= 60 native; worst <= 60 native | 44.97 | 45.62 | +1.4% | 64.33 | 48.24 | 0 of 3 |
| paged-vertical-2000w.turns.burst.p99 | median <= 2 native; worst <= 5 native | 0.8026 | 0.7394 | -7.9% | 3.988 | 1.053 | 0 of 3 |
| paged-vertical-2000w.turns.jank.paced.p99 | median <= 16; worst <= 23; median <= 7 native; worst <= 10 native | 6.129 | 6.067 | -1.0% | 10.85 | 6.33 | 0 of 3 |
| paged-vertical-2000w.turns.paced.max | worst <= 50 | 2.336 | 1.861 | -20.3% | 5.007 | 2.164 | 0 of 3 |
| paged-vertical-2000w.turns.paced.p99 | median <= 16; worst <= 16; median <= 1.5 native; worst <= 4 native | 1.185 | 1.18 | -0.5% | 5.007 | 2.164 | 0 of 3 |
| paged-vertical-2000w.turns.sweep.p99 | median <= 2 native; worst <= 5 native | 1.144 | 0.8665 | -24.3% | 3.011 | 1.256 | 0 of 3 |
| slowsave-2000w.slowsave.checkpoint.fetches.max | worst <= 50 | 10.98 | 12.2 | +11.2% | 12.82 | 12.34 | 0 of 3 |
| slowsave-2000w.slowsave.checkpoint.fetches.n | worst >= 500 | 2308 | 2299 | -0.4% | 2343 | 2332 | 0 of 3 |
| slowsave-2000w.slowsave.checkpoint.fetches.p99 | median <= 12; worst <= 15 | 5.605 | 5.582 | -0.4% | 6.089 | 6.058 | 0 of 3 |
| slowsave-2000w.slowsave.checkpoint.saveMs | worst >= 2000 | 6109 | 6110 | +0.0% | 6125 | 6119 | 0 of 3 |
| slowsave-2000w.slowsave.save.fetches.max | worst <= 50 | 8.913 | 9.106 | +2.2% | 9.315 | 9.335 | 0 of 3 |
| slowsave-2000w.slowsave.save.fetches.n | worst >= 500 | 1389 | 1380 | -0.6% | 1414 | 1415 | 0 of 3 |
| slowsave-2000w.slowsave.save.fetches.p99 | median <= 12; worst <= 15 | 6.085 | 6.099 | +0.2% | 6.626 | 7.104 | 0 of 3 |
| slowsave-2000w.slowsave.save.saveMs | worst >= 2000 | 4036 | 4036 | +0.0% | 4044 | 4042 | 0 of 3 |
| slowsave-2000w.slowsave.updates.fetches.max | worst <= 25 | 8.519 | 8.748 | +2.7% | 10.04 | 9.013 | 0 of 3 |
| slowsave-2000w.slowsave.updates.fetches.p99 | median <= 12; worst <= 15 | 8.067 | 8.065 | -0.0% | 10.04 | 9.013 | 0 of 3 |
| slowsave-2000w.slowsave.upnext.fetches.max | worst <= 25 | 9.364 | 8.801 | -6.0% | 10.58 | 8.864 | 0 of 3 |
| slowsave-2000w.slowsave.upnext.fetches.p99 | median <= 12; worst <= 15 | 6.776 | 6.769 | -0.1% | 7.896 | 7.518 | 0 of 3 |
| strip-2000.open.ms | median <= 85; worst <= 126; median <= 60 native; worst <= 70 native | 54.55 | 55.68 | +2.1% | 61.29 | 62.69 | 0 of 3 |
| strip-2000w.open.ms | median <= 150; worst <= 150; median <= 60 native; worst <= 70 native | 55.56 | 55.08 | -0.9% | 70.55 | 59.64 | 0 of 3 |
| strip-2000w.rss.phases.scroll.rss.max | median <= 650000; worst <= 800000; median <= 400000 native; worst <= 420000 native | 3.725e+05 | 3.354e+05 | -10.0% | 3.752e+05 | 3.385e+05 | 0 of 3 |
| strip-2000w.rss.phases.scroll.vram.max | median <= 190000 native; worst <= 210000 native | 1.733e+05 | 1.744e+05 | +0.6% | 1.919e+05 | 1.951e+05 | 0 of 3 |
| strip-2000w.stripScroll.blankSamples | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 3 |
| strip-2000w.stripScroll.interval.p99 | median <= 8; worst <= 8 | 6.061 | 6.06 | -0.0% | 6.121 | 6.095 | 0 of 3 |
| strip-slices-41500-2000s.stripScroll.blankFrames | worst <= 0 native | 0 | 0 | 0 | 0 | 0 | 0 of 3 |
| strip-slices-41500-2000s.stripScroll.blankSamples | worst <= 0 native | 0 | 0 | 0 | 0 | 0 | 0 of 3 |
| strip-slices-41500-2000s.stripScroll.scrollFetches | worst >= 30 native | 104 | 104 | +0.0% | 104 | 104 | 0 of 3 |
| transition-2000n.transition.ahead | worst >= 1 | 1 | 1 | +0.0% | 1 | 1 | 0 of 3 |
| transition-2000n.transition.ms | median <= 100; worst <= 100; median <= 13 native; worst <= 17 native | 11.05 | 7.367 | -33.4% | 20.69 | 18.54 | 1 of 3 |
| transition-2000n.transition.ready | worst >= 1 | 1 | 1 | +0.0% | 1 | 1 | 0 of 3 |
| updates-2000w.updates.full | median <= 111; worst <= 114 | 100.9 | 108.6 | +7.6% | 109.7 | 111.5 | 0 of 3 |
| updates-2000w.updates.ms | median <= 127; worst <= 130 | 115.9 | 124 | +6.9% | 125 | 127.4 | 0 of 3 |
| updates-2000w.updates.rows | worst >= 1 | 5498 | 5498 | +0.0% | 5498 | 5498 | 0 of 3 |
| updates-226.updates.ms | median <= 60; worst <= 163 | 41.19 | 41.09 | -0.3% | 75.17 | 74.14 | 0 of 3 |
| updates-226.updates.rows | worst >= 1 | 578 | 578 | +0.0% | 578 | 578 | 0 of 3 |
| upnext-2000w.upnext.entries | worst >= 1 | 606 | 606 | +0.0% | 606 | 606 | 0 of 3 |
| upnext-2000w.upnext.ms | median <= 200; worst <= 200 | 152.8 | 152.5 | -0.2% | 159.3 | 158 | 0 of 3 |

### QML page view (`MIHARCHY_NATIVE_PAGES=0`)

Base is `fc94ee2-gate-off`, 1 run. `fc94ee2` has the same window, core, native and shell code as `1df9de0` [M, `git diff`]. Final is `p3-fin-off-r01`, 1 run. With one run per side, these rows are weaker evidence than the native rows.

| key | rules | base median of run medians | final | change | base worst rep | final worst rep | final runs breaking a rule |
|---|---|---|---|---|---|---|---|
| coldstart-2000w.coldstart.covers | median <= 900; worst <= 920 | 825.3 | 868.4 | +5.2% | 834.7 | 879.7 | 0 of 1 |
| coldstart-2000w.coldstart.firstFrame | median <= 310; worst <= 330 | 244.9 | 251.4 | +2.7% | 284.9 | 290.5 | 0 of 1 |
| coldstart-2000w.coldstart.rows | median <= 560; worst <= 585 | 514.9 | 522 | +1.4% | 523.6 | 533.7 | 0 of 1 |
| coldstart-5000w.coldstart.covers | median <= 1150; worst <= 1200 | 1051 | 1100 | +4.7% | 1059 | 1101 | 0 of 1 |
| coldstart-5000w.coldstart.firstFrame | median <= 300; worst <= 320 | 279.4 | 281.2 | +0.7% | 280.6 | 282.6 | 0 of 1 |
| coldstart-5000w.coldstart.rows | median <= 800; worst <= 845 | 740.6 | 753.4 | +1.7% | 744.1 | 755.7 | 0 of 1 |
| library-scroll-2000w.libraryScroll.blankSamples | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 1 |
| library-scroll-2000w.libraryScroll.interval.p99 | median <= 10.2; worst <= 11 | 9.461 | 10.51 | +11.1% | 9.74 | 11.03 | 1 of 1 |
| library-scroll-2000w.rss.all.rss.max | median <= 472000; worst <= 475000 | 4.409e+05 | 3.775e+05 | -14.4% | 4.423e+05 | 3.782e+05 | 0 of 1 |
| library-scroll-5000w.libraryScroll.blankSamples | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 1 |
| library-scroll-5000w.libraryScroll.interval.p99 | median <= 10.5; worst <= 11 | 10.16 | 11.22 | +10.4% | 10.32 | 11.49 | 1 of 1 |
| library-scroll-5000w.rss.all.rss.max | median <= 600000; worst <= 615000 | 5.475e+05 | 4.867e+05 | -11.1% | 5.505e+05 | 4.922e+05 | 0 of 1 |
| opentrace-ltr-2000w.opentrace.shown | median <= 150; worst <= 200 | 120.1 | 76.83 | -36.0% | 135.5 | 79 | 0 of 1 |
| opentrace-webtoon-2000w.opentrace.shown | median <= 120; worst <= 140 | 86.04 | 96.43 | +12.1% | 104.6 | 99.39 | 0 of 1 |
| paged-ltr-2000.open.ms | median <= 201; worst <= 221 | 105 | 65.03 | -38.1% | 114.7 | 68.07 | 0 of 1 |
| paged-ltr-2000.rss.all.core.max | median <= 465000; worst <= 515000 | 4.289e+05 | 4.094e+05 | -4.5% | 4.709e+05 | 4.138e+05 | 0 of 1 |
| paged-ltr-2000w.rss.phases.sweep.rss.max | median <= 430000; worst <= 490000 | 3.725e+05 | 3.269e+05 | -12.2% | 3.76e+05 | 3.302e+05 | 0 of 1 |
| paged-ltr-2000w.turns.failed | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 1 |
| paged-ltr-2000w.turns.jank.paced.p99 | median <= 16; worst <= 18 | 17.79 | 15.52 | -12.8% | 18.82 | 15.8 | 0 of 1 |
| paged-ltr-2000w.turns.paced.max | worst <= 50 | 5.186 | 1.661 | -68.0% | 5.186 | 1.661 | 0 of 1 |
| paged-ltr-2000w.turns.paced.p99 | median <= 16; worst <= 16 | 1.668 | 1.575 | -5.6% | 5.186 | 1.661 | 0 of 1 |
| paged-rtl-2000w.turns.jank.paced.p99 | median <= 16; worst <= 19 | 17.57 | 15.11 | -14.0% | 17.93 | 15.86 | 0 of 1 |
| paged-rtl-2000w.turns.paced.max | worst <= 50 | 1.971 | 3.936 | +99.7% | 1.971 | 3.936 | 0 of 1 |
| paged-rtl-2000w.turns.paced.p99 | median <= 16; worst <= 16 | 1.627 | 1.712 | +5.2% | 1.971 | 3.936 | 0 of 1 |
| paged-vertical-2000w.turns.jank.paced.p99 | median <= 16; worst <= 23 | 13.45 | 15.28 | +13.6% | 17.87 | 15.7 | 0 of 1 |
| paged-vertical-2000w.turns.paced.max | worst <= 50 | 5.697 | 6.519 | +14.4% | 5.697 | 6.519 | 0 of 1 |
| paged-vertical-2000w.turns.paced.p99 | median <= 16; worst <= 16 | 2.209 | 1.682 | -23.9% | 5.697 | 6.519 | 0 of 1 |
| slowsave-2000w.slowsave.checkpoint.fetches.max | worst <= 50 | 10.81 | 11.57 | +7.0% | 10.81 | 11.57 | 0 of 1 |
| slowsave-2000w.slowsave.checkpoint.fetches.n | worst >= 500 | 2264 | 2251 | -0.6% | 2323 | 2313 | 0 of 1 |
| slowsave-2000w.slowsave.checkpoint.fetches.p99 | median <= 12; worst <= 15 | 5.621 | 5.805 | +3.3% | 6.037 | 5.881 | 0 of 1 |
| slowsave-2000w.slowsave.checkpoint.saveMs | worst >= 2000 | 6112 | 6115 | +0.0% | 6137 | 6126 | 0 of 1 |
| slowsave-2000w.slowsave.save.fetches.max | worst <= 50 | 9.878 | 9.27 | -6.2% | 9.878 | 9.27 | 0 of 1 |
| slowsave-2000w.slowsave.save.fetches.n | worst >= 500 | 1360 | 1387 | +2.0% | 1403 | 1399 | 0 of 1 |
| slowsave-2000w.slowsave.save.fetches.p99 | median <= 12; worst <= 15 | 5.976 | 6.062 | +1.4% | 6.407 | 6.159 | 0 of 1 |
| slowsave-2000w.slowsave.save.saveMs | worst >= 2000 | 4035 | 4036 | +0.0% | 4040 | 4041 | 0 of 1 |
| slowsave-2000w.slowsave.updates.fetches.max | worst <= 25 | 8.787 | 9.043 | +2.9% | 8.787 | 9.043 | 0 of 1 |
| slowsave-2000w.slowsave.updates.fetches.p99 | median <= 12; worst <= 15 | 8.139 | 8.238 | +1.2% | 8.787 | 9.043 | 0 of 1 |
| slowsave-2000w.slowsave.upnext.fetches.max | worst <= 25 | 9.973 | 9.317 | -6.6% | 9.973 | 9.317 | 0 of 1 |
| slowsave-2000w.slowsave.upnext.fetches.p99 | median <= 12; worst <= 15 | 7.034 | 6.776 | -3.7% | 7.656 | 7.223 | 0 of 1 |
| strip-2000.open.ms | median <= 85; worst <= 126 | 75.14 | 76.17 | +1.4% | 80.48 | 77.66 | 0 of 1 |
| strip-2000w.open.ms | median <= 150; worst <= 150 | 75.12 | 81.64 | +8.7% | 81.14 | 84.96 | 0 of 1 |
| strip-2000w.rss.phases.scroll.rss.max | median <= 650000; worst <= 800000 | 6.002e+05 | 5.745e+05 | -4.3% | 6.02e+05 | 5.977e+05 | 0 of 1 |
| strip-2000w.stripScroll.blankSamples | worst <= 0 | 0 | 0 | 0 | 0 | 0 | 0 of 1 |
| strip-2000w.stripScroll.interval.p99 | median <= 8; worst <= 8 | 6.079 | 6.071 | -0.1% | 6.095 | 6.109 | 0 of 1 |
| transition-2000n.transition.ahead | worst >= 1 | 1 | 1 | +0.0% | 1 | 1 | 0 of 1 |
| transition-2000n.transition.ms | median <= 100; worst <= 100 | 66.68 | 56.07 | -15.9% | 69.37 | 57.21 | 0 of 1 |
| transition-2000n.transition.ready | worst >= 1 | 1 | 1 | +0.0% | 1 | 1 | 0 of 1 |
| updates-2000w.updates.full | median <= 111; worst <= 114 | 104.6 | 107.3 | +2.6% | 104.8 | 112.6 | 0 of 1 |
| updates-2000w.updates.ms | median <= 127; worst <= 130 | 119.6 | 123.3 | +3.1% | 120.3 | 128.5 | 0 of 1 |
| updates-2000w.updates.rows | worst >= 1 | 5498 | 5498 | +0.0% | 5498 | 5498 | 0 of 1 |
| updates-226.updates.ms | median <= 60; worst <= 163 | 44.15 | 44.03 | -0.3% | 45.36 | 47.21 | 0 of 1 |
| updates-226.updates.rows | worst >= 1 | 578 | 578 | +0.0% | 578 | 578 | 0 of 1 |
| upnext-2000w.upnext.entries | worst >= 1 | 606 | 606 | +0.0% | 606 | 606 | 0 of 1 |
| upnext-2000w.upnext.ms | median <= 200; worst <= 200 | 150.8 | 152.4 | +1.1% | 154.3 | 156.2 | 0 of 1 |

What moved, and why:
1. QML open time fell by 36 to 38% (paged-ltr-2000 105 → 65 ms, opentrace ltr shown 120 → 77 ms). The #433 fix loads the shown page before its neighbours [M by A/B, row 285].
2. Native turn sweep p99 fell 23 to 31%, and the transition fell 33% [M]. The cause is not traced. The candidates are decay 0 and the decode checkpoints [G].
3. Window RSS fell 10 to 14% on every RSS key, from decay 0 [M by A/B].
4. Library scroll p99 rose 11 to 16%, covers 5%, updates 4 to 7%, from decay 0 [M by A/B].
5. Native cold start first frame rose 10.9% (249.1 → 276.1 ms). The paired A/B shows no decay 0 effect on it (244.1 against 244.0 ms), and arm a alone drifted 244 → 261 ms between sessions [M]. So the gate shift is session drift, not a code change [I].
6. Native opentrace ltr shown rose 6.2%. Decay 0 explains it (56.3 → 59.7 ms in the paired A/B) [M].
7. Inside the bounds and not traced: native rtl paced max 1.55 → 2.66 ms, and QML vertical jank 13.45 → 15.28 ms [M].
8. QML webtoon opentrace shown rose 12% (86 → 96 ms) and QML strip-2000w open 9% (75 → 82 ms). One run per side, cause not traced [M, n=1]. A guess is the #433 fix, which delays neighbour loads by 2 frames [G].

## 7. What limits each number now

| number | now | what limits it |
|---|---|---|
| Gate false-fail rate | 3.9% per run by model | opentrace webtoon 2000w (1.5%) and paged vertical (1.2%) bounds sit inside their spreads [I, `rules-out.txt`] |
| First page shown, ltr and webtoon, worst rep | 74.9 and 84.2 ms | a late page list: the window's `reader.start` takes 6 to 19 ms in slow reps, cause unknown [M, row 290] |
| Strip-slices open | 41.7 ms median | half a frame from the polish-pass plan [M, row 288] |
| Turn p99 | 1.17 to 1.23 ms median | first-call compile at turns 0 and 3, and V4 GC sweeps [I, row 260] |
| Worst turn | 4.0 to 5.3 ms worst rep | turn 0 compile and GC [I] |
| Window RSS while reading | 315 MiB sweeping, 280 MiB at rest | the reader's own pages and textures. The library is 44 MiB of it [M, row 291] |
| VRAM | about 169 MiB in strip scroll, 196 MiB at rest in a paged chapter, 224 MiB in the paged sweep | the reader's textures and the scene. The library holds none [M] |
| Core RSS | about 200 MiB at rest, 406 to 420 MiB peak on a first start | the JVM heap size. `-Xmx128m` cuts the first-start peak to 345 MiB and the turning peak to 277 MiB [M] |
| Library scroll p99 | 10.5 ms with decay 0, 9.2 ms without | jemalloc purges on the GUI thread with decay 0 [I]; without it, the cell delegates (phase 2) |
| Cold start rows | 525 ms | cells take 66 ms, 36 of them ServerImage (phase 2) [M, phase 2] |

## 8. The next most delusional move

Let the reader tell the allocator what it needs. The native module can call jemalloc's `mallctl` when a chapter opens and closes. It would set decay 0 for the reading arena while a chapter is open, and the default while the library scrolls [G, untested]. That keeps the 47 MiB sweep win and the library scroll speed both, and needs no bound change. It is a small C++ change behind a `dlsym` lookup, so a build without jemalloc ignores it.

The larger move is design B, the library unload. It frees 44 MiB more, but it needs the `viewrefs.py` lever made strict and a measured return to the library.

## 9. Your calls

1. **The allocator value.** HEAD has decay 0 and fails library scroll in every gate run. The choices:
   1. Keep decay 0 and move the library scroll bounds (10.2 / 10.5 / 11 ms). Reading keeps 47 MiB while turning (the paired A/B; 53 MiB in the gate table) and 86 MiB at rest. Library scroll pays 1.3 ms of p99, covers 37 ms, updates 5 ms, opentrace ltr 3.4 ms and paced p99 0.08 ms [M].
   2. Use decay 1 s with the background thread (arm d). No timing key in its rule is more than 1.7% slower than the default (library scroll 5000w), and first frame is 9.2% faster, which the symmetric rule text counts as outside 3% [M]. Outside the rule, burst p99 is 7.0% slower (0.797 → 0.853 ms) and paged open 2.8% slower [M]. An idle chapter keeps the full 84 MiB win, and a sweep keeps 9 MiB [M]. It failed my rule on the sweep number, and on first frame through the symmetric clause.
   3. Revert `9ed9375`. The gate goes back to the baseline.
   4. Build the `mallctl` switch from section 8, about half a day with its A/B [G].
   5. Change P3 so a close key is compared with the baseline distribution too (section 1). Grok's review proposed it after P3 passed the opentrace ltr cost. It is a rule change.
   I lean to option 2 now, then option 4 [I]. Options 1 to 3 cost one native and one QML gate run to confirm (about 2 h).
2. **`-Xmx128m`.** Measured on HEAD, not committed (section 4). Heavy core work is untested under it.
3. **Design B, the library unload.** Not built on your choice. It frees 44 MiB and no VRAM.
4. **The scheduler for in-view work first.** Not built. I recommend against it for now. The first-page misses come from a late page list, not from queued work [I].
5. **Gate bounds.** P3 and the stall probe are adopted. The bounds that still flake are opentrace webtoon 2000w (65 / 77 ms) and paged vertical. No bound was changed.
6. **Earlier calls still open:** when the QML page view dies, covers before show, ADR 0010, the first-frame trade, and the `8dace0e` merge. This phase changes none of them. The QML view now passes its #433 keys, so "it draws worse than base" no longer argues for removing it.

### Option 4, measured: the reader switch failed, and 9ed9375 is reverted

Built after this report, on your choice of option 4. The native module set every jemalloc arena to decay 0 from 1 s after a chapter opened, and gave each arena its own setting back when the chapter closed. `window/native.sh` no longer set `MALLOC_CONF`. The pass rule was fixed before the runs: every gate key passes on its first attempt, at least 75% of 9ed9375's memory saving while turning pages (47 MiB) and at rest (86 MiB), and 0 first-start webtoon opens over 150 ms. The change was never committed. It is saved outside the repository as `~/miharchy-patches/p4-reader-switch.patch`.

`gate.sh` refused both gate labels because they ran on uncommitted code, so the gate's judge (`summarize.py --gate`) judged the saved runs. The memory rows are 2 interleaved rounds x 5 reps against a clean `4865164` with `MALLOC_CONF=` empty, the same as arm a [M].

| pass-rule line | measured | verdict |
|---|---|---|
| Native gate, first attempt (`p4-sw-on-r01`) | hard: strip slices blankFrames worst 1 > 0. Close: opentrace ltr shown median 65.8 ms > 60, transition median 13.42 > 13, updates.ms median 157.0 > 127, updates.full median 141.9 > 111 | fail |
| Library scroll p99, native | 2000w median 9.25 ms, 5000w 9.03 ms | pass |
| QML gate (`p4-sw-off-r01`) | no findings | pass |
| Sweep window RSS max, need 35.25 MiB saved | 361.0 → 322.6 MiB, 38.5 MiB (82% of 47) | pass |
| memprobe p0 window RSS, need 64.5 MiB saved | 365.2 → 283.8 MiB, 81.4 MiB (95% of 86) | pass |
| First-start webtoon opens over 150 ms | 0 of 55, worst 75.4 ms (one gate run, not 165) | pass |

Three results are not explained. Each is unproven:
1. Opentrace ltr shown reads 65.8 ms, slower than the default (56.3) and than global decay 0 (59.7), although the open runs on the start-up setting. A guess is that the purge or the restore of one open lands in the next warm open [G].
2. Paced turn p99 in the A/B rises from 1.148 to 1.382 ms (+20%), against +6.6% for global decay 0 [M]. The cause is not traced.
3. Updates 2000w reps 1 to 5 read 122 to 172 ms, though updates opens no chapter and the QML gate's updates reps read 115 to 125 ms [M]. The cause is not traced; machine noise is not ruled in or out.

**The revert.** Every allocator setting tried traded speed for memory: decay 0, decay 1 s, decay 1 s with the background thread, and the reader switch. As agreed before the switch was tested, `c23e0e8` reverts `9ed9375`, and the window runs the jemalloc default again.

**The baseline proof on `c23e0e8` is not a clean first-attempt pass.** The QML gate (`p4-rv-off`) passed on its first attempt with no findings, exit 0. The native gate (`p4-rv-on`) exited 0 only after `gate.sh`'s automatic rerun. Its first pass closed on transition-2000n.transition.ms: median 14.01 ms against the bound of 13 (phase 3 baseline median 11.05, worst rep 20.69). The rerun was clean but for one note (1 of 5 reps over 17 ms, 19.84). You accepted the close as gate noise; that is unproven. The first pass also noted that core waited 162 ms on one fsync before the window started, in 1 rep of the stall probe. `npm test` in `window/`: 817 of 817 pass.

Further memory work should start by finding where the memory goes, not with allocator settings.

### Covers-by-path on main

`1307c5f` and `88369bc` from `perf/p2-covers-by-path` were cherry-picked onto `6244f73` as `473e074` and `12281ac`. Both gates passed on the first try on `12281ac` (`cbp-main-on`, `cbp-main-off`): exit 0, no failed keys, no rerun. The core suite passed 185 of 185 and the window suite 817 of 817.

The pass rule, fixed before the runs, compares with `p4-rv-on` and `p4-rv-off` (`c23e0e8`, the same code as main):

1. Both `gate.sh` runs exit 0.
2. Library scroll p99 is at most 8 ms on 2000w and 5000w, on both arms.
3. Window RSS max on library scroll is lower than in `p4-rv` on both sizes.
4. Cold start rows (2000w) are no more than 50 ms slower than in `p4-rv`.

Medians of 5 reps [M]. "On" is the native arm, "off" is the QML arm.

| line | arm and size | p4-rv | cbp-main | result |
|---|---|---|---|---|
| 1. gate exit 0 | on | 0 (after a rerun) | 0 | pass |
| | off | 0 | 0 | pass |
| 2. scroll p99 <= 8 ms | on 2000w | 9.36 | 6.22 (worst 6.33) | pass |
| | on 5000w | 9.05 | 6.11 (worst 6.12) | pass |
| | off 2000w | 9.45 | 6.25 (worst 6.32) | pass |
| | off 5000w | 10.10 | 6.10 (worst 6.14) | pass |
| 3. scroll RSS max is lower, KB | on 2000w | 439,260 | 293,300 | pass |
| | on 5000w | 559,664 | 364,488 | pass |
| | off 2000w | 439,492 | 292,080 | pass |
| | off 5000w | 556,156 | 362,904 | pass |
| 4. cold start rows, 2000w, <= +50 ms | on | 519.4 | 552.1 (+32.7) | pass |
| | off | 515.9 | 554.1 (+38.2) | pass |

Known costs:

- Cold start rows at 5000w are +55.0 ms on the QML arm (736.1 to 791.1) [M] and +28.7 ms on the native arm [M]. This is outside the rule, which covered 2000w only.
- Other 2000w cold start timings are +10 to 28 ms [M].
- The runs were not alternated with `p4-rv`, so drift between sessions isn't ruled out.
- That the window reads the files by path is inferred from the code and the RSS drop [I], not from a request log.

## 10. Repository state

This section was written just before the commit that adds this report, so that commit is not in the log below. The commit's message names this file.

`git status --short` (staged for the report commit, with this file):

```
M  .claude/perf/decisions.tsv
A  .claude/perf/p3-evidence/reviews/grok-4.7-prompt.txt
A  .claude/perf/p3-evidence/reviews/grok-4.7.md
?? .claude/perf/05-phase3.md
?? .claude/perf/05-phase3.md
```

`git log --oneline 1df9de0..HEAD`:

```
e579c28 perf: phase 3 final gate chain, per-key tables against 1df9de0, and the allocator decay A/Bs; decisions rows 294-300
590ac28 perf: trail rows for -Xmx128m and the skipped key routing
9c669bb perf: trail row for the allocator decay A/B
9ed9375 window: give freed memory back at once (jemalloc decay 0)
5e54b6b bench: memprobe step (section 4 probe ladder) and its first results in the trail
2e6d919 perf: readState trace evidence; the lead is killed, the delay is in reader.start
a01e7c5 perf: trail row for the native paged gate on the section 2 head
ae42d34 perf: trail rows for the section 2 native A/Bs
d724070 native: plan the strip in the polish pass, not a queued call
47873bd native: plan the strip once per event-loop pass, after its delegates are placed
f5cbb7c native: a dropped page's decode stops at its next check and posts nothing
196dee5 bench: opentrace records the surface's stats 2 s after the page shows
2f24fc9 native: count decodes that finish for a page no longer wanted, and decodes stopped early (stats: decodesStale, decodesCancelled)
ab8d1b5 perf: trail rows for the #433 option 1 A/B, gate and commit
ea32095 window: fetch off-screen pages after the shown page draws (#433)
45b85ac perf: phase 3 #433 GC trace, base against 1df9de0; decisions row 283
3e01c79 perf: phase 3 #433 bisect kills the one-commit premise; the frame is a GC phase effect; decisions rows 281-282
b9cf79a bench: the gate reads findings as hard, close or note and reruns a close scenario once; a 55-rep first-start webtoon stall probe; decisions row 280
18ba0da perf: phase 3 owner adopts P3 and the stall probe; decisions row 279
3a797b6 perf: phase 3 gate rule scoring script and results; decisions rows 276-278
73d17d5 perf: phase 3 owner decisions on rule scoring, proof size and per-commit gating; decisions rows 273-275
00afb6b perf: phase 3 baseline stops at 14 runs by owner decision; per-rule analysis of 17 same-code runs; gate loop exit status fixed; decisions rows 269-272
e123ae1 perf: phase 3 baseline run 1 and a logging fault in the gate loop; decisions rows 267-268
9fb7b61 perf: phase 3 exploration lanes. Condensed reports and scripts for the native pipeline, the readState lead, #433, the view lifecycle (with the view-reference lever) and the tails; decisions rows 264-266
dd71503 perf: phase 3 noise join script; lanes' first findings on the readState lead, #433 and the turn p99 premise; decisions rows 260-263
259969a perf: phase 3 gate analysis scripts (every rule over many runs, stalls per revision) and the pre-stated design and held-out split; decisions rows 257-259
8a18cfe perf: phase 3 begins. A noise sidecar and a gate loop for 20 baseline gate runs of 1df9de0; decisions rows 251-256
```

Scratch worktrees still registered in git, kept until you approve removal: `q433wt/wt-b216db0`, `q433wt/wt-cd38e73`, `rs-wt` (uncommitted trace code, saved as `lanes/readstate/trace-instrumentation.diff`) and `stall-13ac3cf`, all under `/tmp/claude-1000/s/138419797822/scratchpad/`.
