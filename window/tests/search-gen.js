// A seeded library and seeded queries for the search tests and for
// tools/search-golden, which asks Mihon's own code the same questions.
const SEED = 20261226;

function random(seed) {
  let a = seed >>> 0;
  return (n) => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), a | 1);
    t = (t + Math.imul(t ^ (t >>> 7), t | 61)) ^ t;
    return (((t ^ (t >>> 14)) >>> 0) % n);
  };
}

const SYLLABLES = ["ka", "ru", "mo", "shi", "ten", "ga", "ne", "lo", "ver", "an", "dro", "qu", "est", "ri", "ing", "the", "er", "on", "al", "ji"];
const ODD = ["ß", "Σίσυφος", "ΟΔΟΣ", "İstanbul", "進撃", "の", "巨人", "café", "naïve", "ＡＢＣ", "👑", "don't", "r-18", "a&&b", "c||d", "x=y", "5\"", "vol.2", "(web)", "a,b", "ｓ", "Ǆ"];
const GENRES = ["Action", "Adventure", "Comedy", "Dark Fantasy", "Drama", "Horror", "Romance", "Slice of Life", "Sci-Fi", "Isekai", "Seinen", "Shounen", "Mystery", "Sports", "恋愛"];
const SOURCES = [["MangaDex (EN)", "2499283573021220255", "en"], ["Comick (EN)", "4689", "en"], ["Raw Kuma (JA)", "8899", "ja"], ["Local source", "0", ""], ["", "123456789012345678", ""]];

function vocabulary(rnd) {
  const words = [];
  for (let i = 0; i < 1500; i++) {
    let w = "";
    for (let s = 1 + rnd(3); s > 0; s--) w += SYLLABLES[rnd(SYLLABLES.length)];
    words.push(w);
  }
  return words;
}

function capital(w, rnd) {
  const how = rnd(8);
  return how === 0 ? w.toUpperCase() : how < 4 ? w.charAt(0).toUpperCase() + w.slice(1) : w;
}

// n manga as Model.fromResponse() builds them, and their texts as core's
// library.texts gives them.
function library(n, seed = SEED) {
  const rnd = random(seed);
  const words = vocabulary(rnd);
  const word = () => capital(rnd(12) === 0 ? ODD[rnd(ODD.length)] : words[rnd(words.length)], rnd);
  const phrase = (count) => Array.from({ length: count }, word).join(" ");
  const manga = [];
  const texts = {};
  for (let i = 0; i < n; i++) {
    const id = i + 1;
    const source = SOURCES[rnd(SOURCES.length)];
    const total = rnd(200);
    const unread = total ? rnd(total + 1) : 0;
    const genre = [];
    for (let g = rnd(5); g > 0; g--) genre.push(GENRES[rnd(GENRES.length)]);
    manga.push({
      id, title: phrase(1 + rnd(5)), author: rnd(5) ? phrase(1 + rnd(2)) : "", artist: rnd(3) ? phrase(1 + rnd(2)) : "",
      genre, sourceName: source[0], sourceId: source[1], lang: source[2], unread, read: total - unread, total,
      // seconds, as library.list gives inLibraryAt
      added: rnd(20) ? 1735689600 + rnd(63000000) : 0
    });
    texts[id] = {
      description: rnd(8) ? phrase(rnd(220)) : "",
      notes: rnd(10) ? "" : phrase(1 + rnd(6)),
      nextUpdate: rnd(3) ? 1767225600000 + rnd(1000000) * 2000 : null,
      fetchInterval: rnd(57) - 28
    };
  }
  return { manga, texts, words };
}

const FIELDS = ["title", "author", "artist", "description", "desc", "genre", "tag", "source", "src", "notes", "note", "language", "lang", "source_id", "sourceid", "src_id", "srcid"];
const COMPARISONS = ["id", "added", "fetchinterval", "fi", "nextupdate", "nu", "unread", "read", "total"];
const OPS = [">", "<", "=", ">=", "<="];
const JUNK = ["(", ")", "((", "))", "-", "--", "\"", "'", "\"\"", "''", "||", "&&", "|", "&", ",", ":", "::", "a:", ":b", "foo:bar", "foo>3", "unread>", "unread>=", ">5", "=", "title:", "title:\"", "genre:\"\"", "source:\"\"", "desc:''", "notes:\"\"", "author:\"\"", "lang:\"\"", "-\"", "-(", "()", "-()", "\\", ".*", "[", "local", "source:local", "-local", "src:LOCAL", "　", "title: x"];

// Spellings Miharchy reads and Mihon does not (Search.js), left out of what
// Mihon is asked.
const OURS = /(^|[^A-Za-z0-9_])(OR|AND)(?![A-Za-z0-9_])|(^|[^A-Za-z0-9_])(id|added|fetchinterval|fi|nextupdate|nu|unread|read|total):["']?(>=|<=|>|<|=)?\d/i;
const upperWord = /(^|[^A-Za-z0-9_])(OR|AND)(?![A-Za-z0-9_])/;

function queries(count, lib, seed = SEED + 1) {
  const rnd = random(seed);
  const pick = (list) => list[rnd(list.length)];
  const anyCase = (s) => rnd(4) === 0 ? s.toUpperCase() : s;
  const piece = () => {
    const m = pick(lib.manga);
    const t = lib.texts[m.id];
    const from = pick([m.title, m.author, m.artist, t.description, t.notes, m.genre.join(" "), m.sourceName]);
    if (!from || rnd(6) === 0) return rnd(2) ? pick(lib.words) : pick(ODD);
    const how = rnd(10);
    if (how < 6) return pick(from.split(" ")) || "x";
    const start = rnd(from.length);
    return from.slice(start, start + 1 + rnd(how === 9 ? 40 : 6));
  };
  const value = () => {
    const v = piece();
    const how = rnd(6);
    return how === 0 ? "\"" + v + "\"" : how === 1 ? "'" + v + "'" : how === 2 ? v + "\"" : v;
  };
  const number = () => pick([String(rnd(5)), String(rnd(200)), "0", "-1", "+3", "1.5", "abc", "99999999999999999999", "2147483648", ""]);
  const date = () => pick(["2025-03-0" + (1 + rnd(9)), "2025-1" + rnd(3) + "-15", "2026-01-01", "2025-02-30", "2025-6-1", "today", "2026-12-31"]);
  const leaf = () => {
    const how = rnd(20);
    if (how < 8) return value();
    if (how < 12) return anyCase(pick(FIELDS)) + ":" + (rnd(12) === 0 ? "\"\"" : value());
    if (how === 12) return "source_id:" + pick(SOURCES)[1];
    if (how < 17) {
      const field = pick(COMPARISONS);
      const n = field === "added" || field === "nextupdate" || field === "nu" ? date() : number();
      return anyCase(field) + pick(OPS) + (rnd(10) === 0 ? "\"" + n + "\"" : n);
    }
    return rnd(2) ? value() : pick(JUNK);
  };
  const expression = (depth) => {
    let out = "";
    const terms = 1 + (rnd(3) ? rnd(2) : rnd(4));
    for (let i = 0; i < terms; i++) {
      if (i) out += pick([" ", " ", " ", " || ", " || ", " || ", " && ", ", ", "", "  ", "\t", "||", " - "]);
      if (rnd(5) === 0) out += rnd(6) ? "-" : "--";
      out += depth < 3 && rnd(6) === 0 ? "(" + expression(depth + 1) + (rnd(12) ? ")" : "") : leaf();
    }
    return out;
  };
  const out = [];
  while (out.length < count) {
    const q = expression(0);
    // A lone surrogate from a cut emoji does not survive the trip to Mihon.
    if (!OURS.test(q) && !upperWord.test(q) && q.isWellFormed()) out.push(q);
  }
  return out;
}

// FNV-1a over "1,2,3": how the golden file names a result without listing it.
function hash(text) {
  let h = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) h = Math.imul(h ^ text.charCodeAt(i), 0x01000193) >>> 0;
  return h;
}

module.exports = { SEED, random, library, queries, hash };
