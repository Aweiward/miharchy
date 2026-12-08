# Review pass 4, reviewer C: decision rows 243-246 and the final report diff

Method. I recomputed every number from `results/<label>/<scenario>/<rep>.json`, with rep 0 left out. I ran `ab6/count.py` as written. I read `runs/*/t0`, `copy.json`, `window.log` and the gate `.err` files. I checked `git` at `p2-s2` and `phase2`, the suite logs and `suites.tsv`. Fisher tests and Clopper-Pearson intervals are mine. [M] means I measured it from the files. [I] means I inferred it.

Most numbers hold. The A/B table cells, the gate cells, the suite counts and the p2-ab6 medians all reproduce. The defects are one miscount, counts that p2-ab6 made stale, two cells that pass 3's ltr correction did not reach, and an undo that deletes cited evidence.

## Findings, most severe first

### 1. [high] Old claim (e) survives in two places, and the ltr verdict hides the fresh gate's median fail

Where:
1. The top table, row "Native first page under 60 ms" (report line 24).
2. Section 6, row "opentrace ltr page shown, slow episodes" (line 1112).

Both cells say "Slow ltr page-shown reps come in episodes on both trees" or give only the quiet A/B (2 of 24 against 3 of 24). Both cells are the same as in `04-phase2.pre-r3.md`, so pass 3's ltr correction did not reach them. Row 244 accepted that correction and says "the verdict rows ... are rewritten to these numbers". For these two rows that is not true.

Evidence over every native `opentrace-ltr-2000w` rep [M]:

| tree | reps over 60 ms | 5-rep runs with median over 60 ms | runs with a slow rep in p2-ab3 and p2-ab4 |
|---|---|---|---|
| `32c7d9f` | 4 of 54 | 0 of 6 | 1 of 12 |
| `1168dcd` | 11 of 49 | 2 of 5 (`p2-fin3-gate-on` 63.84, `p2-ab3-b-r3` 68.59 ms) | 5 of 12 |

The only `32c7d9f` cluster is `p2-ab4-a-r3`, 75.19 and 60.03 ms (n=3). The `1168dcd` clusters are 4 of 5 and 3 of 5.

The verdict "Median met" is true for `32c7d9f` (`f2-head`). The final tip failed the same median on its fresh gate (63.8 ms, n=5, 58.1-68.7 ms).

The text should say: "Median met on `32c7d9f` (`f2-head`). On `1168dcd` the fresh gate fails it, 63.8 (56.2-68.7) ms, n=5 (`p2-fin3-gate-on`). Slow reps (over 60 ms) run 4 of 54 on `32c7d9f` and 11 of 49 on `1168dcd` over every native label. The quiet A/B read 2 of 24 and 3 of 24 (`p2-ab4-*`). See "After the table", item 3.6." Drop "episodes on both trees" from both cells, or give the run counts beside it.

### 2. [high] The "every label" counts marked [M] are stale after p2-ab6

The report adds p2-ab6 to the same cells, so "every native first-start run" now includes `p2-ab6-tip-*` (rev `f302847`, native, 50 traced opens, 8 stalls). The cells still print the pre-p2-ab6 counts.

| text says | where | recomputed [M] | how |
|---|---|---|---|
| traced webtoon "7 of 85 ... 230 to 255 ms" | top table, first-start cell | 15 of 135, 230.4 to 260.9 ms | native `opentrace-webtoon-2000`, every label, shown over 150 ms |
| "12 of 236" first-start webtoon opens | item 3.8, section 6 row (line 1111), section 8 | 20 of 286 | 5 of 151 strip plus 15 of 135 traced |
| "221 to 255" | section 6 row | 221.0 to 260.9 ms | same set |
| stall "+180 to +186 ms", "180 to 186 ms" | item 3.7 diagram, section 6 row | 180.3 to 192.4 ms over the 15 traced stalls | shown minus scanned; `p2-ab6-tip-r5` rep 3 reads 192.4 |
| "7 stalled of 80" as the only traced set | item 3.7 | 7 of 80 (`p2-ab5`) and 8 of 50 (`p2-ab6`) | same rule |

Steady stays 0 of 116. First start against steady is now 20 of 286 against 0 of 116 (two-sided Fisher 0.0015). The 70 ms strip rule (6 of 151) is unchanged, because p2-ab6 ran no strip.

The text should give the counts with p2-ab6, or say "before p2-ab6" beside each old count.

### 3. [medium] Row 246 and the item 3.10 table: "8 stalls ... in 7 of 10 runs" is 6 of 10

`count.py` lists the 8 stalls by round: r2 rep 3, r3 reps 1 and 2, r4 rep 1, r5 rep 3, r6 rep 3, r10 reps 2 and 4. That is 6 rounds: 2, 3, 4, 5, 6 and 10 [M]. No warm-up rep went over 150 ms. The text should say "8, in 6 of 10 runs (230 to 261 ms)".

The other p2-ab6 numbers reproduce [M]:
1. Base-v2: n=100, shown 91.73 (88.29-138.95) ms, scanned to shown median 26.13 and max 28.64 ms, 0 stalls, 0 other opens over 150 ms.
2. Tip: n=50, shown 57.34 (56.07-260.88) ms, scanned to shown median 11.98 and max 192.36 ms, 8 stalls (230.4-260.9 ms).
3. Every rep has errors `[]`. `ab.log` holds no FAILED line.

### 4. [medium] p2-ab6 changes the tree and the view together, so "the stall arrived ... by phase 1 [I]" rests on one old-bench tree

p2-ab6 compares base-v2 on the QML view with the tip on the native surface. It shows that the shipped tip is worse than base-v2 at the worst rep [M]. It does not show whether the stall belongs to the native surface or to the tree.

The missing arm exists in part [M]. On the current bench, the QML view on every tree after `e327a78` reads 0 of 105 first-start opens over 150 ms (70 strip, 35 traced, 14 labels). On `32c7d9f` and `1168dcd` alone it reads 0 of 20 (`p2-fin-f2-qml`, `p2-fin2-gate-off`, `p2-fin3-gate-off`). Those QML runs make about as many grid files as the native ones (traced 201-203 against 195-221, strip 527-533 against about 547). At the native rate of about 7%, 0 of 20 has a 23% chance, so this is a lead, not a result [I].

Item 3.10 and row 246 then rest "by phase 1" on `df89454` alone. Its 4 stalls of 20 ran on the old bench on 12-05, with no fsync log, on the steady fixture. Row 244 discounted base-v2's 12-05 outliers for the same reasons. Two more facts the text leaves out [M]:
1. `df89454` is `e327a78` plus one commit, the four-connection cover cap. Phase 2 carries it as `80d853c` (report line 482).
2. `e327a78`'s 20 traced opens (10 first start, 10 steady) all read scanned to shown 21-30 ms. Its first-start opens are slow before `readerOpen` (197-268 ms), a different stage.

The text should say: "Base-v2 does not have the stall (0 of 100) [M]. When it arrived is not shown. Its only sighting before phase 2's native surface is `df89454` (`e327a78` plus the cover cap), on the old bench with no fsync log. `e327a78` reads 0 of 20. On the current bench the QML view on phase 2 trees reads 0 of 105 [M]." Label "by phase 1" [G], or drop it. The same correction applies to row 246's "before or in phase 1 [I]" and to "a phase 1 QML tree".

### 5. [medium] The merge undo deletes the gate rows the report cites

The merge claims hold [M]:
1. `8dace0e` has parents `b4e24dc` (`perf/phase2` before) and `f302847` (`perf/p2-stack2`, which is `1168dcd` plus 4 `gate-runs.tsv` rows).
2. Neither branch has an upstream. No remote-tracking ref contains `8dace0e`. The reflog shows a local `commit (merge)`.
3. `-m 1` names the right parent.

The undo has a cost the report does not give. Under `.claude/perf`, `git diff b4e24dc 8dace0e` adds 15 rows to `gate-runs.tsv` and changes `gates.json` and `00-framing.md`. `git revert -m 1 8dace0e` removes all 15 rows from `perf/phase2`. Those include `p2-fin2-gate-on/-off` and `p2-fin3-gate-on/-off`, which item 3.1 cites as "`gate-runs.tsv` row 2026-12-08T07:25:30Z". A later merge of `perf/p2-stack2` would also not bring its commits back until the revert is reverted.

No commit follows `8dace0e` yet, and nothing is pushed. So `git reset --keep b4e24dc` in the `phase2` worktree also undoes it, with no revert commit. Use `--keep`, not `--hard`: that worktree holds an uncommitted `decisions.tsv`, which the merge does not touch. `git branch -f` refuses, because `perf/phase2` is checked out there.

The text should say: "`git revert -m 1 8dace0e` undoes it. It also removes the 15 gate rows the merge brought, including the ones this report cites, and a later re-merge then needs the revert reverted. While nothing follows the merge, `git reset --keep b4e24dc` undoes it with no revert commit."

### 6. [medium] "Base-v2 never shows it" is overstated

Where: section 6 row (line 1111) and section 8.

The evidence is 0 of 100 traced first-start opens (`p2-ab6`). The 95% upper bound of 0 of 100 is 3.6%. The current bench adds 0 of 20 (`p2-base`, `p2-fin-f2-base`). Base-v2 also has one 297 ms strip open of unknown stage (label `base-v2`, old bench, 1 of 25).

The text should say: "Base-v2 reads 0 of 100 traced first-start opens (`p2-ab6`) and 0 of 20 more on the current bench [M]."

### 7. [low] Labels that claim more than a run measured

1. Section 8: "it sets the worst rep of the first-start strip open [M]". No strip open was traced (item 3.7 says so). Use [I].
2. Section 3 note (line 560): "`p2-fin3-gate-on` failed the strip worst rule on one such rep [M]". "Such" says it was the stall, which is [I]. The fail itself is [M].
3. Item 3.2: "The cause on both trees is #433 [M]". The two gate-off runs measure the jank medians. They do not measure the cause. Use [I], or name the run that tied these turns to #433.
4. The top-table first-start verdict cites p2-ab6's traced "shown" (261 against 139 ms). Section 3 says the target's webtoon number is `strip-2000` `open.ms`. That key has its own measured breach. `p2-fin3-gate-on` strip worst 232.5 ms is over base-v2's 126 ms cell [M]. Cite both, and say which metric each is.
5. "Base-v2 does not have the stall [M]" holds for traced webtoon opens only. Say "in traced first-start webtoon opens".

### 8. [low] Item 3.6: "Every slow ltr rep waits 25 to 45 ms for the page list" fails over every label

Item 3.6 states it after "Over every native label". Over every native label, 19 of 21 slow reps wait 25.6 to 45.1 ms [M]. The other two:
1. `p2-fin-f2-head` rep 3: shown 62.28 ms, page list 22.0 ms. It lost its time after the list.
2. `p2-int4-gate-on2` rep 4: shown 84.49 ms, page list 48.3 ms.

Fast reps read 19.9 to 23.3 ms (n=114). Pass 3 B raised the first exception, and it is still unfixed. Say "19 of 21 slow reps" or scope it to p2-ab3 and p2-ab4. Those read 25.6 to 45.1 ms, n=10.

### 9. [low] The run-level Fisher figure is one-sided

Item 3.6 and row 244 say "1 of 12 runs against 5 of 12 ... (Fisher about 0.08)". That is one-sided (0.077). Two-sided it is 0.155. In the same sentence the reps figure "two-sided Fisher about 0.05" is two-sided (0.048) [M]. Say "one-sided 0.08 (two-sided 0.16)".

### 10. [low] Claim (f) holds per rule, not per key

`/tmp/gate-p2-fin3-gate-on.err` lists exactly 3 `GATE FAILED` lines [M]. `4bc5ded` tightened the opentrace ltr key itself: its native worst went from 90 to 77 ms. That key fails, on its older 60 ms median. Line 799 says "Every key that `4bc5ded` tightened or added holds, except the new native strip-2000 worst". It should say "every rule". The disclosure 1 cell says "every other key", which is correct.

### 11. [low] Smaller text errors

1. Review coverage row: "Pass 3 ... found five of them in need of correction". Reviewer A gave "correct it" to all six rows (237 to 242). Reviewer B gave five (237 holds). Say "six (A) and five (B)".
2. Cross-family review row, unchanged: "Both review passes are Claude". The row below says three passes ran.
3. Number rules:
   - Top-table first-start cell, "A rare webtoon stall adds about 180 ms": no n and no label. Use "180 to 192 ms over scanned to shown in 15 of 130 traced opens (`p2-ab5`, `p2-ab6`)".
   - Disclosure 1 cell, "median 63.8 ms against 60 ms": no n or range. Add n=5 and 56.2-68.7 ms.
   - The ltr top-table cell gives the p2-ab4 medians with no range. Add 51.16-75.19 and 50.06-74.55 ms.
4. Commit messages. `f302847` says "interleaved A/Bs show both keys flake on `32c7d9f` too". `8dace0e` says "find both slow modes on `32c7d9f` too". Both commits are local. The owner can reword them before a push.
5. Row 243 cites `resume2.log`, which is 0 bytes. The retest of `d280299` rests on `c-d280299*.log`. That log shows `:server:test` executed (not UP-TO-DATE) at 10:36:37Z, after p2-ab5.

## Claims (a) to (g)

| claim | verdict | evidence |
|---|---|---|
| (a) neither failed key is caused by `1168dcd`'s code | Strip: supported. The rates match, 2 of 78 against 3 of 73 (two-sided Fisher 0.67) [M], and the code reading holds [I]. Ltr: code reading only [I]. The data lean toward `1168dcd` (finding 1). The report now says so in items 3 and 3.6, but not in the two cells of finding 1 | I traced the callers at `1168dcd`. The `Local` folder lambda runs only for `LOCAL_SOURCE` (`Browse.kt` 151, 437, 458; `Updates.kt` 267). Every fixture manga has the one MangaDex source (`fixtures.py` argument 6, `bench.sh` 123). `FlareSolverr.settings` runs only in `pass()`, after `isChallenge` (`Network.kt` 132-134). `imageIoSkip` returns the old skip for a cover in budget. `chapterPages` takes the `archive` branch (`Browse.kt` 348) |
| (b) the strip worst is a first-start webtoon stall of about 180 ms between scanned and shown | Overstated only in section 8 ([M] should be [I]). Item 3.7 now says [I], which is right. The stage is traced for webtoon opens only (15 of 130, 180.3-192.4 ms). The strip stalls fit by size (+166 to +184 ms over a 55 ms median) and by decodes (5 of 5 stalled strip opens decode 3 pages, against 79 of 146 normal) [M] | findings 2, 7 |
| (c) base-v2 has the same stall | Withdrawn, correctly. p2-ab6 shows that base-v2 lacks it in traced first-start opens, 0 of 100 [M]. "Never" overstates it (finding 6). The run does not separate tree from view (finding 4) | p2-ab6, `count.py` |
| (d) first-start only | Item 3.8 says "not shown", which is correct. The section 6 row says "shows on the first-start fixture only" with its counts, which is acceptable if the counts are updated (20 of 286 against 0 of 116). No run interleaved the two fixtures | finding 2 |
| (e) the ltr slow reps are episodic on both trees | Overstated. It survives in two cells (finding 1). The `32c7d9f` cluster is one 3-rep run with a 60.03 ms rep | finding 1 |
| (f) every other key `4bc5ded` tightened or added holds on `p2-fin3-gate-on` | Supported [M], as "every other rule" (finding 10) | `.err`, `gates.json` at `4bc5ded~1` and `4bc5ded` |
| (g) the 16% gate-flake estimate | Gone from the report. Item 3.11 now gives 6 of 151 over 70 ms and 18% (7 to 36%) for the strip rule alone. That reproduces: 1-(1-6/151)^5 = 18.4%, and the 95% interval 1.5-8.5% gives 7.1-35.7% [I]. It assumes independent reps. Strip stalls sit 2 in one label, 3 in 3 labels | `results/*/strip-2000` |

## Confounds

Checked, no effect found [M]:
1. p2-ab6 order. Rounds alternate. The tip stalls 3 of 25 when base-v2 runs first and 5 of 25 when the tip runs first.
2. p2-ab6 fixture copy. `copyMs` reads 7.2 to 7.8 s on both arms. The 8 stalled reps read 7.2 to 7.7 s.
3. p2-ab6 rep counts. Base-v2 ran 10 reps a round and the tip 5. More reps can only raise base-v2's worst, so the worst-rep comparison is conservative.
4. p2-ab6 isolation. No results directory outside p2-ab6 was written from 10:55Z on. No rerun or p2-ab7 exists.
5. p2-ab6 rule timing. Row 245 is stamped 11:02:51Z. The first run started 11:02:53Z (`ab.log`, `p2-ab6-base-r1` rep 0 at 11:03:10Z). `count.py` was written 11:04:53Z, before the first tip rep (11:05:58Z). The row is uncommitted, so its stamp is self-reported.
6. The QML gate in p2-ab3. I listed the run before each p2-ab3 ltr run. Arm a followed gate-off runs in rounds 1 to 3 with 0 slow reps. Arm b followed gate-off runs in all 4 rounds and went slow in rounds 2 and 3. No pattern ties the slow runs to what ran before.
7. Native build and QML cache. One native build for every native arm. The QML cache is per label, the same for both arms.

Not controlled:
1. Tree and view change together in p2-ab6 (finding 4).
2. The stall and the grid files. Stalled traced opens end with more grid files, in p2-ab5 (212-215 against 195-204) and in p2-ab6 (213-221 against 198-203) [M]. The extra files can be an effect of the longer run [I].
3. Shared worktree. The tip arm ran from `p2-s2` at `f302847`, which is clean (no `+dirty`). `f302847` differs from `1168dcd` only in `gate-runs.tsv` [M].

## Pass 3 corrections: are they now true in the report?

| accepted in row 244 | status |
|---|---|
| base-v2 1 of 25, old bench, other stage, 0 of 20 now, 0 grid files | Done (item 3.10) |
| "base-v2 stalls too" removed | Done. It is replaced by p2-ab6. "Never" is overstated (finding 6) |
| grid files and decode count as leads; "counters match" removed | Done (item 3.9) |
| `df89454` same stage, 171-188 ms, 4 of 20 | Done. The inference built on it is weak (finding 4) |
| ltr pooled 4 of 54 against 11 of 49; 2 of 5 runs; 5 of 12 against 1 of 12 | Done in items 3, 3.6, disclosure 1 and disclosure 7. **Not done** in the ltr top-table row or the section 6 ltr row (finding 1). The Fisher sidedness is wrong (finding 9) |
| "first start only" not a fact | Done in item 3.8. The section 6 row is acceptable once its counts are updated |
| 16% replaced by 18% (7-36%), strip only | Done. No "16%" is left |
| gate-on strip others 52.9-60.2 ms (n=4) | Done (item 3.1) |
| gate-off rule set differs from `32c7d9f`'s | Done (items 3.2, disclosure 1). Line 798 and line 1157 say `p2-fin2-gate-off` fails 3 keys, which is true for `32c7d9f` |
| no claim that the A/Bs clear `1168dcd` | Done in the report. It survives in two commit messages (finding 11.4) |

## Suites and the other row 243 numbers: all hold [M]

1. `suites.tsv` holds 107 rows for the 107 commits of `e327a78..1168dcd`. None is missing, extra or doubled.
2. The window passes every test at every commit, 799 to 818 per commit, and 817 of 817 at `1168dcd`.
3. Core reads 151 to 184 tests with 0 failures and 0 errors.
4. Of the 107 `c-*.log` files, 41 show `> Task :server:test` executed and 66 show it `UP-TO-DATE`.
5. `f3df309` ran it. `4bc5ded` and `1168dcd` reused it. `4bc5ded` changes `gates.json` only.
6. The counts come from `build/test-results/test/*.xml`, so a reused commit reports the counts of the run it reused.
7. The cited lines match `1168dcd`: `Network.kt` 134, `Browse.kt` 348 and 363, `bench.sh` 123, `fixtures.py` 79.

## Report rules

1. Long dash characters: none in the whole report.
2. "Mihon": none in the whole report.
3. Pronouns: no he or she.
4. Colons: the only two colons in added lines introduce a block (the diagram and the p2-ab6 table).
5. The owner's calls are presented:
   - Disclosure 7 offers three options.
   - Item 3.11 says "your call".
   - Section 13 item 6 says the merge was done without approval.
   - The undo it offers needs the caveat in finding 5.
   - Row 246's "the stall is the top candidate next move" appears in the report as "a nearer candidate" in section 8. That is presented, not decided.
6. The number-rule gaps are in finding 11.3.

## Verdict per row

- 243: holds. Every number reproduces. The `d280299` retest rests on the core log, because `resume2.log` is empty.
- 244: holds, with one fix. Its numbers reproduce. "About 0.08" is one-sided (two-sided 0.155). Its result line, "the verdict rows ... are rewritten", is not yet true for the ltr top-table row and the section 6 ltr row.
- 245: holds. `count.py` applies the rule as written, and both were fixed before any tip data. The rule's "0 of 100 means worse at the worst rep" outcome did not require the tip to stall. It did stall, 8 of 50, so the outcome stands.
- 246: correct it. "In 7 of 10 runs" is 6 of 10. "Before or in phase 1 [I]" rests on `df89454` alone, an old-bench QML tree, while the current bench reads 0 of 105 for the QML view on phase 2 trees. The other numbers reproduce.
