// node scan-parity.js <scan_parity binary> [page.jpg ...]: scan::analyze (native/src/scan.h) and Scan.analyze
// (window/Scan.js) give the same answer for drawn pages and for real pages read as the scan reads them.
const assert = require("node:assert/strict");
const { execFileSync, spawnSync } = require("node:child_process");
const Scan = require("../../window/tests/load")("Scan.js");
const [bin, ...jpegs] = process.argv.slice(2);

function page(w, h, draw) {
  const px = new Uint8Array(w * h * 4);
  let seed = 7;
  const noise = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const v = draw(x, y, noise);
    px.set([v, v, Math.min(255, v + 3), 255], (y * w + x) * 4);
  }
  return px;
}
const art = (x, y, n) => 40 + Math.round(170 * ((x * 7 + y * 13) % 97) / 97 + 10 * n());
const cases = {
  "white margins": [180, 256, (x, y, n) => (x < 20 || x >= 165 || y < 30 || y >= 236 ? (n() < 0.03 ? 120 : 250) : art(x, y, n))],
  "black margins": [180, 256, (x, y, n) => (x < 12 || y >= 240 ? 10 : art(x, y, n))],
  "no margin": [180, 256, art],
  "flat paper": [180, 256, (x, y, n) => 200 + Math.round(20 * n())],
  "wide spread": [256, 180, (x, y, n) => (x < 10 || x >= 246 ? 252 : x === 128 ? 250 : art(x, y, n))],
  "mostly white": [180, 256, (x, y, n) => (x > 80 && x < 100 && y > 100 && y < 120 ? 30 : 245)],
};
const native = (px, w, h) => JSON.parse(execFileSync(bin, [String(w), String(h)], { input: px }).toString());
for (const [name, [w, h, draw]] of Object.entries(cases)) {
  const px = page(w, h, draw);
  assert.deepEqual(native(px, w, h), Scan.analyze(px, w, h), name);
}
for (const f of jpegs) {
  const run = spawnSync(bin, ["--jpeg", f], { maxBuffer: 1 << 24 });
  assert.equal(run.status, 0, f + ": not read");
  const [w, h] = run.stderr.toString().trim().split(" ").map(Number);
  const px = new Uint8Array(run.stdout);
  assert.deepEqual(native(px, w, h), Scan.analyze(px, w, h), f);
}
console.log("scan parity: " + Object.keys(cases).length + " drawn pages, " + jpegs.length + " real pages");
