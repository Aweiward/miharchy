// Migrate on miharchy-core: the loads build their data from core's routes.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const Mi = require("./load")("Migrate.js");
const M = require("./load")("Model.js");

const ok = (data) => M.coreReply(200, JSON.stringify(data));
const fail = (kind, message) => M.coreReply(400, JSON.stringify({ error: { kind, message } }));

// A fake core: each route answers from routes (a reply or a function of the body); every request is kept.
function fakeCore(routes) {
  const sent = [];
  const send = (payload, done) => {
    sent.push(payload);
    assert.ok(payload.route && !payload.query, "core routes only: " + JSON.stringify(payload));
    const r = routes[payload.route];
    assert.ok(r, "no answer for " + payload.route);
    done(typeof r === "function" ? r(payload.body) : r);
  };
  return { sent, send, routes: () => sent.map((p) => p.route) };
}
const run = (fn, ...args) => { let out; fn(...args, (...r) => { out = r; }); return out; };

const chapter = (id, mangaId, chapterNumber, o) => Object.assign({ id, mangaId, chapterNumber, isRead: false, isBookmarked: false, isDownloaded: false }, o);
const OLD = { id: 1, title: "Eleceed", inLibrary: true, sourceId: "10", categories: [3, 5], meta: [{ key: "miharchy.readingMode", value: "WEBTOON" }],
  chapters: [chapter(11, 1, 1, { isRead: true }), chapter(12, 1, 2, { isRead: true, isBookmarked: true, isDownloaded: true }), chapter(13, 1, 3)] };
const TRACKERS = ok({ trackers: [{ id: 2, name: "AniList" }, { id: 3, name: "Kitsu" }] });

test("on core the old manga comes from manga.get with its tracks, in OLD_QUERY's shape", () => {
  const core = fakeCore({ "manga.get": ok({ manga: OLD }), "track.list": ok({ tracks: [{ id: 70, mangaId: 1, trackerId: 2 }] }), "tracker.list": TRACKERS });
  const [failed, node] = run(Mi.oldLoad, core.send, 1);
  assert.equal(failed, null);
  assert.deepEqual(core.routes(), ["manga.get", "track.list", "tracker.list"]);
  assert.deepEqual(core.sent[0].body, { id: 1 });
  assert.deepEqual(node.categories.nodes, [{ id: 3 }, { id: 5 }]);
  assert.deepEqual(node.trackRecords.nodes, [{ id: 70, trackerId: 2, tracker: { name: "AniList", enhanced: false } }]);
  assert.deepEqual(Mi.downloaded(node), [12]);
});

test("on core the target is fetched with manga.refresh, and a library target merges", () => {
  const target = { id: 40, title: "Eleceed", inLibrary: true, categories: [], meta: [], chapters: [] };
  const chapters = [chapter(41, 40, 1), chapter(42, 40, 2), chapter(43, 40, 3)];
  const core = fakeCore({ "manga.refresh": ok({ manga: target, chapters }), "track.list": ok({ tracks: [{ id: 71, mangaId: 40, trackerId: 3 }] }), "tracker.list": TRACKERS });
  const [failed, fetched] = run(Mi.targetLoad, core.send, 40);
  assert.equal(failed, null);
  assert.deepEqual(core.sent[0], { route: "manga.refresh", body: { id: 40 } });
  assert.deepEqual(fetched.chapters.map((c) => c.id), [41, 42, 43]);
  assert.deepEqual(Mi.mergeInto(fetched.manga).trackRecords.nodes.map((t) => t.tracker.name), ["Kitsu"]);
  // An empty chapter list is the source's error on core; it stops the pick.
  const empty = fakeCore({ "manga.refresh": fail("source", "The source returned no chapters for Eleceed.") });
  assert.equal(run(Mi.targetLoad, empty.send, 40)[0].message, "The source returned no chapters for Eleceed.");
});

test("a track on a tracker tied to its own source stays behind", () => {
  const trackers = ok({ trackers: [{ id: 2, name: "AniList", enhanced: false }, { id: 6, name: "Komga", enhanced: true, sourceIds: ["77"] }] });
  const tracks = ok({ tracks: [{ id: 70, mangaId: 1, trackerId: 2 }, { id: 71, mangaId: 1, trackerId: 6 }] });
  const old = run(Mi.oldLoad, fakeCore({ "manga.get": ok({ manga: OLD }), "track.list": tracks, "tracker.list": trackers }).send, 1)[1];
  const target = (inLibrary) => ({ old, target: { sourceId: "77", inLibrary, trackRecords: { nodes: [] } } });
  assert.match(Mi.carriesText(target(false)), /^Tracks \(AniList\), reading mode/);
  assert.match(Mi.carriesText(target(true)), /with the tracks on AniList\.$/);
});

const coreOld = () => run(Mi.oldLoad, fakeCore({ "manga.get": ok({ manga: OLD }), "track.list": ok({ tracks: [{ id: 70, mangaId: 1, trackerId: 2 }] }), "tracker.list": TRACKERS }).send, 1)[1];

test("the plan from the old manga's chapters marks what the target lacks", () => {
  const target = [chapter(41, 40, 1), chapter(42, 40, 2), chapter(43, 40, 3)];
  assert.deepEqual(Mi.plan(coreOld().chapters.nodes, target), { read: [41, 42], bookmark: [42] });
});

const everything = () => ({ "chapter.update": ok({ chapters: [] }), "meta.set": ok({ metas: [] }), "track.bind": ok({ track: {} }), "manga.update": ok({ mangas: [] }), "download.delete": ok({ chapters: [] }) });

test("the latest chapter of each manga comes from one read of the database, -1 with no numbered one", () => {
  const core = fakeCore({ "chapter.list": ok({ chapters: [chapter(1, 7, 3), chapter(2, 7, Math.fround(10.2)), chapter(3, 9, -1)] }) });
  const [failed, latest] = run(Mi.latestLoad, core.send, [7, 8, 9]);
  assert.equal(failed, null);
  assert.deepEqual(core.sent, [{ route: "chapter.list", body: { mangaIds: [7, 8, 9] } }]);
  assert.deepEqual(latest, { 7: 10.2, 8: -1, 9: -1 });
});

test("the inspect panel shows a manga from either route", () => {
  const manga = { id: 40, title: "Eleceed", author: "A", artist: "A", status: "ONGOING", genre: ["Action", "Comedy"], description: " Cats. ", inLibrary: false, thumbnailUrl: "/c" };
  const chapters = [chapter(41, 40, 1, { name: "One" }), chapter(42, 40, 2, { name: "Two" })];
  const fresh = Mi.facts({ manga, chapters });
  assert.deepEqual([fresh.by, fresh.status, fresh.genre, fresh.description, fresh.chapters.length, fresh.latest], ["A", "Ongoing", "Action, Comedy", "Cats.", 2, 2]);
  assert.deepEqual(Mi.facts({ manga: Object.assign({ chapters }, manga) }).chapters, fresh.chapters);
});
