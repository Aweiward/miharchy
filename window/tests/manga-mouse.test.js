const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_manga_mouse.qml clicks the real MangaDetail with this stand-in for core.
const runner = "/usr/lib/qt6/bin/qmltestrunner";

const chapter = (id, name, order, downloaded) => ({ id, name, chapterNumber: order, sourceOrder: order, isDownloaded: downloaded, uploadDate: 0 });
const chapters = Array.from({ length: 10 }, (_, i) => chapter(100 + i, "Ch." + (i + 1), i + 1, i === 0));
const manga = { title: "M1", source: { displayName: "S" }, sourceId: "1", inLibrary: true, initialized: true, description: "A long line of the story. ".repeat(40), genre: ["Drama", "Fantasy"], meta: [], categories: [1], chapters };

test("the manga page's and the pane's clicks run the keys' commands, and keep the confirms", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, async () => {
  let log = [];
  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (d) => body += d);
    req.on("end", () => {
      const route = req.url.slice("/api/".length);
      const data = body ? JSON.parse(body) : {};
      let reply = {};
      if (route === "test.log") { reply = { log }; log = []; }
      else if (route === "manga.get" || route === "manga.refresh") reply = { manga: { id: data.id, ...manga } };
      else if (route === "meta.get") reply = { metas: [] };
      else if (/^(meta\.set|manga\.update|download\.delete|download\.enqueue)$/.test(route)) {
        log.push({ route, body: data });
        if (route === "manga.update") reply = { mangas: [{ id: data.ids[0], inLibrary: data.inLibrary !== false, categories: [1, 2] }] };
      }
      res.setHeader("content-type", "application/json");
      res.end(JSON.stringify(reply));
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-manga-mouse-"));
  try {
    const file = path.join(dir, "tst_manga_mouse.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_manga_mouse.qml"), "utf8")
      .replaceAll("@WINDOW@", pathToFileURL(path.join(__dirname, "..")).href)
      .replaceAll("@URL@", `http://127.0.0.1:${server.address().port}`));
    const child = spawn(runner, ["-import", path.join(__dirname, "qml-stubs"), "-input", file], {
      env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
      timeout: 90000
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
