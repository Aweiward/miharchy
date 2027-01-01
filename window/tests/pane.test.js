const { test } = require("node:test");
const assert = require("node:assert/strict");
const P = require("./load")("Pane.js");
const Prefs = require("./load")("Prefs.js");

// The state at a window width, with changes on top.
const at = (width, changes) => Object.assign(P.reduce(P.initial(), { type: "width", width }), changes);
const step = (state, ...types) => types.reduce((s, type) => P.reduce(s, typeof type === "string" ? { type } : type), state);

test("the breakpoints: 999 is a drawer, 1000 docked, 699 none, 700 a drawer", () => {
  const cases = [[1440, "docked"], [1000, "docked"], [999, "drawer"], [820, "drawer"], [700, "drawer"], [699, "none"], [560, "none"], [0, "none"]];
  for (const [w, mode] of cases) assert.equal(P.mode(w), mode, String(w));
});

test("the width clamps to 320..640 and a bad value reads as the default", () => {
  assert.equal(P.clampWidth(100), 320);
  assert.equal(P.clampWidth(320), 320);
  assert.equal(P.clampWidth(500.4), 500);
  assert.equal(P.clampWidth(640), 640);
  assert.equal(P.clampWidth(9000), 640);
  assert.equal(P.clampWidth("abc"), P.DEFAULT_WIDTH);
  assert.equal(P.DEFAULT_WIDTH, 440);
  assert.equal(P.storedWidth(""), null);
  assert.equal(P.storedWidth("x"), null);
  assert.equal(P.storedWidth("500"), 500);
  assert.equal(P.storedWidth("9000"), 640);
});

test("the pane takes the default width, 380 under 1200, and never leaves the grid two columns", () => {
  const min = P.gridMin(156, 12);
  assert.equal(min, 360);
  assert.equal(P.width(null, 1440, min), 440);
  assert.equal(P.width(null, 1200, min), 440);
  assert.equal(P.width(null, 1199, min), 380);
  assert.equal(P.width(null, 1000, min), 380);
  assert.equal(P.width(null, 820, min), 380);
  // The stored width is what the window can give.
  assert.equal(P.width(600, 1440, min), 600);
  assert.equal(P.width(600, 900, min), 540);
  assert.equal(P.width(640, 700, min), 340);
  assert.equal(P.width(undefined, 1440, min), 440);
  // A window so small the grid cannot keep two columns: the pane's own minimum wins.
  assert.equal(P.width(null, 600, min), 320);
});

test("visible: docked follows on, a drawer follows drawerOpen, none never shows", () => {
  assert.equal(P.visible(at(1440)), true);
  assert.equal(P.visible(at(1440, { on: false })), false);
  assert.equal(P.visible(at(900)), false);
  assert.equal(P.visible(at(900, { drawerOpen: true })), true);
  assert.equal(P.visible(at(900, { on: false, drawerOpen: true })), true);
  assert.equal(P.visible(at(600, { on: true, drawerOpen: true })), false);
  assert.equal(P.visible(at(900, { drawerOpen: true }), 1440), true, "a width given wins over the state's");
  assert.equal(P.visible(at(900, { drawerOpen: true }), 600), false);
});

test("toggle: i turns a docked pane off and on, a drawer open and shut, and does nothing with none", () => {
  const docked = at(1440);
  const off = step(docked, "toggle");
  assert.equal(off.on, false);
  assert.equal(P.visible(off), false);
  assert.equal(step(off, "toggle").on, true);
  const drawer = at(900);
  assert.equal(step(drawer, "toggle").drawerOpen, true);
  assert.equal(step(drawer, "toggle", "toggle").drawerOpen, false);
  assert.equal(step(drawer, "toggle").on, true, "a drawer leaves the stored choice alone");
  const none = at(600);
  assert.equal(P.reduce(none, { type: "toggle" }), none);
});

test("drawer: p opens and closes the drawer, and does nothing docked or with none", () => {
  const drawer = at(900);
  assert.equal(step(drawer, "drawer").drawerOpen, true);
  assert.equal(step(drawer, "drawer", "drawer").drawerOpen, false);
  const docked = at(1440);
  assert.equal(P.reduce(docked, { type: "drawer" }), docked);
  const none = at(600);
  assert.equal(P.reduce(none, { type: "drawer" }), none);
});

test("on: the stored choice arrives once and changes nothing when it agrees", () => {
  const docked = at(1440);
  assert.equal(P.reduce(docked, { type: "on", on: true }), docked);
  assert.equal(P.reduce(docked, { type: "on", on: false }).on, false);
});

test("focusPane is refused while the pane is not showing; focusGrid always works", () => {
  for (const state of [at(1440, { on: false }), at(900), at(600)]) assert.equal(P.reduce(state, { type: "focusPane" }), state);
  assert.equal(step(at(1440), "focusPane").focus, "pane");
  assert.equal(step(at(900, { drawerOpen: true }), "focusPane").focus, "pane");
  const focused = step(at(1440), "focusPane");
  assert.equal(P.reduce(focused, { type: "focusPane" }), focused);
  assert.equal(step(focused, "focusGrid").focus, "grid");
  const grid = at(1440);
  assert.equal(P.reduce(grid, { type: "focusGrid" }), grid);
});

test("the pane going away takes the focus back to the grid", () => {
  const focused = step(at(1440), "focusPane");
  assert.equal(step(focused, "toggle").focus, "grid");
  const drawer = step(at(900), "drawer", "focusPane");
  assert.equal(drawer.focus, "pane");
  assert.equal(step(drawer, "drawer").focus, "grid");
  assert.equal(step(drawer, "toggle").focus, "grid");
  assert.equal(step(focused, { type: "on", on: false }).focus, "grid");
});

test("width: a resize across a breakpoint re-decides what shows", () => {
  const docked = at(1440);
  assert.equal(P.reduce(docked, { type: "width", width: 1440 }), docked);
  assert.equal(P.visible(step(docked, { type: "width", width: 999 })), false, "docked, then a drawer that starts closed");
  assert.equal(P.visible(step(docked, { type: "width", width: 600 })), false);
  const open = step(at(900), "drawer");
  assert.equal(P.visible(step(open, { type: "width", width: 1200 })), true, "wide again: docked and on");
  assert.equal(P.visible(step(open, { type: "width", width: 650 })), false);
  const focused = step(docked, "focusPane");
  assert.equal(step(focused, { type: "width", width: 650 }).focus, "grid");
  assert.equal(step(focused, { type: "width", width: 1100 }).focus, "pane", "still docked");
});

test("a state starts with the pane on, the grid focused and no width", () => {
  assert.deepEqual(P.initial(), { on: true, drawerOpen: false, focus: "grid", width: 0 });
  assert.equal(P.visible(P.initial()), false, "no width yet, so no pane");
});

test("the note a refused i or p gives", () => {
  assert.match(P.refusal(at(600), "toggle"), /too narrow/);
  assert.match(P.refusal(at(600), "drawer"), /too narrow/);
  assert.match(P.refusal(at(1440), "drawer"), /docked/);
  assert.equal(P.refusal(at(1440), "toggle"), "");
  assert.equal(P.refusal(at(900), "drawer"), "");
});

test("target: the cursor's manga, or the hovered one when the pane follows hover", () => {
  const list = [{ id: 7 }, { id: 9 }, { id: 4 }];
  assert.equal(P.target(list, 1, -1, false), 9);
  assert.equal(P.target(list, 1, 4, false), 9, "cursor only: hover is ignored");
  assert.equal(P.target(list, 1, 4, true), 4);
  assert.equal(P.target(list, 1, -1, true), 9, "the pointer left the grid");
  assert.equal(P.target(list, 1, 99, true), 9, "a hovered manga no longer in the list");
  assert.equal(P.target(list, 5, -1, false), null);
  assert.equal(P.target([], 0, -1, true), null);
});

test("the pane's choices are a Prefs table: width and on, off by default for hover", () => {
  const values = Prefs.defaults(P.PREFS);
  assert.deepEqual(values, { paneOn: "on", paneWidth: "", paneFollowsHover: "off" });
  const data = { metas: [{ scope: "global", key: "miharchy.paneWidth", value: "512" }, { scope: "global", key: "miharchy.paneOn", value: "off" }, { scope: "global", key: "miharchy.paneFollowsHover", value: "maybe" }] };
  const read = Prefs.read(P.PREFS, data, values);
  assert.equal(read.paneWidth, "512");
  assert.equal(read.paneOn, "off");
  assert.equal(read.paneFollowsHover, "off", "a value outside the options reads as unset");
  assert.equal(P.storedWidth(read.paneWidth), 512);
  assert.deepEqual(Prefs.savePayload("paneWidth", 480).body.metas[0], { scope: "global", key: "miharchy.paneWidth", value: "480" });
});

test("the sort and filter panel docks from 1000 px while the pane shows, else it pops up", () => {
  assert.equal(P.panelMode(1000), "docked");
  assert.equal(P.panelMode(999), "popup");
  assert.equal(P.panelMode(1440), "docked");
  assert.equal(P.panelMode(560), "popup");
  assert.equal(P.panelMode(1440, true), "docked");
  assert.equal(P.panelMode(1440, false), "popup", "the pane is off: no column to dock in");
});

test("supportsPane enables the shared detail pane on Library grid, Updates, and History", () => {
  assert.equal(P.supportsPane("library", "grid"), true);
  assert.equal(P.supportsPane("library", "categories"), false);
  assert.equal(P.supportsPane("updates", "grid"), true);
  assert.equal(P.supportsPane("history", "grid"), true);
  assert.equal(P.supportsPane("browse", "grid"), false);
  assert.equal(P.supportsPane("settings", "grid"), false);
});

test("viewTarget resolves the cursor manga across Library, Updates, and History", () => {
  const upd = [{ id: 100, mangaId: 11 }, { id: 101, mangaId: 22 }];
  const hist = [{ mangaId: 33, chapterId: 300 }, { mangaId: 44, chapterId: 400 }];
  assert.equal(P.viewTarget("library", 7, upd, 0, hist, 0), 7);
  assert.equal(P.viewTarget("updates", 7, upd, 1, hist, 0), 22);
  assert.equal(P.viewTarget("updates", 7, [], 0, hist, 0), null);
  assert.equal(P.viewTarget("history", 7, upd, 0, hist, 1), 44);
  assert.equal(P.viewTarget("history", 7, upd, 0, [], 0), null);
  assert.equal(P.viewTarget("browse", 7, upd, 0, hist, 0), null);
});
