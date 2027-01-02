.pragma library
.import "Model.js" as Model
.import "Browse.js" as Browse
.import "GlobalSearch.js" as GlobalSearch
.import "Library.js" as Library

// Migrate: move a library manga to another source, as Mihon's
// MigrateMangaUseCase does. The old manga is read from the server's
// database only, never from its source, which may be gone. Core writes a
// migration (manga.migrate); this decides what to ask for and what the
// screens show. Pure, so tests/migrate.test.js pins it; MigrateView.qml
// wires it. send(payload, done) is as Session.send gives it.

// Mihon's BaseSmartSearchEngine.MIN_ELIGIBLE_THRESHOLD.
var THRESHOLD = 0.5

function copy(o, changes) {
  var c = {}
  for (var k in o) c[k] = o[k]
  for (var j in changes) c[j] = changes[j]
  return c
}

// Mihon's Chapter.isRecognizedNumber: sources give -1 for a chapter whose
// number they could not parse.
function recognized(c) {
  return c.chapterNumber >= 0
}

// A chapter's number as both sides of a match compare it, as manga.migrate
// does (NUMBER in core's Migrate.kt): an older restore stored 10.1 as
// 10.100000381469727.
function number(c) {
  return Math.round(c.chapterNumber * 1000) / 1000
}

// Chapter nodes { id, chapterNumber, isRead, isBookmarked } of both manga ->
// the target chapter ids to mark { read, bookmark }. As in Mihon, every
// target chapter up to the highest number read on the old manga is read,
// and a bookmark moves to the chapters with its number. Mihon copies the
// first same-numbered chapter's bookmark; any bookmarked scanlator variant
// counts here, so the order chapters come in cannot lose one. Neither ever
// clears what the target already has.
function plan(oldChapters, targetChapters) {
  var maxRead = -1
  var marked = {}
  oldChapters.filter(recognized).forEach(function(c) {
    if (c.isRead) maxRead = Math.max(maxRead, number(c))
    if (c.isBookmarked) marked[number(c)] = true
  })
  var target = targetChapters.filter(recognized)
  var id = function(c) { return c.id }
  return {
    read: target.filter(function(c) { return !c.isRead && number(c) <= maxRead }).map(id),
    bookmark: target.filter(function(c) { return !c.isBookmarked && marked[number(c)] === true }).map(id)
  }
}

// A fetched target's manga when it is already in the library, which makes the
// migration a merge: its own state wins, as manga.migrate has it. Else null.
function mergeInto(target) {
  return target.inLibrary ? target : null
}

// An old manga node -> its tracks: [{ id, tracker }].
function trackRecords(old) {
  return ((old.trackRecords && old.trackRecords.nodes) || []).map(function(n) { return { id: n.id, tracker: String(n.tracker.name) } })
}

// The old manga's tracks that go along: all but Komga's and Kavita's, which
// name the old series. In a merge (merge: the kept copy) only those on trackers
// it has no track on.
function movingTracks(old, merge) {
  var has = merge ? trackRecords(merge).map(function(t) { return t.tracker }) : []
  var nodes = ((old.trackRecords && old.trackRecords.nodes) || []).filter(function(n) { return !n.tracker.enhanced })
  return trackRecords({ trackRecords: { nodes: nodes } }).filter(function(t) { return has.indexOf(t.tracker) === -1 })
}

function downloaded(old) {
  return old.chapters.nodes.filter(function(c) { return c.isDownloaded }).map(function(c) { return c.id })
}

function levenshtein(a, b) {
  var row = []
  for (var j = 0; j <= b.length; j++) row.push(j)
  for (var i = 1; i <= a.length; i++) {
    var diag = row[0]
    row[0] = i
    for (var k = 1; k <= b.length; k++) {
      var up = row[k]
      row[k] = Math.min(row[k] + 1, row[k - 1] + 1, diag + (a.charAt(i - 1) === b.charAt(k - 1) ? 0 : 1))
      diag = up
    }
  }
  return row[b.length]
}

// NormalizedLevenshtein.similarity, which Mihon's smart search uses.
function similarity(a, b) {
  var longest = Math.max(a.length, b.length)
  return longest === 0 ? 1 : 1 - levenshtein(a, b) / longest
}

// BaseSmartSearchEngine.baseSearch's choice from the results of a manga's
// queries: { item, more }, or null. One query with one result is taken as it
// is. Else each result scores by its title, ignoring case, and one that
// several queries found scores higher. more: how many others pass too.
function bestMatch(title, results, queries) {
  if (queries === 1 && results.length === 1) return { item: results[0], more: 0 }
  var found = []
  results.forEach(function(m) {
    var same = found.filter(function(f) { return f.item.id === m.id })[0]
    if (same) same.times++
    else found.push({ item: m, times: 1, similarity: similarity(title.toLowerCase(), m.title.toLowerCase()) })
  })
  var eligible = found.filter(function(f) { return f.similarity >= THRESHOLD })
  var score = function(f) { return 1 - Math.pow(1 - f.similarity, f.times) }
  var best = eligible.reduce(function(a, f) { return !a || score(f) > score(a) ? f : a }, null)
  return best ? { item: best.item, more: eligible.length - 1 } : null
}

// Mihon's [^\p{L}0-9- ]. QML's engine takes \p{L} and matches nothing with
// it, so this lists the signs of ASCII, Latin-1, and the East Asian blocks.
var SIGNS = /[\u0000-\u001f!-,.\/:-@\[-`{-\u00a9\u00ab-\u00b4\u00b6-\u00b9\u00bb-\u00bf\u00d7\u00f7\u2000-\u2bff\u3000-\u3004\u3008-\u3020\u3030\u30fb\ufe10-\ufe6f\uff01-\uff20\uff3b-\uff40\uff5b-\uff65]/g

function withoutBrackets(text, forward) {
  var opening = forward ? "([<{" : ")]}>"
  var closing = forward ? ")]}>" : "([<{"
  var depth = 0
  var chars = forward ? text.split("") : text.split("").reverse()
  var kept = chars.filter(function(c) {
    if (opening.indexOf(c) !== -1) depth++
    else if (closing.indexOf(c) !== -1) depth = Math.max(0, depth - 1)
    else return depth === 0
    return false
  })
  return (forward ? kept : kept.reverse()).join("")
}

// BaseSmartSearchEngine's advanced search: the title without brackets, signs
// and a Russian chapter suffix, then its two longest words, the longest, the
// first two and the first.
function deepQueries(title) {
  var lower = title.toLowerCase()
  var clean = withoutBrackets(lower, true)
  if (clean.length <= 5) clean = withoutBrackets(lower, false)
  clean = clean.replace(/(- часть|- глава) \d*/g, " ").trim()
  var latin = clean.replace(/[^a-zA-Z0-9- ]/g, " ")
  // A title in another script keeps its letters.
  clean = latin.replace(/[^a-zA-Z0-9]/g, "").length <= 5 ? clean.replace(SIGNS, " ") : latin
  clean = clean.trim().replace(/ - /g, " ").replace(/ +/g, " ").trim() || title
  var words = clean.split(" ")
  var longest = words.map(function(w, i) { return { word: w, at: i } })
    .sort(function(a, b) { return b.word.length - a.word.length || a.at - b.at })
    .map(function(w) { return w.word })
  return [[clean], longest.slice(0, 2), longest.slice(0, 1), words.slice(0, 2), words.slice(0, 1)]
    .map(function(q) { return q.join(" ").trim() })
    .filter(function(q, i, all) { return all.indexOf(q) === i })
}

// Looks for manga ({ id, title, highest, stalled }) on one source, and reads
// the chapters of the match. options: { extra, deep }. In the background a
// source that wants a human check fails at once. done({ match }), done({})
// with none, or done({ problem: { source, reply } }): a source that failed is
// not one without the manga, and neither is one whose answer makes no sense. A
// stalled manga takes only a match with a higher chapter number than its own
// highest.
function searchSource(send, manga, source, options, background, done) {
  var over = false
  var end = function(o) {
    over = true
    done(o)
  }
  var problem = function(reply) { end({ problem: { source: source, reply: reply } }) }
  // The review waits for done(), so a step that throws still ends the search.
  var safe = function(step) {
    return function(r) {
      try {
        step(r)
      } catch (e) {
        if (over) throw e
        problem({ state: "error", kind: "", message: "The source's answer could not be read: " + e.message, data: null })
      }
    }
  }
  var queries = []
  var results = []
  var failed = null
  var left = 0
  var body = function(fields) { return background ? copy(fields, { background: true }) : fields }
  var choose = function() {
    var best = bestMatch(manga.title, [].concat.apply([], results), queries.length)
    if (!best) return failed ? problem(failed) : end({})
    if (best.item.id === manga.id) return end({})
    send({ route: "manga.refresh", body: body({ id: best.item.id }) }, safe(function(r) {
      if (r.state !== "ok") return problem(r)
      var match = asMatch(r.data, source, best.more)
      end(manga.stalled && match.latest <= manga.highest ? {} : { match: match })
    }))
  }
  safe(function() {
    queries = options.deep ? deepQueries(manga.title) : [manga.title]
    results = queries.map(function() { return [] })
    left = queries.length
    queries.forEach(function(q, i) {
      send({ route: "source.search", body: body({ source: source.id, page: 1, query: (q + " " + (options.extra || "")).trim() }) }, safe(function(r) {
        if (over) return
        if (r.state === "ok") results[i] = r.data.mangas || []
        else if (!failed || r.kind === "verification") failed = r
        if (--left === 0) choose()
      }))
    })
  })()
}

// A target's manga.refresh data -> a row's match. latest: -1 with no number.
function asMatch(data, source, more) {
  return {
    id: data.manga.id,
    title: String(data.manga.title || ""),
    thumbnailUrl: data.manga.thumbnailUrl,
    inLibrary: data.manga.inLibrary === true,
    source: source,
    count: data.chapters.length,
    latest: newest(data.chapters),
    more: more
  }
}

// What a manga's searches came to: "matched"; "blocked", a source wants a
// human check; "failed", one did not answer; or "none".
function outcome(match, problems) {
  var blocked = problems.filter(function(p) { return p.reply.kind === "verification" })
  return { state: match ? "matched" : blocked.length ? "blocked" : problems.length ? "failed" : "none", match: match || null, problems: blocked.concat(problems.filter(function(p) { return blocked.indexOf(p) === -1 })) }
}

// MigrationListViewModel.runMigrations for one manga: the sources in order, up
// to the first match; or with options.byChapters all of them, LIMIT at once,
// and the match with the highest chapter number. tell(source, its place from 1)
// as each search starts; done(outcome()).
function matchManga(send, manga, sources, options, tell, done) {
  var at = 0
  var busy = 0
  var found = []
  var problems = []
  var ended = false
  function next() {
    while (at < sources.length && busy < (options.byChapters ? GlobalSearch.LIMIT : 1)) start(at++)
    if (busy || ended) return
    ended = true
    done(outcome(found.reduce(function(a, m) { return !a || (m && m.latest > a.latest) ? m : a }, null), problems.filter(Boolean)))
  }
  function start(i) {
    busy++
    tell(sources[i], i + 1)
    searchSource(send, manga, sources[i], options, true, function(r) {
      busy--
      if (r.match) found[i] = r.match
      if (r.problem) problems[i] = r.problem
      if (r.match && !options.byChapters) at = sources.length
      next()
    })
  }
  next()
}

// "Asura Scans (EN)", "AsuraScans" and "asura scans" name the same source.
function key(name) {
  return String(name || "").replace(/\s*\([^)]*\)\s*$/, "").replace(/[^a-z0-9]/gi, "").toLowerCase()
}

// What Migrate remembers, in global meta (Prefs.js). The sources and the
// flags are JSON lists: the target source ids in order, and the FLAGS on.
var PREFS = [
  { key: "migrationSort", default: "name-asc", options: ["name-asc", "name-desc", "count-asc", "count-desc"] },
  { key: "migrationSources", default: "[]" },
  { key: "migrationFlags", default: "[\"chapters\",\"categories\",\"cover\",\"notes\",\"deleteDownloads\"]" },
  { key: "migrationHideUnmatched", default: "off", options: ["off", "on"] },
  { key: "migrationHideWithoutUpdates", default: "off", options: ["off", "on"] },
  { key: "migrationDeepSearch", default: "off", options: ["off", "on"] },
  { key: "migrationPrioritizeByChapters", default: "off", options: ["off", "on"] }
]

// manga.migrate's flags, in the order of the options' keys 1 to 5.
var FLAGS = [
  { key: "chapters", label: "Chapters" },
  { key: "categories", label: "Categories" },
  { key: "cover", label: "Custom cover" },
  { key: "notes", label: "Notes" },
  { key: "deleteDownloads", label: "Delete downloads" }
]

// The bulk options in cursor order: the flags, then the switches.
var OPTIONS = FLAGS.map(function(f) { return f.key }).concat(["migrationHideUnmatched", "migrationHideWithoutUpdates", "migrationDeepSearch", "migrationPrioritizeByChapters"])

function isFlag(key) {
  return FLAGS.some(function(f) { return f.key === key })
}

function isOn(prefs, key) {
  return isFlag(key) ? Browse.idList(prefs.migrationFlags).indexOf(key) !== -1 : prefs[key] === "on"
}

// The PrefStore change that turns an option around.
function toggled(prefs, key) {
  if (isFlag(key)) return { key: "migrationFlags", value: Browse.toggled(Browse.idList(prefs.migrationFlags), key) }
  return { key: key, value: isOn(prefs, key) ? "off" : "on" }
}

function flags(prefs) {
  var out = {}
  FLAGS.forEach(function(f) { out[f.key] = isOn(prefs, f.key) })
  return out
}

// "Chapters, Notes · Delete downloads"
function flagText(prefs) {
  var on = FLAGS.filter(function(f) { return isOn(prefs, f.key) }).map(function(f) { return f.label })
  var data = on.filter(function(l) { return l !== "Delete downloads" })
  return [data.join(", ") || "No data"].concat(on.length > data.length ? ["Delete downloads"] : []).join(" · ")
}

function plural(n, one) {
  return n + " " + one + (n === 1 ? "" : "s")
}

// A source's label, "Asura Scans (EN)", as its name and its language.
function nameParts(label) {
  var text = String(label || "")
  var m = /^(.+?)\s*\(([a-z]{2,5}(?:-[a-z0-9]+)*)\)$/i.exec(text)
  return m ? { name: m[1], lang: m[2].toUpperCase() } : { name: text, lang: "" }
}

// "Asura Scans · EN"
function sourceText(label) {
  var p = nameParts(label)
  return [p.name || "Unknown source"].concat(p.lang ? [p.lang] : []).join(" · ")
}

// The names of sources that are gone, as a sync or a restore left them.
var NAMES_PAYLOAD = { route: "meta.get", body: { scope: "global", keys: [Model.SOURCE_NAMES_META] } }

// The library's manga, each one from a source that is gone with the name the
// NAMES_PAYLOAD reply has for it.
function withNames(manga, reply) {
  var names = Model.parseNames({ metas: { nodes: reply.data.metas } })
  return manga.map(function(m) { return m.missing && names[m.sourceId] ? copy(m, { sourceName: String(names[m.sourceId]) }) : m })
}

// The library's manga (Model.fromResponse) by source: { id, name, lang,
// missing, manga }. query filters by name; sort is the migrationSort choice.
// A source that is not installed sorts before the others, whatever the order.
function librarySources(manga, query, sort) {
  var byId = {}
  var list = []
  manga.forEach(function(m) {
    if (!byId[m.sourceId]) {
      var parts = nameParts(m.sourceName)
      // Core's label of the local source leaves its language out.
      byId[m.sourceId] = { id: m.sourceId, name: parts.name || "Unknown source", lang: parts.lang || (m.sourceId === Browse.LOCAL_SOURCE ? "OTHER" : ""), missing: m.missing, manga: [] }
      list.push(byId[m.sourceId])
    }
    byId[m.sourceId].manga.push(m)
  })
  var by = String(sort).split("-")
  list.sort(function(a, b) {
    var order = (by[0] === "count" ? a.manga.length - b.manga.length : 0) || a.name.localeCompare(b.name)
    return (b.missing ? 1 : 0) - (a.missing ? 1 : 0) || (by[1] === "desc" ? -order : order)
  })
  return named(list, query, "name")
}

// The items whose field has the query in it, ignoring case.
function named(list, query, field) {
  var q = String(query || "").trim().toLowerCase()
  return q ? list.filter(function(m) { return m[field].toLowerCase().indexOf(q) !== -1 }) : list
}

// Browse.sources() -> the ones manga can go to, as Mihon's MigrationConfig
// lists them: an enabled language, not the local source, and not the source
// all of the manga come from.
function targetSources(sources, prefs, manga) {
  var langs = Browse.idList(prefs.enabledLanguages)
  var own = manga.length && manga.every(function(m) { return m.sourceId === manga[0].sourceId }) ? String(manga[0].sourceId) : ""
  return sources.filter(function(s) { return s.id !== Browse.LOCAL_SOURCE && s.id !== own && langs.indexOf(s.lang) !== -1 })
}

var PRESETS = ["pinned", "enabled", "all", "none"]

// The target ids a preset chooses, of the sources targetSources() gave.
function preset(name, sources, prefs) {
  if (name === "none") return []
  var ids = sources.map(function(s) { return s.id })
  if (name === "pinned") return Browse.pinned(prefs).filter(function(id) { return ids.indexOf(id) !== -1 })
  var off = name === "enabled" ? Browse.idList(prefs.disabledSources) : []
  return ids.filter(function(id) { return off.indexOf(id) === -1 })
}

// Whether ids are exactly what the preset chooses, in any order.
function isPreset(name, ids, sources, prefs) {
  var want = preset(name, sources, prefs)
  return want.length === ids.length && want.every(function(id) { return ids.indexOf(id) !== -1 })
}

// The targets to start with: the saved ones, else the pinned sources, else
// every enabled one.
function firstTargets(saved, sources, prefs) {
  var kept = Browse.idList(saved).filter(function(id) { return sources.some(function(s) { return s.id === id }) })
  if (kept.length) return kept
  var pins = preset("pinned", sources, prefs)
  return pins.length ? pins : preset("enabled", sources, prefs)
}

// The installed source to try first for manga whose own source is gone: the one
// with its name, in its language when it can. { id, at: its index in ids, the
// targets this run starts with, -1 when not there }, or null.
function suggestion(ids, sources, manga) {
  if (!manga.length || !manga.every(function(m) { return m.missing && m.sourceId === manga[0].sourceId })) return null
  var from = manga[0].sourceName
  var same = sources.filter(function(s) { return key(from) !== "" && key(s.name) === key(from) })
  var best = same.filter(function(s) { return nameParts(s.name).lang === nameParts(from).lang })[0] || same[0]
  return best && ids[0] !== best.id ? { id: best.id, at: ids.indexOf(best.id) } : null
}

// ids with the suggestion first, and the ids to save while the user left it
// there: it goes back to where it was.
function suggested(ids, s) {
  return s ? [s.id].concat(ids.filter(function(id) { return id !== s.id })) : ids
}

function unsuggested(ids, s) {
  if (!s || ids[0] !== s.id) return ids
  var out = ids.slice(1)
  if (s.at !== -1) out.splice(s.at, 0, s.id)
  return out
}

// ids as migrationSources keeps them: a saved source this run could not offer
// (its own, or one not installed now) stays, last.
function savedTargets(ids, saved, sources) {
  return JSON.stringify(ids.concat(Browse.idList(saved).filter(function(id) { return !sources.some(function(s) { return s.id === id }) })))
}

// ids with the one at index from put at index to.
function moved(ids, from, to) {
  if (from === to || from < 0 || to < 0 || from >= ids.length || to >= ids.length) return ids
  var out = ids.slice()
  out.splice(to, 0, out.splice(from, 1)[0])
  return out
}

// What the search step shows with "With results" on: the groups with manga,
// and the ones that wait for a human check, which only the user can answer.
function searchShown(search, onlyResults) {
  if (!onlyResults) return search
  return { query: search.query, groups: search.groups.filter(function(g) { return g.kind === "verification" || (g.state === "ok" && g.items.length > 0) }) }
}

// A target's chapter count against the old manga's: { text, tone }.
function delta(from, to) {
  return to > from ? { text: "+" + (to - from) + " ch", tone: "more" } : to < from ? { text: (from - to) + " fewer", tone: "fewer" } : { text: "Same chapter count", tone: "same" }
}

// Ch. 12, and nothing for a manga whose chapters have no number.
function latestText(latest) {
  return latest >= 0 ? "Latest Ch. " + latest : ""
}

// A source migration's rows, one per manga (library entries, with stalled
// for a manga the library check calls stalled): what its searches came to,
// and what became of it.
//   state: "waiting" | "searching" | "matched" | "blocked" | "failed" | "none"
//   at, searching: "Searching <searching> (<at> of …)"
//   match: asMatch(); problems: as outcome() gives them
//   retry: the sources to search again, null for all of them
//   manual: the user chose the match; result: migrated()'s, once it ran
function rows(manga, sources) {
  return manga.map(function(m) {
    return { id: m.id, old: m, sources: sources.filter(function(s) { return s.id !== String(m.sourceId) }), state: "waiting", at: 0, searching: null, match: null, problems: [], retry: null, skipped: false, manual: false, result: null }
  })
}

function change(list, id, changes) {
  return list.map(function(r) { return r.id === id ? copy(r, changes) : r })
}

function rowOf(list, id) {
  return list.filter(function(r) { return r.id === id })[0] || null
}

// The row the searches take next; Mihon searches one manga at a time.
function nextRow(list) {
  return list.filter(function(r) { return r.state === "waiting" && !r.skipped && !r.result })[0] || null
}

// The rows with a problem wait again, for the sources that had it alone; with
// sourceId, only for that source.
function again(list, sourceId) {
  return list.map(function(r) {
    var mine = function(p) { return !sourceId || p.source.id === sourceId }
    if ((r.state !== "blocked" && r.state !== "failed") || !r.problems.some(mine)) return r
    return copy(r, { state: "waiting", retry: r.problems.filter(mine).map(function(p) { return p.source }), problems: r.problems.filter(function(p) { return !mine(p) }) })
  })
}

// A row's finished search, with the problems an earlier one left.
function found(row, o) {
  var all = outcome(o.match, row.problems.concat(o.problems))
  return { state: all.state, match: all.match, problems: all.problems, retry: null, searching: null }
}

// A row's search of source in the open (searchSource's outcome o). Once the
// source let it through, the other rows it blocked search it again.
function verified(list, id, source, o) {
  var row = rowOf(list, id)
  var others = row.problems.filter(function(p) { return p.source.id !== source.id })
  var next = change(list, id, found(copy(row, { problems: others }), outcome(o.match, o.problem ? [o.problem] : [])))
  return o.problem ? next : again(next, source.id)
}

// Skipping a row stops its search; taking it back starts the search again.
function skip(list, id) {
  var r = rowOf(list, id)
  return !r || r.result ? list : change(list, id, { skipped: !r.skipped, state: r.state === "searching" ? "waiting" : r.state })
}

// Mihon's two hide switches, never on a match the user chose.
function hidden(row, prefs) {
  if (row.manual || row.result) return false
  return (prefs.migrationHideUnmatched === "on" && row.state === "none")
    || (prefs.migrationHideWithoutUpdates === "on" && row.state === "matched" && row.match.latest <= row.old.latest)
}

function listed(list, prefs) {
  return list.filter(function(r) { return !hidden(r, prefs) })
}

function needsAttention(r) {
  return !r.skipped && !r.result && ["blocked", "failed", "none"].indexOf(r.state) !== -1
}

// filter: "all" | "matched" | "attention"
function filtered(list, filter) {
  return filter === "matched" ? list.filter(function(r) { return !!r.match }) : filter === "attention" ? list.filter(needsAttention) : list
}

// What "Migrate N" migrates.
function ready(list) {
  return list.filter(function(r) { return r.state === "matched" && !r.skipped && !r.result })
}

function searchingCount(list) {
  return list.filter(function(r) { return !r.skipped && !r.result && (r.state === "waiting" || r.state === "searching") }).length
}

// "3 matched · 1 needs check · 1 unmatched · 1 searching"
function countText(list) {
  var n = function(test) { return list.filter(test).length }
  var left = function(r) { return !r.skipped && !r.result }
  return [
    [n(function(r) { return r.state === "matched" && left(r) }), "matched"],
    [n(function(r) { return r.state === "blocked" && left(r) }), "needs check"],
    [n(function(r) { return r.state === "failed" && left(r) }), "failed"],
    [n(function(r) { return r.state === "none" && left(r) }), "unmatched"],
    [searchingCount(list), "searching"],
    [n(function(r) { return r.skipped && !r.result }), "skipped"],
    [n(function(r) { return !!r.result }), "done"]
  ].filter(function(c) { return c[0] > 0 }).map(function(c) { return c.join(" ") }).join(" · ")
}

// A manga.migrate reply -> what became of the manga. The old manga stays in
// the library when it fails: core undoes the whole of it.
function migrated(reply, replace, message) {
  if (reply.state !== "ok") return { state: "failed", detail: message + " The old manga stays in the library.", deleted: 0 }
  var d = reply.data
  var facts = [
    d.readCount + " of " + plural(d.chapterCount, "chapter") + " marked read",
    d.bookmarkCount ? plural(d.bookmarkCount, "bookmark") : "",
    d.deletedDownloadCount ? plural(d.deletedDownloadCount, "old download") + " deleted" : "",
    d.warning || ""
  ].filter(function(t) { return t !== "" })
  return { state: d.merged ? "merged" : replace ? "migrated" : "copied", warning: !!d.warning, detail: (d.merged ? "Merged into the manga in your library · " : "") + facts.join(" · "), deleted: d.deletedDownloadCount }
}

// The done step's line for a row: { state, badge, detail, action }. action:
// "open" the target, "verify", "retry" in the review, or "manual" search.
function summary(row) {
  var r = row.result
  var kept = "The old manga stays in the library."
  if (r && r.state === "failed") return { state: "failed", badge: "Failed", detail: r.detail, action: "retry" }
  if (r) return { state: r.state, badge: ({ merged: "Merged", migrated: "Migrated", copied: "Copied" })[r.state] + (r.warning ? " (warning)" : ""), warning: r.warning, detail: r.detail, action: "open" }
  if (row.skipped) return { state: "skipped", badge: "Skipped", detail: "You skipped it. " + kept, action: "manual" }
  if (row.state === "blocked") return { state: "failed", badge: "Failed", detail: nameParts(row.problems[0].source.name).name + " needs a human check. " + kept, action: "verify" }
  if (row.state === "failed") return { state: "failed", badge: "Failed", detail: nameParts(row.problems[0].source.name).name + " did not answer. " + kept, action: "retry" }
  if (row.state === "none") return { state: "skipped", badge: "Skipped", detail: "No match found. " + kept, action: "manual" }
  return { state: "skipped", badge: "Skipped", detail: "You stopped before its turn. " + kept, action: "retry" }
}

// { migrated, merged, copied, skipped, failed }: how many rows ended so.
function tally(list) {
  var out = { migrated: 0, merged: 0, copied: 0, skipped: 0, failed: 0 }
  list.forEach(function(r) { out[summary(r).state]++ })
  return out
}

// "Retry failed" on the done step: back in the review, a failed migration is
// a match again and a failed search waits again. With sourceId, whose human
// check is next, the rows it blocked stay so until verified() lets them go.
function reopened(list, sourceId) {
  var waits = function(r) { return r.state === "blocked" && r.problems.some(function(p) { return p.source.id === sourceId && p.reply.kind === "verification" }) }
  return list.map(function(r) {
    if (r.result && r.result.state === "failed") return copy(r, { result: null })
    return waits(r) ? r : again([r])[0]
  })
}

// The single options' rows, each { n (its key), key, label, detail }: only
// what the old manga has. job: { old, target (oldLoad's and targetLoad's
// nodes), chapters, plan }; from: the old source's label.
function dataRows(job, categories, from) {
  var merge = mergeInto(job.target)
  var names = categories.filter(function(c) { return job.old.categories.nodes.some(function(n) { return n.id === c.id }) }).map(function(c) { return c.name }).join(", ")
  var notes = notesOf(job.old)
  var downloads = downloaded(job.old).length
  return [
    { key: "chapters", label: "Chapters", detail: "Marks " + job.plan.read.length + " of " + plural(job.chapters.length, "target chapter") + " read and " + job.plan.bookmark.length + " bookmarked; keeps fetch dates" },
    { key: "categories", label: "Categories", detail: merge ? "Keeps the target's categories" + (names ? " and adds " + names : "") : names || "Default" },
    { key: "cover", label: "Custom cover", off: !job.old.hasCustomCover, detail: merge && merge.hasCustomCover ? "The target keeps its own custom cover" : "Copies your custom cover image to the new manga" },
    { key: "notes", label: "Notes", off: !notes, detail: merge && notesOf(merge) ? "The target keeps its own notes" : "Copies your notes (\u201c" + (notes.length > 40 ? notes.slice(0, 39) + "…" : notes) + "\u201d)" },
    { key: "deleteDownloads", label: "Delete downloaded chapters", off: !downloads, detail: "Removes " + plural(downloads, "downloaded chapter") + " from " + (nameParts(from).name || "the old source") + " after migration" }
  ].map(function(r, i) { return copy(r, { n: i + 1 }) }).filter(function(r) { return !r.off })
}

function notesOf(node) {
  var m = node.meta.filter(function(n) { return n.key === Browse.NOTES_META })[0]
  return m ? String(m.value).replace(/\s+/g, " ").trim() : ""
}

// What carries over with no option for it.
function carriesText(job) {
  var tracks = movingTracks(job.old, mergeInto(job.target)).map(function(t) { return t.tracker }).join(", ")
  if (mergeInto(job.target)) return "The target is in your library: it keeps its own state and takes only what it lacks" + (tracks ? ", with the tracks on " + tracks : "") + "."
  return (tracks ? "Tracks (" + tracks + "), reading" : "Reading") + " mode, chapter filters, and date added carry over automatically."
}

// manga.get's or manga.refresh's data -> what the inspect panel shows.
function facts(data) {
  var m = data.manga
  var chapters = Browse.toChapters(data.chapters || m.chapters)
  return {
    title: String(m.title || ""),
    thumbnailUrl: m.thumbnailUrl,
    by: [m.author, m.artist].filter(function(n, i, all) { return n && all.indexOf(n) === i }).join(", "),
    status: Library.groupName({ status: m.status }, "status"),
    genre: (m.genre || []).join(", "),
    description: String(m.description || "").trim(),
    inLibrary: m.inLibrary === true,
    chapters: chapters,
    latest: newest(data.chapters || m.chapters)
  }
}

function newest(chapters) {
  return chapters.filter(recognized).reduce(function(n, c) { return Math.max(n, number(c)) }, -1)
}

// done(failedReply or null, { id: the highest chapter number, -1 with none }).
function latestLoad(send, ids, done) {
  send({ route: "chapter.list", body: { mangaIds: ids } }, function(r) {
    if (r.state !== "ok") return done(r)
    var out = {}
    ids.forEach(function(id) { out[id] = -1 })
    r.data.chapters.forEach(function(c) { out[c.mangaId] = Math.max(out[c.mangaId], number(c)) })
    done(null, out)
  })
}

// A core manga (manga.get's or manga.refresh's) with its track.list
// records -> an old manga node, inLibrary too. trackers: tracker id ->
// { name, enhanced }.
function coreNode(m, tracks, trackers) {
  return {
    id: m.id,
    title: m.title,
    inLibrary: m.inLibrary === true,
    hasCustomCover: m.hasCustomCover === true,
    thumbnailUrl: m.thumbnailUrl,
    categories: { nodes: (m.categories || []).map(function(id) { return { id: id } }) },
    meta: m.meta || [],
    chapters: { nodes: m.chapters || [] },
    trackRecords: { nodes: tracks.filter(function(t) { return t.mangaId === m.id }).map(function(t) {
      return { id: t.id, trackerId: t.trackerId, tracker: trackers[t.trackerId] || { name: String(t.trackerId) } }
    }) }
  }
}

// manga's tracks and the trackers' names. done(reply, node).
function withTracks(send, manga, done) {
  send({ route: "track.list", body: { mangaIds: [manga.id] } }, function(tracks) {
    if (tracks.state !== "ok") return done(tracks)
    send({ route: "tracker.list" }, function(list) {
      if (list.state !== "ok") return done(list)
      var trackers = {}
      list.data.trackers.forEach(function(t) { trackers[t.id] = { name: String(t.name), enhanced: t.enhanced === true } })
      done(list, coreNode(manga, tracks.data.tracks, trackers))
    })
  })
}

// The old manga from the server's database, never its source (manga.get
// answers without one). done(failedReply or null, the old manga node).
function oldLoad(send, id, done) {
  var back = function(r, node) { r.state === "ok" ? done(null, node) : done(r) }
  send({ route: "manga.get", body: { id: id } }, function(r) {
    if (r.state !== "ok") return done(r)
    withTracks(send, r.data.manga, back)
  })
}

// The target fetched from its source with its chapters. done(failedReply
// or null, { manga, chapters }). An empty chapter list is the source's
// error, as manga.refresh gives it.
function targetLoad(send, id, done) {
  send({ route: "manga.refresh", body: { id: id } }, function(r) {
    if (r.state !== "ok") return done(r)
    withTracks(send, r.data.manga, function(t, node) {
      if (t.state !== "ok") return done(t)
      done(null, { manga: node, chapters: r.data.chapters })
    })
  })
}

if (typeof module !== "undefined") {
  module.exports = {
    PREFS: PREFS,
    FLAGS: FLAGS,
    OPTIONS: OPTIONS,
    PRESETS: PRESETS,
    named: named,
    plan: plan,
    mergeInto: mergeInto,
    trackRecords: trackRecords,
    movingTracks: movingTracks,
    downloaded: downloaded,
    similarity: similarity,
    bestMatch: bestMatch,
    deepQueries: deepQueries,
    searchSource: searchSource,
    outcome: outcome,
    matchManga: matchManga,
    key: key,
    isOn: isOn,
    toggled: toggled,
    flags: flags,
    flagText: flagText,
    nameParts: nameParts,
    sourceText: sourceText,
    withNames: withNames,
    asMatch: asMatch,
    librarySources: librarySources,
    targetSources: targetSources,
    preset: preset,
    isPreset: isPreset,
    firstTargets: firstTargets,
    suggestion: suggestion,
    suggested: suggested,
    unsuggested: unsuggested,
    savedTargets: savedTargets,
    moved: moved,
    searchShown: searchShown,
    delta: delta,
    latestText: latestText,
    rows: rows,
    change: change,
    rowOf: rowOf,
    nextRow: nextRow,
    again: again,
    found: found,
    verified: verified,
    skip: skip,
    listed: listed,
    filtered: filtered,
    ready: ready,
    searchingCount: searchingCount,
    countText: countText,
    migrated: migrated,
    summary: summary,
    tally: tally,
    reopened: reopened,
    dataRows: dataRows,
    carriesText: carriesText,
    facts: facts,
    latestLoad: latestLoad,
    oldLoad: oldLoad,
    targetLoad: targetLoad
  }
}
