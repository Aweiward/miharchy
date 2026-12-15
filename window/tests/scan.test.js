const { test } = require("node:test");
const assert = require("node:assert/strict");
const S = require("./load")("Scan.js");

// RGBA bytes of a w x h page: gray(x, y) -> 0..255 for each pixel.
const page = (w, h, gray) => {
  const data = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const v = gray(x, y), i = (y * w + x) * 4;
    data[i] = data[i + 1] = data[i + 2] = v;
    data[i + 3] = 255;
  }
  return data;
};
// Art inside the rect [x0, x1) x [y0, y1), margin elsewhere: a busy
// pattern that never reads as plain.
const framed = (w, h, margin, x0, y0, x1, y1) => page(w, h, (x, y) => x >= x0 && x < x1 && y >= y0 && y < y1 ? 60 + (x * 37 + y * 11) % 120 : margin);
const near = (box, want) => {
  assert.ok(box, "a crop");
  for (const k of Object.keys(want)) assert.ok(Math.abs(box[k] - want[k]) < 0.015, k + ": " + box[k] + " vs " + want[k]);
};

test("a white margin crops on all four sides in paged, the left and right in webtoon", () => {
  const s = S.analyze(framed(100, 140, 255, 10, 14, 90, 126), 100, 140);
  near(s.page, { x: 0.1, y: 0.1, width: 0.8, height: 0.8 });
  near(s.strip, { x: 0.1, y: 0, width: 0.8, height: 1 });
});

test("a black margin crops as a white one does", () => {
  near(S.analyze(framed(100, 140, 0, 8, 7, 92, 133), 100, 140).page, { x: 0.08, y: 0.05, width: 0.84, height: 0.9 });
});

test("each side reads its own margin: white on one, black on another, none on a third", () => {
  const data = page(100, 140, (x, y) => x < 10 ? 255 : x >= 95 ? 0 : y < 14 ? 255 : 60 + (x * 37 + y * 11) % 120);
  near(S.analyze(data, 100, 140).page, { x: 0.1, y: 0.1, width: 0.85, height: 0.9 });
});

test("no side loses more than a quarter of the page", () => {
  near(S.analyze(framed(100, 140, 255, 40, 0, 100, 140), 100, 140).page, { x: 0.25, y: 0, width: 0.75, height: 1 });
});

test("a crop that would keep less than 60% of the page leaves it whole", () => {
  const s = S.analyze(framed(100, 140, 255, 20, 21, 80, 119), 100, 140);
  assert.equal(s.page, null, "0.6 x 0.7 keeps 42%");
  near(s.strip, { x: 0.2, width: 0.6 });
});

test("a mostly white text page stays whole", () => {
  const text = page(100, 140, (x, y) => x >= 22 && x < 78 && y >= 30 && y < 110 && y % 6 < 2 && (x * 7) % 9 < 6 ? 20 : 255);
  assert.equal(S.analyze(text, 100, 140).page, null);
});

test("a page with art to its edges has nothing to crop", () => {
  const s = S.analyze(framed(100, 140, 255, 0, 0, 100, 140), 100, 140);
  assert.deepEqual([s.page, s.strip], [null, null]);
  assert.equal(S.analyze(page(100, 140, () => 255), 100, 140).page, null, "a blank page stays whole");
});

test("scan noise in the margin still crops: grain and a few specks", () => {
  let seed = 7;
  const rand = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
  const data = page(100, 140, (x, y) => {
    if (x >= 10 && x < 90 && y >= 14 && y < 126) return 60 + (x * 37 + y * 11) % 120;
    return rand() < 0.01 ? 30 : 255 - Math.floor(rand() * 25);
  });
  near(S.analyze(data, 100, 140).page, { x: 0.1, y: 0.1, width: 0.8, height: 0.8 });
});

test("a wide page crops each half on its own, in fractions of the whole page", () => {
  const data = page(200, 140, (x, y) => (x >= 10 && x < 92 && y >= 14 && y < 126) || (x >= 104 && x < 196 && y >= 7 && y < 133) ? 60 + (x * 37 + y * 11) % 120 : 255);
  const s = S.analyze(data, 200, 140);
  near(s.halves[0], { x: 0.05, y: 0.1, width: 0.41, height: 0.8 });
  near(s.halves[1], { x: 0.52, y: 0.05, width: 0.46, height: 0.9 });
  assert.equal(S.analyze(framed(100, 140, 255, 10, 14, 90, 126), 100, 140).halves, null, "a tall page has no halves");
});

test("the analysis knows the page's luminance, for Auto levels", () => {
  const s = S.analyze(page(2, 1, (x) => x ? 255 : 0), 2, 1);
  assert.deepEqual(Array.from(S.luminance(page(2, 1, (x) => x ? 255 : 0))), [0, 255]);
  assert.deepEqual([s.width, s.height], [2, 1]);
});

// Auto levels: { black, white } in luminance 0..255 for the part a mode
// shows, null to leave the page as it is.
const rgba = (w, h, color) => {
  const data = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const c = color(x, y), i = (y * w + x) * 4;
    data[i] = c[0]; data[i + 1] = c[1]; data[i + 2] = c[2]; data[i + 3] = 255;
  }
  return data;
};
// Art whose luminance runs evenly from lo to hi.
const ramp = (lo, hi) => (x, y) => lo + ((x * 37 + y * 11) % 100) * (hi - lo) / 99;

test("a muddy page gets its darkest part as the black point and its lightest as the white", () => {
  const s = S.analyze(page(100, 140, ramp(60, 190)), 100, 140);
  assert.deepEqual(s.levels.page, { black: 60, white: 190 });
  assert.deepEqual(s.levels.strip, { black: 60, white: 190 });
});

test("a page that already spans the range is left as it is", () => {
  assert.equal(S.analyze(page(100, 140, ramp(0, 255)), 100, 140).levels.page, null);
  assert.equal(S.analyze(page(100, 140, ramp(20, 235)), 100, 140).levels.page, null, "a range of 215 is not clearly narrow");
  assert.deepEqual(S.analyze(page(100, 140, ramp(25, 225)), 100, 140).levels.page, { black: 25, white: 225 }, "200 is");
});

test("at most 0.5% of the page clips at each end: specks past it move neither point", () => {
  const specks = (n, v) => (x, y) => y * 100 + x < n ? v : ramp(60, 190)(x, y);
  assert.deepEqual(S.analyze(page(100, 140, specks(70, 0)), 100, 140).levels.page, { black: 60, white: 190 }, "70 black pixels of 14000 clip");
  assert.equal(S.analyze(page(100, 140, specks(80, 0)), 100, 140).levels.page.black, 0, "80 are more than 0.5%");
  assert.deepEqual(S.analyze(page(100, 140, specks(70, 255)), 100, 140).levels.page, { black: 60, white: 190 });
});

test("a blank or flat page is left as it is: a stretch would only show its grain", () => {
  assert.equal(S.analyze(page(100, 140, () => 255), 100, 140).levels.page, null);
  assert.equal(S.analyze(page(100, 140, ramp(120, 170)), 100, 140).levels.page, null);
});

test("a color page reads its luminance, one pair of points for all three channels", () => {
  const colors = [[255, 0, 0], [0, 0, 255], [0, 255, 0], [190, 190, 190]];
  const s = S.analyze(rgba(100, 140, (x, y) => colors[(x + y) % 4]), 100, 140);
  assert.deepEqual(s.levels.page, { black: 29, white: 190 }, "red, green and blue each span 0 to 255, their luminance does not");
});

test("levels read the part shown: inside the crop box, and each half on its own", () => {
  const framedMud = page(100, 140, (x, y) => x >= 10 && x < 90 && y >= 14 && y < 126 ? ramp(60, 190)(x, y) : 255);
  assert.deepEqual(S.analyze(framedMud, 100, 140).levels.page, { black: 60, white: 190 }, "the white margin is not the white point");
  const wide = page(200, 140, (x, y) => x < 100 ? ramp(60, 190)(x, y) : ramp(0, 255)(x, y));
  assert.deepEqual(S.analyze(wide, 200, 140).levels.halves, [{ black: 60, white: 190 }, null]);
  assert.equal(S.analyze(framedMud, 100, 140).levels.halves, null, "a tall page has no halves");
});

test("the effect stretches the black point to black and the white point to white, linearly", () => {
  // MultiEffect's shader: (v - 0.5) * (1 + contrast) + 0.5 + brightness.
  const shade = (e, v) => ((v / 255 - 0.5) * (1 + e.contrast) + 0.5 + e.brightness) * 255;
  const e = S.effect({ black: 60, white: 190 });
  assert.ok(Math.abs(shade(e, 60)) < 1e-9 && Math.abs(shade(e, 190) - 255) < 1e-9);
  assert.ok(Math.abs(shade(e, 125) - 127.5) < 1e-9, "the middle stays the middle");
  assert.equal(S.effect(null), null);
});

// Smart background: the edge color, or "" for the theme.
const rgb = (w, h, f) => {
  const data = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const [r, g, b] = f(x, y), i = (y * w + x) * 4;
    data[i] = r; data[i + 1] = g; data[i + 2] = b; data[i + 3] = 255;
  }
  return data;
};

test("smart background: a white edge is white, a dark edge is that dark, a plain color is itself", () => {
  assert.equal(S.background(rgb(100, 140, () => [255, 255, 255]), 100, 140), "#ffffff");
  assert.equal(S.background(rgb(100, 140, () => [10, 12, 14]), 100, 140), "#0a0c0e");
  assert.equal(S.background(rgb(100, 140, () => [200, 180, 120]), 100, 140), "#c8b478", "six edge points that agree and are not white");
});

test("smart background: edges that disagree, or a page too small to read, keep the theme", () => {
  assert.equal(S.background(rgb(100, 140, (x, y) => y < 70 ? [255, 255, 255] : [5, 5, 5]), 100, 140), "", "white top, dark bottom");
  assert.equal(S.background(rgb(100, 140, (x) => x < 50 ? [255, 255, 255] : [5, 5, 5]), 100, 140), "", "white left, dark right");
  assert.equal(S.background(rgb(100, 140, (x, y) => y < 70 ? [5, 5, 5] : [240, 240, 240]), 100, 140), "", "dark top, light (not white) bottom");
  assert.equal(S.background(rgb(100, 140, (x, y) => x < 3 && y > 100 ? [250, 250, 250] : [5, 5, 5]), 100, 140), "", "one light corner");
  const clear = new Uint8ClampedArray(100 * 140 * 4);
  assert.equal(S.background(clear, 100, 140), "", "a transparent edge");
  assert.equal(S.background(rgb(4, 4, () => [0, 0, 0]), 4, 4), "");
  assert.equal(S.analyze(rgb(100, 140, () => [255, 255, 255]), 100, 140).background, "#ffffff", "analyze carries it, once per page");
});

test("smart background: a webtoon page, 20 px wide in the thumbnail, white margins and art between", () => {
  const w = 20, h = 256;
  const strip = rgb(w, h, (x, y) => x < 2 || x > 17 ? [255, 255, 255] : [30 + y % 90, 80, 200]);
  assert.equal(S.background(strip, w, h), "#ffffff");
  const dark = rgb(w, h, (x, y) => x < 2 || x > 17 ? [8, 8, 8] : [30 + y % 90, 80, 200]);
  assert.equal(S.background(dark, w, h), "#080808");
});

test("smart background in the strip: the side margins decide, the top and bottom rows do not", () => {
  const w = 20, h = 256;
  // White margins thinner than a thumbnail pixel blend with the art; art runs to the top and bottom.
  const blend = rgb(w, h, (x, y) => x === 0 || x === 19 ? [214, 239, 245] : [40, 90, 200]);
  assert.equal(S.sideBackground(blend, w, h), "#ffffff", "near white");
  assert.equal(S.background(blend, w, h), "", "the page rules find the edges disagree");
  assert.equal(S.sideBackground(rgb(w, h, (x) => x === 0 || x === 19 ? [8, 8, 8] : [40, 90, 200]), w, h), "#080808");
  assert.equal(S.sideBackground(rgb(w, h, (x, y) => x === 0 ? [255, 255, 255] : [8, 8, 8]), w, h), "", "left white, right dark");
  assert.equal(S.sideBackground(rgb(w, h, (x, y) => y < 128 ? [255, 255, 255] : [8, 8, 8]), w, h), "", "margin changes down the page");
  assert.equal(S.sideBackground(new Uint8ClampedArray(w * h * 4), w, h), "", "transparent");
  assert.equal(S.analyze(blend, w, h).sideBackground, "#ffffff");
});

// Cover accent: a w x h cover of one RGB color per pixel, rgb(x, y).
const cover = (w, h, rgb) => {
  const data = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) data.set([...rgb(x, y), 255], (y * w + x) * 4);
  return data;
};
const DARK_BG = "#101315", LIGHT_BG = "#f2f0e8";
const pick = (rgb, bg = DARK_BG) => S.accent(cover(40, 60, rgb), 40, 60, bg);

test("a bright colorful cover gives its color, readable on the background", () => {
  const a = pick(() => [220, 60, 60]);
  assert.match(a, /^#[0-9a-f]{6}$/);
  assert.ok(S.contrast(a, DARK_BG) >= 4.5, a);
  assert.ok(parseInt(a.slice(1, 3), 16) > parseInt(a.slice(3, 5), 16), "still red: " + a);
});

test("a gray, black or white cover keeps the theme accent", () => {
  for (const v of [128, 20, 250]) assert.equal(pick(() => [v, v, v]), "", String(v));
});

test("a dark or a pale colorful cover keeps the theme accent", () => {
  assert.equal(pick(() => [20, 10, 60]), "");
  assert.equal(pick(() => [255, 235, 240]), "");
});

test("a color too close to the background to reach contrast keeps the theme accent", () => {
  assert.equal(pick(() => [0x7a, 0x3e, 0x3e], "#7a3e3e"), "");
});

test("a dark color is lightened on a dark background and darkened on a light one", () => {
  const dark = pick(() => [60, 60, 200]), light = pick(() => [60, 60, 200], LIGHT_BG);
  assert.ok(S.contrast(dark, DARK_BG) >= 4.5 && S.contrast(light, LIGHT_BG) >= 4.5);
  assert.notEqual(dark, light);
});

test("a hue that holds under 4% of the cover is not picked", () => {
  const data = cover(40, 60, (x, y) => y < 2 ? [220, 60, 60] : [128, 128, 128]);
  assert.equal(S.accent(data, 40, 60, DARK_BG), "");
});

test("the most vivid share wins over a bigger dull one, and a transparent cover gives nothing", () => {
  assert.match(pick((x) => x < 30 ? [200, 60, 60] : [60, 200, 60]), /^#/);
  const clear = new Uint8ClampedArray(40 * 60 * 4);
  assert.equal(S.accent(clear, 40, 60, DARK_BG), "");
  assert.equal(pick(() => [220, 60, 60], "not a color"), "");
});

test("a mid-tone background takes the darker side, where contrast is reachable", () => {
  const a = pick(() => [130, 30, 30], "#999999");
  assert.ok(S.contrast(a, "#999999") >= 4.5, a);
});

test("a small vivid speck does not hide the cover's real color", () => {
  const data = cover(100, 100, (x, y) => y < 3 ? [255, 0, 0] : x < 12 ? [54, 54, 100] : [128, 128, 128]);
  const a = S.accent(data, 100, 100, DARK_BG);
  assert.match(a, /^#[0-9a-f]{6}$/);
  assert.ok(parseInt(a.slice(5, 7), 16) > parseInt(a.slice(1, 3), 16), "blue, not the red speck: " + a);
});
