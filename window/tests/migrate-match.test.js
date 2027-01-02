const { test } = require("node:test");
const assert = require("node:assert/strict");
const Mi = require("./load")("Migrate.js");
const G = require("./load")("GlobalSearch.js");

const pick = (title, titles, queries = 1) => {
  const best = Mi.bestMatch(title, titles.map((t, i) => ({ id: i, title: t })), queries);
  return best && titles[best.item.id];
};

test("the same title wins whatever its case, among spin-offs and editions", () => {
  for (const [title, results, expected] of [
    ["The Beginning After the End", ["The Beginning After The End", "The Beginning After The End (Official)", "After the End"], "The Beginning After The End"],
    ["SPY×FAMILY", ["Spy x Family", "SPY x FAMILY - Anthology", "Family Spy"], "Spy x Family"],
    ["ONE PUNCH-MAN", ["One Piece", "One Punch-Man", "One-Punch Man (ONE)"], "One Punch-Man"],
    ["Kaguya-sama: Love Is War", ["Kaguya-sama - Love is War (Digital Colored)", "Kaguya-sama: Love is War", "We Want To Talk About Kaguya"], "Kaguya-sama: Love is War"],
    ["Re:Zero", ["Re:ZERO -Starting Life in Another World-", "Rebuild World", "Re:Zero"], "Re:Zero"],
  ]) assert.equal(pick(title, results), expected, title);
});

test("a title less than half alike is no match, even when it is the closest", () => {
  assert.equal(pick("Berserk", ["Berserk of Gluttony", "Beast Master"]), null, "7 of 19 letters");
  assert.equal(pick("Vinland Saga", ["Vagabond", "Saga of Tanya the Evil"]), null);
  assert.equal(pick("Solo Leveling", ["Solo Leveling: Ragnarok", "Solo Max-Level Newbie"]), "Solo Leveling: Ragnarok", "13 of 23 is over half: the review list is where the user catches it");
  assert.equal(pick("Attack on Titan", []), null);
});

test("one query with one result is taken as Mihon takes it; the same result of several queries is not", () => {
  assert.equal(pick("Shingeki no Kyojin", ["Attack on Titan"]), "Attack on Titan");
  assert.equal(pick("Shingeki no Kyojin", ["Attack on Titan"], 5), null);
});

test("a result several queries found beats a slightly closer one found once, and the others that pass are counted", () => {
  const a = { id: 1, title: "Dungeon Meshi!" };
  const b = { id: 2, title: "Dungeon Meshi!!" };
  assert.deepEqual(Mi.bestMatch("Dungeon Meshi", [a, b], 5), { item: a, more: 1 });
  assert.deepEqual(Mi.bestMatch("Dungeon Meshi", [a, b, b], 5), { item: b, more: 1 });
});

test("the advanced search's queries: the clean title, its longest words and its first words", () => {
  assert.deepEqual(Mi.deepQueries("Mushoku Tensei: Jobless Reincarnation (Official Colored)"), [
    "mushoku tensei jobless reincarnation", "reincarnation mushoku", "reincarnation", "mushoku tensei", "mushoku",
  ]);
  assert.equal(Mi.deepQueries("[Oshi no Ko]")[0], "[Oshi no Ko]", "nothing but brackets: the title as it is");
  assert.deepEqual(Mi.deepQueries("Berserk"), ["berserk"]);
  assert.deepEqual(Mi.deepQueries("葬送のフリーレン (Frieren)"), ["葬送のフリーレン"], "another script keeps its letters");
  assert.equal(Mi.deepQueries("ワンパンマン・外伝！「改」")[0], "ワンパンマン 外伝 改", "and loses its signs");
  assert.deepEqual(Mi.deepQueries("Магистр дьявольского культа - глава 12")[0], "магистр дьявольского культа");
  assert.deepEqual(Mi.deepQueries("Kimi no Na wa - Another Side")[0], "kimi no na wa another side");
});

const A = { id: "1", name: "Comick" };
const B = { id: "2", name: "MangaDex" };
const C = { id: "3", name: "Weeb Central" };
const ok = (data) => ({ state: "ok", message: "", kind: "", data });
const bad = (kind) => ({ state: "error", message: kind, kind });

/**
 * site: { "<source id>": titles | reply } for searches; chapters: { title: highest number | reply } for refreshes.
 * Replies wait for flush(), so a test sees what runs at once.
 */
function core(site, chapters = {}) {
  const sent = [];
  const waiting = [];
  const names = [];
  const idOf = (source, title) => 100 * Number(source) + ((names[source] ||= []).indexOf(title) + 1 || names[source].push(title));
  const answer = ({ route, body }) => {
    if (route === "source.search") {
      const r = site[body.source];
      const own = typeof r === "function" ? r(body) : r;
      return Array.isArray(own) ? ok({ mangas: own.map((title) => ({ id: idOf(body.source, title), title })) }) : own || ok({ mangas: [] });
    }
    const title = names[Math.floor(body.id / 100)][(body.id % 100) - 1];
    const top = chapters[title] ?? 10;
    return typeof top === "object" ? top : ok({ manga: { id: body.id, title, thumbnailUrl: "/c", inLibrary: title.includes("!") }, chapters: Array.from({ length: top }, (_, i) => ({ chapterNumber: i + 1 })) });
  };
  const send = (payload, done) => { sent.push(payload); waiting.push(() => done(answer(payload))); };
  return { send, sent, waiting, flush() { while (waiting.length) waiting.shift()(); }, searched: () => sent.filter((p) => p.route === "source.search").map((p) => [p.body.source, p.body.query]) };
}

function match(c, manga, sources, options = {}) {
  let out = null;
  const told = [];
  Mi.matchManga(c.send, manga, sources, options, (s, at) => told.push([s.name, at]), (r) => { assert.equal(out, null, "one answer"); out = r; });
  c.flush();
  return Object.assign({ told }, out);
}
const manga = { id: 7, title: "Eleceed" };

test("the sources are searched in order, one at a time, up to the first match, all in the background", () => {
  const c = core({ 1: ["Something", "Else"], 2: ["Eleceed", "Eleceed (Raw)"], 3: ["Eleceed"] }, { Eleceed: 12 });
  const r = match(c, manga, [A, B, C]);
  assert.equal(r.state, "matched");
  assert.deepEqual(r.match, { id: 201, title: "Eleceed", thumbnailUrl: "/c", inLibrary: false, source: B, count: 12, latest: 12, more: 1 });
  assert.deepEqual(r.told, [["Comick", 1], ["MangaDex", 2]]);
  assert.deepEqual(c.searched(), [["1", "Eleceed"], ["2", "Eleceed"]], "the third is never asked");
  assert.ok(c.sent.every((p) => p.body.background === true));
  assert.deepEqual(r.problems, []);
});

test("the additional keywords go into every query, the advanced search's too", () => {
  const c = core({});
  assert.equal(match(c, manga, [A], { extra: "official" }).state, "none");
  assert.deepEqual(c.searched(), [["1", "Eleceed official"]]);
  const deep = core({});
  match(deep, { id: 7, title: "Dungeon Meshi" }, [A], { extra: "raw", deep: true });
  assert.deepEqual(deep.searched().map((s) => s[1]), ["dungeon meshi raw", "dungeon raw"]);
});

test("the advanced search finds what the whole title does not", () => {
  const site = { 1: (body) => (body.query === "tensei" || body.query === "mushoku tensei" ? ["Mushoku Tensei", "Tensei Shitara"] : []) };
  const old = { id: 7, title: "Mushoku Tensei (Digital Edition)" };
  assert.equal(match(core(site), old, [A]).state, "none");
  // Against the whole old title, brackets too, as Mihon compares it.
  assert.equal(match(core(site), { id: 7, title: "Mushoku Tensei (Digital)" }, [A], { deep: true }).match.title, "Mushoku Tensei");
});

test("the advanced search goes on without a query that failed", () => {
  const site = { 1: (body) => (body.query === "mushoku tensei" ? bad("network") : ["Mushoku Tensei"]) };
  const r = match(core(site), { id: 7, title: "Mushoku Tensei (Digital)" }, [A], { deep: true });
  assert.equal(r.state, "matched");
  assert.equal(r.match.title, "Mushoku Tensei");
});

test("an answer that makes no sense fails that source, and the search ends", () => {
  for (const answer of [ok(null), ok({ mangas: [{ id: 1 }, { id: 2 }] })]) {
    const r = match(core({ 1: answer, 2: ["Eleceed"] }), manga, [A, B]);
    assert.equal(r.match.source, B);
    assert.deepEqual(r.problems.map((p) => p.source), [A]);
  }
  const r = match(core({ 1: ["Eleceed"] }, { Eleceed: ok({}) }), manga, [A]);
  assert.equal(r.state, "failed");
  assert.match(r.problems[0].reply.message, /could not be read/);
  // What done() itself throws is not the source's, and it is not called again.
  let calls = 0;
  const c = core({});
  Mi.searchSource(c.send, manga, A, {}, true, () => { calls++; throw new Error("mine"); });
  assert.throws(() => c.flush(), /mine/);
  assert.equal(calls, 1);
});

test("by chapter number: every source is searched, five at once, and the one furthest ahead wins", () => {
  const many = Array.from({ length: 7 }, (_, i) => ({ id: String(i + 1), name: "S" + (i + 1) }));
  const c = core(Object.fromEntries(many.map((s) => [s.id, ["E" + s.id, "zzzzzzzz"]])), { E3: 40, E6: 40, E7: 12 });
  let out = null;
  Mi.matchManga(c.send, { id: 7, title: "E" }, many, { byChapters: true }, () => {}, (r) => (out = r));
  assert.equal(c.waiting.length, G.LIMIT);
  c.flush();
  assert.equal(out.match.source.id, "3", "the first of two that are equal, in the user's order");
  assert.equal(c.searched().length, 7);
});

test("a source that fails moves on to the next; a match further down still counts", () => {
  const r = match(core({ 1: bad("network"), 2: ["Eleceed"] }), manga, [A, B]);
  assert.equal(r.state, "matched");
  assert.deepEqual(r.problems.map((p) => p.source), [A]);
});

test("without a match a human check comes before another failure, and a failure before nothing found", () => {
  const blocked = match(core({ 1: bad("network"), 2: bad("verification") }), manga, [A, B, C]);
  assert.equal(blocked.state, "blocked");
  assert.deepEqual(blocked.problems.map((p) => p.source), [B, A], "the source to verify comes first");
  assert.equal(match(core({ 1: bad("network") }), manga, [A, B]).state, "failed");
  assert.equal(match(core({}), manga, [A, B]).state, "none");
  assert.equal(match(core({}), manga, []).state, "none", "no source to search");
});

test("a match whose chapters do not load is that source's failure", () => {
  const r = match(core({ 1: ["Eleceed"], 2: ["Eleceed!"] }, { Eleceed: bad("verification") }), manga, [A, B]);
  assert.equal(r.match.source, B);
  assert.equal(r.match.inLibrary, true);
  assert.equal(match(core({ 1: ["Eleceed"] }, { Eleceed: bad("source") }), manga, [A]).state, "failed");
});

test("the manga itself is no match, and a stalled one takes only a match that is ahead of it", () => {
  const c = core({ 1: ["Eleceed"] });
  assert.equal(match(c, { id: 101, title: "Eleceed" }, [A]).state, "none");
  const stalled = { id: 7, title: "Eleceed", stalled: true, highest: 300 };
  const r = match(core({ 1: ["Eleceed"], 2: ["Eleceed!"] }, { Eleceed: 300, "Eleceed!": 301 }), stalled, [A, B]);
  assert.equal(r.match.source, B);
});

test("a retry by hand searches one source in the open, so its verification window can show", () => {
  const c = core({ 1: ["Eleceed"] });
  let out = null;
  Mi.searchSource(c.send, manga, A, {}, false, (r) => (out = r));
  c.flush();
  assert.equal(out.match.id, 101);
  assert.ok(c.sent.every((p) => !("background" in p.body)));
});
