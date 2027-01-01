// The Library toolbar's menus (Menus.js): the "…" of the toolbar and of the
// selection bar, and "More", which holds the category chips that do not fit.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = require("./load");
const shared = new Map();
const M = load("Menus.js", shared);
const C = load("Commands.js", shared);

const ids = (list) => list.filter((row) => row.id).map((row) => row.id);
const row = (list, id) => list.find((r) => r.id === id);

test("the toolbar's menu runs commands of the Library", () => {
  const list = M.items("library", { config: true, hidden: true, showHidden: false });
  assert.deepEqual(ids(list), ["library.update", "library.group", "library.showHidden", "library.categories", "feed.open"]);
  for (const id of ids(list)) assert.ok(C.commands.some((c) => c.id === id), id);
  assert.equal(row(list, "library.showHidden").enabled, true);
  assert.equal(row(M.items("library", { config: true, hidden: false }), "library.showHidden").enabled, false);
});

test("the selection bar's menu holds the downloads delete", () => {
  assert.deepEqual(ids(M.items("selection", { config: true })), ["library.deleteDownloads"]);
});

test("More names the hidden category chips", () => {
  const list = M.items("tabs", { tabs: [{ id: 0, label: "Default" }, { id: 7, label: "Seinen (3)" }] });
  assert.deepEqual(ids(list), ["library.tab:0", "library.tab:7"]);
  assert.equal(list[1].label, "Seinen (3)");
});
