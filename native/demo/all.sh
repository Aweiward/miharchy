#!/usr/bin/env bash
# all.sh <label> <reps> <steps...>   one lock hold: build, then the runs. Steps: build, ltr, rtl, vertical, webtoon, ltr64 (64 MB budget), resize, show-ltr, show-webtoon
# e.g. flock ~/.cache/miharchy-bench/.lock env SG_LOCKED=1 ./all.sh f1 5 build ltr rtl vertical webtoon
here=$(cd "$(dirname "$0")" && pwd)
S=${SG_SCRATCH:-/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg}
label=$1 reps=$2; shift 2
for step in "$@"; do
  case $step in
    build) "$here/build.sh" > "$S/build.out" 2>&1 || { echo "build failed"; grep -E "error|FAILED" "$S/build.out" | head; exit 1; } ;;
    resize) "$here/run.sh" "$label-resize" ltr 0 resize ;;
    ltr64) SG_BUDGET_MB=64 "$here/run.sh" "$label-b64" ltr "$reps" paged ;;
    show-ltr) "$here/run.sh" "$label-show" ltr 0 show ;;
    show-webtoon) "$here/run.sh" "$label-showw" webtoon 0 show ;;
    webtoon) "$here/run.sh" "$label" webtoon "$reps" strip ;;
    *) "$here/run.sh" "$label" "$step" "$reps" paged ;;
  esac
done
echo "all done $(date +%T)"
