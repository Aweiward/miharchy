// The search through the Library's own apply(). Mihon's answers on 5,000
// generated titles are in search.test.js; these name the rules a reader of
// the Library would look for.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const L = require("./load")("Library.js");
const P = require("./load")("Prefs.js");

const prefs = () => P.defaults(L.PREFS);
const m = (id, title, author, artist, genre, extra) => ({ id, title, author, artist, genre, sourceName: "MangaDex (EN)", sourceId: "7", lang: "en", categories: [], downloads: 0, unread: 0, read: 0, bookmarks: 0, tracks: 0, status: "ONGOING", total: 0, lastRead: 0, lastUpdate: 0, latestUpload: 0, added: 0, ...extra });
const shelf = [
  m(1, "Berserk", "Kentaro Miura", "Kentaro Miura", ["Action", "Dark Fantasy"], { unread: 3, read: 1, total: 4 }),
  m(2, "Azumanga Daioh", "Kiyohiko Azuma", "Kiyohiko Azuma", ["Comedy", "Slice of Life"]),
  m(3, "Chainsaw Man", "Tatsuki Fujimoto", "Tatsuki Fujimoto", ["Action", "Horror"], { unread: 12, total: 12 }),
  m(4, "Action Hero Club", "Sam Lee", "Sam Lee", ["Comedy"], { sourceName: "Local source", sourceId: "0" }),
];
const find = (q) => L.apply(shelf, prefs(), q).map((x) => x.id).sort();

test("words must all hold, in any of title, author, artist, genre or source", () => {
  assert.deepEqual(find(""), [1, 2, 3, 4]);
  assert.deepEqual(find(" , "), [1, 2, 3, 4]);
  assert.deepEqual(find("action"), [1, 3, 4]);
  assert.deepEqual(find("ACTION, man"), [1, 3], "man is inside MangaDex");
  assert.deepEqual(find("mangadex"), [1, 2, 3]);
  assert.deepEqual(find("berserk comedy"), []);
});

test("-, ||, &&, parentheses and quotes", () => {
  assert.deepEqual(find("action -hero"), [1, 3]);
  assert.deepEqual(find("--action"), [1, 3, 4]);
  assert.deepEqual(find("berserk || daioh"), [1, 2]);
  assert.deepEqual(find("(berserk || daioh) && action"), [1]);
  assert.deepEqual(find("-(action || comedy)"), []);
  assert.deepEqual(find('"slice of life"'), [2]);
  assert.deepEqual(find("'dark fantasy'"), [1]);
  assert.deepEqual(find('"of slice"'), []);
});

test("field prefixes, a part of a genre, and local", () => {
  assert.deepEqual(find("title:action"), [4]);
  assert.deepEqual(find("author:lee"), [4]);
  assert.deepEqual(find("genre:fant"), [1], "part of a tag, as Mihon");
  assert.deepEqual(find('tag:"slice of"'), [2]);
  assert.deepEqual(find("src:mangadex -genre:comedy"), [1, 3]);
  assert.deepEqual(find("local"), [4]);
  assert.deepEqual(find("source:local"), [4]);
  assert.deepEqual(find('author:""'), []);
});

test("comparisons on unread, read, total and id", () => {
  assert.deepEqual(find("unread>3"), [3]);
  assert.deepEqual(find("unread>=3"), [1, 3]);
  assert.deepEqual(find("read=1"), [1]);
  assert.deepEqual(find("total<=0"), [2, 4]);
  assert.deepEqual(find("id=2 || id>3"), [2, 4]);
  assert.deepEqual(find("unread>abc"), []);
  assert.deepEqual(find("-unread>abc"), [1, 2, 3, 4]);
});

test("a manga with a missing field or genre list still searches", () => {
  const odd = [{ ...shelf[0], author: null, artist: undefined, genre: undefined }];
  assert.deepEqual(L.apply(odd, prefs(), "berserk").length, 1);
  assert.deepEqual(L.apply(odd, prefs(), "genre:action").length, 0);
  assert.deepEqual(L.apply(odd, prefs(), "-genre:action").length, 1);
  assert.equal(L.apply([{ ...shelf[0], genre: "Action" }], prefs(), "action").length, 1);
});
