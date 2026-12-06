#!/usr/bin/env bash
# Why every tree from 2602fdd on paid the bench copy's flush inside the measured page turns, and dd3cc91 did not.
# The copy from before ca7f193 (BENCH_COPY=legacy: covers and downloads hard-linked, no sync) on a scratch fixture
# whose files carry 450 extra links (lib-2000wx), paged rtl, as in the phase 1 bisect. Window and core cross between
# the two trees; 2602fdd also opens the chapter 2.4 s later (dd3cc91's slower covers); lib-2000wx0 has no extra links.
# Conditions alternate in rounds. btrfs commits (filesystem-wide) are sampled every 20 ms beside the runs.
#   flush-2602fdd.sh <worktrees dir> [rounds]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); S=$here/../../skills/bench-miharchy/scripts; W=$1; rounds=${2:-3}
B=${MIHARCHY_BENCH_DIR:-$HOME/.cache/miharchy-bench}; out=$B/results/p2-flush; mkdir -p "$out"
stats=$(ls /sys/fs/btrfs/*/commit_stats | head -1)
python3 - "$stats" > "$out/commits.tsv" <<'PY' &
import sys, time
while True:
    v = dict(l.split() for l in open(sys.argv[1]))
    print(int(time.time() * 1000), v["commits"], v["last_commit_ms"], flush=True)
    time.sleep(0.02)
PY
sampler=$!
trap 'kill $sampler' EXIT
go() { local label=$1 tree=$2 fix=$3; shift 3; env BENCH_COPY=legacy "$@" "$S/bench.sh" run "$label" "$tree" paged "$fix" 2 rtl | tail -1 | cut -c1-160; }
for r in $(seq "$rounds"); do
  go "p2-flush-dd3-r$r" "$W/x-dd3cc91" 2000wx
  go "p2-flush-260-r$r" "$W/x-2602fdd" 2000wx
  go "p2-flush-wdd3c260-r$r" "$W/x-dd3cc91" 2000wx BENCH_CORE_TREE="$W/x-2602fdd"
  go "p2-flush-w260cdd3-r$r" "$W/x-2602fdd" 2000wx BENCH_CORE_TREE="$W/x-dd3cc91"
  go "p2-flush-260late-r$r" "$W/x-2602fdd" 2000wx BENCH_ENV=BENCH_SETTLE_MS=2400
  go "p2-flush-260d0-r$r" "$W/x-2602fdd" 2000wx0
done
