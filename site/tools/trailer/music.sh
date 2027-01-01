#!/usr/bin/env bash
# music.sh <track.mp3>: cuts the music of both trailer cuts from "Machine" by Zambolino (freetouse.com, never committed)
# into assets/music.wav and assets/music-vertical.wav (gitignored), at -14 LUFS. It masters to -1.5 dBTP so the AAC
# encode stays under -1 dBTP.
#
# Track: 102.0 BPM, one bar = 2.35294 s, downbeats at 9.947 + k bars. The drop is k = 24 (66.418), the last full bar
# k = 38, and the outro hit comes an eighth before k = 39 (101.418). Every splice keeps the groove on that grid. It
# sits a sixteenth or an eighth before a downbeat, on the pickup that leads into the next section:
#   A   7.594  the bar before the kick, then the kick groove
#   B          the breakdown, then the drop
#   C  99.065  the last bar, the outro hit, the tail
set -euo pipefail
src=$(realpath "${1:?usage: music.sh <track.mp3>}")
cd "$(dirname "$0")"
[ -f "$src" ] || { echo "missing $src" >&2; exit 1; }

calc() { awk "BEGIN { print $1 }"; }
# cut <out> <end of A> <start of B> <end of B> <length>
cut() {
  local join="[0:a]atrim=7.594:$2,asetpts=N/SR/TB,afade=t=in:d=0.005,afade=t=out:st=$(calc "$2-7.594-0.008"):d=0.008[a];
    [0:a]atrim=$3:$4,asetpts=N/SR/TB,afade=t=in:d=0.004,afade=t=out:st=$(calc "$4-$3-0.008"):d=0.008[b];
    [0:a]atrim=start=99.065,asetpts=N/SR/TB,afade=t=in:d=0.004[c];
    [a][b][c]concat=n=3:v=0:a=1,atrim=0:$5,afade=t=out:st=$(calc "$5-1.6"):d=1.6,aresample=48000"
  local stats
  stats=$(ffmpeg -hide_banner -nostats -i "$src" -filter_complex "$join,loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json" -f null - 2>&1 | sed -n '/^{/,/^}/p')
  ffmpeg -hide_banner -v error -y -i "$src" -filter_complex "$join,loudnorm=I=-14:TP=-1.5:LRA=11:linear=true:$(
    jq -r '"measured_I=\(.input_i):measured_TP=\(.input_tp):measured_LRA=\(.input_lra):measured_thresh=\(.input_thresh):offset=\(.target_offset)"' <<< "$stats"),aresample=48000" -c:a pcm_s16le "$1"
}
# The master: A is bars 0-7, B bars 8-17 from k = 22 (drop at bar 10), C bar 18, the hit at 44.412.
cut assets/music.wav 26.270 61.565 84.947 49.8 &
# The vertical cut: A is bars 0-4, B bars 5-10 from k = 23 (drop at bar 6), C bar 11, the hit at 27.941.
cut assets/music-vertical.wav 19.212 63.918 77.888 33 &
wait %1; wait %2
