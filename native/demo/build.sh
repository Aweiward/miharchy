#!/usr/bin/env bash
# build.sh [build dir] [cmake args...]   configure and build the module under the machine lock; the module lands in <build dir>/qml/MiharchyNative
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
b=${1:-/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg2/build}; shift || true
exec flock "$HOME/.cache/miharchy-bench/.lock" bash -c 's=$1 b=$2; shift 2; cmake -S "$s" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release "$@" > "$b.cmake.log" 2>&1 && cmake --build "$b"' _ "$src" "$b" "$@"
