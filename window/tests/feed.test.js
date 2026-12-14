const { test } = require("node:test");
const assert = require("node:assert/strict");
const F = require("./load")("Feed.js");
const G = require("./load")("GlobalSearch.js");
const M = require("./load")("Model.js");

const config = { url: "http://127.0.0.1:4591", secret: "c0ffee" };
const ok = (ids) => M.coreReply(200, JSON.stringify({ hasNextPage: false, mangas: ids.map((id) => ({ id, title: "M" + id, thumbnailUrl: null, inLibrary: false })) }));
const fail = (message) => M.coreReply(502, JSON.stringify({ error: { kind: "upstream", message } }));
const src = (id, extra) => Object.assign({ id, name: "S" + id, lang: "en", supportsLatest: true }, extra);
const installed = [src("1"), src("2"), src("3"), src("4")];
const prefs = (feed, saved) => ({ feed: feed === undefined ? "[]" : JSON.stringify(feed), savedSearches: JSON.stringify(saved || []), enabledLanguages: "[\"en\"]", disabledSources: "[]" });
const enabled = (p) => installed.filter((s) => JSON.parse(p.disabledSources).indexOf(s.id) === -1);
const saved = (source, name, query, filters) => ({ source, name, query: query || "", filters: filters || [] });
const answer = (s, i, reply) => F.reduce(s, i, { type: "reply", attempt: s.groups[i].attempt, reply, config });
const start = (s) => G.due(s).reduce((acc, i) => F.reduce(acc, i, { type: "request", now: 0 }), s);

test("add appends a row; the stored shape round-trips", () => {
  let p = prefs([]);
  const r1 = F.add(p, F.entry("1", null));
  p = Object.assign({}, p, { feed: r1.set.value });
  const r2 = F.add(p, F.entry("2", "Hot"));
  p = Object.assign({}, p, { feed: r2.set.value });
  assert.equal(r2.set.key, "feed");
  assert.deepEqual(JSON.parse(p.feed), [{ source: "1", savedSearch: null }, { source: "2", savedSearch: "Hot" }]);
  assert.deepEqual(F.rows(p), JSON.parse(p.feed));
  assert.deepEqual(F.rows(Object.assign({}, p, { feed: F.remove(p, F.entry("1", null)).value })), [{ source: "2", savedSearch: "Hot" }]);
});

test("a duplicate add changes nothing and says so", () => {
  const p = prefs([{ source: "1", savedSearch: null }]);
  const r = F.add(p, F.entry("1", null));
  assert.equal(r.set, undefined);
  assert.equal(r.note, "Already in the feed.");
  // Same source, another saved search, is a different row.
  assert.ok(F.add(p, F.entry("1", "Hot")).set);
});

test("remove drops the one row and keeps what it cannot read", () => {
  const p = prefs([{ source: "1", savedSearch: null }, "junk", { source: "1", savedSearch: "Hot" }]);
  assert.deepEqual(JSON.parse(F.remove(p, F.entry("1", "Hot")).value), [{ source: "1", savedSearch: null }, "junk"]);
  assert.deepEqual(F.rows(prefs(undefined)), []);
  assert.deepEqual(F.rows({ feed: "not json" }), []);
});

test("a Latest row asks the source for Latest; a saved search row runs its query", () => {
  const p = prefs([{ source: "1", savedSearch: null }, { source: "2", savedSearch: "Hot" }], [saved("2", "Hot", "berserk")]);
  const s = F.build(p, installed, enabled(p));
  assert.deepEqual(s.groups.map((g) => F.payload(g)), [
    { route: "source.latest", body: { source: "1", page: 1 } },
    { route: "source.search", body: { source: "2", page: 1, query: "berserk" } }
  ]);
  assert.deepEqual(s.groups.map((g) => g.label), ["S1", "S2 · Hot"]);
});

test("a deleted saved search shows 'saved search missing', makes no request, and can be removed", () => {
  const p = prefs([{ source: "2", savedSearch: "Gone" }, { source: "1", savedSearch: null }], [saved("2", "Other")]);
  let s = F.build(p, installed, enabled(p));
  assert.equal(G.status(s.groups[0]), "saved search missing");
  assert.deepEqual(G.due(s), [1]);
  s = start(s);
  assert.equal(s.groups[0].state, "unavailable");
  assert.deepEqual(JSON.parse(F.remove(p, s.groups[0].entry).value), [{ source: "1", savedSearch: null }]);
});

test("an uninstalled or disabled source says so and makes no request", () => {
  const p = Object.assign(prefs([{ source: "9", savedSearch: null }, { source: "3", savedSearch: null }, { source: "3", savedSearch: "Hot" }, { source: "1", savedSearch: null }], [saved("3", "Hot", "q")]), { disabledSources: "[\"3\"]" });
  const s = F.build(p, installed, enabled(p));
  assert.deepEqual(s.groups.map((g) => g.state), ["unavailable", "unavailable", "unavailable", "idle"]);
  assert.deepEqual(s.groups.slice(0, 3).map((g) => G.status(g)), ["source not installed", "source disabled", "source disabled"]);
  assert.deepEqual(G.due(s), [3]);
});

test("a failing and a timed-out row do not stop the others", () => {
  const p = prefs([1, 2, 3, 4].map((n) => ({ source: String(n), savedSearch: null })));
  let s = start(F.build(p, installed, enabled(p)));
  s = answer(s, 0, fail("boom"));
  s = F.reduce(s, 1, { type: "timeout" });
  s = answer(s, 2, ok([7]));
  s = answer(s, 3, ok([8, 9]));
  assert.deepEqual(s.groups.map((g) => g.state), ["error", "timeout", "ok", "ok"]);
  assert.match(G.status(s.groups[0]), /boom/);
  assert.deepEqual(G.current(s, { row: 3, col: 1 }), s.groups[3].items[1]);
});

test("at most LIMIT rows load at once; a row that never answers times out and frees its slot", () => {
  const many = Array.from({ length: G.LIMIT + 1 }, (_, i) => src(String(i + 1)));
  const p = prefs(many.map((s) => ({ source: s.id, savedSearch: null })));
  let s = start(F.build(p, many, many));
  assert.equal(s.groups.filter((g) => g.state === "loading").length, G.LIMIT);
  assert.deepEqual(G.expired(s, G.TIMEOUT + 1), [0, 1, 2, 3, 4]);
  s = F.reduce(s, 0, { type: "timeout" });
  assert.deepEqual(G.due(s), [G.LIMIT]);
});

test("a saved search with filters reads the source's filters, restores a select by its label, then searches", () => {
  const filters = [{ path: ["Genre"], kind: "choice", value: 0, label: "Action" }];
  const p = prefs([{ source: "1", savedSearch: "Hot" }], [saved("1", "Hot", "q", filters)]);
  let s = start(F.build(p, installed, enabled(p)));
  // Asked while loading too, so a row cannot send its search before its filters.
  assert.deepEqual(F.payload(s.groups[0]), { route: "source.filters", body: { source: "1" } });
  // The source reordered its options: Action is index 1 now.
  const reply = M.coreReply(200, JSON.stringify({ filters: [{ type: "select", name: "Genre", state: 0, values: ["Drama", "Action"] }] }));
  s = answer(s, 0, reply);
  assert.equal(s.groups[0].state, "idle");
  assert.equal(s.groups[0].restore, false);
  assert.equal(F.payload(s.groups[0]).route, "source.search");
  assert.deepEqual(F.payload(s.groups[0]).body.filters, [{ state: 1 }]);
});

test("a failed filters read fails that row alone", () => {
  const p = prefs([{ source: "1", savedSearch: "Hot" }, { source: "2", savedSearch: null }], [saved("1", "Hot", "q", [{ path: ["G"], kind: "bool", value: true }])]);
  let s = start(F.build(p, installed, enabled(p)));
  s = answer(s, 0, fail("down"));
  s = answer(s, 1, ok([1]));
  assert.deepEqual(s.groups.map((g) => g.state), ["error", "ok"]);
});

test("a filters read that answers nonsense fails the row; an unavailable row ignores every event", () => {
  const p = prefs([{ source: "1", savedSearch: "Hot" }, { source: "9", savedSearch: null }], [saved("1", "Hot", "q", [{ path: ["G"], kind: "bool", value: true }])]);
  let s = start(F.build(p, installed, enabled(p)));
  s = answer(s, 0, M.coreReply(200, JSON.stringify({ nothing: true })));
  assert.equal(s.groups[0].state, "error");
  assert.equal(F.reduce(s, 1, { type: "retry" }), s);
  assert.equal(F.reduce(s, 1, { type: "request", now: 0 }), s);
  assert.equal(F.payload(s.groups[1]), null);
  assert.equal(F.reduce(s, 7, { type: "reply", attempt: 1, reply: ok([1]), config }), s);
});
