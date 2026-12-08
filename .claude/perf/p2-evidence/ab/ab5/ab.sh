#!/bin/bash
# Stage trace of the rare first-start strip stall (strip-2000 open over 200 ms, 3 of 49 on 1168dcd): 32c7d9f (a) against 1168dcd (b). More rounds, fewer reps,
# because reps inside one label run are not independent. Rounds alternate the tree first.
W=/home/ethos/Projects/miharchy/.claude/worktrees
B=$W/p2-s2/.claude/skills/bench-miharchy/scripts/bench.sh
for r in 1 2 3 4 5 6 7 8; do
  if [ $((r % 2)) = 1 ]; then order="a b"; else order="b a"; fi
  for arm in $order; do
    case $arm in a) tree=$W/p2-a32;; b) tree=$W/p2-s2;; esac
    echo "$(date +%T) round $r $arm opentrace load $(cut -d' ' -f1-3 /proc/loadavg)"; BENCH_NATIVE=1 $B run p2-ab5-$arm-r$r $tree opentrace 2000 5 webtoon || echo "FAILED $arm $r opentrace"
    echo "$(date +%T) round $r $arm strip load $(cut -d' ' -f1-3 /proc/loadavg)"; BENCH_NATIVE=1 $B run p2-ab5-$arm-r$r $tree strip 2000 3 || echo "FAILED $arm $r strip"
  done
done
echo "ab5 done"
