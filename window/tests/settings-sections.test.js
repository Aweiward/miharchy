const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const { spawnSync } = require("node:child_process");

// Needs a real Qt Quick window: qmltestrunner runs tst_settings_sections.qml
const runner = "/usr/lib/qt6/bin/qmltestrunner";

test("Settings sections: headers, the top row in view and the tracker rows under Trackers", { skip: !fs.existsSync(runner) && "no qmltestrunner" }, () => {
  const r = spawnSync(runner, ["-import", "qml-stubs", "-input", "tst_settings_sections.qml"], {
    cwd: __dirname,
    env: Object.assign({}, process.env, { QT_QPA_PLATFORM: "offscreen" }),
    encoding: "utf8",
    timeout: 60000
  });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});
