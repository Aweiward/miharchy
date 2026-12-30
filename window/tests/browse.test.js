const { test } = require("node:test");
const assert = require("node:assert/strict");
const B = require("./load")("Browse.js");
const M = require("./load")("Model.js");

const config = { url: "http://127.0.0.1:4591", secret: "c0ffee" };
const ok = (data) => M.coreReply(200, JSON.stringify(data));
const fail = (message) => M.coreReply(502, JSON.stringify({ error: { kind: "upstream", message } }));
const cloudflare = M.coreReply(502, '{"error":{"kind":"cloudflare","message":"https://x shows a Cloudflare challenge."}}');

const src = (o) => Object.assign({ id: "1", name: "S", displayName: "S (EN)", lang: "en", iconUrl: "/api/v1/extension/icon/s", contentWarning: "SAFE", supportsLatest: true }, o);

test("sources hide NSFW unless asked, and sort by name", () => {
  const data = { sources: [
    src({ id: "2", displayName: "Weeb Central", contentWarning: "MIXED" }),
    src({ id: "3", displayName: "Adult", contentWarning: "NSFW" }),
    src({ id: "4", displayName: "Asura Scans" })
  ] };
  const s = B.sources(ok(data), config, false);
  assert.equal(s.state, "ok");
  assert.deepEqual(s.sources.map((x) => x.name), ["Asura Scans", "Weeb Central"]);
  assert.equal(s.sources[0].icon, "http://127.0.0.1:4591/api/v1/extension/icon/s");
  assert.deepEqual(B.sources(ok(data), config, true).sources.map((x) => x.id), ["3", "4", "2"]);
});

test("the Sources list puts the last used source, then the pinned ones, then each language, as Mihon", () => {
  const P = require("./load")("Prefs.js");
  const list = B.sources(ok({ sources: [
    src({ id: "1", displayName: "MangaDex", lang: "all" }),
    src({ id: "2", displayName: "Weeb Central" }),
    src({ id: "3", displayName: "Asura Scans" }),
    src({ id: "4", displayName: "Rawkuma", lang: "ja" })
  ] }), config, false, true).sources;
  const show = (rows) => rows.map((r) => [r.header, r.id, r.pinned, r.lastUsed]);
  let prefs = P.defaults(B.PREFS);
  assert.deepEqual(show(B.sourceRows(list, prefs)), [
    ["Multi", "1", false, false], ["en", "3", false, false], ["", "2", false, false], ["ja", "4", false, false]
  ]);
  prefs = { ...prefs, ...Object.fromEntries([B.togglePin(prefs, "2")].map((c) => [c.key, c.value])) };
  prefs = { ...prefs, ...Object.fromEntries([B.togglePin(prefs, "4")].map((c) => [c.key, c.value])), lastUsedSource: "3" };
  assert.deepEqual(B.pinned(prefs), ["2", "4"]);
  const rows = B.sourceRows(list, prefs);
  assert.deepEqual(show(rows), [
    ["Last used", "3", false, true],
    ["Pinned", "4", true, false], ["", "2", true, false],
    ["Multi", "1", false, false],
    ["en", "3", false, false]
  ], "pinned sources leave their language; the last used one also keeps its place");
  assert.equal(B.rowIndex(rows, "3"), 4, "the cursor follows a source to its own row, not the last used copy");
  assert.deepEqual(B.togglePin(prefs, "2"), { key: "pinnedSources", value: "[\"4\"]" }, "p again unpins");
  assert.deepEqual(B.pinned({ pinnedSources: "{bad" }), [], "a broken value pins nothing");
});

test("languages and hidden sources narrow Sources and global search, as Mihon's GetEnabledSources", () => {
  const P = require("./load")("Prefs.js");
  const list = B.sources(ok({ sources: [
    src({ id: "1", displayName: "MangaDex", lang: "all" }),
    src({ id: "2", displayName: "Weeb Central" }),
    src({ id: "3", displayName: "Asura Scans" }),
    src({ id: "4", displayName: "Rawkuma", lang: "ja" })
  ] }), config, false, true).sources;
  let prefs = P.defaults(B.PREFS);
  const apply = (c) => { prefs = { ...prefs, [c.key]: c.value }; };
  assert.deepEqual(B.enabled(list, prefs).map((s) => s.id), ["3", "1", "2"], "English and Multi until the user picks, as before");
  const rows = () => B.languageRows(list, prefs).map((r) => [r.kind, r.label, r.mark, r.depth]);
  assert.deepEqual(rows(), [
    ["language", "Multi", "[x]", 0], ["source", "MangaDex", "[x]", 1],
    ["language", "en", "[x]", 0], ["source", "Asura Scans", "[x]", 1], ["source", "Weeb Central", "[x]", 1],
    ["language", "ja", "[ ]", 0]
  ], "a language lists its sources only while enabled");
  apply(B.chooseLanguage(prefs, B.languageRows(list, prefs)[5]));
  assert.deepEqual(B.enabled(list, prefs).map((s) => s.id), ["3", "1", "4", "2"]);
  apply(B.chooseLanguage(prefs, B.languageRows(list, prefs)[4]));
  assert.equal(prefs.disabledSources, "[\"2\"]");
  assert.deepEqual(B.enabled(list, prefs).map((s) => s.id), ["3", "1", "4"], "a hidden source leaves Sources and global search");
  assert.equal(rows()[4][2], "[ ]", "the panel still lists it, unticked");
  apply(B.chooseLanguage(prefs, B.languageRows(list, prefs)[2]));
  assert.deepEqual(B.enabled(list, prefs).map((s) => s.id), ["1", "4"], "turning English off hides its sources");
  assert.deepEqual(rows().map((r) => r[1]), ["Multi", "MangaDex", "ja", "Rawkuma", "en"], "enabled languages first, as Mihon sorts them");
  apply(B.chooseLanguage(prefs, B.languageRows(list, prefs)[4]));
  apply(B.chooseLanguage(prefs, B.languageRows(list, prefs)[1]));
  assert.deepEqual(B.languageRows(list, prefs).filter((r) => r.kind === "source").map((r) => r.label), ["MangaDex", "Asura Scans", "Weeb Central", "Rawkuma"], "hidden sources last in their language");
  assert.equal(B.languageRows(list, prefs)[1].mark, "[ ]");
  assert.deepEqual(B.sourceRows(B.enabled(list, prefs), prefs).map((r) => r.header), ["en", "ja"], "Multi's one source is hidden");
});

test("a failed sources reply keeps the connection state for Model.problem", () => {
  assert.equal(B.sources(M.coreReply(0, ""), config, false).state, "down");
});

const page = (ids, hasNextPage) => ok({ hasNextPage, mangas: ids.map((id) => ({ id, title: "M" + id, thumbnailUrl: "/api/v1/manga/" + id + "/thumbnail", inLibrary: id === 2 })) });

test("a listing asks for page 1, then the next page, and appends without duplicates", () => {
  let l = B.listing({ id: "99", name: "S", supportsLatest: true }, "popular", "");
  const p1 = B.listingPayload(l);
  assert.deepEqual(p1, { route: "source.popular", body: { source: "99", page: 1 } });
  l = B.reduceListing(l, { type: "request" });
  assert.equal(B.listingPayload(l), null, "no second request while one is in flight");
  l = B.reduceListing(l, { type: "reply", reply: page([1, 2], true), config });
  assert.deepEqual(l.items.map((m) => m.id), [1, 2]);
  assert.equal(l.items[1].inLibrary, true);
  assert.equal(l.items[0].cover, "http://127.0.0.1:4591/api/v1/manga/1/thumbnail");
  assert.equal(B.listingPayload(l).body.page, 2);
  l = B.reduceListing(B.reduceListing(l, { type: "request" }), { type: "reply", reply: page([2, 3], false), config });
  assert.deepEqual(l.items.map((m) => m.id), [1, 2, 3]);
  assert.equal(B.listingPayload(l), null, "the last page ends the scroll");
});

test("latest and search take their own routes; search sends the query", () => {
  const s = { id: "9", name: "S", supportsLatest: true };
  assert.equal(B.listingPayload(B.listing(s, "latest", "")).route, "source.latest");
  assert.deepEqual(B.listingPayload(B.listing(s, "search", "one piece")), { route: "source.search", body: { source: "9", page: 1, query: "one piece" } });
});

test("the local source shows in Sources under Other whatever the languages, as Mihon, but not in global search, the languages panel or Migrate", () => {
  const P = require("./load")("Prefs.js");
  const data = { sources: [
    src({ id: "0", displayName: "Local source", lang: "localsourcelang" }),
    src({ id: "1", displayName: "MangaDex", lang: "all" }),
    src({ id: "2", displayName: "Weeb Central" })
  ] };
  const list = B.sources(ok(data), config, false, true).sources;
  let prefs = P.defaults(B.PREFS);
  assert.deepEqual(B.sourceRows(B.enabled(list, prefs, true), prefs).map((r) => [r.header, r.name]), [["Multi", "MangaDex"], ["en", "Weeb Central"], ["Other", "Local source"]]);
  prefs = { ...prefs, enabledLanguages: "[]" };
  assert.deepEqual(B.enabled(list, prefs, true).map((s) => s.id), ["0"], "no language turns it off");
  assert.deepEqual(B.enabled(list, P.defaults(B.PREFS)).map((s) => s.id), ["1", "2"], "global search leaves it out");
  assert.deepEqual(B.languageRows(list, P.defaults(B.PREFS)).map((r) => r.label), ["Multi", "MangaDex", "en", "Weeb Central"]);
  assert.deepEqual(B.sources(ok(data), config, false, false).sources.map((s) => s.id), ["1", "2"], "Migrate's English-and-Multi list leaves it out");
});

test("an empty local source says where to put manga; a search on it does not", () => {
  const local = { id: "0", name: "Local source", supportsLatest: true };
  const empty = (mode, query) => B.reduceListing(B.reduceListing(B.listing(local, mode, query), { type: "request" }), { type: "reply", reply: page([], false), config });
  const n = B.notice(empty("popular", ""), "/c", "/srv/local");
  assert.equal(n.title, "No local manga");
  assert.match(n.detail, /\/srv\/local/);
  assert.match(n.detail, /\.cbz/);
  assert.equal(B.notice(empty("search", "zzz"), "/c", "/srv/local").title, "No manga found");
});

test("filters reach the source only in a search", () => {
  const s = { id: "9", name: "S", supportsLatest: true };
  const filters = [{ position: 0, selectState: 3 }];
  assert.deepEqual(B.listingPayload(B.listing(s, "search", "", filters)).body, { source: "9", page: 1, query: "", filters });
  assert.equal("filters" in B.listingPayload(B.listing(s, "popular", "", filters)).body, false);
  assert.equal(B.listing(s, "popular", "", filters).filters.length, 0, "popular and latest drop them");
});

test("an empty filtered search points at the filters", () => {
  const l = B.reduceListing(B.reduceListing(B.listing({ id: "9", name: "S" }, "search", "", [{ position: 0, checkBoxState: true }]), { type: "request" }), { type: "reply", reply: page([], false), config });
  assert.deepEqual(B.notice(l, "/c"), { title: "No manga found", detail: "Try other filters: F." });
});

test("a source says whether it has settings", () => {
  const s = B.sources(ok({ sources: [src({ id: "2", isConfigurable: true }), src({ id: "3", displayName: "T" })] }), config, false).sources;
  assert.deepEqual(s.map((x) => x.configurable), [true, false]);
});

test("a source without latest falls back to popular", () => {
  assert.equal(B.listing({ id: "9", name: "S", supportsLatest: false }, "latest", "").mode, "popular");
});

test("a failed listing page does not retry by itself; another listing error uses the shared problem text and r retries the same page", () => {
  let l = B.reduceListing(B.reduceListing(B.listing({ id: "9", name: "S" }, "popular", ""), { type: "request" }), { type: "reply", reply: fail("HTTP error 500"), config });
  assert.equal(B.notice(l, "/c").title, "miharchy-core sent an error");
  assert.equal(B.listingPayload(l), null, "a failed page does not retry by itself");
  l = B.reduceListing(l, { type: "retry" });
  assert.equal(B.listingPayload(l).body.page, 1);
});

test("an empty first page says so", () => {
  const l = B.reduceListing(B.reduceListing(B.listing({ id: "9", name: "S" }, "search", "zzz"), { type: "request" }), { type: "reply", reply: page([], false), config });
  assert.equal(B.notice(l, "/c").title, "No manga found");
});

const mangaNode = (o) => Object.assign({
  id: 5, title: "Berserk", realUrl: "https://example.org/berserk", author: "Miura", artist: "Miura", description: "Dark.", genre: ["Action", "Seinen"],
  status: "ONGOING", thumbnailUrl: "/api/v1/manga/5/thumbnail", inLibrary: false, initialized: true,
  source: { displayName: "MangaDex (EN)" },
  chapters: [
    { id: 11, name: "Ch. 1", realUrl: "https://example.org/berserk/1", chapterNumber: 1, uploadDate: "1700000000000", isRead: true, isDownloaded: true, scanlator: "G", sourceOrder: 0 },
    { id: 12, name: "Ch. 2", chapterNumber: 2, uploadDate: "1700049600000", isRead: false, isBookmarked: true, lastPageRead: 4, scanlator: null, sourceOrder: 1 }
  ]
}, o);

test("a detail reads the cached manga and shows chapters newest first", () => {
  let d = B.detail(5);
  assert.deepEqual(B.detailPayload(d), { route: "manga.get", body: { id: 5 } });
  d = B.reduceDetail(d, { type: "reply", reply: ok({ manga: mangaNode() }), config });
  assert.equal(d.state, "ok");
  assert.equal(d.manga.title, "Berserk");
  assert.equal(d.manga.genres, "Action, Seinen");
  assert.equal(d.manga.status, "Ongoing");
  assert.equal(d.manga.source, "MangaDex (EN)");
  assert.deepEqual(d.chapters.map((c) => c.id), [12, 11]);
  assert.equal(d.chapters[1].read, true);
  assert.deepEqual(d.chapters.map((c) => c.lastPage), [4, 0], "the page read, for a mark unread to reset");
  assert.equal(d.chapters[0].date, "2023-11-15");
  assert.equal(d.manga.url, "https://example.org/berserk");
  assert.deepEqual(d.chapters.map((c) => c.url), ["", "https://example.org/berserk/1"], "o and y open or copy these; a missing one is empty");
  assert.deepEqual(d.chapters.map((c) => [c.bookmarked, c.uploadDate, c.sourceOrder]), [[true, 1700049600000, 1], [false, 1700000000000, 0]], "what the chapter list filters and sorts by");
  assert.equal(B.detailPayload(d), null, "an initialized manga with chapters needs no source fetch");
});

test("a manga's meta gives its reading mode and its notes; without them both are empty", () => {
  const meta = [{ key: "miharchy.readingMode", value: "webtoon" }, { key: "miharchy.notes", value: "**Dropped** at ch. 40" }];
  const d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode({ meta }) }), config });
  assert.equal(d.manga.readingMode, "webtoon");
  assert.equal(d.manga.notes, "**Dropped** at ch. 40");
  const bare = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  assert.deepEqual([bare.manga.readingMode, bare.manga.notes], ["", ""]);
});

test("an uninitialized manga or one without chapters is fetched from the source once", () => {
  for (const node of [mangaNode({ initialized: false }), mangaNode({ chapters: [] })]) {
    let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: node }), config });
    const p = B.detailPayload(d);
    assert.deepEqual(p, { route: "manga.refresh", body: { id: 5 } });
    d = B.reduceDetail(d, { type: "reply", reply: ok({ manga: mangaNode({ chapters: undefined }), chapters: mangaNode().chapters }), config });
    assert.equal(d.chapters.length, 2);
    assert.equal(B.detailPayload(d), null, "fetched once, never again by itself");
  }
});

test("refresh fetches from the source again", () => {
  let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  d = B.reduceDetail(d, { type: "refresh" });
  assert.deepEqual(B.detailPayload(d), { route: "manga.refresh", body: { id: 5 } });
});

test("a source fetch that fails keeps the cached manga and says why", () => {
  let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode({ initialized: false }) }), config });
  d = B.reduceDetail(d, { type: "reply", reply: cloudflare, config });
  assert.equal(d.manga.title, "Berserk");
  assert.equal(B.notice(d, "/c").title, "This source sits behind Cloudflare");
  assert.equal(B.detailPayload(d), null);
});

const at = (h, m, s) => new Date(2026, 9, 6, h, m, s).getTime();

test("a refresh that ends in the same failure says when it failed again", () => {
  let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode({ initialized: false }) }), config });
  d = B.reduceDetail(d, { type: "reply", reply: fail("boom"), config, now: at(15, 0, 50) });
  assert.equal(B.notice(d, "/c").detail, "boom Press r to retry.", "the first failure is not 'again'");
  d = B.reduceDetail(B.reduceDetail(d, { type: "refresh" }), { type: "reply", reply: fail("boom"), config, now: at(15, 0, 57) });
  assert.equal(B.notice(d, "/c").detail, "boom Press r to retry. Failed again at 15:00:57.");
  d = B.reduceDetail(B.reduceDetail(d, { type: "refresh" }), { type: "reply", reply: cloudflare, config, now: at(15, 1, 3) });
  assert.doesNotMatch(B.notice(d, "/c").detail, /again/, "another failure is news of its own");
  d = B.reduceDetail(B.reduceDetail(d, { type: "refresh" }), { type: "reply", reply: ok({ manga: mangaNode({ chapters: undefined }), chapters: [] }), config, now: at(15, 2, 0) });
  d = B.reduceDetail(B.reduceDetail(d, { type: "reread" }), { type: "reply", reply: cloudflare, config, now: at(15, 3, 0) });
  assert.doesNotMatch(B.notice(d, "/c").detail, /again/, "a success in between starts over");
});

const ASURA = "6247824327199706550";
const missing = (o) => mangaNode(Object.assign({ sourceId: ASURA, source: null, initialized: false }, o));

test("a manga with a missing source shows by its id, no cover, and never fetches or looks up an extension", () => {
  const d = B.reduceDetail(B.detail(5, true), { type: "reply", reply: ok({ manga: missing() }), config });
  assert.equal(d.manga.source, "Unknown source " + ASURA);
  assert.equal(d.manga.cover, "", "the server fetches covers through the source, so it would only fail");
  assert.equal(d.state, "ok");
  assert.equal(B.detailPayload(d), null);
});

test("sourceHelp says what to do about a missing source", () => {
  const known = { missing: true, sourceName: "Asura Scans" };
  assert.equal(B.sourceHelp({ missing: false }, null), "");
  assert.match(B.sourceHelp(known, { installed: false }), /^Install the Asura Scans extension in Browse\. If .*migrate/);
  assert.match(B.sourceHelp(known, { installed: true }), /^The installed Asura Scans extension serves a different source.*Migrate/);
  assert.match(B.sourceHelp(known, null), /^No extension in your repos is named Asura Scans\. Migrate/);
  assert.match(B.sourceHelp({ missing: true, sourceName: "" }, null), /^Migrate/);
  assert.doesNotMatch(B.sourceHelp(known, null), /coming soon/);
  assert.match(B.sourceHelp(known, { installed: true }), /M\.$/, "names the key that migrates");
});

test("add to library flips inLibrary from the server's answer", () => {
  let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  const p = B.libraryPayload(d);
  assert.deepEqual(p, { route: "manga.update", body: { ids: [5], inLibrary: true } });
  d = B.reduceDetail(d, { type: "library-request" });
  assert.equal(d.busy, true);
  assert.equal(B.libraryPayload(d), null, "no double toggle while one is in flight");
  d = B.reduceDetail(d, { type: "library-reply", reply: ok({ mangas: [{ id: 5, inLibrary: true }] }) });
  assert.equal(d.manga.inLibrary, true);
  assert.equal(d.busy, false);
  assert.deepEqual(B.libraryPayload(d).body, { ids: [5], inLibrary: false });
});

test("a failed library toggle keeps the old flag and shows the error", () => {
  let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  d = B.reduceDetail(B.reduceDetail(d, { type: "library-request" }), { type: "library-reply", reply: fail("boom") });
  assert.equal(d.manga.inLibrary, false);
  assert.equal(d.libraryError, "boom");
});

const inLibrary = (categories) => B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode({ inLibrary: true, categories }) }), config });
const categoriesReply = (ids) => ok({ mangas: [{ id: 5, categories: ids }] });

test("the detail knows the manga's categories", () => {
  assert.deepEqual(inLibrary([4, 2]).manga.categories, [4, 2]);
  assert.deepEqual(B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config }).manga.categories, []);
});

test("a category toggle adds the manga to a category it is not in and removes it from one it is in", () => {
  const d = inLibrary([4]);
  assert.deepEqual(B.categoryPayload(d, 2), { route: "manga.update", body: { ids: [5], addToCategories: [2] } });
  assert.deepEqual(B.categoryPayload(d, 4), { route: "manga.update", body: { ids: [5], removeFromCategories: [4] } });
});

test("the server's answer sets the categories; one toggle at a time; a failure says why", () => {
  let d = B.reduceDetail(inLibrary([4]), { type: "library-request" });
  assert.equal(B.categoryPayload(d, 2), null, "no second toggle while one is in flight");
  d = B.reduceDetail(d, { type: "categories-reply", reply: categoriesReply([4, 2]) });
  assert.deepEqual(d.manga.categories, [4, 2]);
  assert.equal(d.busy, false);
  d = B.reduceDetail(B.reduceDetail(d, { type: "library-request" }), { type: "categories-reply", reply: fail("boom") });
  assert.deepEqual(d.manga.categories, [4, 2]);
  assert.equal(d.libraryError, "boom");
});

test("only a manga in the library goes into categories", () => {
  assert.equal(B.categoryPayload(B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config }), 2), null);
  assert.equal(B.categoryPayload(B.detail(5), 2), null, "nor one still loading");
});

test("a library change shows on the source grid without a reload", () => {
  let l = B.reduceListing(B.reduceListing(B.listing({ id: "9", name: "S" }, "popular", ""), { type: "request" }), { type: "reply", reply: page([1, 2], false), config });
  l = B.markInLibrary(l, 1, true);
  assert.deepEqual(l.items.map((m) => m.inLibrary), [true, true]);
  assert.deepEqual(B.markInLibrary(l, 2, false).items.map((m) => m.inLibrary), [true, false]);
});

test("the grid appends a page and marks a row in place; only a new listing clears it", () => {
  const first = B.reduceListing(B.reduceListing(B.listing({ id: "9", name: "S" }, "popular", ""), { type: "request" }), { type: "reply", reply: page([1, 2], true), config });
  const more = B.reduceListing(B.reduceListing(first, { type: "request" }), { type: "reply", reply: page([3, 4], false), config });
  const ids = (c) => ({ reset: c.reset, append: c.append.map((m) => m.id), marks: c.marks });
  assert.deepEqual(ids(B.gridChanges(first.items, more.items)), { reset: false, append: [3, 4], marks: [] }, "a page more");
  assert.deepEqual(ids(B.gridChanges(more.items, B.markInLibrary(more, 3, true).items)), { reset: false, append: [], marks: [[2, true]] }, "a library mark");
  assert.deepEqual(ids(B.gridChanges(more.items, more.items)), { reset: false, append: [], marks: [] }, "a request: nothing");
  const search = B.reduceListing(B.reduceListing(B.listing({ id: "9", name: "S" }, "search", "x"), { type: "request" }), { type: "reply", reply: page([5, 6], false), config });
  assert.deepEqual(ids(B.gridChanges(more.items, search.items)), { reset: true, append: [5, 6], marks: [] }, "a new search starts over");
  assert.deepEqual(ids(B.gridChanges(more.items, [])), { reset: true, append: [], marks: [] }, "a new listing empties the grid");
  assert.deepEqual(ids(B.gridChanges([], first.items)), { reset: false, append: [1, 2], marks: [] }, "the first page");
  assert.deepEqual(ids(B.gridChanges(more.items, first.items)), { reset: true, append: [1, 2], marks: [] }, "fewer items: a new listing");
});

const popular = (ids, inLib, hasNext = false) => {
  const l = B.reduceListing(B.reduceListing(B.listing({ id: "9", name: "S" }, "popular", ""), { type: "request" }), { type: "reply", reply: page(ids, hasNext), config });
  return l.items.reduce((acc, m) => B.markInLibrary(acc, m.id, inLib.includes(m.id)), l);
};
const hide = { hideInLibrary: "on" }, show = { hideInLibrary: "off" };
const idsOf = (items) => items.map((m) => m.id);

test("hide in library drops library manga and keeps the order; off brings them back in place", () => {
  const l = popular([5, 2, 9, 1, 7], [2, 7]);
  assert.deepEqual(idsOf(B.visible(l, show)), [5, 2, 9, 1, 7]);
  assert.deepEqual(idsOf(B.visible(l, hide)), [5, 9, 1]);
  assert.deepEqual(idsOf(B.visible(l, show)), [5, 2, 9, 1, 7], "the listing itself lost nothing");
  assert.deepEqual(B.visible(null, hide), [], "no listing yet");
  assert.deepEqual(B.visible(popular([], []), hide), [], "an empty listing");
});

test("a library change while the listing is open follows the hide choice", () => {
  let l = popular([1, 2, 3], []);
  l = B.markInLibrary(l, 2, true);
  assert.deepEqual(idsOf(B.visible(l, hide)), [1, 3]);
  assert.deepEqual(idsOf(B.visible(B.markInLibrary(l, 2, false), hide)), [1, 2, 3]);
});

test("the cursor follows its manga when others hide or return, and leaves one that hides", () => {
  const l = popular([1, 2, 3, 4, 5], [1, 3, 5]);
  const all = B.visible(l, show), some = B.visible(l, hide);
  assert.equal(B.follow(all, some, 3), 1, "manga 4 moves from 3 to 1");
  assert.equal(B.follow(some, all, 1), 3, "and back");
  assert.equal(B.follow(all, some, 2), 1, "hidden: the next one shown");
  assert.equal(B.follow(all, some, 4), 1, "hidden at the end: the one before");
  assert.equal(B.follow(all, [], 3), 0, "all hidden");
  assert.equal(B.follow([], all, 0), 0, "shown again from nothing");
});

test("the grid starts over when rows hide or return among the rows it shows", () => {
  const l = popular([1, 2, 3, 4], [2]);
  const c = (a, b) => { const r = B.gridChanges(a, b); return [r.reset, idsOf(r.append)]; };
  assert.deepEqual(c(B.visible(l, show), B.visible(l, hide)), [true, [1, 3, 4]]);
  assert.deepEqual(c(B.visible(l, hide), B.visible(l, show)), [true, [1, 2, 3, 4]], "the first manga is the same, the second is not");
});

test("hide in library asks for the next page while its rows do not fill the grid's height", () => {
  const ids = Array.from({ length: 40 }, (_, i) => i + 1);
  const l = popular(ids, ids.slice(5), true);
  const due = (shown, cursor = 0) => B.pageDue(l, shown, cursor, 7, 270, 700);
  assert.equal(due(B.visible(l, show)), false, "6 rows of 270 px fill 700 px");
  assert.equal(due(l.items.slice(0, 15)), false, "3 rows are 810 px");
  assert.equal(due(l.items.slice(0, 14)), true, "2 rows are 540 px");
  assert.equal(due(B.visible(l, hide)), true);
  assert.equal(due([]), true, "all hidden");
  assert.equal(due(B.visible(l, show), 30), true, "the cursor in the last two rows");
  const last = popular(ids, ids, false);
  assert.equal(B.pageDue(last, [], 0, 7, 270, 700), false, "the last page");
  assert.equal(B.pageDue(popular([], [], true), [], 0, 7, 270, 700), false, "an empty listing");
  assert.equal(B.pageDue(null, [], 0, 7, 270, 700), false);
});

test("a listing whose every manga is hidden says so; an empty one still says it is empty", () => {
  const l = popular([1, 2], [1, 2]);
  assert.match(B.notice(l, "", "", B.visible(l, hide)).title, /in your library/);
  assert.match(B.notice(l, "", "", []).detail, /hide in library/);
  assert.match(B.notice(popular([1], [1], true), "", "", []).detail, /load more/, "more pages wait");
  assert.equal(B.notice(l, "", "", B.visible(l, show)), null);
  assert.equal(B.notice(popular([], []), "", "", []).title, "No manga found");
  assert.equal(B.notice(B.reduceListing(popular([1], [1], true), { type: "request" }), "", "", []), null, "not while a page loads");
});

test("the display modes: columns follow the width in both grids, the list has one", () => {
  // 1280 px less the grid's margins, at the default 12 px font: 156 px cells.
  assert.equal(B.columns("comfortable", 1232, 12), 7);
  assert.equal(B.columns("compact", 1232, 12), 7);
  assert.equal(B.columns("list", 1232, 12), 1);
  assert.equal(B.columns("comfortable", 600, 12), 3, "a narrow window");
  for (const d of ["comfortable", "compact", "list"]) assert.equal(B.columns(d, 0, 12), 1, d + " before the view has a size");
  assert.deepEqual(B.cellSize("comfortable", 1232, 12), { width: 156, height: 270 }, "the layout from before the modes");
  assert.deepEqual(B.cellSize("compact", 1232, 12), { width: 156, height: 228 }, "no room under the cover");
  assert.deepEqual(B.cellSize("list", 1232, 12), { width: 1232, height: 48 });
});

test("the hide choice and the display mode load from global meta; a bad value reads as the default", () => {
  const P = require("./load")("Prefs.js");
  const defaults = P.defaults(B.PREFS);
  assert.equal(defaults.hideInLibrary, "off");
  assert.equal(defaults.sourceDisplay, "comfortable");
  const read = (hideValue, display) => {
    const metas = [["hideInLibrary", hideValue], ["sourceDisplay", display]].map(([key, value]) => P.savePayload(key, value).body.metas[0]);
    const v = P.read(B.PREFS, { metas }, defaults);
    return [v.hideInLibrary, v.sourceDisplay];
  };
  assert.deepEqual(read("on", "list"), ["on", "list"]);
  assert.deepEqual(read("on", "compact"), ["on", "compact"]);
  assert.deepEqual(read("maybe", "covers"), ["off", "comfortable"]);
});

test("a page reply loads the next one when the cursor is near the end and never after a page that added nothing", () => {
  const items = (n) => Array.from({ length: n }, (_, i) => ({ id: i }));
  assert.equal(B.loadAgain(items(40), items(40), true, 0, 7, true), false, "nothing added at the end");
  assert.equal(B.loadAgain(items(40), items(40), true, 0, 7, false), false, "nothing added, away from the end");
  assert.equal(B.loadAgain(items(40), items(40), false, 39, 7, true), false, "the last page");
  assert.equal(B.loadAgain(items(20), items(40), true, 0, 7, true), false, "a page added, cursor far from the end");
  assert.equal(B.loadAgain(items(20), items(40), true, 26, 7, false), true, "a page added, cursor in the last two rows");
  assert.equal(B.loadAgain([], [], true, 0, 7, true), false, "an empty listing");
});

test("sources show English and multi-language ones unless every language is asked for", () => {
  const data = { sources: [src({ id: "5", displayName: "MangaDex (EN)", lang: "en" }), src({ id: "6", displayName: "MangaDex (JA)", lang: "ja" }), src({ id: "7", displayName: "Comick", lang: "all" })] };
  assert.deepEqual(B.sources(ok(data), config, false).sources.map((x) => x.id), ["7", "5"]);
  assert.deepEqual(B.sources(ok(data), config, false, true).sources.map((x) => x.id), ["7", "5", "6"]);
});

test("a manga opened from a source shows the cache, then refreshes from the source once", () => {
  let d = B.reduceDetail(B.detail(5, true), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  assert.equal(d.manga.title, "Berserk", "the cached manga shows while the fetch runs");
  assert.deepEqual(B.detailPayload(d), { route: "manga.refresh", body: { id: 5 } });
  d = B.reduceDetail(d, { type: "reply", reply: ok({ manga: mangaNode({ status: "COMPLETED", chapters: undefined }), chapters: mangaNode().chapters }), config });
  assert.equal(d.manga.status, "Completed");
  assert.equal(B.detailPayload(d), null);
});

test("retry only restarts a failed list, so r during a load cannot skip a page", () => {
  let l = B.reduceListing(B.listing({ id: "9", name: "S" }, "popular", ""), { type: "request" });
  assert.equal(B.reduceListing(l, { type: "retry" }).state, "loading");
  l = B.reduceListing(l, { type: "reply", reply: page([1], true), config });
  assert.equal(B.reduceListing(l, { type: "retry" }), l, "a healthy list ignores retry");
});

test("a reread after reading shows the read flags from the cache, never refetching the source", () => {
  let d = B.reduceDetail(B.detail(5, true), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  d = B.reduceDetail(d, { type: "reply", reply: ok({ manga: mangaNode({ chapters: undefined }), chapters: mangaNode().chapters }), config });
  d = B.reduceDetail(d, { type: "reread" });
  assert.deepEqual(B.detailPayload(d), { route: "manga.get", body: { id: 5 } });
  const read = mangaNode().chapters.map((c) => Object.assign({}, c, { isRead: true }));
  d = B.reduceDetail(d, { type: "reply", reply: ok({ manga: mangaNode({ chapters: read }) }), config });
  assert.deepEqual(d.chapters.map((c) => c.read), [true, true]);
  assert.equal(d.state, "ok");
  assert.equal(B.detailPayload(d), null);
});

test("a manga reads as a long strip by its genre tags or a webtoon source", () => {
  const strip = (o) => B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode(o) }), config }).manga.longStrip;
  assert.equal(strip(), false);
  for (const g of ["Long Strip", "Webtoon", "manhwa", "Manhua"]) assert.equal(strip({ genre: ["Action", g] }), true, g);
  assert.equal(strip({ genre: ["Web Comic", "Korean", "Full Color"] }), false, "language, color and web publication say nothing about the layout");
  assert.equal(strip({ genre: ["Romance"], source: { displayName: "Webtoons.com (EN)" } }), true);
});

test("a manga's own reading mode comes from its miharchy.readingMode meta", () => {
  const mode = (meta) => B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode({ meta }) }), config }).manga.readingMode;
  assert.equal(mode(undefined), "");
  assert.equal(mode([{ key: "other", value: "x" }, { key: "miharchy.readingMode", value: "webtoon" }]), "webtoon");
});

test("a chapter knows whether it is downloaded, and a delete reply updates it", () => {
  let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  assert.deepEqual(d.chapters.map((c) => c.downloaded), [false, true]);
  d = B.reduceDetail(d, { type: "downloads-reply", reply: ok({ state: "STOPPED", queue: [], chapters: [{ id: 11, isDownloaded: false }] }) });
  assert.deepEqual(d.chapters.map((c) => c.downloaded), [false, false]);
  const failed = B.reduceDetail(d, { type: "downloads-reply", reply: fail("Timed out") });
  assert.equal(failed.libraryError, "Timed out");
  assert.deepEqual(failed.chapters, d.chapters);
  const queued = B.reduceDetail(d, { type: "downloads-reply", reply: ok({ state: "STARTED", queue: [] }) });
  assert.deepEqual(queued.chapters, d.chapters, "a reply without deletes changes no chapter");
});

test("a failed mark read shows its error, and the next one clears it", () => {
  const d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  const failed = B.reduceDetail(d, { type: "mark-reply", reply: fail("Timed out") });
  assert.equal(failed.libraryError, "Timed out");
  assert.equal(B.reduceDetail(failed, { type: "mark-reply", reply: ok({}) }).libraryError, "");
});

test("a manga whose title is inside a library manga's title, ignoring case, is a possible duplicate, as Mihon's", () => {
  const library = [
    { id: 1, title: "Solo Leveling" },
    { id: 2, title: "Solo Leveling: Ragnarok" },
    { id: 3, title: "One Piece" },
    { id: 4, title: "solo leveling" }
  ];
  assert.deepEqual(B.duplicates(library, { id: 9, title: "SOLO LEVELING" }).map((m) => m.id), [1, 2, 4]);
  assert.deepEqual(B.duplicates(library, { id: 1, title: "Solo Leveling" }).map((m) => m.id), [2, 4], "never the manga itself");
  assert.deepEqual(B.duplicates(library, { id: 9, title: "Leveling Solo" }), []);
  assert.deepEqual(B.duplicates(library, { id: 9, title: "  " }), [], "a blank title matches nothing");
});

test("notesMarkdown keeps Markdown but loads no image, no raw HTML and no link", () => {
  const n = B.notesMarkdown;
  assert.equal(n("**bold** and [a link](https://x.org)"), "**bold** and &#91;a link](https&#58;//x.org)");
  assert.equal(n("![cover](http://x.org/a.png)"), "&#33;&#91;cover](http&#58;//x.org/a.png)");
  assert.equal(n("![ref][1]\n\n[1]: x.png"), "&#33;&#91;ref]&#91;1]\n\n&#91;1]: x.png");
  assert.equal(n("\\![escaped](u)"), "\\&#33;&#91;escaped](u)");
  assert.equal(n("<img src=x> <b>x</b>"), "&lt;img src=x> &lt;b>x&lt;/b>");
  assert.equal(n("mail a@x.org, see WWW.x.org"), "mail a&#64;x.org, see WWW&#46;x.org");
  assert.equal(n("Wow! 10:30"), "Wow! 10:30");
  assert.equal(n(""), "");
});

test("a time's day is its local date, over days the clock changes and zones off the hour", () => {
  const naive = (t) => { const d = new Date(t); return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0"); };
  const zone = process.env.TZ;
  try {
    for (const [tz, from, to] of [["America/New_York", Date.UTC(2026, 2, 7), Date.UTC(2026, 2, 10)], ["America/New_York", Date.UTC(2026, 10, 1), Date.UTC(2026, 10, 3)], ["Asia/Kolkata", Date.UTC(2026, 5, 1), Date.UTC(2026, 5, 3)], ["Pacific/Auckland", Date.UTC(2026, 8, 26), Date.UTC(2026, 8, 29)]]) {
      process.env.TZ = tz;
      const fresh = require("./load")("Browse.js");
      const times = [];
      for (let t = from; t < to; t += 7 * 60000) times.push(t);
      // A shuffled order too: the days a list met first must not decide a later time's.
      const order = times.map((t, i) => [(i * 7919) % times.length, t]).sort((a, b) => a[0] - b[0]).map((p) => p[1]);
      for (const t of [...times, ...order]) assert.equal(fresh.day(t), naive(t), tz + " " + new Date(t).toISOString());
    }
    assert.equal(require("./load")("Browse.js").day(0), "", "no time, no day");
  } finally {
    if (zone === undefined) delete process.env.TZ; else process.env.TZ = zone;
  }
});

test("a custom cover (#437): e sends a typed path, E resets, and the new cover URL reaches the detail and the grid", () => {
  let d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode({ thumbnailUrl: "/api/cover/5" }) }), config });
  assert.deepEqual(B.setCoverPayload(d, " ~/Pictures/c.png ", "/home/u"), { payload: { route: "manga.setCover", body: { id: 5, path: "/home/u/Pictures/c.png" } } });
  assert.deepEqual(B.setCoverPayload(d, "/tmp/c.png", "/home/u").payload.body.path, "/tmp/c.png");
  for (const t of ["", "c.png", "~user/c.png"]) assert.ok(B.setCoverPayload(d, t, "/home/u").error, t);
  assert.deepEqual(B.resetCoverPayload(d), { route: "manga.resetCover", body: { id: 5 } });
  // The reread after the set carries core's new URL: a new URL in every size, so no image cache shows the old cover.
  const before = d.manga.cover;
  d = B.reduceDetail(B.reduceDetail(d, { type: "reread" }), { type: "reply", reply: ok({ manga: mangaNode({ thumbnailUrl: "/api/cover/5?v=1700000000123456789" }) }), config });
  assert.equal(d.manga.cover, config.url + "/api/cover/5?v=1700000000123456789");
  assert.notEqual(M.coverAt(d.manga.cover, 300, 1), M.coverAt(before, 300, 1));
  assert.equal(M.coverAt(d.manga.cover, 300, 1), config.url + "/api/cover/5/512?v=1700000000123456789");
  // The library grid takes the new grid file by its path, which core names anew for each cover.
  const lib = M.reduce(M.initial(), { type: "response", config, reply: ok({ mangas: [{ id: 5, title: "B", source: { displayName: "S" }, sourceId: "1", thumbnailUrl: "/api/cover/5?v=9", coverFile: "/d/covers/5-custom9-w512", categories: [] }], categories: [] }) });
  assert.equal(lib.manga[0].cover, config.url + "/api/cover/5?v=9");
  assert.equal(M.coverAt(lib.manga[0].cover, 150, 1, lib.manga[0].coverFile), "file:///d/covers/5-custom9-w512");
});

test("the detail shows the release period only with the setting on, and the interval field takes 0 to 28 days (#440)", () => {
  const next = new Date(2026, 11, 14, 0, 0).getTime();
  const d = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode({ inLibrary: true, fetchInterval: -3, nextUpdate: next }) }), config });
  assert.deepEqual([d.manga.fetchInterval, d.manga.nextUpdate], [-3, next]);
  assert.equal(B.releaseLabel(d.manga, true), "Next update expected 2026-12-14   every 3 days, set by you");
  assert.equal(B.releaseLabel({ ...d.manga, fetchInterval: 7 }, true), "Next update expected 2026-12-14   every 7 days");
  assert.equal(B.releaseLabel({ ...d.manga, fetchInterval: 0, nextUpdate: 0 }, true), "No next update yet   automatic");
  assert.equal(B.releaseLabel(d.manga, false), "", "the setting off");
  assert.equal(B.releaseLabel({ ...d.manga, inLibrary: false }, true), "", "outside the library no update runs");
  const bare = B.reduceDetail(B.detail(5), { type: "reply", reply: ok({ manga: mangaNode() }), config });
  assert.deepEqual([bare.manga.fetchInterval, bare.manga.nextUpdate], [0, 0]);

  assert.equal(B.releaseOn([]), true, "on with no meta, as core reads it");
  assert.equal(B.releaseOn([{ key: B.RELEASE_META, value: "false" }]), false);
  assert.deepEqual(B.intervalPayload(d, " 5 ").payload, { route: "manga.update", body: { ids: [5], fetchInterval: 5 } });
  assert.deepEqual(B.intervalPayload(d, "0").payload.body.fetchInterval, 0);
  for (const bad of ["29", "-1", "", "two", "1.5"]) assert.ok(B.intervalPayload(d, bad).error, bad);
});

test("related titles are asked only once the detail has loaded, and only once", () => {
  let d = B.detail(5, true);
  let r = B.related(5);
  assert.equal(B.relatedPayload(r, d), null, "nothing before the detail");
  d = B.reduceDetail(d, { type: "reply", reply: ok({ manga: mangaNode() }), config });
  assert.equal(d.step, "fetch");
  assert.equal(B.relatedPayload(r, d), null, "nothing while the source fetch is due");
  d = B.reduceDetail(d, { type: "reply", reply: ok({ manga: mangaNode(), chapters: mangaNode().chapters }), config });
  assert.deepEqual(B.relatedPayload(r, d), { route: "manga.related", body: { id: 5 } });
  r = B.reduceRelated(r, { type: "request" });
  assert.equal(B.relatedPayload(r, d), null, "asked once");
  assert.equal(B.relatedPayload(B.related(6), d), null, "never for another manga");
  const failed = B.reduceDetail(B.detail(5), { type: "reply", reply: fail("down"), config });
  assert.equal(B.relatedPayload(B.related(5), failed), null, "nothing for a detail that failed");
});

test("the Related row hides for an unsupported source and an empty reply", () => {
  const asked = B.reduceRelated(B.related(5), { type: "request" });
  for (const data of [{ supported: false }, { supported: true, mangas: [] }]) {
    const r = B.reduceRelated(asked, { type: "reply", reply: ok(data), config });
    assert.equal(r.state, "hidden", JSON.stringify(data));
    assert.deepEqual(r.items, []);
    assert.equal(B.relatedLine(r), "");
  }
  assert.equal(B.relatedLine(asked), "", "no line while loading");
});

test("the Related row shows the titles as a listing's, opening by id", () => {
  const asked = B.reduceRelated(B.related(5), { type: "request" });
  const r = B.reduceRelated(asked, { type: "reply", reply: ok({ supported: true, mangas: [
    { id: 8, title: "Vagabond", thumbnailUrl: "/api/cover/8", inLibrary: true },
    { id: 9, title: "Kingdom", thumbnailUrl: null, inLibrary: false }
  ] }), config });
  assert.equal(r.state, "ok");
  assert.deepEqual(r.items, [
    { id: 8, title: "Vagabond", cover: "http://127.0.0.1:4591/api/cover/8", inLibrary: true },
    { id: 9, title: "Kingdom", cover: "", inLibrary: false }
  ]);
  assert.equal(B.relatedLine(r), "");
});

test("a failed Related request leaves one short line, and r asks again", () => {
  const asked = B.reduceRelated(B.related(5), { type: "request" });
  const r = B.reduceRelated(asked, { type: "reply", reply: cloudflare, config });
  assert.equal(r.state, "error");
  assert.deepEqual(r.items, []);
  assert.equal(B.relatedLine(r), "Related titles did not load (cloudflare).");
  assert.equal(B.reduceRelated(r, { type: "retry" }).state, "idle");
  const shown = B.reduceRelated(asked, { type: "reply", reply: ok({ supported: true, mangas: [{ id: 8, title: "V" }] }), config });
  assert.equal(B.reduceRelated(shown, { type: "retry" }), shown, "a shown row stays");
});
