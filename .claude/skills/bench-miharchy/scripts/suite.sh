#!/usr/bin/env bash
# The whole bench for one tree: suite.sh <label> <tree> [reps]. Results land in $BENCH/results/<label>/.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); label=$1; tree=$2; reps=${3:-5}
run() { "$here/bench.sh" run "$label" "$tree" "$@" || echo "FAILED: $*"; }
run coldstart 226 "$reps"; run coldstart 2000 "$reps"; run coldstart 5000 "$reps"
run library-scroll 2000 "$reps"; run library-scroll 5000 "$reps"
run paged 2000 "$reps" ltr; run paged 2000 "$reps" rtl; run paged 2000 "$reps" vertical
run strip 2000 "$reps"
run updates 226 "$reps"; run updates 2000 "$reps"
