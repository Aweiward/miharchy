#!/usr/bin/env bash
# Miharchy's perf bench: the real window on a headless sway output shaped like the user's monitor,
# against a scratch miharchy-core holding the bench library. Never the user's core, display or home.
#   bench.sh sway                         start the headless sway (idempotent); prints its socket
#   bench.sh fixture <size>               build the bench library snapshot of <size> manga
#   bench.sh grid <size> <tree>           lib-<size>w: lib-<size> with <tree>'s core given time to make every grid cover
#   bench.sh slices <size>                lib-<size>s: lib-<size>w plus a webtoon chapter of 690x1600 slices (strip, mode slices)
#   bench.sh run <label> <tree> <scenario> <size> <reps> [mode]
#                                         run a scenario <reps> times (plus one warm-up) with <tree>'s window/ and core/
#                                         (and shell/, the Quickshell root, of a tree that has one)
# BENCH_PATCH=<file>: a patch (-p1, from the app's root) for the run's copy of the window: a deliberate break.
# Qt's compiled-QML cache is the label's own dir (BENCH_QML_CACHE, default $TMPROOT/qmlcache/<label>), never
# ~/.cache/quickshell. It fills during rep 0, so reps 1.. start warm; BENCH_CACHE=empty empties it before every rep,
# so each rep is a first launch. The window's other caches (Qt's pipeline cache, Mesa's shaders, fontconfig) live under
# the label's home and stay warm in both modes, as a user's are shared with their desktop shell.
# Scenarios are steps/<name>.js; mode is BENCH_MODE (paged: ltr, rtl, vertical).
# BENCH_NATIVE=1: the window draws pages with the native page surface, built from <tree>'s native/ into
# $TMPROOT/native-<source hash>, and starts with what the launcher sets for it (<tree>'s window/native.sh: the module on
# QML_IMPORT_PATH, QV4_GC_TIMELIMIT=1). Otherwise MIHARCHY_NATIVE_PAGES=0: the QML page view. Every run of a label has
# the flag on, or every run has it off.
# Each run holds $BENCH/.lock, so two runs never share the machine: wrap builds and test suites in
#   flock ~/.cache/miharchy-bench/.lock <command>
# A label is written once: a scenario already in results/<label>/ is refused, so a rerun never replaces a run.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
skill=$(dirname "$here")
verify=$(dirname "$skill")/verify-miharchy/scripts
BENCH=${MIHARCHY_BENCH_DIR:-$HOME/.cache/miharchy-bench}
TMPROOT=${TMPDIR:-/tmp}/miharchy-bench
# One lock for every bench folder: they share the headless screen, so two runs would tile their windows.
LOCK=${BENCH_LOCK:-$HOME/.cache/miharchy-bench/.lock}   # BENCH_LOCK: clickproof.sh's shards, each on its own screen
SWAY=$TMPROOT/sway
mkdir -p "$BENCH" "$TMPROOT"
shim=$BENCH/lib/fsyncshim.so
[ "$shim" -nt "$here/fsyncshim.c" ] || { mkdir -p "$BENCH/lib"; cc -shared -fPIC -O2 -o "$shim" "$here/fsyncshim.c" -ldl; }
# BENCH_WRITES=1: every byte core and its host write under the run's data folder, in core/writes.tsv (writeshim.c).
wshim=$BENCH/lib/writeshim.so
[ "$wshim" -nt "$here/writeshim.c" ] || cc -shared -fPIC -O2 -o "$wshim" "$here/writeshim.c" -ldl
# The clock plugin's build is keyed by its sources' content, so worktrees with the same sources share it (a checkout's
# fresh mtimes no longer send cmake at a build dir configured from another worktree).
cb=$BENCH/clock-build-$(cat "$skill/clock/CMakeLists.txt" "$skill/clock/clock.h" | sha1sum | cut -c1-12); clock=$cb/qml
[ -f "$clock/MiharchyBench/libmiharchybench.so" ] || { cmake -S "$skill/clock" -B "$cb" -G Ninja -DCMAKE_BUILD_TYPE=Release > /dev/null && cmake --build "$cb" > /dev/null; }

sway_up() {
  local sock; sock=$(ls "$SWAY"/rt/sway-ipc.* 2>/dev/null | head -1 || true)
  if [ -n "$sock" ] && SWAYSOCK=$sock swaymsg -t get_version >/dev/null 2>&1; then echo "$SWAY/rt/wayland-1"; return; fi
  rm -rf "$SWAY"; install -d -m 700 "$SWAY/rt"
  # The user's monitor: 3440x1440 at 165 Hz, scale 1.25 (hyprctl monitors).
  printf '%s\n' "output HEADLESS-1 mode ${BENCH_MODE_LINE:-3440x1440@165Hz} scale ${BENCH_SCALE:-1.25}" "default_border none" "focus_follows_mouse no" > "$SWAY/config"
  ( cd "$SWAY" && XDG_RUNTIME_DIR=$SWAY/rt WLR_BACKENDS=headless WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128 WLR_LIBINPUT_NO_DEVICES=1 \
      setsid -f sway -c "$SWAY/config" > "$SWAY/sway.log" 2>&1 < /dev/null 9>&- )   # sway must not keep the lock
  for _ in $(seq 50); do [ -S "$SWAY/rt/wayland-1" ] && break; sleep 0.1; done
  [ -S "$SWAY/rt/wayland-1" ] || { echo "headless sway did not start; see $SWAY/sway.log" >&2; exit 1; }
  echo "$SWAY/rt/wayland-1"
}

core_build() { # <tree>: the tree's core as it is now, uncommitted changes included, so an older binary is never measured
  local bin=$1/core/server/build/install/miharchy-core/bin/miharchy-core src
  src=$(cd "$1" && { git ls-files -s -- core; git diff HEAD -- core; git ls-files -o --exclude-standard -- core | xargs -r sha1sum; } | sha1sum | cut -c1-12)
  if [ ! -x "$bin" ] || [ "$(cat "$1/core/server/build/bench-src" 2>/dev/null)" != "$src" ]; then
    (cd "$1/core" && ./gradlew --no-daemon -q --console=plain :server:installDist) && echo "$src" > "$1/core/server/build/bench-src"
  fi
}

core_start() { # <tree> <data dir> <run dir>
  local bin=$1/core/server/build/install/miharchy-core/bin/miharchy-core port
  core_build "$1"
  # A second start keeps the port core.json names: core refuses another.
  if [ -f "$3/core.json" ]; then port=$(jq -r .url "$3/core.json" | sed 's/.*://')
  else port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'); fi
  case $port in 4590|4591) echo "picked a real port" >&2; exit 1;; esac
  echo "$port" > "$3/port"
  # Every fsync core makes lands in fsync.tsv with its duration; BENCH_CORE_ENV adds e.g. a slow save (FSYNC_DELAY_MS).
  # Core and the window close the lock (fd 9): a core or a crash reporter that outlives its run must not hold it.
  # shellcheck disable=SC2086
  local preload=$shim writes=
  [ -z "${BENCH_WRITES:-}" ] || { preload="$shim $wshim"; writes="WRITES_LOG=$3/writes.tsv WRITES_ROOT=$2/"; }
  ( cd /tmp && env LD_PRELOAD="$preload" FSYNC_LOG="$3/fsync.tsv" $writes ${BENCH_CORE_ENV:-} MIHARCHY_CORE_DATA=$2 MIHARCHY_CORE_CONFIG=$3/core.json MIHARCHY_CORE_PORT=$port setsid -f "$bin" >> "$3/core.log" 2>&1 < /dev/null 9>&- )
  for _ in $(seq 240); do
    if ss -ltn | grep -q ":$port "; then ss -ltnp | grep ":$port " | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2 > "$3/pid"; return; fi
    sleep 0.25
  done
  echo "core did not listen; see $3/core.log" >&2; exit 1
}

# A core that ran out of memory can ignore SIGTERM: it gets SIGKILL after 10 s, by the PID this script recorded.
core_stop() {
  [ -f "$1/pid" ] || return 0
  local p; p=$(cat "$1/pid"); kill "$p" 2>/dev/null || true
  for _ in $(seq 40); do kill -0 "$p" 2>/dev/null || break; sleep 0.25; done
  kill -0 "$p" 2>/dev/null && kill -9 "$p" 2>/dev/null
  rm -f "$1/pid"
}

api() { # <run dir> <route> <json>
  curl -s -m 120 -H @<(printf 'Authorization: Bearer %s' "$(jq -r .secret "$1/core.json")") -H 'content-type: application/json' \
    -X POST "http://127.0.0.1:$(cat "$1/port")/api/$2" -d "$3"
}

# One sample every 200 ms: ms, window RSS kB, window PSS kB, window VRAM kB, page files bytes, core RSS kB.
sample() { # <timeout pid> <runtime dir> <core pid> <out>
  # A read of a vanishing fd or file fails now and then: a sample takes 0 for it, not the sampler's exit.
  set +e +o pipefail
  # The window is timeout's one child, read from the kernel each turn: a pgrep loop in the caller once found no window
  # for a whole run, and the sampler then started after the run had ended.
  while kill -0 "$1" 2>/dev/null; do
    local w rss pss vram imgs crss
    w=$(cat "/proc/$1/task/$1/children" 2>/dev/null); w=${w%% *}
    [ -n "$w" ] || { sleep 0.01; continue; }
    rss=$(awk '/^Rss:/{print $2}' "/proc/$w/smaps_rollup" 2>/dev/null || echo 0)
    pss=$(awk '/^Pss:/{print $2}' "/proc/$w/smaps_rollup" 2>/dev/null || echo 0)
    vram=$(cat /proc/"$w"/fdinfo/* 2>/dev/null | awk '/^drm-memory-vram:/{print $2; exit}')
    imgs=$(du -sb "$2/miharchy/images" 2>/dev/null | cut -f1)
    crss=$(awk '/^VmRSS:/{print $2}' "/proc/$3/status" 2>/dev/null || echo 0)
    echo "$(date +%s%3N) $rss $pss ${vram:-0} ${imgs:-0} $crss"
    sleep 0.2
  done > "$4"
}

case ${1:-} in
  sway) sway_up ;;
  fixture)
    exec 9> "$LOCK"; flock 9
    size=$2; out=$BENCH/fixtures/lib-$size
    [ -f "$out/ids.json" ] && { echo "fixture ready: $out"; exit 0; }
    tree=$(cd "$skill/../../.." && pwd); tmp=$BENCH/fixtures/.build-$size
    rm -rf "$tmp" "$out"; mkdir -p "$tmp/data"
    core_start "$tree" "$tmp/data" "$tmp"
    api "$tmp" extensionRepo.add '{"url":"https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.min.json"}' > /dev/null
    api "$tmp" extension.install '{"pkgName":"eu.kanade.tachiyomi.extension.all.mangadex"}' > /dev/null
    src=$(api "$tmp" source.list '{}' | jq -r '.sources[] | select(.name=="MangaDex" and .lang=="en") | .id')
    # Nothing runs behind a bench: no library update, no backup, no auto-download.
    api "$tmp" settings.set '{"settings":{"globalUpdateInterval":0,"backupInterval":0,"autoDownloadNewChapters":false,"updateMangas":false}}' > /dev/null
    core_stop "$tmp"
    python3 "$here/fixtures.py" "$tmp/data" "$BENCH/fixtures/raw" "$BENCH/fixtures/covers" "$BENCH/fixtures/shape.json" "$size" "$src" > "$tmp/ids.json"
    core_start "$tree" "$tmp/data" "$tmp"
    for m in ltr:paged-ltr rtl:paged-rtl vertical:paged-vertical webtoon:webtoon; do
      id=$(jq -r ".${m%%:*}.manga" "$tmp/ids.json")
      api "$tmp" meta.set "{\"metas\":[{\"scope\":\"manga\",\"owner\":$id,\"key\":\"miharchy.readingMode\",\"value\":\"${m#*:}\"}]}" > /dev/null
    done
    core_stop "$tmp"
    mv "$tmp/data" "$tmp/snapshot"; mkdir -p "$out"; mv "$tmp/snapshot" "$out/data"; mv "$tmp/ids.json" "$out/"; rm -rf "$tmp"
    echo "fixture ready: $out ($(jq -c . "$out/ids.json"))" ;;
  slices)
    exec 9> "$LOCK"; flock 9
    size=$2; from=$BENCH/fixtures/lib-${size}w; out=$BENCH/fixtures/lib-${size}s
    [ -f "$out/ids.json" ] && { echo "fixture ready: $out"; exit 0; }
    tmp=$BENCH/fixtures/.build-${size}s; rm -rf "$tmp"; mkdir -p "$tmp"
    cp -RP --preserve=mode,timestamps --reflink=always "$from/data" "$tmp/data"; cp "$from/ids.json" "$tmp/"
    python3 "$here/fixture-slices.py" "$tmp" "$BENCH/fixtures/raw" > /dev/null
    mkdir -p "$out"; mv "$tmp/data" "$out/data"; mv "$tmp/ids.json" "$out/"; rm -rf "$tmp"
    echo "fixture ready: $out ($(jq -c .slices "$out/ids.json"))" ;;
  grid)
    exec 9> "$LOCK"; flock 9
    size=$2; tree=$(cd "$3" && pwd); from=$BENCH/fixtures/lib-$size; out=$BENCH/fixtures/lib-${size}w
    [ -f "$out/ids.json" ] && { echo "fixture ready: $out"; exit 0; }
    tmp=$BENCH/fixtures/.build-${size}w; rm -rf "$tmp"; mkdir -p "$tmp"
    # The same database as lib-<size>, so Updates shows the same rows on both (the fixture's clock ages them).
    cp -RP --preserve=mode,timestamps --reflink=always "$from/data" "$tmp/data"
    core_start "$tree" "$tmp/data" "$tmp"
    n=0; while :; do sleep 15; m=$(find "$tmp/data/covers" -name '*-w512' | wc -l); [ "$m" -gt 0 ] && [ "$m" = "$n" ] && break; n=$m; done
    core_stop "$tmp"
    mkdir -p "$out"; mv "$tmp/data" "$out/data"; cp "$from/ids.json" "$out/"; rm -rf "$tmp"
    echo "fixture ready: $out ($n grid covers)" ;;
  run)
    label=$2; tree=$(cd "$3" && pwd); scenario=$4; size=$5; reps=$6; mode=${7:-}
    fix=$BENCH/fixtures/lib-$size; [ -f "$fix/ids.json" ] || { echo "run: bench.sh fixture $size first" >&2; exit 1; }
    exec 9> "$LOCK"; flock 9
    results=$BENCH/results/$label/$scenario${mode:+-$mode}-$size
    if compgen -G "$results/*.json" > /dev/null; then echo "run: $results holds runs already; pick a new label" >&2; exit 1; fi
    # No window: a client fetches pages while a save is stuck in fsync. It runs under this lock (fd 9 stays open).
    if [ "$scenario" = slowsave ]; then core_build "$tree"; exec python3 "$here/slowsave.py" "$tree" "$label" "$size" "$reps"; fi
    native=$([ "${BENCH_NATIVE:-}" = 1 ] && echo true || echo false)
    # slowsave draws no window: its results name no flag.
    prev=$({ cat "$BENCH/results/$label"/*/*.json 2>/dev/null || true; } | jq -rs 'map(select(has("native")) | .native) | unique | join(",")')
    if [ -n "$prev" ] && [ "$prev" != "$native" ]; then
      echo "run: $label holds runs with the other BENCH_NATIVE; pick a new label" >&2; exit 1
    fi
    nativeqml=; nativeenv=MIHARCHY_NATIVE_PAGES=0
    if [ "$native" = true ]; then
      [ -f "$tree/native/CMakeLists.txt" ] || { echo "run: BENCH_NATIVE=1 but $tree has no native/" >&2; exit 1; }
      nsrc=$(cd "$tree/native" && find . -path ./demo -prune -o -type f -print0 | sort -z | xargs -0 sha1sum | sha1sum | cut -c1-12)
      nb=$TMPROOT/native-$nsrc
      [ -f "$nb/qml/MiharchyNative/libMiharchyNative.so" ] || { cmake -S "$tree/native" -B "$nb" -G Ninja -DCMAKE_BUILD_TYPE=Release > /dev/null && cmake --build "$nb" > /dev/null; } \
        || { echo "run: native/ did not build; see cmake --build $nb" >&2; exit 1; }
      nativeqml=$nb/qml; nativeenv=
      # A tree from before window/native.sh asked for the surface with MIHARCHY_NATIVE_PAGES=1.
      [ -f "$tree/window/native.sh" ] || nativeenv=MIHARCHY_NATIVE_PAGES=1
    fi
    display=$(sway_up)
    mkdir -p "$results"
    app=$BENCH/app/$label; home=$BENCH/home/$label; mkdir -p "$home"
    steps=$TMPROOT/$label-$scenario.js
    { echo "(function() {"; cat "$skill/steps/prelude.js" "$skill/steps/$scenario.js"; echo "})()"; } | sed "s|@DIR@|$results|g" > "$steps"   # @DIR@: where a step may save files
    mkdir -p "$results/frames"
    rm -rf "$app"; mkdir -p "$app"; cp -r "$tree/window" "$app/"
    # A tree before the thin root runs `-p window`, with the window's root file shell.qml.
    qsroot=$app/window; main=$app/window/shell.qml
    if [ -d "$tree/shell" ]; then cp -r "$tree/shell" "$app/"; qsroot=$app/shell; main=$app/window/Main.qml; fi
    # A deliberate break (a proof has to fail on it) goes into the copy, so the tree stays clean and the label says so.
    [ -z "${BENCH_PATCH:-}" ] || patch -s -d "$app" -p1 < "$BENCH_PATCH"
    qmlcache=${BENCH_QML_CACHE:-$TMPROOT/qmlcache/$label}
    python3 "$verify/patch-window.py" "$app/window" "$steps" "$results"
    python3 - "$main" <<'PY'
import sys; p = sys.argv[1]; s = open(p).read(); open(p, "w").write(s.replace("import QtTest\n", "import QtTest\nimport MiharchyBench\n", 1))
PY
    for k in $(seq 0 "$reps"); do
      run=$BENCH/runs/$label/$scenario${mode:+-$mode}-$size-$k; rt=$TMPROOT/rt-$label-$k
      data=$BENCH/data/$label/$scenario${mode:+-$mode}-$size-$k
      [ "${BENCH_CACHE:-}" = empty ] && rm -rf "$qmlcache"
      rm -rf "$rt" "$data"; mkdir -p "$run/core" "$(dirname "$data")"; install -d -m 700 "$rt"
      # A fresh copy per run: reflinked, so it costs no space, with one link per file as in a user's library (-P, not -a,
      # which keeps the fixture's own hard links). The old copy hard-linked the fixture, and each inode gathered a link
      # per run until core's first fsync paid seconds to log them (decisions.tsv 17:38:51Z).
      c0=$(date +%s%3N)
      if [ "${BENCH_COPY:-}" = legacy ]; then
        # The copy before ca7f193, kept only to show the flush it caused: covers and downloads hard-linked, no sync.
        mkdir -p "$data"; cp -al "$fix/data/covers" "$fix/data/downloads" "$data/"
        for f in "$fix/data"/*; do case ${f##*/} in covers|downloads) ;; *) cp -a "$f" "$data/";; esac; done
      else
        cp -RP --preserve=mode,timestamps --reflink=always "$fix/data" "$data"
        if [ -n "$(find "$data" -type f -links +1 -print -quit)" ]; then echo "run: the copy holds a hard link" >&2; exit 1; fi
        # Warm, as the old shared inodes were: a reflinked file has its own page cache, so read it once.
        find "$data" -type f -print0 | xargs -0 cat > /dev/null
        # Commit the copy before core starts, so no fsync of core's pays for it.
        sync -f "$data"
      fi
      echo "{\"copyMs\": $(( $(date +%s%3N) - c0 ))}" > "$run/copy.json"
      site=
      if [ -f "$fix/net" ]; then   # a mock source's site, counting requests (fixture-net.py)
        python3 "$here/mocksite.py" "$BENCH/fixtures/raw" "$run/net.tsv" "$run/site-port" 9>&- & site=$!
        for _ in $(seq 100); do [ -f "$run/site-port" ] && break; sleep 0.05; done
        export MIHARCHY_BENCH_SITE=http://127.0.0.1:$(cat "$run/site-port")
      fi
      core_start "${BENCH_CORE_TREE:-$tree}" "$data" "$run/core"
      # Core is a login service: by the time a window opens, it has served a library before. BENCH_COLD_CORE=1 skips this.
      [ -n "${BENCH_COLD_CORE:-}" ] || api "$run/core" library.list '{}' > /dev/null
      cpid=$(cat "$run/core/pid")
      t0=$(date +%s%3N); echo "$t0" > "$run/t0"
      # shellcheck disable=SC2086
      env LD_PRELOAD="$shim" FSYNC_LOG="$run/window-fsync.tsv" HOME="$home" XDG_CACHE_HOME="$home/.cache" XDG_STATE_HOME="$home/.local/state" XDG_RUNTIME_DIR="$rt" WAYLAND_DISPLAY="$display" QT_QPA_PLATFORM=wayland QML_DISK_CACHE_PATH="$qmlcache" MIHARCHY_CORE_CONFIG="$run/core/core.json" \
        QML_IMPORT_PATH="$clock" BENCH_T0="$t0" BENCH_IDS="$(cat "$fix/ids.json")" BENCH_MODE="$mode" BENCH_REP="$k" $nativeenv ${BENCH_ENV:-} \
        timeout "${BENCH_TIMEOUT:-300}" sh -c 'if [ -f "$1" ]; then . "$1"; native_pages "$2"; elif [ -n "$2" ]; then export QML_IMPORT_PATH="$QML_IMPORT_PATH:$2"; fi; shift 2; exec "$@"' \
        sh "$app/window/native.sh" "$nativeqml" quickshell -p "$qsroot" > "$run/window.log" 2>&1 9>&- &
      tpid=$!
      sample "$tpid" "$rt" "$cpid" "$run/rss.tsv" &
      wait "$tpid" || true
      date +%s%3N > "$run/t1"
      core_stop "$run/core"
      [ -z "$site" ] || kill "$site"
      find "$data/covers" -name '*-w*' -type f 2>/dev/null | wc -l > "$run/gridfiles"
      BENCH_NATIVE=$native python3 "$here/collect.py" "$run" "$label" "$tree" "$scenario" "$mode" "$size" "$k" > "$results/$k.json"
      echo "$label $scenario${mode:+ $mode} $size rep $k: $(jq -c '.bench | with_entries(.value |= (if type == "object" then del(.raw) else . end))' "$results/$k.json")"
      rm -rf "$rt"
      [ -n "${BENCH_KEEP:-}" ] || rm -rf "$data"
    done ;;
  *) sed -n 2,9p "$0"; exit 1 ;;
esac
