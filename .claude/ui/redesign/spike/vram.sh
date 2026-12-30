#!/usr/bin/env bash
# The backdrop's video memory at 3440x1440: vram.sh <reps> <cover>... > runs.tsv
# Each rep opens the page once per kind on bench-miharchy's headless sway (its lock held), shows every cover in turn, and
# prints: kind, rep, KiB once settled (median of 1 s), peak KiB. The reading is bench.sh's: drm-memory-vram in fdinfo.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); bench=$here/../../../skills/bench-miharchy/scripts/bench.sh
reps=$1; shift
exec 9> "$HOME/.cache/miharchy-bench/.lock"; flock 9
export WAYLAND_DISPLAY; WAYLAND_DISPLAY=$("$bench" sway 9>&-)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp QT_QPA_PLATFORM=wayland QML_DISK_CACHE_PATH=$tmp/qml SPIKE_COVERS; SPIKE_COVERS=$(IFS=,; echo "$*")
for rep in $(seq "$reps"); do for kind in none effect a b layer; do
  export SPIKE=$kind XDG_RUNTIME_DIR=$tmp/rt; rm -rf "$tmp/rt"; install -d -m 700 "$tmp/rt"; : > "$tmp/log"
  quickshell -p "$here" > "$tmp/log" 2>&1 9>&- & pid=$!
  : > "$tmp/all"; : > "$tmp/settled"; n=0
  while [ "$n" -lt 20 ]; do
    kib=$(cat /proc/$pid/fdinfo/* 2>/dev/null | awk '/^drm-memory-vram:/{print $2; exit}' || true)
    [ -z "$kib" ] || echo "$kib" >> "$tmp/all"
    if grep -q 'SPIKE ready' "$tmp/log"; then echo "${kib:-0}" >> "$tmp/settled"; n=$((n + 1)); fi
    kill -0 $pid; sleep 0.05
  done
  kill $pid; wait $pid 2> /dev/null || true
  grep -q "SPIKE ready $kind 3440 1440" "$tmp/log" || { cat "$tmp/log" >&2; exit 1; }
  printf '%s\t%s\t%s\t%s\n' "$kind" "$rep" "$(sort -n "$tmp/settled" | sed -n 10p)" "$(sort -n "$tmp/all" | tail -1)"
done; done
