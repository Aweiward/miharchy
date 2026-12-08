#!/bin/bash
# A/B for the two keys p2-fin3-gate-on failed: 32c7d9f (a) against 1168dcd (b). Window and native code are the same in
# both; only core differs. Rounds alternate the tree first, 5 counted reps per run, one label per tree and round.
W=/home/ethos/Projects/miharchy/.claude/worktrees
B=$W/p2-s2/.claude/skills/bench-miharchy/scripts/bench.sh
for r in 1 2 3 4; do
  if [ $((r % 2)) = 1 ]; then order="a b"; else order="b a"; fi
  for arm in $order; do
    case $arm in a) tree=$W/p2-a32;; b) tree=$W/p2-s2;; esac
    echo "$(date +%T) round $r $arm opentrace"; BENCH_NATIVE=1 $B run p2-ab3-$arm-r$r $tree opentrace 2000w 5 ltr || echo "FAILED $arm $r opentrace"
    echo "$(date +%T) round $r $arm strip"; BENCH_NATIVE=1 $B run p2-ab3-$arm-r$r $tree strip 2000 5 || echo "FAILED $arm $r strip"
  done
done
echo "ab3 done"
