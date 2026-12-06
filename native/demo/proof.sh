#!/usr/bin/env bash
# proof.sh <display> <run dir> <mode>: real input into the demo shell (scenario proof) on the bench sway, run by run.sh
# inside the rep's lock: keys through wtype (-s 100: headless sway drops faster keys), a tap and a wheel through vptr
# (a zwlr_virtual_pointer client, demo/vptr), and a grim shot after each. The output is 2752x1152 logical px.
set -u
display=$1 run=$2 mode=$3
vptr=${SG_VPTR:-/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg2/vptr/vptr}
export WAYLAND_DISPLAY=$display
shot() { grim "$run/$1.png"; echo "$(date +%s%3N) $1" >> "$run/proof.log"; }
sleep 6; shot 1-open
wtype -s 100 l 2>> "$run/wtype.err"; sleep 0.5
wtype -s 100 -k Next 2>> "$run/wtype.err"; sleep 1; shot 2-keys
if [ "$mode" = webtoon ]; then "$vptr" 1376 1000 1 0; else "$vptr" 2400 576 1 0; fi   # webtoon: bottom third scrolls; paged: right third turns
sleep 1; shot 3-tap
"$vptr" 1376 576 0 300; sleep 1; shot 4-wheel   # wheel down: next page, or scroll down
