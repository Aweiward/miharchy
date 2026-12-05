.pragma library
.import "Prefs.js" as Prefs
.import "Library.js" as Library
.import "Browse.js" as Browse
.import "Chapters.js" as Chapters
.import "History.js" as History

// Up next (GLOSSARY.md): the library manga a peek offers, each with its
// next chapter, in tiers. Derived from read state each time; nothing is
// stored. Pure, so tests/upnext.test.js pins it; shell.qml peek() runs
// load() and opens the head of list(), or for the next key after().

// ponytail: fixed; Settings rows if they turn out wrong.
var CLOSE_UNREAD = 5
var FRESH_DAYS = 7

// The global metas load() reads: the chapter prefs and History's cutoff.
function metaKeys() {
  return Prefs.keys(Library.CHAPTER_PREFS).concat([History.CLEARED_KEY])
}

// The most chapters one chapter.list request asks for: the whole library
// at once ran core out of memory at 2,000 manga.
var BATCH = 20000

// Up next, list() for the library on core: send(payload, done) is
// Session.send on core's config. Core (ADR 0010) takes library.list, the
// global chapter prefs, then the chapters of the manga with an unread one
// (the rest have no next chapter), BATCH at most per request, each batch
// ranked and let go before the next. done gets { state, message?, data },
// data being list()'s.
function load(send, downloadedOnly, now, done) {
  send({ route: "library.list" }, function(lib) {
    if (lib.state !== "ok") return done(lib)
    send({ route: "meta.get", body: { scope: "global", keys: metaKeys() } }, function(meta) {
      if (meta.state !== "ok") return done(meta)
      var batches = [], size = 0
      lib.data.mangas.forEach(function(m) {
        if (!(m.unreadCount > 0)) return
        if (!batches.length || size + m.chapterCount > BATCH) { batches.push([]); size = 0 }
        batches[batches.length - 1].push(m)
        size += m.chapterCount
      })
      var rows = []
      var next = function(i) {
        if (i === batches.length) return done({ state: "ok", data: order(rows) })
        send({ route: "chapter.list", body: { mangaIds: batches[i].map(function(m) { return m.id }) } }, function(ch) {
          if (ch.state !== "ok") return done(ch)
          rows = rows.concat(ranked(fromCore({ mangas: batches[i] }, ch.data, meta.data), downloadedOnly, now))
          next(i + 1)
        })
      }
      next(0)
    })
  })
}

// Core's three replies -> the data list() reads.
function fromCore(lib, ch, meta) {
  var byManga = {}
  ch.chapters.forEach(function(c) { (byManga[c.mangaId] = byManga[c.mangaId] || []).push(c) })
  return {
    metas: { nodes: meta.metas },
    mangas: { nodes: lib.mangas.map(function(m) {
      return { id: m.id, title: m.title, inLibraryAt: m.inLibraryAt, source: m.source, meta: m.meta, chapters: { nodes: byManga[m.id] || [] } }
    }) }
  }
}

// data: load()'s reply. -> [{ mangaId, chapterId, tier, title, chapter,
// page, pages, unread, update }], the head first. tier: 1 partly read, 2
// close to caught up, 3 a fresh update. page: the next chapter's
// lastPageRead, pages its page count (0 when the server has none yet);
// unread: what the filters leave; update: the newest shown update's
// fetchedAt in seconds, 0 for none. The popup's reasons read these.
function list(data, downloadedOnly, now) {
  return order(ranked(data, downloadedOnly, now))
}

// Each manga's { tier, at, entry }, in library order, for order().
function ranked(data, downloadedOnly, now) {
  var rows = []
  var freshSince = now / 1000 - FRESH_DAYS * 86400
  var cleared = History.metaValue(data.metas && data.metas.nodes, History.CLEARED_KEY)
  ;((data.mangas && data.mangas.nodes) || []).forEach(function(m) {
    if (!m.source) return
    var prefs = Library.chapterPrefs({ metas: data.metas, manga: m }, downloadedOnly)
    var shown = Chapters.apply(Browse.toChapters(m.chapters.nodes), prefs)
    var next = Chapters.nextUnread(shown, prefs)
    if (!next) return
    var ids = {}
    shown.forEach(function(c) { ids[c.id] = true })
    var newest = function(field, keep) {
      return m.chapters.nodes.filter(keep).reduce(function(at, c) { return Math.max(at, Number(c[field]) || 0) }, 0)
    }
    var lastRead = newest("lastReadAt", function() { return true })
    // A shown update, as Updates.recent() has it: fetched after the manga joined the library.
    var update = newest("fetchedAt", function(c) { return !c.isRead && ids[c.id] && Number(c.fetchedAt) > Number(m.inLibraryAt) })
    var unread = shown.filter(function(c) { return !c.read }).length
    // A manga hidden on History counts as never read, as on History.
    var hidden = lastRead > 0 && lastRead <= Math.max(cleared, History.metaValue(m.meta, History.HIDDEN_KEY))
    var started = !hidden && (lastRead > 0 || shown.some(function(c) { return c.read }))
    var tier = started && next.lastPage > 0 ? 0 : started && unread <= CLOSE_UNREAD ? 1 : update > freshSince ? 2 : -1
    if (tier === -1) return
    var pages = Number(m.chapters.nodes.filter(function(c) { return c.id === next.id })[0].pageCount) || 0
    rows.push({
      tier: tier,
      at: tier === 2 ? update : lastRead,
      entry: { mangaId: m.id, chapterId: next.id, tier: tier + 1, title: String(m.title || ""), chapter: next.name, page: next.lastPage, pages: Math.max(0, pages), unread: unread, update: update }
    })
  })
  return rows
}

// ranked()'s rows -> the entries, tier by tier, the latest first in each.
function order(rows) {
  var tiers = [[], [], []]
  rows.forEach(function(r) { tiers[r.tier].push(r) })
  var out = []
  tiers.forEach(function(t) {
    t.sort(function(a, b) { return b.at - a.at }).forEach(function(e) { out.push(e.entry) })
  })
  return out
}

// The next key's pick from list(): the manga after mangaId (the reader's,
// null with the reader closed, which counts as the head) in order, the
// manga ids of Up next when the run of next presses began, wrapping from
// the last to the head. Opening a chapter moves its manga to the head of
// list(), so a fresh list would only ever offer the previous one. A manga
// that left Up next since is skipped. A manga not in order gives the head
// of list; an empty list gives undefined.
function after(list, order, mangaId) {
  var i = mangaId === null ? 0 : order.indexOf(mangaId)
  if (i === -1) return list[0]
  for (var k = 1; k <= order.length; k++) {
    var id = order[(i + k) % order.length]
    var e = list.filter(function(x) { return x.mangaId === id })[0]
    if (e) return e
  }
  return list[0]
}

if (typeof module !== "undefined") {
  module.exports = {
    BATCH: BATCH,
    metaKeys: metaKeys,
    fromCore: fromCore,
    load: load,
    list: list,
    after: after
  }
}
