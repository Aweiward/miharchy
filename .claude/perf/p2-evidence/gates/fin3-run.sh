#!/bin/bash
# The fresh gate both ways on the new stack tip, then the suites on every commit not yet tested.
P=/home/ethos/Projects/miharchy/.claude/worktrees/p2-s2
G=$P/.claude/skills/bench-miharchy/scripts/gate.sh
tip=$(git -C $P rev-parse --short HEAD)
echo "rev $tip $(git -C $P status --short | wc -l) dirty"
BENCH_NATIVE=1 $G p2-fin3-gate-on $P 5; echo "gate-on exit $?"
BENCH_NATIVE=0 $G p2-fin3-gate-off $P 5; echo "gate-off exit $?"
bash /tmp/claude-1000/s/796615035158/scratchpad/suites/resume.sh 5cdeaa3 $tip; echo "suites exit $?"
echo "fin3 done"
