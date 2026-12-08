# Pass 2b, block B: report lines 11-40 and 823-1539, decision rows 215-236

Scope: report-v3/04-phase2.md lines 11-40 and 823 to the end. Decision rows 215 to the end (236) of phase2 decisions.tsv. FIN3 text was skipped.
Version: I reviewed the report as it stood before 02:18:20. That text is saved as `report-v3/04-phase2.pre-A.md`. At 02:18:20 the reviewer A fixes changed lines 21, 29, 31 and 1209 of my block, and lines outside it. The line count is still 1,539, so the line numbers hold. Each finding says whether the current file still has it.
Method: I re-ran summarize.py on the 9 `p2-fin-f2-*` labels, and its output equals f2-table.md byte for byte. I recomputed the verdict-table cells and the #433 counts from the raw JSON. I wrote my own per-sample window+core sum from `rss.tsv`. I re-judged the final labels against gates.json at `1168dcd`. I recomputed the older labels and diffed the gates at `4bc5ded`. No file was written except B.tsv and B.md.
Counts (B.tsv, 350 lines). Report: 279 ok, 27 wrong, 14 unit, 5 stale, 3 no source. Of the 27 wrong, 18 are number or verdict errors. The other 9 are flags: 5 in section 7 (lines 1076, 1094, 1165, 1169, 1180) and 4 missing or wrong marks (lines 29, 1059, 1167, 1209). The reviewed text had 1 critical (line 31). The current file fixes it, and it fixes the units on lines 21, 29 and 1209. No critical is open in the current file. Decision rows: 15 ok, 5 superseded (by row 236), 2 wrong (rows 228 and 236).
In section 9, one B.tsv line covers one table row. Every cell in that row was compared.
Rule slips: three bare `ls` calls, one bare `date` call and some pipe stages (`tr`, `cut`, `sort`, `wc`, `head`) ran without `nice -n 19`.

## Findings

### 1. [warning] The 15-rep native gate failures are fixed on line 31 but still missing from line 36 and call 3
**Location**: line 31 (fixed in the current file), line 36, and line 1116 (call 3, "gate at HEAD" row).
**Finding**: In the version I reviewed, line 31 read "Every reader mode draws natively | Met for the gated modes". That was critical, because the owner's target is "every reading mode passes the gates". The current file now reads "Met on the 5-rep gate. Not met at 15 reps for rtl and vertical". Two places are still open:
1. Line 36 (Delete the QML page view) gives "On `32c7d9f` the native gate passes" and nothing about the 15 reps.
2. Call 3 (line 1116) gives the `f2-qml` failures. On the native side it gives only the 5-rep `p2-fin2-gate-on` pass.

The owner decides when the QML page view dies from these two places. The 5-rep statement is true, but both places omit the 15-rep failures.
**Evidence**: measured. `summarize.py p2-fin-f2-head --gate gates.json` at `1168dcd` gives: `paged-rtl-2000w.turns.paced.p99: worst 4.3247 > 4`, `paged-vertical-2000w.turns.paced.p99: worst 4.1806 > 4`, `paged-vertical-2000w.open.ms: worst 61.485 > 60` (exit 1). `p2-fin2-gate-on` exits 0. The `4bc5ded` diff shows that these 3 bounds did not change.
**Suggestion**: On line 36 and in the call 3 table, add "`f2-head` (n=15) fails 3 native keys: rtl and vertical worst paced p99, vertical worst open".

### 2. [warning] Lines 1058 to 1208 still print MiB as MB, and line 1128 now contradicts line 7
**Location**: lines 1058, 1065, 1124, 1128 ("MB = KB / 1,000"), 1130, 1156-1157, 1164, 1167, 1208. Fixed in the current file: lines 7, 21, 29, 1209.
**Finding**: Line 7 now says that lanes `s3m`, `s3n`, `int1`, `memfloor` and `memfloor2` print MiB "and their cells here say MiB". In sections 6 to 8 these cells still say MB. Line 1128 still says "MB = KB / 1,000" for `s3n` numbers. Row 236 says these cells are fixed. The labels' JSON reproduces the numbers only with KB / 1,024. `memfloor/REPORT.md:3` states "MB = 1024 kB". The memfloor2 tools divide by 1024 (`coresum.py:11`, `mem.py:20`). In the reviewed version, line 21 also compared a whole-run metric with the sweep-max target. The `f128` sweep max is 278.7 MiB (worst 285.1). The verdict holds either way.
**Evidence**: measured. `p2-s3n-l1` paged-ltr-2000 `rss.all.core.max` is 495,170 (501,380) KB = 484 (490) MiB. `p2-s3n-f128` gives 296,460 (302,270) KB = 289.5 (295.2) MiB. `p2-trim-s2` gives 223,276 KB = 218.0 MiB. `p2-mf2-ct1` and `cbase` give 170.6 and 218.1 MiB. `p2-s3m-ctl` scroll gives 780,176 KB = 762 MiB. Base-v2 "327 / 426 / 317" is 327.4 / 425.8 / 316.9 MiB. The unit on line 1124 (713-971) is inferred, because the harness's divisor was not found.
**Suggestion**: Change MB to MiB on the listed lines, and delete "MB = KB / 1,000" on line 1128.

### 3. [warning] Line 1223: "All 555 counted runs ended without an error [M]" is false for 15 base-v2 runs
**Location**: line 1223 (section 9). The current file still has it.
**Finding**: Exactly 15 counted runs end in an app error. They are every counted base-v2 run of `updates-2000w`, `upnext-2000w` and `updates-2000`. No other arm has one. The report's own Updates and Up next tables mark these cells "error". Only the summarize.py errors column reads 0. Row 236 reports the errors, but the line was not changed.
**Evidence**: measured. A grep of every `runs/p2-fin-f2-*/*/core/core.log` (rep 0 excluded) finds errors in these 15 runs only. `runs/p2-fin-f2-base/*/core/core.log` has `OutOfMemoryError` in updates-2000w reps 1-5, upnext-2000w reps 1-5 and updates-2000 reps 2-5. It has `SQLException` in updates-2000 rep 1. The window logs HTTP 500 or "SQLException: null" in every updates run. f2-extra.md lines 43, 62 and 67 show "error".
**Suggestion**: Write "540 of 555 counted runs ended without an error. The 15 base-v2 Updates and Up next runs end in an OutOfMemoryError or SQLException in core".

### 4. [warning] Window+core floors and gaps are sums of separate runs with no [I]
**Location**: line 29 ("about 300 MiB (122.2 + 178.2 MiB)", "260 MiB needs the C1 core") and line 1209 ("about 300 MiB (260 MiB with the C1 core)", "gap of about 277 MiB"). The current file fixed the units and the gap value, but not the marks.
**Finding**: Only 591,276 KB is a per-sample sum. The floor adds an empty-window run to an idle-core run. The 260 MiB figure adds the C1 idle core. The gap subtracts the floor from the per-sample sum. None of these carries [I] on lines 29 and 1209. The floor table on line 771 does mark it [I].
**Evidence**: memfloor2/report.md lines 10 and 42 (two separate snapshots).
**Suggestion**: Mark the floor, the 260 MiB figure and the gap [I] on lines 29 and 1209.

### 5. [warning] Three lines in sections 6 and 7 repeat figures that the 02:18 fix re-marked elsewhere
**Location**: lines 1059, 1156 and 1167. The current file still has all three.
**Finding**:
1. Line 1059 marks the 24 covers/s shrink rate [M]. Corrected line 453 now marks 24/s [I], because the 200-cover means were not saved.
2. Line 1156 gives "155.6 against 212.3 MB (-57, `mf2`, n=5)". Corrected line 780 says 155.6 MB comes from 2 reps of `p2-mf2-onprof` in the product. It says 212.3 MB is core alone (n=5), and the -57 MB is [I].
3. Line 1167 gives "ImageIO takes 94 ms per JPEG and turbojpeg 17 ms" with no mark. Corrected lines 422 and 453 mark these figures [I]. They give the saved 40-image sample: 85.5 and 16.2 ms [M].
**Evidence**: measured. The current report text and the `04-phase2.pre-A.md` diff.
**Suggestion**: Copy the corrected marks and sources from lines 422, 453 and 780 to lines 1059, 1156 and 1167.

### 6. [warning] Section 7 advises one owner call and reports two others as already decided
**Location**: lines 1076, 1169, 1165, 1180, 1094. Note: line 1139.
**Finding**:
1. Line 1076 says "The sources give no recommendation, so this section gives none". Line 1169 then gives Review B's recommendation: raise the floor to 22, or test once on JDK 21.
2. Line 1165, "was judged not worth 17 MB. Not landed": the lane decided the JDK-floor trade without the owner.
3. Line 1180, "The change was made inside the lane": the new tie order ships already (row 92, "accept core's order"). Section 7 lists the call after the decision.
4. Line 1094, "so the secret still guards the files": a by-path load skips the secret. Line 930-931 says that the folder's mode 700 is the guard. The sentence is wrong, and it argues for one side.
5. Note on line 1139: "Both heads are off the stack now" describes where the work sits. The removal answered pass 1 (line 1004). It still sets the default before the owner's call. Lines 1103 and 1173 (the native default and the Setup offer) have the same property. Call 13 discloses the default flip.
**Evidence**: the report text. Decisions row 92.
**Suggestion**: Move the Review B suggestion out of section 7, or delete line 1076's claim. For items 2 and 3, write "decided in the lane; the stack ships X; reversing it means Y". Replace the line 1094 sentence with the file-mode fact.

### 7. [warning] The native first-page verdict leaves out an ltr worst rep over 60 ms
**Location**: line 24 and line 1398 (9.5).
**Finding**: Line 25 judges the webtoon first page by the opentrace "page shown" metric. Line 24 judges ltr by `open.ms`. On the same opentrace metric, ltr reads 56 (56-62) ms, and its worst rep is over 60 ms. The 9.5 row marks it "within gate" and gives no target mark. The webtoon row in the same table has the target mark.
**Evidence**: measured. `opentrace-ltr-2000w` `opentrace.shown` for `f2-head` is 56 (56-62), n=5.
**Suggestion**: On line 24, say "worst rep over 60 ms on vertical (`open.ms`) and ltr (opentrace shown, 62 ms)". In 9.5, add the target mark.

### 8. [warning] Line 27: "they passed" is true for one key only
**Location**: line 27.
**Finding**: Three of the four 5-rep labels failed their gate. Each failed exactly one key. Their worst paced p99 is under 4 ms, so the failing key was another one [inferred]. The 3.96 ms itself is right.
**Evidence**: measured. In gate-runs.tsv, rows 14, 16 and 17 (`p2-int4-gate-on`, `-on2`, `-on3`) read "fail, 1 failed". Row 18 (`p2-s2fx-gate-on`) passes. The worst paced p99 per label recomputes to 2.41, 3.63, 3.96 and 2.48 ms.
**Suggestion**: Write "they passed the 4 ms key (three of the labels failed another key)".

### 9. [warning] Line 1116: `f2-qml` does not fail "the same keys"
**Location**: line 1116.
**Finding**: `p2-fin2-gate-off` fails the ltr, rtl and vertical jank medians. `f2-qml` fails the ltr median, the ltr worst and the vertical median. It passes rtl, which reads 13 (13-18) against 16 / 19.
**Evidence**: measured. I re-judged both labels with gates.json at `1168dcd`.
**Suggestion**: Write "`f2-qml` fails 3 #433 keys: the ltr median and worst, and the vertical median".

### 10. [warning] Section 6 explains core RSS with a stale gap and the wrong unit
**Location**: line 1058.
**Finding**: The "last run" cell is the final table: 403 MiB, against 331 MiB for base-v2. The limiter text explains "140 to 160 MB of the 184 MB gap to base-v2" from the s3m attribution. s3m used older trees and MiB. In the last run, the sweep gap is 74,092 KB (72.4 MiB). Line 1058 also gives "484 (490) MB", which is MiB (finding 2). The current file still has both.
**Evidence**: measured. `f2-head` sweep 412,604 KB against `f2-base` 338,512 KB. s3m/report.md:22.
**Suggestion**: Mark the attribution "older tree (s3m)" and give the final-table gap.

### 11. [warning] Decision rows 228 and 236 misstate their sources; row 234 is now corrected
**Location**: decisions rows 228, 234 and 236.
**Finding**:
1. Row 228 gives "about 786 MB of heap (R4, inferred)". R4.md:39 gives about 590 MB (3000 × 65,500 × 3 bytes). Neither R4.md nor R3.md contains 786. That number is the ×4 estimate in `f3df309`'s test comment. Row 236 fixes only the finding number.
2. Row 236 says "report lines fixed: s3m/s3n/int1/memfloor/memfloor2 cells are MiB". Lines 1058, 1065, 1128, 1130, 1156, 1157, 1167 and 1208 still print MB for those lanes (finding 2). Line 1128 still says "MB = KB / 1,000", so line 7's "their cells here say MiB" is now false. Lines 1124 and 1164 are separate: their lane divisor is inferred.
3. Row 234 said 72 commits were untested. Row 236 corrects this to 53 of 107. Row 234 also says "every number in the report must come from the tip", but the table measured `32c7d9f`. Row 236 leaves that part open.
**Evidence**: measured. A grep of R3 and R4, `git show f3df309`, `git rev-list` against suites.tsv, and the current report text.
**Suggestion**: Add a correction row. Attribute 786 MB to `f3df309` (4 B/px) and 590 MB to R4 (3 B/px). Limit row 236's unit claim to the lines it changed.

### 12. [nit] Line 1479: base-v2 strip open is marked "median MET" at 85.37 ms against an 85 ms target
**Location**: line 1479 (9.9).
**Finding**: All five reps (85.23 to 87.12 ms) are over 85 ms. The mark rounds the median first. Line 20 prints the true median, 85.4.
**Evidence**: measured. `f2-base` `strip-2000` `open.ms` is 85.375 (85.229-87.122).
**Suggestion**: Mark it NOT MET.

### 13. [nit] Lines 953 and 1435: "7.4 to 11.9 s"
**Location**: lines 953 and 1435.
**Finding**: The base-v2 Updates reps fail after 7,537 to 11,893 ms, which is 7.5 to 11.9 s. 7,399 ms is the Up next rep.
**Evidence**: measured. Raw `updates-2000w` 8,971 (7,537-10,133) and `updates-2000` 8,592 (8,208-11,893).
**Suggestion**: Write 7.5 to 11.9 s.

### 14. [nit] Line 1311: "about 234 frames" and "329 to 430 ms" do not match the table above it
**Location**: line 1311.
**Finding**: Table 9.2 gives 241 frames (2000w) and 268 frames (5000w). 234 is the first-start row. The range 329-430 ms is for 2000w only. 5000w reads 304-420 ms.
**Suggestion**: Write "241 and 268 frames; p99 329 to 430 and 304 to 420 ms".

### 15. [nit] Line 1037: the heldAtKey clause says the opposite of its conclusion
**Location**: line 1037, copied from uh/report.md:64.
**Finding**: "false in 0 of 5 reps" means true in 5 of 5. The conclusion is "no key saw `held` still true". The intended statement is "true in 0 of 5".
**Suggestion**: Write "`heldAtKey` is true in 0 of 5 reps".

### 16. [nit] Small number slips in sections 5, 6 and 7
**Location**: lines 860, 895, 852, 1062, 1111, 1135, 1147, 1174.
**Finding**:
1. Line 860: `p2-csfix` has 2 counted reps. The tick reads 744-749 ms and the frame 638-641 ms.
2. Line 895: the stack tip (`csb`) reads 523 to 524 ms, not 524 to 526. The cited medians (539 and 529 against 528 and 522) give per-round gains of 10.9 and 6.2 ms, not 5 to 8 ms.
3. Line 852: 151.8 ms is the upnext scenario. The ranking beside the fetches takes about 140 ms p50 (rd/report.md:65).
4. Line 1062: int1/report.md:10 gives the surface about 0.27 ms. No source for 0.15 ms was found.
5. Line 1111: the QML VRAM range starts at 200,532 KB (vertical median), not 200,536.
6. Line 1135: the prefetch cover times come from `coldstart-2000w`. The report itself (lines 23 and 35) calls the w scenarios "steady", not "first start".
7. Line 1147: `p2-s2fx-gate-on` is `0ef20da`, not HEAD.
8. Line 1174: 114 ms is `e327a78`'s old window, not the QML view on this tree.

**Evidence**: measured from the labels named.

### 17. [nit] Gaps in context and sources in section 9 and the verdict table
**Location**: lines 29, 38, 1221, 1226, 1232, 1364, 902.
**Finding**:
1. Line 29: the first-start window+core sum is missing. It is 763,016 KB (worst 784,652), n=15 (measured, per-sample).
2. Line 38: decisions.tsv now has 236 lines.
3. Line 1221: 01:32:45 has no source. The log and the last JSON stop at 01:32:41.
4. Line 1226: "about 0.4 GB" has no source.
5. Line 1232: "within gate" is not independent evidence. `4bc5ded` fitted many bounds from `f2-head` itself (row 233). The paged ltr window RSS bound 402,000 / 416,000 equals `f2-head` × 1.07.
6. Line 1364: the gate column leaves out `strip-2000w.stripScroll.interval.p99` 8 / 8.
7. Line 902: the bound 320 / 350 is from before `4bc5ded`. Line 904 gives the current 310 / 330.

## Decision rows 215-236
15 ok, 5 superseded, 2 wrong.
1. Wrong: rows 228 and 236 (finding 11).
2. Superseded by row 236: row 220 (row 160 is not a gate-rail relaxation), row 227 (R4 finding 1, not 2), row 229 (`p2-s3m-gbx` rep 4 reads 97), row 231 (the base-v2 errors), and row 234 (53 untested commits, not 72).
3. Row 217: the 105.6 MiB value is (M) in memfloor/REPORT.md:6. The (I) on line 9 covers only its cause.
4. Row 219: the parts are MiB, and the sum is an inferred sum of two runs.
5. Row 235: 592,840 KB is the sum of two medians, not of "two maxima".

## Not covered (not checked; no claim about the source)
1. Line 842 (130 ms warm, 316,000 rows, 250-400 ms) and line 844 (94 golden entries): the s5u lane has no report.
2. Line 849: core 135 to 150 tests and window 810 to 799.
3. Lines 881-886: the s5c3 table. Lines 883-884 match s5c3/report.md:26-27 (240 (244) / 379 (385) / 718 (730) and 237 (244) / 376 (386) / 723 (853)). The lane names commits `2f42ef3` and `3d9c694`, and the report names `83d8b4c` and `ed95009` (perhaps rebased [guess]). The other rows were not checked.
4. Line 896: n=25. Line 925: the section 1 cells. Lines 932-933: the old-harness numbers. Line 945: suites 172 / 801.
5. Line 969: SQL 41 to 28-30 ms and 113.6 to 127.9 MB. Rows 113 and 119 hold the 300 ms, 12.6% and proof claims, which I did not recompute. Line 985: 6,422 chapters.
6. Lines 1022-1045: the lane uh numbers outside its table, except lines 1037, 1043 and 1044.
7. Line 1063: turn 0 pays 0.6 to 0.9 ms. Line 1088: 785 against 476 ms. Line 1157: "184" (the notrade sweep reads 182.9 MiB; the phase used is unknown). Line 1220: exit 126.
8. The text of the FIN3 markers on lines 39, 849 and 1185 was skipped.
