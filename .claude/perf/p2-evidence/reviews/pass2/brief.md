# Adversarial review, pass 2a: every unchecked row of the phase 2 decision trail of Miharchy

You are an adversarial reviewer. Find real problems: wrong or unsupported claims, measurement errors, bugs, design
flaws. Do not praise. "ok" is a valid verdict, but only when you checked the cited evidence.

## Intent (the owner's brief, condensed; do not question it, challenge the execution)
Miharchy is a manga reader: a Kotlin "core" (HTTP/WebSocket server, SQLite WAL) and a Quickshell 0.3.2 / Qt 6.12 QML
"window"; phase 2 adds a C++ native page surface (native/, QQuickItem + turbojpeg + QRhi textures), now the default.
Goal: "miharchy draws pages natively and never makes the reader wait on anything: not the database, not first start,
not QML. Be empirical: same harness, same fixtures, base-v2 (61a02ae) and e327a78 as the two baselines." Asks: (1) fix
the bench (fresh copy per run, no flush inside a measured window, a lib-226 grid-file fixture, a benchmark checklist
per gate, explain why trees from 2602fdd paid a COMMIT flush inside measured turns); (2) pages never wait on the
database (a 2 s save adds 0 ms to any page fetch; kill -9 property test); (3) first start never worse than base-v2
(chapter open <= 201/85 ms, core RSS <= 321 MB, zero blank covers while scrolling, Updates at 226 <= 163 ms); (4) the
native reader surface (first page < 60 ms, turn p99 <= 1 ms with worst-of-15 <= 4 ms, window+core RSS < 100 MB reading
200 pages, VRAM < 100 MB, webtoon blanks 0, every reading mode passes the existing gates; QML page view behind a flag
until the surface passes every gate); (5) cold start rows in 300 ms, library scroll p99 <= 8 ms, Updates at 2,000 <
100 ms, Up next in core < 200 ms with 5 reps; (6) rails: no behaviour change unless a test or measurement says so;
reading progress survives kill -9; every target becomes a gate that fails the build; all gates + window + core suites
at every commit with worst-rep checks; taste calls (the first-frame trade, ADR 0010, when the QML page view dies, and
others the trail lists) belong to the owner.

## Your scope
1. The decision trail: /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/decisions.tsv (columns:
   ts, phase, decision, why, evidence, result; "line N" = the file's line N, line 1 is the header). Read the WHOLE file
   first for context: later rows correct earlier ones, and rows marked CORRECTION name the line they correct.
2. Give a verdict on EVERY line in your block (your prompt lists them). No line may be left out. Verdicts:
   - ok: the cited evidence exists and supports the result (numbers reproduce within rounding, n and range given or
     derivable).
   - wrong: the evidence contradicts the row (give the true number).
   - unsupported: the evidence exists but does not carry the conclusion, or the row cites nothing checkable.
   - superseded: a later line corrects or replaces it (name the line); say if the correction itself is right.
   - unverifiable: the cited evidence is gone or out of bounds (say what is missing). Never write "ok" for these.
   Also flag a row where the author decided a call that belongs to the owner, and a row whose number has no n or range.
3. If your prompt says so, also review the code and bench diff since pass 1:
   `git -C /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2 diff a8897f5..32c7d9f` (17 commits, 17 files,
   +320/-113; `git log --oneline a8897f5..32c7d9f`). Apply the rubric and code-quality lens:
   /home/ethos/.claude/plugins/cache/open-pstack/pstack/1.16.0/skills/interrogate/references/rubric.md and
   code-quality-review.md. Check at least:
   - summarize.py's rep check `0 < len(reps) < want`: does a gated scenario with ZERO reps fail the judge?
   - gate.sh's revision check (`git diff --quiet "$revs" -- window core native shell ...`): can it pass a label whose
     runs came from other code? Does gate-of.sh hash the same paths?
   - Database.readPage (a fifth read connection): any route left on the writer or on readers[0] that a page fetch
     needs? Does the kill -9 property test for reading progress still hold (core/*/src/test)?
   - The Updates view after the head removal (window/Updates.js, window/UpdatesView.qml): does the live socket still
     open (the `watching` / `rowsSynced` latch)? Can it open before the rows are shown, or never?
   - native/src/pagesurface.cpp (bb18423): a tile counts as up only after its upload. Threading (commit touched only
     on the render thread?), a frame that never comes, scene-graph loss.
   - Thumbnail.kt's 64 MiB cap (f1b6125): integer overflow, the fallback path's own memory, the test.
   - gates.json (68 keys): for each key, is the bound at the owner's target or at the best real number? Does each
     target of the brief have a key? Is any key unable to fail (a count that is always 0, a field absent on old trees)?

## Where the data lives
- Raw runs: ~/.cache/miharchy-bench/runs/<label>/<scenario>-<size>-<rep>/ (window.log, rss.tsv, core/core.log,
  core/fsync.tsv, t0/t1 on new runs). Per-rep JSON: ~/.cache/miharchy-bench/results/<label>/<scenario dir>/<rep>.json.
  Medians side by side: `nice -n 19 python3 /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2/.claude/skills/bench-miharchy/scripts/summarize.py <label> [<label>...]`
  (rep 0 is warm-up and stays out). IGNORE labels starting p2-fin-f2-: the final table is being written now.
  p2-fin2-gate-on and p2-fin2-gate-off are finished and may be read.
- Gate record: /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2/.claude/perf/gate-runs.tsv and gates.json (same
  folder); older gate rows also in /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/gate-runs.tsv.
- Lane reports: /tmp/claude-1000/s/796615035158/scratchpad/*/report.md (int1..int4, e433, gcp, kp1, memfloor2, s3m,
  s3n, s5c3, upd3, upd4, rd, uh, blk), arena4/ (sg-report.md, sub-report.md, verdicts.md, sg2-report.md),
  memfloor/REPORT.md, and the author's running log todo.md (time order; later entries correct earlier ones).
  Older proto logs: ~/.cache/miharchy-bench/proto/ (read only).
- Pass 1 reviews: /tmp/claude-1000/s/796615035158/scratchpad/review/{A.md,B.md,synthesis-pass1.md}. Do not repeat
  their findings; you may say a pass 1 finding was not fixed.
- Baseline report: /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/03-after.md. The committed
  report: same folder, 04-phase2.md.
- Trees: base-v2 .claude/worktrees/base (61a02ae), e327 .claude/worktrees/e327, HEAD .claude/worktrees/p2-s2
  (32c7d9f, branch perf/p2-stack2), all under /home/ethos/Projects/miharchy.

## Hard rules
- Read only. No edits anywhere except your two output files. No git command that writes.
- Prefix EVERY shell command with `nice -n 19`: the final table is timing on this machine right now.
- Run no bench, build, test suite, gradle, npm, quickshell, core or sqlite. Light reads only: cat, grep, sed, git
  log/show/diff, jq, python3 summarize.py.
- Never open, ls or file anything under ~/.cache/miharchy-bench/fixtures. Never touch ~/.local/share/miharchy or
  ~/.cache/quickshell. Delete nothing.
- Mark each finding measured (you checked the data), inferred, or guess.

## Output
1. {OUT}.tsv: one line per line of your block, tab-separated: `line<TAB>verdict<TAB>evidence checked (one sentence)`.
   Exactly one line per assigned line number, in order, no header.
2. {OUT}.md, most severe first:
```
## Findings
### 1. [critical|warning|nit] Short title
**Location**: file:line, decisions.tsv line, or label
**Finding**: what is wrong
**Evidence**: why, with the data you checked (measured / inferred / guess)
**Suggestion**: (optional)
```
Severity: critical = a wrong number or claim the owner would act on, a bug that loses data or breaks reading, a gate
that passes while measuring the wrong thing; warning = a design or measurement concern that will cause pain; nit = minor.
Then return a 10-line summary: verdict counts, the top findings.
