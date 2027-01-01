#!/usr/bin/env bash
# build.sh <track.mp3>: films the app and builds both trailer cuts from a clean checkout:
#   site/img/trailer.mp4 (1920x1080), site/img/trailer-vertical.mp4 (1080x1920), and the posters: site/img/trailer-poster.webp
#   for the site, site/img/trailer-readme.webp with a play badge for the README
#
#   fetch-assets ─► seed a scratch core ─► phone backup ─► record.sh (the real window, 60 fps) ─► footage/
#   track ─► music.sh ─► assets/*.wav ─► hyperframes render (index.html, vertical.html) ─► site/img/
#
# It keeps the seeded core in $MIHARCHY_VERIFY_DIR and the takes in footage/, and reuses both. Delete footage/ (or one
# take in it) to film again. The track is "Machine" by Zambolino, https://freetouse.com/music/zambolino/machine. It is
# never committed.
# Needs what ../README.md lists, and ffmpeg, npx, cmake, ninja and Qt 6 with its private headers.
set -euo pipefail
track=$(realpath "${1:?usage: build.sh <track.mp3>}")
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../../.." && pwd)
export MIHARCHY_VERIFY_DIR=${MIHARCHY_VERIFY_DIR:-${TMPDIR:-/tmp}/miharchy-verify/trailer}
run=$MIHARCHY_VERIFY_DIR
cd "$repo"; . site/tools/env.sh
mkdir -p "$run" "$here/footage"
# It runs what it finds there, and /tmp is shared. Whoever owns the parent can swap the folder, so that is you or root.
[ -O "$run" ] && [ ! -L "$run" ] && [[ $(stat -Lc %u "$(dirname "$run")") =~ ^(0|$UID)$ ]] || { echo "$run is not your own folder" >&2; exit 1; }
mkdir -p "$run/evidence"

# The scratch core: the showcase library, seeded on shifted clocks as ../README.md describes.
if [ ! -d "$run/seeded" ]; then
  [ -f "$run/assets/manifest.json" ] || python3 $T/fetch-assets.py
  [ -x core/server/build/install/miharchy-core/bin/miharchy-core ] || (cd core && ./gradlew --no-daemon -q --console=plain :server:installDist)
  $S/core.sh wipe
  python3 $T/seed.py install
  for day in "-5d A" "-4d read-4d" "-3d B" "-2d read-2d" "-1d C" "0 D finish"; do
    set -- $day; bash $T/start-at "$1"; shift
    for stage; do python3 $T/seed.py "$stage"; done
    bash $T/halt
  done
  mkdir -p "$run/seeding"; cp -r "$run/core/data" "$run/seeding/"; mv "$run/seeding" "$run/seeded"
fi

# The phone: a copy of that core that read on, and its backup in the sync folder.
if [ ! -d "$run/folder" ]; then (
  export MIHARCHY_SHOWCASE_ASSETS=$run/assets MIHARCHY_VERIFY_DIR=$run/phone
  rm -rf "$run/phone"; mkdir -p "$run/phone/evidence"; cp -r "$run/seeded" "$run/phone/core"
  bash $T/start-at 0; python3 $T/seed.py phone; bash $T/halt
  mkdir -p "$run/folder"; cp "$run"/phone/stage/*.tachibk "$run/folder/app.mihon_$(date +%F)_09-12.tachibk"
); fi

theme=$run/home/.local/state/omarchy/current/theme
[ -d "$theme" ] || { mkdir -p "${theme%/*}"; cp -r "${OMARCHY_PATH:-$HOME/.local/share/omarchy}/themes/tokyo-night" "$theme"; }

# The takes, four at a time: <take> <window> <pixel ratio> <name>. A name that ends in -v is for the vertical cut.
cmake -S "$here/recorder" -B "$run/recorder" -G Ninja -DCMAKE_BUILD_TYPE=Release > /dev/null
cmake --build "$run/recorder" > /dev/null
while read -r take; do
  [ -f "$here/footage/${take##* }.mp4" ] || echo "$take"
done <<'E' | xargs -r -P4 -L1 "$here/record.sh"
hook 1280x720 2 hook
library 1280x720 2 library
search 1280x720 2 search
manga 1280x720 2 manga
paged 1280x720 2 paged
webtoon 1280x720 2 webtoon
themes 1280x720 2 themes
keys 1280x720 2 keys
filters 1280x720 2 filters
sync 1280x720 2 sync
popup 760x800 4 popup
hook 704x996 2 hook-v
library 600x860 2 library-v
search 600x860 2 search-v
paged 600x860 2 paged-v
webtoon 560x996 2 webtoon-v
themes 600x860 2 themes-v
keys 600x860 2 keys-v
sync 600x860 2 sync-v
E

cd "$here"
./music.sh "$track"
cp "$repo"/window/fonts/Inter-{Medium,SemiBold,Bold}.ttf assets/fonts/

# render <composition> <out> <wav> <crf> <popup frames>: each cut is its own HyperFrames project. The web encode takes the sound from
# the wav, so it is encoded once. The popup's dim text gets twice the bits.
render() {
  local p=renders/$1
  rm -rf "$p"; mkdir -p "$p" renders/tmp
  cp "$1.html" "$p/index.html"; cp -r reel.css reel.js assets "$p/"; cp -rl footage "$p/"
  TMPDIR=$here/renders/tmp npx hyperframes render "$p" -o "renders/$1.mp4" -f 60 -q delivery --crf 10 \
    --video-frame-format png --frames-cache-dir off > "renders/$1.log" 2>&1 || { tail -20 "renders/$1.log" >&2; return 1; }
  ffmpeg -hide_banner -v error -y -i "renders/$1.mp4" -i "$3" -map 0:v:0 -map 1:a:0 \
    -c:v libx264 -preset slower -crf "$4" -x264-params "zones=$5,b=2" -pix_fmt yuv420p -profile:v high -g 120 \
    -color_primaries bt709 -color_trc bt709 -colorspace bt709 \
    -c:a aac -b:a 192k -ar 48000 -movflags +faststart "$2"
}
img=$repo/site/img
render index "$img/trailer.mp4" assets/music.wav 23.5 2259,2399
render vertical "$img/trailer-vertical.mp4" assets/music-vertical.wav 21.5 1412,1552

# The posters: a frame of the hook.
ffmpeg -hide_banner -v error -y -ss 1.7 -i renders/index.mp4 -frames:v 1 -vf scale=in_color_matrix=bt709,format=rgb24 renders/poster.png
magick renders/poster.png -quality 86 "$img/trailer-poster.webp"
magick renders/poster.png -fill '#111216' -stroke '#F4F4F6' -strokewidth 6 -draw 'circle 960,540 960,433' \
  -stroke none -fill '#F4F4F6' -draw 'polygon 926,482 926,598 1024,540' -quality 86 "$img/trailer-readme.webp"
ls -la "$img"/trailer*
