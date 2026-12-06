#!/usr/bin/env bash
# build.sh [build dir]   configure and build the module under the machine lock; the module lands in <build dir>/qml/MiharchyNative
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
b=${1:-/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg/build}
if [ -n "${SG_LOCKED:-}" ]; then L=""; else L="flock $HOME/.cache/miharchy-bench/.lock"; fi
exec $L bash -c 'cmake -S "$0" -B "$1" -G Ninja -DCMAKE_BUILD_TYPE=Release > "$1.cmake.log" 2>&1 && cmake --build "$1"' "$src" "$b"
