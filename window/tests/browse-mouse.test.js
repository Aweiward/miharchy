const { test, describe } = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_browse_mouse.qml clicks the real BrowseView and ExtensionsView with this
// stand-in for core. Source 1 has filters, settings and two saved searches;
// source 3 fails.
const runner = "/usr/lib/qt6/bin/qmltestrunner";
const sources = [1, 2, 3].map((n) => ({ id: String(n), name: "S" + n, displayName: "S" + n, lang: "en", supportsLatest: true, isConfigurable: true, baseUrl: "https://s" + n + ".invalid" }));
const extension = (n, more) => ({ pkgName: "x" + n, name: "X" + n, lang: "en", versionName: "1." + n, versionCode: n, contentWarning: "SAFE", storeIndexUrl: "https://r.invalid/index.json", ...more });
const extensions = [
  extension(1, { isInstalled: true, hasUpdate: true, sources: sources.slice(0, 1) }),
  extension(2, { isInstalled: true, sources: sources.slice(0, 2) }),
  extension(3, { isInstalled: false })
];
const saved = [{ source: "1", name: "First", query: "one", filters: [] }, { source: "1", name: "Second", query: "two", filters: [{ name: "Done", kind: "bool", value: true }] }];
const start = { "miharchy.savedSearches": JSON.stringify(saved), "miharchy.feed": JSON.stringify([{ source: "1", savedSearch: null }, { source: "2", savedSearch: null }]), "miharchy.repoPreset": "true" };

// Each part runs in a window of its own, with its own core, all at once.
const parts = {
  "the panes' clicks run their keys": ["the_panes_run_their_keys"],
  "the panels' clicks run their keys": ["the_panels_run_their_keys"],
  "the extensions' clicks run their keys": ["the_extensions_run_their_keys"],
  "a click never skips a question, a confirm, a panel or a field": ["a_click_never_skips"],
  "the rows, the fields, the panels and the panes": ["a_field_has_its_buttons", "one_click_opens_a_source", "a_double_click_opens_a_source_once", "a_pin_click_opens_nothing", "rows", "the_segment_opens_the_feed", "the_global_field", "one_click_in_a_panel", "one_pane_under_700"],
  "a click on the open source, and the list's scroll": ["a_click_on_the_open_source_keeps_it", "a_click_keeps_the_lists_scroll"],
  "the double clicks, the keys' side and a new source": ["a_double_click_answers_nothing", "a_double_click_pins_one_source", "a_double_click_on_a_rows_button_is_one_click", "an_armed_remove_ends", "the_side_with_the_keys", "another_source_starts_clean", "back_keeps_the_page_on_its_way"],
  "what outlived its screen, and the notice": ["a_waiting_delete_does_not_stay", "a_config_change_drops_the_note", "the_notice_keeps_the_guards", "try_again_over_hidden_manga", "a_search_everywhere_closes_the_panels", "a_saved_setting_still_loads_the_source_again", "the_header_ends_the_details"],
  "the fields' frames, the answers' keys and the narrow header": ["the_frame_by_the_clear_button", "a_long_saved_name_ends_before_its_icons", "a_click_sends_no_key_of_its_own", "answers_work_with_other_keys", "a_reply_keeps_the_feeds_rows", "the_header_in_a_narrow_window", "the_header_over_one_source", "migrate_a_source_needs_no_key", "a_list_rows_cover_has_the_rows_color"]
};

async function run(part) {
  let meta = {}, log = [], hold = null, held = [];
  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (d) => body += d);
    req.on("end", () => {
      const route = req.url.slice("/api/".length), data = body ? JSON.parse(body) : {};
      let reply = {};
      if (route === "test.reset") { meta = { ...start }; log = []; hold = null; held = []; }
      else if (route === "test.log") { reply = { log }; log = []; }
      // The next reply of a route waits for test.release.
      else if (route === "test.hold") hold = data.route;
      else if (route === "test.release") held.splice(0).forEach((f) => f());
      else log.push({ route, body: data });
      if (route === "source.list") reply = { sources };
      else if (/^source\.(popular|latest|search)$/.test(route)) {
        if (data.source === "3") { res.statusCode = 500; reply = { error: { kind: "failed", message: "no answer" } }; }
        else reply = { mangas: Array.from({ length: 20 }, (_, i) => { const id = Number(data.source) * 1000 + (data.page - 1) * 20 + i; return { id, title: "Manga " + id, inLibrary: i % 5 === 0 }; }), hasNextPage: data.page < 4 };
      }
      else if (route === "source.filters") reply = { filters: [{ type: "checkbox", name: "Done", state: false }, { type: "tristate", name: "Drama", state: 0 }, { type: "text", name: "Author", state: "" }, { type: "select", name: "Kind", values: ["Any", "Long"], state: 0 }] };
      else if (route === "source.settings" || route === "source.setSetting") reply = { settings: [{ key: "hd", type: "switch", title: "HD", value: data.value === true }], ...(route === "source.setSetting" && { accepted: true }) };
      else if (route === "extension.list") reply = { extensions, repos: [{ indexUrl: "https://r.invalid/index.json", name: "Repo" }], errors: [] };
      else if (/^extension\.(install|update|remove)$/.test(route)) reply = { extension: { ...extensions.find((e) => e.pkgName === data.pkgName), isInstalled: route !== "extension.remove", hasUpdate: false } };
      else if (route === "extension.updateAll") reply = { extensions: data.pkgNames.map((p) => ({ ...extensions.find((e) => e.pkgName === p), hasUpdate: false })) };
      else if (route === "meta.set") data.metas.forEach((m) => { meta[m.key] = m.value; });
      else if (route === "meta.get") reply = { metas: Object.keys(meta).filter((k) => !data.keys || data.keys.includes(k)).map((key) => ({ scope: "global", key, value: meta[key] })) };
      const send = () => { res.setHeader("content-type", "application/json"); res.end(JSON.stringify(reply)); };
      if (route === hold) { hold = null; held.push(send); } else send();
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-browse-mouse-"));
  try {
    const file = path.join(dir, "tst_browse_mouse.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_browse_mouse.qml"), "utf8")
      .replaceAll("@WINDOW@", pathToFileURL(path.join(__dirname, "..")).href)
      .replaceAll("@URL@", `http://127.0.0.1:${server.address().port}`));
    const child = spawn(runner, ["-import", path.join(__dirname, "qml-stubs"), "-input", file, ...parts[part].map((f) => "BrowseMouse::test_" + f)], {
      env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
      timeout: 120000
    });
    let out = "";
    child.stdout.on("data", (d) => out += d);
    child.stderr.on("data", (d) => out += d);
    const status = await new Promise((done) => child.on("close", done));
    if (process.env.SHOW) fs.writeFileSync(process.env.SHOW + Object.keys(parts).indexOf(part) + ".log", out);
    assert.equal(status, 0, out);
    assert.doesNotMatch(out, /TypeError|ReferenceError|Binding loop/);
  } finally {
    server.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

test("every test of tst_browse_mouse.qml is in a part", () => {
  const all = [...fs.readFileSync(path.join(__dirname, "tst_browse_mouse.qml"), "utf8").matchAll(/function test_(\w+)\(/g)].map((m) => m[1]).filter((n) => !n.endsWith("_data"));
  assert.deepEqual(Object.values(parts).flat().sort(), all.sort());
});

// The views take clicks while these say the keys are theirs. Without them a view
// that stands alone still works, so only this test would notice.
test("Main gives Browse and Extensions the keys' scope and what blocks it", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  for (const id of ["browseView", "extensionsView"]) {
    const view = main.slice(main.indexOf("id: " + id + "\n")).split("theme: theme\n")[0];
    assert.match(view, /^ +keyScope: root\.overlay\.scope$/m, id);
    assert.match(view, /^ +blocked: root\.overlay\.editing !== "" \|\| root\.paletteOpen \|\| setupView\.confirming$/m, id);
  }
});

describe("Browse's mouse", { concurrency: true, skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  for (const part in parts) test(part, () => run(part));
});
