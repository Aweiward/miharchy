#!/usr/bin/env bash
# run.sh <label> <mode> <reps> [scenario]   <reps> + 1 warm-up windows, each on a fresh core and a fresh data copy.
# Each rep holds the machine lock for itself only. Build first (build.sh).
# Env: SG_FIX (fixture, default lib-2000w), SG_PROXY ("--fail N --truncate M --png": proxy.py in front of core),
#      SG_TIMEOUT (s), SG_PREFIX (module dir), SG_HOST (stress: run demo/stress with that build dir instead of quickshell).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
label=$1 mode=$2 reps=$3 scenario=${4:-paged}
BENCH=$HOME/.cache/miharchy-bench
P2=/home/ethos/Projects/miharchy/.claude/worktrees/phase2
SCRATCH=${SG_SCRATCH:-/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg2}
LANE=$HOME/.cache/arena4-sg2
core=$P2/core/server/build/install/miharchy-core/bin/miharchy-core
fix=$BENCH/fixtures/${SG_FIX:-lib-2000w}
clock=$BENCH/clock-build/qml
display=/tmp/miharchy-bench/sway/rt/wayland-1
[ -x "$core" ] || { echo "no core binary at $core" >&2; exit 1; }
ids=$(cat "$fix/ids.json")
chapter=$(jq -r ".$mode.chapter" <<< "$ids"); pages=$(jq -r ".$mode.pages" <<< "$ids")
wchapter=$(jq -r ".webtoon.chapter" <<< "$ids"); wpages=$(jq -r ".webtoon.pages" <<< "$ids")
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
  exec 9> "$BENCH/.lock"; flock 9
  [ -S "$display" ] || "$P2/.claude/skills/bench-miharchy/scripts/bench.sh" sway > /dev/null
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
  ppid_=""
  if [ -n "${SG_PROXY:-}" ]; then
    pport=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
    # shellcheck disable=SC2086
    python3 -I "$here/proxy.py" "$pport" "$url" $SG_PROXY > "$run/proxy.log" 2>&1 & ppid_=$!
    for _ in $(seq 40); do ss -ltn | grep -q ":$pport " && break; sleep 0.1; done
    url=http://127.0.0.1:$pport
  fi
  envs=(HOME="$home" XDG_RUNTIME_DIR="$rt" WAYLAND_DISPLAY="$display" QT_QPA_PLATFORM=wayland QML_IMPORT_PATH="$clock"
    SG_PREFIX="${SG_PREFIX:-$SCRATCH/build/qml}" SG_URL="$url" SG_SECRET="$secret" SG_CHAPTER="$chapter" SG_PAGES="$pages"
    SG_WCHAPTER="$wchapter" SG_WPAGES="$wpages" SG_MODE="$mode" SG_SCENARIO="$scenario")
  if [ -n "${SG_HOST:-}" ]; then
    env "${envs[@]}" QT_FORCE_STDERR_LOGGING=1 ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:abort_on_error=0}" \
      timeout "${SG_TIMEOUT:-200}" "$SG_HOST/demo/stress/stress" "$here/stress/stress.qml" "$SG_HOST/qml" > "$run/window.log" 2>&1 &
  else
    env "${envs[@]}" timeout "${SG_TIMEOUT:-200}" quickshell -p "$app" > "$run/window.log" 2>&1 &
  fi
  tpid=$!
  for _ in $(seq 100); do wpid=$(pgrep -P "$tpid" || true); [ -n "$wpid" ] && break; sleep 0.02; done
  if [ "$scenario" = show ]; then ( sleep "${SG_SHOT_AT:-9}"; WAYLAND_DISPLAY="$display" grim "$run/shot.png" ) & fi
  if [ "$scenario" = shots ]; then   # a grim shot of each page the shell names in a SHOTNOW line
    ( tail -F "$run/window.log" 2>/dev/null | grep --line-buffered -o "SHOTNOW [0-9]*" | while read -r _ p; do WAYLAND_DISPLAY="$display" grim -l 1 "$run/shot-p$p.png"; done ) &
    shotpid=$!
  fi
  if [ "$scenario" = proof ]; then "$here/proof.sh" "$display" "$run" "$mode" & fi
  sample "${wpid:-$tpid}" "$cpid" "$run/rss.tsv" &
  wait "$tpid" || true
  # A crashed window leaves its crash reporter running with the machine lock open (fd 9): it would block every lane.
  # Kill whatever still runs with this rep's runtime dir (only ours: the dir is this rep's).
  for e in /proc/[0-9]*/environ; do
    if { tr '\0' '\n' < "$e"; } 2>/dev/null | grep -qx "XDG_RUNTIME_DIR=$rt"; then kill -9 "$(basename "$(dirname "$e")")" 2>/dev/null || true; fi
  done
  [ -n "$ppid_" ] && kill "$ppid_" 2>/dev/null || true
  [ -n "${shotpid:-}" ] && { pkill -P "$shotpid" 2>/dev/null; kill "$shotpid" 2>/dev/null; shotpid=""; } || true
  kill "$cpid" 2>/dev/null || true
  for _ in $(seq 40); do kill -0 "$cpid" 2>/dev/null || break; sleep 0.25; done
  kill -9 "$cpid" 2>/dev/null || true
  python3 "$here/collect.py" rep "$run" > "$run/result.json" 2>/dev/null || echo "collect failed for $run" >&2
  echo "$label $mode rep $k: $(python3 "$here/collect.py" line "$run/result.json" 2>/dev/null)"
  rm -rf "$rt" "$data"
  flock -u 9; exec 9>&-
done
