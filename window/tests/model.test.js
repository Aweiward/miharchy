const { test } = require("node:test");
const assert = require("node:assert/strict");
const M = require("./load")("Model.js");

const config = { url: "http://127.0.0.1:4590", secret: "s3cret" };
// A library as core's library.list gives it, from the connection shape the
// tests write: { data: { mangas: { nodes }, categories: { nodes }, metas } }.
const coreLibrary = (data) => ({
  mangas: data.mangas.nodes.map((n) => ({ ...n, chapterCount: n.chapters ? n.chapters.totalCount : 0, trackCount: n.trackRecords ? n.trackRecords.totalCount : 0, categories: n.categories ? n.categories.nodes.map((c) => c.id) : [] })),
  categories: data.categories ? data.categories.nodes : [],
  metas: data.metas
});
const respond = (status, body) => ({ type: "response", reply: M.coreReply(status, typeof body === "string" ? body : JSON.stringify(body.data && body.data.mangas ? coreLibrary(body.data) : body.data || body)), config });

test("five views in glossary order, keyed 1-5", () => {
  assert.deepEqual(M.VIEWS.map((v) => v.title), ["Library", "Updates", "History", "Browse", "Settings"]);
  assert.deepEqual(M.VIEWS.map((v) => v.key), ["1", "2", "3", "4", "5"]);
  assert.equal(M.viewIndex("browse"), 3);
  assert.equal(M.viewIndex("nope"), -1);
});

test("the connection starts loading", () => {
  assert.equal(M.initial().state, "loading");
});

test("transitions: missing config, request, and each kind of answer", () => {
  const s0 = M.initial();
  assert.equal(M.reduce(s0, { type: "config-missing" }).state, "no-config");
  assert.equal(M.reduce(s0, respond(0, "")).state, "down");
  assert.equal(M.reduce(s0, respond(401, '{"error":{"kind":"unauthorized","message":"x"}}')).state, "unauthorized");
  assert.equal(M.reduce(s0, respond(200, { data: { mangas: { nodes: [] } } })).state, "ok");

  const e500 = M.reduce(s0, respond(500, "boom"));
  assert.equal(e500.state, "error");
  assert.match(e500.message, /500/);
  assert.equal(M.reduce(s0, respond(200, "<html>")).state, "error");
  assert.equal(M.reduce(s0, respond(200, { data: {} })).state, "error");

  assert.equal(M.reduce(M.reduce(s0, respond(401, '{"error":{"kind":"unauthorized","message":"x"}}')), { type: "request" }).state, "loading");
  assert.equal(M.reduce(s0, { type: "unknown" }), s0);
});
test("a reload keeps the shown library; a failed one drops it", () => {
  const ok = M.reduce(M.initial(), respond(200, { data: { mangas: { nodes: [{ id: 1, title: "A", thumbnailUrl: null }] } } }));
  const reloading = M.reduce(ok, { type: "request" });
  assert.equal(reloading.state, "loading");
  assert.equal(reloading.manga.length, 1);
  assert.equal(M.notice(reloading, "p"), null, "no loading notice over a shown library");
  assert.deepEqual(M.reduce(reloading, respond(0, "")).manga, []);
  assert.deepEqual(M.reduce(M.reduce(M.initial(), respond(401, '{"error":{"kind":"unauthorized","message":"x"}}')), { type: "request" }).manga, []);
});

test("the library answer becomes manga with absolute cover URLs", () => {
  const body = { data: { mangas: { nodes: [
    { id: 7, title: "Yotsuba&!", thumbnailUrl: "/api/v1/manga/7/thumbnail", source: { id: "1" }, unreadCount: 12 },
    { id: 8, title: "No cover", thumbnailUrl: null, source: { id: "1" } },
    { id: 9, title: "Remote", thumbnailUrl: "https://cdn.example/9.jpg", source: { id: "1" } },
    { id: 10, title: "Missing source", thumbnailUrl: "/api/v1/manga/10/thumbnail", source: null }
  ] } } };
  assert.deepEqual(M.reduce(M.initial(), respond(200, body)).manga.map(({ id, title, cover, categories, unread }) => ({ id, title, cover, categories, unread })), [
    { id: 7, title: "Yotsuba&!", cover: "http://127.0.0.1:4590/api/v1/manga/7/thumbnail", categories: [], unread: 12 },
    { id: 8, title: "No cover", cover: "", categories: [], unread: 0 },
    { id: 9, title: "Remote", cover: "https://cdn.example/9.jpg", categories: [], unread: 0 },
    { id: 10, title: "Missing source", cover: "", categories: [], unread: 0 }
  ]);
});

test("a library manga carries what search, filters and sort read; LongString times become numbers", () => {
  const body = { data: { mangas: { nodes: [
    { id: 7, title: "Yotsuba&!", author: "Azuma", artist: null, genre: ["Comedy"], status: "COMPLETED", sourceId: "1", source: { id: "1", displayName: "MangaDex (EN)", lang: "en" }, unreadCount: 3, downloadCount: 2, bookmarkCount: 1,
      inLibraryAt: "1700000000", chapters: { totalCount: 10 }, lastReadChapter: { lastReadAt: "1700000500" }, latestUploadedChapter: { uploadDate: "1690000000000" },
      latestFetchedChapter: { fetchedAt: "1700000100" }, trackRecords: { totalCount: 2 }, tracks: [{ trackerId: 2, score: 7.5 }] },
    { id: 8, title: "Bare", sourceId: "9", source: null }
  ] }, metas: { nodes: [{ value: JSON.stringify({ 9: "Asura Scans" }) }] } } };
  const [full, bare] = M.reduce(M.initial(), respond(200, body)).manga;
  assert.deepEqual({ ...full, cover: undefined }, { id: 7, title: "Yotsuba&!", cover: undefined, coverFile: "", categories: [], source: "MangaDex (EN)", missing: false, sourceId: "1", sourceName: "MangaDex (EN)", lang: "en", unread: 3, author: "Azuma", artist: "", genre: ["Comedy"], status: "COMPLETED",
    total: 10, read: 7, downloads: 2, bookmarks: 1, tracks: 2, trackers: [{ id: 2, score: 7.5 }], lastRead: 1700000500, latestUpload: 1690000000000, lastUpdate: 1700000100, added: 1700000000 });
  assert.deepEqual([bare.read, bare.lastRead, bare.added, bare.genre, bare.status, bare.trackers], [0, 0, 0, [], "", []]);
  assert.equal(bare.missing, true);
  assert.equal(bare.source, "Asura Scans (not installed)", "a missing source takes its name from the sync's meta");
  assert.deepEqual([bare.sourceId, bare.sourceName], ["9", "Asura Scans"], "a batch migration searches by the source's own name");
});

test("sourceLabel names the installed source, a known missing one, or the id", () => {
  const ASURA = "6247824327199706550";
  assert.equal(M.sourceLabel({ sourceId: "1", source: { displayName: "MangaDex (EN)" } }, {}), "MangaDex (EN)");
  assert.equal(M.sourceLabel({ sourceId: ASURA, source: null }, { [ASURA]: "Asura Scans" }), "Asura Scans (not installed)");
  assert.equal(M.sourceLabel({ sourceId: ASURA, source: null }, {}), "Unknown source " + ASURA);
  assert.deepEqual(M.parseNames({ metas: { nodes: [{ value: "not json" }] } }), {});
});

test("a cover shows the placeholder when it has no URL or fails to load", () => {
  assert.equal(M.placeholder("", false), true);
  assert.equal(M.placeholder("http://x/1.jpg", true), true);
  assert.equal(M.placeholder("http://x/1.jpg", false), false);
});

const hostile = [
  "http://127.0.0.1:4590.evil.com/x",
  "http://127.0.0.1:45901/x",
  "http://127.0.0.1:4590@evil.com/x",
  "http://other:pw@127.0.0.1:4590/x",
  "https://cdn.example/9.jpg",
  "https://127.0.0.1:4590/x",
  "//evil.com/x",
  "evil.com/x",
  "javascript:alert(1)"
];

test("coverUrl makes server paths absolute and leaves other hosts untouched", () => {
  assert.equal(M.coverUrl(config, "/api/v1/manga/1/thumbnail"), "http://127.0.0.1:4590/api/v1/manga/1/thumbnail");
  assert.equal(M.coverUrl(config, "HTTP://127.0.0.1:4590/x"), "http://127.0.0.1:4590/x");
  for (const url of hostile) assert.equal(M.coverUrl(config, url), url, url);
});

test("a core cover asks for the grid file in a grid cell and for its width in 128 px steps above it; any other image is left whole", () => {
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 150, 1.25), "http://127.0.0.1:4590/api/cover/7/512", "a grid cell gets the grid file");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 100, 1), "http://127.0.0.1:4590/api/cover/7/512");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 450, 1.25), "http://127.0.0.1:4590/api/cover/7/640");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7?v=42", 450, 1.25), "http://127.0.0.1:4590/api/cover/7/640?v=42", "a custom cover's version stays in the query");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7?v=42", 150, 1, "/d/7-custom42-w512"), "file:///d/7-custom42-w512");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7?x=1", 450, 1), "http://127.0.0.1:4590/api/cover/7?x=1", "any other query is no core cover");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 2000, 2), "http://127.0.0.1:4590/api/cover/7/1024", "the detail page's big cover stops at 1024");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 0, 1.25), "", "no width yet: nothing to load");
  const grid = "/home/u/.local/share/miharchy/core/covers/7-0123456789abcdef-w512";
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 150, 1.25, grid), "file://" + grid, "a grid cell reads core's grid file itself");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 409, 1.25, grid), "file://" + grid, "up to 512 px");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 450, 1.25, grid), "http://127.0.0.1:4590/api/cover/7/640", "a larger cell asks core for its width");
  assert.equal(M.coverAt("http://127.0.0.1:4590/api/cover/7", 0, 1.25, grid), "", "no width yet: nothing to load");
  for (const url of ["", "https://cdn.example/9.jpg", "http://127.0.0.1:4590/api/page/3/1", "http://127.0.0.1:4590/api/cover/7/256"])
    assert.equal(M.coverAt(url, 150, 1.25), url, url);
});

test("no image URL carries userinfo, whatever the secret", () => {
  const userinfo = /^[a-z]+:\/\/[^\/?#]*@/i;
  const cfg = { ...config, secret: "a@b:c" };
  const library = M.reduce(M.initial(), { ...respond(200, { data: { categories: { nodes: [] }, mangas: { nodes: [
    { id: 1, title: "A", thumbnailUrl: "/api/v1/manga/1/thumbnail", source: { id: "1" }, unreadCount: 0, categories: { nodes: [] } },
    { id: 2, title: "B", thumbnailUrl: "http://127.0.0.1:4590/api/v1/manga/2/thumbnail", source: { id: "1" }, unreadCount: 0, categories: { nodes: [] } }
  ] } } }), config: cfg });
  const urls = library.manga.map((m) => m.cover);
  for (const url of ["/x", "http://127.0.0.1:4590/x"]) urls.push(M.coverUrl(cfg, url), M.serverImageUrl(cfg, url));
  assert.equal(urls.length, 6);
  for (const url of urls) {
    assert.ok(url.startsWith("http://127.0.0.1:4590/"), url);
    assert.doesNotMatch(url, userinfo);
  }
});

test("serverImageUrl takes the server's own origin only, which gets the token", () => {
  assert.equal(M.serverImageUrl(config, "/api/v1/manga/1/thumbnail"), "http://127.0.0.1:4590/api/v1/manga/1/thumbnail");
  assert.equal(M.serverImageUrl(config, "http://127.0.0.1:4590/api/v1/manga/1/thumbnail"), "http://127.0.0.1:4590/api/v1/manga/1/thumbnail");
  for (const url of hostile) assert.equal(M.serverImageUrl(config, url), null, url);
  assert.equal(M.serverImageUrl(config, ""), null);
  assert.equal(M.serverImageUrl(null, "/x"), null);
});

test("notice: a clear message per state, none over a filled library", () => {
  const path = "~/.config/miharchy/core.json";
  const n = (c) => M.notice(c, path);
  assert.equal(n(M.initial()).title, "Loading the library");
  assert.equal(n(M.reduce(M.initial(), { type: "config-missing" })).title, "No miharchy-core config");
  assert.match(n(M.reduce(M.initial(), { type: "config-missing" })).detail, /core\.json/);
  assert.equal(n(M.reduce(M.initial(), respond(0, ""))).title, "miharchy-core is not running");
  assert.equal(n(M.reduce(M.initial(), respond(401, '{"error":{"kind":"unauthorized","message":"x"}}'))).title, "miharchy-core rejected the secret");
  assert.match(n(M.reduce(M.initial(), respond(500, ""))).detail, /HTTP 500/);
  assert.equal(n(M.reduce(M.initial(), respond(200, { data: { mangas: { nodes: [] } } }))).title, "Your library is empty");
  assert.equal(n(M.reduce(M.initial(), respond(200, { data: { mangas: { nodes: [{ id: 1, title: "A" }] } } }))), null);
});

const library = (categories, manga) => M.reduce(M.initial(), respond(200, { data: {
  categories: { nodes: [{ id: 0, name: "Default", order: 0 }].concat(categories) },
  mangas: { nodes: manga.map(([id, cats]) => ({ id, title: "M" + id, thumbnailUrl: null, categories: { nodes: cats.map((c) => ({ id: c })) } })) }
} }));
const ids = (shown) => shown.manga.map((m) => m.id);

test("the library answer carries user categories, without the built-in Default", () => {
  const c = library([{ id: 4, name: "Action", order: 1, includeInDownload: "INCLUDE", includeInUpdate: "EXCLUDE", meta: [{ key: "miharchy.keepDownloads", value: "true" }] }, { id: 2, name: "Romance", order: 2, includeInDownload: "UNSET", includeInUpdate: "UNSET", meta: [] }], [[7, [4, 2]]]);
  assert.deepEqual(c.categories, [{ id: 4, name: "Action", download: "INCLUDE", update: "EXCLUDE", keep: true }, { id: 2, name: "Romance", download: "UNSET", update: "UNSET", keep: false }]);
  assert.deepEqual(c.manga[0].categories, [4, 2]);
});

test("each category's meta, Default's too, is kept by id for its own sort and survives a reload", () => {
  const sort = [{ key: "miharchy.librarySort", value: "unread" }, { key: "miharchy.librarySortDirection", value: "desc" }];
  const c = M.reduce(M.initial(), respond(200, { data: {
    categories: { nodes: [{ id: 0, name: "Default", order: 0, meta: sort }, { id: 4, name: "Action", order: 1 }] },
    mangas: { nodes: [] }
  } }));
  assert.deepEqual(c.categoryMeta, { 0: { "miharchy.librarySort": "unread", "miharchy.librarySortDirection": "desc" }, 4: {} });
  assert.deepEqual(M.reduce(c, { type: "request" }).categoryMeta, c.categoryMeta);
  assert.deepEqual(M.initial().categoryMeta, {});
});

test("without categories the switcher holds only All", () => {
  const switcher = M.switcher(library([], [[1, []], [2, []]]));
  assert.deepEqual(switcher.map((s) => s.name), ["All"]);
  assert.deepEqual(ids(switcher[0]), [1, 2]);
});

test("the switcher: All, Default for manga in no category, then each category; a manga shows under each of its categories", () => {
  const c = library([{ id: 4, name: "Action", order: 1 }, { id: 2, name: "Romance", order: 2 }], [[1, []], [2, [4]], [3, [4, 2]]]);
  const switcher = M.switcher(c);
  assert.deepEqual(switcher.map((s) => [s.id, s.name]), [[-1, "All"], [0, "Default"], [4, "Action"], [2, "Romance"]]);
  assert.deepEqual(switcher.map(ids), [[1, 2, 3], [1], [2, 3], [3]]);
});

test("the shown category falls back to All when its category is gone", () => {
  const c = library([{ id: 4, name: "Action", order: 1 }], [[1, [4]]]);
  assert.equal(M.switcherIndex(M.switcher(c), 4), 2);
  assert.equal(M.switcherIndex(M.switcher(c), 9), 0);
  assert.equal(M.switcherIndex(M.switcher(library([], [[1, []]])), 0), 0);
});

test("an empty category has its own notice; a filled library with an empty category is not 'empty'", () => {
  const c = library([{ id: 4, name: "Action", order: 1 }], [[1, []]]);
  const switcher = M.switcher(c);
  assert.equal(M.notice(c, "p", switcher[2]).title, "Action is empty");
  assert.equal(M.notice(c, "p", switcher[1]), null);
  const empty = library([], []);
  assert.equal(M.notice(empty, "p", M.switcher(empty)[0]).title, "Your library is empty");
  assert.equal(M.notice(empty, "p", M.switcher(empty)[0], true).title, "Your library is empty", "a search over nothing still says empty");
});

test("a category a search or filter empties says nothing matches, not that it is empty", () => {
  const c = library([{ id: 4, name: "Action", order: 1 }], [[1, [4]]]);
  const hidden = { id: 4, name: "Action", manga: [] };
  assert.equal(M.notice(c, "p", hidden, true).title, "No manga match");
  assert.equal(M.notice(c, "p", hidden, false).title, "Action is empty");
});

test("a chapter to open at launch is two ids, else nothing", () => {
  assert.deepEqual(M.chapterTarget("12 345"), { mangaId: 12, chapterId: 345 });
  assert.deepEqual(M.chapterTarget("12 345 core"), { mangaId: 12, chapterId: 345 }, "the bar's trailing core is accepted");
  assert.equal(M.chapterTarget("12 345 other"), null);
  assert.equal(M.chapterTarget(""), null);
  assert.equal(M.chapterTarget("12"), null);
  assert.equal(M.chapterTarget("12 x"), null);
  assert.equal(M.chapterTarget("12 3.5"), null);
});

// What a ListModel holds after the ops, as RowModel.qml applies them.
const applyOps = (rows, c, items) => {
  if (c.reset) return items.slice();
  const out = rows.slice();
  for (const op of c.ops) {
    if (op[0] === "remove") out.splice(op[1], op[2]);
    else if (op[0] === "insert") out.splice(op[1], 0, ...op[2]);
    else if (op[0] === "move") out.splice(op[2], 0, out.splice(op[1], 1)[0]);
    else out[op[1]] = op[2];
  }
  return out;
};
const manga = (n) => Array.from({ length: n }, (_, i) => ({ id: i + 1, title: "M" + (i + 1), unread: 3 }));
const kinds = (c) => c.reset ? "reset" : c.ops.map((o) => o[0]).join(" ");

test("a list changes in place: one op per manga read, removed, added back or moved", () => {
  const all = manga(30);
  const without7 = all.filter((m) => m.id !== 7);
  const cases = [
    ["one manga read", all, all.map((m) => m.id === 7 ? { ...m, unread: 0 } : m), "set"],
    ["one removed", all, without7, "remove"],
    ["one added back", without7, all, "insert"],
    ["its sort key changed: to the front", all, [all[19], ...all.filter((m) => m.id !== 20)], "move"],
    ["read and moved to the end", all, [...all.filter((m) => m.id !== 3), { ...all[2], unread: 0 }], "move set"],
    ["a search keeps three", all, [all[1], all[14], all[28]], "remove remove remove remove"],
    ["clearing it inserts the rest in runs", [all[1], all[14], all[28]], all, "insert insert insert insert"],
    ["nothing changed", all, all.map((m) => ({ ...m })), ""]
  ];
  for (const [what, before, items, ops] of cases) {
    const c = M.listChanges(before, items);
    assert.equal(kinds(c), ops, what);
    assert.deepEqual(applyOps(before, c, items), items, what);
  }
});

test("the ops turn any list into any other: narrowed, widened, reordered and changed", () => {
  let seed = 7;
  const rnd = (n) => { seed = (Math.imul(seed, 48271) >>> 0) % 2147483647; return seed % n; };
  const all = manga(60);
  const some = () => {
    const keep = rnd(10);
    const list = all.filter(() => rnd(10) <= keep).map((m) => rnd(8) ? m : { ...m, unread: rnd(5) });
    for (let swaps = rnd(3) ? 0 : rnd(list.length + 1); swaps > 0; swaps--) {
      const [a, b] = [rnd(list.length), rnd(list.length)];
      [list[a], list[b]] = [list[b], list[a]];
    }
    return list;
  };
  for (let round = 0; round < 3000; round++) {
    const before = some();
    const items = some();
    assert.deepEqual(applyOps(before, M.listChanges(before, items), items), items, `round ${round}`);
  }
});

// A search narrows and widens a whole library on every keystroke.
test("narrowing and widening 50,000 rows is quick", { timeout: 20000 }, () => {
  const all = manga(50000);
  const most = all.filter((m) => m.id % 7 !== 0);
  const started = Date.now();
  assert.equal(M.listChanges(all, most).reset, false);
  assert.equal(M.listChanges(most, all).reset, false);
  assert.ok(Date.now() - started < 2000, `${Date.now() - started} ms`);
});

test("rows that come after the rows shown are one insert", () => {
  const all = manga(30);
  assert.deepEqual(M.listChanges(all.slice(0, 2), all).ops, [["insert", 2, all.slice(2)]]);
  assert.equal(kinds(M.listChanges(all.slice(0, 2), [{ ...all[0], unread: 99 }, ...all.slice(1)])), "insert set", "a row that changed is not a plain append");
});

test("a list resets when most rows move, on its first fill, or when a key repeats", () => {
  const all = manga(30);
  assert.equal(M.listChanges(all, all.slice().reverse()).reset, true, "a sort flipped");
  assert.equal(M.listChanges([], all).reset, true, "the first fill");
  assert.equal(M.listChanges(all, [all[0], all[0]]).reset, true, "a key twice");
  assert.equal(M.listChanges([all[0], all[0], all[1]], [all[0], all[1]]).reset, true, "a key twice in the rows shown");
  assert.equal(kinds(M.listChanges(all, [])), "remove", "emptied: one remove");
});

test("any removal, insertion, reorder and update of a list ends as the new list", () => {
  let seed = 7;
  const rand = (n) => Math.floor((seed = (seed * 1103515245 + 12345) % 2147483648) / 65536) % n;
  for (let round = 0; round < 500; round++) {
    const before = manga(1 + rand(40));
    const items = before.filter(() => rand(4)).map((m) => rand(5) ? m : { ...m, unread: 0 });
    for (let i = rand(4); i > 0; i--) items.splice(rand(items.length + 1), 0, { id: 100 + i, title: "new" });
    for (let i = rand(4); i > 0 && items.length; i--) items.splice(rand(items.length), 0, items.splice(rand(items.length), 1)[0]);
    assert.deepEqual(applyOps(before, M.listChanges(before, items), items), items, "round " + round);
  }
});

test("the cursor stays on its manga, or goes to the nearest one that stayed", () => {
  const all = manga(10);
  assert.equal(M.follow(all, [all[9], ...all.slice(0, 9)], 4), 5, "a row moved in before it");
  assert.equal(M.follow(all, all.filter((m) => m.id < 3 || m.id > 4), 4), 2, "two left before it");
  assert.equal(M.follow(all, all.filter((m) => m.id !== 5), 4), 4, "it left: the next one");
  assert.equal(M.follow(all, all.slice(0, 3), 6), 2, "it and all after it left: the last one before");
  assert.equal(M.follow([], all, 3), 0);
  assert.equal(M.follow(all, [], 3), 0);
  assert.equal(M.follow([{ mangaId: 1 }, { mangaId: 2 }], [{ mangaId: 2 }, { mangaId: 1 }], 0, (e) => e.mangaId), 1, "by another key");
});
