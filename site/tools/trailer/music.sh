#!/usr/bin/env bash
# Cuts the trailer's 31.3 s music edit from "Zambolino - Machine.mp3" (repo root, never committed)
# and normalizes it to -14 LUFS integrated. It masters to -1.5 dBTP so the AAC encode stays under -1 dBTP. Writes assets/music.wav (gitignored).
#
# Track: 102.3 BPM, one bar = 2.346 s. Each cut sits on a measured downbeat:
#   A  5.21 –  9.91  intro, 2 bars                 -> trailer  0.00 –  4.70
#   B  9.91 – 19.32  kick groove, 4 bars           -> trailer  4.70 – 14.11
#   C 63.88 – 75.64  breakdown bar, drop at 66.25  -> trailer 14.11 – 25.87 (drop at 16.47)
#   D 99.03 –104.36  last full bar, outro hit, short tail -> trailer 25.87 – 31.20 (outro hit at 28.36)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=${1:-"$here/../../../Zambolino - Machine.mp3"}
out="$here/assets/music.wav"
[ -f "$src" ] || { echo "missing $src" >&2; exit 1; }

cut='
[0:a]atrim=5.21:9.91,asetpts=N/SR/TB,afade=t=in:d=0.01,afade=t=out:st=4.685:d=0.015[a];
[0:a]atrim=9.91:19.32,asetpts=N/SR/TB,afade=t=in:d=0.005,afade=t=out:st=9.395:d=0.015[b];
[0:a]atrim=63.88:75.64,asetpts=N/SR/TB,afade=t=in:d=0.005,afade=t=out:st=11.745:d=0.015[c];
[0:a]atrim=99.03:104.36,asetpts=N/SR/TB,afade=t=in:d=0.005,afade=t=out:st=4.03:d=1.3[d];
[a][b][c][d]concat=n=4:v=0:a=1,aresample=48000[m]'

# Pass 1: measure. Pass 2: linear loudnorm to the target.
stats=$(ffmpeg -hide_banner -nostats -i "$src" -filter_complex "$cut;[m]loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json[x]" -map '[x]' -f null - 2>&1 | sed -n '/^{/,/^}/p')
get() { echo "$stats" | python3 -c "import json,sys;print(json.load(sys.stdin)['$1'])"; }
ffmpeg -hide_banner -v error -y -i "$src" -filter_complex "$cut;[m]loudnorm=I=-14:TP=-1.5:LRA=11:linear=true:measured_I=$(get input_i):measured_TP=$(get input_tp):measured_LRA=$(get input_lra):measured_thresh=$(get input_thresh):offset=$(get target_offset),aresample=48000[x]" \
  -map '[x]' -c:a pcm_s16le "$out"
ffprobe -v error -show_entries format=duration -of csv=p=0 "$out"
