#!/usr/bin/env bash
# filters.sh <tag> <reps> <config...>: filters off vs all on (BENCH_LOOK=1), QML and native, in off,on,on,off order.
# config: paged:ltr paged:rtl paged:vertical strip:
cd "$(dirname "$0")/../../../.." || exit 1
S=.claude/skills/bench-miharchy/scripts
tag=$1 reps=$2; shift 2
for c in "$@"; do
  step=${c%%:*} mode=${c#*:}
  for surface in qml ng; do
    for block in off-a on-a on-b off-b; do
      look=; case $block in on-*) look=1;; esac
      label=$tag-$block-$surface; native=; [ $surface = ng ] && native=1
      BENCH_LOOK=$look BENCH_NATIVE=$native $S/bench.sh run $label . $step 2000w $reps $mode >/dev/null 2>&1 || echo "FAIL $label $c"
      echo "== $label $c done"
    done
  done
done
echo FILTERS_DONE; git status --porcelain
