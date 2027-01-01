const { test } = require("node:test");
const assert = require("node:assert/strict");
const T = require("./load")("Theme.js");

const COLORS = `
base00 = "#302270" # comment
background = "#302270"
foreground = "#86f3f5"
muted = "#aa8acf"
accent = "#898efa"
red = "#ff50cf"
color0 = "#000000"
color4 = "#0000ff"
`;

const SHELL = `
# header
[menu]
background       = "#24196a"
background-alpha = 0.84
text             = "#b8f7f9"
selected-background = "rgb(75c4f4) rgb(898efa) 42deg"
selected-text    = accent
border-width     = "0 0"
[font]
base-size = 14
title = 16 # inline comment
`;

test("parseColors prefers semantic keys over ANSI slots", () => {
  assert.deepEqual(T.parseColors(COLORS), { foreground: "#86f3f5", background: "#302270", accent: "#898efa", urgent: "#ff50cf", muted: "#aa8acf" });
});

test("parseColors falls back to color0/4/7/8, then defaults", () => {
  const p = T.parseColors(`color0 = "#111111"\ncolor4 = "#444444"\ncolor7 = "#777777"\ncolor8 = "#888888"`);
  assert.deepEqual(p, { foreground: "#777777", background: "#111111", accent: "#444444", urgent: T.DEFAULT_PALETTE.urgent, muted: "#888888" });
  assert.deepEqual(T.parseColors(""), { ...T.DEFAULT_PALETTE, muted: T.DEFAULT_PALETTE.foreground }, "muted follows foreground, as in Color.qml");
});

test("parseShell flattens sections and accepts every value form", () => {
  const v = T.parseShell(SHELL);
  assert.equal(v["menu.background"], "#24196a");
  assert.equal(v["menu.background-alpha"], "0.84");
  assert.equal(v["menu.selected-text"], "accent");
  assert.equal(v["menu.border-width"], "0 0");
  assert.equal(v["font.title"], "16");
});

test("mergeShell lets the user override win", () => {
  assert.deepEqual(T.mergeShell({ "font.base-size": "12", "a.b": "x" }, { "font.base-size": "16" }), { "font.base-size": "16", "a.b": "x" });
});

test("surface composes color and alpha into #AARRGGBB", () => {
  const p = T.parseColors(COLORS);
  const v = T.parseShell(SHELL);
  assert.equal(T.surface(v, p, "menu.background", "menu.background-alpha", "background", 1), "#d624196a");
  assert.equal(T.surface(v, p, "menu.selected-background", "menu.selected-background-alpha", "accent", 0.5), "#8075c4f4", "first gradient stop, alpha fallback");
  assert.equal(T.surface(v, p, "menu.selected-text", null, "foreground", 1), "#ff898efa", "role name resolves to the palette");
  assert.equal(T.surface({}, p, "menu.scrim", "menu.scrim-alpha", "background", 0.5), "#80302270", "missing key falls back to the role");
  assert.equal(T.surface({ "x.c": "nonsense" }, p, "x.c", null, "muted", 1), "#ffaa8acf");
});

test("fontSize reads [font] keys with a fallback", () => {
  const v = T.parseShell(SHELL);
  assert.equal(T.fontSize(v, "base-size", 12), 14);
  assert.equal(T.fontSize(v, "display", 24), 24);
});

test("the brand table is the default look", () => {
  assert.deepEqual(T.roles(T.BRAND), {
    canvas: "#111216", rail: "#0c0d11", surface: "#171920", elevated: "#20232c", activeFill: "#292d38", scrim: "#b80c0d11",
    borderSubtle: "#14f4f4f6", borderStrong: "#2ef4f4f6",
    textPrimary: "#f4f4f6", textSecondary: "#a4a8b6", textMuted: "#868b9e",
    accent: "#e53935", accentFill: "#d32f2f", accentFillHover: "#da3532", accentFillPressed: "#b32626", accentWash: "#29e53935",
    accentText: "#ff6b66", accentOn: "#ffffff",
    download: "#2fb380", bookmark: "#f0b44c", urgent: "#ff6b66"
  });
  assert.deepEqual(T.BRAND_PALETTE, { foreground: "#f4f4f6", background: "#111216", accent: "#e53935", urgent: "#ff6b66", muted: "#868b9e" });
});

const FLAT = { foreground: "#c0c0c0", background: "#202020", accent: "#7aa2f7", urgent: "#f7768e", muted: "#404040" };

test("an Omarchy theme without menu keys gets mixes of its own colors", () => {
  const r = T.roles({ palette: FLAT, shell: {}, ansi: {} });
  assert.equal(r.canvas, "#202020");
  assert.equal(r.rail, "#1b1b1b", "Qt.darker(background, 1.18)");
  assert.equal(r.surface, "#262626", "4% foreground");
  assert.equal(r.elevated, "#2d2d2d", "8% foreground");
  assert.equal(r.activeFill, "#333333", "12% foreground");
  assert.equal(r.textSecondary, "#888888", "foreground, 35% of the way to background");
  assert.equal(r.borderSubtle, "#14c0c0c0");
  assert.equal(r.borderStrong, "#2ec0c0c0");
  assert.equal(r.scrim, "#80202020");
  assert.equal(r.accentWash, "#297aa2f7");
  assert.equal(r.accent, "#7aa2f7");
  assert.equal(r.accentFill, "#7aa2f7");
  assert.equal(r.accentOn, "#000000", "black has more contrast than white");
  assert.equal(r.download, "#2fb380", "no color2: the brand's");
  assert.equal(r.bookmark, "#f0b44c");
  for (const role of ["textMuted", "accentText", "urgent"]) assert.ok(T.contrast(r[role], r.elevated) >= 4.5, role);
  assert.notEqual(r.textMuted, "#404040", "lifted");
});

test("an Omarchy theme's menu keys and color2/3 win, and contrast ignores alpha", () => {
  const r = T.roles({
    palette: { ...FLAT, accent: "#20208a" },
    shell: { "menu.background": "#24283b", "menu.background-alpha": "0.5", "menu.border": "accent", "menu.scrim": "#000000", "menu.scrim-alpha": "0.6" },
    ansi: { color2: "#9ece6a", color3: "#e0af68" }
  });
  assert.equal(r.elevated, "#8024283b");
  assert.equal(r.borderStrong, "#ff20208a");
  assert.equal(r.scrim, "#99000000");
  assert.equal(r.download, "#9ece6a");
  assert.equal(r.bookmark, "#e0af68");
  assert.equal(r.accentOn, "#ffffff");
  assert.equal(r.textMuted, T.lift("#404040", "#24283b", 4.5, "#c0c0c0"));
  assert.ok(T.contrast(r.accentText, "#24283b") >= 4.5);
});

// The expected colors are Qt 6.12's own, from Qt.lighter and Qt.darker.
test("shade matches Qt.lighter and Qt.darker", () => {
  const qt = [
    ["#1a1b26", "#161720", "#171721", "#1d1e2b"], ["#302270", "#291d5f", "#2a1e61", "#36267d"], ["#101315", "#0e1012", "#0e1112", "#121518"],
    ["#86f3f5", "#72ced0", "#75d3d5", "#9ffdff"], ["#7aa2f7", "#6789d1", "#6a8dd7", "#94b6ff"], ["#e53935", "#c2302d", "#c7322e", "#ff413c"],
    ["#ffffff", "#d8d8d8", "#dedede", "#ffffff"], ["#000000", "#000000", "#000000", "#000000"], ["#f0e0c0", "#cbbea3", "#d1c3a7", "#fff3da"]
  ];
  for (const [c, darker118, darker115, lighter] of qt) {
    assert.deepEqual([T.shade(c, 1 / 1.18), T.shade(c, 1 / 1.15), T.shade(c, 1.12)], [darker118, darker115, lighter], c);
  }
});

test("lift moves a color toward foreground until it reaches the ratio", () => {
  assert.equal(T.lift("#ffffff", "#000000", 4.5, "#ff0000"), "#ffffff", "already enough");
  const lifted = T.lift("#333333", "#000000", 4.5, "#ffffff");
  assert.equal(lifted, "#767676");
  assert.equal(T.lift("#333333", "#000000", 4.5, "#444444"), "#444444", "out of reach stops at foreground");
});

test("parseAnsi reads color2 and color3", () => {
  assert.deepEqual(T.parseAnsi(`color2 = "#2fb380"\ncolor3 = '#F0B44C'\ncolor4 = "#444444"`), { color2: "#2fb380", color3: "#F0B44C" });
  assert.deepEqual(T.parseAnsi(COLORS), {});
});

// The colors.toml of Omarchy themes, the keys the window reads. Daniel Boone
// is dark, with its menu background; the next two are light; tokyo-night is
// the shots' theme, whose menu border is its accent.
const THEMES = {
  "daniel-boone": { colors: 'accent="#d47a32"\nmuted="#595f53"\nbackground="#0d100d"\nforeground="#ebe3d2"\nred="#b8472e"', shell: '[menu]\nbackground="#0d100d"' },
  "catppuccin-latte": { colors: 'accent="#1e66f5"\nmuted="#acb0be"\nbackground="#eff1f5"\nforeground="#4c4f69"\nred="#d20f39"', shell: "" },
  "rose-pine": { colors: 'accent="#56949f"\nmuted="#cecacd"\nbackground="#faf4ed"\nforeground="#575279"\nred="#b4637a"', shell: "" },
  "tokyo-night": { colors: 'accent="#7aa2f7"\nmuted="#414868"\nbackground="#1a1b26"\nforeground="#a9b1d6"\nred="#f7768e"', shell: '[menu]\nbackground="#24283b"\nborder="#7aa2f7"' },
};
const SOURCES = [["brand", T.BRAND]].concat(Object.entries(THEMES).map(([name, t]) =>
  [name, { palette: T.parseColors(t.colors), shell: T.parseShell(t.shell), ansi: T.parseAnsi(t.colors) }]));

test("every text color has 3:1 against every fill it can sit on, brand and themed", () => {
  const low = [];
  for (const [name, source] of SOURCES) {
    const r = T.roles(source);
    const check = (text, fill) => {
      const ratio = T.contrast(r[text], "#" + r[fill].slice(-6));
      if (ratio < 3) low.push(`${name} ${text} on ${fill} ${ratio.toFixed(2)}`);
    };
    for (const text of ["textPrimary", "textSecondary", "textMuted", "accent", "accentText", "urgent", "download", "bookmark"])
      for (const fill of ["canvas", "rail", "surface", "elevated", "activeFill"]) check(text, fill);
    check("accentOn", "accentFill");
  }
  assert.deepEqual(low, []);
});

test("the ring while the pane has the keys, and a keycap on a filled button, stay apart from the accent", () => {
  for (const [name, source] of SOURCES) {
    const r = T.roles(source);
    const ring = T.contrast(T.over(T.idleRing(r), r.canvas), r.accent);
    assert.ok(ring >= 1.5, `${name} ring ${ring.toFixed(2)}`);
    const cap = T.contrast(T.over(T.fillOutline(r), r.accentFill), r.accentFill);
    assert.ok(cap >= 1.1, `${name} keycap ${cap.toFixed(2)}`);
  }
  assert.equal(T.idleRing(T.BRAND), T.BRAND.borderStrong, "brand keeps its ring");
  for (const [name, source] of SOURCES) {
    const r = T.roles(source);
    assert.ok(T.contrast(T.badgeInk(r), r.download) >= 4.5, `${name} badge`);
  }
  assert.equal(T.fillOutline(T.BRAND), T.BRAND.borderStrong, "brand keeps its keycap");
});
