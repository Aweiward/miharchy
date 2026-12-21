"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = require("./load");
const Oracle = require("./mihon-oracle");

const shared = new Map();
const R = load("Reader.js", shared);
const Hud = load("ReaderHud.js", shared);

const W = 1440;
const H = 900;

// Exact 1440x900 HUD control rectangles observed in the real window (step 0).
const HUD_CONTROLS = [
  { name: "hudBackBtn", x: 12, y: 6, w: 53, h: 23 },
  { name: "hudChaptersBtn", x: 1203, y: 6, w: 66, h: 23 },
  { name: "hudBookmarkBtn", x: 1274, y: 6, w: 84, h: 23 },
  { name: "hudSettingsBtn", x: 1362, y: 6, w: 66, h: 23 },
  { name: "hudPrevChapterBtn", x: 12, y: 869, w: 53, h: 23 },
  { name: "hudScrubber_left", x: 74, y: 862, w: 340, h: 38 },
  { name: "hudScrubber_mid", x: 414, y: 862, w: 340, h: 38 },
  { name: "hudScrubber_right", x: 754, y: 862, w: 340, h: 38 },
  { name: "hudNextChapterBtn", x: 1152, y: 869, w: 53, h: 23 },
  { name: "hudModeBtn", x: 1217, y: 869, w: 33, h: 23 },
  { name: "hudFitBtn", x: 1255, y: 869, w: 79, h: 23 },
  { name: "hudZoomOutBtn", x: 1339, y: 869, w: 20, h: 23 },
  { name: "hudZoomResetBtn", x: 1364, y: 869, w: 40, h: 23 },
  { name: "hudZoomInBtn", x: 1408, y: 869, w: 20, h: 23 },
];

function miharchyDelta(readingMode, layout, invert, x, y) {
  const values = {
    tapZonesPaged: layout,
    tapInvertPaged: invert,
    tapZonesWebtoon: layout,
    tapInvertWebtoon: invert,
  };
  const cmd = R.tapZone(readingMode, x, y, W, H, values);
  if (!cmd) return 0;
  if (cmd === "reader.halfDown") return 1;
  if (cmd === "reader.halfUp") return -1;
  if (cmd === "reader.left") return R.delta(readingMode, "left");
  if (cmd === "reader.right") return R.delta(readingMode, "right");
  throw new Error("unexpected command: " + cmd);
}

function controlAt(x, y) {
  for (const c of HUD_CONTROLS) {
    if (Oracle.pointInRect(x, y, c)) return c;
  }
  return null;
}

test("generated click proof: every mode, layout, inversion, point (grid + boundaries + controls + seeded random), and HUD state matches Mihon v0.21.3 oracle", () => {
  const points = Oracle.generatePoints(W, H, HUD_CONTROLS, Oracle.SEED, 55);
  let checks = 0;

  for (const mode of Oracle.MODES) {
    for (const layout of Oracle.LAYOUTS) {
      for (const invert of Oracle.INVERSIONS) {
        for (const pt of points) {
          const expected = Oracle.mihonAction(mode, layout, invert, pt.x, pt.y, W, H);
          const hitCtrl = controlAt(pt.x, pt.y);

          // 1. HUD hidden: click always routes to page tap zone
          {
            const hud = Hud.initial();
            const ctrlTakes = hitCtrl !== null && Hud.controlReady(hud, pt.x, pt.y);
            assert.equal(ctrlTakes, false, `hidden HUD control stole click at (${pt.x},${pt.y}) [${pt.tag}]`);
            const actual = miharchyDelta(mode, layout, invert, pt.x, pt.y);
            assert.equal(
              actual,
              expected.delta,
              `hidden mismatch mode=${mode} layout=${layout} inv=${invert} pt=(${pt.x},${pt.y}) [${pt.tag}] region=${expected.region}`
            );
            checks++;
          }

          // 2. HUD shown & unarmed (pointer dwelled at pt without aiming): control MUST pass through to page
          {
            let hud = Hud.initial();
            if (Hud.edgeHit(pt.y, H) !== null) {
              hud = Hud.reduce(hud, { type: "pointer", x: pt.x, y: pt.y, height: H, movedPx: 2 });
              hud = Hud.reduce(hud, { type: "dwell" });
              assert.equal(hud.shown, true, `edge dwell failed to show at (${pt.x},${pt.y})`);
              assert.equal(hud.armed, false, `edge dwell must start unarmed at (${pt.x},${pt.y})`);
            }
            const ctrlTakes = hitCtrl !== null && Hud.controlReady(hud, pt.x, pt.y);
            assert.equal(
              ctrlTakes,
              false,
              `shown_unarmed control ${hitCtrl && hitCtrl.name} STOLE click at (${pt.x},${pt.y}) [${pt.tag}] mode=${mode} layout=${layout} inv=${invert}`
            );
            const actual = miharchyDelta(mode, layout, invert, pt.x, pt.y);
            assert.equal(
              actual,
              expected.delta,
              `shown_unarmed mismatch mode=${mode} layout=${layout} inv=${invert} pt=(${pt.x},${pt.y}) [${pt.tag}]`
            );
            checks++;
          }

          // 3. HUD shown & armed (explicit i/right-click or aimed >= 4px): control MUST press if inside control, else empty bar passes through to page
          {
            const hud = Hud.reduce(Hud.initial(), { type: "show" });
            assert.equal(hud.shown, true);
            assert.equal(hud.armed, true);
            const ctrlTakes = hitCtrl !== null && Hud.controlReady(hud, pt.x, pt.y);
            if (hitCtrl !== null) {
              assert.equal(
                ctrlTakes,
                true,
                `shown_armed control ${hitCtrl.name} MISSED click at (${pt.x},${pt.y}) [${pt.tag}]`
              );
            } else {
              assert.equal(ctrlTakes, false);
              const actual = miharchyDelta(mode, layout, invert, pt.x, pt.y);
              assert.equal(
                actual,
                expected.delta,
                `shown_armed empty-bar mismatch mode=${mode} layout=${layout} inv=${invert} pt=(${pt.x},${pt.y}) [${pt.tag}]`
              );
            }
            checks++;
          }
        }
      }
    }
  }
  assert.ok(checks >= 50000, "expected >= 50,000 generated assertions, ran " + checks);
});

test("double-click zoom toggles 1 <-> 2, zooms around focal point, and restoreTap preserves concurrent async updates", () => {
  assert.equal(R.doubleClickZoom(1), 2);
  assert.equal(R.doubleClickZoom(2), 1);
  assert.equal(R.doubleClickZoom(1.5), 1);
  // Focal point at y=250 on a 900px page zoomed 1x -> 2x (1800px) keeps spot under y=250
  assert.equal(R.zoomedAt(0, 900, 900, 1800, 250), 250);
  // Default focal (omitted) preserves center (y=450)
  assert.equal(R.zoomedAt(0, 900, 900, 1800), 450);

  // restoreTap restores turn fields while keeping async bookmarked/saved state intact
  const chs = [{ id: 1, name: "Ch. 1", number: 1, read: false, bookmarked: false, lastPageRead: 0 }];
  let r = R.reduce(R.open(1, chs, 1, "paged-rtl"), {
    type: "pages",
    reply: { state: "ok", data: { chapter: chs[0], pages: ["/api/page/1/0", "/api/page/1/1", "/api/page/1/2"] } },
    config: { url: "http://127.0.0.1:4591", secret: "s" },
  });
  const snap = { page: r.page, half: r.half, read: r.read, edge: r.edge, transition: r.transition };
  r = R.reduce(r, { type: "turn", delta: 1, always: true, offline: false });
  r = R.reduce(r, { type: "bookmarked", chapterId: 1, bookmarked: true });
  const reverted = R.restoreTap(r, snap);
  assert.equal(reverted.page, 0, "page reverted");
  assert.equal(reverted.chapters[0].bookmarked, true, "concurrent bookmark preserved");
});

test("vertical paged spread reports vertical axis and stacks items top to bottom", () => {
  const chs = [{ id: 1, name: "Ch. 1", number: 1, read: false, lastPageRead: 0 }];
  const r0 = R.open(1, chs, 1, "paged-vertical");
  const r = R.reduce(r0, {
    type: "pages",
    reply: { state: "ok", data: { chapter: chs[0], pages: ["/api/page/1/0", "/api/page/1/1"] } },
    config: { url: "http://127.0.0.1:4591", secret: "s" },
  });
  const s = R.spread(r, { dual: false, split: false, sizes: {} }, "screen", { width: 1440, height: 900 }, 1);
  assert.equal(s.axis, "vertical");
  assert.equal(s.items.length, 1);
  assert.equal(Math.round(s.items[0].x), Math.round((s.width - s.items[0].width) / 2));

  const rLtr = R.reduce(R.open(1, chs, 1, "paged-ltr"), {
    type: "pages",
    reply: { state: "ok", data: { chapter: chs[0], pages: ["/api/page/1/0", "/api/page/1/1"] } },
    config: { url: "http://127.0.0.1:4591", secret: "s" },
  });
  assert.equal(R.spread(rLtr, { dual: false, split: false, sizes: {} }, "screen", { width: 1440, height: 900 }, 1).axis, "horizontal");
});
