"use strict";

// Independent Mihon v0.21.3 tap-zone oracle derived directly from Mihon's
// ViewerNavigation.kt, LNavigation.kt, KindlishNavigation.kt, EdgeNavigation.kt,
// RightAndLeftNavigation.kt, DisabledNavigation.kt, RectFExtensions.kt,
// PagerConfig.kt, WebtoonConfig.kt, PagerViewer.kt, and WebtoonViewer.kt.
// Intentionally does NOT import window/Reader.js or window/ReaderHud.js.

const SEED = 0x4d69686f; // "Miho"
const MODES = ["paged-rtl", "paged-ltr", "paged-vertical", "webtoon", "continuous-vertical"];
const LAYOUTS = ["default", "l", "kindle", "edge", "rightLeft", "disabled"];
const INVERSIONS = ["none", "horizontal", "vertical", "both"];

// RectF regions: [left, top, right, bottom, NavigationRegion]
const MIHON_REGIONS = {
  l: [
    [0, 0.33, 0.33, 0.66, "PREV"],
    [0, 0, 1, 0.33, "PREV"],
    [0.66, 0.33, 1, 0.66, "NEXT"],
    [0, 0.66, 1, 1, "NEXT"],
  ],
  kindle: [
    [0.33, 0.33, 1, 1, "NEXT"],
    [0, 0.33, 0.33, 1, "PREV"],
  ],
  edge: [
    [0, 0, 0.33, 1, "NEXT"],
    [0.33, 0.66, 0.66, 1, "PREV"],
    [0.66, 0, 1, 1, "NEXT"],
  ],
  rightLeft: [
    [0, 0, 0.33, 1, "LEFT"],
    [0.66, 0, 1, 1, "RIGHT"],
  ],
  disabled: [],
};

function defaultNav(readingMode) {
  return readingMode === "paged-rtl" || readingMode === "paged-ltr" ? "rightLeft" : "l";
}

function invertRect(rect, invert) {
  const h = invert === "horizontal" || invert === "both";
  const v = invert === "vertical" || invert === "both";
  return [
    h ? 1 - rect[2] : rect[0],
    v ? 1 - rect[3] : rect[1],
    h ? 1 - rect[0] : rect[2],
    v ? 1 - rect[1] : rect[3],
    rect[4],
  ];
}

// Returns { nav, region, delta } where delta is +1 (next/scrollDown), -1 (prev/scrollUp), or 0 (menu/none).
function mihonAction(readingMode, layout, invert, x, y, w, h) {
  const nav = layout === "default" ? defaultNav(readingMode) : layout;
  const regions = MIHON_REGIONS[nav] || [];
  const fx = x / w;
  const fy = y / h;
  let region = "MENU";
  for (const raw of regions) {
    const r = invertRect(raw, invert || "none");
    if (fx >= r[0] && fx < r[2] && fy >= r[1] && fy < r[3]) {
      region = r[4];
      break;
    }
  }
  const isStrip = readingMode === "webtoon" || readingMode === "continuous-vertical";
  let delta = 0;
  if (region === "NEXT") delta = 1;
  else if (region === "PREV") delta = -1;
  else if (region === "LEFT") delta = isStrip ? -1 : readingMode === "paged-rtl" ? 1 : -1;
  else if (region === "RIGHT") delta = isStrip ? 1 : readingMode === "paged-rtl" ? -1 : 1;
  return { nav, region, delta };
}

function mulberry32(seed) {
  let a = seed >>> 0;
  return function next() {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function pointInRect(x, y, rect) {
  return x >= rect.x && x < rect.x + rect.w && y >= rect.y && y < rect.y + rect.h;
}

// Generates deterministic grid + exact zone boundaries + every HUD control center + seeded random points.
function generatePoints(w, h, controlRects, seed = SEED, randCount = 48) {
  const pts = [];
  const xFracs = [0.02, 0.16, 0.325, 0.335, 0.5, 0.655, 0.665, 0.84, 0.98];
  const yFracs = [0.02, 0.16, 0.325, 0.335, 0.5, 0.655, 0.665, 0.84, 0.98];
  for (const yf of yFracs) {
    for (const xf of xFracs) {
      pts.push({ tag: "grid", x: Math.round(w * xf), y: Math.round(h * yf) });
    }
  }
  for (const c of controlRects || []) {
    pts.push({ tag: "ctrl:" + c.name, x: Math.round(c.x + c.w / 2), y: Math.round(c.y + c.h / 2), ctrl: c.name });
  }
  const rng = mulberry32(seed);
  for (let i = 0; i < randCount; i++) {
    const rx = Math.floor(rng() * (w - 2)) + 1;
    // Concentrate half of random points in top/bottom 48px edge bands where HUD bars sit.
    const ry = i % 2 === 0
      ? (i % 4 === 0 ? Math.floor(rng() * 46) + 1 : h - 1 - Math.floor(rng() * 46))
      : Math.floor(rng() * (h - 2)) + 1;
    pts.push({ tag: "rand#" + i, x: rx, y: ry });
  }
  return pts;
}

module.exports = {
  SEED,
  MODES,
  LAYOUTS,
  INVERSIONS,
  mihonAction,
  mulberry32,
  pointInRect,
  generatePoints,
};
