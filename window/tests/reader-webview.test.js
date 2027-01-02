const test = require("node:test");
const assert = require("node:assert");
const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const { spawn } = require("node:child_process");
const { pathToFileURL } = require("node:url");

// tst_reader_webview.qml drives the real reader against this stand-in for
// core. In the slow phase, core asks for a verification window as the page
// list is asked, long before the reader subscribes, and holds the list.
const runner = "/usr/lib/qt6/bin/qmltestrunner";
const skip = (!fs.existsSync(runner) && "no qmltestrunner") || (!fs.existsSync("/usr/lib/qt6/qml/QtWebSockets/qmldir") && "no qt6-websockets");

// The client's text frames (masked, under 64 KiB), and what is left over.
function frames(buf) {
  const texts = [];
  while (buf.length >= 2) {
    let len = buf[1] & 127, at = 2;
    if (len === 126) {
      if (buf.length < 4) break;
      len = buf.readUInt16BE(2);
      at = 4;
    }
    if (buf.length < at + 4 + len) break;
    const mask = buf.subarray(at, at + 4);
    if ((buf[0] & 15) === 1) texts.push(Buffer.from(buf.subarray(at + 4, at + 4 + len).map((b, i) => b ^ mask[i % 4])).toString());
    buf = buf.subarray(at + 4 + len);
  }
  return { texts, rest: buf };
}

test("a fast open makes no webview socket; a late subscriber still shows the verification hint", { skip }, async () => {
  let phase = "", presenting = false, held = null, askedAt = 0;
  const subscribed = [];
  const sockets = new Set();
  const answer = (res, reply) => {
    res.setHeader("content-type", "application/json");
    res.end(JSON.stringify(reply));
  };
  const pages = { pages: ["/api/page/2/0"], chapter: { id: 2, isRead: false, lastPageRead: 0 } };
  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (d) => body += d);
    req.on("end", () => {
      const route = req.url.slice("/api/".length);
      if (route === "test.mark") {
        const name = JSON.parse(body).name;
        if (name === "release") {
          presenting = false;
          answer(held, pages);
        } else phase = name;
        answer(res, {});
      } else if (route === "chapter.pages") {
        if (phase === "slow") {
          presenting = true;
          askedAt = Date.now();
          held = res;
        } else answer(res, pages);
      } else answer(res, route === "meta.get" ? { metas: [] } : {});
    });
  });
  server.on("upgrade", (req, socket) => {
    sockets.add(socket);
    socket.on("error", () => {});
    const accept = crypto.createHash("sha1").update(req.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
    socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
    let buf = Buffer.alloc(0);
    socket.on("data", (d) => {
      const got = frames(Buffer.concat([buf, d]));
      buf = got.rest;
      for (const text of got.texts) {
        if (JSON.parse(text).subscribe !== "webview") continue;
        subscribed.push({ phase, presenting, after: Date.now() - askedAt });
        // As core's StateFlow does: the current state, once, on subscribe.
        const reply = Buffer.from(JSON.stringify({ topic: "webview", data: { presenting } }));
        socket.write(Buffer.concat([Buffer.from([0x81, reply.length]), reply]));
      }
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-readerwebview-"));
  try {
    const file = path.join(dir, "tst_reader_webview.qml");
    fs.writeFileSync(file, fs.readFileSync(path.join(__dirname, "tst_reader_webview.qml"), "utf8")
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
    for (const s of sockets) s.destroy();
    server.closeAllConnections();
    server.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
  assert.deepEqual(subscribed.map((s) => [s.phase, s.presenting]), [["slow", true]]);
  assert.ok(subscribed[0].after >= 350, "subscribed " + subscribed[0].after + " ms into the load");
});
