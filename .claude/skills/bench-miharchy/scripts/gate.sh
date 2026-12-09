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
# A rule's "reps" raises its scenario's reps; a scenario whose rules are all "native" runs only with BENCH_NATIVE=1.
rules_of() { jq --arg d "$1" '[to_entries[] | select(.key | startswith($d + ".")) | .value | if type == "array" then .[] else . end]' "$gates"; }
run_dirs() {
  local l=$1 dir size rest scen mode n; shift
  for dir in "$@"; do
    [ "${BENCH_NATIVE:-}" = 1 ] || [ "$(rules_of "$dir" | jq 'all(.native == true)')" = false ] || continue
    n=$(rules_of "$dir" | jq --argjson r "$reps" '[.[].reps // 0, $r] | max')
    size=${dir##*-}; rest=${dir%-*}
    case $rest in library-scroll) scen=$rest; mode= ;; *-*) scen=${rest%%-*}; mode=${rest#*-} ;; *) scen=$rest; mode= ;; esac
    "$here/bench.sh" run "$l" "$tree" "$scen" "$size" "$n" $mode || echo "FAILED: $dir"
  done
}
[ -n "${GATE_SKIP_RUN:-}" ] || run_dirs "$label" $(jq -r 'keys[] | split(".")[0]' "$gates" | sort -u)
bench=${MIHARCHY_BENCH_DIR:-$HOME/.cache/miharchy-bench}
# The row stamps <tree>'s code hash, so every run judged, window and core, must come from one revision whose code is <tree>'s: a label
# that mixes revisions, or ran on uncommitted code, or on other code, is refused.
revs=$(cat "$bench/results/$label"/*/*.json 2>/dev/null | jq -rs 'map(.rev, (.coreRev // empty)) | unique | .[]')
if [ "$(printf '%s\n' "$revs" | grep -c .)" != 1 ] || [ "${revs%+dirty}" != "$revs" ] || \
   ! git -C "$tree" diff --quiet "$revs" -- window core native shell ':(exclude)window/tests' ':(exclude)core/*/src/test/*' ':(exclude)native/demo'; then
  echo "gate: $label's runs come from $(echo $revs), not from one clean revision with $tree's code" >&2; exit 2
fi
err=${TMPDIR:-/tmp}/gate-$label.err
GATE_REPS=$reps python3 "$here/summarize.py" "$label" --gate "$gates" 2> "$err"; verdict=$?
cat "$err" >&2
# Close findings only (exit 3): each close scenario runs once more as <label>-rerun, and the gate passes only if
# every rerun is clean.
reran=
if [ $verdict = 3 ]; then
  reran=$(sed -n 's/^GATE CLOSE \([^.:]*\)[.:].*/\1/p' "$err" | sort -u | paste -sd,)
  [ -n "${GATE_SKIP_RUN:-}" ] || run_dirs "$label-rerun" ${reran//,/ }
  echo "gate: close in $reran; judging $label-rerun" | tee -a "$err" >&2
  GATE_ONLY=$reran GATE_REPS=$reps python3 "$here/summarize.py" "$label-rerun" --gate "$gates" 2> "$err.rerun"; v2=$?
  sed 's/^/rerun: /' "$err.rerun" | tee -a "$err" >&2
  verdict=$([ $v2 = 0 ] && echo 0 || echo 1)
fi
native=$(cat "$bench/results/$label"/*/*.json 2>/dev/null | jq -rs 'if map(.native) | any then 1 else 0 end')
row=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' "$(date -u +%FT%TZ)" "$label" "$(git -C "$tree" rev-parse --short HEAD)" \
  "$(BENCH_NATIVE=$native "$here/gate-of.sh" --code "$tree")" "$("$here/gate-of.sh" --bench "$repo")" "$([ $verdict = 0 ] && echo pass || echo fail)" \
  "$(grep -cE '^(GATE FAILED|rerun: GATE)' "$err") failed${reran:+; reran $reran}")
[ -f "$repo/.claude/perf/gate-runs.tsv" ] || printf 'ts\tlabel\trev\tcode\tbench\tverdict\tfailures\n' > "$repo/.claude/perf/gate-runs.tsv"
echo "$row" >> "$repo/.claude/perf/gate-runs.tsv"
exit $verdict
