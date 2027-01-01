const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_source_display.qml drives the real BrowseView against this stand-in
// for core. Each source pages popular its own way: S9 three pages of 20,
// every third manga in the library; S8 twenty pages, all in the library; S7
// the same five manga forever; S6 five pages, none in the library.
const runner = "/usr/lib/qt6/bin/qmltestrunner";
const range = (from, n) => Array.from({ length: n }, (_, i) => from + i);
const sources = {
  9: (page) => ({ ids: range((page - 1) * 20 + 1, 20), inLibrary: (id) => id % 3 === 0, last: 3 }),
  8: (page) => ({ ids: range((page - 1) * 20 + 1, 20), inLibrary: () => true, last: 20 }),
  7: () => ({ ids: range(1, 5), inLibrary: () => false, last: Infinity }),
  6: (page) => ({ ids: range((page - 1) * 20 + 1, 20), inLibrary: () => false, last: 5 })
};

test("the source grid hides library manga, switches its display and pages", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, async () => {
  let meta = {}, pages = 0, saves = 0;
  const server = http.createServer((req, res) => {
    let text = "";
    req.on("data", (d) => text += d);
    req.on("end", () => {
      const route = req.url.slice("/api/".length), body = JSON.parse(text || "{}");
      let reply = {};
      if (route === "test.reset") ({ meta, pages, saves } = { meta: body.meta, pages: 0, saves: 0 });
      else if (route === "test.counts") reply = { pages, saves, display: meta["miharchy.sourceDisplay"], hide: meta["miharchy.hideInLibrary"] };
      else if (route === "source.list") reply = { sources: Object.keys(sources).map((id) => ({ id, name: "S" + id, displayName: "S" + id, lang: "en" })) };
      else if (route === "source.popular") {
        pages++;
        const p = sources[body.source](body.page);
        reply = { mangas: p.ids.map((id) => ({ id, title: "Manga " + id, inLibrary: p.inLibrary(id) })), hasNextPage: body.page < p.last };
      } else if (route === "meta.set") body.metas.forEach((m) => { meta[m.key] = m.value; if (m.key !== "miharchy.lastUsedSource") saves++; });
      else if (route === "meta.get") reply = { metas: Object.keys(meta).map((key) => ({ scope: "global", key, value: meta[key] })) };
      res.setHeader("content-type", "application/json");
      res.end(JSON.stringify(reply));
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-source-"));
  try {
    const file = path.join(dir, "tst_source_display.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_source_display.qml"), "utf8")
      .replaceAll("@WINDOW@", pathToFileURL(path.join(__dirname, "..")).href)
      .replaceAll("@URL@", `http://127.0.0.1:${server.address().port}`));
    const child = spawn(runner, ["-import", path.join(__dirname, "qml-stubs"), "-input", file], {
      env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
      timeout: 120000
    });
    let out = "";
    child.stdout.on("data", (d) => out += d);
    child.stderr.on("data", (d) => out += d);
    const status = await new Promise((done) => child.on("close", done));
    assert.equal(status, 0, out);
    assert.doesNotMatch(out, /TypeError|ReferenceError|Binding loop/);
  } finally {
    server.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
