#!/usr/bin/env bash
# Every screen and overlay of the window redesign (.claude/ui/redesign/SPEC.md), at 1440x900 and 1000x700.
#   shots.sh seed                      build the shots' library once: 245 manga with drawn covers, in $SHOTS/seed
#   shots.sh capture <dir> [group...]  capture every group (or those named) of this checkout's window into <dir>/<size>/,
#                                      and write <dir>/manifest.json (every group only)
#   shots.sh compare <dir> <dir>       pixel by pixel; exits 1 when a shot differs or is missing, unless it is marked volatile
# The states live in ../shots/shots.js. Each group and size runs in its own window on its own scratch core, from a
# fresh copy of the seed, on a clock that starts at $NOW: two captures of the same code compare equal.
# The mock sources serve files from the seed, and core's proxy is a closed port, so nothing leaves the machine.
# MIHARCHY_SHOTS_DIR: where the seed lives (default ~/.cache/miharchy-redesign). Delete its seed/ after a change to ../shots/seed.py
# or ShotSources.java.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); parts=$here/../shots
SHOTS=${MIHARCHY_SHOTS_DIR:-$HOME/.cache/miharchy-redesign}
SEED=$SHOTS/seed
# One fixed path, whatever the checkout or $TMPDIR: Settings and Restore draw it.
RUNS=/tmp/miharchy-verify/shots
SIZES="1440x900 1000x700"
GROUPS_ALL="library manga browse lists settings reader themed empty down"
NOW=1798632020 # 2026-12-30 12:00:20 UTC
REPO_PORT=45917

export TZ=UTC LC_ALL=en_US.UTF-8 MIHARCHY_SHOTS=$SEED/fixture
export JAVA_OPTS="-Djavax.net.ssl.trustStore=$SEED/trust.p12 -Djavax.net.ssl.trustStorePassword=secret -Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=9 -Dhttp.proxyHost=127.0.0.1 -Dhttp.proxyPort=9"
clock() { export SHOT_CLOCK_OFFSET=$((NOW - $(date +%s))); }
core() { CORE_PRELOAD=$SEED/clock.so "$here/core.sh" "$@"; }

# An extension jar of the mock sources, installed and signed with the shots' key: extension <pkg> <name> <class>
extension() {
  local jar=$1-1.jar manifest=$work/manifest
  mkdir -p "$manifest"
  printf '<manifest package="%s"><meta-data android:name="tachiyomi.extension.class" android:value="miharchy.shots.%s"/></manifest>' "$1" "$3" > "$manifest/AndroidManifest.xml"
  (cd "$work" && jar cfM "$jar" -C manifest AndroidManifest.xml -C classes . && jarsigner -keystore k.p12 -storepass secret "$jar" k > /dev/null)
  mv "$work/$jar" "$RUN/core/data/extensions/"
  jq -n --arg p "$1" --arg n "$2" --arg k "$key" --arg i "$index" --arg j "$jar" \
    '{pkgName:$p,name:$n,lang:($p|split(".")[-2]),versionName:"1.4.1",versionCode:1,contentWarning:"SAFE",iconUrl:"",indexUrl:$i,signingKey:$k,jar:$j}' > "$RUN/core/data/extensions/$1.json"
}

seed() {
  [ -f "$SEED/seed.json" ] && { echo "seed ready: $(jq -c 'del(.ids)' "$SEED/seed.json")"; return; }
  rm -rf "$SEED"; mkdir -p "$SEED/repo"
  export MIHARCHY_VERIFY_DIR=$SHOTS/run # beside the seed: the covers and pages are hard links
  "$here/core.sh" wipe > /dev/null; source "$here/env.sh"
  cc -shared -fPIC -O2 -o "$SEED/clock.so" "$parts/clock.c" -ldl
  work=$(mktemp -d); trap 'rm -rf "$work"; core stop > /dev/null' EXIT
  clock
  # Dated by the shots' clock, or core would find the certificate not yet valid.
  LD_PRELOAD=$SEED/clock.so openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 \
    -keyout "$SEED/repo/key.pem" -out "$SEED/repo/cert.pem" 2> /dev/null
  keytool -importcert -noprompt -alias shots -file "$SEED/repo/cert.pem" -keystore "$SEED/trust.p12" -storetype PKCS12 -storepass secret 2> /dev/null
  core start; core stop > /dev/null
  python3 -B "$parts/seed.py" "$RUN/core/data" "$SEED/fixture" "$NOW" > "$work/seed.json"

  local lib=$REPO/core/server/build/install/miharchy-core/lib
  javac -proc:none -cp "$lib/*" -d "$work/classes" "$parts/ShotSources.java"
  (cd "$work" && keytool -genkeypair -keystore k.p12 -storetype PKCS12 -storepass secret -alias k -keyalg RSA -dname CN=shots -validity 3650 2> /dev/null)
  key=$(keytool -exportcert -keystore "$work/k.p12" -storepass secret -alias k 2> /dev/null | sha256sum | cut -c1-64)
  index=https://127.0.0.1:$REPO_PORT/index.json
  mkdir -p "$RUN/core/data/extensions"
  extension miharchy.shots.en.lantern "Paper Lantern" ShotSources
  extension miharchy.shots.en.tin "Tin Theater" 'ShotSources$TinTheater'
  sqlite3 "$RUN/core/data/core.db" "INSERT INTO extension_store VALUES ('$index', 'Shots', '', '$key', '', NULL, 0, NULL)"
  jq -n --arg k "$key" --arg at "https://127.0.0.1:$REPO_PORT" '
    def offer(p; n; v; c; w): {packageName:p,name:n,versionName:v,versionCode:c,contentWarning:("CONTENT_WARNING_"+w),resources:{jarUrl:($at+"/none.jar")}};
    {name:"Shots",signingKey:$k,extensionList:{extensions:[
      offer("miharchy.shots.en.lantern";"Paper Lantern";"1.4.1";"1";"SAFE"), offer("miharchy.shots.en.tin";"Tin Theater";"1.4.2";"2";"SAFE"),
      offer("miharchy.shots.en.copper";"Copper Reader";"1.4.7";"7";"SAFE"), offer("miharchy.shots.en.meadow";"Meadow Press";"1.4.3";"3";"MIXED"),
      offer("miharchy.shots.es.faro";"Faro";"1.4.12";"12";"SAFE"), offer("miharchy.shots.all.tideline";"Tideline";"1.4.20";"20";"SAFE")]}}' > "$SEED/repo/index.json"

  cp "$RUN/core/data/core.db" "$work/pristine.db"
  repo_up; core start
  # Two phone backups: the library as it is, then one that lost 60 manga, which a sync holds.
  mkdir "$work/a" "$work/b"
  core api backup.export "{\"folder\":\"$work/a\"}" > /dev/null
  core api manga.update "$(sqlite3 "$RUN/core/data/core.db" "SELECT json_object('ids', json_group_array(id), 'inLibrary', json('false')) FROM (SELECT id FROM manga LIMIT 60)")" > /dev/null
  core api backup.export "{\"folder\":\"$work/b\"}" > /dev/null
  core stop > /dev/null
  rm -f "$RUN/core/data/"core.db*; cp "$work/pristine.db" "$RUN/core/data/core.db"
  mkdir "$SEED/phone"; mv "$work"/a/*.tachibk "$SEED/phone/phone_2026-12-28_09-00.tachibk"; mv "$work"/b/*.tachibk "$SEED/phone/phone_2026-12-29_09-00.tachibk"
  mv "$RUN/core/data" "$SEED/data"; mv "$work/seed.json" "$SEED/seed.json"
  echo "seeded: $(jq -c 'del(.ids)' "$SEED/seed.json")"
}

# The shots' extension repo, over https on 127.0.0.1, until this script ends.
repo_up() {
  python3 - "$SEED/repo" "$REPO_PORT" <<'PY' &
import functools, http.server, ssl, sys
class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
server = http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[2])), functools.partial(Quiet, directory=sys.argv[1]))
tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
tls.load_cert_chain(sys.argv[1] + "/cert.pem", sys.argv[1] + "/key.pem")
server.socket = tls.wrap_socket(server.socket, server_side=True)
server.serve_forever()
PY
  repo=$!
  trap 'kill $repo 2> /dev/null; rm -rf "${work:-/nonexistent}"; [ -z "${work:-}" ] || core stop > /dev/null' EXIT
}

# Commands a view would run on the real machine: Setup's probes, a browser, the clipboard, notifications.
stubs() {
  mkdir -p "$1"
  printf '#!/bin/sh\nexit 1\n' > "$1/stub"; chmod +x "$1/stub"
  for c in systemctl docker hyprctl syncthing pkg-config cmake javac qrencode; do ln -sf stub "$1/$c"; done
  printf '#!/bin/sh\nexit 0\n' > "$1/quiet"; chmod +x "$1/quiet"
  for c in xdg-open wl-copy notify-send omarchy; do ln -sf quiet "$1/$c"; done
  printf '#!/bin/sh\necho "openjdk version \\"21\\"" >&2\n' > "$1/java"; chmod +x "$1/java"
}

one() { # <dir> <size> <group>
  local dir=$1 size=$2 group=$3
  export MIHARCHY_VERIFY_DIR=$RUNS/$size-$group SHOT_GROUP=$group SHOT_EVIDENCE=$RUNS/$size-$group/evidence
  "$here/core.sh" stop > /dev/null; rm -rf "$MIHARCHY_VERIFY_DIR"; mkdir -p "$SHOT_EVIDENCE" "$MIHARCHY_VERIFY_DIR/core" "$MIHARCHY_VERIFY_DIR/home/Phone"
  local home=$MIHARCHY_VERIFY_DIR/home
  if [ "$group" != empty ] && [ "$group" != down ]; then
    cp -a "$SEED/data" "$MIHARCHY_VERIFY_DIR/core/data"
    # In file order: the sync reads the newest.
    cp "$SEED/phone/phone_2026-12-28_09-00.tachibk" "$home/Phone/"; cp "$SEED/phone/phone_2026-12-29_09-00.tachibk" "$home/"
    sqlite3 "$MIHARCHY_VERIFY_DIR/core/data/core.db" "INSERT INTO metas VALUES ('global', 0, 'miharchy.syncFolder', '$home/Phone')"
  fi
  if [ "$group" = themed ]; then
    sqlite3 "$MIHARCHY_VERIFY_DIR/core/data/core.db" "INSERT INTO metas VALUES ('global', 0, 'miharchy.followOmarchyTheme', 'true')"
    mkdir -p "$home/.local/state/omarchy/current/theme"
    printf '%s = "%s"\n' background '#1a1b26' foreground '#a9b1d6' accent '#7aa2f7' muted '#414868' red '#f7768e' color2 '#9ece6a' color3 '#e0af68' > "$home/.local/state/omarchy/current/theme/colors.toml"
    printf '[menu]\nbackground = "#24283b"\nborder = "#7aa2f7"\n' > "$home/.local/state/omarchy/current/theme/shell.toml"
  fi
  clock
  core start > /dev/null
  [ "$group" != down ] || core stop > /dev/null
  stubs "$MIHARCHY_VERIFY_DIR/bin"
  # Gray text: Qt picks subpixel antialiasing by how it batches a frame, so one state would come out both ways.
  SHOT_IDS=$(jq -c .ids "$SEED/seed.json") QSG_DISTANCEFIELD_ANTIALIASING=gray PATH=$MIHARCHY_VERIFY_DIR/bin:$PATH \
    LD_PRELOAD=$SEED/clock.so "$here/drive.sh" "$parts/shots.js" 150 "$size" > "$MIHARCHY_VERIFY_DIR/drive.out" 2>&1 || echo "drive.sh exited $?" >> "$MIHARCHY_VERIFY_DIR/drive.out"
  core stop > /dev/null
  mkdir -p "$dir/$size"
  for f in "$SHOT_EVIDENCE"/*.png; do [ -f "$f" ] && mv "$f" "$dir/$size/"; done
  local bad; bad=$(grep -E 'step-error|miharchy: refused|TypeError|ReferenceError|is not a type' "$MIHARCHY_VERIFY_DIR/window.log" | sort -u || true)
  [ -z "$bad" ] || printf '%s\n' "$bad" | sed "s/^/$size $group: /" >&2
  grep -q '^finished' "$SHOT_EVIDENCE/drive.log" || { echo "$size $group: the window stopped before its last shot" >&2; return 1; }
  [ -z "$bad" ]
}

manifest() { # <dir>
  python3 - "$1" "$RUNS" "$SEED/seed.json" "$(git -C "$here" rev-parse HEAD)" "$SIZES" "$GROUPS_ALL" <<'PY'
import collections, hashlib, json, os, struct, sys
out, runs, seed, rev, sizes, groups = sys.argv[1:]
shots, problems, apis = [], [], set()
for size in sizes.split():
    want = tuple(map(int, size.split("x")))
    for group in groups.split():
        for line in open(f"{runs}/{size}-{group}/evidence/drive.log"):
            kind, _, value = line.strip().partition(" ")
            if kind == "graphics":
                g = json.loads(value)
                apis.add("software" if g["api"] == g["software"] else f"rhi api {g['api']}")
            if kind != "shot":
                continue
            s = json.loads(value)
            path = f"{size}/{s['name']}.png"
            if not os.path.exists(f"{out}/{path}"):
                problems.append(f"{path} was not written")
                continue
            data = open(f"{out}/{path}", "rb").read()
            got = struct.unpack(">II", data[16:24])
            if got != want:
                problems.append(f"{path} is {got[0]}x{got[1]}")
            shots.append({"file": path, "size": size, **s, "sha256": hashlib.sha256(data).hexdigest()})
same = collections.defaultdict(list)
for s in shots:
    same[s["sha256"]].append(s["file"])
problems += [f"the same picture: {', '.join(f)}" for f in same.values() if len(f) > 1]
names = [{s["name"] for s in shots if s["size"] == size} for size in sizes.split()]
problems += [f"{n} is missing at one size" for n in set.union(*names) ^ set.intersection(*names)]
if "software" in apis:
    problems.append("a window drew with the software renderer")
json.dump({"window": rev, "graphics": sorted(apis), "seed": {k: v for k, v in json.load(open(seed)).items() if k != "ids"}, "count": len(shots), "shots": shots}, open(f"{out}/manifest.json", "w"), indent=1)
print(f"{len(shots)} shots, {len(names[0])} states at each size, {', '.join(sorted(apis))}: {out}/manifest.json")
for p in problems:
    print("PROBLEM", p)
sys.exit(bool(problems))
PY
}

capture() {
  local dir; mkdir -p "$1"; dir=$(cd "$1" && pwd); shift
  (seed) > /dev/null
  local groups=${*:-$GROUPS_ALL}
  # /tmp is everyone's: a folder another user made there first could steer what this deletes and runs.
  local d; for d in "$(dirname "$RUNS")" "$RUNS"; do
    mkdir -m 700 "$d" 2> /dev/null || true
    [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ] && [ -z "$(find "$d" -maxdepth 0 -perm /022)" ] || { echo "$d is not a folder only you can write" >&2; exit 1; }
  done
  exec 8> "$RUNS/.lock"; flock 8
  [ -n "$*" ] || rm -f "$dir"/{1440x900,1000x700}/*.png "$dir/manifest.json"
  # One build before the windows start, not one per window.
  MIHARCHY_VERIFY_DIR=$RUNS/build core start > /dev/null 8>&-; MIHARCHY_VERIFY_DIR=$RUNS/build core wipe > /dev/null
  repo_up
  local failed=0
  for size in $SIZES; do for g in $groups; do echo "$size $g"; done; done | xargs -P 6 -L 1 "$here/shots.sh" one "$dir" 8>&- || failed=1
  [ -n "$*" ] || manifest "$dir" || failed=1
  return $failed
}

# Text is antialiased from a glyph atlas whose layout varies by run, which moves edge pixels by one level of 255: up to
# 683 of them a shot, measured. More than NOISE such pixels is a color that changed; one pixel off by more always counts.
compare() { # <dir> <dir>
  python3 - "$@" <<'PY'
import json, os, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageChops
a, b = sys.argv[1:]
NOISE = 2000
shots = json.load(open(f"{a}/manifest.json"))["shots"]
def differ(shot):
    if not os.path.exists(f"{b}/{shot['file']}"):
        return "missing"
    one, two = (Image.open(f"{d}/{shot['file']}").convert("RGB") for d in (a, b))
    if one.size != two.size:
        return f"{one.size} and {two.size}"
    # Each pixel's largest channel difference.
    red, green, blue = ImageChops.difference(one, two).split()
    off = ImageChops.lighter(ImageChops.lighter(red, green), blue)
    box = off.point(lambda v: 255 if v > 1 else 0).getbbox()
    if box:
        return f"differs in {box[0]},{box[1]} to {box[2]},{box[3]}"
    slight = off.histogram()[1]
    return slight > NOISE and f"differs by one level in {slight} pixels"
with ThreadPoolExecutor(8) as pool:
    found = list(zip(shots, pool.map(differ, shots)))
bad = 0
for shot, what in found:
    if what:
        bad += not shot["volatile"]
        print(shot["file"], what, f"(volatile: {shot['volatile']})" if shot["volatile"] else "")
print(f"{sum(not w for _, w in found)} of {len(shots)} shots are equal, {bad} differ that should not")
sys.exit(bool(bad) or not shots)
PY
}

case ${1:-} in
  seed|compare) "$@" ;;
  capture) shift; capture "${@:?capture <dir>}" ;;
  one) shift; one "$@" ;;   # one window, for xargs above
  *) sed -n 2,11p "$0"; exit 1 ;;
esac
