const { test } = require("node:test");
const assert = require("node:assert/strict");
const L = require("./load")("Library.js");
const P = require("./load")("Prefs.js");

const prefs = () => P.defaults(L.PREFS);
const m = (id, title, author, artist, genre) => ({ id, title, author, artist, genre, categories: [], downloads: 0, unread: 0, read: 0, bookmarks: 0, tracks: 0, status: "ONGOING", total: 0, lastRead: 0, lastUpdate: 0, latestUpload: 0, added: 0 });
const shelf = [
  m(1, "Berserk", "Kentaro Miura", "Kentaro Miura", ["Action", "Dark Fantasy"]),
  m(2, "Azumanga Daioh", "Kiyohiko Azuma", "Kiyohiko Azuma", ["Comedy", "Slice of Life"]),
  m(3, "Chainsaw Man", "Tatsuki Fujimoto", "Tatsuki Fujimoto", ["Action", "Horror"]),
  m(4, "Action Hero Club", "Sam Lee", "Sam Lee", ["Comedy"]),
];
const find = (q) => L.apply(shelf, prefs(), q).map((x) => x.id).sort();

test("a plain search is an AND of substrings over title, author, artist and genre, as before", () => {
  assert.deepEqual(find(""), [1, 2, 3, 4]);
  assert.deepEqual(find("   "), [1, 2, 3, 4]);
  assert.deepEqual(find("action"), [1, 3, 4], "title and genre");
  assert.deepEqual(find("ACTION man"), [3], "case-insensitive, words AND");
  assert.deepEqual(find("miura"), [1]);
  assert.deepEqual(find("fujimoto"), [3]);
  assert.deepEqual(find("slice"), [2], "part of a genre");
  assert.deepEqual(find("berserk miura action"), [1]);
  assert.deepEqual(find("berserk comedy"), []);
});

test("-word excludes the entries that match it", () => {
  assert.deepEqual(find("action -hero"), [1, 3]);
  assert.deepEqual(find("-action"), [2]);
  assert.deepEqual(find("-comedy -action"), []);
  assert.deepEqual(find("-"), [], "a bare dash is plain text, found nowhere here");
  assert.deepEqual(find("-miura"), [2, 3, 4], "excludes by author too");
});

test('"exact phrase" matches the phrase as written', () => {
  assert.deepEqual(find('"slice of life"'), [2]);
  assert.deepEqual(find('"of slice"'), []);
  assert.deepEqual(find('"dark fantasy" berserk'), [1]);
  assert.deepEqual(find('-"slice of life"'), [1, 3, 4]);
  assert.deepEqual(find('"chainsaw m"'), [3], "a part of a title");
});

test("title:, author:, artist: and genre: limit a term to one field", () => {
  assert.deepEqual(find("title:action"), [4], "not the genre");
  assert.deepEqual(find("author:lee"), [4]);
  assert.deepEqual(find("artist:miura"), [1]);
  assert.deepEqual(find("author:berserk"), [], "a title is not an author");
  assert.deepEqual(find("TITLE:Berserk"), [1], "the prefix ignores case");
  assert.deepEqual(find('title:"chainsaw man"'), [3]);
  assert.deepEqual(find("-title:action"), [1, 2, 3]);
  assert.deepEqual(find("genre:action title:man"), [3]);
});

test("genre: matches a whole tag, not part of one", () => {
  assert.deepEqual(find("genre:comedy"), [2, 4]);
  assert.deepEqual(find("genre:slice"), [], "part of a tag");
  assert.deepEqual(find("genre:fantasy"), [], "a word of a tag");
  assert.deepEqual(find('genre:"slice of life"'), [2]);
  assert.deepEqual(find('genre:"SLICE OF LIFE"'), [2]);
  assert.deepEqual(find('genre:"slice of"'), []);
  assert.deepEqual(find("-genre:action"), [2, 4]);
});

test("unbalanced quotes and unknown prefixes search as plain text", () => {
  assert.deepEqual(find('"berserk'), [], "no title holds the quote");
  assert.deepEqual(L.parseSearch('"berserk miura').map((t) => t.text), ['"berserk', "miura"]);
  assert.deepEqual(L.parseSearch('a "b c" d"').map((t) => t.text), ["a", "b c", 'd"'], "a quote inside a word is plain text");
  assert.deepEqual(L.parseSearch('a "b c').map((t) => t.text), ["a", '"b', "c"], "an open quote makes the whole query plain");
  assert.deepEqual(L.parseSearch('""').map((t) => t.text), ['""'], "an empty phrase");
  assert.deepEqual(L.parseSearch('"a"b').map((t) => t.text), ['"a"b'], "text glued to a closing quote");
  assert.deepEqual(L.parseSearch("foo:bar").map((t) => [t.field, t.text, t.not]), [["", "foo:bar", false]], "an unknown prefix");
  assert.deepEqual(L.parseSearch("title:").map((t) => [t.field, t.text]), [["", "title:"]], "a prefix with nothing after it");
  assert.deepEqual(L.parseSearch("-title:").map((t) => [t.field, t.text, t.not]), [["", "-title:", false]]);
  assert.deepEqual(L.parseSearch('title:"').map((t) => t.text), ['title:"']);
  assert.deepEqual(find("berserk foo:bar"), [], "an unknown prefix stays a required word");
  assert.deepEqual(L.parseSearch('5" tall').map((t) => t.text), ['5"', "tall"]);
});

test("odd input never throws", () => {
  const odd = ["-", "--", "-\"", "\"\"\"", ":", "::", "genre:genre:", "title:-x", "-\"a\"-", "\n", "\t-\t", "a\"b", "\\", "(", "[", ".*", "genre:\"\"", "-genre:", null, undefined, 42];
  for (const q of odd) assert.doesNotThrow(() => find(q), String(q));
  assert.deepEqual(L.parseSearch(null), []);
  assert.deepEqual(L.parseSearch(undefined), []);
  assert.deepEqual(find("(") , [], "regex characters are plain text");
  assert.deepEqual(find(".*"), []);
});

test("a manga with a missing field or genre list still searches", () => {
  const odd = [{ ...shelf[0], author: null, artist: undefined, genre: undefined }];
  assert.deepEqual(L.apply(odd, prefs(), "berserk").length, 1);
  assert.deepEqual(L.apply(odd, prefs(), "genre:action").length, 0);
  assert.deepEqual(L.apply(odd, prefs(), "-genre:action").length, 1);
  const text = [{ ...shelf[0], genre: "Action" }];
  assert.equal(L.apply(text, prefs(), "action").length, 1, "a genre that is one string, as concat read it before");
});
