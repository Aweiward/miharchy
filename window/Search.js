.pragma library

// Mihon v0.21.3's library search: the grammar of LibrarySearchLexer.kt and
// LibrarySearchParser.kt, the matching of QueryNodeExtensions.kt, over an
// index built once per library. Pure, so tests/search.test.js pins it
// against answers from Mihon's own code (tests/fixtures/search-golden.json,
// tools/search-golden).
//
// Miharchy adds three spellings Mihon does not have: the words OR and AND
// (upper case only) for || and &&, a colon form for comparisons (unread:>3,
// unread:3), and local: nothing else is changed.
//
// Speed: a query is a set expression over bitsets of manga. An index of the
// manga's 1, 2 and 3 letter runs answers a short plain word alone and narrows
// every other term to a few manga to compare; genre: and source: look in the
// list of genres and sources. Until advance() has built the runs, the same
// comparisons run over every manga: slower, same answers.

// The text fields, by alias. language and source_id answer only by name.
var FIELDS = {
  title: "title", author: "author", artist: "artist", description: "description", desc: "description",
  genre: "genre", tag: "genre", source: "source", src: "source", notes: "notes", note: "notes",
  language: "language", lang: "language", source_id: "sourceId", sourceid: "sourceId", src_id: "sourceId", srcid: "sourceId"
}
var COMPARISONS = {
  id: "id", added: "added", fetchinterval: "interval", fi: "interval", nextupdate: "next", nu: "next",
  unread: "unread", read: "read", total: "total"
}

// Unicode White_Space, as Android's \s is.
var SPACE = "\\t-\\r \\u0085\\u00a0\\u1680\\u2000-\\u200a\\u2028\\u2029\\u202f\\u205f\\u3000"
var VALUE = "(?:\"([^\"]*)\"|'([^']*)'|([^" + SPACE + ",()]+))"

// The alternatives in Mihon's order; each group number names one token.
var TOKEN = new RegExp(
  "(\\()|(\\))|(-(?![" + SPACE + ",]))|(\\|\\|)|(&&)|"
  + "([a-zA-Z_][a-zA-Z0-9_]*)(>=|<=|>|<|=)" + VALUE + "|"
  + "([a-zA-Z_][a-zA-Z0-9_]*):" + VALUE + "|"
  + VALUE + "|"
  + "([" + SPACE + ",]+)", "g")

var LPAREN = 0, RPAREN = 1, NOT = 2, OR = 3, AND = 4, COMPARE = 5, FIELD = 6, WORD = 7

function first(a, b, c) {
  return a !== undefined ? a : b !== undefined ? b : c
}

function tokenize(query) {
  var out = []
  var m
  TOKEN.lastIndex = 0
  while ((m = TOKEN.exec(query)) !== null) {
    if (m[1] !== undefined) out.push({ type: LPAREN })
    else if (m[2] !== undefined) out.push({ type: RPAREN })
    else if (m[3] !== undefined) out.push({ type: NOT })
    else if (m[4] !== undefined) out.push({ type: OR })
    else if (m[5] !== undefined) out.push({ type: AND })
    else if (m[6] !== undefined) out.push({ type: COMPARE, field: m[6], op: m[7], value: first(m[8], m[9], m[10]) })
    else if (m[11] !== undefined) out.push({ type: FIELD, field: m[11], value: first(m[12], m[13], m[14]) })
    else if (m[18] === undefined) {
      var value = first(m[15], m[16], m[17])
      if (m[17] === "OR") out.push({ type: OR })
      else if (m[17] === "AND") out.push({ type: AND })
      else out.push({ type: WORD, value: value })
    }
  }
  return out
}

var EMPTY = { kind: "empty" }
// Parentheses nest no deeper than this, so pasted text cannot overflow the stack.
var DEPTH = 100

function parse(query) {
  var tokens = tokenize(String(query === null || query === undefined ? "" : query))
  var i = 0
  var depth = 0
  if (!tokens.length) return EMPTY
  function peek() { return i < tokens.length ? tokens[i].type : -1 }
  function or() {
    var nodes = [and()]
    while (peek() === OR) { i++; nodes.push(and()) }
    return nodes.length === 1 ? nodes[0] : { kind: "or", children: nodes }
  }
  function and() {
    var nodes = []
    while (i < tokens.length && peek() !== OR && peek() !== RPAREN) {
      if (peek() === AND) i++
      var node = term()
      if (node !== EMPTY) nodes.push(node)
    }
    return !nodes.length ? EMPTY : nodes.length === 1 ? nodes[0] : { kind: "and", children: nodes }
  }
  function term() {
    var not = false
    while (peek() === NOT) { i++; not = !not }
    if (peek() === LPAREN) {
      i++
      if (depth >= DEPTH) return EMPTY
      depth++
      var inner = or()
      depth--
      if (peek() === RPAREN) i++
      return not ? { kind: "not", child: inner } : inner
    }
    var t = tokens[i++]
    if (!t) return EMPTY
    if (t.type === WORD) return word(t.value, not)
    if (t.type === FIELD) {
      var name = t.field.toLowerCase()
      if (FIELDS.hasOwnProperty(name)) return { kind: "field", field: FIELDS[name], value: fold(t.value), raw: t.value, not: not }
      // unread:>3 and unread:3, which Mihon reads as plain text.
      var op = /^(>=|<=|>|<|=)?(.+)$/.exec(t.value)
      if (COMPARISONS.hasOwnProperty(name) && op && /^\d/.test(op[2])) return compare(COMPARISONS[name], op[1] || "=", op[2], not)
      return word(t.field + ":" + t.value, not)
    }
    if (t.type === COMPARE) {
      var key = t.field.toLowerCase()
      return COMPARISONS.hasOwnProperty(key) ? compare(COMPARISONS[key], t.op, t.value, not) : word(t.field + t.op + t.value, not)
    }
    return EMPTY
  }
  return or()
}

function word(value, not) {
  return { kind: "word", value: fold(value), not: not }
}

// value becomes a number, or null when Mihon could not read it: then the
// term matches nothing, and everything when negated.
function compare(field, op, value, not) {
  var n = null
  if (field === "added" || field === "next") n = dayKey(value)
  else if (/^[+-]?\d+$/.test(value)) {
    n = Number(value)
    var limit = field === "interval" ? 2147483647 : 9223372036854775807
    if (n > limit || n < -limit - 1) n = null
  }
  return { kind: "compare", field: field, op: op, value: n, not: not }
}

// "2026-01-31" -> 20260131, or null for anything that is no ISO date.
function dayKey(text) {
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text)
  if (!m) return null
  var y = Number(m[1]), mo = Number(m[2]), d = Number(m[3])
  var date = new Date(Date.UTC(2000, mo - 1, d))
  date.setUTCFullYear(y)
  return date.getUTCMonth() === mo - 1 && date.getUTCDate() === d ? y * 10000 + mo * 100 + d : null
}

// The local date of a time in ms as dayKey() writes it, -1 for never.
function localDay(ms) {
  if (!ms) return -1
  var d = new Date(ms)
  return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate()
}

// Kotlin's contains(ignoreCase = true) compares letter by letter; lower
// case agrees once Greek's final sigma is the plain one.
function fold(text) {
  var s = String(text).toLowerCase()
  // İ lowers to i and a combining dot; Kotlin reads it as a plain i.
  if (s.indexOf("\u0307") !== -1) s = s.replace(/i\u0307/g, "i")
  return s.indexOf("ς") === -1 ? s : s.replace(/ς/g, "σ")
}

// Between the joined fields: no term holds it (a query that does matches
// nothing).
var BREAK = "\u0001"

function clean(text) {
  if (text === null || text === undefined) return ""
  var s = fold(text)
  return s.indexOf(BREAK) === -1 ? s : s.split(BREAK).join(" ")
}

// The runs' alphabet: each character of FIXED has a symbol of its own, so a
// run of them is exact. The rest of ASCII shares one symbol and all other
// characters share the ones above it, so a term that holds one of those is
// compared as well; each character past ASCII has its own set besides.
var FIXED = "abcdefghijklmnopqrstuvwxyz0123456789 .,'-:!?\"();&/\n"
var SHARED = FIXED.length + 1
var ascii = null

function symbol(code) {
  return code < 128 ? ascii[code] : SHARED + 1 + code % (63 - SHARED)
}

// Keys: a run of one letter, then of two, then of three.
var TWO = 64
var THREE = TWO + 64 * 64
var KEYS = THREE + 64 * 64 * 64
// The title's runs have rows of their own, so a title: term and the commonest
// plain words answer without comparing; all other text shares the rest.
var TITLE = 0
var REST = KEYS

// manga: Model.fromResponse()'s. texts: { id: { description, notes,
// nextUpdate, fetchInterval } }, what core's library.texts gives; a manga
// missing there has none. The index holds lower-case text and number
// columns, one place per manga. advance() fills it over several turns.
function build(manga, texts) {
  if (!ascii) {
    ascii = new Uint8Array(128)
    for (var c = 0; c < 128; c++) ascii[c] = SHARED
    for (var f = 0; f < FIXED.length; f++) ascii[FIXED.charCodeAt(f)] = f + 1
  }
  var n = manga.length
  var size = (n + 31) >>> 5
  return {
    manga: manga, texts: texts, n: n, size: size, built: 0, grammed: 0,
    pos: {}, all: new Uint32Array(size), local: new Uint32Array(size),
    title: new Array(n), author: new Array(n), artist: new Array(n), genres: new Array(n), source: new Array(n),
    notes: new Array(n), noted: new Uint32Array(size), language: new Array(n), sourceId: new Array(n),
    // All a plain word looks in, the description last, starting at from[i].
    hay: new Array(n), from: new Int32Array(n),
    id: new Float64Array(n), added: new Float64Array(n), next: new Float64Array(n), interval: new Float64Array(n),
    unread: new Float64Array(n), read: new Float64Array(n), total: new Float64Array(n),
    // Each genre and source name, with the manga that have it. Plain objects
    // here and for wide: Qt's Map looks through every entry.
    genreSets: Object.create(null), sourceSets: Object.create(null),
    // rowOf[key] is the row of the run's bitset in rows, 0 when no manga
    // holds it: row 0 stays empty.
    rowOf: null, rows: null, used: 1,
    // Each character past ASCII, with the manga that hold it.
    wide: Object.create(null),
    listed: null, at: null
  }
}

function put(sets, name, i, size) {
  var set = sets[name]
  if (!set) set = sets[name] = new Uint32Array(size)
  set[i >>> 5] |= 1 << (i & 31)
}

// Fills manga i's columns.
function column(index, i) {
  var m = index.manga[i]
  var t = index.texts[m.id] || {}
  var genre = m.genre
  var genres = []
  if (typeof genre === "string") genres.push(clean(genre))
  else for (var g = 0; genre && g < genre.length; g++) genres.push(clean(genre[g]))
  index.pos[m.id] = i
  index.all[i >>> 5] |= 1 << (i & 31)
  if (m.sourceId === "0") index.local[i >>> 5] |= 1 << (i & 31)
  index.title[i] = clean(m.title)
  index.author[i] = clean(m.author)
  index.artist[i] = clean(m.artist)
  index.genres[i] = genres
  for (var k = 0; k < genres.length; k++) put(index.genreSets, genres[k], i, index.size)
  index.source[i] = clean(m.sourceName)
  put(index.sourceSets, index.source[i], i, index.size)
  index.notes[i] = clean(t.notes)
  if (index.notes[i] !== "") index.noted[i >>> 5] |= 1 << (i & 31)
  index.language[i] = clean(m.lang)
  index.sourceId[i] = String(m.sourceId)
  var short_ = [index.title[i], index.author[i], index.artist[i], genres.join(BREAK), index.source[i], index.notes[i], ""].join(BREAK)
  index.from[i] = short_.length
  index.hay[i] = short_ + clean(t.description)
  index.id[i] = m.id
  index.added[i] = localDay(m.added * 1000)
  index.next[i] = localDay(t.nextUpdate)
  index.interval[i] = Math.abs(t.fetchInterval || 0)
  index.unread[i] = m.unread
  index.read[i] = m.read
  index.total[i] = m.total
}

// A new row for the run of key, the rows doubled when they are full.
function newRow(index, key) {
  if ((index.used + 1) * index.size > index.rows.length) {
    var more = new Uint32Array(index.rows.length * 2)
    more.set(index.rows)
    index.rows = more
  }
  return index.rowOf[key] = index.used++
}

// Adds manga i to the row of every run of text from start to end.
function gram(index, i, text, start, end, part) {
  var rowOf = index.rowOf, rows = index.rows, size = index.size
  var w = i >>> 5, bit = 1 << (i & 31)
  var a = 0, b = 0
  for (var k = 0; k < end - start; k++) {
    var code = text.charCodeAt(start + k)
    var c = code < 128 ? ascii[code] : SHARED + 1 + code % (63 - SHARED)
    if (code >= 128) put(index.wide, code, i, size)
    var r = rowOf[part + c]
    if (r === 0) { r = newRow(index, part + c); rows = index.rows }
    rows[r * size + w] |= bit
    if (k > 0) {
      var two = part + TWO + b * 64 + c
      r = rowOf[two]
      if (r === 0) { r = newRow(index, two); rows = index.rows }
      rows[r * size + w] |= bit
    }
    if (k > 1) {
      var three = part + THREE + a * 4096 + b * 64 + c
      r = rowOf[three]
      if (r === 0) { r = newRow(index, three); rows = index.rows }
      rows[r * size + w] |= bit
    }
    a = b
    b = c
  }
}

function grams(index, i) {
  if (!index.rows) {
    index.rowOf = new Int32Array(2 * KEYS)
    index.rows = new Uint32Array(8192 * index.size)
  }
  var text = index.hay[i]
  var title = index.title[i].length
  gram(index, i, text, 0, title, TITLE)
  gram(index, i, text, title + 1, text.length, REST)
}

function finish(index) {
  while (index.built < index.n) column(index, index.built++)
}

// Builds for about budget ms, so the caller spreads the work over several
// turns: the columns first, then the runs. True once all of it is in.
function advance(index, budget) {
  var start = Date.now()
  while (index.built < index.n) {
    column(index, index.built++)
    if (Date.now() - start >= budget) return false
  }
  while (index.grammed < index.n) {
    grams(index, index.grammed++)
    if (Date.now() - start >= budget) break
  }
  return index.grammed === index.n
}

function ready(index) {
  return index.n > 0 && index.grammed === index.n
}

// The manga of mask whose text of part may hold value: those with all its
// runs of three (or its one or two letters).
function inPart(index, value, mask, part) {
  var out = new Uint32Array(mask)
  var rows = index.rows, size = index.size
  var len = value.length
  var runs = len < 3 ? 1 : len - 2
  for (var k = 0; k < runs; k++) {
    var key = symbol(value.charCodeAt(k))
    if (len === 2) key = TWO + key * 64 + symbol(value.charCodeAt(k + 1))
    else if (len > 2) key = THREE + key * 4096 + symbol(value.charCodeAt(k + 1)) * 64 + symbol(value.charCodeAt(k + 2))
    var at = index.rowOf[part + key] * size
    var any = 0
    for (var w = 0; w < size; w++) any |= out[w] &= rows[at + w]
    if (!any) break
  }
  return out
}

// The manga of mask that may hold value in the title (part TITLE), past it
// (REST), or anywhere (no part).
function candidates(index, value, mask, part) {
  if (!ready(index) || !value) return new Uint32Array(mask)
  var size = index.size
  var may = mask
  for (var j = 0; j < value.length; j++) {
    var code = value.charCodeAt(j)
    if (code < 128) continue
    var set = index.wide[code]
    var narrower = new Uint32Array(size)
    if (set) for (var x = 0; x < size; x++) narrower[x] = may[x] & set[x]
    may = narrower
  }
  if (part !== undefined) return inPart(index, value, may, part)
  var out = inPart(index, value, may, TITLE)
  var rest = inPart(index, value, may, REST)
  for (var w = 0; w < size; w++) out[w] |= rest[w]
  return out
}

// Whether candidates() already answers for value: one run of characters that
// share their symbol with no other.
function exact(index, value) {
  if (!ready(index) || value.length > 3) return false
  if (value.length === 1 && value.charCodeAt(0) >= 128) return true
  for (var k = 0; k < value.length; k++) {
    var code = value.charCodeAt(k)
    if (code >= 128 || ascii[code] >= SHARED) return false
  }
  return true
}

// The bits of mask whose manga pass test(i).
function keep(mask, test) {
  var out = new Uint32Array(mask.length)
  for (var w = 0; w < mask.length; w++) {
    var found = 0
    for (var i = w << 5, left = mask[w]; left !== 0; i++, left >>>= 1) {
      if (left & 1 && test(i)) found |= 1 << (i & 31)
    }
    out[w] = found
  }
  return out
}

// keep() for "texts[i] holds value, at from[i] or later", without a call per
// manga: this loop is most of a search's time.
function holding(mask, value, texts, from) {
  var out = new Uint32Array(mask.length)
  for (var w = 0; w < mask.length; w++) {
    var found = 0
    for (var i = w << 5, left = mask[w]; left !== 0; i++, left >>>= 1) {
      if (left & 1 && texts[i].indexOf(value, from === null ? 0 : from[i]) !== -1) found |= 1 << (i & 31)
    }
    out[w] = found
  }
  return out
}

function without(a, b) {
  var out = new Uint32Array(a.length)
  for (var w = 0; w < a.length; w++) out[w] = a[w] & ~b[w]
  return out
}

function none(mask) {
  for (var w = 0; w < mask.length; w++) if (mask[w] !== 0) return false
  return true
}

// found, plus the local manga of mask when the term is "local".
function withLocal(index, value, mask, found) {
  if (value === "local") for (var w = 0; w < found.length; w++) found[w] |= index.local[w] & mask[w]
  return found
}

// The manga of mask a plain word finds, in any field.
function findWord(index, value, mask) {
  if (value === "") return new Uint32Array(mask)
  if (value.indexOf(BREAK) !== -1) return new Uint32Array(mask.length)
  var may = candidates(index, value, mask)
  var found = exact(index, value) ? may : holding(may, value, index.hay, null)
  return withLocal(index, value, mask, found)
}

// The manga of mask with a name of sets that holds value.
function named(sets, value, mask) {
  var out = new Uint32Array(mask.length)
  for (var name in sets) {
    if (name.indexOf(value) === -1) continue
    var set = sets[name]
    for (var w = 0; w < out.length; w++) out[w] |= set[w] & mask[w]
  }
  return out
}

// The manga of mask a field:value term finds. An empty value asks for an
// empty field.
function findField(index, node, mask) {
  var value = node.value
  var field = node.field
  if (field === "sourceId") {
    var id = /^\+?0*(\d+)$/.exec(node.raw)
    return keep(mask, function(i) { return !!id && index.sourceId[i] === id[1] })
  }
  if (value === "") {
    if (field === "description") return keep(mask, function(i) { return index.from[i] === index.hay[i].length })
    var empty = field === "genre" ? index.genres : index[field]
    return keep(mask, function(i) { return empty[i].length === 0 })
  }
  if (value.indexOf(BREAK) !== -1) return new Uint32Array(mask.length)
  if (field === "genre") return named(index.genreSets, value, mask)
  if (field === "source") return withLocal(index, value, mask, named(index.sourceSets, value, mask))
  if (field === "language") return holding(mask, value, index.language, null)
  if (field === "title") {
    var titled = candidates(index, value, mask, TITLE)
    // A character past ASCII is exact over all fields only, not in the title.
    return exact(index, value) && value.charCodeAt(0) < 128 ? titled : holding(titled, value, index.title, null)
  }
  var may = candidates(index, value, mask, REST)
  if (field === "description") return holding(may, value, index.hay, index.from)
  // Few manga have notes.
  if (field === "notes") for (var w = 0; w < may.length; w++) may[w] &= index.noted[w]
  return holding(may, value, index[field], null)
}

function findCompare(index, node, mask) {
  var value = node.value, op = node.op
  var out = new Uint32Array(mask.length)
  if (value === null) return out
  var column = index[node.field]
  var dated = node.field === "added" || node.field === "next"
  // Which of below (1), equal (2) and above (4) the term takes.
  var takes = op === "=" ? 2 : op === ">" ? 4 : op === "<" ? 1 : op === ">=" ? 6 : 3
  for (var w = 0; w < mask.length; w++) {
    var found = 0
    for (var i = w << 5, left = mask[w]; left !== 0; i++, left >>>= 1) {
      if (!(left & 1)) continue
      var v = column[i]
      if ((!dated || v >= 0) && (takes & (v < value ? 1 : v > value ? 4 : 2)) !== 0) found |= 1 << (i & 31)
    }
    out[w] = found
  }
  return out
}

// Numbers narrow cheapest, then terms; groups last, over what is left.
function cost(node) {
  return node.kind === "compare" ? 0 : node.kind === "word" || node.kind === "field" ? 1 : 2
}

// The manga of mask that node matches.
function evaluate(index, node, mask) {
  var found, w
  switch (node.kind) {
    case "and":
      var left = mask
      var order = node.children.slice().sort(function(a, b) { return cost(a) - cost(b) })
      for (var i = 0; i < order.length && !none(left); i++) left = evaluate(index, order[i], left)
      return left
    case "or":
      var out = new Uint32Array(mask.length)
      var rest = mask
      for (var j = 0; j < node.children.length && !none(rest); j++) {
        found = evaluate(index, node.children[j], rest)
        for (w = 0; w < out.length; w++) out[w] |= found[w]
        rest = without(rest, found)
      }
      return out
    case "not":
      return without(mask, evaluate(index, node.child, mask))
    case "word":
      found = findWord(index, node.value, mask)
      break
    case "field":
      found = findField(index, node, mask)
      break
    case "compare":
      found = findCompare(index, node, mask)
      break
    default:
      return mask
  }
  return node.not ? without(mask, found) : found
}

// The manga of the index that match query, as bits.
function find(index, query) {
  // An empty library has no rows to look in.
  if (!index.n) return index.all
  finish(index)
  return evaluate(index, parse(query), index.all)
}

// The manga of list that are in found, in list's order. One the index does
// not hold is left out. A list asked about again, as on every keystroke, has
// its places looked up once.
function matching(index, found, list) {
  if (index.listed !== list) {
    index.listed = list
    index.at = new Int32Array(list.length)
    for (var j = 0; j < list.length; j++) {
      var place = index.pos[list[j].id]
      index.at[j] = place === undefined ? -1 : place
    }
  }
  var at = index.at
  var out = []
  for (var k = 0; k < list.length; k++) {
    var i = at[k]
    if (i >= 0 && (found[i >>> 5] & (1 << (i & 31))) !== 0) out.push(list[k])
  }
  return out
}

if (typeof module !== "undefined") {
  module.exports = {
    tokenize: tokenize,
    parse: parse,
    build: build,
    advance: advance,
    find: find,
    matching: matching,
    dayKey: dayKey
  }
}
