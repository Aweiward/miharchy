#!/bin/bash
# Does base-v2 have the first-start webtoon stall? base-v2 (61a02ae, its QML view) against the tip (code of 1168dcd,
# native), opentrace webtoon on fixture 2000, rounds alternating the tree first. Rule pre-stated in decisions.tsv.
W=/home/ethos/Projects/miharchy/.claude/worktrees
B=$W/p2-s2/.claude/skills/bench-miharchy/scripts/bench.sh
for r in 1 2 3 4 5 6 7 8 9 10; do
  if [ $((r % 2)) = 1 ]; then order="base tip"; else order="tip base"; fi
  for arm in $order; do
    echo "$(date +%T) round $r $arm load $(cut -d' ' -f1-3 /proc/loadavg)"
    case $arm in
      base) BENCH_NATIVE=0 $B run p2-ab6-base-r$r $W/base opentrace 2000 10 webtoon || echo "FAILED $arm $r" ;;
      tip) BENCH_NATIVE=1 $B run p2-ab6-tip-r$r $W/p2-s2 opentrace 2000 5 webtoon || echo "FAILED $arm $r" ;;
    esac
  done
done
echo "ab6 done"
