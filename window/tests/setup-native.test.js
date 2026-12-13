// Setup's native page view step: native/ built outside the plugin into NATIVE_DIR, where window/native.sh finds it.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");
const S = require("./load")("Setup.js");

const run = (argv, env) => execFileSync(argv[0], argv.slice(1), { encoding: "utf8", env });
const finish = (s, id, text) => S.reduce(S.reduce(s, { type: "start", id }), { type: "finish", id, text });

function write(file, text, mode) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, text, mode ? { mode } : undefined);
}

const tree = (dir) => fs.readdirSync(dir, { recursive: true }).sort().map((f) => f + " " + fs.statSync(path.join(dir, f)).mtimeMs);

// A plugin folder with native/, a scratch HOME, and a cmake and pkg-config that log their calls. The cmake's build
// writes a module as the real one lays it out; STUB_CMAKE_FAIL makes its configure fail. STUB_QT is the Qt version
// pkg-config reports; STUB_PC_MISSING names libraries it does not have.
function fakeNative() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-native-"));
  const plugin = path.join(dir, "plugin");
  write(path.join(plugin, "native/CMakeLists.txt"), "project(MiharchyNative)\n");
  write(path.join(plugin, "native/src/pagesurface.cpp"), "int x;\n");
  write(path.join(plugin, "native/demo/run.sh"), "true\n");
  write(path.join(plugin, "core/server/miharchy-core.service"), "[Service]\n");
  const home = path.join(dir, "home");
  fs.mkdirSync(home, { recursive: true });
  const log = path.join(dir, "cmake.log");
  const bin = path.join(dir, "bin");
  write(path.join(bin, "cmake"), [
    "#!/bin/sh",
    "echo \"cmake $*\" >> " + JSON.stringify(log),
    "case \"$1\" in",
    "  -S) [ -n \"$STUB_CMAKE_FAIL\" ] && { echo 'CMake Error: Could NOT find Qt6GuiPrivate'; exit 1; }",
    "      test -f \"$2/CMakeLists.txt\" || exit 2; mkdir -p \"$4\" ;;",
    "  --build) mkdir -p \"$2/qml/MiharchyNative\" && echo 'module MiharchyNative' > \"$2/qml/MiharchyNative/qmldir\" && echo so > \"$2/qml/MiharchyNative/libMiharchyNative.so\" ;;",
    "esac"
  ].join("\n"), 0o755);
  write(path.join(bin, "pkg-config"), [
    "#!/bin/sh",
    "case \"$1\" in",
    "  --modversion) echo \"${STUB_QT:-6.12.1}\" ;;",
    "  --exists) case \" $STUB_PC_MISSING \" in *\" $2 \"*) exit 1 ;; esac ;;",
    "esac"
  ].join("\n"), 0o755);
  write(path.join(bin, "systemctl"), "#!/bin/sh\necho disabled\n", 0o755);
  // An mv that fails the rename of a finished DIR.new into place when STUB_MV_FAIL is set.
  write(path.join(bin, "mv"), "#!/bin/sh\ncase \"$1\" in *.new) [ -z \"$STUB_MV_FAIL\" ] || exit 1 ;; esac\nexec /usr/bin/mv \"$@\"\n", 0o755);
  const env = (extra) => ({ ...process.env, HOME: home, PATH: bin + ":" + process.env.PATH, ...extra });
  const windowDir = path.join(plugin, "window");
  const coreJson = path.join(home, ".config/miharchy/core.json");
  const probe = (extra) => finish(S.initial(), "probe", run(S.probeCommand(path.join(home, "none.json"), "", windowDir, true, coreJson), env(extra)));
  const step = (extra) => S.parseJob(run(S.runCommand("nativePages", { windowDir, coreConfigPath: coreJson }), env(extra)));
  const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, "utf8").trim().split("\n") : []);
  return { plugin, home, probe, step, calls, dir: path.join(home, S.NATIVE_DIR), module: path.join(home, S.NATIVE_DIR, "qml/MiharchyNative/qmldir") };
}

test("the native page view is an optional step after core's service", () => {
  const ids = S.STEPS.map((s) => s.id);
  assert.equal(ids.indexOf("nativePages"), ids.indexOf("coreService") + 1);
  assert.ok(!S.STEPS.find((s) => s.id === "nativePages").required, "the QML page view draws without it");
  assert.ok(S.LIMITS.nativePages);
});

test("native/ builds from a copy outside the plugin into NATIVE_DIR, and a source or Qt change makes it outdated", () => {
  const t = fakeNative();
  assert.equal(S.status(t.probe(), "nativePages").state, "todo");
  assert.match(S.status(t.probe(), "nativePages").detail, /QML page view/);
  const before = tree(t.plugin);
  const r = t.step();
  assert.equal(r.code, 0, r.output);
  assert.match(r.output, /Installed the native page view in .+\/\.local\/share\/miharchy\/native\./);
  assert.ok(fs.existsSync(t.module), "the module where window/native.sh looks");
  assert.deepEqual(tree(t.plugin), before, "nothing written inside the plugin");
  const configure = t.calls().find((c) => c.startsWith("cmake -S"));
  assert.ok(!configure.includes(t.plugin), "cmake reads a copy: " + configure);
  assert.match(configure, /-DCMAKE_BUILD_TYPE=Release/);
  assert.ok(!fs.existsSync(path.join(t.home, ".local/share/miharchy/native-src")), "the copy goes once built");
  assert.equal(S.status(t.probe(), "nativePages").state, "done");
  // The demo is not part of the module; the sources and the Qt are.
  write(path.join(t.plugin, "native/demo/run.sh"), "false\n");
  assert.equal(S.status(t.probe(), "nativePages").state, "done");
  assert.equal(S.status(t.probe({ STUB_QT: "6.13.0" }), "nativePages").state, "outdated", "the module refuses another Qt");
  write(path.join(t.plugin, "native/src/pagesurface.cpp"), "int y;\n");
  assert.equal(S.status(t.probe(), "nativePages").state, "outdated");
  assert.equal(t.step().code, 0);
  assert.equal(S.status(t.probe(), "nativePages").state, "done");
});

test("a failed build says why and leaves the module that was there", () => {
  const t = fakeNative();
  const r = t.step({ STUB_CMAKE_FAIL: "1" });
  assert.notEqual(r.code, 0);
  assert.match(r.output, /Could NOT find Qt6GuiPrivate/);
  assert.ok(!fs.existsSync(t.module), "no module: the QML page view draws");
  assert.equal(S.status(t.probe(), "nativePages").state, "todo");
  assert.equal(t.step().code, 0);
  write(path.join(t.plugin, "native/src/pagesurface.cpp"), "int z;\n");
  assert.notEqual(t.step({ STUB_CMAKE_FAIL: "1" }).code, 0);
  assert.ok(fs.existsSync(t.module), "the last good build stays");
});

test("missing build tools wait, named by their Arch packages", () => {
  const p = (text) => S.status(Object.assign(S.initial(), { probe: S.parseProbe(text) }), "nativePages");
  const st = p("nativeSource abc\nnativeInstalled \nnativeMissing cmake libjpeg-turbo \n");
  assert.equal(st.state, "waiting");
  assert.match(st.detail, /QML page view/);
  assert.match(st.detail, /sudo pacman -S --needed cmake libjpeg-turbo\./);
  assert.equal(p("nativeSource abc\nnativeInstalled \nnativeMissing \n").state, "todo");
  assert.equal(p("").state, "waiting", "a probe without the plugin's folder");
  // The probe's own check: the stub pkg-config lacks libturbojpeg.
  const t = fakeNative();
  assert.deepEqual(t.probe({ STUB_PC_MISSING: "libturbojpeg" }).probe.nativeMissing, ["libjpeg-turbo"]);
  assert.deepEqual(t.probe().probe.nativeMissing, []);
});

test("the core and native upgrades never delete the install before the replacement is in", () => {
  for (const script of [S.CORE_BUILD_SCRIPT, S.NATIVE_BUILD_SCRIPT]) {
    assert.doesNotMatch(script, /rm -rf "\$app"/, "no delete of the active install");
    assert.match(script, /swapin "\$app"/);
  }
  assert.match(S.NATIVE_BUILD_SCRIPT, /swapin\(\) \{[^]*mv "\$1" "\$1\.prev"[^]*mv "\$1\.new" "\$1"[^]*mv "\$1\.prev" "\$1"[^]*rm -rf "\$1\.prev"/, "backup, move, rollback, cleanup");
});

test("a native upgrade keeps the WebView helper and other files beside the module", () => {
  const t = fakeNative();
  assert.equal(t.step().code, 0);
  write(path.join(t.dir, "miharchy-webview"), "helper\n", 0o755);
  write(path.join(t.dir, "webview.sha256"), "abc\n");
  write(path.join(t.dir, "other-helper"), "other\n");
  write(path.join(t.dir, ".hidden"), "dot\n");
  fs.symlinkSync("nowhere", path.join(t.dir, "dangling"));
  write(path.join(t.plugin, "native/src/pagesurface.cpp"), "int y;\n");
  assert.equal(t.step().code, 0);
  assert.ok(fs.lstatSync(path.join(t.dir, "dangling")).isSymbolicLink());
  for (const f of ["miharchy-webview", "webview.sha256", "other-helper", ".hidden"]) assert.ok(fs.existsSync(path.join(t.dir, f)), f);
  assert.ok(fs.existsSync(t.module));
  assert.ok(!fs.existsSync(t.dir + ".prev") && !fs.existsSync(t.dir + ".new"), "no leftovers");
});

test("a failed move into place restores the previous native install, WebView helper included", () => {
  const t = fakeNative();
  assert.equal(t.step().code, 0);
  write(path.join(t.dir, "miharchy-webview"), "helper\n", 0o755);
  write(path.join(t.plugin, "native/src/pagesurface.cpp"), "int y;\n");
  const before = tree(t.dir);
  const r = t.step({ STUB_MV_FAIL: "1" });
  assert.notEqual(r.code, 0);
  assert.deepEqual(tree(t.dir), before, "the old install, untouched");
  assert.equal(fs.readFileSync(path.join(t.dir, "miharchy-webview"), "utf8"), "helper\n");
  assert.ok(!fs.existsSync(t.dir + ".prev"));
  assert.equal(t.step().code, 0, "the next run installs it");
});

test("a run killed between the two renames is repaired by the next one", () => {
  const t = fakeNative();
  write(path.join(t.dir + ".prev", "miharchy-webview"), "helper\n", 0o755);
  assert.notEqual(t.step({ STUB_MV_FAIL: "1" }).code, 0);
  assert.equal(fs.readFileSync(path.join(t.dir, "miharchy-webview"), "utf8"), "helper\n", "the only copy came back");
  assert.ok(!fs.existsSync(t.dir + ".prev"));
});

test("a build that fails after a killed run still restores the previous install first", () => {
  const t = fakeNative();
  write(path.join(t.dir + ".prev", "miharchy-webview"), "helper\n", 0o755);
  assert.notEqual(t.step({ STUB_CMAKE_FAIL: "1" }).code, 0);
  assert.ok(fs.existsSync(path.join(t.dir, "miharchy-webview")), "back before the build ran");
});

test("a stale .prev that cannot be deleted stops the swap with the live install in place", () => {
  const t = fakeNative();
  assert.equal(t.step().code, 0);
  write(path.join(t.dir + ".prev", "x"), "stale\n");
  fs.chmodSync(t.dir + ".prev", 0o500);
  write(path.join(t.plugin, "native/src/pagesurface.cpp"), "int y;\n");
  const r = t.step();
  fs.chmodSync(t.dir + ".prev", 0o700);
  if (process.getuid() === 0) return;
  assert.notEqual(r.code, 0);
  assert.ok(fs.existsSync(t.module), "the live install stays at its path, not nested in .prev");
  assert.ok(!fs.existsSync(path.join(t.dir + ".prev", path.basename(t.dir))));
});
