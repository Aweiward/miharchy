.pragma library

// The window's colors: the brand table, or the active Omarchy theme's (ADR
// 0011). The theme is read the way the shell reads it
// (~/.local/share/omarchy/shell/Commons/Color.qml), since the window runs
// outside the shell and cannot import qs.Commons (ADR 0003).

// Every color role in the brand look. "#aarrggbb" where it is see-through.
var BRAND = {
  canvas: "#111216", rail: "#0c0d11", surface: "#171920", elevated: "#20232c", activeFill: "#292d38", scrim: "#b80c0d11",
  borderSubtle: "#14f4f4f6", borderStrong: "#2ef4f4f6",
  textPrimary: "#f4f4f6", textSecondary: "#a4a8b6", textMuted: "#868b9e",
  accent: "#e53935", accentFill: "#d32f2f", accentFillHover: "#da3532", accentFillPressed: "#b32626", accentWash: "#29e53935",
  accentText: "#ff6b66", accentOn: "#ffffff",
  download: "#2fb380", bookmark: "#f0b44c", urgent: "#ff6b66"
}

// The brand look as a palette, the shape parseColors gives.
var BRAND_PALETTE = { foreground: BRAND.textPrimary, background: BRAND.canvas, accent: BRAND.accent, urgent: BRAND.urgent, muted: BRAND.textMuted }

var DEFAULT_PALETTE = { foreground: "#cacccc", background: "#101315", accent: "#cacccc", urgent: "#a55555" }

// colors.toml text -> { foreground, background, accent, urgent, muted },
// with Color.qml's color0/4/7/8 fallbacks for themes without semantic keys.
function parseColors(raw) {
  var p = {}
  var ansi = {}
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = lines[i].match(/^\s*([A-Za-z0-9_-]+)\s*=\s*["']?(#[0-9A-Fa-f]{6})/)
    if (!m) continue
    var k = m[1]
    if (k === "foreground" || k === "background" || k === "accent" || k === "muted") p[k] = m[2]
    else if (k === "red" || k === "color1") p.urgent = m[2]
    else if (/^color[0478]$/.test(k)) ansi[k] = m[2]
  }
  var fg = p.foreground || ansi.color7 || DEFAULT_PALETTE.foreground
  return {
    foreground: fg,
    background: p.background || ansi.color0 || DEFAULT_PALETTE.background,
    accent: p.accent || ansi.color4 || DEFAULT_PALETTE.accent,
    urgent: p.urgent || DEFAULT_PALETTE.urgent,
    muted: p.muted || ansi.color8 || fg
  }
}

// shell.toml text -> flat { "section.key": raw string }. Same grammar as
// Color.qml's parseShell: quoted strings, numbers, width lists, bare roles.
function parseShell(raw) {
  var parsed = {}
  var lines = String(raw || "").split("\n")
  var section = ""
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].replace(/^\s+|\s+$/g, "")
    if (!line || line.charAt(0) === "#") continue
    var sectionMatch = line.match(/^\[([A-Za-z0-9_-]+)\]\s*(#.*)?$/)
    if (sectionMatch) { section = sectionMatch[1]; continue }
    var kv = line.match(/^([A-Za-z0-9_-]+)\s*=\s*["']([^"']+)["']\s*(#.*)?$/)
      || line.match(/^([A-Za-z0-9_-]+)\s*=\s*(-?\d+(?:\.\d+)?)\s*(#.*)?$/)
      || line.match(/^([A-Za-z0-9_-]+)\s*=\s*(-?\d+(?:\.\d+)?(?:\s+-?\d+(?:\.\d+)?){1,3})\s*(#.*)?$/)
      || line.match(/^([A-Za-z0-9_-]+)\s*=\s*([A-Za-z][A-Za-z0-9_-]*)\s*(#.*)?$/)
    if (!kv || !section) continue
    parsed[section + "." + kv[1]] = kv[2]
  }
  return parsed
}

// The theme user override wins key by key, as in Color.qml's mergeShell.
function mergeShell(theme, user) {
  var merged = {}
  for (var t in theme) merged[t] = theme[t]
  for (var u in user) merged[u] = user[u]
  return merged
}

// A shell.toml color token -> "#rrggbb", or null. Takes the first stop of
// a gradient ("rgb(75c4f4) rgb(898efa) 42deg") and resolves role names.
function flatColor(token, palette) {
  var parts = String(token || "").trim().split(/\s+/)
  var first = parts[0] || ""
  var role = first.toLowerCase()
  if (role === "text") role = "foreground"
  if (palette[role]) return palette[role]
  var m = first.match(/^#([0-9a-fA-F]{6})$/) || first.match(/^rgba?\(([0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?\)$/)
  return m ? "#" + m[1].toLowerCase() : null
}

// A surface color as "#AARRGGBB" from shell values, e.g.
// surface(v, p, "menu.background", "menu.background-alpha", "background", 1).
function surface(values, palette, colorKey, alphaKey, fallbackRole, alphaFallback) {
  var rgb = flatColor(values[colorKey], palette) || palette[fallbackRole]
  var a = alphaKey ? Number(values[alphaKey]) : NaN
  if (!isFinite(a) || values[alphaKey] === undefined) a = alphaFallback
  a = Math.max(0, Math.min(1, a))
  var hex = Math.round(a * 255).toString(16)
  return "#" + (hex.length < 2 ? "0" + hex : hex) + rgb.slice(1)
}

function fontSize(values, key, fallback) {
  var n = parseInt(values["font." + key], 10)
  return isFinite(n) && n > 0 ? n : fallback
}

// colors.toml text -> { color2, color3 }, only the slots the theme sets.
function parseAnsi(raw) {
  var out = {}
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = lines[i].match(/^\s*(color[23])\s*=\s*["']?(#[0-9A-Fa-f]{6})/)
    if (m) out[m[1]] = m[2]
  }
  return out
}

// WCAG contrast of two "#rrggbb" colors, 1 to 21.
function contrast(a, b) {
  function luminance(hex) {
    var c = [1, 3, 5].map(function(i) {
      var v = parseInt(hex.substr(i, 2), 16) / 255
      return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    })
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
  }
  var x = luminance(a), y = luminance(b)
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
}

// "#rrggbb" a share `t` of the way from `a` to `b`, 0 to 1.
function mix(a, b, t) {
  var mixed = "#"
  for (var i = 1; i < 7; i += 2) {
    var from = parseInt(a.substr(i, 2), 16)
    var v = Math.round(from + (parseInt(b.substr(i, 2), 16) - from) * t).toString(16)
    mixed += v.length < 2 ? "0" + v : v
  }
  return mixed
}

// Moves `color` toward `foreground` until it has `ratio` against `on`, all
// "#rrggbb". A foreground that falls short of the ratio is the answer.
function lift(color, on, ratio, foreground) {
  for (var step = 0; step < 100; step++) {
    var mixed = mix(color, foreground, step / 100)
    if (contrast(mixed, on) >= ratio) return mixed
  }
  return foreground
}

// Qt.lighter(color, factor) for "#rrggbb", which node does not have: HSV
// value times factor, and what passes full value comes off the saturation.
// Below 1 it is Qt.darker(color, 1 / factor).
function shade(color, factor) {
  var rgb = [1, 3, 5].map(function(i) { return parseInt(color.substr(i, 2), 16) / 255 })
  var v = Math.max(rgb[0], rgb[1], rgb[2])
  if (v === 0) return color
  var s = (v - Math.min(rgb[0], rgb[1], rgb[2])) / v
  var value = v * factor
  var saturation = value > 1 ? Math.max(0, s - (value - 1)) : s
  value = Math.min(1, value)
  return "#" + rgb.map(function(c) {
    var k = s === 0 ? 0 : (v - c) / (v * s) // 0 for the largest channel, 1 for the smallest
    var h = Math.round(value * (1 - saturation * k) * 255).toString(16)
    return h.length < 2 ? "0" + h : h
  }).join("")
}

// "#aarrggbb" or "#rrggbb" drawn over the opaque "#rrggbb" `on`.
function over(color, on) {
  return color.length === 7 ? color : mix(on, "#" + color.slice(3), parseInt(color.substr(1, 2), 16) / 255)
}

// The cursor ring while the pane has the keys: borderStrong, unless a theme's
// is the accent, the other ring's color.
function idleRing(r) {
  if (contrast(over(r.borderStrong, r.canvas), r.accent) >= 1.5) return r.borderStrong
  return "#2e" + r.textPrimary.slice(-6)
}

// The outline of a keycap on accentFill: borderStrong, unless it vanishes there.
function fillOutline(r) {
  if (contrast(over(r.borderStrong, r.accentFill), r.accentFill) >= 1.1) return r.borderStrong
  return "#66" + r.accentOn.slice(-6)
}

// Text on a download or bookmark badge: near black, or white on a fill too dark for it.
function badgeInk(r) {
  return contrast(r.download, BRAND.rail) >= 4.5 ? BRAND.rail : "#ffffff"
}

// Every color role. source is BRAND, or { palette, shell, ansi } as
// parseColors, parseShell and parseAnsi read the Omarchy theme.
function roles(source) {
  if (!source.palette) return source
  var p = source.palette
  var fg = p.foreground, bg = p.background, accent = p.accent
  var ansi = source.ansi || {}
  function menu(key, fallbackRole, alpha) {
    return surface(source.shell, p, "menu." + key, "menu." + key + "-alpha", fallbackRole, alpha)
  }
  function has(key) { return flatColor(source.shell["menu." + key], p) !== null }
  function faded(role, alpha) { return surface({}, p, "", null, role, alpha) }
  var elevated = has("background") ? menu("background", "background", 1) : mix(bg, fg, 0.08)
  // Contrast is against the opaque color: "#aarrggbb" loses its alpha.
  var behind = "#" + elevated.slice(-6)
  function readable(color) { return lift(color, behind, 4.5, fg) }
  // Text of any color keeps 3:1 on the row highlight and the panels, the two
  // fills farthest from the background, and on the rail, which a light theme
  // darkens. A light theme's accent can lack it.
  var activeFill = mix(bg, fg, 0.12)
  var rail = shade(bg, 1 / 1.18)
  function visible(color) { return lift(lift(lift(color, activeFill, 3, fg), behind, 3, fg), rail, 3, fg) }
  return {
    canvas: bg,
    rail: rail,
    surface: mix(bg, fg, 0.04),
    elevated: elevated,
    activeFill: activeFill,
    scrim: menu("scrim", "background", 0.5),
    borderSubtle: faded("foreground", 0.08),
    borderStrong: has("border") ? menu("border", "foreground", 1) : faded("foreground", 0.18),
    textPrimary: fg,
    textSecondary: visible(mix(fg, bg, 0.35)),
    textMuted: readable(p.muted),
    accent: visible(accent),
    accentFill: accent,
    accentFillHover: shade(accent, 1.12),
    accentFillPressed: shade(accent, 1 / 1.15),
    accentWash: faded("accent", 0.16),
    accentText: readable(accent),
    accentOn: contrast(accent, "#000000") > contrast(accent, "#ffffff") ? "#000000" : "#ffffff",
    download: visible(ansi.color2 || BRAND.download),
    bookmark: visible(ansi.color3 || BRAND.bookmark),
    urgent: readable(p.urgent)
  }
}

if (typeof module !== "undefined") {
  module.exports = {
    DEFAULT_PALETTE: DEFAULT_PALETTE,
    BRAND: BRAND,
    BRAND_PALETTE: BRAND_PALETTE,
    parseColors: parseColors,
    parseShell: parseShell,
    mergeShell: mergeShell,
    flatColor: flatColor,
    surface: surface,
    fontSize: fontSize,
    parseAnsi: parseAnsi,
    contrast: contrast,
    mix: mix,
    lift: lift,
    shade: shade,
    over: over,
    idleRing: idleRing,
    fillOutline: fillOutline,
    badgeInk: badgeInk,
    roles: roles
  }
}
