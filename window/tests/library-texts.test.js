const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_library_texts.qml drives the real LibraryView and MangaDetail against
// this stand-in for core: each edit puts a new word in the manga's texts.
const runner = "/usr/lib/qt6/bin/qmltestrunner";

test("an edit in the detail reaches the library's search", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, async () => {
  let description = "plain", fetches = 0;
  const manga = () => ({ id: 1, title: "Aa", meta: [], genre: [], sourceId: "0" });
  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (d) => body += d);
    req.on("end", () => {
      const route = req.url.slice("/api/".length);
      let reply = {};
      if (route === "library.texts") {
        fetches++;
        reply = { mangas: [{ id: 1, description, notes: "" }] };
      } else if (route === "meta.set") description = "noted";
      else if (route === "manga.update") description = "timed";
      else if (route === "manga.refresh") {
        description = "refreshed";
        reply = { manga: manga(), chapters: [] };
      } else if (route === "manga.get") reply = { manga: Object.assign(manga(), { chapters: [] }) };
      else if (route === "test.fetches") reply = { fetches };
      else if (route === "meta.get") reply = { metas: [] };
      res.setHeader("content-type", "application/json");
      res.end(JSON.stringify(reply));
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-texts-"));
  try {
    const file = path.join(dir, "tst_library_texts.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_library_texts.qml"), "utf8")
      .replaceAll("@WINDOW@", pathToFileURL(path.join(__dirname, "..")).href)
      .replaceAll("@URL@", `http://127.0.0.1:${server.address().port}`));
    const child = spawn(runner, ["-import", path.join(__dirname, "qml-stubs"), "-input", file], {
      env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
      timeout: 60000
    });
    let out = "";
    child.stdout.on("data", (d) => out += d);
    child.stderr.on("data", (d) => out += d);
    const status = await new Promise((done) => child.on("close", done));
    assert.equal(status, 0, out);
  } finally {
    server.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
