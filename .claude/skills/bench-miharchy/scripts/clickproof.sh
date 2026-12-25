#!/usr/bin/env bash
# clickproof.sh <label> <tree> [shards]: ui-clickproof split over <shards> (8) windows at once, each with its own headless
# sway, core and lock. BENCH_NATIVE and BENCH_PATCH as in bench.sh. Not a timing run: nothing else may be measured meanwhile.
# All records land in $BENCH/clickproof/<label>/clicks.jsonl; clickproof-report.py reads them.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); label=$1 tree=$(cd "$2" && pwd) n=${3:-8}
B=${MIHARCHY_BENCH_DIR:-$HOME/.cache/miharchy-bench}; T=${TMPDIR:-/tmp}; out=$B/clickproof/$label
[ ! -e "$out" ] || { echo "clickproof: $out exists; pick a new label" >&2; exit 1; }
# The shared screen lock, held for the whole run. Each shard has its own sway, and so its own lock (BENCH_LOCK).
exec 8> "$HOME/.cache/miharchy-bench/.lock"; flock 8
mkdir -p "$out"
# The native build is shared: build it once here, not once a shard.
if [ "${BENCH_NATIVE:-}" = 1 ]; then
  src=$(cd "$tree/native" && find . -path ./demo -prune -o -type f -print0 | sort -z | xargs -0 sha1sum | sha1sum | cut -c1-12); nb=$T/miharchy-bench/native-$src
  [ -f "$nb/qml/MiharchyNative/libMiharchyNative.so" ] || { cmake -S "$tree/native" -B "$nb" -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build "$nb"; } > /dev/null
fi
for i in $(seq 0 $((n - 1))); do
  s=$out/shard-$i; t=$T/cp$$-$i; mkdir -p "$s/bench" "$t/miharchy-bench"   # short: sway's socket path has a length limit
  ln -s "$B"/fixtures "$B"/lib "$B"/clock-build-* "$s/bench/"
  [ -z "${nb:-}" ] || ln -s "$nb" "$t/miharchy-bench/"
  ( export MIHARCHY_BENCH_DIR=$s/bench TMPDIR=$t BENCH_SHARD=$i/$n BENCH_TIMEOUT=1500 BENCH_LOCK=$s/bench/.lock
    "$here/bench.sh" sway; "$here/bench.sh" run "$label" "$tree" ui-clickproof 2000h 0 ) > "$s/log" 2>&1 8>&- &
done
wait
for i in $(seq 0 $((n - 1))); do
  s=$out/shard-$i
  cat "$s"/bench/runs/"$label"/ui-clickproof-2000h-0/clicks.jsonl >> "$out/clicks.jsonl" || echo "clickproof: shard $i wrote no records; see $s/log" >&2
  cp "$s"/bench/results/"$label"/ui-clickproof-2000h/0.json "$out/shard-$i.json" || true
  # This script's own sway, by its own socket.
  t=$T/cp$$-$i; sock=$(ls "$t"/miharchy-bench/sway/rt/sway-ipc.* 2>/dev/null | head -1); [ -z "$sock" ] || SWAYSOCK=$sock swaymsg exit > /dev/null 2>&1 || true
  rm -rf "$t"
done
python3 "$here/clickproof-report.py" "$out"
