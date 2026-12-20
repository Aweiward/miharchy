const { test } = require("node:test");
const assert = require("node:assert/strict");
const L = require("./load")("Library.js");
const P = require("./load")("Prefs.js");

const prefs = (extra) => ({ ...P.defaults(L.PREFS), ...extra });
const m = (id, title, source, status, categories) => ({ id, title, author: "", artist: "", genre: [], source, sourceId: "s" + source, sourceName: source, status, categories, downloads: 0, unread: 1, read: 0, bookmarks: 0, tracks: 0 });
const shelf = [
  m(1, "Alpha", "MangaDex", "ONGOING", [3]),
  m(2, "Bravo", "Comick", "COMPLETED", [4]),
  m(3, "Charlie", "MangaDex", "COMPLETED", [3, 4]),
  m(4, "Delta", "Comick", "ONGOING", [3]),
  m(5, "Echo", "MangaDex", "ONGOING", [4]),
];
const cats = [{ id: 3, name: "Action" }, { id: 4, name: "Private" }];
const ids = (list) => list.map((x) => x.id);
const state = (extra) => ({ ...L.initial(), ...extra });
const range = (l, manga, cursor) => L.reduce(l, { type: "range", manga, cursor }).selected;

test("V with nothing selected selects the cursor's manga", () => {
  assert.deepEqual(range(state(), shelf, 2), [3]);
});

// cursor is an index into the shown manga.
test("V extends from the last selected manga forwards and backwards, the cursor's last", () => {
  assert.deepEqual(range(state({ selected: [2] }), shelf, 4), [2, 3, 4, 5]);
  assert.deepEqual(range(state({ selected: [4] }), shelf, 1), [4, 3, 2]);
  assert.deepEqual(range(state({ selected: [3] }), shelf, 1), [3, 2]);
  assert.deepEqual(range(state({ selected: [3] }), shelf, 1).slice(-1), [2]);
});

test("V keeps an earlier selection and never duplicates", () => {
  assert.deepEqual(range(state({ selected: [1, 3] }), shelf, 3), [1, 3, 4]);
  assert.deepEqual(range(state({ selected: [1, 4] }), shelf, 1), [1, 4, 3, 2]);
  assert.deepEqual(range(state({ selected: [2] }), shelf, 1), [2]);
});

test("V ignores a selected manga the tab does not show: no anchor, and it does not ride along", () => {
  // 9 is selected last but is not in this tab; 2 is the visible anchor.
  assert.deepEqual(range(state({ selected: [2, 9] }), shelf, 4), [2, 3, 4, 5]);
  assert.deepEqual(range(state({ selected: [9] }), shelf, 1), [2]);
});

test("a second V goes on from the first one's cursor", () => {
  const once = range(state({ selected: [1] }), shelf, 1);
  assert.deepEqual(once, [1, 2]);
  assert.deepEqual(range(state({ selected: once }), shelf, 3), [1, 2, 3, 4]);
});

// A shift click gives the clicked index as the cursor and the old cursor as the anchor.
test("a shift click with nothing selected selects from the old cursor to the clicked manga, either way", () => {
  const click = (l, index, anchor) => L.reduce(l, { type: "range", manga: shelf, cursor: index, anchor }).selected;
  assert.deepEqual(click(state(), 3, 1), [2, 3, 4]);
  assert.deepEqual(click(state(), 0, 2), [3, 2, 1]);
  assert.deepEqual(click(state(), 2, 2), [3]);
  assert.deepEqual(click(state(), 2, undefined), [3], "no anchor: the clicked manga alone, as V");
  assert.deepEqual(click(state(), 2, 9), [3], "an anchor outside the tab is no anchor");
});

test("a shift click with a selection goes on from the last selected, not from the old cursor", () => {
  assert.deepEqual(L.reduce(state({ selected: [2] }), { type: "range", manga: shelf, cursor: 4, anchor: 0 }).selected, [2, 3, 4, 5]);
});

test("a ctrl click toggles the manga as v does", () => {
  const once = L.reduce(state(), { type: "select", id: 3 });
  assert.deepEqual(once.selected, [3]);
  assert.deepEqual(L.reduce(once, { type: "select", id: 5 }).selected, [3, 5]);
  assert.deepEqual(L.reduce(L.reduce(once, { type: "select", id: 5 }), { type: "select", id: 3 }).selected, [5]);
});

test("V does nothing with no manga under the cursor", () => {
  assert.deepEqual(range(state({ selected: [1] }), [], 0), [1]);
  assert.deepEqual(range(state({ selected: [1] }), shelf, 9), [1]);
});

test("V inside a filtered tab runs over the shown manga only", () => {
  const conn = { manga: shelf, categories: cats };
  const tabs = L.tabs(conn, L.apply(shelf, prefs(), ""), "category");
  const action = tabs.find((t) => t.id === 3).manga; // 1, 3, 4: Bravo and Echo are not in it
  assert.deepEqual(ids(action), [1, 3, 4]);
  assert.deepEqual(range(state({ selected: [1] }), action, 2), [1, 3, 4]);
  const searched = L.apply(shelf, prefs(), "a"); // a search leaves out the titles without an a
  const found = searched.map((x) => x.id);
  const sel = range(state({ selected: [found[0]] }), searched, searched.length - 1);
  assert.deepEqual(sel, found);
});

test("V inside a source tab and a status tab", () => {
  for (const mode of ["source", "status"]) {
    const tabs = L.tabs({ manga: shelf, categories: cats }, shelf, mode);
    for (const tab of tabs.filter((t) => t.id !== -1 && t.manga.length)) {
      const sel = range(state({ selected: [tab.manga[0].id] }), tab.manga, tab.manga.length - 1);
      assert.deepEqual(sel, ids(tab.manga), mode + " " + tab.name);
    }
  }
});

test("M's list is exactly the selected manga of the shown tab, in tab order", () => {
  const list = L.migrationList(shelf, [5, 1, 3]);
  assert.deepEqual(list, [
    { id: 1, title: "Alpha", sourceId: "sMangaDex", sourceName: "MangaDex", stalled: false },
    { id: 3, title: "Charlie", sourceId: "sMangaDex", sourceName: "MangaDex", stalled: false },
    { id: 5, title: "Echo", sourceId: "sMangaDex", sourceName: "MangaDex", stalled: false },
  ]);
});

test("M leaves out a selected manga the tab does not show: hidden, searched or filtered out", () => {
  const conn = { manga: shelf, categories: cats };
  // Private (4) is hidden: manga only in it (Echo, 5 and Bravo, 2) leave every tab.
  const visible = L.unhidden(conn, prefs({ libraryHiddenCategories: JSON.stringify([4]) }), false);
  const all = L.tabs(visible, L.apply(visible.manga, prefs(), ""), "category").find((t) => t.id === -1).manga;
  assert.ok(!ids(all).includes(2) && !ids(all).includes(5));
  assert.deepEqual(ids(L.migrationList(all, [1, 2, 5])), [1]);
  const found = L.apply(shelf, prefs(), "alpha");
  assert.deepEqual(ids(L.migrationList(found, [1, 2, 3])), [1]);
});

test("M works in every grouping mode", () => {
  for (const mode of ["category", "source", "status"]) {
    const tabs = L.tabs({ manga: shelf, categories: cats }, shelf, mode);
    for (const tab of tabs.filter((t) => t.manga.length)) {
      assert.deepEqual(ids(L.migrationList(tab.manga, ids(shelf))), ids(tab.manga), mode + " " + tab.name);
    }
  }
});

test("M with nothing selected has no list", () => {
  assert.deepEqual(L.migrationList(shelf, []), []);
  assert.deepEqual(L.migrationList([], [1]), []);
});

test("the hints name V and M", () => {
  const ctx = { prefs: prefs(), targets: 0, tabs: false, hidden: false };
  assert.match(L.hint(state(), ctx), /V range {3}M migrate/);
  assert.match(L.hint(state({ selected: [1] }), ctx), /V range[\s\S]*M migrate/);
});
