#!/usr/bin/env bash
# Step 2's arena, measured: the slow-save scenario on each tree, one rep per tree per round, the trees alternating.
# The table in 04-phase2.md section 2 came from slowsave.py as committed in 03de300 (.claude/perf/exp/slowsave.py),
# which took no warm-up rep; the bench's scenario now adds one.
#   slowsave-arena.sh <rounds> <name>=<tree> ...
set -uo pipefail
S=$(cd "$(dirname "$0")/../../skills/bench-miharchy/scripts" && pwd); rounds=$1; shift
for r in $(seq "$rounds"); do
  for t in "$@"; do "$S/bench.sh" run "p2-ss-${t%%=*}-r$r" "${t#*=}" slowsave 2000w 1 | tail -1 | cut -c1-300; done
done
