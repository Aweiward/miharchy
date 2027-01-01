.pragma library
.import "Prefs.js" as Prefs

// Chapter actions any view can run on a set of chapters: mark read or
// unread, bookmark, and push the trackers after. Also the manga's chapter
// list as shown: its filters, excluded scanlators and sort (Mihon's
// chapterFlags and excluded_scanlators), the next chapter to read. Pure,
// so tests/chapters.test.js pins it; Main.qml's markChapters() sends the
// action payloads, for every view.

// chapters: [{ id, read, lastPage }]. Mihon's SetReadStatus: marking read
// touches the unread chapters and keeps their page; marking unread touches
// the read or started ones and sends them back to page 1. null when nothing
// changes.
// One chapter.update; page 0 on the ones already there is no change, and
// core stamps no History for an unread reset.
function markPayload(chapters, read) {
  var todo = chapters.filter(function(c) { return read ? !c.read : c.read || c.lastPage > 0 })
  if (!todo.length) return null
  var ids = todo.map(function(c) { return c.id })
  return { route: "chapter.update", body: read ? { ids: ids, isRead: true } : { ids: ids, isRead: false, lastPageRead: 0 } }
}

// One key toggles: Mihon's menu offers bookmark while any chapter lacks
// one, else remove. null when nothing changes.
function bookmarkPayload(chapters) {
  var bookmarked = chapters.some(function(c) { return !c.bookmarked })
  var todo = chapters.filter(function(c) { return c.bookmarked !== bookmarked })
  return todo.length ? { route: "chapter.update", body: { ids: todo.map(function(c) { return c.id }), isBookmarked: bookmarked } } : null
}

// A mark read asks for the tracker push: core's track.progress sends each
// tracker the highest read chapter number, when it is above the tracker's.
// null for no manga.
function trackPayload(mangaIds) {
  if (!mangaIds.length) return null
  return { route: "track.progress", body: { mangaIds: unique(mangaIds) } }
}

function unique(ids) {
  return ids.filter(function(id, i) { return ids.indexOf(id) === i })
}

// What a manual mark read does to the trackers, by the setting
// trackOnMarkRead (Mihon's autoUpdateTrackOnMarkRead): "push" at once,
// "check" whether to ask first, or null.
function afterMarkRead(setting) {
  return { always: "push", ask: "check" }[setting] || null
}

// The data trackAsk reads, as done(reply). Core answers in three routes,
// put together here in the shape trackAsk reads.
function trackCheckLoad(send, mangaIds, done) {
  if (!mangaIds.length) return done({ state: "ok", data: {} })
  var ids = unique(mangaIds)
  send({ route: "tracker.list" }, function(list) {
    if (list.state !== "ok") return done(list)
    send({ route: "track.list", body: { mangaIds: ids } }, function(tracks) {
      if (tracks.state !== "ok") return done(tracks)
      send({ route: "chapter.list", body: { mangaIds: ids } }, function(ch) {
        if (ch.state !== "ok") return done(ch)
        var loggedIn = {}
        list.data.trackers.forEach(function(t) { loggedIn[t.id] = t.isLoggedIn === true })
        var data = {}
        ids.forEach(function(id) {
          var n = Number(id)
          var top = ch.data.chapters.filter(function(c) { return c.mangaId === n && c.isRead })
            .reduce(function(a, c) { return !a || c.chapterNumber > a.chapterNumber ? c : a }, null)
          data["m" + n] = { id: n, trackRecords: { nodes: tracks.data.tracks.filter(function(t) { return t.mangaId === n }).map(function(t) {
            return { lastChapterRead: t.lastChapterRead, tracker: { isLoggedIn: loggedIn[t.trackerId] === true } }
          }) } }
          data["r" + n] = { nodes: top ? [{ chapterNumber: top.chapterNumber }] : [] }
        })
        done({ state: "ok", data: data })
      })
    })
  })
}

// trackCheckLoad's data -> { mangaIds, chapter } to ask about, or null.
// As Mihon: ask only when a logged-in tracker sits below the chapter the
// push would send. chapter: that number when one manga is asked about.
function trackAsk(data) {
  var due = []
  Object.keys(data).filter(function(k) { return k.charAt(0) === "m" && data[k] }).forEach(function(k) {
    var id = data[k].id
    var top = (data["r" + id] && data["r" + id].nodes[0]) || null
    if (!top) return
    var behind = data[k].trackRecords.nodes.some(function(t) { return t.tracker.isLoggedIn && t.lastChapterRead < top.chapterNumber })
    if (behind) due.push({ id: id, chapter: top.chapterNumber })
  })
  if (!due.length) return null
  return { mangaIds: due.map(function(d) { return d.id }), chapter: due.length === 1 ? due[0].chapter : null }
}

// The question, as Mihon's snackbar words it.
function trackAskText(ask) {
  return ask.chapter !== null ? "Update trackers to chapter " + (Math.round(ask.chapter * 100) / 100) + "?" : "Update trackers for " + ask.mangaIds.length + " manga?"
}

// Chapters here are the shape Browse.toChapters() builds.
var FILTERS = [
  { id: "unread", label: "Unread", test: function(c) { return !c.read } },
  { id: "downloaded", label: "Downloaded", test: function(c) { return c.downloaded } },
  { id: "bookmarked", label: "Bookmarked", test: function(c) { return c.bookmarked } }
]

// A name's runs of digits and of other characters, without case or accents.
function runs(name) {
  return String(name || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().match(/\d+|\D+/g) || []
}

// Chapter 2 before Chapter 10. QML's engine ignores localeCompare's numeric
// and sensitivity options, so digit runs are compared as numbers here.
// ponytail: splits both names on every comparison; cache per chapter if an
// alphabetical sort of a long list shows up in a profile.
function naturalCompare(a, b) {
  var x = runs(a), y = runs(b)
  for (var i = 0; i < x.length && i < y.length; i++) {
    var n = /^\d/.test(x[i]) && /^\d/.test(y[i]) ? x[i] - y[i] : x[i].localeCompare(y[i])
    if (n) return n
  }
  return x.length - y.length
}

// Mihon's sorts, including CHAPTER_SORTING_ALPHABET; source order still
// breaks ties.
var SORTS = [
  { id: "source", label: "By source", value: function(c) { return c.sourceOrder } },
  { id: "number", label: "By chapter number", value: function(c) { return c.number } },
  { id: "uploadDate", label: "By upload date", value: function(c) { return c.uploadDate } },
  { id: "alphabet", label: "By alphabet", compare: function(a, b) { return naturalCompare(a.name, b.name) } }
]

// How a chapter is named: its source title, or "Chapter N" (Mihon's
// display mode), kept per manga as chapterDisplay.
var DISPLAYS = [
  { id: "title", label: "Source title" },
  { id: "number", label: "Chapter number" }
]

// name unless mode is "number" and number is a recognized one: Mihon takes
// any number from 0 up, and core sends -1 for none. 12 reads "Chapter 12",
// 12.5 "Chapter 12.5".
function label(name, number, mode) {
  var n = number === null || number === undefined || String(number).trim() === "" ? NaN : Number(number)
  if (mode !== "number" || !isFinite(n) || n < 0) return name
  return "Chapter " + Math.round(n * 100) / 100
}

// The mode a manga's metas (core's [{ key, value }]) pick, else fallback.
function displayOf(metas, fallback) {
  var m = (metas || []).filter(function(x) { return x.key === Prefs.PREFIX + "chapterDisplay" })[0]
  return m && DISPLAYS.some(function(d) { return d.id === m.value }) ? m.value : fallback
}

function filterKey(f) {
  return "chapterFilter" + f.id.charAt(0).toUpperCase() + f.id.slice(1)
}

// Kept per manga through Prefs (with a mangaId); the global value is the
// default for every manga. Source order, newest first, as Mihon starts.
var PREFS = FILTERS.map(function(f) { return { key: filterKey(f), default: "off", options: Prefs.TRI_STATE } }).concat([
  { key: "chapterSort", default: "source", options: SORTS.map(function(s) { return s.id }) },
  { key: "chapterSortDirection", default: "desc", options: ["asc", "desc"] },
  { key: "chapterDisplay", default: "title", options: DISPLAYS.map(function(d) { return d.id }) }
])

// Mihon's excluded scanlators: per manga only, so never a default and
// never in PREFS, which "save as default" copies to every manga. The value
// is a JSON list of names.
var SCANLATOR_PREFS = [{ key: "excludedScanlators", default: "[]" }]

function excluded(prefs) {
  try {
    var names = JSON.parse(prefs.excludedScanlators || "[]")
    return Array.isArray(names) ? names.map(String) : []
  } catch (e) {
    return []
  }
}

// The manga's scanlators, A to Z ignoring case, as Mihon's dialog lists them.
function scanlators(chapters) {
  var names = []
  chapters.forEach(function(c) { if (c.scanlator && names.indexOf(c.scanlator) === -1) names.push(c.scanlator) })
  return names.sort(function(a, b) { return a.toLowerCase().localeCompare(b.toLowerCase()) })
}

function sortOf(prefs) {
  return SORTS.filter(function(s) { return s.id === prefs.chapterSort })[0] || SORTS[0]
}

// Negative when a comes before b in ascending order. Numeric sorts subtract;
// alphabet compares names. Source order breaks ties either way.
function compared(sort, a, b) {
  var n = sort.compare ? sort.compare(a, b) : (sort.value(a) - sort.value(b))
  return n || (a.sourceOrder - b.sourceOrder)
}

// The chapters that pass every filter and whose scanlator is not excluded,
// sorted; descending is newest first, and source order breaks ties. A copy:
// the list given stays in source order, which the reader turns chapters by.
function apply(chapters, prefs) {
  var sort = sortOf(prefs)
  var dir = prefs.chapterSortDirection === "asc" ? 1 : -1
  var gone = excluded(prefs)
  return chapters.filter(function(c) { return gone.indexOf(c.scanlator) === -1 && passes(c, prefs) }).sort(function(a, b) {
    return dir * compared(sort, a, b)
  })
}

function passes(c, prefs) {
  return FILTERS.every(function(f) {
    var state = prefs[filterKey(f)]
    return state === "off" || f.test(c) === (state === "include")
  })
}

// The reader's chapter list, like Mihon's ReaderViewModel.chapterList: the
// manga's chosen sort, read ascending whatever the list's direction. skip:
// the { read, filtered, dupe, downloaded } reader settings (downloaded:
// Downloaded only is on, which Mihon's reader applies whatever skip
// filtered says). Skip read, skip filtered and downloaded drop chapters; skip duplicates keeps one chapter per chapter number: the
// one opened, else one by its scanlator, else the first in reading order.
// An excluded scanlator's chapters drop whatever the skip settings say, as
// Mihon's applyScanlatorFilter. The chapter opened always stays. Newest
// first, because the reader reverses its input.
function readingOrder(chapters, prefs, chapterId, skip) {
  var sort = sortOf(prefs)
  var gone = excluded(prefs)
  var opened = chapters.filter(function(c) { return c.id === chapterId })[0]
  var list = chapters.filter(function(c) {
    return c === opened || gone.indexOf(c.scanlator) === -1 && !(skip.read && c.read) && !(skip.filtered && !passes(c, prefs)) && !(skip.downloaded && !c.downloaded)
  }).sort(function(a, b) {
    return compared(sort, a, b)
  })
  if (skip.dupe && opened) {
    var groups = {}
    var numbers = []
    list.forEach(function(c) {
      if (!groups[c.number]) { groups[c.number] = []; numbers.push(c.number) }
      groups[c.number].push(c)
    })
    list = numbers.map(function(n) {
      var g = groups[n]
      return g.indexOf(opened) !== -1 ? opened : g.filter(function(c) { return c.scanlator === opened.scanlator })[0] || g[0]
    })
  }
  return list.reverse()
}

// The panel: each filter with its state, each of the manga's scanlators
// ("exclude" or "off"), each sort with "asc" or "desc" on the chosen one
// and "" on the rest, the two chapter labels ("on" for the chosen), then
// the two ways to save as default, then Reset (Mihon's reset to defaults).
// names: scanlators().
function rows(prefs, names) {
  var gone = excluded(prefs)
  return FILTERS.map(function(f) {
    return { kind: "filter", id: f.id, label: f.label, state: prefs[filterKey(f)] }
  }).concat(names.map(function(n) {
    return { kind: "scanlator", id: n, label: n, state: gone.indexOf(n) === -1 ? "off" : "exclude" }
  })).concat(SORTS.map(function(s) {
    return { kind: "sort", id: s.id, label: s.label, state: s === sortOf(prefs) ? prefs.chapterSortDirection : "" }
  })).concat(DISPLAYS.map(function(d) {
    return { kind: "display", id: d.id, label: d.label, state: d.id === prefs.chapterDisplay ? "on" : "" }
  })).concat([
    { kind: "default", id: "default", label: "Save as default", state: "" },
    { kind: "default", id: "defaultAll", label: "Save as default for every manga in the library", state: "" },
    { kind: "reset", id: "reset", label: "Reset", state: "" }
  ])
}

// What Enter on a row changes, as [{ key, value }] for Prefs. Mihon's
// SetMangaChapterFlags: the chosen sort flips, a new one starts ascending.
function choose(prefs, row) {
  if (row.kind === "scanlator") {
    var rest = excluded(prefs).filter(function(n) { return n !== row.id })
    return [{ key: "excludedScanlators", value: JSON.stringify(row.state === "exclude" ? rest : rest.concat([row.id])) }]
  }
  if (row.kind === "filter") return [{ key: filterKey(row), value: Prefs.TRI_STATE[(Prefs.TRI_STATE.indexOf(row.state) + 1) % Prefs.TRI_STATE.length] }]
  if (row.kind === "display") return [{ key: "chapterDisplay", value: row.id }]
  if (row.kind !== "sort") return []
  if (row.state) return [{ key: "chapterSortDirection", value: row.state === "asc" ? "desc" : "asc" }]
  return [{ key: "chapterSort", value: row.id }, { key: "chapterSortDirection", value: "asc" }]
}

// The ids as an object's keys, for a look-up per chapter.
function idSet(ids) {
  var set = {}
  for (var i = 0; ids && i < ids.length; i++) set[ids[i]] = true
  return set
}

// The chapters an action takes. picked: null for a v range (anchor -1 is
// the cursor alone), or the ids of a set A or I made. Only shown chapters
// are returned, so a filter never lets a hidden one ride along.
function marked(shown, cursor, anchor, picked) {
  if (picked) {
    var have = idSet(picked)
    return shown.filter(function(c) { return have[c.id] === true })
  }
  if (anchor < 0) return shown[cursor] ? [shown[cursor]] : []
  return shown.slice(Math.min(cursor, anchor), Math.max(cursor, anchor) + 1)
}

function selectAll(shown) {
  return shown.map(function(c) { return c.id })
}

// Invert among the chapters shown. Invert of nothing selects all, as
// Updates and the Library do.
function invert(shown, selectedIds) {
  var have = idSet(selectedIds)
  return shown.filter(function(c) { return !have[c.id] }).map(function(c) { return c.id })
}

// Invert the current selection among shown. QML lists that crossed a
// binding have no map(), so the ids are taken here.
function invertShown(shown, cursor, anchor, picked, selecting) {
  var current = selecting ? marked(shown, cursor, anchor, picked) : []
  return invert(shown, current.map(function(c) { return c.id }))
}

// A row's check box: the ids now selected, with this chapter put in or taken
// out. A v range becomes such a set, so its other rows stay.
function toggleShown(shown, cursor, anchor, picked, id) {
  var have = marked(shown, cursor, anchor, picked).map(function(c) { return c.id })
  return have.indexOf(id) !== -1 ? have.filter(function(h) { return h !== id }) : have.concat([id])
}

// Mihon's "mark previous as read": the chapters before the one under the
// cursor in reading order, among those shown. shown: apply()'s list.
function previous(shown, cursor, prefs) {
  return prefs.chapterSortDirection === "asc" ? shown.slice(0, cursor) : shown.slice(cursor + 1)
}

// Mihon's getNextUnread: the first unread chapter in reading order among
// those shown, or null.
function nextUnread(shown, prefs) {
  var unread = shown.filter(function(c) { return !c.read })
  if (!unread.length) return null
  return prefs.chapterSortDirection === "asc" ? unread[0] : unread[unread.length - 1]
}

// Mihon's download menu (DownloadDropdownMenu), plus Next 2, for a manga
// and for a set of manga (NextChapters.js). count: how many unread
// chapters a "next" row takes; the custom row asks for it.
var DOWNLOADS = [
  { id: "next", count: 1, label: "Next chapter" },
  { id: "next", count: 2, label: "Next 2 chapters" },
  { id: "next", count: 5, label: "Next 5 chapters" },
  { id: "next", count: 10, label: "Next 10 chapters" },
  { id: "next", count: 25, label: "Next 25 chapters" },
  { id: "next", count: 0, label: "Next chapters, how many: type a number" },
  { id: "unread", label: "Unread chapters" },
  { id: "bookmarked", label: "Bookmarked chapters" }
]

// The chapters a download row queues. "next" tops up, for a manga's menu
// and a set's (NextChapters.js) alike: of the first count unread chapters
// in reading order, by the filters and excluded scanlators with the
// downloaded filter off, those not on disk; one on disk counts toward
// count. "unread" and "bookmarked" follow MangaViewModel's
// getUnreadChaptersSorted and getBookmarkedChapters: not on disk yet, never
// an excluded scanlator's, and only those the filters show while skip
// filtered is on.
function toDownload(chapters, prefs, skipFiltered, row, count) {
  if (row.id === "next") {
    var p = Prefs.force(prefs, "chapterFilterDownloaded", "off", true)
    var next = apply(chapters, p).filter(function(c) { return !c.read })
    if (p.chapterSortDirection !== "asc") next.reverse()
    return next.slice(0, count).filter(function(c) { return !c.downloaded })
  }
  var gone = excluded(prefs)
  var pool = chapters.filter(function(c) {
    return !c.downloaded && gone.indexOf(c.scanlator) === -1 && (!skipFiltered || passes(c, prefs))
  })
  if (row.id === "bookmarked") return pool.filter(function(c) { return c.bookmarked })
  return pool.filter(function(c) { return !c.read })
}

// The custom amount typed, or 0 for anything but a whole number above 0.
function count(text) {
  return /^\s*\d+\s*$/.test(text) ? parseInt(text, 10) : 0
}

// Mihon says Start until any chapter is read. "" with nothing to read.
function resumeLabel(chapters, next) {
  if (!next) return ""
  if (!chapters.some(function(c) { return c.read })) return "Start"
  return "Resume " + (next.number >= 0 ? "chapter " + next.number : next.name)
}

if (typeof module !== "undefined") {
  module.exports = {
    PREFS: PREFS,
    DISPLAYS: DISPLAYS,
    label: label,
    displayOf: displayOf,
    SCANLATOR_PREFS: SCANLATOR_PREFS,
    scanlators: scanlators,
    excluded: excluded,
    DOWNLOADS: DOWNLOADS,
    toDownload: toDownload,
    count: count,
    markPayload: markPayload,
    bookmarkPayload: bookmarkPayload,
    trackPayload: trackPayload,
    afterMarkRead: afterMarkRead,
    trackCheckLoad: trackCheckLoad,
    trackAsk: trackAsk,
    trackAskText: trackAskText,
    apply: apply,
    readingOrder: readingOrder,
    rows: rows,
    choose: choose,
    marked: marked,
    selectAll: selectAll,
    invert: invert,
    invertShown: invertShown,
    idSet: idSet,
    toggleShown: toggleShown,
    previous: previous,
    nextUnread: nextUnread,
    resumeLabel: resumeLabel
  }
}
