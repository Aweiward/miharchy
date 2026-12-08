# Adversarial review, pass 2b: the final phase 2 report of Miharchy, every number, and the new decision rows

You are an adversarial reviewer. Find real problems: a number the data does not give, a wrong unit, a claim with no
source, a target called met that is not, a call made for the owner. Do not praise. "ok" only after you checked.

## Intent (the owner's brief, condensed; do not question it, challenge the execution)
Miharchy is a manga reader: a Kotlin "core" (HTTP server, SQLite WAL) and a Quickshell / Qt 6 QML "window"; phase 2
adds a C++ native page surface (native/), the default. Goal: "draws pages natively and never makes the reader wait on
anything: not the database, not first start, not QML. Be empirical: same harness, same fixtures, base-v2 (61a02ae) and
e327a78 as the two baselines." Targets: a 2 s save adds 0 ms to any page fetch; first start never worse than base-v2
(chapter open <= 201/85 ms, core RSS <= 321 MB, zero blank covers while scrolling, Updates at 226 <= 163 ms); native
surface (first page < 60 ms, turn p99 <= 1 ms with worst-of-15 <= 4 ms, window+core RSS < 100 MB reading 200 pages,
VRAM < 100 MB, webtoon blanks 0, every reading mode passes the gates); cold start rows in 300 ms; library scroll p99
<= 8 ms; Updates at 2,000 < 100 ms; Up next in core < 200 ms with 5 reps. Taste calls belong to the owner: the
first-frame trade, ADR 0010, when the QML page view dies, and the others the report's "Your calls" lists.

## Your scope
1. The report: /tmp/claude-1000/s/796615035158/scratchpad/report-v3/04-phase2.md. Your prompt gives your line block.
   For EVERY number in your block: find its label and check it against the data. Verdicts per number:
   ok / wrong (give the true value and label) / no source / unit (KB vs MiB vs MB wrong or unsaid) / stale (an older
   label where the final table has the row).
   Also check each "met / not met" verdict against the target and the final table, worst reps included.
2. Decision rows 215 to the end of
   /home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/decisions.tsv (only if your prompt says so).
   Verdicts as in pass 2a: ok / wrong / unsupported / superseded / unverifiable.

## Where the data lives
- Final table: labels p2-fin-f2-<arm>; arms base (61a02ae), e327 (e327a78), head (32c7d9f, native), qml (HEAD,
  MIHARCHY_NATIVE_PAGES=0), nomod (HEAD, no native module), base-cold/e327-cold/head-cold (each rep a first launch),
  uhead (HEAD + Updates head of rows). Summaries: report-v3/f2-table.md; per rep: report-v3/f2-extra.md (its script
  report-v3/extra.py). Per-rep JSON: ~/.cache/miharchy-bench/results/<label>/<scenario dir>/<rep>.json. Rep 0 is a
  warm-up, never counted. Recompute any cell with
  `nice -n 19 python3 /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2/.claude/skills/bench-miharchy/scripts/summarize.py <label>...`
- Gates: report-v3/gates.md; gate-runs.tsv and gates.json in /home/ethos/Projects/miharchy/.claude/worktrees/p2-s2/.claude/perf/.
- Older labels cited by the report: same results folder. Lane reports: /tmp/claude-1000/s/796615035158/scratchpad/*/report.md.
- Pass 2a: /tmp/claude-1000/s/796615035158/scratchpad/review2/ (R1..R4, fixlist.md). Integration list:
  /tmp/claude-1000/s/796615035158/scratchpad/report-v2/integrate.md. Baseline: phase2 worktree .claude/perf/03-after.md
  (its MB are MiB: KB / 1024). Bench memory unit: KB (KiB).
- Suites: /tmp/claude-1000/s/796615035158/scratchpad/suites/suites.tsv.

## Hard rules
- Read only. No edits except your two output files. No git command that writes.
- Prefix every shell command with `nice -n 19`.
- Run no bench, build, test suite, gradle, npm, quickshell, core or sqlite. Light reads only.
- Never open, ls or file anything under ~/.cache/miharchy-bench/fixtures. Never touch ~/.local/share/miharchy or
  ~/.cache/quickshell. Delete nothing.
- Mark each finding measured, inferred, or guess.

## Output
1. {OUT}.tsv: one line per number or verdict checked: `report line<TAB>number as written<TAB>verdict<TAB>evidence`.
   For decision rows: `row N<TAB>-<TAB>verdict<TAB>evidence`.
2. {OUT}.md, most severe first, in the pass 2a format (### N. [critical|warning|nit] title; Location; Finding;
   Evidence; Suggestion). critical = a wrong number or verdict the owner would act on.
Then return a 10-line summary: counts per verdict, top findings, and the lines you could not cover.
