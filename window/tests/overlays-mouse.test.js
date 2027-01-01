const { test } = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const { spawnSync } = require("node:child_process");

const runner = "/usr/lib/qt6/bin/qmltestrunner";

test("Main gives stage 9 screens and overlays the keys' scope and what blocks them", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  for (const id of ["settingsView", "setupView", "checkView", "migrateView", "syncView", "restoreView", "stats", "readingCard"]) {
    const view = main.slice(main.indexOf("id: " + id + "\n")).split("theme: theme\n")[0];
    assert.match(view, /^ +keyScope: root\.overlay\.scope$/m, id);
    assert.match(view, /^ +blocked: /m, id);
  }
});

test("Main disarms Settings data actions on other keys, pointer commands, and menu choices", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  for (const fn of ["handleKey", "runFromPointer"]) {
    const body = main.slice(main.indexOf("function " + fn + "(")).split("\n  }\n")[0];
    assert.match(body, /settingsView\.armedAction = -1/, fn);
  }
  const runPtr = main.slice(main.indexOf("function runFromPointer(")).split("\n  }\n")[0];
  assert.match(runPtr, /trackAsk !== null/, "runFromPointer waits for the tracker question");
  assert.match(runPtr, /contextMenu\.open/, "runFromPointer waits for the context menu");
  const menuBlock = main.slice(main.indexOf("id: contextMenu\n")).split("CommandPalette")[0];
  assert.match(menuBlock, /settingsView\.armedAction = -1/, "menu choice disarms Settings");
  assert.match(menuBlock, /blocked: root\.paletteOpen/, "menu is blocked under palette");
});

test("overlay hint bars drop a double click's second press", () => {
  for (const file of ["RestoreView.qml", "SyncView.qml", "StatsView.qml", "ReadingCard.qml"]) {
    const qml = fs.readFileSync(path.join(__dirname, "..", file), "utf8");
    assert.match(qml.slice(qml.search(/^ +HintBar \{$/m)), /^[^}]*?commandOf: function/, file);
  }
});

test("answerTrackAsk runs trackAsk.yes and trackAsk.no directly, not via handleKey", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  const fn = main.slice(main.indexOf("function answerTrackAsk(")).split("\n  }\n")[0];
  assert.match(fn, /\brun\(id\)/, "calls run(id) directly");
  assert.doesNotMatch(fn, /handleKey|Commands\.press/, "does not route through handleKey");
  assert.match(fn, /!trackAsk \|\| paletteOpen \|\| contextMenu\.open/, "checks guards");
  assert.match(fn, /Menus\.takes\(trackAskPresses/, "uses Menus.takes");
  assert.match(fn, /libraryView\.keyed\(id\)[\s\S]*?\brun\(id\)/, "clears Library armed remove and notes before running");
});

test("clicking Yes on the tracker snackbar disarms an armed Library remove", () => {
  const load = require("./load");
  const Library = load("Library.js");
  let state = Library.reduce(Library.initial(), { type: "arm", kind: "remove", ready: true });
  assert.equal(state.armed, "remove", "Library remove is armed");
  // Main.qml's answerTrackAsk calls libraryView.keyed("trackAsk.yes") before run("trackAsk.yes").
  state = Library.reduce(state, { type: "key", id: "trackAsk.yes" });
  assert.equal(state.armed, "", "answering trackAsk.yes disarms Library remove");
});

test("Main blocks clicks for one double-click interval after a pointer closes the palette", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  const pal = main.slice(main.indexOf("CommandPalette {\n")).split("\n    }\n  }\n")[0];
  assert.match(pal, /onPointerClosed:\s*paletteGuard\.restart\(\)/, "starts paletteGuard on pointer close");
  assert.match(pal, /visible:\s*paletteGuard\.running && !root\.paletteOpen/, "blocks clicks while paletteGuard runs");
  assert.match(main, /id:\s*paletteGuard[\s\S]*?mouseDoubleClickInterval/, "uses mouseDoubleClickInterval");
});

test("review leftovers removed: GlobalSearchView legacy line, redundant trackAsk blockers, ContextMenu ternary", () => {
  const gs = fs.readFileSync(path.join(__dirname, "..", "GlobalSearchView.qml"), "utf8");
  assert.doesNotMatch(gs, /id:\s*line\b|alias searchField/, "GlobalSearchView has no legacy Migrate search line");
  const mig = fs.readFileSync(path.join(__dirname, "..", "MigrateView.qml"), "utf8");
  assert.doesNotMatch(mig, /lineOffset/, "MigrateView has no lineOffset clip hack");
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  const blockers = main.match(/visible:\s*root\.trackAsk !== null/g) || [];
  assert.equal(blockers.length, 1, "Main has only the one full-window trackAsk click blocker");
  const cm = fs.readFileSync(path.join(__dirname, "..", "ContextMenu.qml"), "utf8");
  assert.doesNotMatch(cm, /glyph\.visible \? 10 : 10/, "ContextMenu has no tautological ternary");
});

test("stage 9 screens and overlays mouse, guards, and confirms", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  // SetupView uses StdioCollector.waitForEnd, which the shared stub omits; copy qml-stubs into a temp dir with it.
  const stubs = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-stubs-"));
  try {
    fs.cpSync(path.join(__dirname, "qml-stubs"), stubs, { recursive: true });
    const collector = path.join(stubs, "Quickshell", "Io", "StdioCollector.qml");
    fs.writeFileSync(collector, fs.readFileSync(collector, "utf8").replace("property string text: \"\"", "property string text: \"\"\n  property bool waitForEnd: true"));
    const run = spawnSync(runner, ["-import", stubs, "-input", path.join(__dirname, "tst_overlays_mouse.qml")], {
      env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
      encoding: "utf8",
      timeout: 120000
    });
    if (process.env.SHOW) fs.writeFileSync(process.env.SHOW, run.stdout + run.stderr);
    assert.equal(run.status, 0, run.stdout + run.stderr);
    assert.doesNotMatch(run.stdout + run.stderr, /TypeError|ReferenceError|Binding loop/);
  } finally {
    fs.rmSync(stubs, { recursive: true, force: true });
  }
});
