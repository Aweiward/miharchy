#!/usr/bin/env bash
# Builds site/img/trailer.mp4 and site/img/trailer-poster.webp from this HyperFrames project.
# Needs: ffmpeg, npx (hyperframes), chromium, imagemagick, and "Zambolino - Machine.mp3" in the repo root.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
img="$here/../../img"
cd "$here"

./music.sh "$@"
mkdir -p renders
npx hyperframes render --quality looks --fps 30 -o renders/trailer-master.mp4

# Web encode: H.264 yuv420p + faststart; AAC from the mastered wav (-14 LUFS, -1 dBTP).
ffmpeg -hide_banner -v error -y -i renders/trailer-master.mp4 -i assets/music.wav \
  -map 0:v:0 -map 1:a:0 -c:v libx264 -preset slow -crf 26 -tune animation -pix_fmt yuv420p -profile:v high \
  -c:a aac -b:a 192k -ar 48000 -af apad -shortest -movflags +faststart "$img/trailer.mp4"

chromium --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --window-size=1920,1080 \
  --virtual-time-budget=3000 --screenshot="$here/renders/poster.png" "file://$here/poster.html" 2>/dev/null
magick "$here/renders/poster.png" -quality 90 "$img/trailer-poster.webp"
ls -la "$img/trailer.mp4" "$img/trailer-poster.webp"
