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

test("the cards keep core's order and drop a manga the Library does not show", () => {
  const manga = [
    { id: 1, title: "One", source: "S1", cover: "/c1", coverFile: "f1", total: 4, unread: 1 },
    { id: 3, title: "Three", source: "S3", cover: "/c3", total: 0, unread: 0 }
  ];
  const list = [{ ...entry(3, 31, 3), chapter: "Chapter 7: Dawn" }, entry(2, 21, 1), entry(1, 11, 1)];
  assert.deepEqual(U.cards(list, manga), [
    { id: 3, chapterId: 31, title: "Three", chapter: "Chapter 7: Dawn", label: "New · Ch. 7: Dawn", detail: "1 unread · S3", done: 0, cover: "/c3", coverFile: "" },
    { id: 1, chapterId: 11, title: "One", chapter: "Ch. 1", label: "Continue · Ch. 1", detail: "1 unread · S1", done: 0.75, cover: "/c1", coverFile: "f1" }
  ]);
  assert.deepEqual(U.cards([], manga), []);
});

test("up from the first covers enters the row, left and right stay in it, down leaves it", () => {
  // Five covers to a row, three cards.
  const step = (id, at, cover) => U.step("library." + id, at, 3, cover, 5);
  assert.deepEqual([0, 1, 2, 3, 4].map((c) => step("up", -1, c)), [0, 0, 1, 1, 2]);
  assert.equal(step("up", -1, 5), -1, "the second row of covers goes to the first");
  assert.equal(U.step("library.up", -1, 0, 0, 5), -1, "no row, no card");
  for (const id of ["left", "right", "down"]) assert.equal(step(id, -1, 0), -1, id + " stays on the covers");
  assert.deepEqual([step("left", 0, 0), step("left", 2, 0), step("right", 1, 0), step("right", 2, 0)], [0, 1, 2, 2]);
  assert.equal(step("up", 1, 0), 1);
  assert.equal(step("down", 1, 0), -1);
});
