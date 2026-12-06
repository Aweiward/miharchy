#!/usr/bin/env bash
# The two baselines on the fixed bench, scenario by scenario, the two trees alternating so drift favours neither:
# base-v2 (61a02ae) on the plain fixtures, as in 03-after.md; e327a78 with grid covers made (steady state, the gate's
# fixtures) and on the plain fixtures (first start, before core has made a grid cover).
#   baselines.sh <base tree> <e327 tree> <label prefix> [reps]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); S=$here/../../skills/bench-miharchy/scripts
base=$1; head=$2; p=$3; reps=${4:-5}
go() { "$S/bench.sh" run "$@" | tail -1 | cut -c1-140 || echo "FAILED: $*"; }
pair() { # <base scenario args> -- <head scenario args>; the order flips each call
  local a=() b=(); while [ "$1" != -- ]; do a+=("$1"); shift; done; shift; b=("$@")
  if [ $((n++ % 2)) = 0 ]; then go "$p-base" "$base" "${a[@]}"; go "$p-e327" "$head" "${b[@]}"
  else go "$p-e327" "$head" "${b[@]}"; go "$p-base" "$base" "${a[@]}"; fi
}
n=0
pair coldstart 2000 "$reps" -- coldstart 2000w "$reps"
pair coldstart 5000 "$reps" -- coldstart 5000w "$reps"
pair library-scroll 2000 "$reps" -- library-scroll 2000w "$reps"
pair library-scroll 5000 "$reps" -- library-scroll 5000w "$reps"
for m in ltr rtl vertical; do pair paged 2000 "$reps" "$m" -- paged 2000w "$reps" "$m"; done
pair strip 2000 "$reps" -- strip 2000w "$reps"
pair opentrace 2000 "$reps" ltr -- opentrace 2000w "$reps" ltr
pair opentrace 2000 "$reps" webtoon -- opentrace 2000w "$reps" webtoon
pair transition 2000n "$reps" -- transition 2000n "$reps"
pair updates 226 "$reps" -- updates 226w "$reps"
pair updates 2000 "$reps" -- updates 2000w "$reps"
# First start: e327a78 before core has made a grid cover. The same plain fixtures base runs on.
for s in "coldstart 2000" "library-scroll 2000" "paged 2000 ltr" "strip 2000" "opentrace 2000 ltr" "opentrace 2000 webtoon" "updates 226" "updates 2000"; do
  set -- $s; go "$p-e327first" "$head" "$1" "$2" "$reps" ${3:-}
done
