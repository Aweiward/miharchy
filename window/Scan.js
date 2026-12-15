.pragma library

// Crop borders (GLOSSARY.md): the plain margin around a page, found in
// its pixels, and Auto levels: the black and white points of the part a
// mode shows. ReaderView draws the page small into a Canvas and hands the
// RGBA bytes here.

// A margin is no deeper than a quarter of the page on any side, and a crop
// that keeps less than this share of the area leaves the page whole: a
// mostly white text page stays as it is.
var MAX_SIDE = 0.25
var MIN_KEPT = 0.6
// Near white and near black, in luminance. A line of the margin may have
// this share of other pixels: grain and specks of a scan.
var WHITE = 220
var BLACK = 35
var NOISE = 0.05
// Auto levels: at most this share of the pixels turns black, and as much
// white. A part whose points lie further apart than NARROW is left as it
// is, and so is a flat one (closer than FLAT): a blank page or plain
// paper, where a stretch would only show the grain.
var CLIP = 0.005
var NARROW = 204
var FLAT = 64

// RGBA bytes -> one luminance byte per pixel (Rec. 601).
function luminance(data) {
  var n = data.length / 4
  var out = new Uint8Array(n)
  for (var i = 0; i < n; i++) out[i] = (data[i * 4] * 299 + data[i * 4 + 1] * 587 + data[i * 4 + 2] * 114) / 1000
  return out
}

function kind(v) {
  return v >= WHITE ? 1 : v <= BLACK ? 2 : 0
}

// How many lines from one edge of the rect r are plain in one color: the
// edge line sets the color. horizontal: rows from the top (step 1) or the
// bottom (step -1); else columns from the left or the right.
function depth(luma, w, r, horizontal, step) {
  var lines = horizontal ? r.y1 - r.y0 : r.x1 - r.x0
  var across = horizontal ? r.x1 - r.x0 : r.y1 - r.y0
  var cap = Math.floor(lines * MAX_SIDE)
  var color = -1
  for (var d = 0; d < cap; d++) {
    var line = step > 0 ? (horizontal ? r.y0 : r.x0) + d : (horizontal ? r.y1 : r.x1) - 1 - d
    var count = [0, 0, 0]
    for (var a = 0; a < across; a++) {
      var x = horizontal ? r.x0 + a : line
      var y = horizontal ? line : r.y0 + a
      count[kind(luma[y * w + x])]++
    }
    if (color < 0) color = count[1] >= count[2] ? 1 : 2
    if (across - count[color] > across * NOISE) return d
  }
  return cap
}

// The part of rect r without its margins: left and right, then the top and
// bottom between them unless sides only. -> a rect, or null when there is
// nothing to crop or the crop would keep too little.
function crop(luma, w, r, sidesOnly) {
  var x0 = r.x0 + depth(luma, w, r, false, 1)
  var x1 = r.x1 - depth(luma, w, r, false, -1)
  var inner = { x0: x0, x1: x1, y0: r.y0, y1: r.y1 }
  var y0 = sidesOnly ? r.y0 : r.y0 + depth(luma, w, inner, true, 1)
  var y1 = sidesOnly ? r.y1 : r.y1 - depth(luma, w, inner, true, -1)
  var kept = (x1 - x0) * (y1 - y0) / ((r.x1 - r.x0) * (r.y1 - r.y0))
  if (kept === 1 || kept < MIN_KEPT) return null
  return { x0: x0, y0: y0, x1: x1, y1: y1 }
}

// The black and white points of rect r: a luminance histogram, up to
// CLIP of it off each end. -> { black, white } in 0..255, or null to leave
// the part as it is.
function levels(luma, w, r) {
  var hist = new Uint32Array(256)
  for (var y = r.y0; y < r.y1; y++) for (var x = r.x0; x < r.x1; x++) hist[luma[y * w + x]]++
  var clip = (r.x1 - r.x0) * (r.y1 - r.y0) * CLIP
  var black = 0, white = 255, s = 0
  while (s + hist[black] <= clip) s += hist[black++]
  for (s = 0; s + hist[white] <= clip;) s += hist[white--]
  return white - black > NARROW || white - black < FLAT ? null : { black: black, white: white }
}

// Levels -> MultiEffect's contrast and brightness for the linear stretch
// that maps black to 0 and white to 1, the same for all three channels.
// Its shader draws (v - 0.5) * (1 + contrast) + 0.5 + brightness, and Qt
// 6.11 does not clamp contrast to its documented -1..1. null: no effect.
function effect(l) {
  if (!l) return null
  var gain = 255 / (l.white - l.black)
  return { contrast: gain - 1, brightness: gain * (0.5 - l.black / 255) - 0.5 }
}

// Smart background: the color around a page, read from the pixels at its
// edges as Mihon's ImageUtil.chooseBackground reads them: 2.75% in from the
// sides, on the top and bottom rows, and the middle. Its single-color
// outcomes only, and stricter where Mihon reads further (its streaks of
// pixels, a dark background with one light corner, a black and white
// gradient): the eight points must agree, or this gives "" and the reader
// keeps the theme background. A transparent edge gives "" too.
var EDGE_X = 0.0275
// The thumbnail's shortest side: a webtoon page is about 20 px wide in it.
var MIN_SIDE = 8
var DARK = 40
var CLOSE = 30
var WHITE_SUM = 740

// data: RGBA bytes of width x height. -> "#rrggbb", or "" for the theme.
function background(data, width, height) {
  if (width < MIN_SIDE || height < MIN_SIDE) return ""
  var left = Math.floor(width * EDGE_X)
  var right = width - 1 - left
  var top = 1
  var bot = height - 2
  var midX = Math.floor(width / 2)
  var midY = Math.floor(height / 2)
  var at = function(x, y) {
    var i = (y * width + x) * 4
    return [data[i], data[i + 1], data[i + 2], data[i + 3]]
  }
  var dark = function(c) { return c[0] < DARK && c[1] < DARK && c[2] < DARK && c[3] > 200 }
  var white = function(c) { return c[0] + c[1] + c[2] > WHITE_SUM }
  var close = function(a, b) { return Math.abs(a[0] - b[0]) < CLOSE && Math.abs(a[1] - b[1]) < CLOSE && Math.abs(a[2] - b[2]) < CLOSE }
  var hex = function(c) { return "#" + [c[0], c[1], c[2]].map(function(v) { return (v < 16 ? "0" : "") + v.toString(16) }).join("") }
  var tl = at(left, top), tr = at(right, top), bl = at(left, bot), br = at(right, bot)
  var tm = at(midX, top), bm = at(midX, bot), ml = at(left, midY), mr = at(right, midY)
  var edge = [tl, tm, tr, mr, br, bm, bl, ml]
  if (edge.some(function(c) { return c[3] <= 200 })) return ""
  if (edge.every(function(c) { return !white(c) && close(c, tl) })) return hex(tl)
  var corners = [tl, tr, bl, br]
  if (corners.filter(white).length > 2) return "#ffffff"
  return corners.every(dark) ? hex(tl) : ""
}

// The same for a webtoon strip, whose page is a slice of one long image: its
// top and bottom rows are scene, so only the two side columns count, at
// eight heights. A margin that is white (or near it: the thumbnail blends
// a thin margin with the art) is white; else the samples must agree.
var NEAR_WHITE = 690

function sideBackground(data, width, height) {
  if (width < MIN_SIDE || height < MIN_SIDE) return ""
  var left = Math.floor(width * EDGE_X)
  var samples = []
  for (var i = 0; i < 8; i++) {
    var y = Math.floor((height - 1) * (i + 0.5) / 8)
    ;[left, width - 1 - left].forEach(function(x) {
      var j = (y * width + x) * 4
      samples.push([data[j], data[j + 1], data[j + 2], data[j + 3]])
    })
  }
  if (samples.some(function(c) { return c[3] <= 200 })) return ""
  if (samples.every(function(c) { return c[0] + c[1] + c[2] > NEAR_WHITE })) return "#ffffff"
  var first = samples[0]
  var same = samples.every(function(c) { return Math.abs(c[0] - first[0]) < CLOSE && Math.abs(c[1] - first[1]) < CLOSE && Math.abs(c[2] - first[2]) < CLOSE })
  return same ? "#" + [first[0], first[1], first[2]].map(function(v) { return (v < 16 ? "0" : "") + v.toString(16) }).join("") : ""
}

// A rect in pixels -> { x, y, width, height } in fractions of the page.
function share(c, w, h) {
  return c && { x: c.x0 / w, y: c.y0 / h, width: (c.x1 - c.x0) / w, height: (c.y1 - c.y0) / h }
}

// data: RGBA bytes of a page drawn width x height. -> { width, height,
// page: the box paged shows, strip: the box webtoon shows (left and right
// only), halves: [left, right] each half's box for a wide page, else null,
// levels: { page, strip, halves } the levels() inside each box }. A box is
// { x, y, width, height } in fractions of the whole page, null to show it
// whole. Levels read the box with Crop borders off too: a margin is no
// part of the art.
function analyze(data, width, height) {
  var luma = luminance(data)
  var mid = Math.floor(width / 2)
  function part(r, sidesOnly) {
    var c = crop(luma, width, r, sidesOnly)
    return { box: share(c, width, height), levels: levels(luma, width, c || r) }
  }
  var all = { x0: 0, y0: 0, x1: width, y1: height }
  var page = part(all, false)
  var strip = part(all, true)
  var halves = width > height ? [part({ x0: 0, y0: 0, x1: mid, y1: height }, false), part({ x0: mid, y0: 0, x1: width, y1: height }, false)] : null
  var of = function(key) { return halves && halves.map(function(h) { return h[key] }) }
  return {
    width: width,
    height: height,
    page: page.box,
    strip: strip.box,
    halves: of("box"),
    background: background(data, width, height),
    sideBackground: sideBackground(data, width, height),
    levels: { page: page.levels, strip: strip.levels, halves: of("levels") }
  }
}

// Cover accent: the color a manga's cover lends its detail screen, as
// Komikku's cover theme reads the cover (a vivid, mid-light color that
// holds a real share of it), then moved along lightness until it reads
// against the theme background. "" keeps the theme accent: a cover with no
// such color (gray, too dark, too light), or one that cannot reach the
// contrast.
var MIN_SAT = 0.25
var MIN_LIGHT = 0.2
var MAX_LIGHT = 0.8
// The share of the cover's pixels the picked hue must hold.
var MIN_SHARE = 0.04
var HUES = 18
var SAMPLES = 16000
// WCAG AA for text.
var MIN_CONTRAST = 4.5
// How far lightness may move to get there: further, and it is no longer the cover's color.
var MAX_SHIFT = 0.3

function hsl(r, g, b) {
  r /= 255; g /= 255; b /= 255
  var mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2, d = mx - mn
  if (d === 0) return { h: 0, s: 0, l: l }
  var s = d / (1 - Math.abs(2 * l - 1))
  var h = mx === r ? ((g - b) / d + 6) % 6 : mx === g ? (b - r) / d + 2 : (r - g) / d + 4
  return { h: h * 60, s: s, l: l }
}

function rgb(h, s, l) {
  var c = (1 - Math.abs(2 * l - 1)) * s
  var x = c * (1 - Math.abs((h / 60) % 2 - 1))
  var m = l - c / 2
  var t = h < 60 ? [c, x, 0] : h < 120 ? [x, c, 0] : h < 180 ? [0, c, x] : h < 240 ? [0, x, c] : h < 300 ? [x, 0, c] : [c, 0, x]
  return t.map(function(v) { return Math.round((v + m) * 255) })
}

function hex(c) {
  return "#" + c.map(function(v) { return (v < 16 ? "0" : "") + v.toString(16) }).join("")
}

function relLuminance(c) {
  var f = function(v) { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
  return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2])
}

function parseHex(color) {
  var m = /^#([0-9a-fA-F]{6})$/.exec(color)
  return m ? [0, 2, 4].map(function(i) { return parseInt(m[1].substr(i, 2), 16) }) : null
}

// WCAG contrast ratio of two "#rrggbb" colors; 0 for a bad color.
function contrast(a, b) {
  var x = parseHex(a), y = parseHex(b)
  if (!x || !y) return 0
  var p = relLuminance(x), q = relLuminance(y)
  return (Math.max(p, q) + 0.05) / (Math.min(p, q) + 0.05)
}

// data: RGBA bytes of width x height, background: "#rrggbb". -> "#rrggbb"
// or "".
function accent(data, width, height, background) {
  var bg = parseHex(background)
  if (!bg || !(width > 0 && height > 0)) return ""
  var bins = []
  for (var k = 0; k < HUES; k++) bins.push({ w: 0, n: 0, r: 0, g: 0, b: 0 })
  var total = 0
  // About SAMPLES pixels on a grid, so a large cover costs the same.
  var stride = Math.max(1, Math.floor(Math.sqrt(width * height / SAMPLES)))
  for (var y = 0; y < height; y += stride) for (var x = 0; x < width; x += stride) {
    var i = (y * width + x) * 4
    if (i + 3 >= data.length || data[i + 3] < 128) continue
    total++
    var c = hsl(data[i], data[i + 1], data[i + 2])
    if (c.s < MIN_SAT || c.l < MIN_LIGHT || c.l > MAX_LIGHT) continue
    var w = c.s * (1 - Math.abs(2 * c.l - 1))
    var bin = bins[Math.min(HUES - 1, Math.floor(c.h / (360 / HUES)))]
    bin.w += w; bin.n++
    bin.r += data[i] * w; bin.g += data[i + 1] * w; bin.b += data[i + 2] * w
  }
  // Only a hue with a real share competes, whatever a small vivid speck weighs.
  var best = bins.reduce(function(a, b) { return b.n >= total * MIN_SHARE && (!a || b.w > a.w) ? b : a }, null)
  if (!total || !best) return ""
  var mean = hsl(best.r / best.w, best.g / best.w, best.b / best.w)
  // Toward the side the background is not on: 0.179 is where black and white contrast equally.
  var step = relLuminance(bg) < 0.179 ? 0.02 : -0.02
  for (var d = 0; d <= MAX_SHIFT; d += 0.02) {
    var l = mean.l + Math.sign(step) * d
    if (l < 0.05 || l > 0.95) break
    var out = hex(rgb(mean.h, mean.s, l))
    if (contrast(out, background) >= MIN_CONTRAST) return out
  }
  return ""
}

if (typeof module !== "undefined") {
  module.exports = { analyze: analyze, background: background, sideBackground: sideBackground, luminance: luminance, effect: effect, accent: accent, contrast: contrast }
}
