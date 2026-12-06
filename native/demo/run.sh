#!/usr/bin/env bash
# run.sh <label> <mode> <reps> [scenario]   one lane run: <reps> + 1 warm-up windows, each on a fresh core and a fresh data copy.
# Holds the machine lock for the whole call. Build first (build.sh), also under the lock.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
label=$1 mode=$2 reps=$3 scenario=${4:-paged}
BENCH=$HOME/.cache/miharchy-bench
P2=/home/ethos/Projects/miharchy/.claude/worktrees/phase2
SCRATCH=${SG_SCRATCH:-/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg}
LANE=$HOME/.cache/arena4-sg
core=$P2/core/server/build/install/miharchy-core/bin/miharchy-core
fix=$BENCH/fixtures/lib-2000w
clock=$BENCH/clock-build/qml
display=/tmp/miharchy-bench/sway/rt/wayland-1
# SG_LOCKED: an outer `flock` already holds the machine lock (all.sh); a second flock would wait on itself
if [ -z "${SG_LOCKED:-}" ]; then exec 9> "$BENCH/.lock"; flock 9; fi
[ -x "$core" ] || { echo "no core binary at $core" >&2; exit 1; }
[ -S "$display" ] || "$P2/.claude/skills/bench-miharchy/scripts/bench.sh" sway > /dev/null
ids=$(cat "$fix/ids.json")
chapter=$(jq -r ".$mode.chapter" <<< "$ids"); pages=$(jq -r ".$mode.pages" <<< "$ids")
out=$SCRATCH/runs/$label; mkdir -p "$out" "$LANE"
app=$SCRATCH/app-$label; rm -rf "$app"; mkdir -p "$app"; cp "$here/shell.qml" "$app/"
home=$SCRATCH/home; mkdir -p "$home"

sample() { # <window pid> <core pid> <out>: ms, window RSS kB, PSS kB, VRAM kB (first fd), VRAM kB (sum over clients), core RSS kB
  set +e +o pipefail
  while kill -0 "$1" 2>/dev/null; do
    local rss pss v1 vs crss
    rss=$(awk '/^Rss:/{print $2}' "/proc/$1/smaps_rollup" 2>/dev/null || echo 0)
    pss=$(awk '/^Pss:/{print $2}' "/proc/$1/smaps_rollup" 2>/dev/null || echo 0)
    v1=$(cat /proc/"$1"/fdinfo/* 2>/dev/null | awk '/^drm-memory-vram:/{print $2; exit}')
    vs=$(cat /proc/"$1"/fdinfo/* 2>/dev/null | awk '/^drm-client-id:/{id=$2} /^drm-memory-vram:/{ if (!(id in seen)) { seen[id]=1; t+=$2 } } END{print t+0}')
    crss=$(awk '/^VmRSS:/{print $2}' "/proc/$2/status" 2>/dev/null || echo 0)
    echo "$(date +%s%3N) $rss $pss ${v1:-0} ${vs:-0} $crss"
    sleep 0.2
  done > "$3"
}

for k in $(seq 0 "$reps"); do
  run=$out/$mode-$k; rt=$SCRATCH/rt-$label-$k; data=$LANE/data-$mode-$k
  rm -rf "$run" "$rt" "$data"; mkdir -p "$run"; install -d -m 700 "$rt"
  cp -RP --preserve=mode,timestamps --reflink=always "$fix/data" "$data"
  find "$data" -type f -print0 | xargs -0 cat > /dev/null
  sync -f "$data"
  port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  ( cd /tmp && env MIHARCHY_CORE_DATA="$data" MIHARCHY_CORE_CONFIG="$run/core.json" MIHARCHY_CORE_PORT="$port" setsid -f "$core" >> "$run/core.log" 2>&1 < /dev/null )
  for _ in $(seq 240); do ss -ltn | grep -q ":$port " && break; sleep 0.25; done
  cpid=$(ss -ltnp | grep ":$port " | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
  url=$(jq -r .url "$run/core.json"); secret=$(jq -r .secret "$run/core.json")
  # Core is a login service: it has served a library before a window opens.
  curl -s -m 120 -H "Authorization: Bearer $secret" -H 'content-type: application/json' -X POST "$url/api/library.list" -d '{}' > /dev/null
  env HOME="$home" XDG_RUNTIME_DIR="$rt" WAYLAND_DISPLAY="$display" QT_QPA_PLATFORM=wayland QML_IMPORT_PATH="$clock" \
    SG_PREFIX="${SG_PREFIX:-$SCRATCH/build/qml}" SG_URL="$url" SG_SECRET="$secret" SG_CHAPTER="$chapter" SG_PAGES="$pages" SG_MODE="$mode" SG_SCENARIO="$scenario" \
    timeout 200 quickshell -p "$app" > "$run/window.log" 2>&1 &
  tpid=$!
  for _ in $(seq 100); do wpid=$(pgrep -P "$tpid" quickshell || true); [ -n "$wpid" ] && break; sleep 0.02; done
  # show: one screenshot of the bench output while the page is up (the chrome-over-page proof)
  if [ "$scenario" = show ]; then ( sleep "${SG_SHOT_AT:-9}"; WAYLAND_DISPLAY="$display" grim "$run/shot.png" ) & fi
  ( sleep "${SG_SMAPS_AT:-20}"; cp "/proc/${wpid:-$tpid}/smaps" "$run/smaps.txt" 2>/dev/null ) &
  sample "${wpid:-$tpid}" "$cpid" "$run/rss.tsv" &
  wait "$tpid" || true
  # A crashed quickshell leaves its crash reporter running with the machine lock open (fd 9): it would block every lane. Kill
  # whatever still runs with this rep's runtime dir.
  for e in /proc/[0-9]*/environ; do
    if { tr '\0' '\n' < "$e"; } 2>/dev/null | grep -qx "XDG_RUNTIME_DIR=$rt"; then kill -9 "$(basename "$(dirname "$e")")" 2>/dev/null || true; fi
  done
  kill "$cpid" 2>/dev/null || true
  for _ in $(seq 40); do kill -0 "$cpid" 2>/dev/null || break; sleep 0.25; done
  kill -9 "$cpid" 2>/dev/null || true
  python3 "$here/collect.py" rep "$run" > "$run/result.json" || echo "collect failed for $run" >&2
  echo "$label $mode rep $k: $(python3 "$here/collect.py" line "$run/result.json")"
  rm -rf "$rt" "$data"
done
