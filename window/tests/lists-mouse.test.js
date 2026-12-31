const { test } = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const runner = "/usr/lib/qt6/bin/qmltestrunner";

// The views take clicks while these say the keys are theirs. Without them a view
// that stands alone still works, so only this test would notice.
test("Main gives the list screens the keys' scope and what blocks them", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  for (const id of ["categoriesView", "historyView", "updatesView", "upcomingView", "downloadsView"]) {
    const view = main.slice(main.indexOf("id: " + id + "\n")).split("theme: theme\n")[0];
    assert.match(view, /^ +keyScope: root\.overlay\.scope$/m, id);
    assert.match(view, /^ +blocked: root\.overlay\.editing !== "" \|\| root\.paletteOpen \|\| setupView\.confirming$/m, id);
  }
});

// The menu is Main's: drawn over every overlay, and under the palette.
test("Main draws the context menu over the overlays and under the palette", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  const at = name => main.search(new RegExp("^ +" + name + " \\{$", "m"));
  for (const overlay of ["DownloadsView", "NextChaptersMenu", "SyncView", "RestoreView", "StatsView", "ReadingCard"]) {
    assert.ok(at(overlay) < at("ContextMenu"), overlay);
  }
  assert.ok(at("ContextMenu") < at("CommandPalette"));
});

// handleKey disarms a waiting confirm on any other key, one that leaves the keys where they are too.
test("Main disarms History and Categories on any other key", () => {
  const main = fs.readFileSync(path.join(__dirname, "..", "Main.qml"), "utf8");
  for (const fn of ["handleKey", "runFromPointer"]) {
    const body = main.slice(main.indexOf("function " + fn + "(")).split("\n  }\n")[0];
    assert.match(body, /historyView\.armed = ""/, fn);
    assert.match(body, /categoriesView\.armed = -1/, fn);
  }
});

// The two bars whose keys can remove say which command a click runs.
test("the main and queue hint bars drop a double click's second press", () => {
  for (const file of ["Main.qml", "DownloadsView.qml"]) {
    const qml = fs.readFileSync(path.join(__dirname, "..", file), "utf8");
    assert.match(qml.slice(qml.search(/^ +HintBar \{$/m)), /^[^}]*?commandOf: function/, file);
  }
});

test("the list screens' mouse", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  const run = spawnSync(runner, ["-import", path.join(__dirname, "qml-stubs"), "-input", path.join(__dirname, "tst_lists_mouse.qml")], {
    env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
    encoding: "utf8",
    timeout: 120000
  });
  if (process.env.SHOW) fs.writeFileSync(process.env.SHOW, run.stdout + run.stderr);
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.doesNotMatch(run.stdout + run.stderr, /TypeError|ReferenceError|Binding loop/);
});
