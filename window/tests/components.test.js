const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const { spawnSync } = require("node:child_process");

// qmltestrunner runs tst_components.qml offscreen, with qml-stubs/ standing
// in for the Quickshell modules Theme.qml imports.
const runner = "/usr/lib/qt6/bin/qmltestrunner";

test("the shared components: hover, press, click, their fills and the command each runs", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  const r = spawnSync(runner, ["-import", "qml-stubs", "-input", "tst_components.qml"], {
    cwd: __dirname,
    env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
    encoding: "utf8",
    timeout: 60000
  });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});
