#!/usr/bin/env bash
# Step 2's arena, measured: slowsave.py on each tree, one rep per tree per round, the trees alternating.
#   slowsave-arena.sh <rounds> <name>=<tree> ...
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); rounds=$1; shift
for t in "$@"; do (cd "${t#*=}/core" && flock ~/.cache/miharchy-bench/.lock ./gradlew --no-daemon -q --console=plain :server:installDist 2>&1 | grep -v '^Note' ); done
for r in $(seq "$rounds"); do
  for t in "$@"; do python3 "$here/slowsave.py" "${t#*=}" "p2-ss-${t%%=*}-r$r" 1 | jq -c '{label, idle: .idle.max, save: [.save.saveMs, .save.fetches.n, .save.fetches.max], checkpoint: [.checkpoint.saveMs, .checkpoint.fetches.n, .checkpoint.fetches.max], addedMs}'; done
done
