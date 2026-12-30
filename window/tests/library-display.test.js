// Fixed columns, the badges, hidden category tabs, random sort's fresh seed
// and what the search offers when nothing matches.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const L = require("./load")("Library.js");
const P = require("./load")("Prefs.js");

const prefs = (extra) => ({ ...P.defaults(L.PREFS), ...extra });
const row = (p, kind, id) => L.rows(p).find((r) => r.kind === kind && (id === undefined || r.id === id));

test("a column count from 1 to 10 fills the width, and 0 follows the cover size", () => {
  for (let n = 1; n <= 10; n++) {
    const p = prefs({ libraryColumns: String(n) });
    assert.equal(L.columns(p, 1379, 12), n);
    // What GridView lays out from the cell width.
    assert.equal(Math.floor(1379 / L.cellWidth(p, 12, 1379)), n);
  }
  assert.equal(L.cellWidth(prefs(), 12, 1379), 156);
  assert.equal(L.cellWidth(prefs({ libraryColumns: "3" }), 12), 156, "no width yet: the cover size");
  assert.equal(L.cellHeight(prefs({ libraryColumns: "4" }), 12, 1200), (300 - 12) * 1.5 + 54);
  assert.equal(L.columns(prefs({ libraryColumns: "4", libraryDisplay: "list" }), 1200, 12), 1);
});

test("the columns row cycles through auto and 1 to 10, and steps stop at the ends", () => {
  assert.equal(row(prefs(), "columns").label, "‹ Auto ›");
  assert.deepEqual(L.choose(prefs(), row(prefs(), "columns")), { key: "libraryColumns", value: "1" });
  const ten = prefs({ libraryColumns: "10" });
  assert.equal(row(ten, "columns").label, "‹ 10 ›");
  assert.deepEqual(L.choose(ten, row(ten, "columns")), { key: "libraryColumns", value: "0" });
  assert.equal(L.stepColumns(row(ten, "columns"), ten, 1).value, "10");
  assert.equal(L.stepColumns(row(ten, "columns"), ten, -1).value, "9");
  assert.equal(L.stepColumns(row(prefs(), "columns"), prefs(), -1).value, "0");
  assert.equal(L.stepColumns(row(prefs(), "badge"), prefs(), 1), null);
});

test("the unread and local badges are on until turned off", () => {
  const m = { unread: 4, downloads: 0, lang: "en", sourceId: "7" };
  const local = { ...m, sourceId: "0", lang: "other" };
  assert.deepEqual(L.badges(local, prefs()), { unread: 4, downloads: 0, lang: "local" });
  assert.equal(L.badges(local, prefs({ libraryBadgeLanguage: "on" })).lang, "local", "local wins the language's place");
  assert.equal(L.badges(local, prefs({ libraryBadgeLocal: "off" })).lang, "");
  assert.equal(L.badges(m, prefs({ libraryBadgeUnread: "off" })).unread, 0);
  assert.equal(L.badges(m, prefs()).lang, "");
});

test("hidden category tabs show again while a search runs", () => {
  const hidden = prefs({ libraryTabs: "off" });
  assert.equal(L.tabsShown(prefs(), ""), true);
  assert.equal(L.tabsShown(hidden, ""), false);
  assert.equal(L.tabsShown(hidden, "  "), false);
  assert.equal(L.tabsShown(hidden, "berserk"), true);
  assert.deepEqual(L.choose(prefs(), row(prefs(), "tabs", "libraryTabs")), { key: "libraryTabs", value: "off" });
});

test("picking Random draws a new seed every time it is picked, not only when picked again", () => {
  const p = prefs({ libraryRandomSeed: "5" });
  const saved = L.save(p, row(p, "sort", "random"), -1).prefs;
  assert.deepEqual(saved.map((c) => c.key), ["libraryRandomSeed", "librarySort"]);
  assert.notEqual(saved[0].value, "5");
  const perTab = prefs({ libraryPerCategorySort: "on", libraryRandomSeed: "5" });
  const category = L.save(perTab, row(perTab, "sort", "random"), 4);
  assert.deepEqual(category.prefs.map((c) => c.key), ["libraryRandomSeed"]);
  assert.equal(category.meta["miharchy.librarySort"], "random");
  assert.equal(L.save(perTab, row(perTab, "sort", "title"), 4).prefs, undefined);
});

test("the reply of library.texts reads by manga id", () => {
  assert.deepEqual(L.texts({ mangas: [{ id: 3, description: "d", notes: null }] })[3].description, "d");
  assert.deepEqual(L.texts({}), {});
  assert.deepEqual(L.textsPayload(), { route: "library.texts" });
});

test("a search over a sorted list keeps its order", () => {
  const manga = [3, 1, 2].map((id) => ({ id, title: "t" + id, genre: [], sourceId: "7" }));
  assert.deepEqual(L.searched(manga, "t -id=1").map((m) => m.id), [3, 2]);
  assert.equal(L.searched(manga, "  "), manga, "no query, the list itself");
});

test("the hint offers every source when the search matches nothing", () => {
  const state = { ...L.initial(), query: "zzz" };
  const ctx = { categoriesHint: "", targets: 0, prefs: prefs(), tabs: false, hidden: false, showHidden: false, pane: "none", noHits: true };
  assert.match(L.hint(state, ctx), /^enter search every source   esc clear search   /);
  assert.doesNotMatch(L.hint(state, ctx), /enter open|x remove/);
});

test("ten columns on a very narrow window never give a negative cell height", () => {
  const prefs = { libraryColumns: 10, libraryGridStyle: "compact" };
  assert.equal(L.cellHeight(prefs, 14, 50), 14);
});

test("the category chips that fit show, the current one among them, and More holds the rest", () => {
  const w = [40, 60, 60, 80];
  assert.deepEqual(L.foldTabs(w, 0, 258, 6, 50), { shown: [true, true, true, true], more: false });
  assert.deepEqual(L.foldTabs(w, 0, 257, 6, 50), { shown: [true, true, true, false], more: true });
  // The last tab is current: it takes the room of those before it.
  assert.deepEqual(L.foldTabs(w, 3, 257, 6, 50), { shown: [true, true, false, true], more: true });
  assert.deepEqual(L.foldTabs(w, 3, 100, 6, 50), { shown: [false, false, false, false], more: true });
  assert.deepEqual(L.foldTabs([], 0, 100, 6, 50), { shown: [], more: false });
});
