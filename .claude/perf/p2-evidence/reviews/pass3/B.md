# Review pass 3, reviewer B: decision rows 237-242 and the report diff

Method. I recomputed every number in rows 237-242 and in `report.diff` from `results/*/*.json`, with rep 0 left out unless I say so.
I read `runs/*/t0,t1,window.log,core/` for the timeline, `git diff 32c7d9f 1168dcd`, `gates.json` at `f3df309`, `4bc5ded` and `1168dcd`, `bench.sh`, `collect.py`, `fixtures.py`, `Browse.kt`, `Session.js` and `pagesurface.cpp`.
All A/B table cells reproduce exactly (list at the end). The defects are in what the text concludes from them.

## Findings, most severe first

### 1. [critical] "Base-v2 stalls too", "older than the native surface", "on every tree, base-v2 included [M]" is not measured

Claim (c). It appears in row 242, the top table row "First start, chapter open", "What the final table changed" item 7, "After the table" item 3.8, the section 6 row and the section 8 paragraph.

Evidence:
1. Count. "1 of 30 strip opens" counts the warm-ups. `61a02ae` has 5 strip-2000 labels (`base`, `base-synced`, `base-v2`, `p2-base`, `p2-fin-f2-base`), so 25 counted reps and 30 with rep 0. The correct count is 1 of 25.
2. Bench era. Both outliers come from labels dated 2026-12-05 (`base-v2` rep 1, 297 ms, and `trace-base` rep 4, 409 ms). Their JSON has `fsync: null` and `run: null`. So they ran on the hard-linked bench that section 1 says paid flushes inside measured windows. No fsync record clears them.
3. Stage. `trace-base` rep 4 reads readerOpen 14, pagesListed 26, scanned 382, shown 409 ms. It lost its time before `scanned` (+318 ms against scanned 62 to 66 ms in its other 4 reps). Its scanned-to-shown gap is 27 ms, which is normal. The native stall is the other stage (scanned to shown, 180 to 187 ms).
4. Current bench. Base-v2 on the fsync-logged bench reads 0 of 20 first-start webtoon opens over 150 ms (`p2-base` and `p2-fin-f2-base`, strip-2000 0 of 10, traced webtoon 0 of 10).
5. Condition. Base-v2 makes 0 grid files on a first start (`run.gridFiles` 0 in `p2-base` and `p2-fin-f2-base`). HEAD makes 195 to 215 grid files per traced run and 543 to 554 per strip run. So base-v2 does not even have the first-start condition the stall goes with.

What the text should say (item 3.8, and the same fact in the other places):
"Base-v2 shows no stall on the current bench. It reads 0 of 20 first-start webtoon opens over 150 ms (strip-2000 0 of 10, traced webtoon 0 of 10, `p2-base` and `p2-fin-f2-base`) [M]. Two older labels hold one outlier each, 297 ms in 1 of 5 strip opens (`base-v2`) and 409 ms in 1 of 5 traced opens (`trace-base`). Both ran on the hard-linked bench of section 1, with no fsync log. The traced one lost its time before the scan ended, not after it [M]. Base-v2 makes no grid covers on a first start [M]. Whether the stall is older than the native surface is not known."
Section 8 should read "It costs 180 to 187 ms in 12 of 236 native first-start webtoon opens on `32c7d9f` and `1168dcd` [M], 5.1% (95% interval 2.7 to 8.7%) [I]." Drop "every tree, base-v2 included" everywhere.

### 2. [high] The ltr key: "flakes on `32c7d9f` too", "no difference between the trees", "at the same rate", "not tree-specific [M]", "the A/Bs show ... not caused by `1168dcd`"

Claims (a) and (e). They appear in rows 240, 241 and 242, the top table rows, disclosure 1, items 3.5, 3.6 and 3.11, and section 13 item 6.

Evidence (native `opentrace-ltr-2000w`, shown over 60 ms):
1. Median rule per 5-rep run. `1168dcd` fails in 2 of 5 runs (`p2-fin3-gate-on` 63.84 ms, `p2-ab3-b-r3` 68.59 ms). `32c7d9f` fails in 0 of 6. Every other tree fails in 0 of 6. The only `32c7d9f` run with a median over 60 ms is `p2-ab4-a-r3`, a 3-rep run at 60.03 ms (56.21, 75.19, 60.03).
2. Rate. Over all reps, `1168dcd` has 11 of 49 slow reps and `32c7d9f` has 4 of 54 (one-sided Fisher 0.029 if reps were independent). In the interleaved rounds (`p2-ab3` plus `p2-ab4`), the reps read 8 of 44 against 2 of 44 (0.045), and runs with at least one slow rep read 5 of 12 against 1 of 12 (0.077). The quiet A/B alone reads 3 of 24 against 2 of 24.
3. Clusters. The "cluster on `32c7d9f`" is 75.19 ms plus 60.03 ms, and the second rep is 0.03 ms over the bound. The `1168dcd` clusters are 3 of 5 and 4 of 5.
4. Code. I confirm the reading. `f9e4928` moves the FlareSolverr settings read (challenge only) and the `Local` folder read (local source only, `Browse.kt:151,437,458`) to `readPage`. `f3df309` changes only the ImageIO skip, and for a cover within budget it returns the old value. The bench chapter has `download_path` set (`fixtures.py:79`), so the open takes the `archive` branch (`Browse.kt:347-348`) [I, read].

So "not caused by `1168dcd`" rests on the code reading [I]. The data do not show the same rate. They lean toward `1168dcd`, and the lean is not significant once a run is the unit.
What the text should say: "The strip key's stall shows on both trees (2 of 78 strip opens over 150 ms on `32c7d9f`, 3 of 73 on `1168dcd`) [M]. The ltr key's slow mode shows on both trees too (4 of 54 reps over 60 ms on `32c7d9f`, 11 of 49 on `1168dcd`) [M]. Only `1168dcd` failed the median rule in a 5-rep run (2 of 5 runs, against 0 of 6) [M]. The A/Bs cannot separate a small code effect from clustered episodes (runs with a slow rep, 5 of 12 against 1 of 12, one-sided Fisher 0.08) [I]. The code diff runs on neither key's path [I, read]."
In 3.11 and section 13 item 6, replace "because the A/Bs show the red keys are not caused by `1168dcd`" with "after the A/Bs found both slow modes on `32c7d9f` too and the diff reading found no changed path on the bench chapter [I]". The merge stays the owner's call (see finding 9).

### 3. [high] The 16% gate-flake figure, claim (g)

Rows 241 and 242, item 3.10 and section 7 call 12.
1. The rule is "worst at most 70 ms", so any rep over 70 fails it, not only stalls over 150 ms. Over every native strip-2000 rep, 6 of 151 exceed 70 ms. The sixth is 72.33 ms (`p2-ab3-b-r2` rep 5).
2. 1 - (1 - 0.033)^5 is 15.5%, not 16%. With 6 of 151 it is 18.4%. The 95% interval of 6 of 151 is 1.5 to 8.5%, which gives 7 to 36% per gate [I].
3. Independence is assumed. The stalls clustered once, in `p2-ab5-a-r1` (strip reps 1 and 3, and traced rep 1).
4. Section 7 call 12 calls it "a gate that fails about 16% of runs". It covers the strip key only. The ltr median key failed 2 of 5 five-rep runs on `1168dcd` on its own.

What the text should say: "The strip worst rule (70 ms) fails when any rep is over 70 ms. Over every native strip-2000 rep, 6 of 151 were (4.0%, 95% interval 1.5 to 8.5%) [M]. If reps were independent, that fails about 18% of 5-rep gates (7 to 36%) [I]. The ltr median rule adds its own failures (2 of 5 five-rep runs on `1168dcd`, 0 of 12 on other trees) [M]." Call 12 should present the cost as "the strip key alone fails about 18% (7 to 36%) of 5-rep gates [I], and the ltr key adds its own rate".

### 4. [medium] "The stall shows only on a first start", claim (d)

Rows 241 and 242, item 3.7 and the section 6 row.
1. For the native surface the contrast is real. First start reads 12 of 236 and steady reads 0 of 116 [M]. Warm-ups agree (7 of 60 against 0 of 36, not counted).
2. All 236 first-start reps ran on 2026-12-08. Only 30 steady reps ran that day (`p2-fin2-gate-on`, `p2-fin-f2-head`, `p2-fin3-gate-on`). At 5.1%, 0 of 30 has a probability of 0.21. No run interleaved first-start and steady opens. All 12 counted stalls fell between 07:12Z and 10:33Z.
3. `df89454` (2026-12-05, QML view, old bench) shows the same signature on the steady fixture. Opentrace-webtoon-2000w reads scanned at 61 to 68 ms and shown at 233 to 250 ms in 4 of 20 reps (`gate-cap` reps 2 and 3, `gate-synced` reps 3 and 5). Strip-2000w reads 228 ms in 1 of 20 (`gate-cap` rep 3). These labels have no fsync log, as the base-v2 outliers have none. The report should apply one rule to both. Either old-bench outliers count, and then (d) fails, or they do not count, and then finding 1 stands.

What the text should say: "On the native surface the stall hit 12 of 236 first-start opens and 0 of 116 steady opens, 30 of them on the same day [M]. No run interleaved the two, so first start only is [I]."

### 5. [medium] "the native counters ... match in stalled and normal reps [M]"

Row 240, row 241 and item 3.9.
Every stalled strip rep decoded 3 pages. That is 5 of 5 counted reps and 5 of 5 warm-ups, against 79 of 146 counted normal reps (98 of 184 with warm-ups). One-sided Fisher is 0.0024 with warm-ups. Fetches (3) and textures (4) match.
The stalled traced runs also hold more grid files, 212 to 215 against 195 to 204. They also live longer, with a window life of 6,055 against 5,857 ms (median). So the grid-file difference looks like a result of the stall, not a cause [I].
What the text should say: "Fsync in the window and the logs match in stalled and normal reps [M]. The decode count does not. Every stalled strip rep decoded 3 pages (10 of 10 with warm-ups), against 98 of 184 normal reps [M]. Whether the third decode causes the stall or follows it is not known."

### 6. [medium] The strip-2000 stalls have no stage trace, claim (b)

Item 3.7 says "The strip-2000 worst comes from a first-start webtoon stall" and draws the stage diagram.
The stage is measured only on `opentrace-webtoon-2000` (`p2-ab5-*`, 7 of 80 reps, scanned to shown 180.3 to 186.5 ms against a median of 11.8 ms, range 5.8 to 12.2 ms, over 73 normal reps) [M].
The strip outliers (221 to 239 ms against a median of 55.7 ms) match it in size, fixture and decode count. They were not traced.
What the text should say: "The strip-2000 worst fits the same stall in size and fixture [I]. Only the traced webtoon opens show its stage [M]."

### 7. [medium] Numbers that do not reproduce

| where | text says | recomputed | how |
|---|---|---|---|
| row 238, item 3.1 | strip-2000 "the others 49-60", "Its other 4 reps read 49 to 60 ms" | 52.90 to 60.20 ms (n=4) | `p2-fin3-gate-on/strip-2000` reps 1, 2, 3, 5. The 49.38 ms is rep 0 |
| row 242, top table row, item 3.8 | base-v2 strip "1 of 30" | 1 of 25 | counted reps of the 5 `61a02ae` strip-2000 labels. 30 includes rep 0 |
| row 239 | "slow reps ... appear on 6 trees" and lists 5 | 5 named trees plus 1 label with an empty `rev` (`p2-int3-par-u3`, 68.94 ms, 1 of 2) | rev field of every native `opentrace-ltr-2000w` JSON |
| row 239 | load "slow median 2.16, fast 1.63" | 2.15 (n=5) and 1.54 (n=35) over counted `p2-ab3` reps. 2.42 and 1.68 with `p2-fin3-gate-on` | `load[0]`. `collect.py:68` reads `/proc/loadavg` after the window exits, so it is not the load during the rep. Row 240 withdrew it |
| row 241 | stalled readerOpen "8-9 ms" | 8.06 to 9.96 ms (n=7) | `p2-ab5-*` traced reps over 100 ms. The report diagram's 8-10 ms is right |
| row 241, item 3.10 | "about 16%" | 15.5% (5 of 151), 18.4% for the 70 ms rule (6 of 151) | 1 - (1 - p)^5 |
| item 3.6, section 6 row | "Every slow rep waits 25 to 45 ms for the page list" | holds for the 13 slow reps of `p2-ab3`, `p2-ab4` and `p2-fin3-gate-on` (25.6 to 45.1 ms). It fails for `p2-fin-f2-head` rep 3 (shown 62.3 ms, page list 22.0 ms, time lost in the scan) and is borderline for `p2-ab4-a-r3` rep 3 (25.6 ms, shown 60.03 ms) | `bench.opentrace.pagesListed`. Fast reps read 19.9 to 23.3 ms (n=88) |
| item 3.6 | "about 1% if reps were independent at a 10% rate" | the 10% is not measured. The pooled rate of the two trees is 15 of 103 (14.6%), which gives 2.5%. `1168dcd` alone (11 of 49) gives 7.8% | binomial, at least 3 of 5 |
| disclosure 1, top table row, item 3.2 | gate-off "fails the 3 #433 jank keys, as on `32c7d9f`" | the set differs. `1168dcd` fails ltr median 18.12, ltr worst 18.95 and rtl median 17.67 ms. `32c7d9f` failed the ltr, rtl and vertical medians (17.53, 17.43, 17.51 ms). The vertical median on `1168dcd` is 14.21 ms and passes | `p2-fin2-gate-off`, `p2-fin3-gate-off`, `turns.jank.paced.p99`, n=5 each |
| section 8 | "3 to 8% ... [M]" | 2.7 to 8.7% is the 95% interval of 12 of 236. It is [I], not [M] | Clopper-Pearson |

Item 3.2's own list (ltr median and worst, rtl median) is right. Only "as on `32c7d9f`" and "the 3 #433 jank keys" need the fix, for example "fails 3 #433 jank rules (ltr median and worst, rtl median). `32c7d9f` failed 3 as well (ltr, rtl and vertical medians)".

### 8. [low] Confounds the A/Bs did and did not control

Controlled. I checked each of these.
1. Native build. Both trees hash to `native-7c37593b5d63`, so both arms ran one `.so`.
2. Bench. Both arms used `p2-s2`'s `bench.sh`, steps and `patch-window.py`.
3. Trees. Both trees are clean (no `+dirty`, no ignored files in `window/`, `shell/` or `native/`). Each window copy is 1.6 MB.
4. Fixture copy. The copy takes 7.2 to 7.8 s (lib-2000) and 8.8 to 9.4 s (lib-2000w), with no link to slow reps.
5. Cache and order. Each label has its own QML cache, the same for both arms. The rounds alternate a b and b a.

Partly controlled.
1. `p2-ab3`. The QML gate did not run at the same time as `p2-ab3`. Its scenario runs took turns with it under the bench lock (`runs/*/t0,t1`). So did 2 suite runs in round 4 (`suites/w-4193d6f*.log` 08:41:06Z, `c-4193d6f*.log` 08:43:42Z). They shared no CPU with a rep. They did change what ran just before each `p2-ab3` run. For example, `p2-ab3-b-r2` strip (the 221 ms stall) followed the QML gate's slowsave run.
2. Item 3.4's "The first ran while the QML gate ran too" should read "The first took turns with the QML gate's runs under the bench lock".

Not controlled.
1. Day and time. See finding 4.
2. Warm-ups. The rep 0 stall rate is 7 of 60, against 12 of 236 counted (one-sided Fisher 0.065). Each scenario run copies `window/` again, so rep 0 recompiles QML. Launch state may matter.
3. Sway. One headless sway session serves every run.

A lead the report does not name [G]. The native surface fetches pages through its own `QNetworkAccessManager` (`pagesurface.cpp:328`). The window's `COVERS_AT_ONCE` cap (`Session.js:67-70`) does not reach it. Core shrinks 195 to 554 grid covers per first-start run. Base-v2 shrinks none.

### 9. [low] Report rules and the owner's call

1. Long dashes. None found in the added lines.
2. Colons. Only before the stage diagram and in the `{FIN3}` placeholders.
3. Pronouns and names. No he or she, and no Mihon wording.
4. Numbers without n, range or label.
   1. Top table row, "adds about 180 ms". Give "180 to 187 ms in 7 of 80 traced opens [M]".
   2. "about 16%" (items 3.10 and call 12). It has no n or interval. See finding 3.
   3. Section 8 labels an interval [M]. See finding 7.
   4. Row 242's "episodic, not tree-specific [M]" is [I].
5. The owner's call. Row 242 decided the merge with a red gate. The report presents it in section 13 item 6, and that part is correct.
   1. Items 3.11 and 13.6 justify the merge with "the A/Bs show". That is a ruling, not a presentation.
   2. Keep "The merge is local and not pushed. A reset of `perf/phase2` to its first parent undoes it." Drop the causal claim.
   3. I checked that `8dace0e` exists on `perf/phase2` and that no remote branch contains it.
6. Row 239's lead "pageList waits on the db writer when page_count differs [I, read]" does not apply to the bench chapter. `chapterPages` takes the `archive` branch and never calls `pageList` (`Browse.kt:348`). Row 242 names `readState` (`Browse.kt:363`, `db.run`) instead, but no row withdraws the `pageList` lead.
7. Row 237. Section 7 call 5 still prints "The live set is 26 MB" and "near 85 MB". These come from `s3m`, which row 236 says is MiB. The fix pass should check them.

## Numbers that reproduce (no change needed)

1. `p2-fin3-gate-on`.
   1. Opentrace ltr reps read 58.05, 56.21, 63.84, 67.72 and 68.74 ms (median 63.84 ms).
   2. Slow reps reach the page list at 29.7 to 37.6 ms, against 20.0 to 20.6 ms.
   3. Strip rep 4 reads 232.52 ms with fsync in the window 9.24 ms.
   4. It fails 3 rules (ltr native median 60, strip worst 126 for all runs, strip worst 70 for native runs).
   5. Every other rule `4bc5ded` tightened or added holds, on gate-on and on gate-off. This is claim (f), and it holds.
2. `p2-ab3`.
   1. ltr shown: `32c7d9f` 56.24 (56.06-57.04) ms, 0 of 20. `1168dcd` 56.42 (55.99-74.56) ms, 5 of 20, in r2 rep 4 and r3 reps 2 to 5.
   2. Slow reps reach the page list at 26.7 to 40.7 ms.
   3. strip: 54.30 (50.50-67.39) ms against 54.38 (51.45-221.01) ms.
3. `p2-ab4`.
   1. ltr shown: 56.20 (51.16-75.19) ms, 2 of 24, against 56.27 (50.06-74.55) ms, 3 of 24.
   2. strip: 54.40 (51.81-60.13) ms against 54.74 (50.40-237.58) ms.
   3. Strip before `p2-ab5`: 0 of 54 against 3 of 49 over 150 ms (one-sided Fisher 0.104).
4. `p2-ab5`.
   1. Webtoon shown: 56.60 (55.95-243.04) ms, 3 of 40, against 56.31 (50.30-255.08) ms, 4 of 40.
   2. Strip: 55.72 (max 239.20) ms, 2 of 24, against 55.68 (max 65.05) ms, 0 of 24.
   3. Scanned to shown over all 80 reps: median 11.89 ms.
5. Counts over every label.
   1. Strip-2000 native: 5 of 151 (221.0 to 239.2 ms).
   2. Traced webtoon 2000 native: 7 of 85 (230.4 to 255.1 ms).
   3. Strip-2000w native: 0 of 63. Traced webtoon 2000w native: 0 of 53. Paged native: 0 of 303, of which 25 are first start (worst 51.88 ms).
   4. 0 of 25 cannot exclude 3 to 8% (95% upper bound 11.3%).
   5. ltr rate before `p2-ab4`: 8 of 25 against 8 of 62.
6. Final-table cells.
   1. `f2-head` strip 55.24 (51.94-55.70) ms.
   2. `f2-base` strip 85.37 (85.23-87.12) ms.
7. Fixture copy for `p2-ab3` ltr: 8.77 to 9.37 s.
8. Row 237.
   1. 3000 x 65500 x 3 = 589.5 MB (R4.md, "about 590 MB").
   2. x 4 = 786 MB (the `f3df309` test comment).

## Verdict per row

- 237: holds (its arithmetic checks; the section 7 MB cells it sends to the fix pass still read 26 and 85 MB).
- 238: correct it ("the others 49-60" counts the warm-up; the counted others are 52.9 to 60.2 ms).
- 239: correct it (superseded by 240 and 242; "6 trees" names 5; its load medians do not reproduce; its `pageList` lead does not run on the archive path).
- 240: correct it (numbers hold; "no difference between the trees" for the ltr key is [I] and the pooled data lean toward `1168dcd`).
- 241: correct it (numbers hold; "at the same rate" fails for the ltr key; 16% is 15.5% for over 150 ms and 18% for the 70 ms rule, with a 7 to 36% interval; "counters match" misses the decode count).
- 242: wrong (its headline "base-v2 has it" rests on 2 old-bench outliers, one in another stage, counted as 1 of 30 instead of 1 of 25, while base-v2 reads 0 of 20 on the current bench; "not tree-specific [M]" is [I]).
