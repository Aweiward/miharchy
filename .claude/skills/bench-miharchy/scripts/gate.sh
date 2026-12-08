#!/usr/bin/env bash
# The regression gate: gate.sh <label> <tree> [reps]. Runs each scenario that .claude/perf/gates.json names, then
# exits 1 when a result breaks a gate. A key's scenario dir reads <scenario>[-<mode>]-<size>.
# Each run appends a row to .claude/perf/gate-runs.tsv: the code hash (window/, core/, native/ and shell/ of <tree>, with any
# uncommitted change, and whether the label's runs drew with native pages: BENCH_NATIVE=1), the bench hash (this
# skill and gates.json) and the verdict. A commit whose two hashes match a passing row needs no new gate run:
# gate-of.sh <rev> (with BENCH_NATIVE=1 for native pages) says which row covers it. GATE_SKIP_RUN=1 judges and records
# the runs <label> already holds for <tree>, made by bench.sh with this bench. A native label whose paged runs never
# drew with the surface fails.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); label=$1; tree=$(cd "$2" && pwd); reps=${3:-5}
repo=$(cd "$here/../../../.." && pwd); gates=$repo/.claude/perf/gates.json
[ -n "${GATE_SKIP_RUN:-}" ] || for dir in $(jq -r 'keys[] | split(".")[0]' "$gates" | sort -u); do
  size=${dir##*-}; rest=${dir%-*}
  case $rest in library-scroll) scen=$rest; mode= ;; *-*) scen=${rest%%-*}; mode=${rest#*-} ;; *) scen=$rest; mode= ;; esac
  "$here/bench.sh" run "$label" "$tree" "$scen" "$size" "$reps" $mode || echo "FAILED: $dir"
done
bench=${MIHARCHY_BENCH_DIR:-$HOME/.cache/miharchy-bench}
# The row stamps <tree>'s code hash, so every run judged, window and core, must come from one revision whose code is <tree>'s: a label
# that mixes revisions, or ran on uncommitted code, or on other code, is refused.
revs=$(cat "$bench/results/$label"/*/*.json 2>/dev/null | jq -rs 'map(.rev, (.coreRev // empty)) | unique | .[]')
if [ "$(printf '%s\n' "$revs" | grep -c .)" != 1 ] || [ "${revs%+dirty}" != "$revs" ] || \
   ! git -C "$tree" diff --quiet "$revs" -- window core native shell ':(exclude)window/tests' ':(exclude)core/*/src/test/*' ':(exclude)native/demo'; then
  echo "gate: $label's runs come from $(echo $revs), not from one clean revision with $tree's code" >&2; exit 2
fi
GATE_REPS=$reps python3 "$here/summarize.py" "$label" --gate "$gates" 2> "${TMPDIR:-/tmp}/gate-$label.err"; verdict=$?
cat "${TMPDIR:-/tmp}/gate-$label.err" >&2
native=$(cat "$bench/results/$label"/*/*.json 2>/dev/null | jq -rs 'if map(.native) | any then 1 else 0 end')
row=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' "$(date -u +%FT%TZ)" "$label" "$(git -C "$tree" rev-parse --short HEAD)" \
  "$(BENCH_NATIVE=$native "$here/gate-of.sh" --code "$tree")" "$("$here/gate-of.sh" --bench "$repo")" "$([ $verdict = 0 ] && echo pass || echo fail)" \
  "$(grep -c 'GATE FAILED' "${TMPDIR:-/tmp}/gate-$label.err") failed")
[ -f "$repo/.claude/perf/gate-runs.tsv" ] || printf 'ts\tlabel\trev\tcode\tbench\tverdict\tfailures\n' > "$repo/.claude/perf/gate-runs.tsv"
echo "$row" >> "$repo/.claude/perf/gate-runs.tsv"
exit $verdict
