// The batch match step's compare panel: display only, and a downgrade is flagged.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const Mi = require("./load")("Migrate.js");
const M = require("./load")("Model.js");

const ok = (data) => M.coreReply(200, JSON.stringify(data));
const chapters = (...numbers) => numbers.map((n, i) => ({ id: i + 1, chapterNumber: n, isRead: false, isBookmarked: false, isDownloaded: false }));
const manga = (o) => ({ id: 1, title: "Eleceed", status: "ONGOING", ...o });
const f = (count, latest) => ({ title: "T", source: "S", count, latest, status: "Ongoing" });

test("a manga's facts: title, source, chapter count, latest chapter number and publishing status", () => {
  assert.deepEqual(Mi.facts(manga({ status: "COMPLETED" }), chapters(1, 2, 12.5), "MangaDex"), { title: "Eleceed", source: "MangaDex", count: 3, latest: 12.5, status: "Completed" });
});

test("unrecognized chapter numbers (-1) never count as the latest; no chapters give no latest", () => {
  assert.equal(Mi.facts(manga(), chapters(-1, -1, 4), "S").latest, 4);
  assert.equal(Mi.facts(manga(), chapters(-1), "S").latest, null);
  assert.deepEqual([Mi.facts(manga(), [], "S").count, Mi.facts(manga(), [], "S").latest], [0, null]);
});

test("an unknown count stays null, an odd status says Unknown", () => {
  const u = Mi.facts(manga({ status: "NEW_THING" }), undefined, "");
  assert.deepEqual([u.count, u.latest, u.status, u.source], [null, null, "Unknown", "?"]);
});

test("the downgrade flag: fewer flags, equal and more do not, an unknown count never does", () => {
  assert.equal(Mi.downgrade(f(120), f(95)), true);
  assert.equal(Mi.downgrade(f(120), f(119)), true);
  assert.equal(Mi.downgrade(f(120), f(120)), false);
  assert.equal(Mi.downgrade(f(120), f(130)), false);
  assert.equal(Mi.downgrade(f(0), f(0)), false);
  assert.equal(Mi.downgrade(f(120), f(0)), true, "an empty match is fewer");
  assert.equal(Mi.downgrade(f(null), f(95)), false);
  assert.equal(Mi.downgrade(f(120), f(null)), false);
  assert.equal(Mi.downgrade(f(null), f(null)), false);
});

const batch = (picks) => ({
  manga: [{ id: 1, title: "Eleceed", sourceName: "Old Site" }, { id: 2, title: "Other", sourceName: "Old Site" }],
  search: { query: "", groups: [{ items: [{ id: 40, title: "Eleceed" }, { id: 41, title: "Eleceed 2" }], source: { name: "New Site" } }, { items: [], source: { name: "New Site" } }] },
  picks,
  at: [0, 0],
  held: [null, null]
});

test("compare: loading until both reads are in, failed when one failed, null with no match", () => {
  const b = batch([0, -1]);
  assert.equal(Mi.compare({}, b, 1), null, "a skipped row has no panel");
  assert.equal(Mi.compare({}, b, 0).state, "loading");
  assert.equal(Mi.compare({ "get:1": f(10) }, b, 0).state, "loading");
  assert.equal(Mi.compare({ "get:1": null, "refresh:40": f(10) }, b, 0).state, "loading", "null marks a read on its way");
  assert.equal(Mi.compare({ "get:1": f(10), "refresh:40": false }, b, 0).state, "failed");
});

test("compare: five rows, the match's side follows the pick, and a downgrade is flagged with how many fewer", () => {
  const cmp = { "get:1": { title: "Eleceed", source: "Old Site", count: 120, latest: 119, status: "Ongoing" }, "refresh:40": { title: "Eleceed", source: "New Site", count: 95, latest: 94, status: "Completed" }, "refresh:41": f(150, 150) };
  const c = Mi.compare(cmp, batch([0, -1]), 0);
  assert.deepEqual(c.rows.map((r) => [r.label, r.cur, r.next]), [["Title", "Eleceed", "Eleceed"], ["Source", "Old Site", "New Site"], ["Chapters", "120", "95"], ["Latest chapter", "119", "94"], ["Status", "Ongoing", "Completed"]]);
  assert.deepEqual([c.state, c.downgrade, c.drop, c.unknown], ["ok", true, 25, false]);
  const other = Mi.compare(cmp, batch([1, -1]), 0);
  assert.deepEqual([other.downgrade, other.drop], [false, 0], "the other result has more chapters");
});

test("compare: equal and unknown counts do not flag; unknown says so", () => {
  const b = batch([0, -1]);
  assert.equal(Mi.compare({ "get:1": f(10), "refresh:40": f(10) }, b, 0).downgrade, false);
  const u = Mi.compare({ "get:1": f(null), "refresh:40": f(10) }, b, 0);
  assert.deepEqual([u.downgrade, u.unknown, u.rows[2].cur], [false, true, "?"]);
});

test("compareReads asks for the current entry from the database and the match from its source, once", () => {
  const b = batch([0, -1]);
  assert.deepEqual(Mi.compareReads({}, b, 0), [
    { key: "get:1", payload: { route: "manga.get", body: { id: 1 } }, source: "Old Site" },
    { key: "refresh:40", payload: { route: "manga.refresh", body: { id: 40 } }, source: "New Site" },
  ]);
  assert.deepEqual(Mi.compareReads({ "get:1": null, "refresh:40": false }, b, 0), [], "pending and failed reads are not asked again");
  assert.deepEqual(Mi.compareReads({ "get:1": f(1) }, b, 0).map((r) => r.key), ["refresh:40"]);
  assert.deepEqual(Mi.compareReads({}, b, 1), [], "no match, no read");
});

test("compareFacts reads core's replies: refresh sends chapters beside the manga, get inside it", () => {
  const viaRefresh = Mi.compareFacts(ok({ manga: manga(), chapters: chapters(1, 2, 3) }), "New Site");
  assert.deepEqual([viaRefresh.count, viaRefresh.latest, viaRefresh.source], [3, 3, "New Site"]);
  const viaGet = Mi.compareFacts(ok({ manga: manga({ chapters: chapters(1, 2) }) }), "Old Site");
  assert.deepEqual([viaGet.count, viaGet.latest], [2, 2]);
  assert.equal(Mi.compareFacts(M.coreReply(500, "{}"), "x"), false);
});

test("the panel is display only: the batch and what it migrates do not change", () => {
  const b = batch([0, -1]);
  const before = JSON.stringify([b, Mi.jobs(b)]);
  Mi.compare({ "get:1": f(120), "refresh:40": f(95) }, b, 0);
  Mi.compareReads({}, b, 0);
  assert.equal(JSON.stringify([b, Mi.jobs(b)]), before);
});
