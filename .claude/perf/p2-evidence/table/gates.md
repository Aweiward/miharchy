# Gates for the final report

## 1. Fresh gate on 32c7d9f (the tree the final table measured), old bounds
- p2-fin2-gate-on (BENCH_NATIVE=1, native page view): pass, 0 failed. gate-runs.tsv row 2026-12-08T00:44:43Z.
- p2-fin2-gate-off (BENCH_NATIVE=0, QML page view): fail, 3 failed. Row 2026-12-08T01:35:59Z. The 3 keys:
  paged-ltr-2000w.turns.jank.paced.p99 median 17.53 > 16; paged-rtl-2000w 17.43 > 16; paged-vertical-2000w 17.51 > 16.
  Cause: #433, one jank frame at paced index 9 (17-18 ms), QML page view only (f2-extra.md section 1).
- Full judged output of both: .claude/perf/p2-evidence/gates/fin2-gates.log.

## 2. The new bounds (commit 4bc5ded, merged at 1168dcd)
25 bounds on 15 keys tightened and 6 native bounds added on 3 keys. Rule: the best real number of p2-fin2-gate-on,
p2-fin2-gate-off, p2-fin-f2-head and p2-fin-f2-qml plus 7% where the target is unmet; the target where it is met
(first page 60 ms; the worst one frame, 16.7 ms, past it where the number lands on a frame). No bound loosened.
Bounds proposed by .claude/perf/p2-evidence/gates/bounds.py.
Re-judged with the new bounds (summarize.py --gate):
- p2-fin2-gate-on: pass (exit 0).
- p2-fin2-gate-off: the same 3 #433 keys fail (exit 1).
- p2-fin-f2-head (15 reps per paged row): 3 native keys fail AT THE TARGET:
  paged-rtl-2000w.turns.paced.p99 worst 4.32 > 4; paged-vertical-2000w.turns.paced.p99 worst 4.18 > 4;
  paged-vertical-2000w.open.ms worst 61.5 > 60. These keys sat at the same bounds before 4bc5ded: the final table
  with 15 reps fails them; the 5-rep gate passed them. 2 of 45 native 2000w reps have paced p99 over 4 ms.
- p2-fin-f2-qml: #433 keys fail (ltr median 17.68 > 16 and worst 18.30 > 18; vertical median 17.70 > 16).

## 3. Fresh gate on the final tip 1168dcd, new bounds
- p2-fin3-gate-on (BENCH_NATIVE=1): fail, 3 failed. gate-runs.tsv row 2026-12-08T07:25:30Z. The 3 keys:
  opentrace-ltr-2000w.opentrace.shown median 63.84 > 60 (reps 58, 56, 64, 68, 69 ms; each slow rep spends 26-38 ms to
  the page list against 20); strip-2000.open.ms worst 232.52 > 126 and > 70 (one rep; the other 4 at 49-60 ms).
  Both keys sat at the same bounds before 4bc5ded: the new bounds did not cause this fail.
- p2-fin3-gate-off (BENCH_NATIVE=0): fail, 3 failed. Row 2026-12-08T08:39:23Z. The 3 #433 keys:
  paged-ltr-2000w.turns.jank.paced.p99 median 18.12 > 16 and worst 18.95 > 18; paged-rtl-2000w median 17.67 > 16.
  The same cause as on 32c7d9f (#433, QML page view only).
- Full judged output of both: .claude/perf/p2-evidence/gates/fin3-run.log lines 110-374 (gate-on) and 483-746 (gate-off).
- A/B on the two failed native keys: see decisions.tsv rows 238-240 and section 4.
