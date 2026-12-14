const { test } = require("node:test");
const assert = require("node:assert/strict");
const L = require("./load")("Library.js");
const P = require("./load")("Prefs.js");

const KEY = "libraryGroup";
const prefs = (extra) => ({ ...P.defaults(L.PREFS), ...extra });
const m = (id, title, source, status, categories, extra) => ({ id, title, author: "", artist: "", genre: [], source, status, categories, downloads: 0, unread: 1, read: 0, bookmarks: 0, tracks: 0, ...extra });
const shelf = [
  m(1, "Alpha", "MangaDex", "ONGOING", [3]),
  m(2, "Bravo", "Comick", "COMPLETED", [4]),
  m(3, "Charlie", "MangaDex", "COMPLETED", [3, 4]),
  m(4, "Delta", "Comick", "", []),
  m(5, "Echo", "Gone (not installed)", "SOMETHING_NEW", [4]),
  m(6, "Foxtrot", "MangaDex", "UNKNOWN", [3]),
];
const cats = [{ id: 3, name: "Action" }, { id: 4, name: "Private" }];
const conn = { manga: shelf, categories: cats };
// What LibraryView builds: hidden categories out, then search and filters inside every tab.
const tabsFor = (p, query, show) => {
  const vis = L.unhidden(conn, p, show);
  return L.tabs(vis, L.apply(vis.manga, p, query || ""), p[KEY]);
};
const names = (t) => t.map((x) => x.name);
const ids = (list) => list.map((x) => x.id).sort((a, b) => a - b);
const by = (t, name) => ids(t.find((x) => x.name === name).manga);

test("the grouping is a pref in global meta, categories by default, and the key cycles it", () => {
  assert.equal(P.defaults(L.PREFS)[KEY], "categories");
  assert.deepEqual(L.cycleGroup(prefs()), { key: KEY, value: "source" });
  assert.deepEqual(L.cycleGroup(prefs({ [KEY]: "source" })), { key: KEY, value: "status" });
  assert.deepEqual(L.cycleGroup(prefs({ [KEY]: "status" })), { key: KEY, value: "categories" });
  assert.deepEqual(L.cycleGroup(prefs({ [KEY]: "junk" })), { key: KEY, value: "source" });
  assert.equal(L.groupLabel(prefs()), "");
  assert.match(L.summary(prefs({ [KEY]: "source" }), ""), /by source/);
  assert.match(L.summary(prefs({ [KEY]: "status" }), "x"), /by status +\/ x/);
  assert.equal(L.summary(prefs(), ""), "");
});

test("categories mode is today's tabs", () => {
  const t = tabsFor(prefs());
  assert.deepEqual(names(t), ["All", "Default", "Action", "Private"]);
  assert.deepEqual(by(t, "Private"), [2, 3, 5]);
});

test("by source: All, then one tab per source sorted by name, each manga in one", () => {
  const t = tabsFor(prefs({ [KEY]: "source" }));
  assert.deepEqual(names(t), ["All", "Comick", "Gone (not installed)", "MangaDex"]);
  assert.deepEqual(by(t, "All"), [1, 2, 3, 4, 5, 6]);
  assert.deepEqual(by(t, "Comick"), [2, 4]);
  assert.deepEqual(by(t, "MangaDex"), [1, 3, 6]);
  assert.deepEqual(by(t, "Gone (not installed)"), [5], "a removed source keeps its tab");
  assert.equal(new Set(t.map((x) => x.id)).size, t.length, "ids are unique");
  assert.ok(t.slice(1).every((x) => x.id < -1), "no clash with All, Default or a category id");
});

test("by status: unknown, empty and unlisted statuses land in Unknown", () => {
  const t = tabsFor(prefs({ [KEY]: "status" }));
  assert.deepEqual(names(t), ["All", "Completed", "Ongoing", "Unknown"]);
  assert.deepEqual(by(t, "Unknown"), [4, 5, 6]);
  assert.deepEqual(by(t, "Completed"), [2, 3]);
  assert.deepEqual(by(t, "Ongoing"), [1]);
});

test("search and filters apply inside every tab, and a tab they empty stays with the same id", () => {
  const p = prefs({ [KEY]: "source", libraryFilterDownloaded: "off" });
  const full = tabsFor(p);
  const t = tabsFor(p, "a");
  assert.deepEqual(by(t, "MangaDex"), [1, 3], "Alpha and Charlie hold an a, Foxtrot does not");
  assert.deepEqual(by(tabsFor(p, "title:delta"), "Comick"), [4]);
  assert.deepEqual(by(tabsFor(p, "title:delta"), "MangaDex"), []);
  assert.deepEqual(tabsFor(p, "title:delta").map((x) => x.id), full.map((x) => x.id), "ids hold while a search empties tabs");
  assert.deepEqual(by(tabsFor(p, "-delta"), "All"), [1, 2, 3, 5, 6]);
  const completed = prefs({ [KEY]: "status", libraryFilterCompleted: "include" });
  const c = tabsFor(completed);
  assert.deepEqual(by(c, "All"), [2, 3]);
  assert.deepEqual(by(c, "Ongoing"), []);
});

test("titles only in hidden categories stay out of the source and status tabs, until H shows them", () => {
  const hide = prefs({ libraryHiddenCategories: "[4]" });
  for (const mode of ["source", "status"]) {
    const p = { ...hide, [KEY]: mode };
    const t = tabsFor(p);
    assert.deepEqual(by(t, "All"), [1, 3, 4, 6], `${mode}: 2 and 5 are only in the hidden Private`);
    const shown = tabsFor(p, "", true);
    assert.deepEqual(by(shown, "All"), [1, 2, 3, 4, 5, 6], `${mode}: H shows them`);
  }
  const t = tabsFor({ ...hide, [KEY]: "source" });
  assert.deepEqual(names(t), ["All", "Comick", "MangaDex"], "a source with only hidden titles has no tab");
  assert.deepEqual(by(t, "Comick"), [4]);
  assert.deepEqual(by(t, "MangaDex"), [1, 3, 6], "a title in a hidden and a shown category stays");
});

test("odd names and statuses neither vanish nor make bogus tabs, and ids hold across H and mode changes", () => {
  const odd = [m(1, "A", "__proto__", "toString", []), m(2, "B", "constructor", "constructor", []), m(3, "C", "X", "ONGOING", [4])];
  const vis = { manga: odd, categories: [] };
  const src = L.tabs(vis, odd, "source");
  assert.deepEqual(src.map((t) => t.name), ["All", "X", "__proto__", "constructor"].sort((a, b) => a === "All" ? -1 : b === "All" ? 1 : a.localeCompare(b)));
  assert.ok(src.slice(1).every((t) => t.manga.length === 1));
  const st = L.tabs(vis, odd, "status");
  assert.deepEqual(st.map((t) => t.name), ["All", "Ongoing", "Unknown"]);
  assert.deepEqual(by(st, "Unknown"), [1, 2]);
  const hid = prefs({ libraryHiddenCategories: "[4]", [KEY]: "source" });
  const idOf = (t, n) => t.find((x) => x.name === n).id;
  assert.equal(idOf(tabsFor(hid, "", true), "MangaDex"), idOf(tabsFor(hid), "MangaDex"), "H does not renumber");
  assert.notEqual(idOf(tabsFor({ ...hid, [KEY]: "source" }), "Comick"), idOf(tabsFor({ ...hid, [KEY]: "status" }, "", true), "Completed"));
});

test("the mode survives a reload of prefs, and a bad stored value falls back", () => {
  const stored = (v) => ({ metas: [{ scope: "global", key: "miharchy." + KEY, value: v }] });
  assert.equal(P.read(L.PREFS, stored("status"), P.defaults(L.PREFS))[KEY], "status");
  assert.equal(P.read(L.PREFS, stored("genre"), P.defaults(L.PREFS))[KEY], "categories");
  assert.deepEqual(P.loadPayload(L.PREFS).body.keys.includes("miharchy." + KEY), true);
  assert.deepEqual(P.savePayload(KEY, "source"), { route: "meta.set", body: { metas: [{ scope: "global", key: "miharchy." + KEY, value: "source" }] } });
});

test("g groups in the library only", () => {
  const C = require("./load")("Commands.js");
  assert.equal(C.dispatch({ view: "library" }, C.keyEvent(0x47, "g", 0)), "library.group");
});
