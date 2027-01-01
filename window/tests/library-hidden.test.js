const { test } = require("node:test");
const assert = require("node:assert/strict");
const L = require("./load")("Library.js");
const M = require("./load")("Model.js");
const P = require("./load")("Prefs.js");
const Cat = require("./load")("Categories.js");
const C = require("./load")("Commands.js");

const KEY = "libraryHiddenCategories";
const prefs = (stored) => ({ ...P.defaults(L.PREFS), ...(stored === undefined ? {} : { [KEY]: stored }) });
const manga = (id, title, categories) => ({ id, title, author: "", artist: "", genre: [], categories });
const cats = [{ id: 3, name: "Action" }, { id: 4, name: "Private" }, { id: 5, name: "Romance" }];
const shelf = [manga(1, "Both", [3, 4]), manga(2, "Only private", [4]), manga(3, "Only action", [3]), manga(4, "None", []), manga(5, "Two hidden", [4, 5])];
const conn = { manga: shelf, categories: cats };
const tabs = (p, show, query) => M.switcher(L.unhidden({ ...conn, manga: L.apply(shelf, p, query || "") }, p, show));
const names = (list) => list.map((t) => t.name);
const ids = (list) => list.map((m) => m.id).sort();

test("nothing is hidden at first, and the hidden set is a list of category ids in meta", () => {
  assert.equal(P.defaults(L.PREFS)[KEY], "[]");
  assert.deepEqual(L.hiddenIds(prefs()), []);
  assert.deepEqual(names(tabs(prefs(), false)), ["All", "Default", "Action", "Private", "Romance"]);
  assert.deepEqual(L.PREFS.filter((c) => c.key === KEY).length, 1);
});

test("hide and unhide toggle one id and store sorted JSON", () => {
  const hide4 = L.toggleHidden(prefs(), 4);
  assert.deepEqual(hide4, { key: KEY, value: "[4]" });
  const hide35 = L.toggleHidden(prefs(L.toggleHidden(prefs(), 5).value), 3);
  assert.equal(hide35.value, "[3,5]");
  assert.deepEqual(L.toggleHidden(prefs("[4]"), 4), { key: KEY, value: "[]" });
  assert.deepEqual(L.toggleHidden(prefs("[3,4]"), 3), { key: KEY, value: "[4]" });
  assert.equal(P.savePayload(hide4.key, hide4.value).body.metas[0].key, "miharchy.libraryHiddenCategories");
});

test("a bad stored value reads as nothing hidden", () => {
  for (const bad of ["", "nope", "{}", "4", "null", '["a"]', "[1.5]"]) assert.deepEqual(L.hiddenIds(prefs(bad)), [], bad);
  assert.deepEqual(L.hiddenIds(prefs('[4,"x",5]')), [4, 5], "keeps the integers");
});

test("a hidden category has no tab", () => {
  assert.deepEqual(names(tabs(prefs("[4]"), false)), ["All", "Default", "Action", "Romance"]);
  assert.deepEqual(names(tabs(prefs("[3,4,5]"), false)), ["All"], "every category hidden: no tabs, as with none");
});

test("a title only in hidden categories leaves every other view; one in a visible category stays", () => {
  const t = tabs(prefs("[4]"), false);
  const by = (n) => ids(t.find((x) => x.name === n).manga);
  assert.deepEqual(by("All"), [1, 3, 4, 5], "Only private is gone; Two hidden is in Romance too");
  assert.deepEqual(by("Action"), [1, 3], "Both stays in its visible category");
  assert.deepEqual(by("Romance"), [5]);
  assert.deepEqual(by("Default"), [4]);
  const both = tabs(prefs("[4,5]"), false);
  assert.deepEqual(ids(both[0].manga), [1, 3, 4], "Two hidden is only in hidden categories now");
});

test("show hidden brings the tabs and the titles back, marked, until it is off", () => {
  const t = tabs(prefs("[4]"), true);
  assert.deepEqual(names(t), ["All", "Default", "Action", "Private (hidden)", "Romance"]);
  assert.deepEqual(ids(t[0].manga), [1, 2, 3, 4, 5]);
  assert.deepEqual(ids(t.find((x) => x.name === "Private (hidden)").manga), [1, 2, 5]);
  assert.deepEqual(names(tabs(prefs("[4]"), false)), ["All", "Default", "Action", "Romance"], "off again");
});

test("search and hiding combine", () => {
  const t = tabs(prefs("[4]"), false, "only");
  assert.deepEqual(ids(t[0].manga), [3], "Only private stays hidden, Only action shows");
});

test("a hidden category that is deleted: its id leaves the set, and its titles show in Default", () => {
  const p = prefs("[4]");
  const after = [{ id: 3, name: "Action" }, { id: 5, name: "Romance" }];
  assert.deepEqual(L.pruneHidden(p, after), { key: KEY, value: "[]" });
  assert.equal(L.pruneHidden(p, cats), null, "nothing stale");
  assert.equal(L.pruneHidden(prefs(), after), null);
  assert.deepEqual(L.pruneHidden(prefs("[3,4,9]"), cats), { key: KEY, value: "[3,4]" });
  // core moves the title to no category: it shows although the stale id is still stored
  const moved = { manga: [manga(2, "Only private", [])], categories: after };
  assert.deepEqual(ids(M.switcher(L.unhidden(moved, p, false))[0].manga), [2]);
});

test("the categories screen marks the hidden rows and h is its key; H is the library's", () => {
  const rows = Cat.rows([{ id: 3, name: "A" }, { id: 4, name: "B" }], shelf, [4]);
  assert.deepEqual(rows.map((r) => r.hidden), [false, true]);
  assert.deepEqual(Cat.rows([{ id: 3, name: "A" }], shelf).map((r) => r.hidden), [false]);
  const screen = (view) => ({ palette: false, view });
  const text = (t) => C.keyEvent(t.charCodeAt(0), t, 0);
  assert.equal(C.dispatch(screen("categories"), text("h")), "categories.hide");
  assert.equal(C.dispatch(screen("library"), text("H")), "library.showHidden");
  assert.equal(C.dispatch(screen("library"), text("h")), "library.left", "h still moves");
});

test("the footer names the key once a category is hidden", () => {
  const l = L.initial();
  const ctx = (extra) => ({ categoriesHint: "", targets: 0, prefs: prefs(), tabs: true, ...extra });
  assert.ok(!L.hint(l, ctx({ hidden: false })).includes("H "), "nothing hidden: no key shown");
  assert.ok(L.hint(l, ctx({ hidden: true, showHidden: false })).includes("H show hidden"));
  assert.ok(L.hint(l, ctx({ hidden: true, showHidden: true })).includes("H hide hidden"));
});
