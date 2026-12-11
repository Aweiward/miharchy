const { test } = require("node:test");
const assert = require("node:assert/strict");
const U = require("./load")("Upcoming.js");
const C = require("./load")("Commands.js");
const M = require("./load")("Model.js");

const config = { url: "http://127.0.0.1:4591", secret: "c0ffee" };
const ok = (data) => M.coreReply(200, JSON.stringify(data));
const manga = (id, day, o) => Object.assign({ id, title: "Manga " + id, thumbnailUrl: "/api/cover/" + id, coverFile: null, nextUpdate: 0, day }, o);
const loaded = (mangas, leftOutCount) => U.reduce(U.initial(), { type: "reply", reply: ok({ mangas, leftOutCount }), config });

test("a reply keeps core's order and day, with the cover through core and the grid file when there is one", () => {
  const u = loaded([manga(2, "2026-12-11", { coverFile: "/data/covers/2-ab-w512" }), manga(1, "2026-12-12")], 3);
  assert.equal(u.state, "ok");
  assert.deepEqual(u.entries.map((e) => [e.mangaId, e.day]), [[2, "2026-12-11"], [1, "2026-12-12"]]);
  assert.equal(u.entries[0].cover, "http://127.0.0.1:4591/api/cover/2");
  assert.equal(u.entries[0].file, "/data/covers/2-ab-w512");
  assert.equal(u.entries[1].file, "");
  assert.equal(u.leftOut, 3);
});

test("a failed reload keeps the entries and says why", () => {
  const u = loaded([manga(1, "2026-12-12")], 0);
  const failed = U.reduce(U.reduce(u, { type: "request" }), { type: "reply", reply: M.coreReply(0, ""), config });
  assert.equal(failed.state, "down");
  assert.equal(failed.entries.length, 1);
  assert.equal(U.notice(failed, "/c.json"), null, "the list stays");
  assert.equal(U.head(failed, "/c.json"), "miharchy-core is not running", "and the line over it says the reload failed");
  assert.equal(U.head(U.reduce(failed, { type: "request" }), "/c.json"), "", "a new load clears it");
  assert.equal(U.head(loaded([manga(1, "2026-12-12")], 2), "/c.json"), "2 library manga are left out: no estimate, past due, or finished.");
  assert.equal(U.notice({ state: "down", message: "", entries: [], leftOut: 0 }, "/c.json").title, "miharchy-core is not running");
});

test("the day headings are Today and Tomorrow, then the date, across a month end", () => {
  const now = new Date(2026, 11, 31, 23, 59).getTime();
  assert.equal(U.dayLabel("2026-12-31", now), "Today");
  assert.equal(U.dayLabel("2027-01-01", now), "Tomorrow");
  assert.equal(U.dayLabel("2027-01-02", now), "2027-01-02");
});

test("the left-out count is worded, and an empty view says it or why the list is empty", () => {
  assert.equal(U.leftOutText(0), "");
  assert.equal(U.leftOutText(1), "1 library manga is left out: no estimate, past due, or finished.");
  assert.equal(U.leftOutText(4), "4 library manga are left out: no estimate, past due, or finished.");
  assert.equal(U.notice(U.initial(), "/c.json").title, "Loading upcoming updates");
  assert.deepEqual(U.notice(loaded([], 5), "/c.json"), { title: "No upcoming updates", detail: "5 library manga are left out: no estimate, past due, or finished." });
  assert.match(U.notice(loaded([], 0), "/c.json").detail, /estimates their next chapter/);
  assert.equal(U.notice(U.reduce(U.initial(), { type: "config-missing" }), "/c.json").title, "No miharchy-core config");
});

test("Upcoming opens with c on Updates and from the palette; its keys move, open and go back", () => {
  const key = (k) => C.keyEvent(k, "", 0);
  const text = (t) => C.keyEvent(0, t, 0);
  assert.equal(C.dispatch({ palette: false, view: "updates" }, text("c")), "view.upcoming");
  assert.ok(C.paletteRows("upcoming").some((c) => c.id === "view.upcoming"));
  const up = { palette: false, view: "upcoming" };
  assert.equal(C.dispatch(up, text("j")), "upcoming.down");
  assert.equal(C.dispatch(up, key(C.KEY.Up)), "upcoming.up");
  assert.equal(C.dispatch(up, key(C.KEY.Return)), "upcoming.open");
  assert.equal(C.dispatch(up, key(C.KEY.Escape)), "upcoming.back", "Esc goes back to Updates, it does not quit");
  assert.equal(C.dispatch(up, key(C.KEY.Backspace)), "upcoming.back");
  assert.equal(C.dispatch(up, text("q")), "window.quit");
});
