#!/usr/bin/env bash
# Several trees on the same scenarios, rotating the order per scenario so drift favours none.
#   arms.sh <label prefix> <reps> "<scenario> <size> [mode]" ... -- <name>=<tree> ...
# Labels are <prefix>-<name>.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); S=$here/../../skills/bench-miharchy/scripts
p=$1; reps=$2; shift 2
scen=(); while [ "$1" != -- ]; do scen+=("$1"); shift; done; shift; arms=("$@")
i=0
for s in "${scen[@]}"; do
  n=${#arms[@]}
  for j in $(seq 0 $((n - 1))); do
    a=${arms[$(( (i + j) % n ))]}
    set -- $s
    "$S/bench.sh" run "$p-${a%%=*}" "${a#*=}" "$1" "$2" "$reps" ${3:-} | tail -1 | cut -c1-140 || echo "FAILED: $a $s"
  done
  i=$((i + 1))
done
