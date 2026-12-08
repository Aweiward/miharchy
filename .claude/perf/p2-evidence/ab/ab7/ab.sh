#!/bin/bash
# Is the first-start webtoon stall in the native surface? The tip (code of 1168dcd) with its QML view against its native
# surface, opentrace webtoon on fixture 2000, rounds alternating the view first. Rule pre-stated in decisions.tsv.
W=/home/ethos/Projects/miharchy/.claude/worktrees
B=$W/p2-s2/.claude/skills/bench-miharchy/scripts/bench.sh
for r in 1 2 3 4 5 6 7 8 9 10; do
  if [ $((r % 2)) = 1 ]; then order="qml nat"; else order="nat qml"; fi
  for arm in $order; do
    echo "$(date +%T) round $r $arm load $(cut -d' ' -f1-3 /proc/loadavg)"
    case $arm in
      qml) BENCH_NATIVE=0 $B run p2-ab7-qml-r$r $W/p2-s2 opentrace 2000 10 webtoon || echo "FAILED $arm $r" ;;
      nat) BENCH_NATIVE=1 $B run p2-ab7-nat-r$r $W/p2-s2 opentrace 2000 5 webtoon || echo "FAILED $arm $r" ;;
    esac
  done
done
echo "ab7 done"
