// Open in WebView (#98): the W command, miharchy-webview's output, and Setup's "WebView login" step.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");
const C = require("./load")("Commands.js");
const B = require("./load")("Browse.js");
const S = require("./load")("Setup.js");

const run = (argv, env) => execFileSync(argv[0], argv.slice(1), { encoding: "utf8", env });
const finish = (s, id, text) => S.reduce(S.reduce(s, { type: "start", id }), { type: "finish", id, text });
const W = C.keyEvent("W".charCodeAt(0), "W", 0);

function write(file, text, mode) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, text, mode ? { mode } : undefined);
}

test("W opens a source in the WebView, from the source list and from a source", () => {
  assert.equal(C.dispatch({ palette: false, view: "sources" }, W), "source.webview");
  assert.equal(C.dispatch({ palette: false, view: "source" }, W), "source.webview");
  assert.notEqual(C.dispatch({ palette: false, view: "library" }, W), "source.webview");
});

// A HOME with or without a stub helper that prints noise on stderr, as Chromium does, then its JSON line.
function home(helper) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-webview-"));
  if (helper) write(path.join(dir, B.WEBVIEW_HELPER), "#!/bin/sh\n" + helper, 0o755);
  return (url) => B.webviewResult(run(B.webviewCommand(url), { ...process.env, HOME: dir }));
}

test("without the helper, Open in WebView names the Setup step", () => {
  const r = home(null)("https://example.com");
  assert.equal(r.result, undefined);
  assert.match(r.message, /Setup step "WebView login"/);
  assert.equal(B.WEBVIEW_HELPER, S.WEBVIEW_HELPER, "Browse runs what Setup builds");
});

test("the helper's JSON line becomes the payload for source.setCookies, whatever it printed on stderr", () => {
  const line = JSON.stringify({ url: "https://auth.example.com/done", userAgent: "Mozilla/5.0 Chrome/140", cookies: [{ name: "cf_clearance", value: "v", domain: ".example.com", path: "/", expires: null, secure: true, httpOnly: true }] });
  const r = home("echo 'js: Uncaught {oops}' >&2\nprintf '%s\\n' '" + line + "'\n")("https://www.example.com");
  assert.deepEqual(r.result, JSON.parse(line));
  const source = { id: "42", name: "Example (EN)", baseUrl: "https://www.example.com" };
  assert.deepEqual(B.setCookiesPayload(source, r.result), {
    route: "source.setCookies",
    body: { source: "42", url: "https://www.example.com", userAgent: "Mozilla/5.0 Chrome/140", cookies: r.result.cookies }
  });
  // The URL reaches the helper as one argument.
  assert.deepEqual(home("printf '{\"userAgent\":\"%s\",\"cookies\":[]}\\n' \"$1\"\n")("https://x.test/a b;c").result, { userAgent: "https://x.test/a b;c", cookies: [] });
});

test("a helper that fails or prints no JSON saves nothing and says so", () => {
  assert.match(home("echo '{\"cookies\":[]}'\nexit 3\n")("https://x.test").message, /status 3; no cookies were saved/);
  assert.match(home("exit 127\n")("https://x.test").message, /status 127.*Qt libraries may be missing/, "a built helper whose libraries are gone is not 'not built'");
  assert.ok(home("echo '{\"userAgent\":\"u\",\"cookies\":[]}'\nkill -SEGV $$\n")("https://x.test").result, "a whole JSON line counts though teardown crashed");
  assert.match(home("echo nothing\n")("https://x.test").message, /no cookies Miharchy can read/);
  assert.match(home("echo '{\"userAgent\":\"u\",\"cookies\":[]'\n")("https://x.test").message, /no cookies Miharchy can read/, "a cut line");
  assert.match(B.webviewResult("").message, /status unknown/);
});

test("the source list carries each source's site, and none for the local source", () => {
  const s = B.sources({ state: "ok", data: { sources: [{ id: "0", displayName: "Local source", lang: "localsourcelang" }, { id: "7", displayName: "A", lang: "en", baseUrl: "https://a.test" }] } }, null, false, true).sources;
  assert.deepEqual(s.map((x) => x.baseUrl), ["https://a.test", ""]);
});

// A plugin with native/ and native/webview, a scratch HOME, and a cmake whose build writes the helper or the module.
function fakePlugin() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-wvsetup-"));
  const plugin = path.join(dir, "plugin");
  write(path.join(plugin, "native/CMakeLists.txt"), "project(MiharchyNative)\n");
  write(path.join(plugin, "native/webview/CMakeLists.txt"), "project(MiharchyWebView)\n");
  write(path.join(plugin, "native/webview/main.cpp"), "int a;\n");
  write(path.join(plugin, "core/server/miharchy-core.service"), "[Service]\n");
  const home = path.join(dir, "home");
  fs.mkdirSync(home, { recursive: true });
  const bin = path.join(dir, "bin");
  write(path.join(bin, "cmake"), [
    "#!/bin/sh",
    "case \"$1\" in",
    "  -S) [ -n \"$STUB_CMAKE_FAIL\" ] && { echo 'Could NOT find Qt6WebEngineWidgets'; exit 1; }; mkdir -p \"$4\" ;;",
    "  --build) echo helper > \"$2/miharchy-webview\"; chmod +x \"$2/miharchy-webview\"; mkdir -p \"$2/qml/MiharchyNative\" && echo module > \"$2/qml/MiharchyNative/qmldir\" ;;",
    "esac"
  ].join("\n"), 0o755);
  write(path.join(bin, "pkg-config"), "#!/bin/sh\ncase \"$1\" in --modversion) echo 6.12.1 ;; --exists) [ \"$2\" = Qt6WebEngineWidgets ] && [ -n \"$STUB_NO_WEBENGINE\" ] && exit 1; [ \"$2\" = Qt6WebChannel ] && [ -n \"$STUB_NO_WEBCHANNEL\" ] && exit 1; exit 0 ;; esac\n", 0o755);
  write(path.join(bin, "systemctl"), "#!/bin/sh\necho \"$*\" >> \"$HOME/systemctl.log\"\necho disabled\n", 0o755);
  write(path.join(bin, "omarchy-launch-floating-terminal-with-presentation"), "#!/bin/sh\necho \"$1\" > \"$HOME/terminal\"\n", 0o755);
  const env = (extra) => ({ ...process.env, HOME: home, PATH: bin + ":" + process.env.PATH, ...extra });
  const windowDir = path.join(plugin, "window");
  const coreJson = path.join(home, ".config/miharchy/core.json");
  const probe = (extra) => finish(S.initial(), "probe", run(S.probeCommand(path.join(home, "none.json"), "", windowDir, true, coreJson), env(extra)));
  const step = (id, s, extra) => S.parseJob(run(S.runCommand(id, { windowDir, coreConfigPath: coreJson, install: s ? S.status(s, id).command || "" : "" }), env(extra)));
  return { plugin, home, probe, step, helper: path.join(home, S.WEBVIEW_HELPER) };
}

test("the WebView login step installs qt6-webengine and qt6-webchannel in a terminal first, through Omarchy", () => {
  const t = fakePlugin();
  const s = t.probe({ STUB_NO_WEBENGINE: "1", STUB_NO_WEBCHANNEL: "1" });
  const st = S.status(s, "webview");
  assert.equal(st.state, "todo");
  assert.equal(st.command, "omarchy-pkg-add qt6-webengine qt6-webchannel");
  assert.equal(S.action(s, "webview"), "confirm");
  assert.equal(t.step("webview", s).code, 0);
  assert.equal(fs.readFileSync(path.join(t.home, "terminal"), "utf8").trim(), "omarchy-pkg-add qt6-webengine qt6-webchannel");
  assert.ok(!fs.existsSync(t.helper), "no build before qt6-webengine and qt6-webchannel are in");
  const after = finish(s, "webview", "\n0\n");
  assert.equal(S.installing(after), true, "Setup checks again every 5 s");
  assert.match(S.status(after, "webview").detail, /Installing in the terminal/);
  const onlyChannel = t.probe({ STUB_NO_WEBCHANNEL: "1" });
  assert.equal(S.status(onlyChannel, "webview").command, "omarchy-pkg-add qt6-webchannel");
  assert.ok(!S.STEPS.find((x) => x.id === "webview").required);
});

test("the helper builds outside the plugin into NATIVE_DIR, and a native page view build keeps it", () => {
  const t = fakePlugin();
  assert.equal(S.status(t.probe(), "webview").state, "todo");
  assert.equal(S.status(t.probe(), "webview").command, undefined, "qt6-webengine is in: Enter builds");
  const failed = t.step("webview", null, { STUB_CMAKE_FAIL: "1" });
  assert.notEqual(failed.code, 0);
  assert.match(failed.output, /Qt6WebEngineWidgets/);
  const r = t.step("webview");
  assert.equal(r.code, 0, r.output);
  assert.ok(fs.statSync(t.helper).mode & 0o100, "an executable helper where Browse looks");
  assert.match(fs.readFileSync(path.join(t.home, "systemctl.log"), "utf8"), /--user try-restart miharchy-core\.service/, "restarts a running core to attach the new helper");
  assert.equal(S.status(t.probe(), "webview").state, "done");
  // The page view's build swaps NATIVE_DIR whole: the helper moves over, and native/webview is not its source.
  assert.equal(t.step("nativePages").code, 0);
  assert.ok(fs.existsSync(t.helper));
  assert.equal(S.status(t.probe(), "webview").state, "done");
  assert.equal(S.status(t.probe(), "nativePages").state, "done");
  write(path.join(t.plugin, "native/webview/main.cpp"), "int b;\n");
  assert.equal(S.status(t.probe(), "nativePages").state, "done");
  assert.equal(S.status(t.probe(), "webview").state, "outdated");
  assert.equal(t.step("webview").code, 0);
  assert.equal(S.status(t.probe(), "webview").state, "done");
});
