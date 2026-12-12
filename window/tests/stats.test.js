// Reading statistics (#451): Stats.js wording and the keys that reach it.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const S = require("./load")("Stats.js");
const K = require("./load")("Commands.js");
const M = require("./load")("Model.js");

const press = (view, text, key) => K.dispatch({ view }, { key: key || text.toUpperCase().charCodeAt(0), text, ctrl: false });

test("read time reads as days, hours and minutes", () => {
  assert.equal(S.duration(0), "0m");
  assert.equal(S.duration(59_999), "0m", "under a minute");
  assert.equal(S.duration(undefined), "0m");
  assert.equal(S.duration(60_000), "1m");
  assert.equal(S.duration(3_600_000), "1h");
  assert.equal(S.duration(((2 * 24 + 3) * 60 + 15) * 60_000), "2d 3h 15m");
  assert.equal(S.duration(24 * 3_600_000 + 60_000), "1d 1m");
});

test("the mean score has two decimals, and none is a dash, not 0", () => {
  assert.equal(S.score(7.75), "7.75");
  assert.equal(S.score(8), "8.00");
  assert.equal(S.score(null), "–");
  assert.equal(S.score(undefined), "–");
  assert.equal(S.score(NaN), "–");
});

test("core's stats become the seven rows in Mihon's order", () => {
  const rows = S.rows({ libraryCount: 4, completedCount: 2, readCount: 3, downloadCount: 2, trackedCount: 3, meanScore: 7.75, readDuration: 480_000 });
  assert.deepEqual(rows.map((r) => r.label), ["In library", "Completed", "Chapters read", "Chapters downloaded", "Tracked", "Mean score", "Read time"]);
  assert.deepEqual(rows.map((r) => r.value), ["4", "2", "3", "2", "3", "7.75", "8m"]);
});

test("an empty library shows zeros and says why", () => {
  const empty = { libraryCount: 0, completedCount: 0, readCount: 0, downloadCount: 0, trackedCount: 0, meanScore: null, readDuration: 0 };
  assert.deepEqual(S.rows(empty).map((r) => r.value), ["0", "0", "0", "0", "0", "–", "0m"]);
  assert.match(S.line(empty), /library is empty/);
  assert.equal(S.line({ libraryCount: 1 }), "");
});

test("the note shows a failure first, then loading, then the line", () => {
  const down = M.problem({ state: "down", message: "" }, "/c.json");
  assert.match(S.note("down", down, ""), /^miharchy-core is not running\. Start it/);
  assert.equal(S.note("loading", null, ""), "Counting");
  assert.equal(S.note("ok", null, "x"), "x");
  assert.equal(S.note("ok", null, ""), "");
});

test("s on History opens the statistics; Esc, Backspace, q and s close them; r counts again", () => {
  assert.equal(press("history", "s"), "stats.open");
  assert.equal(press("stats", "", K.KEY.Escape), "stats.close");
  assert.equal(press("stats", "", K.KEY.Backspace), "stats.close");
  assert.equal(press("stats", "q"), "stats.close", "q closes, never quits");
  assert.equal(press("stats", "s"), "stats.close");
  assert.equal(press("stats", "r"), "stats.reload", "r does not reload the library");
  assert.ok(K.paletteRows("statistics").some((c) => c.id === "stats.open"));
});

test("a keys.json rebind moves the statistics key", () => {
  const C = require("./load")("Commands.js");
  assert.deepEqual(C.bind('{ "stats.close": "x" }'), []);
  assert.equal(C.dispatch({ view: "stats" }, C.keyEvent("X".charCodeAt(0), "x", 0)), "stats.close");
  assert.notEqual(C.dispatch({ view: "stats" }, C.keyEvent(C.KEY.Escape, "", 0)), "stats.close");
});
