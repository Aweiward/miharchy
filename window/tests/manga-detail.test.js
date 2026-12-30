const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_manga_detail.qml drives the real MangaDetail against this stand-in for
// core: three manga in the library, and replies that can be slow or fail.
const runner = "/usr/lib/qt6/bin/qmltestrunner";

const chapter = (id, name, order, downloaded) => ({ id, name, chapterNumber: order, sourceOrder: order, isDownloaded: downloaded, uploadDate: 0 });
const MANGA = {
  1: { description: "A long line of the story. ".repeat(400), chapters: Array.from({ length: 10 }, (_, i) => chapter(100 + i, "Ch." + (i + 1), i + 1, i === 0)) },
  2: { description: "", chapters: Array.from({ length: 12 }, (_, i) => chapter(200 + i, (i === 2 ? "Chàpter " : i ? "Chapter " : "chapter ") + (i + 1), 12 - i, false)) },
  3: { description: "Short.", chapters: [chapter(300, "Ch.1", 1, false)] }
};

test("the manga detail: armed remove, races, selection, description and sort", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, async () => {
  let mode = {}, log = [];
  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (d) => body += d);
    req.on("end", () => {
      const route = req.url.slice("/api/".length);
      const data = body ? JSON.parse(body) : {};
      let reply = {}, wait = 0;
      if (route === "test.mode") mode = data;
      else if (route === "test.log") { reply = { log }; log = []; }
      else if (route === "manga.get") {
        const m = MANGA[data.id];
        reply = { manga: { id: data.id, title: "M" + data.id, source: { displayName: "S" }, sourceId: "1", inLibrary: true, initialized: true, description: m.description, genre: [], meta: [], chapters: m.chapters } };
      } else if (route === "meta.get") {
        if (mode.failMeta) reply = { error: { kind: "server", message: "no meta" } };
        if (mode.slowMeta) wait = 400;
        const owners = (data.queries || []).flatMap((q) => q.owners || []);
        if (!reply.error) reply = { metas: owners.includes(2) ? [{ scope: "manga", key: "miharchy.chapterSort", value: "alphabet" }, { scope: "manga", key: "miharchy.chapterSortDirection", value: "asc" }] : [] };
      } else if (/^(manga\.update|download\.delete|download\.enqueue|meta\.set|meta\.delete)$/.test(route)) {
        log.push({ route, body: data });
        if (route === "manga.update") reply = { mangas: [{ id: data.ids[0], inLibrary: data.inLibrary }] };
        if (route === "download.delete" && mode.failDelete) reply = { error: { kind: "server", message: "disk full" } };
        if (route === "download.delete" && mode.slowDelete) wait = 500;
      }
      setTimeout(() => {
        res.statusCode = reply.error ? 502 : 200;
        res.setHeader("content-type", "application/json");
        res.end(JSON.stringify(reply));
      }, wait);
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-detail-"));
  try {
    const file = path.join(dir, "tst_manga_detail.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_manga_detail.qml"), "utf8")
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
