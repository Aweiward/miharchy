const { test } = require("node:test");
const assert = require("node:assert/strict");
const U = require("./load")("UpNext.js");

// Core ranks Up next (core's UpNextTest pins the rules); the window asks once and passes the list on.
const entry = (mangaId, chapterId, tier) => ({ mangaId, chapterId, tier, title: "M" + mangaId, chapter: "Ch. 1", page: 0, pages: 0, unread: 1, update: 0 });

test("Up next is one request to core, and the head of its list is the head of Up next", () => {
  const entries = [entry(2, 21, 1), entry(1, 11, 2), entry(3, 31, 3)];
  const sent = [];
  let out;
  U.load((p, done) => { sent.push(p); done({ state: "ok", data: { entries } }); }, false, (r) => { out = r; });
  assert.deepEqual(sent, [{ route: "upNext.list", body: { downloadedOnly: false } }]);
  assert.deepEqual(out, { state: "ok", data: entries }, "the list as core ranked it");
  U.load((p, done) => { sent.push(p); done({ state: "ok", data: { entries: [] } }); }, true, (r) => { out = r; });
  assert.deepEqual(sent[1].body, { downloadedOnly: true });
  assert.deepEqual(out.data, [], "an empty Up next");
});

test("a failed Up next load reaches the caller as core's reply", () => {
  let out;
  U.load((p, done) => done({ state: "down", message: "x" }), false, (r) => { out = r; });
  assert.deepEqual(out, { state: "down", message: "x" });
});

const UP = [{ mangaId: 1, chapterId: 11 }, { mangaId: 2, chapterId: 21 }, { mangaId: 3, chapterId: 31 }];

const ORDER = [1, 2, 3];

test("the next key moves to the manga after the one in the reader, and wraps from the last to the head", () => {
  assert.deepEqual(U.after(UP, ORDER, 1), UP[1]);
  assert.deepEqual(U.after(UP, ORDER, 2), UP[2]);
  assert.deepEqual(U.after(UP, ORDER, 3), UP[0], "the last wraps to the head");
});

test("with the reader closed the head counts as current, and a manga not in Up next gives the head", () => {
  assert.deepEqual(U.after(UP, ORDER, null), UP[1], "reader closed");
  assert.deepEqual(U.after(UP, ORDER, 9), UP[0], "not in Up next");
  assert.deepEqual(U.after([UP[0]], [1], 1), UP[0], "alone in Up next");
  assert.equal(U.after([], [], null), undefined, "empty: the caller opens the Library");
});

test("the next key walks the order the run started with, though reading moves the read manga to the head", () => {
  const reread = [UP[1], UP[0], UP[2]];
  assert.deepEqual(U.after(reread, ORDER, 2), UP[2], "manga 2 was just opened, so it leads Up next now");
  assert.deepEqual(U.after([UP[0], UP[1]], ORDER, 2), UP[0], "manga 3 left Up next since the run began: skipped");
});
