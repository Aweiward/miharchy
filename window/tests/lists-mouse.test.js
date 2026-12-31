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
