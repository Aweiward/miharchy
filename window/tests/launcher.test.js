const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");

const launcher = path.join(__dirname, "..", "miharchy");
const dir = path.join(path.dirname(path.dirname(fs.realpathSync(launcher))), "shell");

// Fake quickshell and hyprctl log every call; the env vars below script their replies.
const STUBS = {
  quickshell: `#!/bin/sh
echo "quickshell $* | MIHARCHY_OPEN_CHAPTER=$MIHARCHY_OPEN_CHAPTER\${STUB_VIEW:+ view=$MIHARCHY_OPEN_VIEW peek=$MIHARCHY_PEEK}" >> "$STUB_LOG"
case "$1" in
  -n) touch "$STUB_LOG.started"; echo "$QML_DISK_CACHE_PATH" > "$STUB_LOG.cache"; echo "\${QML_IMPORT_PATH-unset} \${QV4_GC_TIMELIMIT-unset}" > "$STUB_LOG.native" ;;
  list) if [ -e "$STUB_LOG.started" ] && [ -n "$STUB_LIST_AFTER" ]; then printf '%s\\n' "$STUB_LIST_AFTER"; else printf '%s\\n' "$STUB_LIST"; fi ;;
  ipc) exit "$STUB_IPC_RC" ;;
esac`,
  hyprctl: `#!/bin/sh
echo "hyprctl $*" >> "$STUB_LOG"
case "$1 $2" in
  "clients -j") printf '%s\\n' "$STUB_CLIENTS" ;;
  "monitors -j") printf '%s\\n' "$STUB_MONITORS" ;;
  "dispatch hl.dsp"*) exit "$STUB_LUA_RC" ;;
esac`,
};

const NONE = 'No running instances for "' + dir + '/shell.qml"\nUse --all to list all instances.';
const RUNNING = JSON.stringify([{ config_path: dir + "/shell.qml", pid: 42 }]);
const CLIENTS = JSON.stringify([
  { address: "0xshell", pid: 7, class: "org.quickshell", title: "Miharchy" },
  { address: "0xmiharchy", pid: 42, class: "org.quickshell", title: "Miharchy", workspace: { id: 3, name: "3" } },
]);
const PEEKED = CLIENTS.replace('"name":"3"', '"name":"special:miharchy"');

// prepare(runtime) plants files in XDG_RUNTIME_DIR before the run.
function run(args, env, prepare) {
  const bin = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-launcher-"));
  const runtime = path.join(bin, "runtime");
  fs.mkdirSync(runtime);
  if (prepare) prepare(runtime);
  for (const [name, body] of Object.entries(STUBS)) fs.writeFileSync(path.join(bin, name), body, { mode: 0o755 });
  const log = path.join(bin, "log");
  fs.writeFileSync(log, "");
  execFileSync("sh", [launcher, ...args], {
    env: { PATH: bin + ":" + process.env.PATH, STUB_LOG: log, XDG_RUNTIME_DIR: runtime, STUB_LIST: NONE, STUB_CLIENTS: CLIENTS, STUB_IPC_RC: "1", STUB_LUA_RC: "0", ...env },
    stdio: "pipe"
  });
  const calls = fs.readFileSync(log, "utf8").trim().split("\n");
  calls.runtime = runtime;
  calls.cache = fs.existsSync(log + ".cache") ? fs.readFileSync(log + ".cache", "utf8").trim() : null;
  calls.native = fs.existsSync(log + ".native") ? fs.readFileSync(log + ".native", "utf8").trim() : null;
  return calls;
}

const LUA_FOCUS = 'hyprctl dispatch hl.dsp.focus({ window = "address:0xmiharchy" })';
const dispatches = (calls) => calls.filter((c) => c.startsWith("hyprctl dispatch"));
const launches = (calls) => calls.filter((c) => c.startsWith("quickshell -n"));

test("with no window running, a launch starts one and focuses nothing", () => {
  const calls = run([]);
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER="]);
  assert.deepEqual(dispatches(calls), []);
});

test("a launch and a peek start give Qt's compiled-QML cache a private folder in the runtime dir", () => {
  for (const args of [[], ["peek"]]) {
    const calls = run(args, { STUB_LIST_AFTER: RUNNING });
    assert.equal(calls.cache, path.join(calls.runtime, "miharchy", "qmlcache"), args.join(" "));
    assert.equal(fs.statSync(path.join(calls.runtime, "miharchy")).mode & 0o777, 0o700);
  }
});

test("a launch with a symlink planted at the runtime folder still starts, with no cache path set and nothing made through the link", () => {
  const target = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-planted-"));
  const calls = run([], {}, (rt) => fs.symlinkSync(target, path.join(rt, "miharchy")));
  assert.equal(launches(calls).length, 1);
  assert.equal(calls.cache, "");
  assert.deepEqual(fs.readdirSync(target), []);
});

test("a launch and a peek start put the native page view Setup built on the import path, with the 1 ms collector slices", () => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-home-"));
  const qml = path.join(home, ".local/share/miharchy/native/qml");
  for (const args of [[], ["peek"]]) {
    const at = (env) => run(args, { HOME: home, STUB_LIST_AFTER: RUNNING, ...env }).native;
    assert.equal(at({}), "unset unset", "no module: the QML page view, and Qt's own collector");
    fs.mkdirSync(path.join(qml, "MiharchyNative"), { recursive: true });
    fs.writeFileSync(path.join(qml, "MiharchyNative/qmldir"), "module MiharchyNative\n");
    assert.equal(at({}), qml + " 1", args.join(" "));
    assert.equal(at({ QML_IMPORT_PATH: "/other" }), qml + ":/other 1", "an import path of the user's own stays");
    assert.equal(at({ MIHARCHY_NATIVE_PAGES: "0" }), "unset unset", "MIHARCHY_NATIVE_PAGES=0 keeps the QML page view");
    fs.rmSync(path.join(home, ".local"), { recursive: true });
  }
});

test("with a window running, a launch focuses that window by its instance pid, not by title", () => {
  const calls = run([], { STUB_LIST: RUNNING });
  assert.deepEqual(dispatches(calls), [LUA_FOCUS]);
  assert.deepEqual(launches(calls), []);
});

test("a Hyprland without the Lua dispatcher gets focuswindow", () => {
  const calls = run([], { STUB_LIST: RUNNING, STUB_LUA_RC: "1" });
  assert.deepEqual(dispatches(calls), [LUA_FOCUS, "hyprctl dispatch focuswindow address:0xmiharchy"]);
});

test("an instance with no Hyprland window falls through to quickshell -n", () => {
  const calls = run([], { STUB_LIST: RUNNING, STUB_CLIENTS: "[]" });
  assert.deepEqual(dispatches(calls), []);
  assert.equal(launches(calls).length, 1);
});

test("open-chapter hands the chapter to the running window, then focuses it", () => {
  const calls = run(["open-chapter", "5", "9"], { STUB_LIST: RUNNING, STUB_IPC_RC: "0" });
  assert.equal(calls[0], "quickshell ipc -p " + dir + " call miharchy openChapter 5 9 | MIHARCHY_OPEN_CHAPTER=");
  assert.deepEqual(dispatches(calls), [LUA_FOCUS]);
  assert.deepEqual(launches(calls), []);
});

test("open-updates shows Updates in the running window, then focuses it", () => {
  const calls = run(["open-updates"], { STUB_LIST: RUNNING, STUB_IPC_RC: "0" });
  assert.equal(calls[0], "quickshell ipc -p " + dir + " call miharchy openUpdates | MIHARCHY_OPEN_CHAPTER=");
  assert.deepEqual(dispatches(calls), [LUA_FOCUS]);
  assert.deepEqual(launches(calls), []);
});

test("open-updates with no window running starts one on Updates", () => {
  const calls = run(["open-updates"], { STUB_VIEW: "1" });
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER= view=updates peek="]);
});

test("open-chapter with no window running starts one on that chapter", () => {
  const calls = run(["open-chapter", "5", "9"]);
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER=5 9"]);
  assert.deepEqual(dispatches(calls), []);
});

const LUA_TOGGLE = 'hyprctl dispatch hl.dsp.workspace.toggle_special("miharchy")';
const LUA_MOVE = 'hyprctl dispatch hl.dsp.window.move({ workspace = "special:miharchy", follow = false, window = "address:0xmiharchy" })';

test("peek shows or hides a window that is already a peek, and sends it nothing", () => {
  const calls = run(["peek"], { STUB_LIST: RUNNING, STUB_CLIENTS: PEEKED, STUB_IPC_RC: "0" });
  assert.deepEqual(dispatches(calls), [LUA_TOGGLE]);
  assert.deepEqual(calls.filter((c) => c.startsWith("quickshell ipc")), []);
  assert.deepEqual(launches(calls), []);
});

test("peek on a window in a normal workspace resumes it and focuses it there, never moving it", () => {
  const calls = run(["peek"], { STUB_LIST: RUNNING, STUB_IPC_RC: "0" });
  assert.ok(calls.includes("quickshell ipc -p " + dir + " call miharchy peek | MIHARCHY_OPEN_CHAPTER="));
  assert.deepEqual(dispatches(calls), [LUA_FOCUS]);
  assert.deepEqual(launches(calls), []);
});

test("peek with no window running starts one as a peek, moves it to the special workspace and shows it", () => {
  const calls = run(["peek"], { STUB_LIST_AFTER: RUNNING, STUB_VIEW: "1" });
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER= view= peek=1"]);
  assert.deepEqual(dispatches(calls), [LUA_MOVE, LUA_TOGGLE]);
});

test("a Hyprland without the Lua dispatcher gets movetoworkspacesilent and togglespecialworkspace", () => {
  const calls = run(["peek"], { STUB_LIST_AFTER: RUNNING, STUB_LUA_RC: "1" });
  assert.deepEqual(dispatches(calls), [LUA_MOVE, "hyprctl dispatch movetoworkspacesilent special:miharchy,address:0xmiharchy", LUA_TOGGLE, "hyprctl dispatch togglespecialworkspace miharchy"]);
});

test("peek gives up with an error when the new window never shows up", () => {
  assert.throws(() => run(["peek"]), /Command failed/);
});

test("a second peek while the first window is still starting starts no other window", () => {
  const calls = run(["peek"], { STUB_LIST_AFTER: RUNNING }, (rt) => fs.mkdirSync(path.join(rt, "miharchy/peek-starting"), { recursive: true }));
  assert.deepEqual(launches(calls), []);
  assert.deepEqual(dispatches(calls), []);
});

test("a peek with no XDG_RUNTIME_DIR fails with an error and never falls back to /tmp", () => {
  assert.throws(() => run(["peek"], { STUB_LIST_AFTER: RUNNING, XDG_RUNTIME_DIR: "" }), (e) => /XDG_RUNTIME_DIR is not set/.test(e.stderr));
});

test("a peek with a symlink planted at the marker's folder fails and creates nothing through it", () => {
  const target = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-planted-"));
  const plant = (rt) => fs.symlinkSync(target, path.join(rt, "miharchy"));
  assert.throws(() => run(["peek"], { STUB_LIST_AFTER: RUNNING }, plant), (e) => /is not a private folder/.test(e.stderr));
  assert.deepEqual(fs.readdirSync(target), []);
});

test("a peek makes the marker's folder private to the user", () => {
  const calls = run(["peek"], { STUB_LIST_AFTER: RUNNING });
  assert.equal(fs.statSync(path.join(calls.runtime, "miharchy")).mode & 0o777, 0o700);
});

const IPC_NEXT = "quickshell ipc -p " + dir + " call miharchy peekNext | MIHARCHY_OPEN_CHAPTER=";

test("peek-next on a hidden peek moves it to the next manga and shows it", () => {
  const calls = run(["peek-next"], { STUB_LIST: RUNNING, STUB_CLIENTS: PEEKED, STUB_IPC_RC: "0", STUB_MONITORS: '[{"specialWorkspace":{"name":""}}]' });
  assert.ok(calls.includes(IPC_NEXT), calls.join("\n"));
  assert.deepEqual(dispatches(calls), [LUA_TOGGLE]);
  assert.deepEqual(launches(calls), []);
});

test("peek-next on a peek already shown moves it and leaves it shown", () => {
  const calls = run(["peek-next"], { STUB_LIST: RUNNING, STUB_CLIENTS: PEEKED, STUB_IPC_RC: "0", STUB_MONITORS: '[{"specialWorkspace":{"name":"special:miharchy"}}]' });
  assert.ok(calls.includes(IPC_NEXT), calls.join("\n"));
  assert.deepEqual(dispatches(calls), []);
});

test("peek-next on a window in a normal workspace moves it and focuses it there", () => {
  const calls = run(["peek-next"], { STUB_LIST: RUNNING, STUB_IPC_RC: "0" });
  assert.ok(calls.includes(IPC_NEXT), calls.join("\n"));
  assert.deepEqual(dispatches(calls), [LUA_FOCUS]);
  assert.deepEqual(launches(calls), []);
});

test("peek-next with no window running starts a peek on the next manga and shows it", () => {
  const calls = run(["peek-next"], { STUB_LIST_AFTER: RUNNING, STUB_VIEW: "1" });
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER= view= peek=next"]);
  assert.deepEqual(dispatches(calls), [LUA_MOVE, LUA_TOGGLE]);
});

const IPC_OPEN = "quickshell ipc -p " + dir + " call miharchy peekOpen 5 9 | MIHARCHY_OPEN_CHAPTER=";

test("peek-open on a hidden peek opens that chapter and shows it", () => {
  const calls = run(["peek-open", "5", "9"], { STUB_LIST: RUNNING, STUB_CLIENTS: PEEKED, STUB_IPC_RC: "0", STUB_MONITORS: '[{"specialWorkspace":{"name":""}}]' });
  assert.ok(calls.includes(IPC_OPEN), calls.join("\n"));
  assert.deepEqual(dispatches(calls), [LUA_TOGGLE]);
  assert.deepEqual(launches(calls), []);
});

test("peek-open on a peek already shown opens that chapter and leaves it shown", () => {
  const calls = run(["peek-open", "5", "9"], { STUB_LIST: RUNNING, STUB_CLIENTS: PEEKED, STUB_IPC_RC: "0", STUB_MONITORS: '[{"specialWorkspace":{"name":"special:miharchy"}}]' });
  assert.ok(calls.includes(IPC_OPEN), calls.join("\n"));
  assert.deepEqual(dispatches(calls), []);
});

test("peek-open on a window in a normal workspace opens that chapter and focuses it there", () => {
  const calls = run(["peek-open", "5", "9"], { STUB_LIST: RUNNING, STUB_IPC_RC: "0" });
  assert.ok(calls.includes(IPC_OPEN), calls.join("\n"));
  assert.deepEqual(dispatches(calls), [LUA_FOCUS]);
  assert.deepEqual(launches(calls), []);
});

test("peek-open with no window running starts a peek on that chapter and shows it", () => {
  const calls = run(["peek-open", "5", "9"], { STUB_LIST_AFTER: RUNNING, STUB_VIEW: "1" });
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER= view= peek=5 9"]);
  assert.deepEqual(dispatches(calls), [LUA_MOVE, LUA_TOGGLE]);
});

test("a peek that started its window, or gave up, leaves no start marker behind", () => {
  const calls = run(["peek"], { STUB_LIST_AFTER: RUNNING });
  assert.equal(launches(calls).length, 1);
  assert.deepEqual(fs.readdirSync(path.join(calls.runtime, "miharchy")), []);
});

// The mark names core's ids with a trailing "core" (#386).
test("open-chapter with core hands core's chapter to the running window by openChapterOn", () => {
  const calls = run(["open-chapter", "5", "9", "core"], { STUB_LIST: RUNNING, STUB_IPC_RC: "0" });
  assert.equal(calls[0], "quickshell ipc -p " + dir + " call miharchy openChapterOn 5 9 core | MIHARCHY_OPEN_CHAPTER=");
  assert.deepEqual(launches(calls), []);
});

test("open-chapter with core and no window running starts one on core's chapter", () => {
  const calls = run(["open-chapter", "5", "9", "core"]);
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER=5 9 core"]);
});

test("peek-open with core opens core's chapter in the running window by peekOpenOn", () => {
  const calls = run(["peek-open", "5", "9", "core"], { STUB_LIST: RUNNING, STUB_IPC_RC: "0" });
  assert.ok(calls.includes("quickshell ipc -p " + dir + " call miharchy peekOpenOn 5 9 core | MIHARCHY_OPEN_CHAPTER="), calls.join("\n"));
});

test("peek-open with core and no window running starts a peek on core's chapter", () => {
  const calls = run(["peek-open", "5", "9", "core"], { STUB_LIST_AFTER: RUNNING, STUB_VIEW: "1" });
  assert.deepEqual(launches(calls), ["quickshell -n -p " + dir + " | MIHARCHY_OPEN_CHAPTER= view= peek=5 9 core"]);
});
