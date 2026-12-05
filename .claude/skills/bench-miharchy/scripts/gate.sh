#!/usr/bin/env bash
# The regression gate: gate.sh <label> <tree> [reps]. Runs each scenario that .claude/perf/gates.json names, then
# exits 1 when a result breaks a gate. A key's scenario dir reads <scenario>[-<mode>]-<size>.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); label=$1; tree=$2; reps=${3:-5}
gates=$(cd "$here/../../.." && pwd)/perf/gates.json
for dir in $(jq -r 'keys[] | split(".")[0]' "$gates" | sort -u); do
  size=${dir##*-}; rest=${dir%-*}
  case $rest in library-scroll) scen=$rest; mode= ;; *-*) scen=${rest%%-*}; mode=${rest#*-} ;; *) scen=$rest; mode= ;; esac
  "$here/bench.sh" run "$label" "$tree" "$scen" "$size" "$reps" $mode || echo "FAILED: $dir"
done
python3 "$here/summarize.py" "$label" --gate "$gates"
