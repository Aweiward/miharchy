const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");
const load = require("./load");

const runner = "/usr/lib/qt6/bin/qmltestrunner";
const shared = new Map();
const Menus = load("Menus.js", shared);
const C = load("Commands.js", shared);

const byId = (list) => Object.fromEntries(list.filter((i) => !i.separator).map((i) => [i.id, i]));

test("reader top-bar menu maps every row to Commands.js with keys, icons, labels and predicates", () => {
  const ctx = { open: true, ready: true, dual: true, autoScroll: false, original: false };
  const rows = Menus.items("reader", ctx);
  assert.equal(rows.length, Menus.READER.length);
  rows.filter((r) => !r.separator).forEach((r) => {
    const command = C.commands.find((c) => c.id === r.id);
    assert.ok(command, r.id + " is a command");
    assert.ok(command.keys.length > 0, r.id + " has a key");
    assert.equal(r.key, command.keys[0], r.id);
    assert.ok(r.label, r.id + " has a label");
    assert.ok(r.icon, r.id + " has an icon");
    assert.equal(r.enabled, true, r.id + " enabled");
  });

  const nonDual = byId(Menus.items("reader", { open: true, ready: true, dual: false, autoScroll: false, original: false }));
  assert.equal(nonDual["reader.shiftPairs"].enabled, false, "shiftPairs disabled outside dual-page mode");
  assert.equal(nonDual["reader.autoScroll"].enabled, true);

  const on = byId(Menus.items("reader", { open: true, ready: false, dual: false, autoScroll: true, original: true }));
  assert.equal(on["reader.autoScroll"].label, "Stop auto-scroll");
  assert.equal(on["reader.autoScroll"].enabled, true, "autoScroll stays enabled to stop while running");
  assert.equal(on["reader.original"].label, "Exit original pages");

  const notReady = byId(Menus.items("reader", { open: true, ready: false, dual: false, autoScroll: false, original: false }));
  assert.equal(notReady["reader.autoScroll"].enabled, false);
  assert.equal(notReady["reader.openWeb"].enabled, true);
  assert.equal(notReady["reader.copyLink"].enabled, true);
});

test("reader one-shot commands drop a double click's second press", () => {
  for (const id of [
    "reader.close", "reader.retry", "reader.catchUpContinue", "reader.catchUpNext",
    "reader.commit", "reader.cancel", "reader.chaptersChoose",
    "reader.settingsClose", "reader.chaptersClose"
  ]) {
    const p = Menus.presses();
    Menus.pressed(p, 100, 100, 1000, 400, 10);
    assert.equal(Menus.takes(p, id), true, id + " first press runs");
    Menus.pressed(p, 101, 100, 1100, 400, 10);
    assert.equal(Menus.takes(p, id), false, id + " second press within double-click interval drops");
    Menus.pressed(p, 101, 100, 1500, 400, 10);
    assert.equal(Menus.takes(p, id), true, id + " press after interval runs");
  }
  for (const id of ["reader.openWeb", "reader.copyLink", "reader.savePage", "reader.copyPage", "reader.setAsCover"]) {
    const p = Menus.presses();
    Menus.pressed(p, 100, 100, 1000, 400, 10);
    assert.equal(Menus.takes(p, id), true);
    Menus.pressed(p, 101, 100, 1100, 400, 10);
    assert.equal(Menus.takes(p, id), true, id + " is chosen through ContextMenu, not ONCE");
  }
});

test("Main wires ReaderView scope, blocked, menus, menuGuard, open/chapter close, and full-window trackAsk blocker", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  const readerBlock = main.slice(main.indexOf("ReaderView {\n")).split("DownloadsView {")[0];
  assert.match(readerBlock, /^ +keyScope: root\.overlay\.scope$/m, "keyScope");
  assert.match(readerBlock, /^ +blocked: /m, "blocked");
  assert.match(readerBlock, /^ +tipLayer: keyRoot$/m, "tipLayer");
  assert.match(readerBlock, /contextMenu\.kind === "page" \|\| contextMenu\.kind === "reader"/, "menuOpen covers both page and reader menus");
  assert.match(readerBlock, /onToolMenuRequested:/, "toolMenuRequested wired");
  assert.match(readerBlock, /onCommand:.*runFromPointer/, "command fallback wired");
  assert.match(readerBlock, /onChapterChanged:.*contextMenu\.close\(\)/, "chapter change closes reader/page menu");
  assert.match(readerBlock, /onOpenChanged:.*contextMenu\.close\(\)/, "closing reader or changing config closes reader/page menu");

  assert.match(main, /id: menuGuard/, "Main has menuGuard timer");
  assert.match(main, /onPointerClosed:[\s\S]{0,120}armMenuGuard/, "ContextMenu pointerClosed arms narrow menuGuard");
  assert.match(main, /x: root\.menuGuardX - radius[\s\S]{0,160}visible: menuGuard\.running && !contextMenu\.open[\s\S]{0,120}wheel\.accepted = false/, "Main guards only a narrow box around the menu click and lets wheel through");

  const trackBlocker = main.slice(main.indexOf("// While the tracker question shows")).split("id: trackAskBar")[0];
  assert.match(trackBlocker, /anchors\.bottom: reader\.open \? parent\.bottom : hintArea\.top/, "trackAsk blocker covers reader bottom bar");
});

test("stage 10 reader mouse parity, nine actions, side panels, guards, and tap zones", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  const run = spawnSync(runner, ["-import", path.join(__dirname, "qml-stubs"), "-input", path.join(__dirname, "tst_reader_mouse.qml")], {
    env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen", MIHARCHY_NATIVE_PAGES: "0" }),
    encoding: "utf8",
    timeout: 120000
  });
  if (process.env.SHOW) fs.writeFileSync(process.env.SHOW, run.stdout + run.stderr);
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.doesNotMatch(run.stdout + run.stderr, /TypeError|ReferenceError|Binding loop/);
});
