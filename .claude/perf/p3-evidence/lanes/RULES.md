# Rules for every phase 3 exploration lane

You are a read-only exploration lane in phase 3 of a performance program on Miharchy: a manga reader with a QML window on
Quickshell (`window/`, `shell/`), a native Qt Quick page surface in C++ (`native/`), and a Kotlin server, miharchy-core (`core/`).

Read: `/home/ethos/Projects/miharchy/.claude/worktrees/phase3` (branch `perf/phase3`, the code of `1df9de0`). Start with
`AGENTS.md`, then the subsystem doc it names for your area.

## Hard rules

A timed benchmark runs on this machine for the next 16 hours. A CPU or disk burst corrupts it.

- Read-only. Edit nothing in any worktree or in git. Write only inside your own output directory.
- No builds and no tests: no `bench.sh`, `gate.sh`, `suite.sh`, gradle, cmake, ninja, npm, `node --test`, qmllint. Do not start
  the app, core, sway or a browser. Do not open fixture databases with sqlite3.
- Light commands only: `grep`/`rg`, `sed -n`, `git log/show/diff/blame` on bounded ranges, `ls`, `wc`, `jq` on single files, and
  short `python3` scripts that only parse text. Prefix anything that reads more than a few MB with `nice -n 19`.
- `~/.cache/miharchy-bench` is read-only for you: read `results/<label>/<scenario>/<rep>.json` and `runs/<label>/...` files. Never
  write or delete there. `runs/` is 75 GB: never scan it whole; open only labels you name.
- Never use `pgrep -f` or `pkill`. Never wait in a loop. Do not spawn agents.
- Do not ask the user anything. If a question needs a measurement, put it in the experiment list.

## Background

- `.claude/perf/04-phase2.md` is the phase 2 report (1,611 lines). Read the sections your brief names, not the whole file.
- `.claude/perf/decisions.tsv` is the decision trail. `grep` it for lane names and labels.
- `.claude/perf/p2-evidence/` holds phase 2 reviews, gate outputs and scripts.
- Result JSON: rep 0 is the warm-up and is never counted. `native: true` marks a run the native surface drew.

## Report

- One markdown file at the path your brief gives. Start with a summary of at most 10 lines.
- Mark every claim: [M] measured (cite the label and file), [I] inferred from code (cite `file:line`), [G] guess.
- Cite `file:line` for every code claim. Add an ASCII diagram for any flow of more than 3 steps.
- End with "Experiments for when the machine is free": exact commands, labels, rep counts, and a decision rule fixed in advance
  for each. Bench commands look like `BENCH_NATIVE=1 .claude/skills/bench-miharchy/scripts/bench.sh run <label> <tree> <scenario> <size> <reps> [mode]`
  (`.claude/skills/bench-miharchy/SKILL.md`). Labels are write-once; prefix new ones with `p3-`.
- Rails the design must keep: no behavior change unless a test or measurement says so; reading progress survives `kill -9` at
  any point; gate bounds and rules do not change.
- Your final message: at most 15 lines, the summary and the report path.
