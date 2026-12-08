# Review pass 3: decision rows 237-242 and the report text that rests on them

Miharchy is a manga reader: a Kotlin "core" (HTTP, SQLite) and a Quickshell / Qt 6 window with a C++ native page
surface. A perf phase ended with a fresh gate on the final tip `1168dcd` that went red on 2 native keys, and three
interleaved A/Bs against `32c7d9f` (the tree the final table measured) to find out why. Your job: try to prove the
conclusions wrong. You review; you do not fix.

## Read
1. Decision rows 237-242 (the last 6 lines):
   /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/decisions.tsv (TSV: ts, phase, decision, why,
   evidence, result). Row 239 is corrected by 240 and 242; judge the trail as a whole and each row.
2. The report edits that rest on them: /tmp/claude-1000/s/796615035158/scratchpad/review4/report.diff (diff of
   report-v3/04-phase2.pre-fin3.md against report-v3/04-phase2.md). Read the full report around each hunk if needed.
   "{FIN3: suites ...}" markers are expected; the suites are still running.
3. Raw data, read-only: ~/.cache/miharchy-bench/results/<label>/<scenario>/<rep>.json (rep 0 is a warm-up; never
   count it) and ~/.cache/miharchy-bench/runs/<label>/<scenario>-<rep>/ (window.log, core/, rss.tsv, t0, t1).
   Labels: p2-fin3-gate-on, p2-fin3-gate-off, p2-ab3-{a,b}-r{1..4}, p2-ab4-{a,b}-r{1..8}, p2-ab5-{a,b}-r{1..8},
   p2-fin-f2-{base,e327,head,qml}, base-v2, trace-base. Arm a = 32c7d9f, arm b = 1168dcd. JSON keys: rev, coreRev,
   native, bench.opentrace.{readerOpen,pagesListed,scanned,shown}, bench.open.ms, fsync, load.
   Scripts used: /tmp/claude-1000/s/796615035158/scratchpad/ab3/pool.py, ab4/pool.py, ab5/ab.sh, ab3/ab.sh, ab4/ab.sh.
4. Code, read-only: /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2 (perf/p2-stack2). `git diff 32c7d9f 1168dcd`
   is the code under test. Gate rules: `git show <rev>:.claude/perf/gates.json`. Bench: .claude/skills/bench-miharchy/.

## Check
1. Every number in rows 237-242 and in the diff: recompute it from the raw JSON. Report each mismatch with the old
   value, your value and how you computed it.
2. The claims: (a) neither failed key is caused by 1168dcd's code; (b) the strip-2000 worst comes from a first-start
   webtoon stall of about 180 ms between "scanned" and "shown"; (c) base-v2 has the same stall; (d) the stall is
   first-start only; (e) the opentrace ltr slow reps are episodic on both trees; (f) "every other key 4bc5ded
   tightened or added holds" on p2-fin3-gate-on; (g) the 16% gate-flake estimate. For each: supported, not supported,
   or overstated, with evidence. Look for a confound the A/Bs did not control (order, shared worktree, the concurrent
   QML gate in p2-ab3, the native build, the per-label QML cache, fixture copies).
3. Labels in each claim: [M] measured, [I] inferred, [G] guess. Flag any [M] that no run measured.
4. Rules the report must keep: every number has a unit, n, median and range or worst, and a label; no long dash
   characters; no colon joining two clauses mid-sentence; they/them for people; "Keiyoushi extensions", never
   "Mihon extensions"; the owner's calls are presented, not decided.

## Rules for you
Read-only. Do not run bench.sh, gate.sh, gradle, npm, cmake or quickshell. Do not write anywhere except your output
file. You may run python3 and jq, prefixed with `nice -n 19`. Never open fixture databases; never ls inside
~/.cache/miharchy-bench/fixtures.

## Output
Write /tmp/claude-1000/s/796615035158/scratchpad/review4/<A or B>.md: findings ranked most severe first, each with
the claim, the evidence (file, label, numbers) and what the text should say instead. End with a one-line verdict per
row 237-242 (holds / correct it / wrong). Return a 10-line summary.
