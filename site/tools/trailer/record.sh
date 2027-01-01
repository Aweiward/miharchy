#!/usr/bin/env bash
# record.sh <take> <WxH> [scale] [name]: films takes/<take>.js, the real window offscreen, into footage/<name>.mp4 at
# 60 fps. A "// core <route> <json>" line in the take is sent to core before the window starts ("// core-v": in the
# tall window of the vertical cut, a name that ends in -v).
# Each take gets its own copy of the seeded scratch core (build.sh), so takes run side by side and start the same.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tools=$(dirname "$here")
take=$1 size=$2 scale=${3:-2} name=${4:-$1}
v=; [[ $name = *-v ]] && v=1
base=${MIHARCHY_VERIFY_DIR:?set MIHARCHY_VERIFY_DIR}
export MIHARCHY_SHOWCASE_ASSETS=$base/assets MIHARCHY_VERIFY_DIR=$base/takes/$name
source "$tools/../../.claude/skills/verify-miharchy/scripts/env.sh"
S=$REPO/.claude/skills/verify-miharchy/scripts
bash "$tools/halt" > /dev/null
rm -rf "$RUN"; mkdir -p "$RUN/evidence" "$here/footage"
cp -r --reflink=auto "$base/seeded" "$RUN/core"; cp -r "$base/folder" "$RUN/"
cp -r "$base/home" "$RUN/"
bash "$tools/start-at" 0 > /dev/null
trap 'bash "$tools/halt" > /dev/null' EXIT
[ "$take" = popup ] || sed -n "s|^// core \([a-z.]*\) |\1 |p${v:+;s|^// core-v \([a-z.]*\) |\1 |p}" "$here/takes/$take.js" | while read -r route body; do "$S/core.sh" api "$route" "${body//@RUN@/$RUN}" > /dev/null; done
export QT_SCALE_FACTOR=$scale QSG_RENDER_LOOP=basic QML_IMPORT_PATH=$base/recorder/qml MIHARCHY_NATIVE_PAGES=0 TAKE_OUT=$here/footage/$name.mp4
if [ "$take" = popup ]; then
  # The real plugin/Mark.qml in the stand-in bar of ../mark.sh, which this lays out the same way.
  shell=${OMARCHY_PATH:-$HOME/.local/share/omarchy}/shell root=$RUN/mark/root clone=$RUN/mark/clone
  mkdir -p "$root" "$clone" "$RUN/bin"
  cp -r "$shell/Commons" "$shell/Ui" "$root/"; cp "$tools/mark/KeyboardPanel.qml" "$root/Ui/"
  cp -r "$REPO/plugin" "$REPO/window" "$REPO/icons" "$clone/"
  { printf 'import QtTest\nimport MiharchyRecorder\n'; sed '/^  Timer {/,$d' "$tools/mark/harness.qml"; cat "$here/takes/popup.qml.part"; } > "$root/shell.qml"
  printf '#!/bin/sh\n' > "$RUN/bin/notify-send"; chmod +x "$RUN/bin/notify-send"
  PATH=$RUN/bin:$PATH MIHARCHY_CORE_DATA=$RUN/core/data CLONE=$clone window_env timeout 60 quickshell -p "$root" > "$RUN/window.log" 2>&1
else
  { echo "[[0, function() {"; cat "$here/takes/lib.js" "$here/takes/$take.js"; echo "rec.attach(keyRoot, 60) }]]"; } > "$RUN/steps.js"
  "$S/drive.sh" "$RUN/steps.js" 240 "$size"
fi
! grep -q 'step-error\|TypeError\|ReferenceError\|is not a type' "$RUN/window.log" || { echo "$name: see $RUN/window.log" >&2; exit 1; }
