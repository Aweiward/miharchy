# Adversarial review, pass 1: the phase 2 performance trail of Miharchy

You are an adversarial reviewer. Find real problems: wrong or unsupported claims, bugs, measurement errors, design
flaws, security issues, maintainability concerns. You are not here to be helpful or encouraging. Do not praise.
An empty review is a valid outcome.

## Intent (the owner's brief, condensed; do not question it, challenge the execution)
Miharchy is a manga reader: a Kotlin "core" (HTTP/WebSocket server, SQLite WAL) and a Quickshell 0.3.2 / Qt 6.12 QML
"window"; phase 2 adds a C++ native page surface (native/, QQuickItem + turbojpeg + QRhi textures). Goal: "miharchy draws
pages natively and never makes the reader wait on anything: not the database, not first start, not QML. Be empirical:
same harness, same fixtures, base-v2 (61a02ae) and e327a78 as the two baselines." Asks, in order: (1) fix the bench
(fresh copy per run, no flush inside a measured window, a lib-226 grid-file fixture, a benchmark checklist per gate,
explain why trees from 2602fdd paid a COMMIT flush inside measured turns); (2) pages never wait on the database (arena:
page serving off core's db thread vs synchronous=NORMAL; a 2 s save adds 0 ms to any page fetch; kill -9 property test);
(3) first start never worse than base-v2 (chapter open <= 201/85 ms, core RSS <= 321 MB, zero blank covers while
scrolling, Updates at 226 <= 163 ms; the first-frame trade is the owner's call); (4) the native reader surface (arena;
first page < 60 ms, turn p99 <= 1 ms with worst-of-15 <= 4 ms, window+core RSS < 100 MB reading 200 pages, VRAM < 100 MB,
webtoon blanks 0, every reading mode passes the existing gates; keep the QML page view behind a flag until the surface
passes every gate; prove the memory floor if 100 MB is out of reach); (5) cold start rows in 300 ms, library scroll p99
<= 8 ms (covers-by-path rebase; ADR 0010 is the owner's call), Updates at 2,000 < 100 ms, Up next in core < 200 ms;
(6) rails: no behaviour change unless a test or measurement says so; reading progress survives kill -9; every target
becomes a gate that fails the build; all gates + window + core suites at every commit with worst-rep checks; taste calls
(first-frame trade, ADR 0010, when the QML page view dies) belong to the owner.

## What to review (all read-only)
1. The decision trail, EVERY row: /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/decisions.tsv
   (columns: ts, phase, decision, why, evidence, result; 193 rows). For each row ask: does the cited evidence exist and
   support the result? Is a number's n, range and limiter given? Does a later row contradict or silently supersede it?
   Was a taste call (owner's) decided by the author? Spot-check evidence in the raw data (below), at least 25 rows spread
   over the whole file, not just the first ones; say which rows you checked.
2. The gate record: /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2/.claude/perf/gate-runs.tsv and gates.json in
   the same folder. Is every commit merged into the stack covered by a passing row (gate-of.sh matches rows by code and
   bench hashes)? Do the keys gate the stated targets, at honest bounds?
3. The bench: /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2/.claude/skills/bench-miharchy/ (SKILL.md,
   scripts/bench.sh, collect.py, summarize.py, gate.sh, gate-of.sh, fsyncshim.c, steps/*.js). In particular the newest
   changes: `git -C <p2-s2> show 4f164f5 0ef20da 8584ed8` (fsync guard scoped to the window's life; native-only gate
   rules; BENCH_NATIVE via window/native.sh). Does each measure what it claims? Can a run pass a gate while measuring
   the wrong thing?
4. The code: `git -C /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2 diff e327a78..HEAD -- window core native`
   (82 files, ~4,500 lines; 84 commits, `git log --oneline e327a78..HEAD`). Apply the rubric and code-quality lens:
   /home/ethos/.claude/plugins/cache/open-pstack/pstack/1.16.0/skills/interrogate/references/rubric.md and
   code-quality-review.md. Focus on correctness of progress saving (kill -9 safety, the read connection), the native
   surface (native/src/pagesurface.{h,cpp}: lifetime, threading, scene-graph loss, budget), window/ReaderView.qml and
   Reader.js integration, Setup.js's native build step and window/native.sh / window/miharchy (launcher env).
5. The report: /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/04-phase2.md (sections 1, 2, 5-Up
   next, committed) and the draft /tmp/claude-1000/s/796615035158/scratchpad/report-draft/sections.md (sections 3, 4,
   5-rest, "Your calls"; {FINAL: ...} cells are pending on purpose). Check numbers against sources.

## Where the data lives
- Raw runs: ~/.cache/miharchy-bench/runs/<label>/<scenario>-<size>-<rep>/ (window.log, rss.tsv, core/core.log,
  core/fsync.tsv, t0/t1 on new runs). Per-rep JSON: ~/.cache/miharchy-bench/results/<label>/<scenario dir>/<rep>.json.
  Medians side by side: `python3 <p2-s2>/.claude/skills/bench-miharchy/scripts/summarize.py <label> [<label>...]`
  (rep 0 is warm-up and stays out). Labels named in the trail (p2-*). IGNORE labels starting p2-fin-: the final table is
  running now and those files are being written.
- Lane reports: /tmp/claude-1000/s/796615035158/scratchpad/*/report.md (int1..int4, e433, gcp, kp1, memfloor2, s3m,
  s3n, s5c3, upd3, upd4), arena4/ (sg-report.md, sub-report.md, verdicts.md, sg2-report.md), memfloor/REPORT.md, and the
  author's running log todo.md (time order; later entries correct earlier ones).
- Baseline: /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/03-after.md.
- Trees: base-v2 .claude/worktrees/base (61a02ae), e327 .claude/worktrees/e327, HEAD .claude/worktrees/p2-s2 (a8897f5,
  branch perf/p2-stack2), all under /home/ethos/Projects/miharchy.

## Hard rules
- Read only. No edits anywhere except your output file. No git command that writes (no checkout, commit, stash, reset).
- Run no bench, build, test suite, quickshell, core or sqlite; another job holds the machine for timing. Light reads
  only: cat, grep, git log/show/diff, jq, python3 summarize.py.
- Never open, ls or file anything under ~/.cache/miharchy-bench/fixtures. Never touch ~/.local/share/miharchy or
  ~/.cache/quickshell. Delete nothing.
- Mark each finding measured (you checked the data), inferred, or guess.

## Output
Write your findings to {OUT} in this form, most severe first, then return a 10-line summary:

```
## Findings
### 1. [critical|warning|nit] Short title
**Location**: file:line, function, decisions.tsv row (line number), or label
**Finding**: what is wrong
**Evidence**: why, with the data you checked
**Suggestion**: (optional)
## Rows checked
(list of decisions.tsv line numbers you verified against raw data, with one word each: ok / wrong / unsupported)
```
Severity: critical = a wrong number or claim the owner would act on, a bug that loses data or breaks reading, a gate that
passes while measuring the wrong thing; warning = a design or measurement concern that will cause pain; nit = minor.
