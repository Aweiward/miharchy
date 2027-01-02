const { test } = require("node:test");
const assert = require("node:assert/strict");
const Mi = require("./load")("Migrate.js");
const B = require("./load")("Browse.js");
const M = require("./load")("Model.js");

const ok = (data) => M.coreReply(200, JSON.stringify(data));
let nextId = 1;
const ch = (chapterNumber, o) => Object.assign({ id: nextId++, chapterNumber, isRead: false, isBookmarked: false, isDownloaded: false }, o);
const ids = (list) => list.map((c) => c.id);

test("every target chapter up to the highest read number is read, as in Mihon, even one the old source lacked", () => {
  const old = [ch(1, { isRead: true }), ch(2, { isRead: true }), ch(4, { isRead: true }), ch(5)];
  const target = [ch(1), ch(2), ch(3), ch(4), ch(5)];
  assert.deepEqual(Mi.plan(old, target).read, ids(target.slice(0, 4)));
});

test("decimal chapters match by number: 10.5 read reads 10.5 and below, not 11", () => {
  const old = [ch(10), ch(10.5, { isRead: true }), ch(11)];
  const target = [ch(10), ch(10.5), ch(11)];
  assert.deepEqual(Mi.plan(old, target).read, ids(target.slice(0, 2)));
});

test("a decimal an older restore stored a little off is the same chapter as its exact number", () => {
  const numbers = [10.1, 10.2, 1024.06, 2048.1];
  const old = numbers.map((n) => ch(Math.fround(n), { isRead: true, isBookmarked: true }));
  const target = [...numbers, 2048.2].map((n) => ch(n));
  assert.deepEqual(Mi.plan(old, target), { read: ids(target.slice(0, 4)), bookmark: ids(target.slice(0, 4)) });
  assert.deepEqual(Mi.plan([ch(Math.fround(10.2), { isRead: true })], [ch(10.1), ch(10.2), ch(10.3)]).read.length, 2);
});

test("a bookmark moves to the target chapter with the same number, and only there", () => {
  const old = [ch(3, { isBookmarked: true }), ch(7.5, { isBookmarked: true }), ch(9, { isBookmarked: true })];
  const target = [ch(3), ch(7), ch(7.5), ch(8)];
  assert.deepEqual(Mi.plan(old, target).bookmark, [target[0].id, target[2].id], "9 is missing on the target, so its bookmark has nowhere to go");
});

test("scanlator variants share a number: any bookmarked variant bookmarks every target chapter with it", () => {
  const old = [ch(5, { scanlator: "A" }), ch(5, { scanlator: "B", isBookmarked: true, isRead: true })];
  const target = [ch(5, { scanlator: "C" }), ch(5, { scanlator: "D" })];
  const p = Mi.plan(old, target);
  assert.deepEqual(p.bookmark, ids(target));
  assert.deepEqual(p.read, ids(target));
});

test("unknown numbers (-1) neither set the highest read nor take read state", () => {
  const old = [ch(-1, { isRead: true, isBookmarked: true }), ch(2, { isRead: true })];
  const target = [ch(-1), ch(1), ch(2), ch(3)];
  const p = Mi.plan(old, target);
  assert.deepEqual(p.read, [target[1].id, target[2].id]);
  assert.deepEqual(p.bookmark, []);
});

test("nothing read on the old manga reads nothing; what the target already has is left alone", () => {
  assert.deepEqual(Mi.plan([ch(1), ch(2)], [ch(1), ch(2)]), { read: [], bookmark: [] });
  const target = [ch(1, { isRead: true, isBookmarked: true }), ch(2)];
  assert.deepEqual(Mi.plan([ch(1, { isRead: true, isBookmarked: true }), ch(2, { isRead: true })], target), { read: [target[1].id], bookmark: [] });
});

test("a merge keeps the higher read state on both sides: the kept copy's own read chapters never go down", () => {
  const other = [ch(1, { isRead: true }), ch(2, { isRead: true }), ch(3, { isRead: true }), ch(4), ch(5)];
  const ahead = [ch(1), ch(2), ch(3), ch(4), ch(5, { isRead: true })];
  assert.deepEqual(Mi.plan(other, ahead).read, ids(ahead.slice(0, 3)), "the other copy's 1 to 3 are added; the kept copy's 5 is not touched");
  const behind = [ch(1, { isRead: true }), ch(2), ch(3), ch(4), ch(5)];
  assert.deepEqual(Mi.plan(other, behind).read, ids(behind.slice(1, 3)), "a kept copy behind the other catches up to 3");
});

test("the preview counts what core's manga.migrate writes: the chapters of MigrateTest.kt", () => {
  const old = [ch(1, { isRead: true }), ch(2, { isRead: true }), ch(2.5, { isRead: true }), ch(3, { isBookmarked: true }), ch(-1, { isRead: true, isBookmarked: true })];
  const counts = (target) => { const p = Mi.plan(old, target); return [p.read.length, p.bookmark.length]; };
  assert.deepEqual(counts([ch(1), ch(2), ch(3), ch(3), ch(4), ch(-1)]), [2, 2]);
  const has = { isRead: true, isBookmarked: true };
  assert.deepEqual(counts([ch(1), ch(2), ch(3, has), ch(3, has), ch(4, has), ch(-1)]), [2, 0], "a merge");
});

test("a target already in the library merges whatever the entry path; a new target does not", () => {
  const kept = { id: 40, title: "E", inLibrary: true };
  assert.equal(Mi.mergeInto(kept), kept);
  assert.equal(Mi.mergeInto({ id: 40, title: "E", inLibrary: false }), null);
});

test("a merge's tracks: the other copy's fill only the trackers the kept copy lacks; plain Migrate takes every track", () => {
  const track = (id, name) => ({ id, trackerId: id, tracker: { name } });
  const old = { id: 7, trackRecords: { nodes: [track(11, "AniList"), track(12, "MyAnimeList")] } };
  const kept = { meta: [], trackRecords: { nodes: [{ tracker: { name: "AniList" } }] } };
  assert.deepEqual(Mi.trackRecords(old), [{ id: 11, tracker: "AniList" }, { id: 12, tracker: "MyAnimeList" }]);
  assert.deepEqual(Mi.movingTracks(old, kept), [{ id: 12, tracker: "MyAnimeList" }]);
  assert.deepEqual(Mi.movingTracks(old, null).map((t) => t.id), [11, 12]);
  assert.deepEqual(Mi.trackRecords({ id: 7 }), [], "a manga read before tracks were asked for has none");
});

test("deleting downloads names the downloaded chapters", () => {
  const old = { id: 7, chapters: { nodes: [ch(1, { isDownloaded: true }), ch(2), ch(3, { isDownloaded: true })] } };
  assert.deepEqual(Mi.downloaded(old), ids(old.chapters.nodes.filter((c) => c.isDownloaded)));
});

test("similarity is Mihon's normalized Levenshtein: 1 for equal titles, lower as they differ", () => {
  assert.equal(Mi.similarity("Berserk", "Berserk"), 1);
  assert.equal(Mi.similarity("", ""), 1);
  assert.equal(Mi.similarity("abcd", "abxd"), 0.75);
});

const defaults = Object.fromEntries(Mi.PREFS.map((p) => [p.key, p.default]));
const prefs = (o) => Object.assign({}, defaults, o);
const entry = (id, o) => Object.assign({ id, title: "Manga " + id, sourceId: "1", sourceName: "Asura Scans (EN)", missing: false, latest: 10 }, o);
const src = (id, o) => Object.assign({ id, name: "Source " + id + " (EN)", lang: "en" }, o);
const match = (o) => Object.assign({ id: 100, title: "Match", source: src("7"), inLibrary: false, count: 12, latest: 12, more: 0 }, o);
const problem = (id, kind) => ({ source: src(id), reply: { state: "error", kind, message: "" } });

test("every remembered flag is on at first; a toggle turns only its own around", () => {
  assert.deepEqual(Mi.flags(defaults), { chapters: true, categories: true, cover: true, notes: true, deleteDownloads: true });
  const off = Mi.toggled(defaults, "notes");
  const next = prefs({ [off.key]: off.value });
  assert.deepEqual(Mi.flags(next), { chapters: true, categories: true, cover: true, notes: false, deleteDownloads: true });
  const on = Mi.toggled(next, "notes");
  assert.deepEqual(Mi.flags(prefs({ [on.key]: on.value })), Mi.flags(defaults));
  assert.deepEqual(Mi.toggled(defaults, "migrationDeepSearch"), { key: "migrationDeepSearch", value: "on" });
  assert.equal(Mi.flagText(next), "Chapters, Categories, Custom cover · Delete downloads");
  assert.equal(Mi.flagText(prefs({ migrationFlags: "[]" })), "No data");
});

test("the source list: a source that is gone comes first in every order, then by name or by count", () => {
  const library = [entry(1), entry(2), entry(3, { sourceId: "2", sourceName: "Weeb Central (EN)" }), entry(4, { sourceId: "9", sourceName: "", missing: true })];
  const order = (sort) => Mi.librarySources(library, "", sort).map((s) => s.id);
  assert.deepEqual(order("name-asc"), ["9", "1", "2"]);
  assert.deepEqual(order("name-desc"), ["9", "2", "1"]);
  assert.deepEqual(order("count-asc"), ["9", "2", "1"]);
  assert.deepEqual(order("count-desc"), ["9", "1", "2"]);
  const [gone, asura] = Mi.librarySources(library, "", "name-asc");
  assert.deepEqual([gone.name, gone.missing, gone.manga.length], ["Unknown source", true, 1]);
  assert.deepEqual([asura.name, asura.lang, asura.missing, asura.manga.length], ["Asura Scans", "EN", false, 2]);
  assert.deepEqual(Mi.librarySources(library, " WEEB ", "name-asc").map((s) => s.id), ["2"]);
  const [local] = Mi.librarySources([entry(5, { sourceId: "0", sourceName: "Local source" })], "", "name-asc");
  assert.deepEqual([local.name, local.lang], ["Local source", "OTHER"]);
});

test("a source's label gives its name and its language, the local source's too", () => {
  const parts = (label) => { const p = Mi.nameParts(label); return [p.name, p.lang]; };
  assert.deepEqual(parts("Asura Scans (EN)"), ["Asura Scans", "EN"]);
  assert.deepEqual(parts("MangaDex (PT-BR)"), ["MangaDex", "PT-BR"]);
  assert.deepEqual(parts("Local source (OTHER)"), ["Local source", "OTHER"]);
  assert.deepEqual(parts("Komga (Library)"), ["Komga (Library)", ""]);
});

test("a source that is gone takes the name the last sync or restore left for it", () => {
  const library = [entry(1), entry(4, { sourceId: "9", sourceName: "", missing: true })];
  const reply = ok({ metas: [{ key: M.SOURCE_NAMES_META, value: JSON.stringify({ 9: "OldScanHub", 1: "Wrong" }) }] });
  assert.deepEqual(Mi.withNames(library, reply).map((m) => m.sourceName), ["Asura Scans (EN)", "OldScanHub"]);
});

const browse = { enabledLanguages: '["en"]', pinnedSources: '["3","2"]', disabledSources: '["4"]' };
const installed = [src("0"), src("1"), src("2"), src("3"), src("4"), src("5", { lang: "fr" })];

test("manga go to an enabled language's sources, not the local one nor the one all of them come from", () => {
  assert.deepEqual(Mi.targetSources(installed, browse, [entry(1), entry(2)]).map((s) => s.id), ["2", "3", "4"]);
  assert.deepEqual(Mi.targetSources(installed, browse, [entry(1), entry(2, { sourceId: "2" })]).map((s) => s.id), ["1", "2", "3", "4"], "a mixed selection may use each other's sources");
});

test("the targets start as the saved ones, else the pinned, else every enabled one", () => {
  const can = Mi.targetSources(installed, browse, [entry(1)]);
  assert.deepEqual(Mi.firstTargets('["4","2"]', can, browse), ["4", "2"]);
  assert.deepEqual(Mi.firstTargets('["1","77"]', can, browse), ["3", "2"], "no saved one can take this manga");
  assert.deepEqual(Mi.firstTargets("[]", can, Object.assign({}, browse, { pinnedSources: "[]" })), ["2", "3"]);
  assert.deepEqual(Mi.preset("all", can, browse), ["2", "3", "4"]);
  assert.deepEqual(Mi.preset("none", can, browse), []);
  assert.equal(Mi.isPreset("pinned", ["2", "3"], can, browse), true);
  assert.equal(Mi.isPreset("pinned", ["2"], can, browse), false);
});

test("saving the targets keeps a saved source this run could not offer", () => {
  const can = [src("2"), src("3")];
  assert.deepEqual(JSON.parse(Mi.savedTargets(["3"], '["1","2","3"]', can)), ["3", "1"], "1 is this run's own source; 2 was taken out");
});

test("a source that is gone suggests the installed one with its name first, which is not saved while it stays there", () => {
  const gone = [entry(1, { sourceId: "9", sourceName: "Asura Scans (EN)", missing: true }), entry(2, { sourceId: "9", sourceName: "Asura Scans (EN)", missing: true })];
  const can = [src("2"), src("3", { name: "AsuraScans (ES)" }), src("4", { name: "AsuraScans (EN)" })];
  const s = Mi.suggestion(["2", "3"], can, gone);
  assert.deepEqual(s, { id: "4", at: -1 }, "its own language before another");
  assert.deepEqual(Mi.suggested(["2", "3"], s), ["4", "2", "3"]);
  assert.deepEqual(Mi.unsuggested(["4", "2", "3"], s), ["2", "3"]);
  // A saved one further down comes first for this run, and keeps its place in the saved list.
  const saved = Mi.suggestion(["2", "3", "4"], can, gone);
  assert.deepEqual(Mi.suggested(["2", "3", "4"], saved), ["4", "2", "3"]);
  assert.deepEqual(Mi.unsuggested(["4", "2", "3"], saved), ["2", "3", "4"]);
  assert.equal(Mi.suggestion(["4", "2"], can, gone), null, "it is first already");
  assert.equal(Mi.suggestion(["2"], can, gone.map((m) => ({ ...m, missing: false }))), null);
  assert.equal(Mi.suggestion(["2"], can, [gone[0], entry(3)]), null, "manga of several sources");
  assert.equal(Mi.suggestion(["2"], can, gone.map((m) => ({ ...m, sourceName: "" }))), null, "a name nobody knows");
  assert.deepEqual(Mi.suggested(["2"], null), ["2"]);
  assert.deepEqual(Mi.unsuggested(["2"], null), ["2"]);
});

test("a target moves to its new place; one pushed past an end stays", () => {
  assert.deepEqual(Mi.moved(["a", "b", "c"], 2, 0), ["c", "a", "b"]);
  assert.deepEqual(Mi.moved(["a", "b", "c"], 0, -1), ["a", "b", "c"]);
  assert.deepEqual(Mi.moved(["a", "b", "c"], 2, 3), ["a", "b", "c"]);
});

test("With results hides the sources with none, but not one that waits for a human check", () => {
  const search = { query: "q", groups: [{ state: "ok", items: [1] }, { state: "ok", items: [] }, { state: "error", kind: "verification", items: [] }, { state: "error", kind: "source", items: [] }] };
  assert.deepEqual(Mi.searchShown(search, true).groups, [search.groups[0], search.groups[2]]);
  assert.equal(Mi.searchShown(search, false), search);
});

test("the chapter count against the old manga's", () => {
  assert.deepEqual([Mi.delta(10, 12), Mi.delta(10, 7), Mi.delta(10, 10)].map((d) => d.text), ["+2 ch", "3 fewer", "Same chapter count"]);
  assert.equal(Mi.latestText(10.5), "Latest Ch. 10.5");
  assert.equal(Mi.latestText(-1), "");
});

const review = () => Mi.rows([entry(1), entry(2), entry(3)], [src("1"), src("7"), src("8")]);
const end = (list, id, o) => Mi.change(list, id, Mi.found(Mi.rowOf(list, id), Mi.outcome(o.match, o.problems || [])));

test("a row waits for its search on every target but its own source, one manga at a time", () => {
  let list = review();
  assert.deepEqual(list[0].sources.map((s) => s.id), ["7", "8"]);
  assert.equal(Mi.nextRow(list).id, 1);
  list = end(list, 1, { match: match() });
  assert.equal(list[0].state, "matched");
  assert.equal(Mi.nextRow(list).id, 2);
  list = end(end(list, 2, { problems: [problem("7", "verification")] }), 3, {});
  assert.deepEqual(list.map((r) => r.state), ["matched", "blocked", "none"]);
  assert.equal(Mi.nextRow(list), null);
  assert.equal(Mi.countText(list), "1 matched · 1 needs check · 1 unmatched");
});

test("a skipped row stays in place, is not searched or migrated, and comes back as it was", () => {
  let list = end(review(), 1, { match: match() });
  list = Mi.skip(list, 1);
  assert.deepEqual(list.map((r) => r.id), [1, 2, 3]);
  assert.deepEqual(Mi.ready(list), []);
  list = Mi.skip(list, 1);
  assert.deepEqual(Mi.ready(list).map((r) => r.id), [1]);
  list = Mi.skip(Mi.change(list, 2, { state: "searching" }), 2);
  assert.equal(Mi.nextRow(list).id, 3, "a skipped search is over");
  assert.equal(Mi.nextRow(Mi.skip(list, 2)).id, 2, "taken back, it starts again");
});

test("a retry searches only the sources that had a problem, and keeps the others' problems", () => {
  let list = end(review(), 2, { problems: [problem("7", "verification"), problem("8", "source")] });
  const all = Mi.rowOf(Mi.again(list), 2);
  assert.deepEqual([all.state, all.retry.map((s) => s.id), all.problems], ["waiting", ["7", "8"], []]);
  const one = Mi.again(list, "7");
  assert.deepEqual(Mi.rowOf(one, 2).retry.map((s) => s.id), ["7"]);
  const still = Mi.rowOf(end(one, 2, {}), 2);
  assert.deepEqual([still.state, still.problems.map((p) => p.source.id)], ["failed", ["8"]], "nothing on 7 leaves 8's failure");
  assert.equal(Mi.again(list, "99")[1], list[1]);
});

test("one search in the open unlocks its source for every row it blocked; a check not passed unlocks none", () => {
  const blocked = [problem("7", "verification")];
  const list = end(end(end(review(), 1, { problems: blocked }), 2, { problems: blocked.concat(problem("8", "source")) }), 3, { problems: [problem("8", "verification")] });
  const source = src("7");
  const passed = Mi.verified(list, 1, source, { match: match() });
  assert.deepEqual(passed.map((r) => r.state), ["matched", "waiting", "blocked"]);
  assert.deepEqual(passed[1].retry.map((s) => s.id), ["7"], "only the unlocked source is searched again");
  assert.deepEqual(Mi.verified(list, 1, source, {}).map((r) => r.state), ["none", "waiting", "blocked"], "the source answers, without the manga");
  const not = Mi.verified(list, 1, source, { problem: blocked[0] });
  assert.deepEqual(not.map((r) => r.state), ["blocked", "blocked", "blocked"]);
  assert.equal(not[0].problems.length, 1);
});

test("the hide switches drop rows with no match or no newer chapter, never the user's own match", () => {
  let list = end(end(review(), 1, { match: match({ latest: 10 }) }), 2, {});
  const both = prefs({ migrationHideUnmatched: "on", migrationHideWithoutUpdates: "on" });
  assert.deepEqual(Mi.listed(list, defaults).length, 3);
  assert.deepEqual(Mi.listed(list, both).map((r) => r.id), [3]);
  list = Mi.change(list, 1, { manual: true });
  assert.deepEqual(Mi.listed(list, both).map((r) => r.id), [1, 3]);
});

test("the tabs: matched rows, and the ones that need the user", () => {
  const list = Mi.skip(end(end(end(review(), 1, { match: match() }), 2, {}), 3, { problems: [problem("7", "source")] }), 3);
  const ids = (f) => Mi.filtered(list, f).map((r) => r.id);
  assert.deepEqual([ids("all"), ids("matched"), ids("attention")], [[1, 2, 3], [1], [2]]);
});

test("a migration's reply becomes the row's outcome; a failed one says the old manga stays", () => {
  const data = (o) => ok(Object.assign({ merged: false, readCount: 2, bookmarkCount: 1, chapterCount: 12, deletedDownloadCount: 3, warning: null }, o));
  const moved = Mi.migrated(data(), true, "");
  assert.deepEqual([moved.state, moved.detail, moved.deleted], ["migrated", "2 of 12 chapters marked read · 1 bookmark · 3 old downloads deleted", 3]);
  assert.equal(Mi.migrated(data(), false, "").state, "copied");
  assert.equal(Mi.migrated(data({ merged: true }), true, "").state, "merged");
  assert.equal(Mi.migrated(data({ warning: "One download stays." }), true, "").warning, true);
  const failed = Mi.migrated(M.coreReply(500, JSON.stringify({ error: { kind: "internal", message: "x" } })), true, "It broke.");
  assert.deepEqual([failed.state, failed.detail], ["failed", "It broke. The old manga stays in the library."]);
});

test("the outcome counts every row once, and names what to do about it", () => {
  const list = Mi.rows([1, 2, 3, 4, 5, 6].map((id) => entry(id)), [src("7")]);
  const done = (list, id, state) => Mi.change(list, id, { state: "matched", match: match(), result: { state, warning: false, detail: "", deleted: 0 } });
  let out = done(done(done(list, 1, "migrated"), 2, "merged"), 3, "failed");
  out = Mi.skip(end(end(out, 4, { problems: [problem("7", "verification")] }), 5, {}), 6);
  assert.deepEqual(Mi.tally(out), { migrated: 1, merged: 1, copied: 0, skipped: 2, failed: 2 });
  assert.deepEqual(out.map((r) => Mi.summary(r).action), ["open", "open", "retry", "verify", "manual", "manual"]);
  assert.equal(Mi.summary(out[3]).detail, "Source 7 needs a human check. The old manga stays in the library.");
  const again = Mi.reopened(out);
  assert.deepEqual(again.map((r) => r.state), ["matched", "matched", "matched", "waiting", "none", "waiting"]);
  assert.deepEqual(Mi.ready(again).map((r) => r.id), [3], "what migrated does not migrate twice");
});

test("back to verify one source: the rows it blocked wait for the check, and every other failure starts again", () => {
  let list = Mi.rows([1, 2, 3, 4].map((id) => entry(id)), [src("7"), src("8")]);
  list = end(end(end(list, 1, { problems: [problem("7", "verification")] }), 2, { problems: [problem("7", "verification"), problem("8", "source")] }), 3, { problems: [problem("8", "verification")] });
  list = end(list, 4, { problems: [problem("7", "source")] });
  const back = Mi.reopened(list, "7");
  assert.deepEqual(back.map((r) => r.state), ["blocked", "blocked", "waiting", "waiting"]);
  assert.deepEqual(Mi.verified(back, 1, src("7"), { match: match() }).map((r) => r.state), ["matched", "waiting", "waiting", "waiting"]);
});

const job = (o) => Object.assign({
  old: { hasCustomCover: true, categories: { nodes: [{ id: 2 }] }, meta: [{ key: B.NOTES_META, value: "Ask  Ana" }], chapters: { nodes: [ch(1, { isDownloaded: true })] }, trackRecords: { nodes: [{ id: 1, tracker: { name: "AniList" } }, { id: 2, tracker: { name: "Kitsu" } }] } },
  target: { inLibrary: false, meta: [], trackRecords: { nodes: [] } },
  chapters: [ch(1), ch(2)], plan: { read: [1], bookmark: [] }
}, o);

test("the options list only what the old manga has, each on its own key", () => {
  const rows = Mi.dataRows(job(), [{ id: 1, name: "Action" }, { id: 2, name: "Reading" }], "Asura Scans (EN)");
  assert.deepEqual(rows.map((r) => [r.n, r.key]), [[1, "chapters"], [2, "categories"], [3, "cover"], [4, "notes"], [5, "deleteDownloads"]]);
  assert.equal(rows[0].detail, "Marks 1 of 2 target chapters read and 0 bookmarked; keeps fetch dates");
  assert.equal(rows[1].detail, "Reading");
  assert.match(rows[3].detail, /Ask Ana/);
  assert.equal(rows[4].detail, "Removes 1 downloaded chapter from Asura Scans after migration");
  const bare = job();
  Object.assign(bare.old, { hasCustomCover: false, meta: [], chapters: { nodes: [ch(1)] } });
  assert.deepEqual(Mi.dataRows(bare, []).map((r) => [r.n, r.key]), [[1, "chapters"], [2, "categories"]]);
});

test("the dialog names the tracks that carry over; a merge only those the target lacks", () => {
  assert.match(Mi.carriesText(job()), /^Tracks \(AniList, Kitsu\), reading mode/);
  const merge = job({ target: { inLibrary: true, hasCustomCover: true, meta: [{ key: B.NOTES_META, value: "Mine" }], trackRecords: { nodes: [{ id: 9, tracker: { name: "AniList" } }] } } });
  assert.match(Mi.carriesText(merge), /with the tracks on Kitsu\.$/);
  const rows = Mi.dataRows(merge, [{ id: 2, name: "Reading" }]);
  assert.equal(rows[1].detail, "Keeps the target's categories and adds Reading");
  assert.match(rows[2].detail, /keeps its own custom cover/);
  assert.match(rows[3].detail, /keeps its own notes/);
});
