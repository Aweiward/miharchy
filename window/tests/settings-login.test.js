const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const { spawnSync } = require("node:child_process");

// The tracker login field's focus and keys need a real Qt Quick window:
// qmltestrunner runs tst_settings_login.qml offscreen, with qml-stubs/
// standing in for the Quickshell modules only the qs binary provides.
const runner = "/usr/lib/qt6/bin/qmltestrunner";

test("Settings > Trackers: the address field keeps focus, takes a paste and sends it", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  const r = spawnSync(runner, ["-import", "qml-stubs", "-input", "tst_settings_login.qml"], {
    cwd: __dirname,
    env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
    encoding: "utf8",
    timeout: 60000
  });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});
