const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const zlib = require("node:zlib");
const { spawnSync } = require("node:child_process");

const runner = "/usr/lib/qt6/bin/qmltestrunner";

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (c & 1 ? 0xedb88320 : 0);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(tag, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([Buffer.from(tag, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}

// Builds a PNG with a 10% white border around an orange page body, a 4px red
// top/left edge on the content, and a 4px green bottom/right edge on the content.
function writeFramedPng(file, w, h) {
  const mx = Math.round(w * 0.1);
  const my = Math.round(h * 0.1);
  const edge = Math.max(4, Math.round(Math.min(w, h) * 0.02));
  const stride = 1 + w * 3;
  const raw = Buffer.alloc(stride * h);
  for (let y = 0; y < h; y++) {
    const row = y * stride;
    raw[row] = 0;
    for (let x = 0; x < w; x++) {
      let r = 255, g = 140, b = 80;
      if (x < mx || x >= w - mx || y < my || y >= h - my) {
        r = 255; g = 255; b = 255;
      } else if (x < mx + edge || y < my + edge) {
        r = 220; g = 20; b = 20;
      } else if (x >= w - mx - edge || y >= h - my - edge) {
        r = 20; g = 180; b = 20;
      }
      const p = row + 1 + x * 3;
      raw[p] = r; raw[p + 1] = g; raw[p + 2] = b;
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 2; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  const png = Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk("IHDR", ihdr),
    chunk("IDAT", zlib.deflateSync(raw)),
    chunk("IEND", Buffer.alloc(0))
  ]);
  fs.writeFileSync(file, png);
}

test("QML pager renders the full cropped content of a small page in screen and width fit", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-crop-"));
  try {
    const small = path.join(tmp, "small.png");
    const big = path.join(tmp, "big.png");
    const bigUnknown = path.join(tmp, "big-unknown.png");
    writeFramedPng(small, 400, 600);
    writeFramedPng(big, 2000, 3000);
    fs.copyFileSync(big, bigUnknown);
    const mod = path.join(tmp, "CropFixture");
    fs.mkdirSync(mod);
    fs.writeFileSync(path.join(mod, "qmldir"), "module CropFixture\nsingleton CropFixture 1.0 CropFixture.qml\n");
    fs.writeFileSync(path.join(mod, "CropFixture.qml"), [
      "pragma Singleton",
      "import QtQml",
      "QtObject {",
      `  readonly property string smallUrl: ${JSON.stringify("file://" + small)}`,
      `  readonly property string bigUrl: ${JSON.stringify("file://" + big)}`,
      `  readonly property string bigUnknownUrl: ${JSON.stringify("file://" + bigUnknown)}`,
      "}"
    ].join("\n") + "\n");

    const run = spawnSync(runner, [
      "-import", path.join(__dirname, "qml-stubs"),
      "-import", tmp,
      "-input", path.join(__dirname, "tst_reader_crop.qml")
    ], {
      env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen", MIHARCHY_NATIVE_PAGES: "0" }),
      encoding: "utf8",
      timeout: 60000
    });
    assert.equal(run.status, 0, run.stdout + run.stderr);
    assert.doesNotMatch(run.stdout + run.stderr, /TypeError|ReferenceError|Binding loop/);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
