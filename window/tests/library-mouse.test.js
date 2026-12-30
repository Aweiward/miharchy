const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_library_mouse.qml clicks the real LibraryView, its menus and its bar,
// with a stand-in for core that takes every request.
const runner = "/usr/lib/qt6/bin/qmltestrunner";

test("the Library's clicks keep the keys, the confirms and the layout", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, async () => {
  const server = http.createServer((req, res) => {
    req.resume();
    req.on("end", () => {
      res.setHeader("content-type", "application/json");
      res.end(JSON.stringify(req.url === "/api/meta.get" ? { metas: [] } : req.url === "/api/library.texts" ? { mangas: [] } : {}));
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-mouse-"));
  try {
    const file = path.join(dir, "tst_library_mouse.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_library_mouse.qml"), "utf8")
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
