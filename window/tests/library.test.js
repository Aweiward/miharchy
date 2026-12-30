const { test } = require("node:test");
const assert = require("node:assert/strict");
const L = require("./load")("Library.js");
const P = require("./load")("Prefs.js");
const C = require("./load")("Chapters.js");

const manga = (id, title, extra) => ({
  id, title, author: "", artist: "", genre: [], unread: 0, read: 0, total: 0, downloads: 0, bookmarks: 0,
  status: "ONGOING", tracks: 0, lastRead: 0, latestUpload: 0, lastUpdate: 0, added: 0, ...extra
});
const ids = (list) => list.map((m) => m.id);
const prefs = (extra) => ({ ...P.defaults(L.PREFS), ...extra });

const shelf = [
  manga(1, "Berserk", { author: "Kentaro Miura", genre: ["Action", "Dark Fantasy"], unread: 5, read: 2, total: 7, downloads: 3, status: "COMPLETED", added: 30, lastRead: 100, latestUpload: 5, lastUpdate: 50 }),
  manga(2, "ajin", { author: "Gamon Sakurai", genre: ["Horror"], read: 4, total: 4, bookmarks: 1, tracks: 1, added: 10, lastRead: 300, latestUpload: 9, lastUpdate: 70 }),
  manga(3, "Chainsaw Man", { artist: "Tatsuki Fujimoto", genre: ["Action"], unread: 12, total: 12, added: 20, latestUpload: 20, lastUpdate: 10 }),
  manga(4, "Dorohedoro", { unread: 5, read: 1, total: 6, downloads: 1, added: 40, lastRead: 200, latestUpload: 1, lastUpdate: 90 })
];

test("the defaults sort by title ascending with every filter off", () => {
  assert.deepEqual(P.defaults(L.PREFS), {
    librarySort: "title", librarySortDirection: "asc", libraryDisplay: "grid",
    libraryGridStyle: "comfortable", libraryCoverSize: "medium", libraryColumns: "0", libraryCategory: "-1",
    libraryFilterDownloaded: "off", libraryFilterUnread: "off", libraryFilterStarted: "off",
    libraryFilterBookmarked: "off", libraryFilterCompleted: "off", libraryFilterTracked: "off",
    libraryBadgeUnread: "on", libraryBadgeDownloads: "off", libraryBadgeLocal: "on", libraryBadgeLanguage: "off", libraryTabs: "on", libraryTabCounts: "off",
    libraryPerCategorySort: "off", libraryAllSort: "", libraryAllSortDirection: "",
    libraryRandomSeed: "0", libraryFilterTrackers: "{}", libraryHiddenCategories: "[]", libraryGroup: "categories"
  });
  assert.deepEqual(ids(L.apply(shelf, prefs(), "")), [2, 1, 3, 4], "title ignores case");
});

test("search keeps manga whose title, author, artist or genre holds every word, ignoring case", () => {
  assert.deepEqual(ids(L.apply(shelf, prefs(), "BERS")), [1]);
  assert.deepEqual(ids(L.apply(shelf, prefs(), "miura")), [1], "author");
  assert.deepEqual(ids(L.apply(shelf, prefs(), "fujimoto")), [3], "artist");
  assert.deepEqual(ids(L.apply(shelf, prefs(), "action")), [1, 3], "genre");
  assert.deepEqual(ids(L.apply(shelf, prefs(), "  action   dark ")), [1], "each word must match");
  assert.deepEqual(ids(L.apply(shelf, prefs(), "")), [2, 1, 3, 4]);
  assert.deepEqual(L.apply(shelf, prefs(), "zzz"), []);
});

test("each filter includes or excludes manga by its test", () => {
  const only = (key, state) => ids(L.apply(shelf, prefs({ [key]: state }), ""));
  assert.deepEqual(only("libraryFilterDownloaded", "include"), [1, 4]);
  assert.deepEqual(only("libraryFilterDownloaded", "exclude"), [2, 3]);
  assert.deepEqual(only("libraryFilterUnread", "include"), [1, 3, 4]);
  assert.deepEqual(only("libraryFilterStarted", "include"), [2, 1, 4]);
  assert.deepEqual(only("libraryFilterStarted", "exclude"), [3]);
  assert.deepEqual(only("libraryFilterBookmarked", "include"), [2]);
  assert.deepEqual(only("libraryFilterCompleted", "include"), [1]);
  assert.deepEqual(only("libraryFilterTracked", "exclude"), [1, 3, 4]);
});

test("active filters and the search all apply together", () => {
  const p = prefs({ libraryFilterUnread: "include", libraryFilterDownloaded: "exclude" });
  assert.deepEqual(ids(L.apply(shelf, p, "")), [3]);
  assert.deepEqual(L.apply(shelf, p, "berserk"), []);
});

test("each sort orders by its value, and descending reverses it", () => {
  const order = (sort, dir) => ids(L.apply(shelf, prefs({ librarySort: sort, librarySortDirection: dir }), ""));
  assert.deepEqual(order("title", "desc"), [4, 3, 1, 2]);
  assert.deepEqual(order("total", "asc"), [2, 4, 1, 3]);
  assert.deepEqual(order("lastRead", "desc"), [2, 4, 1, 3]);
  assert.deepEqual(order("lastUpdate", "desc"), [4, 2, 1, 3]);
  assert.deepEqual(order("latestChapter", "asc"), [4, 1, 2, 3]);
  assert.deepEqual(order("added", "asc"), [2, 3, 1, 4]);
});

test("unread count keeps manga with nothing unread last in both directions, as Mihon does", () => {
  const order = (dir) => ids(L.apply(shelf, prefs({ librarySort: "unread", librarySortDirection: dir }), ""));
  assert.deepEqual(order("asc"), [1, 4, 3, 2]);
  assert.deepEqual(order("desc"), [3, 1, 4, 2]);
});

test("ties fall back to title ascending, even when the sort is descending, then to id", () => {
  const tied = [manga(5, "b", { total: 3 }), manga(6, "A", { total: 3 }), manga(7, "a", { total: 3 }), manga(8, "z", { total: 9 })];
  assert.deepEqual(ids(L.apply(tied, prefs({ librarySort: "total", librarySortDirection: "desc" }), "")), [8, 6, 7, 5]);
  assert.deepEqual(ids(L.apply(tied, prefs({ librarySort: "total", librarySortDirection: "asc" }), "")), [6, 7, 5, 8]);
});

test("the panel lists the filters, then the sorts, then the display modes, with their states", () => {
  const rows = L.rows(prefs({ libraryFilterUnread: "exclude", librarySort: "added", librarySortDirection: "desc" }));
  assert.deepEqual(rows.map((r) => r.label), ["Downloaded", "Unread", "Started", "Bookmarked", "Completed", "Tracked",
    "Title", "Total chapters", "Last read", "Last update", "Unread count", "Latest chapter", "Chapter fetch date", "Date added",
    "Tracker mean score", "Random", "Cover grid", "List",
    "Comfortable", "Compact", "Cover only", "Small", "Medium", "Large", "‹ Auto ›",
    "Unread chapters", "Downloaded chapters", "Local source", "Language", "Category tabs", "Number of items", "Sort per category"]);
  assert.deepEqual(rows.filter((r) => r.kind === "display").map((r) => r.state), ["picked", "unpicked"]);
  assert.deepEqual(rows.filter((r) => r.kind === "filter").map((r) => r.state), ["off", "exclude", "off", "off", "off", "off"]);
  assert.deepEqual(rows.filter((r) => r.kind === "sort").map((r) => r.state), ["", "", "", "", "", "", "", "desc", "", ""]);
});

test("choosing a filter cycles off, include, exclude, off", () => {
  let p = prefs();
  const unread = () => L.rows(p).find((r) => r.id === "unread" && r.kind === "filter");
  const seen = [];
  for (let i = 0; i < 3; i++) {
    const c = L.choose(p, unread());
    assert.equal(c.key, "libraryFilterUnread");
    p = { ...p, [c.key]: c.value };
    seen.push(p.libraryFilterUnread);
  }
  assert.deepEqual(seen, ["include", "exclude", "off"]);
});

test("choosing another sort keeps the direction; choosing the same sort again flips it", () => {
  const p = prefs({ librarySortDirection: "desc" });
  const row = (id) => L.rows(p).find((r) => r.kind === "sort" && r.id === id);
  assert.deepEqual(L.choose(p, row("unread")), { key: "librarySort", value: "unread" });
  assert.deepEqual(L.choose(p, row("title")), { key: "librarySortDirection", value: "asc" });
  const title = L.rows(prefs()).find((r) => r.kind === "sort" && r.id === "title");
  assert.deepEqual(L.choose(prefs(), title), { key: "librarySortDirection", value: "desc" });
});

test("a display row picks its mode, and the toggle key switches between grid and list", () => {
  const list = L.rows(prefs()).find((r) => r.kind === "display" && r.id === "list");
  assert.deepEqual(L.choose(prefs(), list), { key: "libraryDisplay", value: "list" });
  assert.deepEqual(L.toggleDisplay(prefs()), { key: "libraryDisplay", value: "list" });
  assert.deepEqual(L.toggleDisplay(prefs({ libraryDisplay: "list" })), { key: "libraryDisplay", value: "grid" });
  assert.deepEqual(L.apply(shelf, prefs({ libraryDisplay: "list" }), ""), L.apply(shelf, prefs(), ""), "the display mode hides nothing");
});

test("a grid style or cover size row picks it, and the panel marks the picked one", () => {
  const p = prefs({ libraryGridStyle: "compact", libraryCoverSize: "large" });
  const of = (kind) => L.rows(p).filter((r) => r.kind === kind);
  assert.deepEqual(of("style").map((r) => r.state), ["unpicked", "picked", "unpicked"]);
  assert.deepEqual(of("size").map((r) => r.state), ["unpicked", "unpicked", "picked"]);
  assert.deepEqual(L.choose(p, of("style")[2]), { key: "libraryGridStyle", value: "covers" });
  assert.deepEqual(L.choose(p, of("size")[0]), { key: "libraryCoverSize", value: "small" });
});

test("each grid style and cover size survives a restart, and a bad stored value falls back to the default", () => {
  const meta = (pairs) => ({ metas: Object.entries(pairs).map(([k, value]) => ({ scope: "global", key: P.PREFIX + k, value })) });
  for (const style of ["comfortable", "compact", "covers"]) {
    for (const size of ["small", "medium", "large"]) {
      const read = P.read(L.PREFS, meta({ libraryGridStyle: style, libraryCoverSize: size }), P.defaults(L.PREFS));
      assert.equal(read.libraryGridStyle, style);
      assert.equal(read.libraryCoverSize, size);
    }
  }
  const bad = P.read(L.PREFS, meta({ libraryGridStyle: "huge", libraryCoverSize: "9" }), P.defaults(L.PREFS));
  assert.equal(bad.libraryGridStyle, "comfortable");
  assert.equal(bad.libraryCoverSize, "medium");
  assert.equal(L.toggleDisplay(prefs({ libraryGridStyle: "covers", libraryDisplay: "list" })).value, "grid", "L keeps the style: it lives in its own key");
});

test("the cover size changes the cell and so the column count; the list has one column", () => {
  const fs = 12, width = 1000;
  const cols = (extra) => L.columns(prefs(extra), width, fs);
  assert.deepEqual(["small", "medium", "large"].map((s) => L.cellWidth(prefs({ libraryCoverSize: s }), fs)), [120, 156, 204]);
  assert.deepEqual(["small", "medium", "large"].map((s) => cols({ libraryCoverSize: s })), [8, 6, 4]);
  for (const style of ["comfortable", "compact", "covers"]) {
    assert.equal(cols({ libraryGridStyle: style }), 6, style + " keeps the medium columns");
    assert.equal(cols({ libraryGridStyle: style, libraryDisplay: "list" }), 1, style + " list");
  }
  assert.equal(L.cellHeight(prefs(), fs), (156 - 12) * 1.5 + 54, "comfortable: the cover and two title lines");
  assert.equal(L.cellHeight(prefs({ libraryGridStyle: "compact" }), fs), (156 - 12) * 1.5 + 12);
  assert.equal(L.cellHeight(prefs({ libraryGridStyle: "covers" }), fs), (156 - 12) * 1.5 + 12);
  assert.equal(L.columns(prefs({ libraryCoverSize: "bogus" }), width, fs), 6, "an unknown size is medium");
});

test("the column count stays at least 1 for a view not yet sized or narrower than one cell", () => {
  for (const width of [0, -50, 100, NaN, undefined]) assert.equal(L.columns(prefs(), width, 12), 1, String(width));
  assert.equal(L.columns(prefs(), 1000, 0), 1, "no font size yet");
  assert.equal(L.columns(prefs(), 156 * 3, 12), 3, "an exact fit");
  assert.equal(L.columns(prefs(), 156 * 3 - 1, 12), 2);
});

test("h j k l move the cursor by one and by the visible columns in every mode", () => {
  const count = 20;
  const modes = [
    { libraryDisplay: "list" },
    ...["comfortable", "compact", "covers"].flatMap((style) =>
      ["small", "medium", "large"].map((size) => ({ libraryGridStyle: style, libraryCoverSize: size })))
  ];
  for (const mode of modes) {
    const cols = L.columns(prefs(mode), 1000, 12);
    const move = (from, id) => L.reduce({ ...L.initial(), cursor: from }, { type: "move", by: L.step(id, cols), count }).cursor;
    const label = JSON.stringify(mode);
    assert.equal(move(5, "library.right"), 6, label);
    assert.equal(move(5, "library.left"), 4, label);
    assert.equal(move(5, "library.down"), Math.min(count - 1, 5 + cols), label);
    assert.equal(move(10, "library.up"), Math.max(0, 10 - cols), label);
    assert.equal(move(0, "library.up"), 0, label + " stops at the top");
    assert.equal(move(0, "library.left"), 0, label);
    assert.equal(move(count - 1, "library.down"), count - 1, label + " stops at the end");
    assert.equal(move(count - 1, "library.right"), count - 1, label);
  }
  assert.equal(L.step("library.open", 4), 0, "other commands do not move");
});

test("a badge or the tab count row turns it on and off", () => {
  const row = (p, id) => L.rows(p).find((r) => r.id === id);
  assert.deepEqual(L.choose(prefs(), row(prefs(), "libraryBadgeDownloads")), { key: "libraryBadgeDownloads", value: "on" });
  const on = prefs({ libraryTabCounts: "on" });
  assert.equal(row(on, "libraryTabCounts").state, "on");
  assert.deepEqual(L.choose(on, row(on, "libraryTabCounts")), { key: "libraryTabCounts", value: "off" });
});

test("the cover shows unread always, downloads and the language only with their badge on", () => {
  const m = manga(1, "x", { unread: 4, downloads: 2, lang: "en" });
  assert.deepEqual(L.badges(m, prefs()), { unread: 4, downloads: 0, lang: "" });
  assert.deepEqual(L.badges(m, prefs({ libraryBadgeDownloads: "on", libraryBadgeLanguage: "on" })), { unread: 4, downloads: 2, lang: "EN" });
  assert.deepEqual(L.badges(manga(2, "y", { lang: "" }), prefs({ libraryBadgeLanguage: "on" })).lang, "", "a missing source has no language");
});

test("a tab shows its manga count when the count is on or a search runs, as Mihon", () => {
  const entry = { name: "Action", manga: [shelf[0], shelf[2]] };
  assert.equal(L.tabLabel(entry, prefs(), ""), "Action");
  assert.equal(L.tabLabel(entry, prefs({ libraryTabCounts: "on" }), ""), "Action (2)");
  assert.equal(L.tabLabel(entry, prefs(), " ber "), "Action (2)");
});

test("continue reading takes the next unread chapter by the manga's own chapter filters and sort", () => {
  const ch = (id, number, read, extra) => ({ id, number, sourceOrder: number, read, downloaded: false, bookmarked: false, uploadDate: 0, ...extra });
  // Newest first, as Browse.toChapters() holds them.
  const chapters = [ch(4, 4, false), ch(3, 3, false, { downloaded: true }), ch(2, 2, false), ch(1, 1, true)];
  const cp = (extra) => ({ ...P.defaults(C.PREFS), ...extra });
  assert.equal(L.continueChapter(chapters, cp()).id, 2, "the oldest unread in source order");
  assert.equal(L.continueChapter(chapters, cp({ chapterSortDirection: "asc" })).id, 2, "the direction does not change which is next");
  assert.equal(L.continueChapter(chapters, cp({ chapterFilterDownloaded: "include" })).id, 3, "a filter skips the chapters it hides");
  assert.equal(L.continueChapter(chapters.map((c) => ({ ...c, read: true })), cp()), null);
});

test("continue reading takes a manga's excluded scanlators and Downloaded only, as the chapter list does", () => {
  const ch = (id, number, read, extra) => ({ id, number, sourceOrder: number, read, downloaded: false, bookmarked: false, uploadDate: 0, scanlator: "", ...extra });
  const meta = [{ key: "miharchy.excludedScanlators", value: "[\"Bad\"]" }];
  const global = [{ key: "miharchy.chapterSortDirection", value: "asc" }];
  const chapters = [ch(3, 3, false, { downloaded: true }), ch(2, 2, false), ch(1, 1, false, { scanlator: "Bad" })];
  assert.equal(L.continueChapter(chapters, L.chapterPrefs({ metas: { nodes: global }, manga: { meta } }, false)).id, 2);
  assert.equal(L.continueChapter(chapters, L.chapterPrefs({ metas: { nodes: global }, manga: { meta } }, true)).id, 3);
  assert.equal(L.chapterPrefs({}, false).chapterSortDirection, "desc", "an empty reply gives the defaults");
});

test("the change category rows say whether all, some or none of the chosen manga are in each category", () => {
  const cats = [{ id: 1, name: "Action" }, { id: 2, name: "Drama" }, { id: 3, name: "Later" }];
  const chosen = [manga(1, "a", { categories: [1, 2] }), manga(2, "b", { categories: [1] })];
  const rows = L.categoryRows(cats, chosen);
  assert.deepEqual(rows.map((r) => [r.name, r.state]), [["Action", "all"], ["Drama", "some"], ["Later", "none"]]);
  assert.deepEqual(L.categoryPayload(rows[0], [1, 2]).body, { ids: [1, 2], removeFromCategories: [1] }, "all in: choosing takes them out");
  assert.deepEqual(L.categoryPayload(rows[1], [1, 2]).body, { ids: [1, 2], addToCategories: [2] }, "some in: choosing puts every one in");
  assert.deepEqual(L.categoryPayload(rows[2], [1, 2]).body, { ids: [1, 2], addToCategories: [3] });
});

test("an added manga goes to the default category, to none, or asks, as Mihon", () => {
  const cats = [{ id: 2, name: "Action" }];
  assert.equal(L.defaultCategory("2", cats), 2);
  assert.equal(L.defaultCategory("0", cats), 0, "Default: no category");
  assert.equal(L.defaultCategory("ask", cats), -1);
  assert.equal(L.defaultCategory("7", cats), -1, "a deleted category asks");
  assert.equal(L.defaultCategory("ask", []), 0, "with no categories there is nothing to ask");
  assert.deepEqual(L.moveToPayload(9, 3, []).body, { ids: [9], clearCategories: true, addToCategories: [3] }, "exactly the default category");
  assert.deepEqual(L.moveToPayload(9, 0, []).body, { ids: [9], clearCategories: true, addToCategories: [] }, "Default: out of every category");
});

test("the header names the search, the active filters and a sort other than the default", () => {
  assert.equal(L.summary(prefs(), ""), "");
  assert.equal(L.narrowed(prefs(), ""), false);
  const p = prefs({ libraryFilterUnread: "include", libraryFilterDownloaded: "exclude", librarySort: "unread", librarySortDirection: "desc" });
  assert.equal(L.summary(p, " ber "), "/ ber   not downloaded, unread   unread count ↓");
  assert.equal(L.narrowed(p, ""), true);
  assert.equal(L.narrowed(prefs(), "x"), true);
  assert.equal(L.narrowed(prefs({ librarySort: "added" }), ""), false, "a sort hides nothing");
  assert.equal(L.summary(prefs({ librarySortDirection: "desc" }), ""), "title ↓");
});

test("the toolbar counts the filters that are on, trackers included, and names the sort", () => {
  assert.equal(L.filterCount(prefs()), 0);
  assert.equal(L.filterCount(prefs({ libraryFilterUnread: "include", libraryFilterDownloaded: "exclude" })), 2, "an exclude counts");
  const p = prefs({ loggedInTrackers: [{ id: 1, name: "MyAnimeList" }, { id: 2, name: "AniList" }], libraryFilterTrackers: JSON.stringify({ 1: "include", 7: "include" }), libraryFilterStarted: "include" });
  assert.equal(L.filterCount(p), 2, "a logged-out tracker's state does not count");
  assert.equal(L.sortLabel(prefs()), "Title ↑");
  assert.equal(L.sortLabel(prefs({ librarySort: "unread", librarySortDirection: "desc" })), "Unread count ↓");
  assert.equal(L.sortLabel(prefs({ librarySort: "nonsense" })), "Title ↑", "an unknown sort reads as the default");
});

test("a toolbar click puts the panel cursor on the first filter or the first sort row", () => {
  assert.equal(L.firstRow(prefs(), "filter"), 0);
  const sorts = L.rows(prefs()).findIndex((r) => r.kind === "sort");
  assert.equal(L.firstRow(prefs(), "sort"), sorts);
  const withTrackers = prefs({ loggedInTrackers: [{ id: 1, name: "MyAnimeList" }] });
  assert.equal(L.firstRow(withTrackers, "sort"), sorts + 1, "the tracker rows come before the sorts");
  assert.equal(L.firstRow(prefs(), "nothing"), 0);
});

// The Library view's state: Library.reduce, Library.scope, Library.hint.
const state = (extra) => ({ ...L.initial(), ...extra });
const cat = (id, name, list) => ({ id, name, manga: list });
const all = cat(-1, "All", shelf);
const tabs = [all, cat(0, "Default", shelf.slice(0, 2)), cat(7, "Seinen", shelf.slice(2))];

test("a move keeps the cursor inside the shown manga", () => {
  assert.equal(L.reduce(state({ cursor: 1 }), { type: "move", by: 2, count: 4 }).cursor, 3);
  assert.equal(L.reduce(state({ cursor: 3 }), { type: "move", by: 5, count: 4 }).cursor, 3);
  assert.equal(L.reduce(state({ cursor: 1 }), { type: "move", by: -4, count: 4 }).cursor, 0);
  assert.equal(L.reduce(state({ cursor: 0 }), { type: "move", by: 1, count: 0 }).cursor, 0);
});

test("a click puts the cursor or the category there and disarms x and X", () => {
  assert.deepEqual(L.reduce(state({ armed: "remove" }), { type: "point", index: 2 }), state({ cursor: 2 }));
  assert.deepEqual(L.reduce(state({ armed: "delete" }), { type: "tab", id: 7 }), state({ category: 7 }));
});

test("tab and shift-tab switch the category and wrap", () => {
  assert.equal(L.reduce(state({ category: -1 }), { type: "switch", by: 1, switcher: tabs }).category, 0);
  assert.equal(L.reduce(state({ category: 7 }), { type: "switch", by: 1, switcher: tabs }).category, -1);
  assert.equal(L.reduce(state({ category: -1 }), { type: "switch", by: -1, switcher: tabs }).category, 7);
  // A deleted category counts as All.
  assert.equal(L.reduce(state({ category: 99 }), { type: "switch", by: 1, switcher: tabs }).category, 0);
});

test("the cursor follows its manga when the rows change, and another category starts at the top", () => {
  const first = L.reduce(state(), { type: "shown", was: null, shown: all });
  assert.equal(first.cursor, 0);
  const on = L.reduce(state({ cursor: 2, selected: [3, 4] }), { type: "shown", was: all, shown: cat(-1, "All", [shelf[2], shelf[0], shelf[3]]) });
  assert.equal(on.cursor, 0, "Chainsaw Man moved to the top");
  assert.deepEqual(on.selected, [3, 4]);
  const gone = L.reduce(state({ cursor: 2, selected: [3, 4] }), { type: "shown", was: all, shown: cat(-1, "All", [shelf[0], shelf[1], shelf[3]]) });
  assert.equal(gone.cursor, 2, "its own left: the nearest one after it");
  assert.deepEqual(gone.selected, [4], "a manga that left leaves the selection");
  assert.equal(L.reduce(state({ cursor: 3 }), { type: "shown", was: all, shown: tabs[2] }).cursor, 0);
});

// LibraryView skips the write of an unchanged state: a write from
// onShownChanged while a binding on the state updates is a binding loop.
test("a shown change that moves neither the cursor nor the selection keeps the state", () => {
  const start = state();
  assert.equal(L.reduce(start, { type: "shown", was: null, shown: all }), start, "the first shown");
  const on = state({ cursor: 1, selected: [3] });
  assert.equal(L.reduce(on, { type: "shown", was: all, shown: cat(-1, "All", [shelf[0], shelf[1], shelf[2]]) }), on, "rows after the cursor left");
});

test("the shown event changes neither the category nor the search", () => {
  const next = L.reduce(state({ category: 7, query: "ber", cursor: 2 }), { type: "shown", was: all, shown: tabs[2] });
  assert.equal(next.category, 7);
  assert.equal(next.query, "ber");
});

test("the search query, the categories screen and the options panel", () => {
  assert.equal(L.reduce(state(), { type: "query", query: "ber" }).query, "ber");
  assert.equal(L.reduce(state(), { type: "screen", screen: "categories" }).screen, "categories");
  assert.equal(L.reduce(state(), { type: "options", open: true }).options, true);
  assert.equal(L.reduce(state({ options: true, optionsCursor: 2 }), { type: "options", open: false }).options, false);
  assert.equal(L.reduce(state({ optionsCursor: 0 }), { type: "optionsMove", by: -1, count: 5 }).optionsCursor, 4);
  assert.equal(L.reduce(state({ optionsCursor: 4 }), { type: "optionsMove", by: 1, count: 5 }).optionsCursor, 0);
  assert.equal(L.reduce(state(), { type: "optionsPoint", index: 3 }).optionsCursor, 3);
});

test("the scope: the categories screen, then a remove armed, the categories panel, the options panel", () => {
  assert.equal(L.scope(state()), "library");
  assert.equal(L.scope(state({ screen: "categories", armed: "remove", pickIds: [1], options: true })), "categories");
  assert.equal(L.scope(state({ armed: "remove", pickIds: [1], options: true })), "library-remove");
  assert.equal(L.scope(state({ armed: "delete" })), "library");
  assert.equal(L.scope(state({ pickIds: [1], options: true })), "library-categories");
  assert.equal(L.scope(state({ options: true })), "library-options");
});

test("the hint follows the screen, the panels, the note, an arm, the error and the selection", () => {
  const ctx = (extra) => ({ categoriesHint: "CAT", targets: 2, prefs: prefs(), tabs: true, ...extra });
  const tail = "u update   c categories   e feed   D queue   s sync   ";
  const cases = [
    [state({ screen: "categories", pickIds: [1] }), ctx(), "CAT"],
    [state({ pickIds: [1], options: true }), ctx(), "j k move   enter in or out   esc close   "],
    [state({ options: true, note: "n" }), ctx(), "j k move   enter change   esc close   "],
    [state({ note: "Checking", armed: "remove" }), ctx(), "Checking   "],
    [state({ armed: "remove" }), ctx(), "x again to remove 2 manga from the library   d also delete the downloads   esc keep   "],
    [state({ armed: "remove" }), ctx({ targets: 1 }), "x again to remove the manga from the library   d also delete the downloads   esc keep   "],
    [state({ armed: "delete" }), ctx(), "X again to delete the downloads of 2 manga, any other key keeps them   "],
    [state({ error: "Server down", selected: [1, 2] }), ctx(), "Server down   2 selected   v select   V range   A all   I invert   R read   U unread   d download   X delete downloads   C categories   M migrate   x remove   esc clear   "],
    [state({ error: "Server down" }), ctx(), "Server down   enter open   space read   v select   V range   M migrate   x remove   / search   F sort & filter   L list   tab category   g group   " + tail],
    [state(), ctx(), "enter open   space read   v select   V range   M migrate   x remove   / search   F sort & filter   L list   tab category   g group   " + tail],
    [state({ query: "b" }), ctx({ tabs: false, prefs: prefs({ libraryDisplay: "list" }) }), "enter open   space read   v select   V range   M migrate   x remove   esc clear search   F sort & filter   L grid   g group   " + tail],
  ];
  for (const [s, c, hint] of cases) assert.equal(L.hint(s, c), hint);
});

test("the hint names the key that shows the pane: i docked, p as a drawer, none without one", () => {
  const ctx = (pane) => ({ categoriesHint: "", targets: 1, prefs: prefs(), tabs: false, pane });
  assert.ok(L.hint(state(), ctx("docked")).endsWith("D queue   s sync   i pane   "));
  assert.ok(L.hint(state(), ctx("drawer")).endsWith("D queue   s sync   p pane   "));
  assert.ok(L.hint(state(), ctx("none")).endsWith("D queue   s sync   "));
  assert.ok(L.hint(state(), ctx(undefined)).endsWith("D queue   s sync   "));
  assert.ok(!L.hint(state({ selected: [1] }), ctx("docked")).includes("pane"), "a selection's hint stays as it was");
});

test("x and X arm once when there is something to act on; the same key again disarms", () => {
  assert.equal(L.reduce(state(), { type: "arm", kind: "remove", ready: true }).armed, "remove");
  assert.equal(L.reduce(state(), { type: "arm", kind: "remove", ready: false }).armed, "");
  assert.equal(L.reduce(state({ armed: "remove" }), { type: "arm", kind: "remove", ready: true }).armed, "");
  assert.equal(L.reduce(state({ armed: "remove" }), { type: "arm", kind: "delete", ready: true }).armed, "delete");
  assert.equal(L.acts(state({ armed: "delete" }), "delete"), true);
  assert.equal(L.acts(state({ armed: "remove" }), "delete"), false);
});

test("any key clears the note, and every key but x and X also the arm and the error", () => {
  const busy = state({ armed: "remove", error: "E", note: "N" });
  assert.deepEqual(L.reduce(busy, { type: "key", id: "library.down" }), state());
  assert.deepEqual(L.reduce(busy, { type: "key", id: null }), state(), "even a key no command takes");
  assert.deepEqual(L.reduce(busy, { type: "key", id: "library.remove" }), state({ armed: "remove", error: "E" }));
  assert.deepEqual(L.reduce(busy, { type: "key", id: "library.deleteDownloads" }), state({ armed: "remove", error: "E" }));
  assert.deepEqual(L.reduce(busy, { type: "key", id: "library.removeWithDownloads" }), state());
});

test("a key with nothing to clear leaves the state itself, so the view does not re-read it", () => {
  const calm = state();
  assert.equal(L.reduce(calm, { type: "key", id: "reader.next" }), calm);
  assert.equal(L.reduce(calm, { type: "key", id: "library.remove" }), calm);
  const armed = state({ armed: "remove" });
  assert.equal(L.reduce(armed, { type: "key", id: "library.remove" }), armed, "x keeps the arm and clears only the note");
});

test("v, A and I select; an action or Esc ends the selection", () => {
  assert.deepEqual(L.reduce(state({ selected: [1] }), { type: "select", id: 3 }).selected, [1, 3]);
  assert.deepEqual(L.reduce(state({ selected: [1, 3] }), { type: "select", id: 1 }).selected, [3]);
  assert.deepEqual(L.reduce(state(), { type: "selectAll", manga: shelf }).selected, [1, 2, 3, 4]);
  assert.deepEqual(L.reduce(state({ selected: [1, 4] }), { type: "invert", manga: shelf }).selected, [2, 3]);
  assert.deepEqual(L.reduce(state({ selected: [1] }), { type: "deselect" }).selected, []);
});

test("Esc clears the selection first, then the search", () => {
  assert.deepEqual(L.reduce(state({ selected: [1], query: "b" }), { type: "escape" }), state({ query: "b" }));
  assert.deepEqual(L.reduce(state({ query: "b" }), { type: "escape" }), state());
  assert.equal(L.escapes(state({ selected: [1] })), true);
  assert.equal(L.escapes(state({ query: "b" })), true);
  assert.equal(L.escapes(state()), false, "with neither, Esc quits");
});

test("a note and an error", () => {
  assert.equal(L.reduce(state(), { type: "note", text: "No chapter is downloaded." }).note, "No chapter is downloaded.");
  assert.equal(L.reduce(state(), { type: "error", message: "Server down" }).error, "Server down");
});

test("the categories panel opens on the targets, moves inside its rows, and its close ends the selection", () => {
  assert.deepEqual(L.reduce(state({ pickCursor: 2 }), { type: "pickOpen", ids: [1, 3], hasCategories: true }), state({ pickIds: [1, 3] }));
  assert.deepEqual(L.reduce(state(), { type: "pickOpen", ids: [1], hasCategories: false }), state({ note: "No categories yet. Press c to make one." }));
  assert.deepEqual(L.reduce(state(), { type: "pickOpen", ids: [], hasCategories: true }), state());
  assert.equal(L.reduce(state({ pickCursor: 1 }), { type: "pickMove", by: 1, count: 3 }).pickCursor, 2);
  assert.equal(L.reduce(state({ pickCursor: 2 }), { type: "pickMove", by: 1, count: 3 }).pickCursor, 2);
  assert.equal(L.reduce(state({ pickCursor: 0 }), { type: "pickMove", by: -1, count: 3 }).pickCursor, 0);
  assert.equal(L.reduce(state(), { type: "pickPoint", index: 2 }).pickCursor, 2);
  assert.deepEqual(L.reduce(state({ pickIds: [1], pickCursor: 1, selected: [1] }), { type: "pickClose" }), state({ pickCursor: 1 }));
});

// Per-category sort (#443): a category's sort in its meta, All's in prefs.
const ALL = -1;
const catSort = (sort, dir) => ({ "miharchy.librarySort": sort, "miharchy.librarySortDirection": dir });
const sortRow = (p, id) => L.rows(p).find((r) => r.kind === "sort" && r.id === id);

test("with sort per category off, every tab shows the library sort, whatever a category stores", () => {
  const p = prefs({ librarySort: "added", librarySortDirection: "desc", libraryAllSort: "unread", libraryAllSortDirection: "asc" });
  assert.equal(L.tabPrefs(p, 4, catSort("unread", "asc")), p);
  assert.equal(L.tabPrefs(p, ALL, undefined), p);
  assert.deepEqual(L.save(p, sortRow(p, "title"), 4), { prefs: [{ key: "librarySort", value: "title" }] }, "a sort change goes to the library sort");
});

test("with sort per category on, each tab sorts by its own sort and direction", () => {
  const p = prefs({ libraryPerCategorySort: "on", librarySort: "title", libraryAllSort: "added", libraryAllSortDirection: "desc" });
  const a = L.tabPrefs(p, 4, catSort("unread", "desc"));
  const b = L.tabPrefs(p, 5, catSort("total", "asc"));
  assert.deepEqual([a.librarySort, a.librarySortDirection], ["unread", "desc"]);
  assert.deepEqual([b.librarySort, b.librarySortDirection], ["total", "asc"]);
  assert.deepEqual(ids(L.sorted(shelf, a)), [3, 1, 4, 2], "unread count descending, none unread last");
  assert.deepEqual(ids(L.sorted(shelf, b)), [2, 4, 1, 3]);
  assert.deepEqual(ids(L.sorted(shelf, L.tabPrefs(p, ALL, undefined))), [4, 1, 3, 2], "All keeps its own sort");
  assert.equal(L.tabPrefs(p, 4, catSort("unread", "desc")).libraryFilterUnread, "off", "filters stay the library's");
  assert.equal(L.summary(a, ""), "unread count ↓");
  assert.equal(sortRow(a, "unread").state, "desc");
  assert.equal(sortRow(a, "title").state, "");
});

test("a tab with no valid sort of its own, or a deleted or unknown category, falls back to the library sort", () => {
  const p = prefs({ libraryPerCategorySort: "on", librarySort: "added", librarySortDirection: "desc" });
  assert.equal(L.tabPrefs(p, 9, undefined), p, "unknown category");
  assert.equal(L.tabPrefs(p, 4, {}), p, "no sort yet");
  assert.equal(L.tabPrefs(p, 4, catSort("shuffle", "asc")), p, "a sort Miharchy lacks");
  assert.equal(L.tabPrefs(p, 4, catSort("title", "sideways")), p, "a bad direction");
  assert.equal(L.tabPrefs(p, 4, { "miharchy.librarySort": "title" }), p, "half a sort");
  assert.equal(L.tabPrefs(p, ALL, undefined), p, "All with no sort yet");
});

test("with sort per category on, a sort change saves the shown tab's whole sort and leaves the library sort alone", () => {
  const p = prefs({ libraryPerCategorySort: "on", librarySort: "added", librarySortDirection: "desc" });
  const tab = L.tabPrefs(p, 4, catSort("unread", "asc"));
  const flip = L.save(tab, sortRow(tab, "unread"), 4);
  assert.deepEqual(flip.meta, catSort("unread", "desc"));
  assert.deepEqual(flip.payload, { route: "meta.set", body: { metas: [
    { scope: "category", owner: 4, key: "miharchy.librarySort", value: "unread" },
    { scope: "category", owner: 4, key: "miharchy.librarySortDirection", value: "desc" }
  ] } });
  assert.equal(flip.prefs, undefined, "the library sort stays");
  const after = L.tabPrefs(p, 4, flip.meta);
  assert.deepEqual([after.librarySort, after.librarySortDirection], ["unread", "desc"]);
  assert.equal(L.tabPrefs(p, 5, undefined), p, "another tab is unchanged");

  const first = L.save(p, sortRow(p, "title"), 0);
  assert.deepEqual(first.meta, catSort("title", "desc"), "Default's first sort starts from the library's direction");
  assert.equal(first.payload.body.metas[0].owner, 0);

  const all = L.save(p, sortRow(p, "added"), ALL);
  assert.deepEqual(all, { prefs: [{ key: "libraryAllSort", value: "added" }, { key: "libraryAllSortDirection", value: "asc" }] }, "All saves its own keys");
  assert.deepEqual(L.save(p, L.rows(p).find((r) => r.id === "libraryTabCounts"), 4), { prefs: [{ key: "libraryTabCounts", value: "on" }] }, "other rows go to prefs");
});

test("the setting is a row under Tabs, and a restart reads it and All's sort back from meta", () => {
  const row = L.rows(prefs()).find((r) => r.id === "libraryPerCategorySort");
  assert.deepEqual([row.kind, row.state], ["tabs", "off"]);
  assert.deepEqual(L.save(prefs(), row, ALL), { prefs: [{ key: "libraryPerCategorySort", value: "on" }] });
  const loaded = P.read(L.PREFS, { metas: [
    { scope: "global", key: "miharchy.libraryPerCategorySort", value: "on" },
    { scope: "global", key: "miharchy.libraryAllSort", value: "unread" },
    { scope: "global", key: "miharchy.libraryAllSortDirection", value: "desc" }
  ] }, P.defaults(L.PREFS));
  const all = L.tabPrefs(loaded, ALL, undefined);
  assert.deepEqual([all.librarySort, all.librarySortDirection], ["unread", "desc"]);
  assert.equal(loaded.librarySort, "title");
});

test("a category sort saved this session stays over a load until a load brings it back", () => {
  const saves = { 4: catSort("unread", "desc"), 5: catSort("title", "asc"), 9: catSort("added", "asc") };
  const meta = { 0: {}, 4: catSort("unread", "asc"), 5: catSort("title", "asc") };
  assert.deepEqual(L.pendingSorts(saves, meta), { 4: catSort("unread", "desc") }, "an older load keeps 4; 5 is back; 9 is gone");
  assert.deepEqual(L.pendingSorts({}, meta), {});
});

// #445: chapter fetch date, tracker mean score, random, the random pick and
// the tracker filter.
const AL = { id: 2, name: "AniList" }, MAL = { id: 1, name: "MyAnimeList" }, KITSU = { id: 3, name: "Kitsu" };
const tracked = [
  manga(1, "Berserk", { lastUpdate: 50, tracks: 2, trackers: [{ id: 1, score: 9 }, { id: 2, score: 7 }] }),
  manga(2, "ajin", { lastUpdate: 70, tracks: 1, trackers: [{ id: 2, score: 6 }] }),
  manga(3, "Chainsaw Man", { lastUpdate: 10, tracks: 1, trackers: [{ id: 3, score: 10 }] }),
  manga(4, "Dorohedoro", { lastUpdate: 90, trackers: [] })
];
const logged = (extra) => prefs({ loggedInTrackers: [MAL, AL], ...extra });

test("chapter fetch date orders by the newest chapter's fetch time", () => {
  assert.deepEqual(ids(L.apply(tracked, prefs({ librarySort: "chapterFetch" }), "")), [3, 1, 2, 4]);
  assert.deepEqual(ids(L.apply(tracked, prefs({ librarySort: "chapterFetch", librarySortDirection: "desc" }), "")), [4, 2, 1, 3]);
});

test("tracker mean score averages the logged-in trackers' scores; a manga with none sorts first ascending", () => {
  // Berserk (9 + 7) / 2 = 8, ajin 6; Kitsu is logged out, so Chainsaw Man has none, as Dorohedoro.
  assert.deepEqual(ids(L.apply(tracked, logged({ librarySort: "trackerMean" }), "")), [3, 4, 2, 1], "no score ties on title");
  assert.deepEqual(ids(L.apply(tracked, logged({ librarySort: "trackerMean", librarySortDirection: "desc" }), "")), [1, 2, 3, 4]);
  assert.deepEqual(ids(L.apply(tracked, prefs({ librarySort: "trackerMean", loggedInTrackers: [KITSU] }), "")), [2, 1, 4, 3], "only Kitsu counts");
});

test("random orders by the seed: one seed keeps one order, another shuffles it", () => {
  const many = Array.from({ length: 30 }, (_, i) => manga(i + 1, "M" + String(i + 1).padStart(2, "0")));
  const order = (seed) => ids(L.apply(many, prefs({ librarySort: "random", libraryRandomSeed: seed }), ""));
  assert.deepEqual(order("17"), order("17"), "the same seed, the same order");
  assert.notDeepEqual(order("17"), order("18"));
  assert.notDeepEqual(order("17"), ids(many), "not the title order");
  assert.deepEqual(order("17").slice().sort((a, b) => a - b), ids(many), "every manga stays");
  assert.deepEqual(ids(L.apply(many, prefs({ librarySort: "random", libraryRandomSeed: "17", librarySortDirection: "desc" }), "")), order("17").reverse());
});

test("choosing Random picks it; choosing it again draws a new seed, also with sort per category on", () => {
  const row = (p) => L.rows(p).find((r) => r.id === "random");
  assert.deepEqual(L.choose(prefs(), row(prefs())), { key: "librarySort", value: "random" });
  const p = prefs({ librarySort: "random", libraryRandomSeed: "5" });
  const again = L.choose(p, row(p));
  assert.equal(again.key, "libraryRandomSeed");
  assert.match(again.value, /^[1-9][0-9]*$/);
  const perTab = prefs({ librarySort: "random", libraryPerCategorySort: "on" });
  assert.equal(L.save(perTab, row(perTab), 4).prefs[0].key, "libraryRandomSeed", "the seed is global, never a category's meta");
  assert.ok(L.tabPrefs(prefs({ libraryPerCategorySort: "on" }), 4, catSort("random", "asc")).librarySort === "random", "a tab may sort at random");
});

test("the random pick takes one of the shown manga, and none from an empty tab", () => {
  assert.equal(L.randomPick([], 0.5), null);
  assert.equal(L.randomPick(tracked, 0).id, 1);
  assert.equal(L.randomPick(tracked, 0.999999).id, 4);
  assert.equal(L.randomPick(tracked, 0.5).id, 3);
});

test("the panel lists each logged-in tracker under Trackers, between the filters and the sorts", () => {
  const rows = L.rows(logged({ libraryFilterTrackers: JSON.stringify({ 2: "exclude", 3: "include" }) }));
  const kinds = rows.map((r) => r.kind);
  assert.deepEqual(rows.filter((r) => r.kind === "tracker"), [
    { kind: "tracker", id: 1, label: "MyAnimeList", state: "off" },
    { kind: "tracker", id: 2, label: "AniList", state: "exclude" }
  ], "a logged-out tracker's stored state shows no row");
  assert.equal(kinds.indexOf("tracker"), kinds.lastIndexOf("filter") + 1);
  assert.equal(kinds.lastIndexOf("tracker") + 1, kinds.indexOf("sort"));
  assert.equal(L.rows(prefs()).filter((r) => r.kind === "tracker").length, 0, "no tracker logged in, no row");
  assert.equal(L.rows(logged({ libraryFilterTrackers: "not json" })).filter((r) => r.state !== "off" && r.kind === "tracker").length, 0, "a bad stored value reads as off");
});

test("choosing a tracker row cycles off, include, exclude, off and keeps the other trackers", () => {
  let p = logged({ libraryFilterTrackers: JSON.stringify({ 1: "include" }) });
  const al = () => L.rows(p).find((r) => r.kind === "tracker" && r.id === 2);
  for (const want of [{ 1: "include", 2: "include" }, { 1: "include", 2: "exclude" }, { 1: "include" }]) {
    const change = L.save(p, al(), 4).prefs[0];
    assert.equal(change.key, "libraryFilterTrackers");
    assert.deepEqual(JSON.parse(change.value), want);
    p = { ...p, libraryFilterTrackers: change.value };
  }
});

test("the tracker filter: include keeps manga on any included tracker, exclude drops any on an excluded one", () => {
  const by = (states, extra, query) => ids(L.apply(tracked, logged({ libraryFilterTrackers: JSON.stringify(states), ...extra }), query || ""));
  assert.deepEqual(by({}), [2, 1, 3, 4]);
  assert.deepEqual(by({ 2: "include" }), [2, 1]);
  assert.deepEqual(by({ 1: "include", 2: "include" }), [2, 1], "includes join with or");
  assert.deepEqual(by({ 1: "exclude" }), [2, 3, 4]);
  assert.deepEqual(by({ 2: "include", 1: "exclude" }), [2], "an exclude wins over an include");
  assert.deepEqual(by({ 3: "include" }), [2, 1, 3, 4], "a logged-out tracker's filter does nothing");
  assert.deepEqual(by({ 2: "include" }, { libraryFilterTracked: "include" }, "ber"), [1], "with the other filters and the search");
  assert.deepEqual(by({ 1: "exclude" }, { libraryFilterTracked: "exclude" }), [4]);
});

test("an active tracker filter narrows the library and shows in the header", () => {
  const p = logged({ libraryFilterTrackers: JSON.stringify({ 1: "include", 2: "exclude" }) });
  assert.equal(L.narrowed(p, ""), true);
  assert.equal(L.narrowed(logged({ libraryFilterTrackers: JSON.stringify({ 3: "include" }) }), ""), false, "a logged-out tracker's does not");
  assert.equal(L.summary(p, ""), "on MyAnimeList, not on AniList");
});

test("the logged-in trackers come from tracker.list", () => {
  assert.deepEqual(L.loggedInTrackers({ trackers: [{ id: 1, name: "MyAnimeList", isLoggedIn: true }, { id: 2, name: "AniList", isLoggedIn: false }] }), [MAL]);
  assert.deepEqual(L.loggedInTrackers(null), []);
});

test("the panel scroll shows the cursor's row whole, moving as little as it can", () => {
  // A 100 px panel over 300 px of rows.
  assert.equal(L.scrollTo(0, 100, 40, 20, 300), 0, "a shown row keeps the scroll");
  assert.equal(L.scrollTo(0, 100, 120, 20, 300), 40, "a row below scrolls down to its foot");
  assert.equal(L.scrollTo(150, 100, 60, 20, 300), 60, "a row above scrolls up to its top");
  assert.equal(L.scrollTo(150, 100, 0, 20, 300), 0, "the first row goes back to the top");
  assert.equal(L.scrollTo(0, 100, 290, 20, 300), 200, "never past the last row");
  assert.equal(L.scrollTo(50, 400, 120, 20, 300), 0, "rows that fit never scroll");
});

test("a track with no score leaves the mean alone; only unscored tracks sort as none", () => {
  const list = [
    manga(1, "A", { trackers: [{ id: 1, score: 0 }, { id: 2, score: 8 }] }),
    manga(2, "B", { trackers: [{ id: 1, score: 6 }] }),
    manga(3, "C", { trackers: [{ id: 1, score: 0 }] })
  ];
  assert.deepEqual(ids(L.apply(list, logged({ librarySort: "trackerMean" }), "")), [3, 2, 1], "A means 8, not 4");
});

test("choosing a tracker row keeps a logged-out tracker's stored state", () => {
  const p = logged({ libraryFilterTrackers: JSON.stringify({ 3: "exclude", 9: "sideways" }) });
  const mal = L.rows(p).find((r) => r.kind === "tracker" && r.id === 1);
  assert.deepEqual(JSON.parse(L.choose(p, mal).value), { 1: "include", 3: "exclude" }, "Kitsu's exclude stays; a bad state goes");
});

test("a sort leaves nothing on a manga that a row comparison can see", () => {
  // Model.listChanges compares rows with JSON.stringify: a cached value in it would rewrite unchanged rows.
  const list = [manga(1, "Berserk"), manga(2, "ajin")];
  const before = JSON.stringify(list);
  L.sorted(list, { librarySort: "title", librarySortDirection: "asc" });
  assert.equal(JSON.stringify(list), before);
});

test("the Up next cursor leaves the row for a cover or another category, and the hint names its keys", () => {
  const on = L.reduce(L.initial(), { type: "upNext", index: 2 });
  assert.equal(on.upNext, 2);
  assert.equal(L.reduce(on, { type: "point", index: 1 }).upNext, -1);
  assert.equal(L.reduce(on, { type: "tab", id: 7 }).upNext, -1);
  assert.equal(L.reduce(on, { type: "switch", by: 1, switcher: [{ id: -1 }, { id: 7 }] }).upNext, -1);
  assert.equal(L.hint(on, { upNext: true, pane: "docked" }), "h l move   enter open   space resume   j covers   i pane   ");
});
