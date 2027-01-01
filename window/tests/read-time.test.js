const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_read_time.qml drives the real reader and Statistics against this
// stand-in for core: the first page list fails, and a save answers late.
const runner = "/usr/lib/qt6/bin/qmltestrunner";

test("only shown pages count as reading time, and Statistics waits for it", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, async () => {
  const log = [];
  let phase = "", lists = 0;
  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (d) => body += d);
    req.on("end", () => {
      const route = req.url.slice("/api/".length);
      const data = body ? JSON.parse(body) : {};
      let reply = {}, wait = 0;
      if (route === "test.mark") phase = data.name;
      else if (route === "meta.get") reply = { metas: [] };
      else if (route === "chapter.pages") {
        if (++lists === 1) reply = { error: { kind: "source", message: "down" } };
        else reply = { pages: ["/api/page/2/0", "/api/page/2/1", "/api/page/2/2"], chapter: { id: 2, isRead: false, lastPageRead: 0 } };
      } else if (route === "chapter.update") {
        wait = 200;
        log.push({ phase, event: "save", body: data });
      } else if (route === "stats.get") log.push({ phase, event: "stats" });
      setTimeout(() => {
        if (route === "chapter.update") log.push({ phase, event: "saved" });
        res.statusCode = reply.error ? 502 : 200;
        res.setHeader("content-type", "application/json");
        res.end(JSON.stringify(reply));
      }, wait);
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-readtime-"));
  try {
    const file = path.join(dir, "tst_read_time.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_read_time.qml"), "utf8")
      .replaceAll("@WINDOW@", pathToFileURL(path.join(__dirname, "..")).href)
      .replaceAll("@URL@", `http://127.0.0.1:${server.address().port}`));
    const child = spawn(runner, ["-import", path.join(__dirname, "qml-stubs"), "-input", file], {
      env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen", MIHARCHY_NATIVE_PAGES: "0" }),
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
  const read = (name) => log.filter((e) => e.phase === name && e.event === "save").reduce((n, e) => n + (e.body.readDurationDelta || 0), 0);
  // 400 ms with pages shown, after 1500 ms on the error screen.
  assert.ok(read("error") > 200 && read("error") < 900, "error: " + read("error") + " " + JSON.stringify(log));
  // 300 ms + 300 ms shown, around 1500 ms under Statistics.
  assert.ok(read("covered") > 400 && read("covered") < 1100, "covered: " + read("covered") + " " + JSON.stringify(log));
  const seen = log.filter((e) => e.phase === "covered").map((e) => e.event);
  const at = seen.indexOf("stats");
  assert.ok(at > 0 && seen.slice(0, at).filter((e) => e === "save").length === seen.slice(0, at).filter((e) => e === "saved").length, "stats asked before a save finished: " + seen);
});
