# Review A: decision rows 237-242 and the report edits (pass 3)

Method. I recomputed every number from `~/.cache/miharchy-bench/results/<label>/<scenario>/<rep>.json` (rep 0 excluded), the `.err` files in `/tmp/gate-p2-fin3-gate-{on,off}.err`, `gates.json` at `4bc5ded~1`, `4bc5ded` and `1168dcd`, and `git diff 32c7d9f 1168dcd`. Fisher tests and Wilson intervals are mine. [M] = I measured it from the JSON. [I] = I inferred it.

Most numbers hold. Section A lists the ones that do not, with the fix. Section B judges claims (a) to (g). Section C lists the confounds. Section D checks the report rules. Section E gives one verdict per row.

## A. Findings, most severe first

### A1. Row 242 and the report: "base-v2 has the same stall" is not supported, and one count is wrong [M]

1. Count. Row 242, the first-start table row and "After the table" item 8 say base-v2 has "1 of 30 strip-2000 opens at 297 ms". Raw data: rev `61a02ae` has n=25 strip-2000 reps (labels `base`, `base-synced`, `base-v2`, `p2-base`, `p2-fin-f2-base`, 5 each). One rep is over 150 ms (297 ms, `base-v2` rep 1). The text should say "1 of 25". The "1 of 15 traced webtoon opens at 409 ms (`trace-base`)" holds (n=15, labels `p2-base`, `p2-fin-f2-base`, `trace-base`).
2. Stage. The base-v2 stall is in a different stage. `trace-base` opentrace-webtoon-2000 rep 4 reads readerOpen 14, pagesListed 26, **fileWritten 344**, scanned 382, shown 409 ms. The 4 normal reps read fileWritten 26 and shown 88-92 ms. So the loss is +318 ms between `pagesListed` and `fileWritten`, before the scan. The native stall is +180 to +186 ms after `scanned`. `fileWritten` does not exist in the native trace.
3. Same label, second hit. `trace-base` opentrace-webtoon-plain-2000 rep 5 reads fileWritten 344 ms, shown 362 ms. The 4 other reps read fileWritten 26-69 ms. That is a second base stall of +318 ms with the same 344 ms stamp, and no text counts it. Over the three base trace scenarios the base tree has 2 of 20 traced first-start webtoon opens at +318 ms.
4. Strip. The base strip stall (297 ms) is +211 ms over its label's other reps (84-90 ms). That does not match 180 either. No stage trace exists for it.

Text should say: "Base-v2 also has rare slow first-start webtoon opens, but in an earlier stage and with a different size (+318 ms between page list and file written, 2 of 20 traced reps, `trace-base`; strip-2000 1 of 25 at 297 ms, `base-v2`). They are not shown to be the same stall as the native one (+180 to +186 ms after the scan)." Drop "So the stall is older than the native surface" or label it [I]. "Base-v2 stalls too" should be "base-v2 has a different rare slow open". Claim (c) is **not supported as "the same stall"**. It is supported only as "rare slow first-start opens exist on base-v2 too".

### A2. Rows 240 to 242 and the report: the opentrace ltr "same rate on both trees" is not supported by the data [M]

Over every native `opentrace-ltr-2000w` rep (my count by `rev`):

| tree | reps over 60 ms | reps with page list over 24 ms (the slow mode) |
|---|---|---|
| `32c7d9f` | 4 of 54 (7%) | 3 of 54 (6%) |
| `1168dcd` | 11 of 49 (22%) | 11 of 49 (22%) |

Fisher two-sided: p=0.048 (over 60 ms), p=0.019 (slow list). The three A/Bs alone (all interleaved): 2 of 44 against 8 of 44, two-sided p=0.089, one-sided 0.045. The one run that supports "no difference" is the quiet A/B (`p2-ab4-*`): 2 of 24 against 3 of 24, medians 56.20 and 56.27 ms [M]. It has no power for 7% against 22%. I estimate under 40% power, by arithmetic from the counts. Rows 240 to 242 weigh the quiet A/B as the answer and the other 2 data sets as noise (clustering). The clusters themselves are lopsided. Reps with 3 or more slow in one label run: `1168dcd` 2 labels (`p2-ab3-b-r3` 4 of 5, `p2-fin3-gate-on` 3 of 5), `32c7d9f` 0 labels.

What the data support: the code diff does not reach this path [I, read]. No A/B separated the trees at the quiet condition. The pooled counts point at `1168dcd` (p about 0.02 to 0.05), so "not caused by 1168dcd" is a code-reading conclusion [I]. It is not a measured one [M].

Text should say instead (report items 3.5, 3.6, the row-24 cell, the first paragraph of disclosure 1, disclosure 6, item 3.11, and rows 240 and 242): "The quiet A/B found 2 of 24 and 3 of 24 slow reps. Pooled over every native label, the slow mode reads 4 of 54 on `32c7d9f` and 11 of 49 on `1168dcd` (Fisher p about 0.05 two-sided). The A/Bs cannot rule out a higher rate on `1168dcd`. The core diff does not reach this path [I]." The merge rationale ("because the A/Bs show the red keys are not caused by 1168dcd") must change to "because the code diff does not reach them [I] and the quiet A/B found no difference [M]".

Related items:

- "episodic on both trees" (claim e). The only `32c7d9f` cluster is `p2-ab4-a-r3`, 2 of 3 reps. The second rep reads **60.03 ms**, 0.03 ms over the bound. Its page list is 25.6 ms, so it is a real slow-list rep, but it is a thin base for "cluster on both trees". Better evidence is `8584ed8` (`p2-int4-gate-on` 2 of 5: 74.7 and 73.8 ms). Cite that, not only the 60.03 ms rep.
- Item 3.6 "about 1% if reps were independent at a 10% rate" [I]. The 10% is arbitrary. Binomial P(3 or more of 5) is 0.9% at 10%, 2.5% at 14.6% (the all-tree rate, 15 of 103) and 7.4% at 22% (the `1168dcd` rate). Give the observed rates, not 10%.
- Row 238 "slow reps (over 60 ms) appear on 6 trees": 5 trees are named. The sixth is a run with no rev (`p2-int3-par-u3`, n=2). Say "5 trees (and 1 run with no rev)". The other counts in row 238 recompute (32c7d9f 2 of 30, 1168dcd 8 of 25, 8584ed8 3 of 15, a0c16f8 1 of 5, 0ef20da 1 of 5) and row 240's "every other tree together 8 of 62" recomputes.

### A3. Report: the strip-2000 "stage" is [I], not [M]; one strip stall is a different size [M]

The strip scenario records only `bench.open.ms`. It has no `scanned` or `shown` stages. Only `opentrace webtoon 2000` was traced (`p2-ab5-*`, 7 slow reps, `scanned->shown` 180.3-186.5 ms against a median 11.9 ms over all 80 reps). Item 7 says "The strip-2000 worst comes from a first-start webtoon stall" and the new table row says "[M] for the stage (`p2-ab5-*`)" for a row that counts strip opens. For strip, the stage is [I] (same size, same fixture class, same arm mix).

The size match is not exact either. Strip stalls minus their label's median: `p2-fin3-gate-on` rep 4 +178 ms, `p2-ab4-b-r7` +183, `p2-ab5-a-r1` +184 and +179, but `p2-ab3-b-r2` rep 4 (221.0 ms) is **+167 ms**, 12 to 18 ms short of the 180-186 cluster. Say "165 to 185 ms for strip opens [M], about 180 ms in the traced opens [M]". Also the `scanned->shown` values sit in two steps (180.3-180.5 and 186.3-186.5 ms, 6 ms apart, 4 and 3 reps). That fits a 6.0 ms frame step on top of a fixed delay and is worth one sentence.

### A4. Rows 237, 238 and report items 3.1, 3.2: small number and wording errors [M]

1. Row 237 says "fails 3 keys". The `.err` file shows 3 failed **rules** on 2 keys: opentrace ltr median, strip-2000 worst 126, strip-2000 worst 70. Gate-runs counts "3 failed" (rules). The report is right ("3 rules on 2 keys"). Row 237 and the "3 #433 jank keys" wording in the report (disclosure 1, item 3.2) should say "3 rules on 2 keys".
2. Row 237 and item 3.1: "the others 49-60" and "Its other 4 reps read 49 to 60 ms". Recomputed: the other 4 strip-2000 reps of `p2-fin3-gate-on` read 52.9, 53.9, 54.3, 60.2 ms. Text should say "53 to 60 ms (n=4)".
3. Row 237 "Both keys sat at the same bounds before 4bc5ded". True for ltr (60 median, native). For strip, the 126 worst existed; the **70 worst is new in 4bc5ded** (the diff already says so at the end of disclosure 7, row 760). Row 237 should say "strip-2000 126 older, 70 new".
4. "`p2-fin3-gate-off` fails the 3 #433 jank keys, as on `32c7d9f`" (rows 238, report disclosure 1). Not the same set. `p2-fin2-gate-off` (`32c7d9f`) failed paced p99 median for ltr 17.53, rtl 17.43 and vertical 17.51 ms (bound 16). `p2-fin3-gate-off` (`1168dcd`) fails ltr median 18.12, **ltr worst 18.95 (bound 18, passed at 17.97 on fin2)** and rtl median 17.67 ms. Vertical median now passes (14.21). All values n=5, QML view, load similar (median 1.65 against 1.67). Say "fails the same two jank keys (ltr and rtl), with ltr about 0.6 ms higher and its worst past the 18 ms bound this time". Do not say "as on 32c7d9f".
5. Row 241 "readerOpen (8-9 ms)" for the 7 slow reps. Recomputed 8.1-10.0 ms (the diagram says 8-10, which is right). Fix the row, not the report.
6. Row 241 "about 16%". 1-(1-5/151)^5 = 15.5%, and with 0.033 it is 15.4%. Write "about 15%".

### A5. The 16% gate-flake estimate (claim g) holds as [I] but is thinner than written

- 5 of 151 over 150 ms is a rate of 3.3% with a 95% Wilson interval of 1.4% to 7.5%. The 5-rep gate flake then runs 7% to 32%, not "about 16%". Give the range.
- Per tree: `32c7d9f` 2 of 78 (2.6%, flake 12%), `1168dcd` 3 of 73 (4.1%, flake 19%). Both inside the interval. "On either tree" is fine.
- It covers only the strip-2000 worst rule. The same gate also carries the opentrace ltr median rule, whose flake is separate (A2). The text gives one number for "the gate", so say "the strip-2000 worst rule alone".
- Independence. Strip stalls: 4 labels of 43 hold one (one label holds 2). Under independence I expect about 5.7 labels with at least one, so the data do not argue against it. The webtoon trace: 7 of 16 labels hold one, 5.6 expected. Independence is fine here (it is not for the ltr slow mode). Say so.
- Item 3.7 "Paged first start read 0 of 25. 25 reps cannot exclude a rate of 3 to 8%". The 95% upper bound for 0 of 25 is 13%. Write "cannot exclude a rate up to about 13%". The 0 of 116 steady opens give a bound of 3.2%.

### A6. Claim (d) "first start only": supported as a fixture contrast, with a measured lead the text omits

- Stalls: 12 of 236 native opens on the `-2000` fixture (no grid covers). 0 of 116 on `-2000w` (strip-2000w 0 of 63, opentrace-webtoon-2000w 0 of 53). Fisher two-sided p=0.011 [M]. So the stall does not appear on the pre-warmed fixture.
- "First start" here means "the fixture without grid covers", not a user's first launch. `-2000` and `-2000w` differ only by the grid covers the core made (`bench.sh grid`). Say "on the fixture without grid covers".
- Lead, measured: in `p2-ab5` the 7 stalled opentrace webtoon reps ended with **212-215 grid files**, and all 73 normal reps ended with 195-204 (median 200). Their run time is also longer by about 200 ms (6014-6068 ms against 5794-5954 ms). That separation is clean. A stalled run is 12 files ahead, which fits about 180 ms of extra time only if the core makes covers at about 65 files per second. The core is generating covers while the reader opens. The text says "mechanism unknown" and "no timer in native/src". Add: "stalled reps end with 12 or more grid files than normal ones (212-215 against 195-204, n=7 and 73, `p2-ab5-*`)". It is a lead for the owner, not a cause [I]. The `native/src` grep is right (I found no timer there, only a `st != 200` check). It does not cover `window/` or core. Window QML has one 150 ms timer, in `UpdatesView.qml`, not on the reader path.
- Risk in the A/B design: all 3 strip stalls of arm a in `p2-ab5` sit in one label, `p2-ab5-a-r1` (strip reps 1 and 3, plus opentrace rep 1). It was the first label after the suite pause. So "quiet A/B found the strip stall on `32c7d9f` too" rests on one label. The 3 earlier stalls on `1168dcd` sit in 3 different labels. Overall rates stay equal (2 of 78 against 3 of 73, Fisher p=0.67 two-sided).

### A7. Claim (f) holds

"Every other key `4bc5ded` tightened or added holds on `p2-fin3-gate-on`" is supported [M]. `/tmp/gate-p2-fin3-gate-on.err` lists exactly 3 `GATE FAILED` lines (opentrace ltr median, strip-2000 worst 126, strip-2000 worst 70), plus one note (library-scroll-5000w fsync 51 ms before the window). I recomputed the gate in `summarize.py` rules: a key with missing data or a missing rep fails, so no key was skipped. The 15 keys that `4bc5ded` tightened pass, and so do its 6 new native bounds apart from the strip-2000 70 ms worst. It only covers the native gate. The same sentence in disclosure 7 (row 760) sits beside gate-off, which fails 3 jank rules that `4bc5ded` did not touch. Add "on the native gate".

## B. Claims (a) to (g)

| claim | verdict | evidence |
|---|---|---|
| (a) neither failed key is caused by 1168dcd's code | strip: supported [I], rates equal (2 of 78, 3 of 73). ltr: **not measured**; code reading only [I]; pooled data point the other way (A2) | A2, A5 |
| (b) strip worst is a ~180 ms stall between scanned and shown | overstated. Traced for opentrace webtoon [M] (180.3-186.5 ms, 7 reps). For strip it is [I], and one strip stall is +167 ms | A3 |
| (c) base-v2 has the same stall | **not supported**; base has a different stage and size; count is 1 of 25 | A1 |
| (d) first start only | supported for the fixture without grid covers (12 of 236 against 0 of 116); wording and lead to fix | A6 |
| (e) ltr slow reps are episodic on both trees | overstated; real on `1168dcd`, `8584ed8`; one thin cluster on `32c7d9f` (60.03 ms) | A2 |
| (f) every other key holds | supported (native gate only) | A7 |
| (g) 16% | supported as [I] with a range of 7% to 32% and a rounding fix to 15% | A5 |

## C. Confounds the A/Bs did and did not control

Controlled:
- Arm order. Rounds alternate (a b, then b a). All 3 A/Bs.
- Native build. `bench.sh` keys the native build on a hash of `native/` sources, and both trees hold identical `native/`. Both arms ran the same `.so`.
- QML cache. It is per label, so a stall is not a cache effect that favors one arm.
- Fixture copies. `copyMs` is 8772-9372 ms on every ltr rep; the 10 slow-list reps read 8808-9140 ms. No link.
- Revs. Every A/B rep carries `rev` and `coreRev` equal to its arm (`32c7d9f` or `1168dcd`), no `+dirty`.

Not controlled or weaker than written:
- `p2-ab3` ran under load from other work. The runs are serialized by the bench lock, but test suites and the QML gate (`p2-fin3-gate-off` ran 07:25 to 08:39Z, `p2-ab3` 07:39 to 08:47Z) shared the machine. Row 240 correctly drops the load argument (in `p2-ab3-b-r3` the fast rep had the highest load, 3.43). The ab3 result (0 of 20 against 5 of 20, p=0.047) is a real difference in an interleaved design. Calling it clustering does not remove it, because all the clusters landed on one arm.
- `p2-fin3-gate-off` (the jank rules) ran in the same loaded window, and is read as a final result. Its ltr median is 0.6 ms above `p2-fin2-gate-off`. The jank keys are the least stable ones in this gate. The rows say nothing about this.
- The "quiet" A/Bs ran at 1-minute load median 2.0 to 2.2 (16 cores), above the gates (1.6 to 1.8). The load is the bench's own, but "nothing else on the bench" is not measured. Say "no suite or gate scheduled".
- Arm b ran from the shared worktree `p2-s2`. Arm a ran from `p2-a32`. Different core builds (gradle) and different paths. `rev` is the only guard. No sign of a mix.
- The first label of `p2-ab5` (arm a, round 1) holds 3 of 9 stalls and sits right after a pause. See A6.
- Page cache and JVM state. Each rep starts a fresh core, but the fixture copy and the JIT are cold each time. This is the same for every arm.

## D. Report rules

- Long dashes: none in the added lines (`grep` for em and en dashes found none). "Mihon": none. "he/she": none. People are "you" and "they" (none appear).
- Colon joining two clauses mid-sentence: none in the added lines. The two block-introducing colons (item 3.7, item 3.4) end a sentence.
- Every number needs a unit, n, median and range or worst, and a label. Gaps:
  - Disclosure 1 cell "median 63.8 ms against 60 ms" and "worst 232.5 ms": no n, no range, no label except `p2-fin3-gate-on`. Item 3.1 gives the n (5 reps) and the reps. Copy "n=5" and the range into the cell.
  - The row-24 cell "2 of 24 ... 3 of 24, medians 56.20 and 56.27 ms" has no range (51.16-75.19 and 50.06-74.55 ms).
  - Item 3.10 "3.3% stall rate" has no n. Add "5 of 151 strip-2000 opens".
  - Disclosure 6 and item 3.11 give no numbers (fine).
- "Keiyoushi extensions": nothing added mentions it. OK.
- Owner's calls. Disclosure 7's "You can keep both bounds ... Or you can fix the first-start stall first" and "The two keys' bounds and rules are your call" present the choice. Disclosure 6 and item 3.11 present the local merge as done and justified. Say "I merged ... on my own call; the A/Bs did not separate the trees" so the owner sees it was the agent's call and what it rested on. Disclosure 6 already says it is local and reversible, which is good.

## E. [M] labels with no measuring run

1. "base-v2 has the same stall" [M] (items 3.8, table row): no run measured sameness; the stage differs (A1).
2. "The stall hits strip-2000 ... first-start webtoon stall ... stage" [M] (table row "[M] for the stage"): no strip run recorded a stage (A3).
3. "episodic, not tree-specific [M]" (row 242, item 3.6): the measured rates differ between trees (A2).
4. "the stall ... shows on a first start only [M]" (item 3.7): measured on the fixture, not a user's first start (A6).
5. "Every slow rep waits 25 to 45 ms for the page list, against 20 ms [M]" holds: slow 25.6-45.1 ms (n=10 over ab3 and ab4), fast 19.9-23.3 ms (n=78).
6. "No timer near 180 ms in native/src [M grep]" is real but covers `native/src` only (A6).

## F. Verdict per row

- **237 correct it.** "fails 3 keys" is 3 rules on 2 keys. "others 49-60" is 52.9-60.2 ms (n=4). "Same bounds before 4bc5ded" omits that the strip 70 ms bound is new. The other numbers hold (opentrace ltr 58, 56, 64, 68, 69 ms; page list 30-38 ms against 20; strip 232.5 ms; fsync in window 9.2 ms).
- **238 correct it.** Numbers hold (ab3: 56.24 and 56.42 ms; 0 and 5 of 20 over 60; strip 54.30 and 54.38 ms; the tree counts). Fix "6 trees" (5 named), "gate-off fails the 3 #433 jank keys as on 32c7d9f" (different rules, A4), and note the load figures were later dropped.
- **239 correct it.** It is already corrected by 240 and 242. The numbers hold; the verdict "slow mode is older than 1168dcd" was withdrawn in 240 for the right reason. The row stays as history.
- **240 correct it.** Every number holds (ab4 medians 56.20 and 56.27, 2 and 3 of 24, strip 54.40 and 54.74 ms, 0 of 54 against 3 of 49 over 150 ms, Fisher one-sided 0.104). The headline "no difference between the trees" is a statement about a run with low power, and the pooled count disagrees (A2).
- **241 correct it.** Numbers hold (ab5 n=40 each, 56.6 and 56.3 ms, 3 and 4 over 100; strip 55.7 ms, 239.2 and 65.1 ms max; scanned->shown 180-186 ms against a median 11.9 ms; 5 of 151, 7 of 85, 0 of 63, 0 of 53, 0 of 303). Fix "readerOpen 8-9" (8.1-10.0), "about 16%" (15.4%, range 7-32%), "both keys ... same rate" (A2), and the stage for strip (A3).
- **242 correct it, with one wrong number.** "strip-2000 1 of 30" is **1 of 25** (A1). The base-v2 "same stall" claim is not supported (A1). "Slow reps cluster on both trees" and "episodic, not tree-specific" need the A2 qualification. "0 of 25 cannot exclude 3-8%" should be "up to about 13%". The merge call is disclosed; its stated reason ("A/Bs show not caused") overstates what the A/Bs found.

No row is wrong in the sense of "the data say the opposite". The two claims that most need rewriting are (c) and the ltr half of (a).
