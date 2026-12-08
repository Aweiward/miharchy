#!/usr/bin/env bash
# build.sh <out dir>: builds vptr (the proof's virtual pointer) into <out dir>/vptr. Needs wayland-scanner and libwayland-client.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${1:?out dir}; mkdir -p "$out"
wayland-scanner client-header "$here/wlr-virtual-pointer.xml" "$out/wlr-virtual-pointer-client-protocol.h"
wayland-scanner private-code "$here/wlr-virtual-pointer.xml" "$out/wlr-virtual-pointer-protocol.c"
gcc -O1 -I"$out" "$here/vptr.c" "$out/wlr-virtual-pointer-protocol.c" -lwayland-client -o "$out/vptr"
