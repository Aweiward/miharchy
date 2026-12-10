The bench cache was readable. I recomputed the contested medians from the raw JSON (rep 0 dropped), including the stall probe, the allocator arms, the Xmx runs, the #433 hits, the turn-index counts, and the final gate medians.

## Rows

| row | verdict | reason |
|---|---|---|
| 251 | WRONG | The why-column says rows start at 2026-12-05T22:12Z, but line 2 of `decisions.tsv` is `2026-12-05T05:43:42-05:00`. |
| 252 | SUPPORTED | `git status` in the phase2 worktree is empty at `1df9de0`, and `git worktree list` shows `p3-base` detached at `1df9de0`. |
| 253 | SUPPORTED | `gate-runs.tsv` gives code `2c3c527f4f5f` and bench `d834a352961e` for the three `fc94ee2-gate-on` rows and for `p3-base-on-r01`. |
| 254 | WEAK | `gate-loop.sh` and the r01 label exist, but the result says no other work ran beside the loop, and row 261 records five lanes on the same machine during r01. |
| 255 | SUPPORTED | `/tmp/claude-1000/s/138419797822/scratchpad/grok-smoke/receipt.json` records model `grok-4.7`, preflight passed, and read-only mode. |
| 256 | SUPPORTED | Line 2 is `2026-12-05T05:43:42-05:00` and line 250 is the 2026-12-08T21:30:00Z row, which is the span this correction names. |
| 257 | SUPPORTED | `base14/runs.tsv` shows three different failure sets for `fc94ee2-gate-on`, r2 (fsync 138 ms only), and r3, and the 0.80 is marked inferred on n=3. |
| 258 | SUPPORTED | `rules-out.txt` records strip-2000 at 6 of 166 over 150 ms and webtoon at 27 of 335, and this row's 27 of 260 is that 27 with the 75 fixed reps it says it removed. |
| 259 | SUPPORTED | The row is the pre-stated split, and row 270 later narrows the held-out set to r11–r14 because the baseline stopped at 14. |
| 260 | SUPPORTED | `fc94ee2-gate-on` plus r2 and r3, three modes, put the paced max at index 3 in 29 of 45 reps and index 0 in 12 of 45, with the steady-turn median at 0.715 ms; the 50 µs clause is marked inferred. |
| 261 | WEAK | `scratchpad/r01-noise.tsv` covers 37 counted reps of a partial r01: foreign CPU is 70–424 ms/s (30 of 37 inside 100–260), and Claude is the top process in 29 of 37, but 60–100 ms/s is only 13 of 37 (median 62, max 242). |
| 262 | SUPPORTED | `lanes/readstate/report.md` states 8 of 14 slow reps are already late at `readerOpen` and no core fsync falls before the page list in 118 reps, and the row labels that lane as not parent-checked. |
| 263 | SUPPORTED | `lanes/q433/report.md` says `d29cf9c` has 23 hits in 42 plain reps and `3e4955e` has 0 of 10, matching `mine-byrev.tsv`'s hit column. |
| 264 | SUPPORTED | `lanes/native/report.md` lists the 7 wait sites as code reading, and `fc94ee2-gate-on` plus r2 and r3 have `decodes == 3` in 19 of 30 strip reps. |
| 265 | SUPPORTED | `lanes/lifecycle/report.md` gives the 25–40 MiB figure as inferred and the 91 MiB empty-window figure as measured, which is how this row marks them. |
| 266 | WEAK | `lanes/lifecycle/report.md` marks 149 and 58 references as measured and the 19 views as inferred, while this row marks the whole sentence measured; `viewrefs.py` was not re-run. |
| 267 | SUPPORTED | `base14/runs.tsv` shows r01 failing at shown median 65.383 and webtoon worst 82.292, and 01:31:18Z to 02:19:42Z is 48.4 minutes. |
| 268 | SUPPORTED | `git show 8a18cfe:.../gate-loop.sh` logs `echo "$(date ...) $label exit=$?"`, so `$?` is the date command's status. |
| 269 | WRONG | `base14/runs.tsv` has 12 failing runs of 14 (r04 and r05 pass), and those 12 have 12 distinct key sets, not 13; r06 and r14 both hit vertical open plus transition but r14 also has the transition worst. |
| 270 | SUPPORTED | `rules-out.txt` replays the held-out set as r11–r14, which is the narrowed split this row records. |
| 271 | WEAK | The four cited worst-of rates match `base14/rules.tsv` (webtoon 0.349 vs 0.353 on 7 of 85, vertical open 0.262 vs 0.294, transition 0.164 vs 0.176, paced 0.112 vs 0.118), but "every" flaky rule does not: rtl paced median predicts 0.041 and observes 0.118 in that same file. |
| 272 | SUPPORTED | Current `gate-loop.sh` stores `rc=$?` before the date command. |
| 273 | WEAK | `rules.py` is the one script they used, but the cited owner message and the 1–1.5M token table are not in the repository. |
| 274 | WEAK | The report's disclosure 1 states 3 native runs and 1 QML run, not the "5 of 5" this row says the report states, and the owner message is not in the repository. |
| 275 | WEAK | Per-touch gating is what the later commits did, but the owner message, the 1.7 h cost, and a saved "suites at every commit" log are not in the repository. |
| 276 | SUPPORTED | `rules-out.txt` gives P0 a fail rate of 0.8266 and held-out r11–r14 all failing, and `gate-runs.tsv` shows 12 of 14 baseline runs failed. |
| 277 | SUPPORTED | `rules-out.txt` and `rules-ceil.txt` match the printed rates, including P3 at 0.0389 and P(20 of 20) at 0.452, and the "30% of reps by 20%" clause is labeled inferred. |
| 278 | WEAK | `rules-out.txt` does say 6 of 166, 27 of 335, and a 55-rep catch of 0.990, but the 335 pool includes the 75 fixed `13ac3cf` reps row 258 excluded, so "stalled trees, 8.1%" is diluted against 27 of 260. |
| 279 | WEAK | P3 and the 55-rep probe are present in `summarize.py`, `gate.sh`, and `gates.json`, but the cited owner message is not in the repository. |
| 280 | WEAK | `summarize.py` sorts hard, close, and note as this row says and `gate.sh` reruns a close once, but the scratch `GATE_SKIP_RUN` test (pass run 1, fail run 12) is not on disk. |
| 281 | WEAK | `p3-q433-{cd38e73,b216db0,head}-{a,b}` gives turn-9 hits of 2 of 8, 5 of 8, and 2 of 8, but both `cd38e73` hits are in arm a and arm b is 0 of 4, so "the parent also hits" is order-confounded. |
| 282 | WEAK | The 8-versus-2 cycle figure is taken from a lane this row says was not re-checked; the confirmation is `gcphase-out.txt` in row 283. |
| 283 | SUPPORTED | `gcphase-out.txt` shows base at 8 cycles and 0 of 8 reps with in-turn GC, head at 2 cycles and 6 of 8, and base's one turn over 16 ms had no GC work. |
| 284 | SUPPORTED | `runs/p3-q433-fix-b-1/paged-ltr-2000w-1/window.log` line 5 is `ReaderView.qml[142:3]: Property value set multiple times`, and the `p3-q433-fix-*` labels exist. |
| 285 | SUPPORTED | `p3-q433-fix2-{a,b}-{1,2}` gives jank p99 17.93→14.26 (worst 18.47→14.84), burst 2.07→3.06, paced 1.77→2.52, turn-9 frames 5 of 8→0 of 8, turn 0 over 2.5 ms in 4 of 8 b reps and 0 of 8 a, and open 109.9→62.2. |
| 286 | WEAK | `p3-q433-fix2-gate` matches jank medians 14.07/13.00/14.88 and worsts 15.20/15.40/15.65 with paced.max worst 4.13, but no phase-3 log of "window 817/817" or the Gradle success is in `.claude/perf`. |
| 287 | WEAK | Webtoon decodes and fetches are 2 in 20 of 20 b reps, baseline decodes are 3 in 15 of 20, cancels are 1 in 30 of 30, and shown worst is 74.54→86.58, but one b slices rep is 42.471, so "every b rep ≥ 42.5" fails. |
| 288 | SUPPORTED | `p3-n2` gives shown 56.40 versus 56.35 (worst 74.46→76.29), slices 38.78→41.69 with 3 b reps at 37–38 ms and 7 at 41–52, strip-2000w 55.86→54.06 with worst 57.27 on both, decodes 2 in 10 of 10, and stale 0 in 30 reps. |
| 289 | SUPPORTED | `p3-n2-paged-gate` vertical p99 median is 2.62, turn 0 is over 2.5 ms in 4 of 15 reps (baseline 11 of 210), the rerun p99s include 4.44 equal to turn 0, and the same-hour baseline p99 of 2.93 is not turn 0. |
| 290 | WRONG | `trace1-core.txt` is 30 reps at core 4.35–6.12 ms and writer wait 0.28 ms, but the cited runs `p3-rs-trace2` and `p3-rs-trace3` reach core 6.25 and 6.36 ms, readState 1.29 ms, and writer wait 0.55 ms. |
| 291 | SUPPORTED | `p3-lc-probe` and `p3-lc-probe-decay0` match the rung table, including p0 366.5/195.9/205.8 versus 280.1/193.9/202.0, p0−p4 of 44.2 MiB, covers 15.5 MiB, and VRAM flat. |
| 292 | WEAK | The `p3-mc` numbers match, including sweep RSS 343.9→279.6 and strip interval 6.054→6.060, but paced p99 rose 1.223→1.302 and the result still says "no turn or scroll cost". |
| 293 | SUPPORTED | `p3-xmx` matches sweep core max 399.8→276.9, all-core max median 406.5→344.8 (worst 366.1), and rep 0 core max 462.7/456.0→302.2/352.4; the row does not say the 321 MiB target is met. |
| 294 | SUPPORTED | Final JSON medians for library-scroll p99 run from 10.32 to 11.22, every run stays close on that family after the rerun, and `p3-fin-stall-13ac3cf` is 3 of 55 over 150 ms with worst 236.7. |
| 295 | SUPPORTED | `p3-ls` pooled medians are p99 9.170/10.481/9.155, dropped frames 9.5/20/10, RSS max 429.6/373.0/415.8 MiB, and 5000w p99 9.373/10.592/9.335. |
| 296 | SUPPORTED | The row is rule text only, and the first `p3-dc-a-1` JSON is timestamped 2026-12-10T03:43:35Z, 22 seconds after the row. |
| 297 | WRONG | Arm c keeps 9.0% of the RSS cut (4.4 of 48.9 MiB), but paced p99 is 1.183/1.261/1.249, so c is 5.6% over a and outside the within-3% rule written in row 296. |
| 298 | SUPPORTED | `p3-dd-probe` counted reps give p0 282.3, p4 237.8, and p6 216.1 MiB, and the row's timestamp sits after that probe and before `p3-dd-a-1`. |
| 299 | WRONG | The RSS failure is real (d keeps 9.3 of the 46.9 MiB cross-experiment cut, 20%), but firstFrame is 260.9 versus 236.9, which is −9.2% and not within 3%. |
| 300 | SUPPORTED | `p3-ls` and `p3-dc` give library-scroll p99 +1.31 ms (10.48−9.17), dropped frames 9.5→20, covers +4.4% (37 ms), and updates +4.5% (5.3 ms). |

## Report findings

1. Line 3 says HEAD is `590ac28`, 26 commits from `1df9de0`, plus a commit of this report. HEAD is `e579c28` (27 commits). `05-phase3.md` is untracked. `e579c28` commits the evidence and rows 294–300, not this report.
2. Line 53 cites `base14-only/rules.tsv` for the 85-rep table. That file has 70 reps, and webtoon worst predicts 0.4095 against an observed 0.4286. The 7 of 85 and 0.349/0.353 figures are in `base14/rules.tsv`.
3. Lines 19 and 115 say core time is 4.3 to 6.1 ms in all 90 traced reps and writer wait is at most 0.3 ms. `trace1-core.txt` is 30 reps at 4.35–6.12 ms and wait 0.28 ms. `p3-rs-trace2` reaches core 6.25 ms and readState 1.29 ms. `p3-rs-trace3` reaches core 6.36 ms and wait 0.55 ms. `updateChapters` holds the writer 34–40 ms in every counted rep of all three runs, not as one sighting.
4. The verdict table says "First-start core RSS 321 MiB | Met only with `-Xmx128m`" and quotes rep 0 at 302.2 / 352.4. Counted `rss.all.core.max` under `-Xmx128m` is median 344.8 MiB and worst 366.1. Section 7 then says the cut is "about 280 to 350 MiB". The sweep-phase median, 276.9, is the only figure under 321. The report's own rule says rep 0 is never counted, and one of the two warmups is 352.4.
5. Section 7 says "VRAM | 194 to 229 MiB". The sweep cell is `2.29e+05` KB, which is 223.6 MiB when divided by 1024. Memprobe VRAM, 195.9 MiB, was converted correctly. Strip-scroll VRAM in the same table is about 169 MiB, so 194–229 does not span the measured keys.
6. Section 9 says "covers 40 ms". `p3-dc` covers are 867.9 − 830.9 = 37.0 ms. "updates 5 ms" matches 5.3. "47 MiB" is the cross-experiment 46.9 rounded, not the gate-table sweep cut of about 53 MiB (376.8e3 → 322.6e3 KB).
7. Lines 17 and 112 mark the 7 wait sites "[M by lane]". Row 264 and `lanes/native/report.md` mark that list inferred. Lines 24 and 189 mark "50 µs of a 700 µs turn" "[M by lane]". Row 260 marks it "[I, lane kp1 split]".
8. Lines 41–51 say the rep formula matches "for every flaky rule" and list four worst-of keys. In `base14/rules.tsv`, rtl paced median predicts 0.041 and observes 0.118. The same file's r10 run fails core RSS median 467628 > 465000, and r08 fails strip-2000w open at 70.55 > 70. Neither is in the flake list.
9. Line 109 reports webtoon shown worst 74.5→76.3 under a header that names both `p3-n1` and `p3-n2`. `p3-n1` failed its pre-stated rule: shown worst 74.5→86.6 and slices median 39.2→45.1. Disclosure 5 names only the #433 rule failures.
10. "What moved" (lines 336–341) does not name cold-start firstFrame 249.1→276.1 (+10.9%, table line 208). The paired `p3-dc` arm says decay 0 did not move firstFrame (244.1 versus 244.0), so that gate shift is unnamed and unexplained. It also leaves unnamed, though inside the bounds, native rtl paced.max 1.549→2.657 and QML vertical jank 13.45→15.28.
11. Line 88 calls the opentrace ltr and webtoon closes "noisy keys" because the reruns passed. `p3-dc` moved opentrace ltr shown from 56.3 to 59.7 ms, onto the bound of 60. Final run medians were 60.107 and 60.189, and only the rerun cleared them. That is the same sign as the decay-0 arm, not a demonstrated noise pass.
12. P3 can hide a real regression. In `summarize.py`, a median over the bound is always close, and `gate.sh` passes the run when one rerun is clean. One worst-rep under 1.5× is a note and passes with no rerun. A median many times its bound never takes the 1.5× hard path (`rules.py` `judge()` returns early on every non-worst rule). Library scroll was not hidden: its rerun stayed close. The "slows 30% of reps by 20%" sentence is labeled inferred and is not computed by `rules.py`. The held-out replay uses the next baseline run as the rerun, so it tests unchanged code. The design set includes r01 and r02, which shared the machine with the lanes.
13. The 55-rep probe cannot hide the old stall when an open exceeds 150 ms: `gates.json` sets `of: any`, and `summarize.py` hard-fails that with no rerun. The live probe did fail, 3 of 55, worst 236.7, and rep 0 was 62.6 ms and excluded. It hides every regression that stays at or under 150 ms, and it watches only first-start native webtoon. The 99% figure is the binomial model on the diluted 27 of 335 pool. The one live probe, 3 of 55, would be about a 95% catch if that rate were the truth. Row 279 fixed the rule before the probe ran.
14. The allocator write-up is honest that HEAD keeps decay 0, that library scroll stays red, that both gentler arms failed a pre-stated RSS rule, and that the value is the user's call. It is not honest about the timing clauses. The arm table drops paced p99, which is where arm c missed the 3% rule (1.183→1.249). Section 9 says arm d's "every timing key matches the default" while firstFrame is 260.9 versus 236.9. The GUI-thread purge mechanism is marked inferred, which is right. The rules were timestamped before the A/B files.

## Top 3

1. P3 plus one rerun cleared a real decay-0 move that landed on a bound. Opentrace ltr shown went 56.3→59.7 ms in the interleaved arm, the final medians were 60.11 and 60.19, and the reruns passed. A median rule never hard-fails. Fix: keep the rerun, and add a pre-registered comparison of the candidate median to the baseline distribution. Publish the opentrace-ltr +6% beside the library-scroll +1.3 ms as a cost of decay 0.
2. The 321 MiB first-start core target is reported met under `-Xmx128m` while the measurements in that same cell miss it (rep 0 at 352.4, counted median 344.8, worst 366). Fix: change the verdict to not met, and separate the sweep-phase RSS (276.9) from the first-start peak (`rss.all.core.max`, and say when a number is rep 0).
3. Pre-stated timing rules failed and were then described as passed. Row 297 says arm c "restores every timing key" while paced p99 is +5.6%. Row 299 says "every timing key is within 3%" while firstFrame is −9.2%. The report's arm table omits paced p99, and section 9 repeats the arm-d sentence. Fix: put every pre-stated timing key in the table and mark the misses. The RSS reject of both gentler arms can stand.