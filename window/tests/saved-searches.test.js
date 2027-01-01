const { test } = require("node:test");
const assert = require("node:assert/strict");
const B = require("./load")("Browse.js");
const W = require("./load")("Widgets.js");
const P = require("./load")("Prefs.js");
const M = require("./load")("Model.js");

const ok = (data) => M.coreReply(200, JSON.stringify(data));
// A source's filters as core sends them; a group, a tri-state, a select, a
// sort, a checkbox and a text.
const nodes = (extra) => [
  { type: "group", name: "Genres", filters: [{ type: "tristate", name: "Action", state: 0 }, { type: "tristate", name: "Drama", state: 0 }] },
  { type: "select", name: "Status", values: ["Any", "Ongoing", "Done"], state: 0 },
  { type: "sort", name: "Sort", values: ["Latest", "Rating"], state: { index: 0, ascending: false } },
  { type: "checkbox", name: "Has chapters", state: false },
  { type: "text", name: "Author", state: "" },
  ...(extra || [])
];
const widgets = (n) => W.reducePanel(W.panel("filters", { id: "7", name: "S" }), { type: "reply", reply: ok({ filters: n || nodes() }) }).widgets;
const edited = () => {
  let w = widgets();
  w = W.activate(w, { path: [0, 0], option: -1, kind: "tristate", enabled: true }).widgets; // Action: INCLUDE
  w = W.activate(w, { path: [0, 1], option: -1, kind: "tristate", enabled: true }).widgets;
  w = W.activate(w, { path: [0, 1], option: -1, kind: "tristate", enabled: true }).widgets; // Drama: EXCLUDE
  w = W.activate(w, { path: [1], option: 2, kind: "choice", enabled: true }).widgets; // Status: Done
  w = W.activate(w, { path: [2], option: 1, kind: "sort", enabled: true }).widgets; // Sort: Rating
  w = W.activate(w, { path: [3], option: -1, kind: "bool", enabled: true }).widgets;
  return W.setText(w, [4], "Oda");
};
const prefsOf = (changes) => ({ ...P.defaults(B.PREFS), ...changes });
const apply = (prefs, change) => ({ ...prefs, [change.key]: change.value });

test("saved searches live in Browse prefs, empty by default", () => {
  assert.ok(B.PREFS.some((p) => p.key === "savedSearches" && p.default === "[]"));
  assert.deepEqual(B.savedFor(P.defaults(B.PREFS), "7"), []);
});

test("the name defaults to the query text, or Filters when only filters are set", () => {
  assert.equal(B.savedName("  one piece "), "one piece");
  assert.equal(B.savedName(""), "Filters");
});

test("save stores { source, name, query, filters }; the same name replaces, another source's list is untouched", () => {
  const filters = W.savedFilters(edited());
  let prefs = apply(prefsOf(), B.saveSearch(prefsOf(), { source: "7", name: "pirates", query: "one piece", filters }));
  prefs = apply(prefs, B.saveSearch(prefs, { source: "9", name: "pirates", query: "other", filters: [] }));
  prefs = apply(prefs, B.saveSearch(prefs, { source: "7", name: "pirates", query: "one piece 2", filters }));
  assert.deepEqual(Object.keys(JSON.parse(prefs.savedSearches)[0]).sort(), ["filters", "name", "query", "source"]);
  assert.deepEqual(B.savedFor(prefs, "7").map((e) => [e.name, e.query]), [["pirates", "one piece 2"]]);
  assert.deepEqual(B.savedFor(prefs, "9").map((e) => e.query), ["other"]);
});

test("delete removes only that source's entry of that name", () => {
  let prefs = apply(prefsOf(), B.saveSearch(prefsOf(), { source: "7", name: "a", query: "a", filters: [] }));
  prefs = apply(prefs, B.saveSearch(prefs, { source: "9", name: "a", query: "b", filters: [] }));
  prefs = apply(prefs, B.deleteSearch(prefs, B.savedFor(prefs, "7")[0]));
  assert.deepEqual(B.savedFor(prefs, "7"), []);
  assert.equal(B.savedFor(prefs, "9").length, 1);
});

test("a damaged stored value reads as no saved search instead of crashing", () => {
  for (const bad of ["{", "null", "{}", "[1,null,{\"source\":7}]", "[{\"source\":\"7\",\"name\":\"x\",\"query\":\"\"}]"]) {
    assert.deepEqual(B.savedFor(prefsOf({ savedSearches: bad }), "7"), [], bad);
  }
});

test("rows name the query and the filter count", () => {
  const rows = B.savedRows([{ source: "7", name: "n", query: "q", filters: [1, 2] }, { source: "7", name: "m", query: "", filters: [1] }]);
  assert.deepEqual(rows.map((r) => r.detail), ["“q” + 2 filters", "1 filter"]);
});

test("filters restore exactly: save, serialize, restore into a fresh list gives the same states", () => {
  const before = edited();
  const saved = JSON.parse(JSON.stringify(W.savedFilters(before)));
  assert.equal(saved.length, 6);
  const back = W.restoreFilters(widgets(), saved);
  assert.equal(back.missing, 0);
  assert.deepEqual(W.filterChanges(back.widgets), W.filterChanges(before));
  assert.equal(W.changedCount(back.widgets), 6);
});

test("restore starts from defaults, so stale panel edits do not leak in", () => {
  const stale = W.activate(widgets(), { path: [3], option: -1, kind: "bool", enabled: true }).widgets;
  const back = W.restoreFilters(stale, [{ path: ["Genres", "Action"], kind: "tristate", value: "INCLUDE" }]);
  assert.equal(W.changedCount(back.widgets), 1);
});

test("a filter that moved still restores, because filters are saved by name", () => {
  const saved = W.savedFilters(edited());
  const moved = W.restoreFilters(widgets(nodes().reverse()), saved);
  assert.equal(moved.missing, 0);
  assert.equal(W.changedCount(moved.widgets), 6);
});

test("a filter the source dropped is skipped and counted; the rest restore", () => {
  const saved = W.savedFilters(edited());
  const fewer = nodes().filter((n) => n.name !== "Author" && n.name !== "Status");
  fewer[0].filters = fewer[0].filters.filter((f) => f.name !== "Drama");
  const back = W.restoreFilters(widgets(fewer), saved);
  assert.equal(back.missing, 3);
  assert.equal(W.changedCount(back.widgets), 3);
  assert.equal(B.skippedNote(3), "3 saved filters are no longer in this source, skipped.");
  assert.equal(B.skippedNote(1), "1 saved filter is no longer in this source, skipped.");
});

test("a changed filter kind, a shorter option list or a junk value is skipped, not applied or thrown", () => {
  const w = widgets(nodes([]).map((n) => n.name === "Status" ? { ...n, values: ["Any"] } : n.name === "Has chapters" ? { type: "text", name: n.name, state: "" } : n));
  const back = W.restoreFilters(w, [
    { path: ["Status"], kind: "choice", value: 2 },
    { path: ["Has chapters"], kind: "bool", value: true },
    { path: ["Genres", "Action"], kind: "tristate", value: "MAYBE" },
    { path: [], kind: "text", value: "x" },
    null,
    { path: ["Sort"], kind: "sort", value: { index: 1, ascending: "yes" } }
  ]);
  assert.equal(back.missing, 6);
  assert.equal(W.changedCount(back.widgets), 0);
});

test("saving or deleting keeps stored items it cannot read, and a missing query still saves", () => {
  const junk = { source: "a", name: "x", query: "q", filters: "oops" };
  let prefs = prefsOf({ savedSearches: JSON.stringify([junk]) });
  prefs = apply(prefs, B.saveSearch(prefs, { source: "b", name: "z", filters: undefined }));
  assert.deepEqual(JSON.parse(prefs.savedSearches)[0], junk);
  assert.equal(B.savedFor(prefs, "b").length, 1, "no query still reads back");
  prefs = apply(prefs, B.deleteSearch(prefs, B.savedFor(prefs, "b")[0]));
  assert.deepEqual(JSON.parse(prefs.savedSearches), [junk]);
});

test("a select restores by its option's label when the source reorders options", () => {
  const saved = W.savedFilters(edited()).find((f) => f.kind === "choice");
  assert.equal(saved.label, "Done");
  const reordered = nodes().map((n) => n.name === "Status" ? { ...n, values: ["Done", "Any", "Ongoing"] } : n);
  const back = W.restoreFilters(widgets(reordered), [saved]);
  assert.equal(back.missing, 0);
  assert.equal(back.widgets[1].value, 0, "Done moved to index 0");
});

test("a select whose option was removed is skipped and counted; an entry saved by index only still restores", () => {
  const saved = W.savedFilters(edited()).find((f) => f.kind === "choice");
  const gone = nodes().map((n) => n.name === "Status" ? { ...n, values: ["Any", "Ongoing", "Finished"] } : n);
  const back = W.restoreFilters(widgets(gone), [saved]);
  assert.equal(back.missing, 1);
  assert.equal(W.changedCount(back.widgets), 0);
  const old = { path: ["Status"], kind: "choice", value: 2 };
  assert.equal(W.restoreFilters(widgets(), [old]).widgets[1].value, 2);
});
