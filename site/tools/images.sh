#!/usr/bin/env bash
# images.sh: convert the 10 showcase captures in $RUN/evidence into site/img/*.webp
# and copy the logo into site/. Leaves trailer files untouched.
# The bar-popup crop fits mark/harness.qml's 760x800 window at QT_SCALE_FACTOR=2 (mark.sh).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/../../.claude/skills/verify-miharchy/scripts/env.sh"
site=$REPO/site
# steps/card.js saves the reading card with S, at its native 2400x1350, into the run home.
card=$(ls -t "$RUN"/home/Pictures/Miharchy/reading-card-*.png 2>/dev/null | head -1 || true)
[ -n "$card" ] && cp "$card" "$EVIDENCE/reading-card.png"
for f in s1-library s2-manga s3-reader-paged s4-reader-settings s5-reader-webtoon s6-updates s7-browse s8-library-omarchy reading-card mark-popup; do
  [ -f "$EVIDENCE/$f.png" ] || { echo "missing $EVIDENCE/$f.png" >&2; exit 1; }
done
mkdir -p "$site/img"
magick "$EVIDENCE/s1-library.png" -quality 84 "$site/img/library.webp"
magick "$EVIDENCE/s2-manga.png" -quality 84 "$site/img/manga.webp"
magick "$EVIDENCE/s3-reader-paged.png" -quality 84 "$site/img/reader-paged.webp"
magick "$EVIDENCE/s4-reader-settings.png" -quality 84 "$site/img/reader-settings.webp"
magick "$EVIDENCE/s5-reader-webtoon.png" -quality 84 "$site/img/reader-webtoon.webp"
magick "$EVIDENCE/s6-updates.png" -quality 84 "$site/img/updates.webp"
magick "$EVIDENCE/s7-browse.png" -quality 84 "$site/img/browse.webp"
magick "$EVIDENCE/s8-library-omarchy.png" -quality 84 "$site/img/library-omarchy.webp"
magick "$EVIDENCE/reading-card.png" -quality 88 "$site/img/reading-card.webp"
magick "$EVIDENCE/mark-popup.png" -crop 1520x1600+0+0 +repage -quality 88 "$site/img/bar-popup.webp"
cp "$REPO/icons/miharchy.svg" "$site/miharchy.svg"
ls -la "$site/img"
