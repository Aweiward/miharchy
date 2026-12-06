#!/usr/bin/env bash
# all.sh <label> <reps> <steps...>   build, then runs. Each rep takes the machine lock itself (run.sh).
# Steps: build, ltr, rtl, vertical, webtoon, slices, resize, show-ltr, show-webtoon
here=$(cd "$(dirname "$0")" && pwd)
S=${SG_SCRATCH:-/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg2}
label=$1 reps=$2; shift 2
for step in "$@"; do
  case $step in
    build) "$here/build.sh" > "$S/build.out" 2>&1 || { echo "build failed"; grep -E "error|FAILED" "$S/build.out" | head; exit 1; } ;;
    resize) "$here/run.sh" "$label-resize" ltr 0 resize ;;
    show-ltr) "$here/run.sh" "$label-show" ltr 0 show ;;
    show-webtoon) "$here/run.sh" "$label-showw" webtoon 0 show ;;
    webtoon|slices) "$here/run.sh" "$label" "$step" "$reps" strip ;;
    *) "$here/run.sh" "$label" "$step" "$reps" paged ;;
  esac
done
echo "all done $(date +%T)"
