const { test } = require("node:test");
const assert = require("node:assert/strict");
const S = require("./load")("Storage.js");

test("the local folder is the one core reads, from its storage reply", () => {
  assert.equal(S.localFolderOf({ state: "ok", data: { settings: {}, localFolder: "/mnt/comics" } }), "/mnt/comics");
  assert.equal(S.localFolderOf({ state: "ok", data: { downloads: 0 } }), "");
  assert.equal(S.localFolderOf({ state: "down", message: "x" }), "");
  assert.equal(S.localFolderOf(null), "");
});

test("the server root is MIHARCHY_SERVER_ROOT, or under HOME", () => {
  assert.equal(S.root({ HOME: "/home/u" }), "/home/u/.local/share/miharchy/suwayomi");
  assert.equal(S.root({ HOME: "/home/u", MIHARCHY_SERVER_ROOT: "/s/server" }), "/s/server");
});

test("sizes read in decimal units", () => {
  assert.equal(S.format(0), "0 B");
  assert.equal(S.format(999), "999 B");
  assert.equal(S.format(1234), "1.2 kB");
  assert.equal(S.format(56700000), "56.7 MB");
  assert.equal(S.format(3.2e9), "3.2 GB");
});

test("the sizes and the clear are core's routes", () => {
  assert.deepEqual(S.SIZES_PAYLOAD, { route: "storage.get", body: {} });
  assert.deepEqual(S.CORE_CLEAR_PAYLOAD, { route: "cache.clear", body: {} });
});

test("the data actions are core's routes, in Mihon's order", () => {
  assert.deepEqual(S.ACTIONS.map((a) => a.payload), [
    { route: "database.clear", body: {} },
    { route: "readingModes.reset", body: {} },
    { route: "covers.refresh", body: {} }
  ]);
});

test("a deleting action runs on a second Enter, and a refresh at once", () => {
  assert.deepEqual(S.press(0, -1), { armed: 0, run: false }, "the first Enter arms");
  assert.deepEqual(S.press(0, 0), { armed: -1, run: true }, "the second runs");
  assert.deepEqual(S.press(1, 0), { armed: 1, run: false }, "another row's arm does not count");
  assert.deepEqual(S.press(1, 1), { armed: -1, run: true });
  assert.deepEqual(S.press(2, -1), { armed: -1, run: true }, "a refresh deletes nothing");
  assert.match(S.ACTIONS[0].armed, /enter again/);
  assert.match(S.ACTIONS[1].armed, /enter again/);
});

test("each outcome says what core did, and a failed reply says nothing", () => {
  assert.equal(S.outcome(0, { state: "ok", data: { deleted: 3 } }), "Deleted 3 manga");
  assert.equal(S.outcome(0, { state: "ok", data: { deleted: 0 } }), "Deleted 0 manga");
  assert.equal(S.outcome(1, { state: "ok", data: { reset: 5 } }), "Reset 5 manga");
  assert.equal(S.outcome(2, { state: "ok", data: { refreshed: 40, failed: 0 } }), "Refreshed 40 covers");
  assert.equal(S.outcome(2, { state: "ok", data: { refreshed: 38, failed: 2 } }), "Refreshed 38 covers, 2 failed");
  assert.equal(S.outcome(0, { state: "down", message: "core is down" }), "");
  assert.equal(S.outcome(0, null), "");
});
