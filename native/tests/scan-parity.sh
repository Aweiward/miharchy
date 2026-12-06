#!/usr/bin/env bash
# scan-parity.sh [page.jpg ...]: builds scan_parity and holds scan.h to window/Scan.js (scan-parity.js).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
c++ -O2 -std=c++17 -I "$here/../src" "$here/scan_parity.cpp" -o "$tmp/scan_parity" $(pkg-config --cflags --libs libturbojpeg)
node "$here/scan-parity.js" "$tmp/scan_parity" "$@"
