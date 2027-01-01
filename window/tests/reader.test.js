const { test } = require("node:test");
const assert = require("node:assert/strict");
const R = require("./load")("Reader.js");
const M = require("./load")("Model.js");

const config = { url: "http://127.0.0.1:4590", username: "u", password: "p" };
const ok = (data) => M.coreReply(200, JSON.stringify(data));

// Newest first, as Browse.detail holds them.
const chapters = [
  { id: 13, name: "Ch. 3" },
  { id: 12, name: "Ch. 2", url: "https://example.org/c/2" },
  { id: 11, name: "Ch. 1" }
];
const pages = (id, n, o) => ok({
  pages: Array.from({ length: n }, (_, i) => "/api/v1/manga/5/chapter/" + id + "/page/" + i),
  chapter: Object.assign({ id, isRead: false, lastPageRead: 0 }, o)
});
const loaded = (id, n, o, mode) => R.reduce(R.open(5, chapters, id, mode || "paged-rtl"), { type: "pages", reply: pages(id, n, o), config });
const turn = (r, delta) => R.reduce(r, { type: "turn", delta });

test("the manga's own reading mode wins, then a long strip reads as webtoon, then the setting", () => {
  const manga = (o) => Object.assign({ id: 5, readingMode: "", longStrip: false }, o);
  assert.equal(R.mode(manga({ readingMode: "paged-ltr", longStrip: true }), "webtoon"), "paged-ltr");
  assert.equal(R.mode(manga({ longStrip: true }), "paged-ltr"), "webtoon");
  assert.equal(R.mode(manga(), "paged-ltr"), "paged-ltr");
  assert.equal(R.mode(manga(), "webtoon"), "webtoon");
  assert.equal(R.mode(manga({ readingMode: "sideways" }), undefined), "paged-rtl", "unknown values fall through to paged right-to-left");
});

test("h and l follow the screen: in right-to-left, left is the next page", () => {
  assert.equal(R.delta("paged-rtl", "left"), 1);
  assert.equal(R.delta("paged-rtl", "right"), -1);
  assert.equal(R.delta("paged-ltr", "left"), -1);
  assert.equal(R.delta("paged-ltr", "right"), 1);
});

test("opening a chapter asks for its pages, which load from the server", () => {
  const r = R.open(5, chapters, 12, "paged-rtl");
  assert.equal(r.state, "loading");
  assert.equal(R.chapterName(r), "Ch. 2");
  assert.equal(r.chapters[r.index].url, "https://example.org/c/2", "o and y in the reader act on this link");
  assert.deepEqual(R.pagesPayload(r).body, { id: 12 });
  assert.equal(R.savePayload(r, R.timer(R.TIMER, { type: "run", now: 0 }), 5000), null, "nor the time of a chapter that never showed");
  assert.equal(R.savePayload(r), null, "nothing saves before the pages are fetched: the server clamps to pageCount");
  const l = loaded(12, 3);
  assert.equal(l.state, "ok");
  assert.equal(l.pages[0], "http://127.0.0.1:4590/api/v1/manga/5/chapter/12/page/0");
  assert.equal(R.indicator(l, "screen", "60"), "1 / 3   right to left   fit screen");
  assert.equal(R.pagesPayload(l), null);
});

test("reopening resumes on the saved page; a read chapter starts over", () => {
  assert.equal(loaded(12, 10, { lastPageRead: 6 }).page, 6);
  assert.equal(loaded(12, 10, { lastPageRead: 40 }).page, 9, "clamped to the last page");
  assert.equal(loaded(12, 10, { lastPageRead: 9, isRead: true }).page, 0);
});

test("the first save after opening always goes out, so the chapter enters the history", () => {
  const r = loaded(12, 10, { lastPageRead: 6 });
  assert.deepEqual(R.savePayload(r).body, { ids: [12], lastPageRead: 6 });
  const s = R.reduce(r, { type: "saving" });
  assert.equal(R.savePayload(s), null, "an unchanged page saves once");
  assert.deepEqual(R.savePayload(turn(s, 1)).body, { ids: [12], lastPageRead: 7 });
});

test("the last page marks the chapter read, and nothing ever marks it unread", () => {
  let r = R.reduce(loaded(12, 3, { lastPageRead: 1 }), { type: "saving" });
  r = turn(r, 1);
  assert.deepEqual(R.savePayload(r).body, { ids: [12], lastPageRead: 2, isRead: true });
  r = turn(R.reduce(r, { type: "saving" }), -1);
  assert.deepEqual(R.savePayload(r).body, { ids: [12], lastPageRead: 1, isRead: true });
});

test("the save that first marks a chapter read asks the server to push progress to the trackers", () => {
  let r = R.reduce(loaded(12, 3, { lastPageRead: 1 }), { type: "saving" });
  assert.equal(R.trackPayload(r), null, "not before the chapter is read");
  r = turn(r, 1);
  const push = R.trackPayload(r);
  assert.deepEqual(push, { route: "track.progress", body: { mangaIds: [5] } });
  r = R.reduce(r, { type: "saving" });
  assert.equal(R.trackPayload(turn(r, -1)), null, "only once per reading");
  assert.notEqual(R.trackPayload(R.reduce(r, { type: "save-failed", chapterId: 12 })), null, "a failed save pushes again with its retry");
  assert.equal(R.trackPayload(loaded(12, 3, { isRead: true })), null, "rereading a read chapter raises nothing");
  assert.equal(R.trackPayload(R.open(5, chapters, 12, "paged-rtl")), null, "nothing before the pages load");
});

test("a failed save goes out again; a stale failure from another chapter does not", () => {
  const r = R.reduce(loaded(12, 3), { type: "saving" });
  assert.notEqual(R.savePayload(R.reduce(r, { type: "save-failed", chapterId: 12 })), null);
  assert.equal(R.savePayload(R.reduce(r, { type: "save-failed", chapterId: 11 })), null);
});

// ReaderView's save(): the payload goes out, and the timer marks it sent.
function send(t, r, now) {
  const payload = R.savePayload(r, t, now);
  return { ms: payload ? payload.body.readDurationDelta : 0, body: payload && payload.body, t: payload ? R.timer(t, { type: "sent", chapterId: R.chapterId(r), now }) : t };
}

test("the reading time goes out with the save, each slice once", () => {
  let t = R.timer(R.TIMER, { type: "run", now: 1000 });
  let r = loaded(12, 5);
  let s = send(t, r, 4000);
  assert.deepEqual(s.body, { ids: [12], lastPageRead: 0, readDurationDelta: 3000 });
  r = R.reduce(r, { type: "saving" });
  assert.equal(send(s.t, r, 4000).body, null, "nothing new to send");
  s = send(s.t, r, 6500);
  assert.deepEqual(s.body, { ids: [12], readDurationDelta: 2500 }, "the page did not change, so read_at stays");
  s = send(s.t, turn(r, 1), 7000);
  assert.deepEqual(s.body, { ids: [12], lastPageRead: 1, readDurationDelta: 500 });
});

test("a stopped timer adds nothing, and running again counts from then on", () => {
  const r = R.reduce(loaded(12, 5), { type: "saving" });
  let t = send(R.timer(R.TIMER, { type: "run", now: 0 }), r, 2000).t;
  t = R.timer(t, { type: "stop" });
  assert.equal(send(t, r, 90000).body, null);
  t = R.timer(t, { type: "run", now: 90000 });
  assert.equal(send(t, r, 91000).ms, 1000);
  assert.equal(R.readMs(t, 12, 80000), 0, "never negative");
});

test("a chapter change flushes the chapter left, and the next one starts at 0", () => {
  const r = R.reduce(loaded(12, 5), { type: "saving" });
  let s = send(R.timer(R.TIMER, { type: "run", now: 0 }), r, 5000);
  assert.deepEqual(s.body, { ids: [12], readDurationDelta: 5000 });
  const next = R.reduce(R.reduce(r, { type: "chapter", delta: 1 }), { type: "pages", reply: pages(13, 3), config });
  const t = R.timer(s.t, { type: "run", now: 5000 });
  assert.deepEqual(send(t, next, 5200).body, { ids: [13], lastPageRead: 0, readDurationDelta: 200 });
});

test("a refused save that held no time owes none", () => {
  // A page-only save: sent, then refused.
  const sent = R.timer(R.TIMER, { type: "sent", chapterId: 12, now: 0 });
  assert.deepEqual(sent.owed, {});
  assert.deepEqual(R.timer(sent, { type: "refused", chapterId: 12, ms: 0 }).owed, {});
});

test("a time-only save that fails does not save the page again, which would move read_at", () => {
  const r = R.reduce(loaded(12, 5), { type: "saving" });
  const s = send(R.timer(R.TIMER, { type: "run", now: 0 }), r, 5000);
  const after = R.reduce(r, { type: "save-failed", chapterId: 12, body: s.body });
  assert.equal(R.savePayload(after), null);
  assert.notEqual(R.savePayload(R.reduce(r, { type: "save-failed", chapterId: 12, body: { ids: [12], lastPageRead: 0 } })), null);
});

test("a reader whose chapter list is empty saves nothing and does not throw", () => {
  const r = R.open(5, [], 12, "paged-rtl");
  assert.equal(R.savePayload(r, R.timer(R.TIMER, { type: "run", now: 0 }), 5000), null);
});

test("a refused save keeps its time for that chapter's next save only", () => {
  const r = R.reduce(loaded(12, 5), { type: "saving" });
  const s = send(R.timer(R.TIMER, { type: "run", now: 0 }), r, 5000);
  let t = R.timer(s.t, { type: "refused", chapterId: 12, ms: s.ms });
  assert.equal(R.readMs(t, 13, 5000), 0);
  assert.equal(R.readMs(R.timer(t, { type: "stop" }), 12, 9000), 5000, "it outlives the reader");
  const again = send(t, r, 6000);
  assert.equal(again.body.readDurationDelta, 6000);
  assert.equal(R.readMs(again.t, 12, 6000), 0, "and goes out once");
});

test("past the last page the next chapter opens where it was left", () => {
  const r = turn(loaded(12, 2, { lastPageRead: 1 }), 1);
  assert.equal(R.chapterName(r), "Ch. 3");
  assert.equal(r.state, "loading");
  assert.deepEqual(R.pagesPayload(r).body, { id: 13 });
  assert.equal(R.reduce(r, { type: "pages", reply: pages(13, 4), config }).page, 0);
  assert.equal(R.reduce(r, { type: "pages", reply: pages(13, 4, { lastPageRead: 2 }), config }).page, 2);
});

test("before the first page the previous chapter opens at its last page", () => {
  const r = turn(loaded(12, 2), -1);
  assert.equal(R.chapterName(r), "Ch. 1");
  assert.equal(R.reduce(r, { type: "pages", reply: pages(11, 4), config }).page, 3);
});

test("past the last or first chapter the transition page says there is none; a turn on stops at the edge and says so", () => {
  const end = turn(loaded(13, 1), 1);
  assert.equal(end.transition.to, null);
  assert.deepEqual(R.transitionLines(end.transition), [{ label: "Finished", chapter: end.chapters[2] }, { none: "There's no next chapter" }]);
  const last = turn(end, 1);
  assert.equal(R.chapterName(last), "Ch. 3");
  assert.equal(last.edge, "last");
  assert.equal(last.transition, null);
  assert.equal(turn(last, -1).edge, "", "turning back clears the edge");
  const start = turn(loaded(11, 2), -1);
  assert.deepEqual(R.transitionLines(start.transition), [{ none: "There's no previous chapter" }, { label: "Current", chapter: start.chapters[0] }]);
  assert.equal(turn(start, -1).edge, "first");
});

// Newest first, numbered, as Browse.detail holds them: chapter 3 is missing.
const numbered = [
  { id: 24, name: "Ch. 4", url: "u4", number: 4, downloaded: false, scanlator: "Kumo" },
  { id: 22, name: "Ch. 2", url: "u2", number: 2, downloaded: true, scanlator: "Kumo" },
  { id: 21, name: "Ch. 1", url: "u1", number: 1, downloaded: false, scanlator: "" }
];
const onLast = (id, n) => R.reduce(R.open(5, numbered, id, "paged-ltr"), { type: "pages", reply: pages(id, n), config });
const readOn = (r, o) => R.reduce(r, Object.assign({ type: "turn", delta: 1 }, o));

test("with always show on, turning past the last page shows the finished and the next chapter; a turn back returns to the page, a turn on opens the next", () => {
  const r = R.reduce(onLast(21, 2), { type: "goto", page: 1 });
  const t = readOn(r, { always: true, offline: false });
  assert.equal(t.index, r.index, "still in the chapter");
  assert.equal(t.page, 1);
  assert.deepEqual(R.transitionLines(t.transition), [
    { label: "Finished", chapter: { id: 21, name: "Ch. 1", url: "u1", number: 1, downloaded: false, bookmarked: false, read: false, scanlator: "" } },
    { label: "Next", chapter: { id: 22, name: "Ch. 2", url: "u2", number: 2, downloaded: true, bookmarked: false, read: false, scanlator: "Kumo" } }
  ]);
  const back = R.reduce(t, { type: "turn", delta: -1 });
  assert.equal(back.transition, null);
  assert.equal(back.page, 1);
  const next = readOn(t, {});
  assert.equal(R.chapterId(next), 22);
  assert.equal(next.state, "loading");
  assert.equal(next.transition, null);
});

test("with always show off, the reader goes straight on unless the numbers skip a chapter or the next one cannot load", () => {
  const r = R.reduce(onLast(21, 2), { type: "goto", page: 1 });
  assert.equal(R.chapterId(readOn(r, { always: false, offline: false })), 22, "no gap: straight on");
  assert.equal(R.chapterId(readOn(r, { always: false, offline: true })), 22, "offline but downloaded: straight on");
  const gap = readOn(R.reduce(onLast(22, 2), { type: "goto", page: 1 }), { always: false, offline: false });
  assert.equal(gap.transition.gap, 1);
  assert.deepEqual(R.transitionLines(gap.transition).map((l) => l.warning || l.label), ["Finished", "There is 1 missing chapter", "Next"]);
  const offline = readOn(R.reduce(onLast(22, 2), { type: "goto", page: 1 }), { always: false, offline: true });
  assert.deepEqual(R.transitionLines(offline.transition).map((l) => l.warning || l.label), ["Finished", "There is 1 missing chapter", "You are offline and the next chapter is not downloaded", "Next"]);
});

test("going back past the first page shows the previous and the current chapter, with the gap between them", () => {
  const t = R.reduce(onLast(24, 3), { type: "turn", delta: -1, always: false, offline: false });
  assert.deepEqual(R.transitionLines(t.transition).map((l) => l.warning || l.label), ["Previous", "There is 1 missing chapter", "Current"]);
  const prev = R.reduce(t, { type: "turn", delta: -1 });
  assert.equal(R.chapterId(prev), 22);
  assert.equal(prev.toEnd, true, "the previous chapter opens on its last page");
});

test("the chapter gap is Mihon's: whole numbers between, none when a number is unknown", () => {
  assert.equal(R.gap({ number: 5 }, { number: 2 }), 2);
  assert.equal(R.gap({ number: 3.5 }, { number: 2.1 }), 0);
  assert.equal(R.gap({ number: 5 }, { number: -1 }), 0);
  assert.equal(R.gap({ number: 2 }, { number: 2 }), 0, "a duplicate is no gap");
  assert.equal(R.gap(null, { number: 1 }), 0);
});

test("] and [ skip the transition page, and a go-to leaves it", () => {
  const t = readOn(R.reduce(onLast(21, 2), { type: "goto", page: 1 }), { always: true });
  assert.equal(R.chapterId(R.reduce(t, { type: "chapter", delta: 1 })), 22);
  assert.equal(R.reduce(t, { type: "goto", page: 0 }).transition, null);
});

test("on the transition page every key that reads on or back turns; in webtoon the strip's end keeps it", () => {
  const t = readOn(R.reduce(onLast(21, 2), { type: "goto", page: 1 }), { always: true });
  assert.deepEqual(R.action(t, "reader.down", false, false), { turn: 1 }, "j turns at once, wherever the page is");
  assert.deepEqual(R.action(t, "reader.halfUp", false, false), { turn: -1 });
  assert.deepEqual(R.action(t, "reader.right", false, false), { turn: 1 }, "left to right: right reads on");
  const w = Object.assign({}, t, { mode: "webtoon" });
  assert.equal(R.action(w, "reader.left", true, false), null, "h and l do nothing in webtoon");
  assert.equal(R.reduce(w, { type: "scroll", page: 1, start: false, end: true }), w, "at the end the page stays");
  assert.equal(R.reduce(w, { type: "scroll", page: 1, start: false, end: false }).transition, null, "scrolling up leaves it");
});

test("turns wait while pages load", () => {
  const r = R.open(5, chapters, 12, "paged-rtl");
  assert.equal(turn(r, 1), r);
});

test("a failed page fetch shows the problem and r fetches again", () => {
  const r = R.reduce(R.open(5, chapters, 12, "paged-rtl"), { type: "pages", reply: M.coreReply(0, ""), config });
  assert.equal(r.state, "down");
  assert.equal(R.pagesPayload(r), null);
  assert.deepEqual(R.pagesPayload(R.reduce(r, { type: "retry" })).body, { id: 12 });
  assert.equal(R.chapterName(turn(r, 1)), "Ch. 3", "a broken chapter can still be skipped");
});

test("a retry that ends in the same failure says when it failed again", () => {
  const at = (h, m, s) => new Date(2026, 9, 6, h, m, s).getTime();
  const retry = (r, reply, now) => R.reduce(R.reduce(r, { type: "retry" }), { type: "pages", reply, config, now });
  const notice = (r) => M.again(M.problem(r, "/c"), r).detail;
  let r = R.reduce(R.open(5, chapters, 12, "paged-rtl"), { type: "pages", reply: M.coreReply(0, ""), config, now: at(15, 0, 50) });
  assert.doesNotMatch(notice(r), /again/, "the first failure is not 'again'");
  r = retry(r, M.coreReply(0, ""), at(15, 0, 57));
  assert.match(notice(r), / Failed again at 15:00:57\.$/);
  r = retry(r, M.coreReply(0, ""), at(15, 1, 4));
  assert.match(notice(r), / Failed again at 15:01:04\.$/, "each retry moves the time");
  r = retry(r, pages(12, 0), at(15, 1, 10));
  assert.equal(notice(r), "This chapter has no pages. Press r to retry.", "another failure is news of its own");
  r = retry(retry(r, pages(12, 3), at(15, 2, 0)), pages(12, 0), at(15, 2, 5));
  assert.doesNotMatch(notice(r), /again/, "a success in between starts over");
});

test("six image slots hold the page shown, the next three and the previous two", () => {
  const r = Object.assign(loaded(12, 20), { page: 7 });
  const s = R.slots(r);
  assert.equal(s.length, 6);
  assert.deepEqual(s.map((x) => x.page).sort((a, b) => a - b), [5, 6, 7, 8, 9, 10]);
  assert.equal(s[R.slotOf(7)].page, 7);
  const next = R.slots(Object.assign({}, r, { page: 8 }));
  assert.deepEqual(next.map((x, i) => x.page === s[i].page), next.map((x) => x.page !== 11), "a turn reloads one slot only");
  const start = R.slots(Object.assign({}, r, { page: 0 }));
  assert.deepEqual(start.filter((x) => x.url).map((x) => x.page).sort((a, b) => a - b), [0, 1, 2, 3], "no slot outside the chapter");
});

test("m cycles the reading mode and saves it for the manga, keeping the page", () => {
  let r = Object.assign(loaded(12, 10), { page: 4 });
  r = R.reduce(r, { type: "mode" });
  assert.equal(r.mode, "paged-ltr");
  assert.equal(r.page, 4);
  assert.deepEqual(R.modePayload(r), { route: "meta.set", body: { metas: [{ scope: "manga", owner: 5, key: "miharchy.readingMode", value: "paged-ltr" }] } });
  r = R.reduce(r, { type: "mode" });
  assert.equal(r.mode, "paged-vertical");
  assert.equal(R.indicator(r, "screen", "60"), "5 / 10   vertical   fit screen");
  r = R.reduce(r, { type: "mode" });
  assert.equal(r.mode, "webtoon");
  assert.equal(R.indicator(r, "screen", "60"), "5 / 10   webtoon   60%");
  r = R.reduce(r, { type: "mode" });
  assert.equal(r.mode, "continuous-vertical");
  assert.equal(R.indicator(r, "screen", "60"), "5 / 10   continuous vertical   60%");
  assert.equal(R.reduce(r, { type: "mode" }).mode, "paged-rtl");
});

test("vertical pages: j and k turn a page that fits, h back and l on, clicks in Mihon's L layout", () => {
  const v = loaded(12, 5, {}, "paged-vertical");
  assert.equal(R.strip("paged-vertical"), false);
  assert.deepEqual(R.action(v, "reader.down", true, true), { turn: 1 });
  assert.deepEqual(R.action(v, "reader.up", true, true), { turn: -1 });
  assert.deepEqual(R.action(v, "reader.down", false, true), { scroll: 0.25 }, "a page taller than the view scrolls first");
  assert.deepEqual(R.action(v, "reader.left"), { turn: -1 });
  assert.deepEqual(R.action(v, "reader.right"), { turn: 1 });
  assert.equal(R.tapZone("paged-vertical", 500, 900, 1000, 1000), "reader.halfDown");
  assert.equal(R.tapZone("paged-vertical", 500, 100, 1000, 1000), "reader.halfUp");
  assert.equal(R.stripGap("paged-vertical"), 0);
});

test("continuous vertical is the strip with a gap under each page; webtoon has none", () => {
  const c = loaded(12, 4, {}, "continuous-vertical");
  assert.equal(R.strip("continuous-vertical"), true);
  assert.ok(R.stripGap("continuous-vertical") > 0);
  assert.equal(R.stripGap("webtoon"), 0);
  assert.deepEqual(R.action(c, "reader.down"), { scroll: 0.25 });
  assert.equal(R.action(c, "reader.left"), null, "a strip has no sides");
  assert.deepEqual(R.action(c, "reader.down", true, false), { turn: 1, chapter: true }, "the strip's end leaves the chapter");
  assert.equal(R.mode({ readingMode: "continuous-vertical" }, "paged-rtl"), "continuous-vertical", "the manga's choice holds");
});

test("in webtoon the page is the one at the middle of the view, the last at the end of the strip", () => {
  const r = loaded(12, 10, { lastPageRead: 3 }, "webtoon");
  const scroll = (x, page, start, end) => R.reduce(x, { type: "scroll", page, start: !!start, end: !!end });
  assert.equal(scroll(r, 3), r, "an unchanged page changes nothing");
  const s = scroll(R.reduce(r, { type: "saving" }), 5);
  assert.equal(s.page, 5);
  assert.deepEqual(R.savePayload(s).body, { ids: [12], lastPageRead: 5 });
  const end = scroll(s, 8, false, true);
  assert.equal(end.page, 9, "a short last page never reaches the middle");
  assert.deepEqual(R.savePayload(end).body, { ids: [12], lastPageRead: 9, isRead: true });
  assert.equal(scroll(s, 1, true).page, 0);
  assert.equal(scroll(R.open(5, chapters, 12, "webtoon"), 2).page, 0, "no scroll counts before the pages load");
});

test("in webtoon, scrolling past the end of the strip opens the next chapter", () => {
  const web = loaded(12, 4, {}, "webtoon");
  const down = R.action(web, "reader.down", true, false);
  assert.deepEqual(down, { turn: 1, chapter: true });
  const next = R.reduce(web, Object.assign({ type: "turn", delta: 1 }, down));
  assert.equal(R.chapterName(next), "Ch. 3", "a strip that fits the view leaves from its first page");
  assert.equal(next.toEnd, false);
  const up = R.action(web, "reader.up", false, true);
  assert.deepEqual(up, { turn: -1, chapter: true });
  const back = R.reduce(Object.assign({}, web, { page: 2 }), Object.assign({ type: "turn", delta: -1 }, up));
  assert.equal(R.chapterName(back), "Ch. 1");
  assert.equal(back.toEnd, true, "the previous chapter opens at its end");
});

test("keys: paged turns by page, webtoon scrolls by part of the view", () => {
  const paged = loaded(12, 4);
  const web = loaded(12, 4, {}, "webtoon");
  assert.deepEqual(R.action(paged, "reader.down", true, true), { turn: 1 }, "a page that fits the view turns at once");
  assert.deepEqual(R.action(paged, "reader.halfUp", true, true), { turn: -1 });
  assert.deepEqual(R.action(paged, "reader.next", true, true), { turn: 1 });
  assert.deepEqual(R.action(paged, "reader.left"), { turn: 1 }, "right-to-left: left is next");
  assert.deepEqual(R.action(web, "reader.down"), { scroll: 0.25 });
  assert.deepEqual(R.action(web, "reader.halfUp"), { scroll: -0.5 });
  assert.deepEqual(R.action(web, "reader.next"), { scroll: 0.9 });
  assert.equal(R.action(web, "reader.left"), null, "a strip has no sides");
});

test("leaving a chapter this reading finished lets the chapter that many slots back in reading order go", () => {
  const done = turn(turn(loaded(13, 3), 1), 1);
  assert.equal(done.read, true);
  assert.equal(R.deleteTarget(done, 0), 13, "the last read chapter: this one");
  assert.equal(R.deleteTarget(done, 1), 12, "second to last");
  assert.equal(R.deleteTarget(done, 2), 11);
  assert.equal(R.deleteTarget(done, 3), null, "no chapter that far back");
  assert.equal(R.deleteTarget(done, -1), null, "off");
  assert.equal(R.deleteTarget(turn(loaded(13, 3), 1), 0), null, "an unfinished chapter lets none go");
  assert.equal(R.deleteTarget(loaded(13, 3, { isRead: true }), 0), null, "a chapter read before lets none go when read again");
  assert.equal(R.deleteTarget(R.open(5, chapters, 13, "paged-rtl"), 0), null, "nothing before the pages load");
});

test("quitting waits for the reader's saves and deletes in flight, then quits once", () => {
  const quit = (s) => R.exit(s, "quit");
  assert.equal(R.canQuit(quit(R.EXIT)), true, "nothing in flight quits now");
  const busy = R.exit(R.exit(R.EXIT, "write"), "write");
  assert.equal(R.canQuit(busy), false, "a write before the quit does not quit");
  assert.equal(R.canQuit(R.exit(busy, "wrote")), false);
  const waiting = quit(R.exit(busy, "wrote"));
  assert.equal(R.canQuit(waiting), false, "the quit waits for the write in flight");
  assert.equal(R.canQuit(R.exit(waiting, "wrote")), true, "the last reply quits");
  assert.equal(quit(waiting), waiting, "a second quit changes nothing, so it quits once");
});

test("a paged page taller than the view scrolls before it turns", () => {
  const paged = loaded(12, 4);
  assert.deepEqual(R.action(paged, "reader.down", false, true), { scroll: 0.25 }, "at its top, j scrolls down");
  assert.deepEqual(R.action(paged, "reader.next", false, true), { scroll: 0.9 }, "Space scrolls too");
  assert.deepEqual(R.action(paged, "reader.up", false, true), { turn: -1 }, "at its top, k turns back");
  assert.deepEqual(R.action(paged, "reader.halfDown", true, false), { turn: 1 }, "at its bottom, d turns on");
  assert.deepEqual(R.action(paged, "reader.halfUp", true, false), { scroll: -0.5 });
  assert.deepEqual(R.action(paged, "reader.right", false, false), { turn: -1 }, "h and l always turn");
});

test("each fit sizes the page from its own aspect and the view", () => {
  const view = { width: 1600, height: 1000 };
  const tall = { width: 800, height: 1200 };
  const wide = { width: 2000, height: 1000 };
  assert.deepEqual(R.fit("screen", tall, view), { width: 800 * (1000 / 1200), height: 1000, sourceWidth: 0, sourceHeight: 1000 });
  assert.deepEqual(R.fit("screen", wide, view), { width: 1600, height: 800, sourceWidth: 1600, sourceHeight: 0 });
  assert.deepEqual(R.fit("width", tall, view), { width: 1600, height: 2400, sourceWidth: 1600, sourceHeight: 0 }, "fit width runs past the bottom");
  assert.deepEqual(R.fit("height", wide, view), { width: 2000, height: 1000, sourceWidth: 0, sourceHeight: 1000 }, "fit height runs past the sides");
  assert.deepEqual(R.fit("original", tall, view), { width: 800, height: 1200, sourceWidth: 0, sourceHeight: 0 }, "original decodes at the natural size");
  const unknown = R.fit("width", { width: 0, height: 0 }, view);
  assert.equal(unknown.sourceWidth, 1600, "a page still loading decodes at the view's width");
  assert.ok(unknown.height > 0, "and takes room meanwhile");
  assert.equal(R.fit("sideways", tall, view).height, 1000, "an unknown fit reads as fit screen");
});

test("the webtoon strip is a share of the window's width, in steps", () => {
  assert.equal(R.stripWidth("60", 2000), 1200);
  assert.equal(R.stripWidth("100", 2000), 2000);
  const options = ["30", "40", "50"].map((value) => ({ value }));
  assert.equal(R.step(options, "40", 1), "50");
  assert.equal(R.step(options, "50", 1), "50", "the widest step stays");
  assert.equal(R.step(options, "30", -1), "30", "the narrowest step stays");
  assert.equal(R.step(options, "40", -1), "30");
});

test("the indicator names the fit in paged and the width in webtoon", () => {
  const r = loaded(12, 3);
  assert.equal(R.indicator(r, "width", "60"), "1 / 3   right to left   fit width");
  assert.equal(R.indicator(Object.assign({}, r, { mode: "webtoon" }), "width", "60"), "1 / 3   webtoon   60%");
  assert.equal(R.indicator(r, "width", "60", 2), "1 / 3   right to left   fit width   zoom 200%");
  assert.equal(R.indicator(r, "width", "60", 1), "1 / 3   right to left   fit width", "no zoom, no word");
  assert.equal(R.indicator(r, "width", "60", 1, 1.5), "1 / 3   right to left   fit width   auto 1.5x");
  assert.equal(R.indicator(r, "width", "60", 1, 0), "1 / 3   right to left   fit width", "auto-scroll off, no word");
});

test("auto-scroll moves the strip a steady distance per tick and turns paged pages on a timer, both faster with speed", () => {
  const strip = R.autoPlan("webtoon", 1, 1000);
  assert.equal(strip.interval, 16);
  assert.ok(Math.abs(1000 / (strip.scroll * 1000 / strip.interval) - 20) < 0.1, "1x moves a view height in about 20 s");
  assert.equal(R.autoPlan("continuous-vertical", 2, 1000).scroll, strip.scroll * 2);
  assert.deepEqual(R.autoPlan("paged-rtl", 1, 1000), { interval: 8000 });
  assert.deepEqual(R.autoPlan("paged-vertical", 2, 1000), { interval: 4000 });
});

test("+ and - step the auto-scroll speed through the setting's options, stopping at either end", () => {
  const S = require("./load")("Settings.js");
  const row = S.ROWS.find((r) => r.key === "autoScrollSpeed");
  assert.deepEqual(R.AUTO_SPEEDS.map(String), row.options.map((o) => o.value), "a saved speed is a setting option");
  assert.ok(R.PANEL_KEYS.includes("autoScrollSpeed"), "the reader's settings panel offers it");
  assert.equal(R.autoSpeedStep(1, 1), 1.5);
  assert.equal(R.autoSpeedStep(1, -1), 0.75);
  assert.equal(R.autoSpeedStep(3, 1), 3);
  assert.equal(R.autoSpeedStep(0.5, -1), 0.5);
});

test("zoom scales the fitted page and decodes it at that size; + and - step, stopping at either end", () => {
  const view = { width: 1600, height: 1000 };
  const tall = { width: 800, height: 1200 };
  const one = R.fit("screen", tall, view);
  const two = R.fit("screen", tall, view, 2);
  assert.deepEqual([two.width, two.height, two.sourceHeight], [one.width * 2, one.height * 2, one.sourceHeight * 2]);
  assert.deepEqual(R.fit("original", tall, view, 1.5), { width: 1200, height: 1800, sourceWidth: 0, sourceHeight: 0 });
  assert.equal(R.zoomStep(1, 1), 1.25);
  assert.equal(R.zoomStep(1, -1), 1, "no zoom out past the fit");
  assert.equal(R.zoomStep(4, 1), 4);
  assert.equal(R.zoomStep(2, -1), 1.5);
});

test("a zoom keeps the middle of the view on the same spot, inside the content", () => {
  assert.equal(R.zoomedAt(0, 1000, 1000, 2000), 500, "a page as wide as the view: its middle stays the middle");
  assert.equal(R.zoomedAt(0, 1000, 600, 1800), 400, "a centred page smaller than the view: its middle stays the middle");
  assert.equal(R.zoomedAt(1500, 1000, 4000, 2000), 500, "zoomed out, the spot at 2000 moves to 1000");
  assert.equal(R.zoomedAt(0, 1000, 2000, 600), -150, "a page that shrinks below the view sits in its middle again; within() takes it to 0");
  assert.equal(R.within(-20, 0, 2000, 1000), 0);
  assert.equal(R.within(1500, 0, 2000, 1000), 1000);
  assert.equal(R.within(300, 0, 800, 1000), 0, "content smaller than the view stays put");
  assert.equal(R.within(-50, -100, 2000, 1000), -50, "a ListView's origin counts");
});

test("h and l pan a page wider than the view before they turn, as Mihon's navigate to pan", () => {
  const r = loaded(12, 5, {}, "paged-rtl");
  assert.deepEqual(R.action(r, "reader.left", true, true, { left: true, right: false }), { pan: -0.5 });
  assert.deepEqual(R.action(r, "reader.left", true, true, { left: false, right: true }), { turn: 1 }, "at the left edge, left turns on");
  assert.deepEqual(R.action(r, "reader.right", true, true, { left: false, right: true }), { pan: 0.5 });
  assert.deepEqual(R.action(r, "reader.right", true, true, { left: false, right: false }), { turn: -1 });
  const w = loaded(12, 5, {}, "webtoon");
  assert.equal(R.action(w, "reader.left", true, true, { left: true, right: true }), null, "the strip never pans with h and l");
});

test("] and [ open the next and previous chapter where each was left", () => {
  const next = R.reduce(Object.assign(loaded(12, 10), { page: 4 }), { type: "chapter", delta: 1 });
  assert.equal(R.chapterName(next), "Ch. 3");
  assert.equal(R.reduce(next, { type: "pages", reply: pages(13, 8, { lastPageRead: 5 }), config }).page, 5);
  const back = R.reduce(loaded(12, 10), { type: "chapter", delta: -1 });
  assert.equal(R.chapterName(back), "Ch. 1");
  assert.equal(R.reduce(back, { type: "pages", reply: pages(11, 8, { lastPageRead: 2 }), config }).page, 2, "not at its end, unlike turning back");
  assert.equal(R.reduce(loaded(13, 3), { type: "chapter", delta: 1 }).edge, "last");
  assert.equal(R.reduce(loaded(11, 3), { type: "chapter", delta: -1 }).edge, "first");
  const broken = R.reduce(R.open(5, chapters, 12, "paged-rtl"), { type: "pages", reply: M.coreReply(0, ""), config });
  assert.equal(R.chapterName(R.reduce(broken, { type: "chapter", delta: 1 })), "Ch. 3", "a broken chapter can be skipped");
});

test("Home, End and a typed page number go to that page, within the chapter", () => {
  const r = Object.assign(loaded(12, 10), { page: 4 });
  const go = (page) => R.reduce(r, { type: "goto", page });
  assert.equal(go(0).page, 0);
  assert.equal(go(6).page, 6);
  assert.equal(go(99).page, 9, "past the end goes to the last page");
  assert.equal(go(-5).page, 0);
  assert.equal(go(NaN), r, "no number, no jump");
  assert.equal(go(9).read, true, "the last page marks the chapter read, as a turn there does");
  assert.deepEqual(R.savePayload(go(6)).body, { ids: [12], lastPageRead: 6 });
  const loading = R.open(5, chapters, 12, "paged-rtl");
  assert.equal(R.reduce(loading, { type: "goto", page: 3 }), loading, "nothing to go to before the pages load");
  assert.equal(R.pageNumber(" 7 "), 6, "pages count from 1 on screen");
  assert.ok(Number.isNaN(R.pageNumber("abc")));
});

test("a new chapter list keeps the chapter open", () => {
  const r = R.reduce(R.open(5, chapters, 12, "paged-rtl"), { type: "chapters", chapters: [chapters[1], chapters[2]] });
  assert.deepEqual(r.chapters.map((c) => c.id), [11, 12]);
  assert.equal(R.chapterId(r), 12);
  assert.equal(R.reduce(r, { type: "chapter", delta: 1 }).edge, "last", "the next chapter is gone");
});

test("a click on the left or right third turns the page in the reading direction", () => {
  const click = (mode, x) => R.action(loaded(12, 5, {}, mode), R.tapZone(mode, x, 400, 1000, 800), true, true);
  assert.deepEqual(click("paged-rtl", 100), { turn: 1 }, "right to left: the left side reads on");
  assert.deepEqual(click("paged-rtl", 900), { turn: -1 });
  assert.deepEqual(click("paged-ltr", 100), { turn: -1 });
  assert.deepEqual(click("paged-ltr", 900), { turn: 1 }, "left to right: the right side reads on");
  assert.equal(R.tapZone("paged-ltr", 329, 0, 1000, 800), "reader.left");
  assert.equal(R.tapZone("paged-ltr", 330, 0, 1000, 800), null, "the middle third does nothing");
  assert.equal(R.tapZone("paged-ltr", 659, 799, 1000, 800), null);
  assert.equal(R.tapZone("paged-ltr", 660, 799, 1000, 800), "reader.right");
});

test("a webtoon click follows Mihon's L layout", () => {
  const zone = (x, y) => R.tapZone("webtoon", x, y, 1000, 1000);
  assert.equal(zone(500, 100), "reader.halfUp", "top third");
  assert.equal(zone(100, 500), "reader.halfUp", "left of the middle");
  assert.equal(zone(900, 500), "reader.halfDown", "right of the middle");
  assert.equal(zone(500, 900), "reader.halfDown", "bottom third");
  assert.equal(zone(500, 500), null, "the middle does nothing");
});

test("the wheel moves one step per notch and adds up touchpad deltas", () => {
  assert.deepEqual(R.wheel(0, -120), { steps: 1, acc: 0 }, "down reads on");
  assert.deepEqual(R.wheel(0, 240), { steps: -2, acc: 0 }, "up reads back");
  let s = { steps: 0, acc: 0 };
  const steps = [];
  for (let i = 0; i < 5; i++) { s = R.wheel(s.acc, -40); steps.push(s.steps); }
  assert.deepEqual(steps, [0, 0, 1, 0, 0], "three small deltas make one notch");
  assert.equal(s.acc, -80);
  assert.deepEqual(R.wheel(-80, 100), { steps: 0, acc: 20 }, "a turn back cancels a partial notch");
});

test("the settings panel shows the manga's reading mode first, then the reader's Settings rows with their values", () => {
  const S = require("./load")("Settings.js");
  const values = Object.assign({}, S.initial().values, { pageFit: "width", skipRead: true });
  const rows = R.panelRows(loaded(12, 4, {}, "paged-ltr"), values);
  assert.deepEqual([rows[0].key, rows[0].text, rows[0].manga, rows[0].value], ["readingMode", "left to right", true, "paged-ltr"]);
  assert.deepEqual(rows[0].options.map((o) => o.value), [""].concat(R.MODES), "Default first, then every mode");
  const all = R.PANEL_TABS.flatMap((t, i) => R.panelRows(loaded(12, 4, {}, "paged-ltr"), values, i));
  assert.deepEqual(all.slice(1).map((r) => r.key), R.PANEL_KEYS);
  assert.ok(all.slice(1).every((r) => !r.manga), "every other row applies to every manga");
  assert.equal(all.find((r) => r.key === "pageFit").text, "Fit width");
  assert.equal(all.find((r) => r.key === "skipRead").text, "on");
  assert.ok(R.PANEL_KEYS.every((k) => S.ROWS.some((r) => r.key === k)), "each key is a Settings row");
});

test("the reader background is black, Mihon's gray, white, or the theme's background", () => {
  assert.equal(R.background("black", "#1a1b26"), "#000000");
  assert.equal(R.background("gray", "#1a1b26"), "#202125");
  assert.equal(R.background("white", "#1a1b26"), "#ffffff");
  assert.equal(R.background("theme", "#1a1b26"), "#1a1b26");
  assert.ok(R.PANEL_KEYS.includes("readerTheme"), "the reader's settings panel offers it");
});

test("in incognito every page request says so, and nothing downloads ahead", () => {
  const config = { url: "http://127.0.0.1:1" };
  const reply = { state: "ok", data: { chapter: {}, pages: ["/api/page/12/0", "/api/page/12/1"] } };
  const at = (incognito) => R.reduce(R.open(5, chapters, 12, "paged-ltr", incognito), { type: "pages", reply, config });
  assert.deepEqual(at(true).pages, ["http://127.0.0.1:1/api/page/12/0/private", "http://127.0.0.1:1/api/page/12/1/private"]);
  assert.deepEqual(R.nativeChapter(at(true), config), { chapter: 12, count: 2, incognito: true });
  const list = (incognito) => R.pagesPayload(R.open(5, chapters, 12, "paged-ltr", incognito)).body;
  assert.deepEqual(list(true), { id: 12, private: true });
  assert.deepEqual(list(false), { id: 12 });
  assert.deepEqual(R.nativeChapter(at(false), config), { chapter: 12, count: 2 });
  assert.deepEqual(R.ahead(at(true), "10"), []);
});

test("in incognito the reader saves no read state, pushes no track and deletes nothing", () => {
  const open = R.open(5, chapters, 13, "paged-rtl", true);
  assert.equal(open.incognito, true);
  const read = turn(turn(R.reduce(open, { type: "pages", reply: pages(13, 3), config }), 1), 1);
  assert.equal(read.read, true, "the chapter still reads to its end");
  assert.equal(R.savePayload(read), null, "no lastPageRead or isRead, so no history entry");
  assert.equal(R.savePayload(read, R.timer(R.TIMER, { type: "run", now: 0 }), 5000), null, "and no reading time");
  assert.equal(R.trackPayload(read), null);
  assert.equal(R.deleteTarget(read, 0), null);
  assert.equal(R.reduce(read, { type: "chapter", delta: -1 }).incognito, true, "the mode holds for the reader's whole session");
  const plain = turn(turn(R.reduce(R.open(5, chapters, 13, "paged-rtl"), { type: "pages", reply: pages(13, 3), config }), 1), 1);
  assert.notEqual(R.savePayload(plain), null, "without incognito the same reading saves");
  assert.notEqual(R.trackPayload(plain), null);
  assert.equal(R.deleteTarget(plain, 0), 13);
});

test("b bookmarks the chapter open, or takes its bookmark off, and the list keeps what the server stored", () => {
  const marked = [{ id: 13, name: "Ch. 3" }, { id: 12, name: "Ch. 2", bookmarked: true }, { id: 11, name: "Ch. 1" }];
  let r = R.open(5, marked, 11, "paged-rtl");
  assert.deepEqual(R.bookmarkPayload(r).body, { ids: [11], isBookmarked: true });
  r = R.reduce(r, { type: "bookmarked", chapterId: 11, bookmarked: true });
  assert.equal(r.chapters[r.index].bookmarked, true);
  assert.deepEqual(R.bookmarkPayload(r).body, { ids: [11], isBookmarked: false }, "a second b takes it off");
  const two = R.reduce(r, { type: "chapter", delta: 1 });
  assert.deepEqual(R.bookmarkPayload(two).body, { ids: [12], isBookmarked: false }, "the chapter's own bookmark comes from the list");
});

test("a saved page goes to a folder per manga under ~/Pictures/Miharchy, named as Mihon names it", () => {
  const r = Object.assign(R.open(5, chapters, 12, "paged-rtl", false, "Kaguya: Love/War?"), { page: 4 });
  assert.deepEqual(R.pageTarget(r, "", "/home/u", "image/png"), { dir: "/home/u/Pictures/Miharchy/Kaguya_ Love_War_", name: "Kaguya_ Love_War_ - Ch. 2 - 5.png" });
  assert.equal(R.pageTarget(r, "/data/pics", "/home/u", "image/webp").dir, "/data/pics/Kaguya_ Love_War_", "the Save pages to setting wins");
  assert.equal(R.pageTarget(r, "", "/home/u", "").name.slice(-4), ".jpg", "no type reads as JPEG");
  assert.equal(R.validName("../.."), "_..", "no name climbs out of the folder");
  assert.equal(R.validName("..."), "_");
});

test("save and copy pass the paths as arguments, never inside the script", () => {
  const target = { dir: "/p/M $(rm -rf ~)", name: "a\"b.png" };
  // Capped.command puts six words before the command it runs.
  const inner = (argv) => argv.slice(6);
  const save = inner(R.saveCommand("/run/img", target));
  assert.deepEqual(save.slice(3), ["sh", target.dir, "/run/img", target.name]);
  assert.ok(!save[2].includes("rm -rf"));
  assert.deepEqual(inner(R.copyCommand("/run/img", "image/webp; charset=binary")).slice(3), ["sh", "image/webp", "/run/img"]);
  assert.match(inner(R.copyCommand("/run/img", ""))[2], /^\{ wl-copy --type "\$1" < "\$2"; \} 2>&1 && echo ok$/);
  assert.equal(R.pageResult("ok\n", "Page copied", "Copying failed"), "Page copied");
  assert.equal(R.pageResult("cp: No space left\n", "Saved", "Saving failed"), "Saving failed: cp: No space left");
  assert.equal(R.pageResult("", "Saved", "Saving failed"), "Saving failed: no output");
  assert.equal(R.pageResult("x".repeat(5000) + "\nok\n", "Saved", "Saving failed"), "Saving failed: too much output");
  assert.equal(inner(R.copyCommand("/run/img", "text/html"))[4], "image/jpeg", "a type that is no image reads as JPEG");
});

test("download ahead takes the next unread chapters after the one open, in reading order", () => {
  const list = [
    { id: 16, name: "Ch. 6" }, { id: 15, name: "Ch. 5", downloaded: true }, { id: 14, name: "Ch. 4", read: true },
    { id: 13, name: "Ch. 3" }, { id: 12, name: "Ch. 2" }, { id: 11, name: "Ch. 1" }
  ];
  const r = R.open(5, list, 12, "paged-rtl");
  assert.deepEqual(R.ahead(r, "2").map((c) => c.id), [13, 15], "a read chapter does not count");
  assert.deepEqual(R.ahead(r, "10").map((c) => c.id), [13, 15, 16], "no more than there are");
  assert.deepEqual(R.ahead(r, "0"), [], "off");
  const D = require("./load")("Downloads.js");
  assert.deepEqual(D.enqueuePayload(R.ahead(r, "3")).body.ids, [13, 16], "the one on disk is not queued again");
  assert.equal(D.enqueuePayload(R.ahead(R.open(5, list, 16, "paged-rtl"), "5")), null, "the last chapter queues nothing");
});

// Page sizes by URL, as ReaderView collects them; the pages at wideAt are
// double pages.
const sized = (r, wideAt) => Object.fromEntries(r.pages.map((u, i) => [u, wideAt.includes(i) ? { width: 1600, height: 1200 } : { width: 800, height: 1200 }]));
const turnIn = (r, delta, layout) => R.reduce(r, { type: "turn", delta, layout });

test("spreads show in right to left and left to right only: always, or while the window is wide", () => {
  assert.equal(R.dual("paged-rtl", "always", { width: 800, height: 1000 }), true);
  assert.equal(R.dual("paged-ltr", "wide", { width: 1600, height: 1000 }), true);
  assert.equal(R.dual("paged-ltr", "wide", { width: 800, height: 1000 }), false);
  assert.equal(R.dual("paged-rtl", "never", { width: 1600, height: 1000 }), false);
  assert.equal(R.dual("paged-vertical", "always", { width: 1600, height: 1000 }), false, "Mihon offers spreads for the horizontal pagers only");
  assert.equal(R.dual("webtoon", "always", { width: 1600, height: 1000 }), false);
  assert.ok(R.PANEL_KEYS.includes("dualPageView") && R.PANEL_KEYS.includes("dualPageSplit"));
});

test("spreads turn by their pages: the cover alone, then pairs, a wide page alone; back lands on the spread before", () => {
  let r = loaded(12, 7);
  const layout = { dual: true, split: false, sizes: sized(r, [3]) };
  const seen = [r.page];
  for (let i = 0; i < 4; i++) { r = turnIn(r, 1, layout); seen.push(r.page); }
  assert.deepEqual(seen, [0, 1, 3, 4, 6], "0 | 1 2 | 3 (wide) | 4 5 | 6");
  assert.equal(R.spreadAt(r, 6, layout), 1, "the last page has no partner");
  assert.equal(r.read, true);
  const back = [];
  for (let i = 0; i < 4; i++) { r = turnIn(r, -1, layout); back.push(r.page); }
  assert.deepEqual(back, [4, 3, 1, 0]);
  assert.equal(R.turnTo(loaded(12, 7), -1, layout), null, "before the first page is the chapter before");
  assert.equal(R.spreadAt(loaded(12, 7), 1, { dual: true, sizes: {} }), 2, "a page not loaded yet pairs");
  assert.deepEqual([turnIn(loaded(12, 7), 1).page, turnIn(turnIn(loaded(12, 7), 1), 1).page], [1, 2], "no layout: one page at a time");
});

test("the spread that ends on the last page reads the chapter", () => {
  let r = loaded(12, 5);
  const layout = { dual: true, split: false, sizes: sized(r, []) };
  r = turnIn(turnIn(r, 1, layout), 1, layout);
  assert.deepEqual([r.page, r.read], [3, true], "3 and 4 show: 4 is the last");
  assert.deepEqual(R.savePayload(r).body, { ids: [12], lastPageRead: 3, isRead: true });
  const reopened = loaded(12, 5, { lastPageRead: 3 });
  assert.equal(reopened.read, false, "opened on the spread before the last page");
  const past = R.reduce(reopened, { type: "turn", delta: 1, layout, always: true });
  assert.deepEqual([past.transition && past.transition.dir, past.read], ["next", true], "reading on past it marks the chapter read");
  assert.equal(R.savePayload(past).body.isRead, true);
});

test("a wide page splits in two halves outside spreads, turned half by half", () => {
  let r = loaded(12, 4, { lastPageRead: 1 });
  const layout = { dual: false, split: true, sizes: sized(r, [2]) };
  const seen = [];
  for (let i = 0; i < 3; i++) { r = turnIn(r, 1, layout); seen.push([r.page, r.half]); }
  assert.deepEqual(seen, [[2, 0], [2, 1], [3, 0]]);
  const back = [];
  for (let i = 0; i < 3; i++) { r = turnIn(r, -1, layout); back.push([r.page, r.half]); }
  assert.deepEqual(back, [[2, 1], [2, 0], [1, 0]], "back onto a split page shows its second half first");
  assert.equal(R.splits(Object.assign({}, r, { page: 2 }), Object.assign({}, layout, { dual: true })), false, "a spread shows a wide page whole");
  assert.equal(R.splits(Object.assign({}, r, { page: 2 }), Object.assign({}, layout, { split: false })), false);
});

test("a spread sits in the middle, the first page on the right in right to left", () => {
  const view = { width: 1600, height: 1000 };
  const at = (mode) => Object.assign(loaded(12, 7, {}, mode), { page: 1 });
  const rtl = at("paged-rtl");
  const layout = { dual: true, split: false, sizes: sized(rtl, []) };
  const s = R.spread(rtl, layout, "screen", view, 1);
  const w = 800 * (1000 / 1200);
  assert.deepEqual(s.items.map((i) => [i.page, i.x, i.width, i.height]), [[1, 800, w, 1000], [2, 800 - w, w, 1000]]);
  assert.deepEqual([s.width, s.height, s.pagesWidth], [1600, 1000, 2 * w]);
  const ltr = R.spread(at("paged-ltr"), layout, "screen", view, 1);
  assert.deepEqual(ltr.items.map((i) => [i.page, i.x]), [[1, 800 - w], [2, 800]]);
  assert.equal(R.spread(rtl, layout, "screen", view, 2).width, 4 * w, "a zoomed spread runs past the view");
});

test("a split page shows the half read first: the left in left to right, the right in right to left", () => {
  const view = { width: 1600, height: 1000 };
  const at = (mode, half) => Object.assign(loaded(12, 4, {}, mode), { page: 2, half });
  const layout = (r) => ({ dual: false, split: true, sizes: sized(r, [2]) });
  const half = (mode, h) => { const r = at(mode, h); return R.spread(r, layout(r), "screen", view, 1).items[0]; };
  const w = Math.round(800 * (1000 / 1200));
  const left = { x: 0, y: 0, width: w, height: 1000 };
  const right = { x: w, y: 0, width: w, height: 1000 };
  assert.deepEqual([half("paged-ltr", 0).width, half("paged-ltr", 0).sourceHeight, half("paged-ltr", 0).clip], [800 * (1000 / 1200), 1000, left], "decoded at the view's height, clipped to one half");
  assert.deepEqual(half("paged-ltr", 1).clip, right);
  assert.deepEqual(half("paged-rtl", 0).clip, right);
  assert.deepEqual(half("paged-rtl", 1).clip, left);
});

// Crop borders: what ReaderView's analysis found for each page by URL
// (Scan.analyze), on a 1000 x 1000 view.
const square = { width: 1000, height: 1000 };
const scanned = (r, box, halves) => Object.fromEntries(r.pages.map((u) => [u, { page: box, strip: box && { x: box.x, y: 0, width: box.width, height: 1 }, halves: halves || null }]));
const tenth = { x: 0.1, y: 0.1, width: 0.8, height: 0.8 };

test("crop borders shows a page's box: fitted by the box's own shape, decoded so the box fills the page shown", () => {
  const r = loaded(12, 4, {}, "paged-ltr");
  const large = Object.fromEntries(r.pages.map((u) => [u, { width: 1600, height: 2400 }]));
  const it = R.spread(r, { sizes: large, crops: scanned(r, tenth) }, "screen", square, 1).items[0];
  assert.deepEqual([Math.round(it.width), Math.round(it.height)], [667, 1000], "1280 x 1920 of the page fits by its height");
  assert.deepEqual([it.sourceWidth, it.sourceHeight], [0, 1250], "the whole page decodes 1250 high, so its box is 1000");
  assert.deepEqual(it.clip, { x: 83, y: 125, width: 667, height: 1000 }, "in the decoded page's pixels, as sourceClipRect takes them");
  const small = R.spread(r, { sizes: sized(r, []), crops: scanned(r, tenth) }, "screen", square, 1).items[0];
  assert.deepEqual([Math.round(small.width), Math.round(small.height)], [667, 1000], "640 x 960 of the 800 x 1200 page fits by its height");
  assert.deepEqual([small.sourceWidth, small.sourceHeight], [0, 0], "Qt never upscales past 1200 high: decode at natural size");
  assert.deepEqual(small.clip, { x: 80, y: 120, width: 640, height: 960 }, "clip stays in natural pixels");
  const off = R.spread(r, { sizes: sized(r, []), crops: null }, "screen", square, 1).items[0];
  assert.deepEqual([off.clip, off.sourceHeight, off.height], [null, 1000, 1000], "the setting off: the page whole");
  const none = R.spread(r, { sizes: sized(r, []), crops: scanned(r, null) }, "screen", square, 1).items[0];
  assert.equal(none.clip, null, "no margin, a text page, or a failed analysis: the page whole");
  const failed = R.spread(r, { sizes: sized(r, []), crops: { [r.pages[0]]: { failed: true } } }, "screen", square, 1).items[0];
  assert.equal(failed.clip, null);
});

test("crop borders splits a wide page first, then crops each half by its own box", () => {
  const r = Object.assign(loaded(12, 4, {}, "paged-ltr"), { page: 2, half: 1 });
  const halves = [{ x: 0.05, y: 0.1, width: 0.4, height: 0.8 }, { x: 0.55, y: 0.05, width: 0.4, height: 0.9 }];
  const layout = { split: true, sizes: sized(r, [2]), crops: scanned(r, tenth, halves) };
  const it = R.spread(r, layout, "screen", square, 1).items[0];
  assert.deepEqual([Math.round(it.width), Math.round(it.height), it.sourceHeight], [593, 1000, 1111], "640 x 1080 of the 1600 x 1200 page");
  assert.deepEqual(it.clip, { x: 815, y: 56, width: 593, height: 1000 }, "the right half's box, read second in left to right");
  const pair = { dual: true, sizes: sized(r, []), crops: scanned(r, tenth) };
  const spread = R.spread(Object.assign({}, r, { page: 1 }), pair, "screen", square, 1);
  const box = { x: 63, y: 94, width: 500, height: 750 };
  assert.deepEqual(spread.items.map((i) => i.clip), [box, box], "then each page of a spread by its own box, in half the view");
});

test("a page not shown decodes as it would show alone, box and all, so it shows at once", () => {
  const r = loaded(12, 4, {}, "paged-ltr");
  const layout = { sizes: sized(r, []), crops: scanned(r, tenth) };
  const shown = R.spread(Object.assign({}, r, { page: 3 }), layout, "screen", square, 1).items[0];
  const { width, height, sourceWidth, sourceHeight, clip, turn } = shown;
  assert.deepEqual(R.alone(r, 3, layout, "screen", square, 1), { width, height, sourceWidth, sourceHeight, clip, turn });
});

test("the webtoon strip crops the left and right of each page at the strip's width", () => {
  const p = R.place({ width: 800, height: 1200 }, { x: 0.1, y: 0, width: 0.8, height: 1 }, "width", { width: 640, height: 1000 }, 1);
  assert.deepEqual([p.width, p.height, p.sourceWidth, p.clip], [640, 1200, 800, { x: 80, y: 0, width: 640, height: 1200 }]);
  assert.equal(R.place({ width: 0, height: 0 }, null, "width", { width: 640, height: 1000 }, 1).clip, null, "a page not read yet: whole");
});

test("crop borders on a small page caps decode to natural pixels so the clip stays inside the image", () => {
  const small = { width: 400, height: 600 };
  const view = { width: 1280, height: 800 };
  const screen = R.place(small, tenth, "screen", view, 1);
  assert.deepEqual([Math.round(screen.width), Math.round(screen.height)], [533, 800], "fitted display size scales up to fill the screen");
  assert.deepEqual([screen.sourceWidth, screen.sourceHeight], [0, 0], "Qt never upscales on decode: decode at natural size");
  assert.deepEqual(screen.clip, { x: 40, y: 60, width: 320, height: 480 }, "clip stays in natural pixels");

  const width = R.place(small, tenth, "width", view, 1);
  assert.deepEqual([Math.round(width.width), Math.round(width.height)], [1280, 1920], "fitted display size fills the width");
  assert.deepEqual([width.sourceWidth, width.sourceHeight], [0, 0], "width fit on a small page decodes at natural size");
  assert.deepEqual(width.clip, { x: 40, y: 60, width: 320, height: 480 }, "width fit clip stays in natural pixels");

  const height = R.place(small, tenth, "height", view, 1);
  assert.deepEqual([height.sourceWidth, height.sourceHeight], [0, 0]);
  assert.deepEqual(height.clip, { x: 40, y: 60, width: 320, height: 480 });

  const big = { width: 2000, height: 3000 };
  const bigScreen = R.place(big, tenth, "screen", view, 1);
  assert.deepEqual([bigScreen.sourceWidth, bigScreen.sourceHeight], [0, 1000], "a large page still downscales");
  assert.deepEqual(bigScreen.clip, { x: 67, y: 100, width: 533, height: 800 });

  const bigZoom = R.place(big, tenth, "width", view, 2);
  assert.deepEqual([bigZoom.sourceWidth, bigZoom.sourceHeight], [0, 0], "zooming past natural size caps decode to natural pixels");
  assert.deepEqual(bigZoom.clip, { x: 200, y: 300, width: 1600, height: 2400 });

  const unknown = R.place({ width: 0, height: 0 }, tenth, "screen", view, 1);
  assert.deepEqual([unknown.sourceWidth, unknown.sourceHeight, unknown.clip], [0, 0, null], "unknown natural size decodes whole so the real size is measured");
});

test("a page is analyzed until it has a result: a failure, as a file emptied by a fast turn, is tried again as the page shows again", () => {
  const u = "/api/v1/manga/5/chapter/12/page/0";
  assert.equal(R.scanDue({}, u), true, "never analyzed");
  assert.equal(R.scanDue({ [u]: { failed: true, ms: 0 } }, u), true, "failed: due again");
  assert.equal(R.scanDue({ [u]: { page: null, strip: null, halves: null, ms: 30 } }, u), false, "a result, a whole page too, stays");
});

test("crop borders is a Settings row per kind of reading mode, on for paged and off for webtoon, in the reader's panel", () => {
  const S = require("./load")("Settings.js");
  const row = (k) => S.ROWS.find((r) => r.key === k);
  assert.deepEqual([row("cropBordersPaged").label, row("cropBordersPaged").default], ["Crop borders (paged)", true]);
  assert.deepEqual([row("cropBordersWebtoon").label, row("cropBordersWebtoon").default], ["Crop borders (webtoon)", false]);
  assert.ok(R.PANEL_KEYS.includes("cropBordersPaged") && R.PANEL_KEYS.includes("cropBordersWebtoon"));
});

test("auto levels gives each page shown its own levels, a split page its half's, with crop borders on or off", () => {
  const r = Object.assign(loaded(12, 4, {}, "paged-ltr"), { page: 2, half: 1 });
  const mud = { black: 60, white: 190 };
  const scans = Object.fromEntries(r.pages.map((u, i) => [u, { page: null, strip: null, halves: null, levels: { page: i === 3 ? null : mud, strip: null, halves: [null, { black: 30, white: 200 }] } }]));
  const split = R.spread(r, { split: true, sizes: sized(r, [2]), crops: null, levels: scans }, "screen", square, 1).items[0];
  assert.deepEqual(split.levels, { black: 30, white: 200 }, "the right half, read second in left to right");
  const pair = R.spread(Object.assign({}, r, { page: 2 }), { dual: true, sizes: sized(r, []), crops: scans, levels: scans }, "screen", square, 1);
  assert.deepEqual(pair.items.map((i) => i.levels), [mud, null], "facing pages each by their own scan");
  assert.equal(R.spread(r, { split: true, sizes: sized(r, [2]), levels: null }, "screen", square, 1).items[0].levels, null, "the setting off");
  assert.equal(R.spread(r, { sizes: sized(r, []), levels: { [r.pages[2]]: { failed: true } } }, "screen", square, 1).items[0].levels, null, "a failed analysis");
});

test("auto levels is a Settings row, on by default, in the reader's panel", () => {
  const S = require("./load")("Settings.js");
  const row = S.ROWS.find((r) => r.key === "autoLevels");
  assert.deepEqual([row.label, row.type, row.default, row.store], ["Auto levels", "bool", true, "meta"]);
  assert.ok(R.PANEL_KEYS.includes("autoLevels"));
});

// Catch-up (GLOSSARY.md): a peek reads at most this many chapters of one
// manga in a row. The limit comes with each turn, as the setting is now.
const peekAt = (id, o) => R.open(5, chapters, id, "paged-ltr", (o || {}).incognito, "", (o || {}).peek !== false);
const finish = (r, id, o) => readOn(R.reduce(R.reduce(r, { type: "pages", reply: pages(id, 2), config }), { type: "goto", page: 1 }), Object.assign({ always: true, catchUp: "2" }, o));

test("a peek stops on the transition page after Catch-up chapters; a turn on stays, a turn back and on again stops again", () => {
  const first = finish(peekAt(11), 11);
  assert.equal(R.caughtUp(first), 0, "one chapter: the transition page as usual");
  const stop = finish(readOn(first, { catchUp: "2" }), 12);
  assert.equal(R.caughtUp(stop), 2);
  assert.equal(R.chapterId(stop), 12);
  assert.equal(readOn(stop, { catchUp: "2" }), stop, "a turn on stays on the page");
  const again = readOn(R.reduce(stop, { type: "turn", delta: -1 }), { always: true, catchUp: "2" });
  assert.equal(R.caughtUp(again), 2, "the chapter finished counts once");
  assert.deepEqual(R.transitionLines(stop.transition, "Blue Lock"), [
    { caughtUp: "Caught up on 2 chapters" },
    { label: "Finished", chapter: stop.chapters[1] },
    { label: "Next in Up next", manga: "Blue Lock" }
  ]);
  assert.deepEqual(R.transitionLines(stop.transition, null)[2], { none: "Nothing else is up next" });
  assert.deepEqual(R.transitionLines(stop.transition, undefined)[2], { none: "Looking up Up next" });
});

test("with always show off a peek goes straight on, and still stops at Catch-up", () => {
  const on = finish(peekAt(11), 11, { always: false });
  assert.equal(R.chapterId(on), 12, "straight on");
  const stop = finish(on, 12, { always: false });
  assert.equal(R.caughtUp(stop), 2);
  assert.equal(R.chapterId(stop), 12);
});

test("c continues the manga past the stop and lifts it for the rest of the peek", () => {
  const stop = finish(readOn(finish(peekAt(11), 11), { catchUp: "2" }), 12);
  const on = R.reduce(stop, { type: "continue" });
  assert.equal(R.chapterId(on), 13);
  assert.equal(R.caughtUp(finish(on, 13)), 0, "no stop after the third chapter");
  const notCaught = finish(peekAt(11), 11);
  assert.equal(R.reduce(notCaught, { type: "continue" }), notCaught, "c does nothing before the stop");
});

test("Catch-up off, a normal window and ] never stop; incognito counts", () => {
  const read2 = (r, o) => finish(readOn(finish(r, 11, o), o), 12, o);
  assert.equal(R.caughtUp(read2(peekAt(11), { catchUp: "0" })), 0, "off");
  assert.equal(R.caughtUp(read2(peekAt(11, { peek: false }))), 0, "a normal window");
  assert.equal(R.caughtUp(read2(peekAt(11, { incognito: true }))), 2, "incognito: finished in the reader, not by read flags");
  const skipped = finish(R.reduce(R.reduce(peekAt(11), { type: "pages", reply: pages(11, 2), config }), { type: "chapter", delta: 1 }), 12);
  assert.equal(R.caughtUp(skipped), 0, "] leaves a chapter unfinished");
});

test("Page Down and Page Up turn a page at once in the pager and scroll three quarters of the strip, as in Mihon", () => {
  for (const mode of ["paged-rtl", "paged-ltr", "paged-vertical"]) {
    const p = loaded(12, 5, {}, mode);
    assert.deepEqual(R.action(p, "reader.pageDown", false, false), { turn: 1 }, mode + ": no scroll first, unlike j");
    assert.deepEqual(R.action(p, "reader.pageUp", false, false), { turn: -1 }, mode);
  }
  const w = loaded(12, 5, {}, "webtoon");
  assert.deepEqual(R.action(w, "reader.pageDown", false, false), { scroll: 0.75 });
  assert.deepEqual(R.action(w, "reader.pageUp", false, false), { scroll: -0.75 });
  assert.deepEqual(R.action(w, "reader.pageDown", true, false), { turn: 1, chapter: true }, "at the end of the strip it reads on");
});

test("the next chapter loads ahead in the last five pages, on the transition to it, or at once after a downloaded chapter, as in Mihon", () => {
  const at = (r, page) => Object.assign({}, r, { page });
  const r = loaded(12, 10, {}, "paged-ltr");
  assert.equal(R.preload(at(r, 4)), null, "six pages from the end is too early");
  assert.equal(R.preload(at(r, 5)), 13, "page 6 of 10 is in the last five");
  assert.equal(R.preload(at(r, 9)), 13);
  const t = R.reduce(at(r, 9), { type: "turn", delta: 1, always: true });
  assert.equal(t.transition.dir, "next");
  assert.equal(R.preload(t), 13, "the transition to the next chapter");
  assert.equal(R.preload(R.reduce(at(r, 0), { type: "turn", delta: -1, always: true })), null, "the transition back loads nothing ahead");
  assert.equal(R.preload(R.open(5, chapters, 12, "paged-ltr")), null, "nothing before the pages are in");
  assert.equal(R.preload(at(loaded(13, 10, {}, "paged-ltr"), 9)), null, "the last chapter has no next");
  const downloaded = chapters.map((c) => Object.assign({}, c, { downloaded: c.id === 12 }));
  const d = R.reduce(R.open(5, downloaded, 12, "paged-ltr"), { type: "pages", reply: pages(12, 10), config });
  assert.equal(R.preload(d), 13, "a downloaded chapter loads the next one at once");
});

test("the preloaded page is the one the turn into the next chapter opens on", () => {
  const r = Object.assign({}, loaded(12, 10, {}, "paged-ltr"), { page: 9 });
  const url = (o) => R.preloadedPage(r, pages(13, 10, o), config);
  assert.equal(url({}), "http://127.0.0.1:4590/api/v1/manga/5/chapter/13/page/0", "an unread chapter opens on its first page");
  assert.equal(url({ lastPageRead: 7 }), "http://127.0.0.1:4590/api/v1/manga/5/chapter/13/page/7", "a started one where it was left");
  assert.equal(url({ isRead: true, lastPageRead: 7 }), "http://127.0.0.1:4590/api/v1/manga/5/chapter/13/page/0", "a read one from the start");
  const turned = R.reduce(R.reduce(r, { type: "turn", delta: 1, always: true }), { type: "turn", delta: 1, always: true });
  assert.equal(R.chapterId(turned), 13);
  const landed = R.reduce(turned, { type: "pages", reply: pages(13, 10, { lastPageRead: 7 }), config });
  assert.equal(landed.pages[landed.page], url({ lastPageRead: 7 }), "the turn opens that page");
  assert.equal(R.preloadedPage(r, ok({ pages: [], chapter: { id: 13 } }), config), "", "no pages, nothing to hold");
  assert.deepEqual(R.listPayload(r, 13, true), { route: "chapter.pages", body: { id: 13, background: true } }, "next-chapter preload marks background");
  assert.deepEqual(R.listPayload(Object.assign({}, r, { incognito: true }), 13, true), { route: "chapter.pages", body: { id: 13, private: true, background: true } }, "incognito preload keeps both flags");
  assert.deepEqual(R.listPayload(r, 13), { route: "chapter.pages", body: { id: 13 } }, "interactive load has no background flag");
});

test("the native surface draws a chapter of core's page URLs in every mode, and no other page", () => {
  const core = (id, n) => ok({ pages: Array.from({ length: n }, (_, i) => "/api/page/" + id + "/" + i), chapter: { id, isRead: false, lastPageRead: 0 } });
  const r = Object.assign({}, R.reduce(R.open(5, chapters, 12, "paged-ltr"), { type: "pages", reply: core(12, 10), config }), { page: 3 });
  const at = (o) => R.nativeChapter(Object.assign({}, r, o), config);
  assert.deepEqual(at({}), { chapter: 12, count: 10 });
  assert.deepEqual([at({ mode: "paged-rtl" }), at({ mode: "paged-vertical" })], [{ chapter: 12, count: 10 }, { chapter: 12, count: 10 }]);
  assert.equal(at({}), at({ page: 7 }), "a turn keeps the same object: no URL compared again");
  assert.deepEqual([at({ mode: "webtoon" }), at({ mode: "continuous-vertical" })], [{ chapter: 12, count: 10 }, { chapter: 12, count: 10 }], "the strips too");
  assert.equal(at({ state: "loading" }), null, "nothing before the pages are in");
  assert.equal(R.nativeChapter(r, { url: "http://127.0.0.1:9" }), null, "pages on another core");
  assert.equal(at({ pages: r.pages.slice(0, 9).concat(["https://example.org/p.jpg"]) }), null, "a page that is not core's");
  assert.equal(R.nativeChapter(loaded(12, 10, {}, "paged-ltr"), config), null, "pages under another path");
});

test("a spread item names the part of its page it shows, once the page's size is known", () => {
  const r = loaded(12, 4, {}, "paged-ltr");
  const it = (layout) => R.spread(r, layout, "screen", square, 1).items[0];
  assert.deepEqual(it({ sizes: sized(r, []), crops: scanned(r, tenth) }).part, tenth, "the crop box");
  assert.equal(it({ sizes: sized(r, []), crops: null }).part, null, "the whole page");
  assert.equal(it({ sizes: {}, crops: scanned(r, tenth) }).part, null, "a size not known yet lays the whole page out");
  const split = Object.assign(loaded(12, 4, {}, "paged-ltr"), { page: 2, half: 1 });
  assert.deepEqual(R.spread(split, { dual: false, split: true, sizes: sized(split, [2]) }, "screen", square, 1).items[0].part, { x: 0.5, y: 0, width: 0.5, height: 1 }, "a split half");
});

test("a page the native surface could not load is named in the problem text while it is laid out", () => {
  const items = [{ page: 3 }, { page: 4 }];
  assert.equal(R.nativeProblem({}, items), "");
  assert.equal(R.nativeProblem({ 4: "HTTP 500" }, items), "Page 5 did not load: HTTP 500. r tries again");
  assert.equal(R.nativeProblem({ 9: "HTTP 500" }, items), "", "a page not shown says nothing");
});

test("the cover saves beside the pages, to Save pages to, and copies as an image (#437)", () => {
  const fs = require("node:fs"), os = require("node:os"), path = require("node:path"), { execFileSync } = require("node:child_process");
  assert.deepEqual(R.coverTarget("Kaguya: Love/War?", "", "/home/u", "image/png"), { dir: "/home/u/Pictures/Miharchy/Kaguya_ Love_War_", name: "Kaguya_ Love_War_ - cover.png" });
  assert.equal(R.coverTarget("M", "/data/pics", "/home/u", "image/webp").dir, "/data/pics/M", "the Save pages to setting wins");
  assert.equal(R.coverTarget("", "", "/h", "").name, "Manga - cover.jpg");
  // The commands run: save writes the file shown into the folder; copy hands its bytes and type to wl-copy.
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "cover-"));
  const shown = path.join(tmp, "shown");
  fs.writeFileSync(shown, "PNGBYTES");
  const run = (argv, env) => execFileSync(argv[0], argv.slice(1), { env: Object.assign({}, process.env, env) }).toString();
  const target = R.coverTarget("M", path.join(tmp, "saved"), "/h", "image/png");
  assert.equal(R.pageResult(run(R.saveCommand(shown, target)), "Saved", "Saving failed"), "Saved");
  assert.equal(fs.readFileSync(path.join(tmp, "saved/M/M - cover.png"), "utf8"), "PNGBYTES");
  fs.mkdirSync(path.join(tmp, "bin"));
  fs.writeFileSync(path.join(tmp, "bin/wl-copy"), '#!/bin/sh\necho "$2" > "$CLIP.type"; cat > "$CLIP"\n', { mode: 0o755 });
  const clip = path.join(tmp, "clip");
  assert.equal(R.pageResult(run(R.copyCommand(shown, "image/png"), { PATH: path.join(tmp, "bin") + ":" + process.env.PATH, CLIP: clip }), "Cover copied", "Copying failed"), "Cover copied");
  assert.equal(fs.readFileSync(clip, "utf8"), "PNGBYTES");
  assert.equal(fs.readFileSync(clip + ".type", "utf8").trim(), "image/png");
  fs.rmSync(tmp, { recursive: true });
});

test("the look draws nothing by default, and each row turns on its part (#441)", () => {
  const S = require("./load")("Settings.js");
  const values = S.initial().values;
  const off = { dim: 0, tint: "", grayscale: false, invert: false, vibrance: 0, sharpen: 0, gain: 1, rgba: [0, 0, 0, 0], mode: 0, sat: 1, shader: false };
  assert.deepEqual(R.look(values), off, "all off: no overlay, no layer");
  const on = Object.assign({}, values, { readerDim: "40", tintColor: "#FF9800", tintAlpha: "30", grayscale: true, invertColors: true });
  assert.deepEqual(R.look(on), { dim: 0.4, tint: "#4dff9800", grayscale: true, invert: true, vibrance: 0, sharpen: 0, gain: 0.6, rgba: [1, 152 / 255, 0, 77 / 255], mode: 1, sat: 0, shader: true }, "Qt's #AARRGGBB, 30% is 0x4d");
  assert.equal(R.look(Object.assign({}, values, { tintColor: "#2962ff", tintAlpha: "80" })).tint, "#cc2962ff");
  for (const key of ["readerDim", "tintColor", "tintAlpha", "grayscale", "invertColors"]) {
    assert.ok(R.PANEL_KEYS.includes(key), key + " is in the reader's settings panel");
  }
});

test("vibrance, sharpen and the smart background are off by default and clamp (reader visuals)", () => {
  assert.deepEqual([R.look({ vibrance: "40", sharpen: "100" }).vibrance, R.look({ vibrance: "40", sharpen: "100" }).sharpen], [0.4, 1]);
  assert.equal(R.look({ vibrance: "250" }).vibrance, 1, "strength stops at 100%");
  assert.equal(R.look({ sharpen: "-5" }).sharpen, 0);
  assert.equal(R.look({ sharpen: "off" }).sharpen, 0);
  for (const key of ["vibrance", "sharpen", "smartBackground"]) assert.ok(R.PANEL_KEYS.includes(key), key);
  assert.equal(R.background("black", "#1a1b26", "#fafafa"), "#fafafa", "a picked color wins");
  assert.equal(R.background("white", "#1a1b26", ""), "#ffffff", "none picked: the theme's choice");
  assert.equal(R.background("theme", "#1a1b26", undefined), "#1a1b26");
});

test("the look clamps what it cannot draw: no full black, no tint without a color or a strength", () => {
  assert.equal(R.look({ readerDim: "100" }).dim, 0.75, "Mihon's brightness stops at -75%");
  assert.deepEqual([R.look({ readerDim: "-20" }).dim, R.look({ readerDim: "-20" }).gain, R.look({ readerDim: "-500" }).gain], [0, 1.2, 2], "below 0 brightens, to +100%");
  assert.equal(R.look({ readerDim: "dark" }).dim, 0);
  assert.equal(R.look({ tintColor: "off", tintAlpha: "50" }).tint, "");
  assert.equal(R.look({ tintColor: "#ff0000", tintAlpha: "0" }).tint, "");
  assert.equal(R.look({ tintColor: "#ff0000", tintAlpha: "250" }).tint, "#ffff0000", "strength stops at opaque");
  assert.equal(R.look({ tintColor: "#ff0000", tintAlpha: "2" }).tint, "#05ff0000", "a low alpha keeps two digits");
  assert.equal(R.look({ tintColor: "red", tintAlpha: "50" }).tint, "", "only #RRGGBB");
  assert.equal(R.look({ grayscale: "true", invertColors: 1 }).grayscale, false, "only a real true turns them on");
});

test("each tap zone layout maps Mihon's regions, paged and in the strip (#442)", () => {
  const at = (mode, layout, x, y, invert) => R.tapZone(mode, x, y, 1000, 1000, { tapZonesPaged: layout, tapZonesWebtoon: layout, tapInvertPaged: invert, tapInvertWebtoon: invert });
  const grid = (mode, layout, invert) => [100, 500, 900].map((y) => [100, 500, 900].map((x) => at(mode, layout, x, y, invert)));
  const U = "reader.halfUp", D = "reader.halfDown", L = "reader.left", Rt = "reader.right";
  assert.deepEqual(grid("paged-rtl", "l"), [[U, U, U], [U, null, D], [D, D, D]]);
  assert.deepEqual(grid("paged-rtl", "kindle"), [[null, null, null], [U, D, D], [U, D, D]], "the top third is Mihon's menu");
  assert.deepEqual(grid("paged-rtl", "edge"), [[D, null, D], [D, null, D], [D, U, D]]);
  assert.deepEqual(grid("paged-rtl", "rightLeft"), [[L, null, Rt], [L, null, Rt], [L, null, Rt]]);
  assert.deepEqual(grid("paged-rtl", "disabled"), [[null, null, null], [null, null, null], [null, null, null]]);
  assert.deepEqual(grid("webtoon", "rightLeft"), [[U, null, D], [U, null, D], [U, null, D]], "the strip scrolls for left and right");
  assert.deepEqual(grid("continuous-vertical", "edge"), grid("paged-vertical", "edge"));
  assert.deepEqual(grid("paged-ltr", "unknown"), grid("paged-ltr", "disabled"), "an unknown layout clicks nothing");
});

test("default tap zones are right and left for the side-to-side modes and L elsewhere (#442)", () => {
  const S = require("./load")("Settings.js");
  const values = S.initial().values;
  for (const mode of R.MODES) {
    for (const [x, y] of [[0, 0], [329, 500], [330, 500], [659, 500], [660, 500], [999, 999], [500, 329], [500, 660], [100, 500]]) {
      const layout = mode === "paged-rtl" || mode === "paged-ltr" ? "rightLeft" : "l";
      const group = R.strip(mode) ? { tapZonesWebtoon: layout } : { tapZonesPaged: layout };
      assert.equal(R.tapZone(mode, x, y, 1000, 1000, values), R.tapZone(mode, x, y, 1000, 1000, group), mode + " " + x + "," + y);
      assert.equal(R.tapZone(mode, x, y, 1000, 1000, values), R.tapZone(mode, x, y, 1000, 1000), "no values reads as the defaults");
    }
  }
});

test("the reading direction decides where a right and left click reads on (#442)", () => {
  const on = (mode, x, values) => R.action(loaded(12, 5, {}, mode), R.tapZone(mode, x, 400, 1000, 800, values), true, true);
  assert.deepEqual(on("paged-rtl", 100), { turn: 1 });
  assert.deepEqual(on("paged-ltr", 900), { turn: 1 });
  const flip = { tapInvertPaged: "horizontal" };
  assert.deepEqual(on("paged-rtl", 900, flip), { turn: 1 }, "inverted, right to left reads on from the right");
  assert.deepEqual(on("paged-ltr", 100, flip), { turn: 1 });
  assert.deepEqual(on("paged-rtl", 100, flip), { turn: -1 });
  const kindle = { tapZonesPaged: "kindle" };
  assert.deepEqual(R.action(loaded(12, 5, {}, "paged-rtl"), R.tapZone("paged-rtl", 900, 500, 1000, 1000, kindle), true, true), { turn: 1 }, "next reads on in either direction");
  assert.deepEqual(R.action(loaded(12, 5, {}, "paged-ltr"), R.tapZone("paged-ltr", 900, 500, 1000, 1000, kindle), true, true), { turn: 1 });
});

test("inverting mirrors the zones at their edges and corners, and each group reads its own rows (#442)", () => {
  const z = (mode, x, y, values) => R.tapZone(mode, x, y, 1000, 1000, values);
  const both = { tapZonesPaged: "kindle", tapInvertPaged: "both" };
  assert.equal(z("paged-rtl", 999, 999, both), null, "kindle's menu moves to the bottom");
  assert.equal(z("paged-rtl", 999, 0, both), "reader.halfUp", "prev moves to the top right");
  assert.equal(z("paged-rtl", 0, 0, both), "reader.halfDown", "next to the top left");
  const vertical = { tapZonesPaged: "l", tapInvertPaged: "vertical" };
  assert.equal(z("paged-vertical", 500, 0, vertical), "reader.halfDown");
  assert.equal(z("paged-vertical", 500, 999, vertical), "reader.halfUp");
  assert.equal(z("paged-vertical", 100, 500, vertical), "reader.halfUp", "a vertical flip keeps left and right");
  const horizontal = { tapInvertPaged: "horizontal" };
  assert.equal(z("paged-ltr", 0, 500, horizontal), "reader.right", "the left edge's first pixel is in the mirrored zone");
  assert.equal(z("paged-ltr", 339, 500, horizontal), "reader.right");
  assert.equal(z("paged-ltr", 340, 500, horizontal), null, "Mihon's mirrored edge, 1 - 0.66");
  assert.equal(z("paged-ltr", 669, 500, horizontal), null);
  assert.equal(z("paged-ltr", 670, 500, horizontal), "reader.left");
  assert.equal(z("paged-ltr", 999, 999, horizontal), "reader.left");
  assert.equal(z("webtoon", 100, 500, horizontal), "reader.halfUp", "the paged rows leave the strip alone");
  assert.equal(z("webtoon", 100, 500, { tapZonesPaged: "disabled" }), "reader.halfUp");
  assert.equal(z("paged-rtl", 100, 500, { tapZonesWebtoon: "disabled", tapInvertWebtoon: "both" }), "reader.left", "the webtoon rows leave paged alone");
  assert.equal(z("webtoon", 100, 500, { tapZonesWebtoon: "disabled" }), null, "disabled clicks nothing");
  assert.equal(z("webtoon", 500, 999, { tapZonesWebtoon: "l", tapInvertWebtoon: "vertical" }), "reader.halfUp");
});

test("the tap zone rows are in the reader's settings panel (#442)", () => {
  const S = require("./load")("Settings.js");
  const rows = R.panelRows(loaded(12, 5, {}, "paged-rtl"), S.initial().values);
  const text = (key) => rows.find((r) => r.key === key).text;
  assert.deepEqual(["tapZonesPaged", "tapInvertPaged", "tapZonesWebtoon", "tapInvertWebtoon"].map(text), ["Default", "None", "Default", "None"]);
});

// Split tall images (#447): page 2 is 800 x 8000, ten times as tall as wide.
const tallAt = (r, sizes) => Object.fromEntries(r.pages.map((u, i) => [u, sizes[i] || { width: 800, height: 1200 }]));
const tallLayout = (r, o) => Object.assign({ dual: false, split: false, splitTall: true, sizes: tallAt(r, { 2: { width: 800, height: 8000 } }) }, o);

test("a page splits only when more than three times as tall as wide, in parts at most twice as tall as wide", () => {
  const r = loaded(12, 4, {}, "paged-ltr");
  const parts = (size, o) => R.partsAt(r, 2, tallLayout(r, Object.assign({ sizes: tallAt(r, { 2: size }) }, o)));
  assert.equal(parts({ width: 800, height: 2400 }), 1, "exactly three times: whole");
  assert.equal(parts({ width: 800, height: 2401 }), 2, "just past it: two parts");
  assert.equal(parts({ width: 800, height: 8000 }), 5);
  assert.equal(parts({ width: 690, height: 60000 }), 44, "a very tall strip");
  assert.equal(parts({ width: 800, height: 1200 }), 1, "a normal page stays whole");
  assert.equal(parts({ width: 800, height: 8000 }, { splitTall: false }), 1, "the setting off");
  assert.equal(parts({ width: 800, height: 8000 }, { dual: true }), 1, "spreads show it whole");
  assert.equal(R.partsAt(r, 2, tallLayout(r, { sizes: {} })), 1, "not loaded yet: whole");
  assert.equal(parts({ width: 1600, height: 1200 }, { split: true }), 2, "a wide page still splits in halves");
});

test("a tall page turns part by part, and the saved page and page number stay the page's own", () => {
  let r = loaded(12, 4, { lastPageRead: 1 }, "paged-ltr");
  const layout = tallLayout(r);
  const seen = [];
  for (let i = 0; i < 6; i++) { r = turnIn(r, 1, layout); seen.push([r.page, r.half, R.savePayload(r).body.lastPageRead, r.read]); }
  assert.deepEqual(seen, [[2, 0, 2, false], [2, 1, 2, false], [2, 2, 2, false], [2, 3, 2, false], [2, 4, 2, false], [3, 0, 3, true]]);
  assert.equal(R.indicator(r, "screen", "60", 1, 0).split("   ")[0], "4 / 4", "the count stays the chapter's pages");
  r = turnIn(r, -1, layout);
  assert.deepEqual([r.page, r.half], [2, 4], "back onto it lands on its last part");
  assert.equal(R.indicator(r, "screen", "60", 1, 0).split("   ")[0], "3 / 4");
  r = turnIn(turnIn(turnIn(turnIn(turnIn(r, -1, layout), -1, layout), -1, layout), -1, layout), -1, layout);
  assert.deepEqual([r.page, r.half], [1, 0], "back past its first part");
});

test("each part of a tall page shows as a clip of the page, inside its crop", () => {
  const r = Object.assign(loaded(12, 4, {}, "paged-ltr"), { page: 2, half: 3 });
  const view = { width: 1600, height: 1000 };
  const it = R.spread(r, tallLayout(r), "screen", view, 1).items[0];
  assert.deepEqual(it.part, { x: 0, y: 0.6, width: 1, height: 0.2 }, "the fourth of five parts");
  assert.deepEqual([it.width, it.height, it.sourceHeight], [500, 1000, 5000], "the part fits the view; the whole page decodes five times its height");
  assert.deepEqual(it.clip, { x: 0, y: 3000, width: 500, height: 1000 });
  const box = { x: 0.1, y: 0.05, width: 0.8, height: 0.9 };
  const cropped = R.spread(r, tallLayout(r, { crops: scanned(r, box) }), "screen", view, 1).items[0];
  assert.deepEqual(cropped.part, { x: 0.1, y: 0.6, width: 0.8, height: 0.2 }, "Crop borders keeps its left and right");
  const whole = R.spread(Object.assign({}, r, { page: 1, half: 0 }), tallLayout(r), "screen", view, 1).items[0];
  assert.equal(whole.clip, null, "a normal page: no clip, as before");
});

test("turning split tall images off and on keeps the page, and the part where it can", () => {
  const r = Object.assign(loaded(12, 4, {}, "paged-ltr"), { page: 2, half: 3 });
  const view = { width: 1600, height: 1000 };
  const off = R.spread(r, tallLayout(r, { splitTall: false }), "screen", view, 1).items[0];
  assert.deepEqual([off.page, off.clip], [2, null], "off: the page whole");
  assert.deepEqual(R.turnTo(r, 1, tallLayout(r, { splitTall: false })), { page: 3, half: 0 }, "off: a turn goes on to the next page");
  assert.deepEqual(R.spread(r, tallLayout(r), "screen", view, 1).items[0].part.y, 0.6, "on again: the same part");
});

test("a chapter entered backwards opens on the last part of its tall last page", () => {
  const toEnd = R.reduce(Object.assign(R.open(5, chapters, 12, "paged-ltr"), { toEnd: true }), { type: "pages", reply: pages(12, 4), config });
  assert.equal(toEnd.page, 3);
  const layout = tallLayout(toEnd, { sizes: tallAt(toEnd, { 3: { width: 800, height: 8000 } }) });
  assert.deepEqual(R.spread(toEnd, layout, "screen", { width: 1600, height: 1000 }, 1).items[0].part.y, 0.8, "the fifth of five parts");
  assert.deepEqual(R.turnTo(toEnd, -1, layout), { page: 3, half: 3 });
});

test("a tall last page reads the chapter only on its last part", () => {
  let r = loaded(12, 4, { lastPageRead: 2 }, "paged-ltr");
  const layout = tallLayout(r, { sizes: tallAt(r, { 3: { width: 800, height: 8000 } }) });
  const read = [];
  for (let i = 0; i < 5; i++) { r = turnIn(r, 1, layout); read.push([r.page, r.half, r.read]); }
  assert.deepEqual(read, [[3, 0, false], [3, 1, false], [3, 2, false], [3, 3, false], [3, 4, true]]);
  assert.deepEqual(R.savePayload(r).body, { ids: [12], lastPageRead: 3, isRead: true });
});

// The pages each spread opens on, paging forward from the first and back from the last.
const starts = (n, wideAt, shift) => {
  const r0 = loaded(12, n);
  const layout = { dual: true, split: false, shift, sizes: sized(r0, wideAt) };
  const fwd = [r0.page];
  let r = r0;
  for (;;) { const t = R.turnTo(r, 1, layout); if (!t) break; r = R.reduce(r, { type: "turn", delta: 1, layout }); fwd.push(r.page); }
  const back = [r.page];
  for (;;) { const t = R.turnTo(r, -1, layout); if (!t) break; r = R.reduce(r, { type: "turn", delta: -1, layout }); back.push(r.page); }
  return { fwd, back: back.reverse() };
};

test("paging back gives the pairs paging forward gave, around wide pages, for odd and even counts, shifted or not", () => {
  const cases = [[], [1], [2], [4], [5], [6], [1, 2], [3, 4], [7, 8], [3], [9], [10], [1, 6, 11]];
  for (const n of [1, 2, 3, 6, 7, 8, 11, 12]) {
    for (const wideAt of cases) {
      for (const shift of [false, true]) {
        const w = wideAt.filter((i) => i < n);
        const { fwd, back } = starts(n, w, shift);
        assert.deepEqual(back, fwd, `${n} pages, wide ${JSON.stringify(w)}, shift ${shift}`);
      }
    }
  }
});

test("a wide page in the middle shows alone, and the page before it too: 0 | 1 2 | 3 | 4 | 5 6", () => {
  assert.deepEqual(starts(7, [4], false).fwd, [0, 1, 3, 4, 5]);
  assert.deepEqual(starts(7, [4], false).back, [0, 1, 3, 4, 5], "back did not pair 2 with 3");
  assert.deepEqual(starts(7, [1], false).fwd, [0, 1, 2, 4, 6], "a wide first page after the cover");
  assert.deepEqual(starts(7, [6], false).fwd, [0, 1, 3, 5, 6], "a wide last page");
});

test("spreadStart is the first page of the spread holding a page", () => {
  const never = () => false;
  assert.deepEqual([0, 1, 2, 3, 4, 5].map((p) => R.spreadStart(p, 6, never, false)), [0, 1, 1, 3, 3, 5]);
  assert.deepEqual([0, 1, 2, 3, 4, 5].map((p) => R.spreadStart(p, 6, never, true)), [0, 1, 2, 2, 4, 4]);
  assert.equal(R.pairsAt(1, 6, never, true), false, "shifted: the page after the cover shows alone");
});

const shiftIn = (r, dual) => R.reduce(r, { type: "shift", layout: { dual, split: false, sizes: sized(r, []) } });

test("the shift key moves the pairs by one page, again undoes it, and the page shown snaps to its spread", () => {
  let r = loaded(12, 8);
  const layout = (shift) => ({ dual: true, split: false, shift, sizes: sized(r, []) });
  assert.deepEqual([1, 3, 5].map((p) => R.spreadAt(r, p, layout(false))), [2, 2, 2]);
  r = turnIn(turnIn(turnIn(r, 1, layout(false)), 1, layout(false)), 1, layout(false));
  assert.equal(r.page, 5, "0 | 1 2 | 3 4 | 5 6");
  r = shiftIn(r, true);
  assert.equal(r.shifted, true);
  assert.equal(r.page, 4, "shifted: 0 | 1 | 2 3 | 4 5 | 6 7, and 5 is the second of 4 5");
  assert.deepEqual([1, 2, 4].map((p) => R.spreadAt(r, p, layout(true))), [1, 2, 2]);
  r = shiftIn(r, true);
  assert.equal(r.shifted, false, "again undoes it");
  assert.equal(r.page, 3, "4 is the second of 3 4");
});

test("the shift key does nothing outside two-page view, and not before the pages load", () => {
  const r = loaded(12, 8);
  assert.equal(shiftIn(r, false), r);
  assert.equal(R.reduce(r, { type: "shift" }), r, "no layout");
  const loading = R.open(5, chapters, 12, "paged-rtl");
  assert.equal(shiftIn(loading, true), loading);
});

test("the shift lasts for the chapter and resets when the chapter changes", () => {
  let r = shiftIn(loaded(12, 8), true);
  assert.equal(r.shifted, true);
  assert.equal(R.reduce(r, { type: "retry" }).shifted, true, "same chapter");
  r = R.reduce(r, { type: "chapter", delta: 1 });
  assert.equal(r.shifted, false, "the chapter after");
  r = R.reduce(shiftIn(loaded(12, 8), true), { type: "chapter", delta: -1 });
  assert.equal(r.shifted, false, "the chapter before");
  assert.equal(R.indicator(shiftIn(loaded(12, 8), true), "screen", "60"), "1 / 8   right to left   fit screen   pairs shifted");
});

test("the indicator names a paused auto-scroll, and only while it runs", () => {
  const r = loaded(12, 8);
  assert.equal(R.indicator(r, "screen", "60", 1, 1.5, true), "1 / 8   right to left   fit screen   auto 1.5x paused");
  assert.equal(R.indicator(r, "screen", "60", 1, 1.5, false), "1 / 8   right to left   fit screen   auto 1.5x");
  assert.equal(R.indicator(r, "screen", "60", 1, 0, true), "1 / 8   right to left   fit screen");
});

test("back from a page that is the second of its pair (a chapter opened on its last page) steps to the spread before the pair", () => {
  const r0 = loaded(12, 7);
  const layout = { dual: true, split: false, shift: false, sizes: sized(r0, []) };
  const last = R.reduce(r0, { type: "goto", page: 6 });
  assert.deepEqual(R.turnTo(last, -1, layout), { page: 3, half: 0 }, "0 | 1 2 | 3 4 | 5 6: not 5 6 again");
});

test("A: the edge probe queues each page as its file arrives, even while an earlier page's scan is pending", () => {
  const file = (n) => "file:///img/" + n;
  let queue = [];
  // Page A's file arrives, then page B's, before A's scan has stored anything.
  queue = R.edgeQueued(queue, {}, "u/a", file("a"));
  queue = R.edgeQueued(queue, {}, "u/b", file("b"));
  assert.deepEqual(queue.map((q) => [q.url, q.file]), [["u/a", file("a")], ["u/b", file("b")]], "each page keeps its own file");
  assert.equal(R.edgeQueued(queue, {}, "u/b", file("b")).length, 2, "one page is queued once");
  assert.equal(R.edgeQueued(queue, {}, "u/c", "").length, 2, "no file yet: nothing queued, so no color can land under the wrong page");
  assert.equal(R.edgeQueued(queue, { "u/c": { background: "" } }, "u/c", file("c")).length, 2, "a page with a color is not queued again");
});

test("B: the edge probe loads no page that already has a color", () => {
  assert.equal(R.edgeLoad({ "u/a": { background: "#fff" } }, "u/a"), "", "known page: no load");
  assert.equal(R.edgeLoad({ "u/a": { background: "" } }, "u/a"), "", "a theme pick is known too");
  assert.equal(R.edgeLoad({ "u/a": {} }, "u/b"), "u/b");
  assert.equal(R.edgeLoad({}, ""), "");
});

test("C: the held pick bridges pending pages and chapters, and a failed page or an opening reader clears it", () => {
  assert.equal(R.holdPick("#ffffff", undefined, false), "#ffffff", "pending: the last color stays");
  assert.equal(R.holdPick("#ffffff", "#0c0c10", false), "#0c0c10", "a new pick replaces it");
  assert.equal(R.holdPick("#ffffff", "", false), "", "a known theme pick replaces it");
  assert.equal(R.holdPick("#ffffff", undefined, true), "", "the reader opened or closed: nothing is held");
  assert.equal(R.holdPick("#ffffff", "#0c0c10", true), "#0c0c10", "opening on a page whose color is known: it shows at once, not the theme");
  assert.equal(R.holdPick("#0c0c10", "#0c0c10", true), "#0c0c10", "reopening with an unchanged pick keeps it");
  assert.equal(R.pickOf(undefined, undefined, "background", true), "", "a page that failed to load shows the theme");
  assert.equal(R.pickOf(undefined, undefined, "background", false), undefined, "an unread page is pending");
});

test("every Mihon tap-zone layout and inversion matches Mihon geometry for paged and webtoon, including top/bottom 48px edges", () => {
  const W = 1440, H = 900;
  const grid = (mode, layout, invert = "none") =>
    R.tapZoneGrid(mode, { tapZonesPaged: layout, tapInvertPaged: invert, tapZonesWebtoon: layout, tapInvertWebtoon: invert })
      .cells.map((c) => c.code).join("");

  // Default: Right & Left for RTL/LTR, L for vertical pager and webtoon/continuous-vertical
  assert.equal(grid("paged-rtl", "default"), "N·PN·PN·P");
  assert.equal(grid("paged-ltr", "default"), "P·NP·NP·N");
  assert.equal(grid("paged-vertical", "default"), "PPPP·NNNN");
  assert.equal(grid("webtoon", "default"), "PPPP·NNNN");
  assert.equal(grid("continuous-vertical", "default"), "PPPP·NNNN");

  // L layout and all 4 inversions
  assert.equal(grid("paged-rtl", "l", "none"), "PPPP·NNNN");
  assert.equal(grid("paged-rtl", "l", "horizontal"), "PPPN·PNNN");
  assert.equal(grid("paged-rtl", "l", "vertical"), "NNNP·NPPP");
  assert.equal(grid("paged-rtl", "l", "both"), "NNNN·PPPP");
  assert.equal(grid("webtoon", "l", "both"), "NNNN·PPPP");

  // Kindle layout and inversions
  assert.equal(grid("paged-rtl", "kindle", "none"), "···PNNPNN");
  assert.equal(grid("paged-rtl", "kindle", "horizontal"), "···NNPNNP");
  assert.equal(grid("paged-rtl", "kindle", "vertical"), "PNNPNN···");
  assert.equal(grid("paged-rtl", "kindle", "both"), "NNPNNP···");

  // Edge layout and inversions
  assert.equal(grid("paged-rtl", "edge", "none"), "N·NN·NNPN");
  assert.equal(grid("paged-rtl", "edge", "vertical"), "NPNN·NN·N");
  assert.equal(grid("webtoon", "edge", "none"), "N·NN·NNPN");

  // Right & left layout (RTL vs LTR vs vertical vs webtoon + horizontal invert)
  assert.equal(grid("paged-rtl", "rightLeft", "none"), "N·PN·PN·P");
  assert.equal(grid("paged-rtl", "rightLeft", "horizontal"), "P·NP·NP·N");
  assert.equal(grid("paged-ltr", "rightLeft", "none"), "P·NP·NP·N");
  assert.equal(grid("paged-ltr", "rightLeft", "horizontal"), "N·PN·PN·P");
  assert.equal(grid("webtoon", "rightLeft", "none"), "P·NP·NP·N");
  assert.equal(grid("webtoon", "rightLeft", "horizontal"), "N·PN·PN·P");

  // Disabled: never turns a page anywhere, including edges and every inversion
  for (const mode of ["paged-rtl", "paged-ltr", "paged-vertical", "webtoon", "continuous-vertical"]) {
    for (const inv of ["none", "horizontal", "vertical", "both"]) {
      assert.equal(grid(mode, "disabled", inv), "·········", `${mode} disabled ${inv}`);
      for (const y of [0, 14, 48, 450, 852, 886, 899]) {
        for (const x of [10, 230, 720, 1210, 1430]) {
          assert.equal(R.tapZone(mode, x, y, W, H, { tapZonesPaged: "disabled", tapInvertPaged: inv, tapZonesWebtoon: "disabled", tapInvertWebtoon: inv }), null);
        }
      }
    }
  }

  // Top and bottom 48px edges act according to layout
  assert.equal(R.tapZone("paged-rtl", 230, 14, W, H, { tapZonesPaged: "default" }), "reader.left");
  assert.equal(R.tapZone("paged-rtl", 1210, 14, W, H, { tapZonesPaged: "default" }), "reader.right");
  assert.equal(R.tapZone("paged-rtl", 720, 886, W, H, { tapZonesPaged: "l" }), "reader.halfDown");
  assert.equal(R.tapZone("paged-rtl", 720, 14, W, H, { tapZonesPaged: "l" }), "reader.halfUp");
  assert.equal(R.tapZone("webtoon", 720, 886, W, H, { tapZonesWebtoon: "default" }), "reader.halfDown");
  assert.equal(R.tapZone("webtoon", 720, 14, W, H, { tapZonesWebtoon: "default" }), "reader.halfUp");
});

test("reader settings panelRows carries direct 1-click options for all four tap-zone rows", () => {
  const r = loaded(12, 5);
  const rows = R.panelRows(r, { tapZonesPaged: "l", tapInvertPaged: "horizontal", tapZonesWebtoon: "edge", tapInvertWebtoon: "vertical" });
  const byKey = Object.fromEntries(rows.map((x) => [x.key, x]));
  assert.deepEqual(byKey.tapZonesPaged.options.map((o) => o.value), ["default", "l", "kindle", "edge", "rightLeft", "disabled"]);
  assert.equal(byKey.tapZonesPaged.value, "l");
  assert.deepEqual(byKey.tapInvertPaged.options.map((o) => o.value), ["none", "horizontal", "vertical", "both"]);
  assert.equal(byKey.tapInvertPaged.value, "horizontal");
  assert.deepEqual(byKey.tapZonesWebtoon.options.map((o) => o.value), ["default", "l", "kindle", "edge", "rightLeft", "disabled"]);
  assert.equal(byKey.tapZonesWebtoon.value, "edge");
  assert.deepEqual(byKey.tapInvertWebtoon.options.map((o) => o.value), ["none", "horizontal", "vertical", "both"]);
  assert.equal(byKey.tapInvertWebtoon.value, "vertical");
  assert.equal(byKey.autoScrollSpeed.options, undefined, "non-tap-zone rows keep plain display");
});


test("D: a failed scan gives no pick, so the theme shows", () => {
  assert.equal(R.pickOf({ failed: true, ms: 5 }, undefined, "background", false), "");
  assert.equal(R.pickOf({ failed: true }, { background: "#fff" }, "sideBackground", false), "", "failed wins over a stale edge");
  assert.equal(R.pickOf({ background: "#fff", sideBackground: "" }, undefined, "sideBackground", false), "", "a scan's own answer");
  assert.equal(R.pickOf({ width: 5 }, { background: "#abc", sideBackground: "#def" }, "sideBackground", false), "#def", "a native scan has no color: the edge reads");
});

// Mihon's color filter, written from Skia's premultiplied blend formulas (what Android draws), not from the shader:
// s: the filter premultiplied, d: an opaque page pixel. The result is what an opaque window then shows.
const skia = {
  default: (s, sa, d) => s + d * (1 - sa),
  multiply: (s, sa, d) => s * d,
  screen: (s, sa, d) => s + d - s * d,
  overlay: (s, sa, d) => (2 * d <= 1 ? 2 * s * d : sa - 2 * (1 - d) * (sa - s)) + d * (1 - sa),
  lighten: (s, sa, d) => s + d - Math.min(s, d * sa),
  darken: (s, sa, d) => s + d - Math.max(s, d * sa),
};

test("every blend mode is Skia's, at every page value, color and strength", () => {
  assert.deepEqual(Object.keys(skia), R.BLEND_MODES, "Mihon's order");
  let checked = 0;
  for (const mode of R.BLEND_MODES) for (const color of ["#000000", "#ff9800", "#2962ff", "#ffffff"]) for (const alpha of ["10", "60", "100"]) {
    const look = R.look({ tintColor: color, tintAlpha: alpha, tintMode: mode });
    const a = Math.round(Number(alpha) * 2.55) / 255;
    for (let v = 0; v <= 255; v += 5) {
      const got = R.lookColor([v / 255, v / 255, v / 255], look);
      got.forEach((g, i) => {
        const c = parseInt(color.substr(1 + 2 * i, 2), 16) / 255;
        assert.ok(Math.abs(g - skia[mode](c * a, a, v / 255)) < 1.5 / 255, [mode, color, alpha, v, i, g].join(" "));
        checked++;
      });
    }
  }
  assert.equal(checked, 6 * 4 * 3 * 52 * 3);
});

test("brightness below 0 is Mihon's black overlay, above 0 a gain that keeps black black", () => {
  assert.deepEqual(R.lookColor([0, 0.5, 1], R.look({ readerDim: "50" })), [0, 0.25, 0.5]);
  assert.deepEqual(R.lookColor([0, 0.25, 0.8], R.look({ readerDim: "-100" })), [0, 0.5, 1]);
});

test("only a pass that two Rectangles cannot draw asks for the shader", () => {
  const needs = (v) => R.look(v).shader;
  assert.equal(needs({ readerDim: "50", tintColor: "#ff0000", tintAlpha: "30", tintMode: "default" }), false);
  for (const v of [{ grayscale: true }, { invertColors: true }, { vibrance: "10" }, { readerDim: "-10" }, { tintColor: "#ff0000", tintAlpha: "30", tintMode: "screen" }]) assert.equal(needs(v), true, JSON.stringify(v));
  assert.equal(needs({ tintColor: "off", tintMode: "multiply" }), false, "a blend mode with no filter draws nothing");
  assert.deepEqual(R.look({ tintColor: "custom", tintRed: "255", tintGreen: "128", tintBlue: "0", tintAlpha: "100" }).rgba, [1, 128 / 255, 0, 1]);
});

test("invert split order swaps which half reads first, in both directions", () => {
  for (const [mode, plain] of [["paged-rtl", 0.5], ["paged-ltr", 0]]) {
    let r = loaded(12, 4, { lastPageRead: 2 }, mode);
    const layout = { split: true, sizes: sized(r, [2]) };
    const x = (l, half) => R.spread(Object.assign({}, r, { half }), l, "screen", square, 1).items[0].part.x;
    assert.deepEqual([x(layout, 0), x(layout, 1)], [plain, 0.5 - plain], mode);
    const inverted = Object.assign({ splitInvert: true }, layout);
    assert.deepEqual([x(inverted, 0), x(inverted, 1)], [0.5 - plain, plain], mode + " inverted");
  }
});

test("rotate wide pages to fit turns a wide page alone, whole, and fits it sideways", () => {
  const r = loaded(12, 4, { lastPageRead: 2 }, "paged-ltr");
  const layout = { split: true, rotate: 90, sizes: sized(r, [2]) };
  assert.equal(R.partsAt(r, 2, layout), 1, "rotate wins over split");
  const it = R.spread(r, layout, "screen", { width: 500, height: 1000 }, 1).items[0];
  const s = layout.sizes[r.pages[2]];
  assert.equal(it.turn, 90);
  assert.ok(Math.abs(it.width / it.height - s.height / s.width) < 1e-9, "shown tall: " + it.width + "x" + it.height);
  assert.ok(it.width <= 500 && it.height <= 1000);
  assert.ok(it.sourceHeight === 0 ? it.sourceWidth >= it.height - 1 : it.sourceHeight >= it.width - 1, "decoded for the size it shows");
  assert.equal(R.spread(Object.assign({}, r, { page: 1 }), layout, "screen", square, 1).items[0].turn, 0, "a tall page stays");
  assert.equal(R.turnAt(r, 2, Object.assign({ dual: true }, layout)), 0, "spreads show pages as they are");
  assert.deepEqual([R.turnOf({}), R.turnOf({ rotateWide: true }), R.turnOf({ rotateWide: true, rotateWideInvert: true })], [0, 90, -90]);
});

test("the strip's wide pages: rotate wins, invert flips, and the shape follows", () => {
  assert.equal(R.stripWide({}), "");
  assert.equal(R.stripWide({ dualPageSplitWebtoon: true }), "splitRight");
  assert.equal(R.stripWide({ dualPageSplitWebtoon: true, dualPageInvertWebtoon: true }), "splitLeft");
  assert.equal(R.stripWide({ dualPageSplitWebtoon: true, rotateWideWebtoon: true }), "rotate");
  assert.equal(R.stripWide({ rotateWideWebtoon: true, rotateWideInvertWebtoon: true }), "rotateBack");
  const wide = { width: 1001, height: 700 }, tall = { width: 700, height: 1001 };
  assert.deepEqual(R.stripShape(wide, "rotate"), { width: 700, height: 1001 });
  assert.deepEqual(R.stripShape(wide, "splitLeft"), { width: 500, height: 1400 });
  assert.equal(R.stripShape(wide, ""), wide);
  assert.equal(R.stripShape(tall, "splitRight"), tall);
});

test("Default clears the manga's own reading mode, and it reads as the fallback again (A77)", () => {
  let r = R.open(5, chapters, 12, "paged-ltr", false, "", false, "paged-ltr", "webtoon");
  r = R.reduce(r, { type: "mode", own: "" });
  assert.deepEqual([r.own, r.mode], ["", "webtoon"]);
  assert.equal(R.modePayload(r).body.metas[0].value, "");
  assert.equal(R.panelRows(r, require("./load")("Settings.js").initial().values)[0].text, "Default (webtoon)");
  r = R.reduce(r, { type: "mode" });
  assert.deepEqual([r.own, r.mode], ["continuous-vertical", "continuous-vertical"], "m cycles from what shows and saves it");
});

test("a vertical drag shows the neighbor page stacked past the content's edge, the page shown first", () => {
  const r = loaded(12, 4, { lastPageRead: 1 }, "paged-vertical");
  const layout = { sizes: sized(r, []) };
  const at = (peek) => R.spread(r, Object.assign({ peek }, layout), "screen", { width: 800, height: 1000 }, 1);
  assert.equal(at(0).items.length, 1);
  const below = at(1), above = at(-1);
  assert.deepEqual(below.items.map((i) => i.page), [1, 2]);
  assert.equal(below.items[1].y, below.height, "below the content");
  assert.deepEqual(above.items.map((i) => i.page), [1, 0]);
  assert.equal(above.items[1].y, -above.items[1].height, "above it");
  assert.equal(below.height, at(0).height, "the content does not grow: the neighbor shows only mid-drag");
  assert.equal(R.spread(Object.assign({}, r, { mode: "paged-ltr" }), Object.assign({ peek: 1 }, layout), "screen", square, 1).items.length, 1, "vertical only");
});

test("the preload toggle is on by default, and off asks for no chapter ahead", () => {
  const S = require("./load")("Settings.js");
  assert.equal(S.initial().values.preloadNextChapter, true);
  const r = Object.assign(loaded(12, 10, {}, "paged-ltr"), { page: 9 });
  assert.equal(R.preload(r, true), 13);
  assert.equal(R.preload(r, false), null);
});

test("the settings panel's tabs: the manga's reading mode heads the first, every key sits in one, and h l stop at the ends", () => {
  const S = require("./load")("Settings.js");
  const r = loaded(12, 5, {}, "paged-rtl");
  const values = S.initial().values;
  assert.deepEqual(R.PANEL_TABS.map((t) => t.label), ["Reading", "Display", "Filters"]);
  assert.equal(R.panelRows(r, values)[0].key, "readingMode");
  R.PANEL_TABS.forEach((t, i) => assert.deepEqual(R.panelRows(r, values, i).map((x) => x.key), (i ? [] : ["readingMode"]).concat(t.keys)));
  assert.equal(new Set(R.PANEL_KEYS).size, R.PANEL_KEYS.length);
  assert.equal(R.panelTab(0, -1), 0);
  assert.equal(R.panelTab(0, 1), 1);
  assert.equal(R.panelTab(2, 1), 2);
});
