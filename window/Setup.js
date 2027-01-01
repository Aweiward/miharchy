.pragma library
.import "Settings.js" as Settings
.import "Capped.js" as Capped

// The setup screen's steps and state. Pure, so tests/setup.test.js pins it;
// SetupView.qml runs the commands built here and feeds their output back.
// Every step detects its own "done" from a fresh check, so setup can run
// any number of times.

var FLARE_URL = "http://127.0.0.1:8191"
var CONTAINER = "miharchy-flaresolverr"
// FlareSolverr v3.5.2, by its multi-arch index digest. Bump it as
// docs/agents/sources.md says.
var FLARE_IMAGE = "ghcr.io/flaresolverr/flaresolverr@sha256:c80ae007ce2ccdcd217a12426e4f039ef763ff90738c808d38810c3e59323767"
// miharchy-core (#385): built from the plugin's core/ and sync/ into
// CORE_DIR under $HOME, which its user unit runs. The shell reloads a plugin
// on any write inside its folder, so nothing builds there.
var CORE_DIR = ".local/share/miharchy/core-app"
var CORE_UNIT_FILE = ".config/systemd/user/miharchy-core.service"
// The native page view (native/): built from a copy of the plugin's native/
// into NATIVE_DIR under $HOME. The launcher puts its module on the window's
// import path (window/native.sh); without it the QML page view draws.
var NATIVE_DIR = ".local/share/miharchy/native"
// Open in WebView's helper (native/webview, #98), built into NATIVE_DIR
// beside the page view; Browse.WEBVIEW_HELPER runs it.
var WEBVIEW_HELPER = NATIVE_DIR + "/miharchy-webview"
// The sync helper's state, which the move hands to core.
var HELPER_STATE = ".local/share/miharchy/sync"
var DESKTOP_FILE = ".local/share/applications/miharchy.desktop"
var BINDINGS_FILE = ".config/hypr/bindings.lua"
var PEEK_KEY = "SUPER + M"
var NEXT_KEY = "SUPER + CTRL + M"
// A bindings.lua line that runs `miharchy peek` or `miharchy peek-next`
// (bindLine quotes the path) and is not a Lua comment.
var HAS_PEEK_KEY = "grep -qsE \"^[[:space:]]*[^[:space:]-].*miharchy'? peek([^-]|$)\""
var HAS_NEXT_KEY = "grep -qsE \"^[[:space:]]*[^[:space:]-].*miharchy'? peek-next\""

// kind "install": Setup installs packages through Omarchy in a terminal the
//                 user sees, after y (ADR 0007); done, Enter checks again.
// kind "run":     Miharchy runs the step after the user confirms with y;
//                 prompt is the question it asks.
// kind "folder":  the user types a path.
// kind "check":   the user acts elsewhere (on the phone); Enter checks again.
// required: the window opens on setup while one of these is not done.
// Build core, run its unit, move a Suwayomi install into it, then stop
// Suwayomi's service (#373). Core syncs, and so does the mark through it
// (#386).
var STEPS = [
  { id: "packages", title: "Packages", kind: "install", required: true },
  { id: "coreBuild", title: "miharchy-core", kind: "run", required: true, prompt: "Build miharchy-core now? It takes a few minutes." },
  { id: "coreService", title: "miharchy-core service", kind: "run", required: true, prompt: "Install and start the miharchy-core user service?" },
  { id: "nativePages", title: "Native page view (optional)", kind: "run", prompt: "Build the native page view now? It takes about a minute." },
  { id: "webview", title: "WebView login (optional)", kind: "run", prompt: "Build the WebView login helper now? It takes about a minute." },
  { id: "move", title: "Move from Suwayomi (optional)", kind: "run", prompt: "Copy the library, extensions and downloads from Suwayomi into miharchy-core, and replace core's settings and preferences with Suwayomi's? Suwayomi stays as it is." },
  { id: "suwayomiOff", title: "Stop Suwayomi (optional)", kind: "run", prompt: "Stop and disable Suwayomi's miharchy-server service? Its package and data stay." },
  { id: "flaresolverr", title: "FlareSolverr (optional)", kind: "run", prompt: "Start the FlareSolverr container and turn it on in miharchy-core?" },
  { id: "syncFolder", title: "Sync folder", kind: "folder" },
  { id: "phoneBackups", title: "Phone backups", kind: "check" },
  { id: "launcher", title: "App launcher entry", kind: "run", prompt: "Add Miharchy to the app launcher?" },
  { id: "peekKey", title: "Peek key", kind: "run", prompt: "Add the peek keys missing from your Hyprland bindings: " + PEEK_KEY + " shows and hides a peek, " + NEXT_KEY + " moves it to the next manga?" }
]

// The steps this window shows.
function steps(s) {
  return STEPS
}

// sha256 over the plugin's core/ and sync/, build output pruned at any
// depth (core/server/build too).
var CORE_FINGERPRINT = "corefingerprint() { (cd \"$1\" && find core sync -type d \\( -name build -o -name .gradle -o -name .kotlin \\) -prune -o -type f -print | LC_ALL=C sort | xargs -d '\\n' sha256sum | sha256sum | cut -c1-64); }"

// sha256 over the plugin's native/ minus its demo, tests and the WebView
// helper, and the Qt it builds against: the module refuses to load on
// another Qt.
var NATIVE_FINGERPRINT = "nativefingerprint() { (cd \"$1\" && find native \\( -path native/demo -o -path native/tests -o -path native/webview \\) -prune -o -type f -print | LC_ALL=C sort | xargs -d '\\n' sha256sum; pkg-config --modversion Qt6Core 2>/dev/null) | sha256sum | cut -c1-64; }"

// sha256 over the plugin's native/webview and the Qt it links.
var WEBVIEW_FINGERPRINT = "webviewfingerprint() { (cd \"$1\" && find native/webview -type f -print | LC_ALL=C sort | xargs -d '\\n' sha256sum; pkg-config --modversion Qt6Core 2>/dev/null) | sha256sum | cut -c1-64; }"

// The Arch packages the native build needs that this machine lacks, by the
// tool or library each gives.
var NATIVE_MISSING = [
  "nativemissing() {",
  "  command -v cmake >/dev/null || printf 'cmake '",
  "  command -v make >/dev/null || printf 'make '",
  "  command -v c++ >/dev/null || printf 'gcc '",
  "  command -v pkg-config >/dev/null || printf 'pkgconf '",
  "  pkg-config --exists libturbojpeg 2>/dev/null || printf 'libjpeg-turbo '",
  "  pkg-config --exists libpng 2>/dev/null || printf 'libpng '",
  "}"
].join("\n")

// $1 is the server.json path (a Suwayomi install to move), $3
// desktopEntry(), $6 the plugin's folder and $7 core.json; $2, $4 and $5
// are unused.
// Each line prints one fact; parseProbe reads them.
var PROBE = [
  "echo \"java $(java -version 2>&1 | head -n 1)\"",
  "test -e /usr/lib/qt6/qml/QtWebSockets/qmldir && echo websockets",
  "test -s \"$1\" && echo config",
  "echo \"unit $(systemctl --user is-enabled miharchy-server 2>/dev/null) $(systemctl --user is-active miharchy-server 2>/dev/null)\"",
  "command -v docker >/dev/null && echo \"docker $(docker inspect -f '{{.State.Running}}' " + CONTAINER + " 2>/dev/null)\"",
  "command -v javac >/dev/null && echo javac",
  "printf '%s' \"$3\" | cmp -s - \"$HOME/" + DESKTOP_FILE + "\" && echo launcher",
  HAS_PEEK_KEY + " \"$HOME/" + BINDINGS_FILE + "\" && echo peekKey",
  HAS_NEXT_KEY + " \"$HOME/" + BINDINGS_FILE + "\" && echo nextKey",
  CORE_FINGERPRINT,
  NATIVE_FINGERPRINT,
  NATIVE_MISSING,
  WEBVIEW_FINGERPRINT,
  "pkg-config --exists Qt6WebEngineWidgets 2>/dev/null && echo webengine",
  "pkg-config --exists Qt6WebChannel 2>/dev/null && echo webchannel",
  "[ -n \"$6\" ] && {",
  "  echo \"coreSource $(corefingerprint \"$6\")\"",
  "  echo \"coreInstalled $(test -x \"$HOME/" + CORE_DIR + "/bin/miharchy-core\" && cat \"$HOME/" + CORE_DIR + "/source.sha256\")\"",
  "  echo \"coreUnit $(systemctl --user is-enabled miharchy-core 2>/dev/null) $(systemctl --user is-active miharchy-core 2>/dev/null)\"",
  "  cmp -s \"$6/core/server/miharchy-core.service\" \"$HOME/" + CORE_UNIT_FILE + "\" && echo coreUnitCurrent",
  "  test -s \"$7\" && echo coreConfig",
  "  echo \"nativeSource $(nativefingerprint \"$6\")\"",
  "  echo \"nativeInstalled $(test -f \"$HOME/" + NATIVE_DIR + "/qml/MiharchyNative/qmldir\" && cat \"$HOME/" + NATIVE_DIR + "/source.sha256\")\"",
  "  echo \"nativeMissing $(nativemissing)\"",
  "  echo \"webviewSource $(webviewfingerprint \"$6\")\"",
  "  echo \"webviewInstalled $(test -x \"$HOME/" + WEBVIEW_HELPER + "\" && cat \"$HOME/" + NATIVE_DIR + "/webview.sha256\")\"",
  "}",
  "true"
].join("\n")

// $1 is bindLine() for the peek key, $2 for the next key. A bind the user
// already has, on any key, stays as it is; a taken key, binds hyprctl
// cannot list or a missing file leave that line to paste.
var PEEK_SCRIPT = [
  "file=$HOME/" + BINDINGS_FILE,
  "binds=$(hyprctl binds -j 2>/dev/null) || binds=",
  "code=0",
  // $1 the bind's key, $2 its modmask, $3 its line.
  "add() {",
  "  if ! test -f \"$file\"; then echo \"There is no $file. Add this line to your Hyprland bindings: $3\"; code=1",
  "  elif [ -z \"$binds\" ]; then echo \"Hyprland did not list its binds. Add this line to $file with a free key: $3\"; code=1",
  "  elif printf '%s' \"$binds\" | jq -e --argjson m \"$2\" '.[] | select(.modmask == $m and (.key | ascii_upcase) == \"M\")' >/dev/null; then echo \"$1 is taken. Add this line to $file with a free key: $3\"; code=1",
  "  else printf '\\n%s\\n' \"$3\" >> \"$file\" && echo \"Added $1 to $file.\"",
  "  fi",
  "}",
  HAS_PEEK_KEY + " \"$file\" && echo \"$file already has a peek key.\" || add \"" + PEEK_KEY + "\" 64 \"$1\"",
  HAS_NEXT_KEY + " \"$file\" && echo \"$file already has a next key.\" || add \"" + NEXT_KEY + "\" 68 \"$2\"",
  "exit $code"
].join("\n")

// swapin DIR puts the finished DIR.new in place of DIR without a moment where
// neither exists: DIR goes aside to DIR.prev, DIR.new takes its name (a rename
// on one filesystem), and DIR.prev goes once the new one is in. A failed rename
// puts DIR.prev back and fails, so the install that worked still works. A run
// killed between the renames leaves DIR.prev alone; recover DIR, which each
// script calls first, before it deletes or reads anything, puts it back.
var SWAPIN = [
  "recover() { [ -e \"$1\" ] || [ ! -e \"$1.prev\" ] || mv \"$1.prev\" \"$1\"; }",
  "swapin() {",
  "  if [ -e \"$1\" ]; then rm -rf \"$1.prev\" || return; mv \"$1\" \"$1.prev\" || return; fi",
  "  if ! mv \"$1.new\" \"$1\"; then",
  "    [ ! -e \"$1.prev\" ] || mv \"$1.prev\" \"$1\" || echo \"Could not put $1.prev back as $1. Move it back by hand.\" >&2",
  "    return 1",
  "  fi",
  "  rm -rf \"$1.prev\"",
  "}"
].join("\n")

// $1 is the plugin's folder. Builds a copy of core/ and sync/ (core's
// build includes ../sync): Gradle writes build/, .gradle/ and .kotlin/
// into the folder it builds. Then it restarts a running core so it runs
// the new build.
var CORE_BUILD_SCRIPT = [
  CORE_FINGERPRINT,
  SWAPIN,
  "work=$HOME/.local/share/miharchy/core-src",
  "app=$HOME/" + CORE_DIR,
  "recover \"$app\" || exit",
  "rm -rf \"$work\" \"$app.new\" && mkdir -p \"$work\" || exit",
  "tar -C \"$1\" --exclude=build --exclude=.gradle --exclude=.kotlin -cf - core sync | tar -C \"$work\" -xf - || exit",
  "cd \"$work/core\" && sh ./gradlew --no-daemon --console=plain :server:installDist || exit",
  "cp -r server/build/install/miharchy-core \"$app.new\" && corefingerprint \"$work\" > \"$app.new/source.sha256\" || exit",
  "swapin \"$app\" || exit",
  "systemctl --user try-restart miharchy-core.service",
  "echo \"Installed miharchy-core in $app.\""
].join("\n")

// $1 is the plugin's folder. Builds a copy of native/ outside it, then swaps
// the module in whole: a window that opens mid-build finds the old one or none.
var NATIVE_BUILD_SCRIPT = [
  NATIVE_FINGERPRINT,
  SWAPIN,
  "work=$HOME/.local/share/miharchy/native-src",
  "app=$HOME/" + NATIVE_DIR,
  "recover \"$app\" || exit",
  "rm -rf \"$work\" \"$app.new\" && mkdir -p \"$work\" || exit",
  "tar -C \"$1\" -cf - native | tar -C \"$work\" -xf - || exit",
  "cmake -S \"$work/native\" -B \"$work/build\" -DCMAKE_BUILD_TYPE=Release || exit",
  "cmake --build \"$work/build\" --parallel || exit",
  "mkdir -p \"$app.new\" && cp -r \"$work/build/qml\" \"$app.new/\" && nativefingerprint \"$work\" > \"$app.new/source.sha256\" || exit",
  // The WebView helper and whatever else sits in the folder besides this
  // build's own qml/ and source.sha256 moves over.
  "for f in \"$app\"/* \"$app\"/.[!.]* \"$app\"/..?*; do [ -e \"$f\" ] || [ -L \"$f\" ] || continue; case ${f##*/} in qml|source.sha256) ;; *) cp -pR \"$f\" \"$app.new/\" || exit ;; esac; done",
  "swapin \"$app\" && rm -rf \"$work\" || exit",
  "echo \"Installed the native page view in $app. A window opened from now on draws its pages with it.\""
].join("\n")

// $1 is the plugin's folder. Builds a copy of native/webview outside it and
// moves the helper into NATIVE_DIR, so Open in WebView finds the old one or
// the new one, never half of one.
var WEBVIEW_BUILD_SCRIPT = [
  WEBVIEW_FINGERPRINT,
  "work=$HOME/.local/share/miharchy/webview-src",
  "app=$HOME/" + NATIVE_DIR,
  "rm -rf \"$work\" && mkdir -p \"$work\" \"$app\" || exit",
  "tar -C \"$1\" -cf - native/webview | tar -C \"$work\" -xf - || exit",
  "cmake -S \"$work/native/webview\" -B \"$work/build\" -DCMAKE_BUILD_TYPE=Release || exit",
  "cmake --build \"$work/build\" --parallel || exit",
  "cp \"$work/build/miharchy-webview\" \"$app/miharchy-webview.new\" && mv \"$app/miharchy-webview.new\" \"$app/miharchy-webview\" || exit",
  "webviewfingerprint \"$work\" > \"$app/webview.sha256\" && rm -rf \"$work\" || exit",
  "systemctl --user try-restart miharchy-core.service",
  "echo \"Installed the WebView login helper in $app. Press W on a source in Browse to open it.\""
].join("\n")

// $1 is the plugin's unit, $2 core.json. Core writes core.json on its
// first start, so the step waits for it.
var CORE_UNIT_SCRIPT = [
  "unit=$HOME/" + CORE_UNIT_FILE,
  "changed=no",
  "if ! cmp -s \"$1\" \"$unit\"; then install -D -m 644 \"$1\" \"$unit\" && systemctl --user daemon-reload || exit; changed=yes; fi",
  "systemctl --user enable --now miharchy-core.service || exit",
  "[ $changed = yes ] && systemctl --user restart miharchy-core.service",
  "for i in $(seq 60); do test -s \"$2\" && echo \"miharchy-core is running; it wrote $2.\" && exit 0; sleep 1; done",
  "echo \"miharchy-core did not write $2 within 60 s. See: journalctl --user -u miharchy-core\"",
  "exit 1"
].join("\n")

// docker start makes a rerun reuse the container; the loop waits for the
// first answer so the step only reports done once FlareSolverr serves.
var FLARE_SCRIPT = [
  "docker start " + CONTAINER + " >/dev/null 2>&1 || docker run -d --name " + CONTAINER + " --restart unless-stopped -p 127.0.0.1:8191:8191 " + FLARE_IMAGE + " || exit",
  "for i in $(seq 60); do curl -fs " + FLARE_URL + " >/dev/null && echo \"FlareSolverr answers on " + FLARE_URL + "\" && exit 0; sleep 1; done",
  "echo \"FlareSolverr did not answer on " + FLARE_URL + " within 60 s.\"",
  "exit 1"
].join("\n")

// A job's argv. The script's output, stderr included, ends with its exit
// status on the last line, because Process gives no order between its exit
// and the end of its output.
function command(script, args) {
  return ["/bin/sh", "-c", "(\n" + script + "\n) 2>&1\nprintf '\\n%s\\n' \"$?\"", "sh"].concat(args || [])
}

// Each job's output cap in bytes and deadline in seconds (Capped.js). The
// core build and FlareSolverr's image download take minutes; the
// terminal launcher returns at once (ADR 0007).
var LIMITS = {
  probe: [65536, 60],
  phones: [65536, 30],
  syncthing: [1048576, 60],
  packages: [65536, 60],
  flaresolverr: [1048576, 1800],
  syncFolder: [16384, 10],
  coreBuild: [4194304, 1800],
  nativePages: [4194304, 900],
  webview: [4194304, 900],
  coreService: [65536, 120],
  suwayomiOff: [16384, 30],
  phoneBackups: [65536, 120],
  peekKey: [65536, 30],
  launcher: [16384, 10]
}

function job(id, script, args) {
  return limit(id, command(script, args))
}

function limit(id, argv) {
  return Capped.command(argv, LIMITS[id][0], LIMITS[id][1])
}

// The launcher entry for the plugin's window/. Exec quotes its path as the
// desktop entry spec says: \ " ` $ escaped, then \ escaped again for the
// key file. A % in the path stays unsupported: GLib, which gtk-launch uses,
// refuses an entry whose program path holds the spec's %% escape.
function desktopEntry(windowDir) {
  var exec = String(windowDir + "/miharchy").replace(/["`$\\]/g, "\\$&").replace(/\\/g, "\\\\")
  return [
    "[Desktop Entry]",
    "Type=Application",
    "Name=Miharchy",
    "Comment=Read manga",
    "Exec=\"" + exec + "\"",
    "Icon=" + windowDir.replace(/\/window$/, "") + "/icons/miharchy.svg",
    "Terminal=false",
    "Categories=Graphics;Viewer;",
    ""
  ].join("\n")
}

// A bindings.lua line that runs the plugin's window/miharchy with arg:
// Omarchy's o.bind runs its command through a shell, so the path is
// single-quoted inside a Lua string.
function bindLine(windowDir, key, label, arg) {
  var cmd = "'" + String(windowDir + "/miharchy").replace(/'/g, "'\\''") + "' " + arg
  return "o.bind(\"" + key + "\", \"" + label + "\", " + JSON.stringify(cmd) + ")"
}

// $1 is the sync folder. Phone backups count only at its top, where the
// sync reads them; an autobackup folder below means Mihon's storage folder
// was shared instead of its autobackup folder.
var PHONE_PROBE = [
  "list=$(find \"$1\" -maxdepth 1 -type f -name '*.tachibk' ! -name 'miharchy-*' -printf '%T@ %f\\n' 2>/dev/null | sort -n)",
  "echo \"phones $(printf '%s' \"$list\" | grep -c .)\"",
  "echo \"newest $(printf '%s\\n' \"$list\" | tail -n 1 | cut -d' ' -f2-)\"",
  "test -d \"$1/autobackup\" && echo autobackup"
].join("\n")

function phoneProbeCommand(folder) {
  return job("phones", PHONE_PROBE, [folder])
}

// The phone check's output -> { count, newest, autobackup }.
function parsePhones(text) {
  var f = { count: 0, newest: "", autobackup: false }
  String(text).split("\n").forEach(function(line) {
    var sp = line.indexOf(" ")
    var key = sp === -1 ? line : line.slice(0, sp)
    var rest = sp === -1 ? "" : line.slice(sp + 1).trim()
    if (key === "phones") f.count = parseInt(rest, 10) || 0
    if (key === "newest") f.newest = rest
    if (key === "autobackup") f.autobackup = true
  })
  return f
}

// Syncthing's own config names its API address and key. Read by the
// phone check's Syncthing part and by the accept, never shown. The key
// reaches curl on stdin, so no process's argv holds it.
var SYNCTHING_API = [
  "cfg=$HOME/.local/state/syncthing/config.xml",
  "[ -f \"$cfg\" ] || cfg=$HOME/.config/syncthing/config.xml",
  "addr=$(awk '/<gui[ >]/{g=1} g&&/<address>/{gsub(/.*<address>|<\\/address>.*/,\"\"); print; exit}' \"$cfg\" 2>/dev/null)",
  "key=$(sed -n 's:.*<apikey>\\(.*\\)</apikey>.*:\\1:p' \"$cfg\" 2>/dev/null | head -n 1)",
  // The key goes only to a loopback address, strictly host:port (a "127.0.0.1:1@host" would name another host), and never through a proxy.
  "if [ -n \"$addr\" ] && ! printf '%s' \"$addr\" | grep -Eq '^(127\\.0\\.0\\.1|localhost|\\[::1\\]):[0-9]+$'; then echo \"Syncthing's address is not on this computer, so Miharchy does not send it the API key. Set its GUI address to 127.0.0.1 in Syncthing's settings.\"; exit 1; fi",
  "api() { printf 'X-API-Key: %s\\n' \"$key\" | curl --noproxy '*' -fsS -m 3 -H @- \"http://$addr/rest/$1\"; }"
].join("\n")

// $1 is the sync folder, $2 where to write the desktop ID as a QR code, or
// empty for none (no runtime folder, Runtime.js).
// Each line prints one fact; parseSyncthing reads them.
var SYNCTHING_PROBE = SYNCTHING_API + "\n" + [
  "[ -f \"$cfg\" ] || exit 0",
  "echo installed",
  "status=$(api system/status 2>/dev/null) || exit 0",
  "echo answering",
  "id=$(printf '%s' \"$status\" | jq -r .myID)",
  "echo \"myID $id\"",
  "want=$(realpath -m \"$1\")",
  "api config/folders | jq -r --arg home \"$HOME\" '.[] | select((.devices | length) > 1) | .path | sub(\"^~\"; $home)' | while IFS= read -r p; do [ \"$(realpath -m \"$p\")\" = \"$want\" ] && echo shared; done | head -n 1",
  "api config/devices | jq -e --arg me \"$id\" 'any(.[]; .deviceID != $me)' >/dev/null && echo knowsPhone",
  "echo \"pendingDevices $(api cluster/pending/devices | jq -c '[to_entries[] | {id: .key, name: .value.name}]')\"",
  "echo \"pendingFolders $(api cluster/pending/folders | jq -c '[to_entries[] | .key as $id | .value.offeredBy | to_entries[] | {id: $id, label: .value.label, device: .key}]')\"",
  "[ -n \"$2\" ] && command -v qrencode >/dev/null && qrencode -o \"$2\" \"$id\" && echo \"qr $2\""
].join("\n")

// $1 the sync folder; $2 and $3 the phone's device id and name, or empty;
// $4, $5, $6 the offered folder's id, label and device, or empty. Syncthing
// adds this desktop to a folder on its own (ensureDevicePresent in its
// lib/config/folderconfiguration.go).
var SYNCTHING_ACCEPT = SYNCTHING_API + "\n" + [
  "post() { printf 'X-API-Key: %s\\n' \"$key\" | curl --noproxy '*' -fsS -m 5 -H @- -H \"Content-Type: application/json\" -X POST -d \"$2\" \"http://$addr/rest/$1\" >/dev/null 2>&1; }",
  "if [ -n \"$2\" ]; then",
  "  post config/devices \"$(jq -nc --arg id \"$2\" --arg name \"$3\" '{deviceID: $id, name: $name}')\" || { echo \"Syncthing did not take the device. Accept it at http://$addr.\"; exit 1; }",
  "  echo \"Syncthing now knows $3.\"",
  "fi",
  "if [ -n \"$4\" ]; then",
  "  post config/folders \"$(jq -nc --arg id \"$4\" --arg label \"$5\" --arg path \"$1\" --arg dev \"$6\" '{id: $id, label: $label, path: $path, type: \"sendreceive\", devices: [{deviceID: $dev}]}')\" || { echo \"Syncthing did not take the folder. Accept it at http://$addr.\"; exit 1; }",
  "  echo \"Syncthing now receives \\\"$5\\\" in $1.\"",
  "fi"
].join("\n")

function syncthingProbeCommand(folder, qrPath) {
  return job("syncthing", SYNCTHING_PROBE, [folder, qrPath])
}

// The Syncthing check's output -> { installed (Syncthing wrote its config,
// so it was installed and started once), answering, myId, shared,
// knowsPhone (a device besides this desktop is configured),
// pendingDevices: [{ id, name }], pendingFolders: [{ id, label, device }], qr }.
function parseSyncthing(text) {
  var f = { installed: false, answering: false, myId: "", shared: false, knowsPhone: false, pendingDevices: [], pendingFolders: [], qr: "" }
  String(text).split("\n").forEach(function(line) {
    var sp = line.indexOf(" ")
    var key = sp === -1 ? line : line.slice(0, sp)
    var rest = sp === -1 ? "" : line.slice(sp + 1).trim()
    if (key === "installed") f.installed = true
    if (key === "answering") f.answering = true
    if (key === "myID") f.myId = rest
    if (key === "shared") f.shared = true
    if (key === "knowsPhone") f.knowsPhone = true
    if (key === "qr") f.qr = rest
    if (key === "pendingDevices" || key === "pendingFolders") try { f[key] = JSON.parse(rest) } catch (e) { f[key] = [] }
  })
  return f
}

// configPath: Suwayomi's server.json. coreConfigPath: core.json, or "" (no core facts).
function probeCommand(configPath, syncDir, windowDir, skipAur, coreConfigPath) {
  var repo = windowDir.replace(/\/window$/, "")
  return job("probe", PROBE, [configPath, syncDir, desktopEntry(windowDir), "", skipAur ? "1" : "", coreConfigPath ? repo : "", coreConfigPath || ""])
}

// The job a confirmed or committed step runs.
// ctx: { serverScript, folder, syncDir, windowDir, pair: pairing(),
// install: the confirmed step's terminal command, if it has one }.
function runCommand(id, ctx) {
  var argv = stepCommand(id, ctx)
  return argv && limit(id, argv)
}

function stepCommand(id, ctx) {
  switch (id) {
    // The user sees this command in the terminal and types the password there;
    // the launcher returns at once (ADR 0007).
    case "packages": return command("omarchy-launch-floating-terminal-with-presentation \"$1\"", [ctx.install])
    case "flaresolverr": return command(FLARE_SCRIPT)
    case "syncFolder": return command("test -d \"$1\" || { echo \"$1 is not a folder.\"; exit 1; }", [ctx.folder])
    case "coreBuild": return command(CORE_BUILD_SCRIPT, [ctx.windowDir.replace(/\/window$/, "")])
    case "nativePages": return command(NATIVE_BUILD_SCRIPT, [ctx.windowDir.replace(/\/window$/, "")])
    // qt6-webengine to install: in the terminal (ADR 0007). Otherwise build.
    case "webview":
      if (ctx.install) return command("omarchy-launch-floating-terminal-with-presentation \"$1\"", [ctx.install])
      return command(WEBVIEW_BUILD_SCRIPT, [ctx.windowDir.replace(/\/window$/, "")])
    case "suwayomiOff": return command("systemctl --user disable --now miharchy-server.service && echo \"Stopped and disabled miharchy-server.\"")
    case "coreService": return command(CORE_UNIT_SCRIPT, [ctx.windowDir.replace(/\/window$/, "") + "/core/server/miharchy-core.service", ctx.coreConfigPath])
    case "phoneBackups":
      // Syncthing to install or start: in the terminal. Otherwise accept the phone.
      if (ctx.install) return command("omarchy-launch-floating-terminal-with-presentation \"$1\"", [ctx.install])
      var d = ctx.pair.device, f = ctx.pair.folder
      return command(SYNCTHING_ACCEPT, [ctx.folder, d ? d.id : "", d ? d.name : "", f ? f.id : "", f ? f.label : "", f ? f.device : ""])
    case "peekKey": return command(PEEK_SCRIPT, [bindLine(ctx.windowDir, PEEK_KEY, "Miharchy peek", "peek"), bindLine(ctx.windowDir, NEXT_KEY, "Miharchy next manga", "peek-next")])
    case "launcher": return command("file=$HOME/" + DESKTOP_FILE + "\nmkdir -p \"$(dirname \"$file\")\" && printf '%s' \"$1\" > \"$file\" && echo \"Wrote $file.\"", [desktopEntry(ctx.windowDir)])
  }
  return null
}

// A job's collected output -> { code, output }. Output over cap bytes is a
// failure; so is output with no status line, which a deadline or the cap
// cut off.
function parseJob(text, cap) {
  if (cap && Capped.over(text, cap)) return { code: -1, output: "The job printed more than " + cap + " bytes." }
  var lines = String(text).replace(/\s+$/, "").split("\n")
  var last = lines.pop()
  return { code: /^\d+$/.test(last) ? Number(last) : -1, output: lines.join("\n").trim() }
}

// "openjdk version "26.0.2" ..." -> 26; Java 8 and older say "1.8.0".
function javaMajor(line) {
  var m = /version "(\d+)(?:\.(\d+))?/.exec(line)
  if (!m) return 0
  return m[1] === "1" ? Number(m[2] || 0) : Number(m[1])
}

// The probe's output -> facts. docker is false when the command is absent.
function parseProbe(text) {
  var f = { nativeSource: "", nativeInstalled: "", nativeMissing: [], webviewSource: "", webviewInstalled: "", webengine: false, webchannel: false, coreSource: "", coreInstalled: "", coreUnitEnabled: false, coreUnitActive: false, coreUnitCurrent: false, coreConfig: false, java: 0, websockets: false, config: false, unitEnabled: false, unitActive: false, docker: false, container: false, javac: false, launcher: false, peekKey: false, nextKey: false }
  String(text).split("\n").forEach(function(line) {
    var sp = line.indexOf(" ")
    var key = sp === -1 ? line : line.slice(0, sp)
    var rest = sp === -1 ? "" : line.slice(sp + 1)
    var words = rest.split(/\s+/)
    if (key === "java") f.java = javaMajor(rest)
    if (key === "websockets") f.websockets = true
    if (key === "config") f.config = true
    if (key === "unit") {
      f.unitEnabled = words.indexOf("enabled") !== -1
      f.unitActive = words.indexOf("active") !== -1
    }
    if (key === "docker") {
      f.docker = true
      f.container = rest.trim() === "true"
    }
    if (key === "javac") f.javac = true
    if (key === "launcher") f.launcher = true
    if (key === "peekKey") f.peekKey = true
    if (key === "nextKey") f.nextKey = true
    if (key === "coreSource") f.coreSource = rest.trim()
    if (key === "coreInstalled") f.coreInstalled = rest.trim()
    if (key === "coreUnit") {
      f.coreUnitEnabled = words.indexOf("enabled") !== -1
      f.coreUnitActive = words.indexOf("active") !== -1
    }
    if (key === "coreUnitCurrent") f.coreUnitCurrent = true
    if (key === "coreConfig") f.coreConfig = true
    if (key === "nativeSource") f.nativeSource = rest.trim()
    if (key === "nativeInstalled") f.nativeInstalled = rest.trim()
    if (key === "nativeMissing") f.nativeMissing = rest.trim() ? rest.trim().split(/\s+/) : []
    if (key === "webviewSource") f.webviewSource = rest.trim()
    if (key === "webviewInstalled") f.webviewInstalled = rest.trim()
    if (key === "webengine") f.webengine = true
    if (key === "webchannel") f.webchannel = true
  })
  return f
}

var OFFERED_META = Settings.META_PREFIX + "setupOffered"

// Core's meta.get reply (serverPayload) -> { syncFolder, offered }.
function parseServer(data) {
  var metas = data.metas || []
  var value = function(key) {
    var m = metas.filter(function(n) { return n.key === key })[0]
    return m ? String(m.value) : ""
  }
  var offered = value(OFFERED_META)
  return { syncFolder: value(Settings.META_PREFIX + "syncFolder"), offered: offered ? offered.split(",") : [] }
}

// setup.probe: parseProbe() facts, null before the first check.
// setup.server: parseServer() result, null until the server answers.
// setup.job: the id of the running job ("probe" or a step id), or null.
// setup.confirm: the step id waiting for y, or null.
// setup.results: step id -> parseJob() of its last run.
// setup.phones: parsePhones() of the sync folder, null before the phone check.
// setup.syncthing: parseSyncthing(), null before its check.
// setup.move: core's move.status, null before its first reply.
// setup.flare: core's settings (settings.get), null until it answers.
function initial() {
  return { probe: null, server: null, serverMessage: "", job: null, confirm: null, results: {}, phones: null, syncthing: null, move: null, flare: null }
}

// The read behind the FlareSolverr step: whether core has FlareSolverr on.
var FLARE_SETTINGS = { route: "settings.get", body: {} }

// The server reply Setup reads: the two global metas it needs.
function serverPayload() {
  return { route: "meta.get", body: { scope: "global", keys: [Settings.META_PREFIX + "syncFolder", OFFERED_META] } }
}

var MOVE_STATUS = { route: "move.status", body: {} }

// paths: { serverConfig, serverRoot, home }, the real ones the window uses.
function movePayload(paths) {
  return { route: "move.start", body: { serverConfig: paths.serverConfig, serverRoot: paths.serverRoot, helperSync: paths.home + "/" + HELPER_STATE } }
}

function copy(s, changes) {
  var c = {}
  for (var k in s) c[k] = s[k]
  for (var j in changes) c[j] = changes[j]
  return c
}

// event.type:
//   "start"    { id } a job started
//   "finish"   { id, text } a job's collected output
//   "server"   { reply } with reply from Model.coreReply()
//   "confirm"  { id } the user asked to run a step
//   "cancel"   the user declined
//   "move"     { reply } from core's move.start or move.status
function reduce(s, event) {
  switch (event.type) {
    case "start":
      return copy(s, { job: event.id, confirm: null })
    case "finish":
      if (event.id === "probe") {
        return copy(s, { job: null, probe: parseProbe(event.text) })
      }
      var done = parseJob(event.text, LIMITS[event.id][0])
      if (event.id === "phones") return copy(s, { job: null, phones: parsePhones(done.output) })
      if (event.id === "syncthing") return copy(s, { job: null, syncthing: parseSyncthing(done.output) })
      var results = copy(s.results, {})
      results[event.id] = done
      return copy(s, { job: null, results: results })
    case "server":
      var r = event.reply
      if (r.state !== "ok") return copy(s, { server: null, serverMessage: r.message || r.state })
      return copy(s, { server: parseServer(r.data), serverMessage: "" })
    case "flare":
      return copy(s, { flare: event.reply.state === "ok" ? event.reply.data.settings : null })
    case "confirm":
      return copy(s, { confirm: event.id })
    case "cancel":
      return copy(s, { confirm: null })
    case "move":
      var m = event.reply
      // Only core's error is a failed move. A core that does not answer
      // (yet) leaves the move unknown, never "to do": a second move would
      // write Suwayomi's values over core's.
      var move = m.state === "ok" ? m.data : m.state === "error" ? { state: "failed", step: null, report: null, error: { message: m.message } } : { state: "unknown" }
      return copy(s, { move: move, job: s.job === "move" ? null : s.job })
  }
  return s
}

// The step a server step waits on.
function serverStep(s) {
  return "coreService"
}

function moveDetail(r) {
  if (!r) return ""
  return "Moved " + r.manga + " manga, " + r.extensions + " extensions, " + r.settings + " settings, " + r.metas + " preferences and " + r.downloads + " downloads." + (r.skipped && r.skipped.length ? " Skipped: " + r.skipped.join("; ") : "")
}

function step(id) {
  for (var i = 0; i < STEPS.length; i++) if (STEPS[i].id === id) return STEPS[i]
  return null
}

// The packages a stock Omarchy lacks, as the probe found them.
// No Suwayomi (#373).
function missingPackages(p) {
  var m = []
  // Core builds from source (coreBuild), so it needs javac, not only Java.
  if (p.java < 21 || !p.javac) m.push({ pkg: "jdk-openjdk", label: "jdk-openjdk (Java 21 or newer, with javac)" })
  if (!p.websockets) m.push({ pkg: "qt6-websockets", label: "qt6-websockets" })
  return m
}

// The command the terminal runs: Omarchy's installer.
function installCommand(missing) {
  return "omarchy-pkg-add " + missing.map(function(m) { return m.pkg }).join(" ")
}

function andList(xs) {
  return xs.length < 2 ? xs.join("") : xs.slice(0, -1).join(", ") + " and " + xs[xs.length - 1]
}

// The Qt packages the WebView helper needs that this machine lacks.
function webviewMissing(p) {
  var m = []
  if (!p.webengine) m.push("qt6-webengine")
  if (!p.webchannel) m.push("qt6-webchannel")
  return m
}

// The terminal opened (its launcher returns at once) and packages are still
// missing: Setup rechecks until they are in. The WebView step's terminal
// installs qt6-webengine and qt6-webchannel.
function installing(s) {
  var r = s.results.packages
  var w = s.results.webview
  return !!(s.probe && ((r && r.code === 0 && missingPackages(s.probe).length) || (w && w.code === 0 && webviewMissing(s.probe).length)))
}

// A step's status: { state, detail } with state
// "checking" | "running" | "done" | "todo" | "outdated" | "waiting" | "unavailable".
// A step may add prompt (its y/n question), command (shown to the user), qr,
// or label, the short word its row shows in place of the state's.
function status(s, id) {
  var is = function(state, detail) { return { state: state, detail: detail } }
  if (id === "move" && s.move && s.move.state === "running") return is("running", s.move.step ? "Moving: " + s.move.step + "." : "")
  if (s.job === id) return is("running", "")
  if (!s.probe) return is("checking", "")
  var p = s.probe
  switch (id) {
    case "packages":
      var missing = missingPackages(p)
      if (!missing.length) return is("done", "Java " + p.java + " and Qt WebSockets are installed.")
      var names = andList(missing.map(function(m) { return m.pkg }))
      return { state: "todo", command: installCommand(missing), prompt: "Install " + names + " in a terminal?",
        detail: installing(s) ? "Installing in the terminal. Setup checks again every 5 s; Enter opens the terminal again."
          : "Missing: " + missing.map(function(m) { return m.label }).join(", ") + ". Press Enter to install " + (missing.length === 1 ? "it" : "them") + " through Omarchy in a terminal; you type your password there." }
    case "coreBuild":
      if (!p.javac) return is("waiting", "Building needs a JDK. Install it with: sudo pacman -S jdk-openjdk. Then press Enter to check again.")
      if (p.coreInstalled && p.coreInstalled === p.coreSource) return is("done", "Installed in ~/" + CORE_DIR + ".")
      if (p.coreInstalled) return is("outdated", "The plugin's core/ or sync/ changed since the last build. Press Enter to build it again; a running core restarts.")
      return is("todo", "Press Enter to build miharchy-core into ~/" + CORE_DIR + ". The first build downloads Gradle and libraries.")
    case "coreService":
      // An out-of-date build still runs; only a missing one blocks.
      if (!p.coreInstalled) return is("waiting", "Needs miharchy-core built first.")
      var running = p.coreUnitEnabled && p.coreUnitActive && p.coreConfig
      if (running && !p.coreUnitCurrent) return is("outdated", "The plugin's miharchy-core unit changed. Press Enter to install it again.")
      if (running) return is("done", "miharchy-core is enabled and running.")
      return is("todo", "Press Enter to install the miharchy-core user service and start it. It creates core.json on its first start.")
    case "nativePages":
      // A probe without the plugin's folder (no core.json path) knows nothing of native/.
      if (!p.nativeSource) return is("waiting", "Setup has not checked the plugin's native/ folder.")
      var tools = p.nativeMissing
      if (tools.length) return is("waiting", "Pages draw with the QML page view. Building the native page view needs " + andList(tools) + ". Install them with: sudo pacman -S --needed " + tools.join(" ") + ". Then press Enter to check again.")
      if (p.nativeInstalled && p.nativeInstalled === p.nativeSource) return is("done", "Pages draw with the native page view, built in ~/" + NATIVE_DIR + ".")
      if (p.nativeInstalled) return is("outdated", "The plugin's native/ or Qt changed since the last build. Press Enter to build it again. On another Qt the QML page view draws the pages until then.")
      return is("todo", "Pages draw with the QML page view. Press Enter to build the native page view into ~/" + NATIVE_DIR + ": it turns and scrolls pages with fewer dropped frames. If the build fails, the QML page view keeps drawing.")
    case "webview":
      if (!p.webviewSource) return is("waiting", "Setup has not checked the plugin's native/ folder.")
      var buildTools = p.nativeMissing.filter(function(t) { return ["cmake", "make", "gcc", "pkgconf"].indexOf(t) !== -1 })
      if (buildTools.length) return is("waiting", "Building the WebView login helper needs " + andList(buildTools) + ". Install them with: sudo pacman -S --needed " + buildTools.join(" ") + ". Then press Enter to check again.")
      var wvMissing = webviewMissing(p)
      if (wvMissing.length) {
        var wvNames = andList(wvMissing)
        return { state: "todo", command: "omarchy-pkg-add " + wvMissing.join(" "), prompt: "Install " + wvNames + " in a terminal?",
          detail: s.results.webview && s.results.webview.code === 0 ? "Installing in the terminal. Setup checks again every 5 s; Enter opens the terminal again."
            : "Open in WebView (W on a source in Browse) and sources that need a WebView use miharchy-webview. It needs " + wvNames + ": press Enter to install " + (wvMissing.length === 1 ? "it" : "them") + " through Omarchy in a terminal, then build the helper here." }
      }
      if (p.webviewInstalled && p.webviewInstalled === p.webviewSource) return is("done", "Open in WebView works: W on a source in Browse. The helper is in ~/" + WEBVIEW_HELPER + ".")
      if (p.webviewInstalled) return is("outdated", "The plugin's native/webview or Qt changed since the last build. Press Enter to build it again.")
      return is("todo", "Press Enter to build the WebView login helper into ~/" + NATIVE_DIR + ". Then W on a source in Browse opens it, to log in or pass a Cloudflare check by hand.")
    case "move":
      if (!p.config) return { state: "unavailable", label: "nothing to move", detail: "No Suwayomi install to move: there is no server.json." }
      if (status(s, "coreService").state !== "done") return is("waiting", "Needs miharchy-core running first.")
      var mv = s.move
      if (!mv) return is("checking", "")
      if (mv.state === "unknown") return is("waiting", "miharchy-core does not answer yet. Setup checks again on its own.")
      if (mv.state === "done") return is("done", moveDetail(mv.report))
      if (mv.state === "failed") return is("todo", "The move stopped" + (mv.step ? " at " + mv.step : "") + ": " + (mv.error ? mv.error.message : "") + " Press Enter to try again.")
      return is("todo", "Press Enter to copy your Suwayomi library into miharchy-core. Suwayomi must be running; the move only reads it.")
    case "suwayomiOff":
      if (!p.unitEnabled && !p.unitActive) return { state: "unavailable", label: "not running", detail: "Suwayomi's miharchy-server service is not enabled or running." }
      // Never before the move: it reads Suwayomi.
      if (p.config && status(s, "move").state !== "done") return is("waiting", "Needs the move first.")
      return is("todo", "Press Enter to stop and disable Suwayomi's miharchy-server service. miharchy-core replaces it; the package and the data stay, so you can start it again by hand.")
    case "flaresolverr":
      if (!p.docker) return is("unavailable", "Docker is not installed. Cloudflare sources say \"This source sits behind Cloudflare\".")
      if (status(s, "coreService").state !== "done" || !s.flare) return is("waiting", "Needs miharchy-core running first.")
      if (p.container && s.flare.flareSolverrEnabled === true) return is("done", "The " + CONTAINER + " container runs on 127.0.0.1:8191 and miharchy-core uses it.")
      return is("todo", "Press Enter to start the " + CONTAINER + " container on 127.0.0.1:8191 and turn FlareSolverr on in miharchy-core. Cloudflare sources need it.")
    case "syncFolder":
      if (status(s, serverStep(s)).state !== "done" || !s.server) return is("waiting", "Needs the server running first.")
      if (s.server.syncFolder) return is("done", s.server.syncFolder)
      return is("todo", "Press Enter to choose the folder Mihon and Miharchy exchange backups through.")
    case "phoneBackups":
      if (status(s, "syncFolder").state !== "done") return is("waiting", "Needs the sync folder first.")
      if (!s.phones) return is("checking", "")
      var folder = s.server.syncFolder
      var ph = s.phones
      if (ph.count) return is("done", ph.count + " phone backup" + (ph.count === 1 ? "" : "s") + " in the sync folder, the newest " + ph.newest + ".")
      if (ph.autobackup) return is("todo", folder + " looks like Mihon's storage folder: its phone backups are in the autobackup folder below. Set the sync folder to " + folder + "/autobackup, or share only that folder. Setup checks again on its own.")
      return phoneTodo(s, folder)
    case "launcher":
      if (p.launcher) return is("done", "Miharchy is in the app launcher.")
      return is("todo", "Press Enter to add Miharchy to the app launcher: ~/" + DESKTOP_FILE + ".")
    case "peekKey":
      if (p.peekKey && p.nextKey) return is("done", "Keys in ~/" + BINDINGS_FILE + " show and hide a peek and move it to the next manga.")
      if (p.peekKey) return is("outdated", "Press Enter to add " + NEXT_KEY + ", which moves a peek to the next manga, to ~/" + BINDINGS_FILE + ".")
      if (p.nextKey) return is("outdated", "Press Enter to add " + PEEK_KEY + ", which shows and hides a peek, to ~/" + BINDINGS_FILE + ".")
      return is("todo", "Press Enter to add " + PEEK_KEY + ", which shows and hides a peek, and " + NEXT_KEY + ", which moves it to the next manga, to ~/" + BINDINGS_FILE + ".")
  }
  return is("checking", "")
}

var AGAIN = " Setup checks again on its own."

// The phone step opened the terminal (its launcher returns at once).
function launchedTerminal(s) {
  var r = s.results.phoneBackups
  return !!(r && r.code === 0)
}
var START_SYNCTHING = "systemctl --user enable --now syncthing"

// What the phone backups step asks while no phone backup has landed: the
// Mihon steps, led by where Syncthing stands when it was checked.
function phoneTodo(s, folder) {
  var st = s.syncthing
  var none = "No phone backup in " + folder + " yet. "
  if (!st) return { state: "todo", detail: none + "In Mihon or a Mihon-compatible app (TachiyomiSY, Komikku), turn on automatic backups (More → Settings → Data and storage) and share its autobackup folder with this folder. Then tap Create backup in the app, or wait for the automatic one." + AGAIN }
  // Both in Omarchy's terminal, after y, like the packages (ADR 0007).
  if (!st.installed) return { state: "todo", command: "omarchy-pkg-add syncthing && " + START_SYNCTHING, prompt: "Install and start Syncthing in a terminal?",
    detail: launchedTerminal(s) ? "Installing Syncthing in the terminal. Setup checks again on its own; Enter opens the terminal again."
      : none + "To share it with your phone through Syncthing, press Enter to install and start it in a terminal; you type your password there. Any other way to share the folder works too." + AGAIN }
  if (!st.answering) return { state: "todo", command: START_SYNCTHING, prompt: "Start Syncthing in a terminal?",
    detail: none + "Syncthing does not answer: press Enter to start it in a terminal." + AGAIN }
  if (st.shared) return { state: "todo", detail: none + "Syncthing shares this folder with your phone. In Mihon or a Mihon-compatible app (TachiyomiSY, Komikku), turn on automatic backups (More → Settings → Data and storage), then tap Create backup, or wait for the automatic one." + AGAIN }
  var pair = pairing(s)
  if (pair.device) return { state: "todo", prompt: "Accept " + pair.device.name + " in Syncthing?", detail: "Your phone " + pair.device.name + " wants to connect through Syncthing. Press Enter, then y, to accept it. Then, in Syncthing-Fork, share the autobackup folder of Mihon, TachiyomiSY or Komikku with this desktop." }
  if (pair.folder) return { state: "todo", prompt: "Accept the folder \"" + pair.folder.label + "\" into " + folder + "?", detail: "Your phone offers the folder \"" + pair.folder.label + "\". Press Enter, then y, to receive it in " + folder + "." }
  if (st.pendingFolders.length) return { state: "todo", detail: "Your phone offers several folders: " + st.pendingFolders.map(function(f) { return f.label }).join(", ") + ". Accept the autobackup folder of Mihon, TachiyomiSY or Komikku at http://127.0.0.1:8384, with " + folder + " as its folder path." + AGAIN }
  // Accepted, but its folder share has not arrived yet: no new QR code.
  if (st.knowsPhone) return { state: "todo", detail: "Syncthing knows your phone. In Syncthing-Fork, share the autobackup folder of Mihon, TachiyomiSY or Komikku with this desktop." + AGAIN }
  if (!st.qr) return { state: "todo", detail: "In Syncthing-Fork on your phone, add this desktop: enter " + st.myId + ". Then share the autobackup folder of Mihon, TachiyomiSY or Komikku with it. To show the ID as a QR code, install qrencode: sudo pacman -S qrencode." + AGAIN }
  return { state: "todo", qr: st.qr, detail: "In Syncthing-Fork on your phone, add this desktop: scan the code, or enter " + st.myId + ". Then share the autobackup folder of Mihon, TachiyomiSY or Komikku with it." + AGAIN }
}

// What y accepts in Syncthing: the phone's pending device, or the folder it
// offers when it offers one, or one named autobackup among several.
function pairing(s) {
  var st = s.syncthing
  var folders = st ? st.pendingFolders : []
  var named = folders.filter(function(f) { return /autobackup/i.test(f.label + " " + f.id) })
  return {
    device: st && st.pendingDevices.length ? st.pendingDevices[0] : null,
    folder: folders.length === 1 ? folders[0] : named.length === 1 ? named[0] : null
  }
}

// What Enter does on a step: "check" runs the probe again, "confirm" asks
// before a run, "edit" opens the folder field, null does nothing.
function action(s, id) {
  // A move core runs holds every step, as a job does.
  if (s.job || (s.move && s.move.state === "running")) return null
  var st = status(s, id).state
  if (st === "checking") return null
  var kind = step(id).kind
  // A second move would write Suwayomi's values over core's since then.
  if (id === "move" && st === "done") return "check"
  if (kind === "check" && status(s, id).prompt) return "confirm"
  if (kind === "install") return st === "todo" ? "confirm" : "check"
  if (kind === "install" || kind === "check" || st === "waiting" || st === "unavailable") return "check"
  return kind === "run" ? "confirm" : "edit"
}

// True once checked and some required step is not done.
function incomplete(s) {
  if (!s.probe) return false
  return steps(s).some(function(st) { return st.required && status(s, st.id).state !== "done" })
}

// The optional steps that are due, one key each: "launcher:todo". Empty until the probe and the server reply
// are both in, since some steps depend on the server, until the phone
// check is in once a sync folder is set, and until core's settings are in
// when Docker is there (the FlareSolverr step reads them).
function offers(s) {
  if (!s.probe || !s.server || (s.server.syncFolder && !s.phones) || (s.probe.docker && !s.flare)) return []
  var keys = []
  steps(s).forEach(function(st) {
    if (st.required) return
    var state = status(s, st.id).state
    if (state === "todo") keys.push(st.id + ":todo")
    if (state === "outdated") keys.push(st.id + ":outdated")
  })
  return keys
}

// Whether this window makes the one-time offer. One started on a target
// (a peek, a chapter, Updates) opens something else, so Setup would never
// show and the offer would be lost; the next plain launch makes it.
// env: the window's MIHARCHY_PEEK, MIHARCHY_OPEN_CHAPTER, MIHARCHY_OPEN_VIEW.
function offersOnStart(env) {
  return !env.MIHARCHY_PEEK && !env.MIHARCHY_OPEN_CHAPTER && !env.MIHARCHY_OPEN_VIEW
}

// Due steps the user has not been shown yet; Setup opens once for these.
function unoffered(s) {
  var seen = s.server ? s.server.offered : []
  return offers(s).filter(function(k) { return seen.indexOf(k) === -1 })
}

// Records what is due now as offered, so a step the user skips stays quiet
// until it changes.
function offerPayload(s) {
  return { route: "meta.set", body: { metas: [{ scope: "global", key: OFFERED_META, value: offers(s).join(",") }] } }
}

// The step the cursor starts on: the first one not done, or the first.
function next(s) {
  var list = steps(s)
  for (var i = 0; i < list.length; i++) if (status(s, list[i].id).state !== "done") return i
  return 0
}

// The server write a successful run calls for, or null. FlareSolverr goes
// through the Settings row, so its whenOn fallback rides along.
function savePayload(id, result, folder) {
  if (result.code !== 0) return null
  if (id === "flaresolverr") {
    var p = Settings.savePayload(Settings.ROWS.filter(function(r) { return r.key === "flareSolverrEnabled" })[0], true)
    p.body.settings.flareSolverrUrl = FLARE_URL
    return p
  }
  return id === "syncFolder" ? Settings.savePayload({ key: "syncFolder", store: "meta" }, folder) : null
}

if (typeof module !== "undefined") {
  module.exports = {
    FLARE_URL: FLARE_URL,
    FLARE_SETTINGS: FLARE_SETTINGS,
    CONTAINER: CONTAINER,
    STEPS: STEPS,
    CORE_DIR: CORE_DIR,
    NATIVE_DIR: NATIVE_DIR,
    CORE_BUILD_SCRIPT: CORE_BUILD_SCRIPT,
    NATIVE_BUILD_SCRIPT: NATIVE_BUILD_SCRIPT,
    WEBVIEW_HELPER: WEBVIEW_HELPER,
    steps: steps,
    serverPayload: serverPayload,
    MOVE_STATUS: MOVE_STATUS,
    movePayload: movePayload,
    command: command,
    LIMITS: LIMITS,
    probeCommand: probeCommand,
    phoneProbeCommand: phoneProbeCommand,
    parsePhones: parsePhones,
    syncthingProbeCommand: syncthingProbeCommand,
    parseSyncthing: parseSyncthing,
    pairing: pairing,
    installing: installing,
    desktopEntry: desktopEntry,
    runCommand: runCommand,
    stepCommand: stepCommand,
    missingPackages: missingPackages,
    PROBE: PROBE,
    parseJob: parseJob,
    parseProbe: parseProbe,
    initial: initial,
    reduce: reduce,
    status: status,
    action: action,
    incomplete: incomplete,
    offers: offers,
    offersOnStart: offersOnStart,
    unoffered: unoffered,
    offerPayload: offerPayload,
    next: next,
    savePayload: savePayload
  }
}
