#!/usr/bin/env bash
# gate-loop.sh <tree> <label prefix> <runs> <out dir>: <runs> gate runs of <tree> with the tree's own gate.sh, one
# write-once label each (<prefix>-rNN). BENCH_NATIVE passes through. Keeps each run's output and the judge's failures.
# A rerun skips every label that loop.log already closed.
set -uo pipefail
tree=$(cd "$1" && pwd); prefix=$2; runs=$3; out=$4
mkdir -p "$out"; echo $$ > "$out/pid"
for i in $(seq "$runs"); do
  label=$prefix-r$(printf %02d "$i")
  grep -q " $label exit=" "$out/loop.log" 2>/dev/null && continue
  echo "$(date -u +%FT%TZ) $label start" >> "$out/loop.log"
  (cd "$tree" && .claude/skills/bench-miharchy/scripts/gate.sh "$label" . 5) > "$out/$label.log" 2>&1; rc=$?
  echo "$(date -u +%FT%TZ) $label exit=$rc" >> "$out/loop.log"
  cp "${TMPDIR:-/tmp}/gate-$label.err" "$out/$label.err" 2>/dev/null
done
echo "$(date -u +%FT%TZ) done" >> "$out/loop.log"
