.pragma library
.import "Model.js" as Model

// Browse past the extensions: the source list, one source's manga
// (popular, latest or search, page by page) and a manga's detail. Pure, so
// tests/browse.test.js pins it; BrowseView.qml sends the payloads built here
// and feeds replies back through the reducers.

var NOTES_META = "miharchy.notes"

// The sources request.
function sourcesPayload() {
  return { route: "source.list" }
}
var LOCAL_SOURCE = "0"

function copy(o, changes) {
  var c = {}
  for (var k in o) c[k] = o[k]
  for (var j in changes) c[j] = changes[j]
  return c
}

function failed(reply) {
  return { state: reply.state, message: reply.message, kind: reply.kind || "" }
}

// A sources reply -> { state, message, sources: [{ id, name, lang, icon,
// warning, supportsLatest, configurable }] }. NSFW sources hide unless
// showNsfw, and only English and multi-language sources show unless
// allLanguages, the same rules as their extensions. The local source gets
// Mihon's language "other" (the server says "localsourcelang"), so it shows
// under Other and never as a Migrate target, as in Mihon.
function sources(reply, config, showNsfw, allLanguages) {
  if (reply.state !== "ok") return { state: reply.state, message: reply.message, sources: [] }
  var nodes = reply.data.sources || []
  var list = nodes
    .filter(function(n) {
      return (showNsfw || n.contentWarning !== "NSFW") && (allLanguages || n.lang === "en" || n.lang === "all")
    })
    .map(function(n) {
      return {
        id: String(n.id),
        name: String(n.displayName || n.id),
        lang: String(n.id) === LOCAL_SOURCE ? "other" : String(n.lang || ""),
        icon: Model.coverUrl(config, n.iconUrl),
        warning: String(n.contentWarning || "SAFE"),
        supportsLatest: n.supportsLatest === true,
        configurable: n.isConfigurable === true,
        // The site Open in WebView opens (#98); "" for the local source.
        baseUrl: String(n.baseUrl || "")
      }
    })
  list.sort(function(a, b) { return a.name.localeCompare(b.name) })
  return { state: "ok", message: "", sources: list }
}

// Mihon's SourcePreferences, in global meta through Prefs: pinned sources
// as a JSON list of ids, the last source opened, the languages shown and
// the sources hidden, JSON lists too. English and multi-language sources
// show until the user picks, as before; Mihon starts with "all", "en" and
// the system language.
var PREFS = [
  { key: "pinnedSources", default: "[]" },
  { key: "lastUsedSource", default: "" },
  { key: "enabledLanguages", default: "[\"all\",\"en\"]" },
  { key: "disabledSources", default: "[]" },
  { key: "globalSearchHasResults", default: "off", options: ["off", "on"] },
  // Saved searches, a JSON list of { source, name, query, filters } for
  // every source (filters: Widgets.savedFilters). Miharchy's own, never in
  // the backup (ADR 0004); a Feed reads the same list.
  { key: "savedSearches", default: "[]" },
  // The Feed's rows, a JSON list of { source, savedSearch } (Feed.js).
  { key: "feed", default: "[]" },
  // Mihon's hideInLibraryItems and sourceDisplayMode, for every source.
  { key: "hideInLibrary", default: "off", options: ["off", "on"] },
  { key: "sourceDisplay", default: "comfortable", options: ["comfortable", "compact", "list"] }
]

function idList(json) {
  try {
    var list = JSON.parse(json || "[]")
    return Array.isArray(list) ? list.map(String) : []
  } catch (e) {
    return []
  }
}

function pinned(prefs) {
  return idList(prefs.pinnedSources)
}

// The { key, value } that pins the source, or unpins a pinned one.
function togglePin(prefs, id) {
  return { key: "pinnedSources", value: toggled(pinned(prefs), id) }
}

// Every stored item, valid or not, so a rewrite never drops one it cannot
// read; [] when the stored text is not a JSON list.
function savedRaw(prefs) {
  try {
    var list = JSON.parse(prefs.savedSearches || "[]")
    return Array.isArray(list) ? list : []
  } catch (err) {
    return []
  }
}

function savedValid(e) {
  return !!e && typeof e.source === "string" && typeof e.name === "string" && typeof e.query === "string" && Array.isArray(e.filters)
}

function savedAll(prefs) {
  return savedRaw(prefs).filter(savedValid)
}

function savedIs(e, entry) {
  return savedValid(e) && e.source === entry.source && e.name === entry.name
}

function savedFor(prefs, sourceId) {
  return savedAll(prefs).filter(function(e) { return e.source === sourceId })
}

// The name Save offers: the query text.
function savedName(query) {
  return query.trim() || "Filters"
}

// The { key, value } that saves the search; one with the same source and
// name is replaced.
function saveSearch(prefs, entry) {
  var rest = savedRaw(prefs).filter(function(e) { return !savedIs(e, entry) })
  return { key: "savedSearches", value: JSON.stringify(rest.concat([{ source: entry.source, name: entry.name, query: entry.query || "", filters: entry.filters || [] }])) }
}

function deleteSearch(prefs, entry) {
  return { key: "savedSearches", value: JSON.stringify(savedRaw(prefs).filter(function(e) { return !savedIs(e, entry) })) }
}

// The list's rows, in WidgetPanel's shape.
function savedRows(entries) {
  return entries.map(function(e, i) {
    var n = e.filters.length
    return { path: [i], option: -1, depth: 0, kind: "text", label: e.name, mark: "", detail: (e.query ? "\u201c" + e.query + "\u201d" : "") + (e.query && n ? " + " : "") + (n ? n + (n === 1 ? " filter" : " filters") : ""), summary: "", enabled: true, key: String(i) }
  })
}

function skippedNote(n) {
  return n + (n === 1 ? " saved filter is" : " saved filters are") + " no longer in this source, skipped."
}

function languageName(lang) {
  return lang === "all" ? "Multi" : lang === "other" ? "Other" : lang
}

// The sources Sources and global search use: an enabled language, and not
// hidden one by one. Sources also lists the local source whatever the
// languages (withLocal, Mihon's GetEnabledSources); global search does not
// (Mihon's SearchViewModel).
function enabled(sources, prefs, withLocal) {
  var langs = idList(prefs.enabledLanguages)
  var off = idList(prefs.disabledSources)
  return sources.filter(function(s) {
    return (langs.indexOf(s.lang) !== -1 || (withLocal === true && s.id === LOCAL_SOURCE)) && off.indexOf(s.id) === -1
  })
}

function toggled(list, item) {
  return JSON.stringify(list.indexOf(item) === -1 ? list.concat([item]) : list.filter(function(i) { return i !== item }))
}

function langOrder(lang) {
  return (lang === "all" ? "0" : "1") + lang
}

// The languages panel (Mihon's SourcesFilterScreen and
// GetLanguagesWithSources), in WidgetPanel's shape: every language of the
// installed sources, the enabled ones first, Multi first among each, and
// under each enabled one its sources, the hidden ones last.
function languageRows(sources, prefs) {
  sources = sources.filter(function(s) { return s.id !== LOCAL_SOURCE })
  var langs = idList(prefs.enabledLanguages)
  var off = idList(prefs.disabledSources)
  var all = sources.map(function(s) { return s.lang }).filter(function(l, i, a) { return a.indexOf(l) === i })
  var key = function(l) { return (langs.indexOf(l) !== -1 ? "0" : "1") + langOrder(l) }
  all.sort(function(a, b) { return key(a).localeCompare(key(b)) })
  var hidden = function(s) { return off.indexOf(s.id) !== -1 }
  var row = function(kind, id, label, on, depth) {
    return { kind: kind, id: id, label: label, mark: on ? "[x]" : "[ ]", detail: "", summary: "", depth: depth, enabled: true }
  }
  var out = []
  all.forEach(function(lang) {
    var on = langs.indexOf(lang) !== -1
    out.push(row("language", lang, languageName(lang), on, 0))
    if (!on) return
    // Split, not sorted: a sort need not keep the name order.
    var mine = sources.filter(function(s) { return s.lang === lang })
    mine.filter(function(s) { return !hidden(s) }).concat(mine.filter(hidden))
      .forEach(function(s) { out.push(row("source", s.id, s.name, !hidden(s), 1)) })
  })
  return out
}

// What Enter on a languages panel row changes, as { key, value }.
function chooseLanguage(prefs, row) {
  if (row.kind === "language") return { key: "enabledLanguages", value: toggled(idList(prefs.enabledLanguages), row.id) }
  return { key: "disabledSources", value: toggled(idList(prefs.disabledSources), row.id) }
}

// The Sources list as Mihon's SourcesScreen groups it: the last used
// source, the pinned ones, then each language, Multi first. The last used
// source also shows in its own group. Each row is a source with header
// (the group's name on its first row, else ""), pinned and lastUsed.
function sourceRows(sources, prefs) {
  var pins = pinned(prefs)
  var groups = {}
  var order = []
  var add = function(key, label, s, lastUsed) {
    if (!groups[key]) {
      groups[key] = { label: label, rows: [] }
      order.push(key)
    }
    groups[key].rows.push(copy(s, { pinned: pins.indexOf(s.id) !== -1, lastUsed: lastUsed }))
  }
  sources.forEach(function(s) {
    if (s.id === prefs.lastUsedSource) add("1", "Last used", s, true)
    if (pins.indexOf(s.id) !== -1) add("2", "Pinned", s, false)
    else add(s.lang === "all" ? "3" : "4" + s.lang, languageName(s.lang), s, false)
  })
  var out = []
  order.sort().forEach(function(key) {
    groups[key].rows.forEach(function(r, i) { out.push(copy(r, { header: i ? "" : groups[key].label })) })
  })
  return out
}

// Where a source sits in rows, past its last used copy: the cursor follows
// a source that moves on a pin.
function rowIndex(rows, id) {
  for (var i = 0; i < rows.length; i++) if (rows[i].id === id && !rows[i].lastUsed) return i
  return 0
}

// listing.state: "idle" | "loading" | "ok" | a failed connection state.
// page: the last page loaded. kind: core's error kind of a failure, so Model.problem can name a Cloudflare or WebView source.
// filters: Widgets.filterChanges of the applied filters;
// only a search sends them, so only a search keeps them. filterCount: how
// many filters differ from their defaults, filters.length unless given.
function listing(source, mode, query, filters, filterCount) {
  mode = mode === "latest" && !source.supportsLatest ? "popular" : mode
  var applied = mode === "search" ? filters || [] : []
  return {
    source: source,
    mode: mode,
    query: query || "",
    filters: applied,
    filterCount: !applied.length ? 0 : filterCount === undefined ? applied.length : filterCount,
    page: 0,
    items: [],
    hasNext: true,
    state: "idle",
    message: "",
    kind: ""
  }
}

// Open in WebView (#98): Setup's "WebView login" step builds miharchy-webview here, under $HOME.
var WEBVIEW_HELPER = ".local/share/miharchy/native/miharchy-webview"

// The argv that opens url in miharchy-webview. Its output ends with the
// helper's exit status on a line of its own, "missing" when it is not built,
// because Process gives no order between its exit and the end of its output.
function webviewCommand(url) {
  return ["/bin/sh", "-c", "h=\"$HOME/" + WEBVIEW_HELPER + "\"\n[ -x \"$h\" ] || { printf '\\nmissing\\n'; exit 0; }\n\"$h\" \"$1\"\nprintf '\\n%s\\n' \"$?\"", "sh", url]
}

// webviewCommand's output -> { result: { url, userAgent, cookies } } or
// { message } saying what went wrong.
function webviewResult(text) {
  var lines = String(text).replace(/\s+$/, "").split("\n")
  var code = lines.pop()
  if (code === "missing") return { message: "Open in WebView needs the WebView helper. Build it with the Setup step \"WebView login\"." }
  // The helper prints one JSON line on stdout as the window closes; a whole
  // one counts even if Qt's teardown failed after it.
  var line = lines.filter(function(l) { return l.charAt(0) === "{" }).pop()
  try {
    var r = JSON.parse(line)
    if (r && typeof r.userAgent === "string" && Array.isArray(r.cookies)) return { result: r }
  } catch (e) {}
  if (code !== "0") return { message: "The WebView helper stopped with status " + (/^\d+$/.test(code) ? code : "unknown") + "; no cookies were saved." + (code === "127" ? " Its Qt libraries may be missing: run the Setup step \"WebView login\" again." : "") }
  return { message: "The WebView helper sent no cookies Miharchy can read." }
}

// The route that hands a WebView login to miharchy-core: the cookies and
// the user agent that earned them, for the source's site.
function setCookiesPayload(source, result) {
  return { route: "source.setCookies", body: { source: source.id, url: source.baseUrl, userAgent: result.userAgent, cookies: result.cookies } }
}

// The payload for the next page, or null while a page is in flight, after
// the last page, or after a failure (r retries).
function listingPayload(l) {
  if (l.state === "loading" || !l.hasNext || (l.state !== "idle" && l.state !== "ok")) return null
  var body = { source: l.source.id, page: l.page + 1 }
  if (l.mode === "search") {
    body.query = l.query
    if (l.filters.length) body.filters = l.filters
  }
  return { route: "source." + l.mode, body: body }
}

// event.type: "request" | "reply" { reply, config } | "retry"
function reduceListing(l, event) {
  switch (event.type) {
    case "request":
      return copy(l, { state: "loading", message: "", kind: "" })
    case "retry":
      if (l.state === "idle" || l.state === "loading" || l.state === "ok") return l
      return copy(l, { state: "idle", message: "", kind: "" })
    case "reply":
      if (event.reply.state !== "ok") return copy(l, failed(event.reply))
      var r = event.reply.data || {}
      var seen = {}
      l.items.forEach(function(m) { seen[m.id] = true })
      var fresh = (r.mangas || []).filter(function(m) { return !seen[m.id] }).map(function(m) {
        return { id: m.id, title: String(m.title || ""), cover: Model.coverUrl(event.config, m.thumbnailUrl), inLibrary: m.inLibrary === true }
      })
      return copy(l, { state: "ok", page: l.page + 1, items: l.items.concat(fresh), hasNext: r.hasNextPage === true })
  }
  return l
}

// detail.step: the request due next: "read" the cached manga, "fetch" it
// from the source, or null. extension: the extension named like a missing
// source, as { installed }, or null (core looks none up). fetched: the
// source fetch already ran, so a manga the source leaves empty is not
// fetched in a loop. fromSource: opened
// while browsing a source, where cached details can be stale, so it always
// refreshes once after showing the cache. retried, failedAt: see
// Model.failure().
function detail(mangaId, fromSource) {
  return { mangaId: mangaId, fromSource: fromSource === true, step: "read", state: "loading", message: "", kind: "", manga: null, chapters: [], fetched: false, busy: false, libraryError: "", sourceNames: {}, extension: null, retried: "", failedAt: 0 }
}

function detailPayload(d) {
  return d.step === "read" ? { route: "manga.get", body: { id: d.mangaId } } : d.step === "fetch" ? { route: "manga.refresh", body: { id: d.mangaId } } : null
}

function titleCase(s) {
  s = String(s || "").toLowerCase().replace(/_/g, " ")
  return s.charAt(0).toUpperCase() + s.slice(1)
}

// The local day of a time, "yyyy-mm-dd". A Date's local fields cost a few
// microseconds each, so a list of thousands of times keeps each local day it
// met as [from, to) and its name; a UTC day holds at most two local days
// (more only across a clock change, which then finds its range again).
var days = {}

function day(ms) {
  var t = Number(ms)
  if (!t) return ""
  var key = Math.floor(t / 86400000)
  var known = days[key] || (days[key] = [])
  for (var i = 0; i < known.length; i++) if (t >= known[i].from && t < known[i].to) return known[i].name
  var d = new Date(t)
  var name = d.getFullYear() + "-" + Model.pad(d.getMonth() + 1) + "-" + Model.pad(d.getDate())
  var from = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
  var to = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1).getTime()
  if (from <= t && t < to) known.push({ from: from, to: to, name: name })
  return name
}

// Mihon has no layout field, so the layout comes from what sources say.
// Language tags (MangaDex's "Korean") and "Web Comic" also cover paged
// books, and Webtoons.com tags genres only, so its name counts.
var LONG_STRIP_GENRES = ["long strip", "webtoon", "webtoons", "manhwa", "manhua"]

function longStrip(genres, sourceName) {
  return /webtoon/i.test(sourceName) || genres.some(function(g) { return LONG_STRIP_GENRES.indexOf(String(g).toLowerCase()) !== -1 })
}

// What to do about a manga whose source is not installed. extension: the
// extension with the source's name, as { installed }, or null for none.
// An installed one means the extension's source has a new id now.
function sourceHelp(manga, extension) {
  if (!manga || !manga.missing) return ""
  var name = manga.sourceName
  if (!name) return "Migrate this manga to another source: M."
  if (extension && extension.installed) return "The installed " + name + " extension serves a different source now. Migrate this manga to it: M."
  if (extension) return "Install the " + name + " extension in Browse. If the manga still shows not installed, the source changed: migrate it with M."
  return "No extension in your repos is named " + name + ". Migrate this manga to another source: M."
}

function toManga(config, n, names) {
  var source = Model.sourceLabel(n, names)
  var meta = {}
  var nodes = n.meta || []
  nodes.forEach(function(m) { meta[m.key] = String(m.value) })
  return {
    id: n.id,
    title: String(n.title || ""),
    // The page on the source's site; "" when the server cannot build it.
    url: String(n.realUrl || ""),
    author: String(n.author || ""),
    artist: String(n.artist || ""),
    description: String(n.description || ""),
    genres: (n.genre || []).join(", "),
    status: titleCase(n.status),
    // The server fetches a cover through its source, so without one it only fails.
    cover: n.source ? Model.coverUrl(config, n.thumbnailUrl) : "",
    source: source,
    sourceId: String(n.sourceId),
    missing: !n.source,
    sourceName: n.source ? source : String(names[n.sourceId] || ""),
    inLibrary: n.inLibrary === true,
    initialized: n.initialized === true,
    categories: Array.isArray(n.categories) ? n.categories : [],
    longStrip: longStrip(n.genre || [], source),
    // "" until m picks one in the reader.
    readingMode: meta["miharchy.readingMode"] || "",
    // #440: as stored, negative is the user's own days; 0 not calculated yet. nextUpdate in ms, 0 when unknown.
    fetchInterval: Number(n.fetchInterval) || 0,
    nextUpdate: Number(n.nextUpdate) || 0,
    // Mihon's notes, Markdown; the sync helper carries them to and from backups.
    notes: meta[NOTES_META] || ""
  }
}

// The notes as the detail renders them: Markdown, but Qt loads an image
// for Markdown image syntax and passes raw HTML through, and notes also
// arrive from the phone. "!" before "[" becomes an entity, so an image
// never loads; "<" becomes an entity, so HTML shows as text. Qt draws a
// link in the application palette's blue whatever linkColor says, and the
// notes cannot open one, so links show as plain text: "[" breaks link and
// image syntax, and "@", ":" before "//" and "." after "www" break the
// autolinks. Inside a code span, and after a backslash ("\![x]"), the
// entities show as typed.
function notesMarkdown(notes) {
  return String(notes || "").replace(/!(?=\[)/g, "&#33;").replace(/</g, "&lt;").replace(/\[/g, "&#91;")
    .replace(/@/g, "&#64;").replace(/:(?=\/\/)/g, "&#58;").replace(/(www)\./gi, "$1&#46;")
}

function toChapters(nodes) {
  return (nodes || []).slice().sort(function(a, b) { return b.sourceOrder - a.sourceOrder }).map(function(c) {
    return { id: c.id, name: String(c.name || ""), url: String(c.realUrl || ""), number: c.chapterNumber, date: day(c.uploadDate), uploadDate: Number(c.uploadDate) || 0, sourceOrder: c.sourceOrder, read: c.isRead === true, bookmarked: c.isBookmarked === true, lastPage: c.lastPageRead || 0, downloaded: c.isDownloaded === true, scanlator: String(c.scanlator || "") }
  })
}

// event.type: "reply" { reply, config, now } for the step in flight | "refresh"
// | "reread" the cache, as after reading | "library-request"
// | "library-reply" { reply } | "categories-reply" { reply }
// | "downloads-reply" { reply } from any Downloads.js request
// | "mark-reply" { reply } from Chapters.markPayload
function reduceDetail(d, event) {
  switch (event.type) {
    case "refresh":
      return copy(d, { step: "fetch", state: "loading", message: "", kind: "", retried: Model.failure(d), failedAt: 0 })
    case "reread":
      return copy(d, { step: "read", fetched: true })
    case "reply":
      if (event.reply.state !== "ok") {
        var why = failed(event.reply)
        return copy(copy(d, why), { step: null, retried: "", failedAt: Model.failedAt(d.retried, why, event.now) })
      }
      if (d.step === "read") {
        var n = event.reply.data.manga
        // ponytail: core keeps no source names yet, so a missing source shows by id.
        var names = {}
        var manga = toManga(event.config, n, names)
        var chapters = toChapters(n.chapters)
        // A fetch goes through the source, so a missing one only fails.
        if (manga.missing) return copy(d, { manga: manga, chapters: chapters, sourceNames: names, step: null, state: "ok" })
        var stale = d.fromSource || !n.initialized || chapters.length === 0
        return copy(d, {
          manga: manga,
          chapters: chapters,
          sourceNames: names,
          step: stale && !d.fetched ? "fetch" : null,
          state: stale && !d.fetched ? "loading" : "ok"
        })
      }
      var f = event.reply.data
      return copy(d, { manga: toManga(event.config, f.manga, d.sourceNames), chapters: toChapters(f.chapters), step: null, state: "ok", fetched: true, retried: "" })
    case "library-request":
      return copy(d, { busy: true, libraryError: "" })
    case "library-reply":
      if (event.reply.state !== "ok") return copy(d, { busy: false, libraryError: event.reply.message || event.reply.state })
      return copy(d, { busy: false, manga: copy(d.manga, { inLibrary: libraryReply(event.reply) }) })
    case "categories-reply":
      if (event.reply.state !== "ok") return copy(d, { busy: false, libraryError: event.reply.message || event.reply.state })
      return copy(d, { busy: false, manga: copy(d.manga, { categories: event.reply.data.mangas[0].categories }) })
    case "mark-reply":
    case "downloads-reply":
      if (event.reply.state !== "ok") return copy(d, { libraryError: event.reply.message || event.reply.state })
      // Core's download.delete puts the chapters beside the status.
      var deleted = event.reply.data.chapters ? event.reply.data : null
      var onDisk = {}
      if (deleted) deleted.chapters.forEach(function(c) { onDisk[c.id] = c.isDownloaded === true })
      return copy(d, { libraryError: "", chapters: d.chapters.map(function(c) { return c.id in onDisk ? copy(c, { downloaded: onDisk[c.id] }) : c }) })
  }
  return d
}

// The source's own suggestions for a manga (core's manga.related), asked
// once its detail has loaded. related.state: "idle" (not asked), "loading",
// "ok" with items as a listing's, "hidden" (unsupported or empty), "error".
function related(mangaId) {
  return { mangaId: mangaId, state: "idle", items: [], message: "" }
}

// The request, or null until the detail has loaded, or once asked.
function relatedPayload(r, d) {
  if (!d || r.state !== "idle" || r.mangaId !== d.mangaId || d.state !== "ok" || d.step !== null || !d.manga || d.manga.missing) return null
  return { route: "manga.related", body: { id: d.mangaId } }
}

// event.type: "request" | "reply" { reply, config } | "retry"
function reduceRelated(r, event) {
  switch (event.type) {
    case "request":
      return copy(r, { state: "loading" })
    case "retry":
      return r.state === "error" ? related(r.mangaId) : r
    case "reply":
      if (event.reply.state !== "ok") return copy(r, { state: "error", items: [], message: event.reply.kind || event.reply.state })
      var data = event.reply.data || {}
      var items = data.supported === true ? (data.mangas || []).map(function(m) {
        return { id: m.id, title: String(m.title || ""), cover: Model.coverUrl(event.config, m.thumbnailUrl), inLibrary: m.inLibrary === true }
      }) : []
      return copy(r, { state: items.length ? "ok" : "hidden", items: items })
  }
  return r
}

// The one line an error leaves on the page, else "".
function relatedLine(r) {
  return r.state === "error" ? "Related titles did not load (" + r.message + ")." : ""
}

// Puts the manga in the category or takes it out, or null unless it is in
// the library and no toggle is in flight. It shares "library-request".
function categoryPayload(d, categoryId) {
  if (!d.manga || !d.manga.inLibrary || d.busy) return null
  var member = d.manga.categories.indexOf(categoryId) !== -1
  return { route: "manga.update", body: member ? { ids: [d.mangaId], removeFromCategories: [categoryId] } : { ids: [d.mangaId], addToCategories: [categoryId] } }
}

// The add/remove toggle, or null before the manga loads or while a toggle
// is in flight.
function libraryPayload(d) {
  if (!d.manga || d.busy) return null
  return { route: "manga.update", body: { ids: [d.mangaId], inLibrary: !d.manga.inLibrary } }
}

// A typed image path -> { payload } that sets it as the manga's cover
// (#437), or { error }. "~" means home; core reads the file and refuses
// one that is no image.
function setCoverPayload(d, text, home) {
  var path = String(text).trim().replace(/^~(?=\/|$)/, home)
  if (path.charAt(0) !== "/") return { error: "Enter the absolute path of an image, such as ~/Pictures/cover.png." }
  return { payload: { route: "manga.setCover", body: { id: d.mangaId, path: path } } }
}

// The last ms of the local day of ms, as core's FetchInterval.window ends it.
function endOfDay(ms) {
  var d = new Date(ms)
  d.setHours(24, 0, 0, 0)
  return d.getTime() - 1
}

// The release period line (#440): "" unless the skip setting is on and the
// manga is in the library.
function releaseLabel(m, on) {
  if (!on || !m || !m.inLibrary) return ""
  var every = m.fetchInterval < 0 ? "every " + -m.fetchInterval + " days, set by you" : m.fetchInterval > 0 ? "every " + m.fetchInterval + " days" : "automatic"
  var d = new Date(m.nextUpdate)
  var next = m.nextUpdate ? "Next update expected " + d.getFullYear() + "-" + Model.pad(d.getMonth() + 1) + "-" + Model.pad(d.getDate()) : "No next update yet"
  return next + "   " + every
}

// The release period setting is on unless its meta says false, as core reads it.
var RELEASE_META = "miharchy.excludeOutsideReleasePeriod"
function releaseOn(metas) {
  return !(metas || []).some(function(m) { return m.key === RELEASE_META && m.value === "false" })
}

// The interval field's text -> { payload } or { error }: 0 is automatic.
function intervalPayload(d, text) {
  var t = String(text).trim()
  var days = /^\d+$/.test(t) ? Number(t) : -1
  if (days < 0 || days > 28) return { error: "Type 0 for automatic, or 1 to 28 days." }
  return { payload: { route: "manga.update", body: { ids: [d.mangaId], fetchInterval: days } } }
}

// Back to the source's cover.
function resetCoverPayload(d) {
  return { route: "manga.resetCover", body: { id: d.mangaId } }
}

// Whether the manga is in the library after libraryPayload's ok reply.
function libraryReply(reply) {
  return reply.data.mangas[0].inLibrary === true
}

// Mihon's GetDuplicateLibraryManga: the library manga, other than this
// one, whose title contains its title, ignoring case. Mihon also matches
// a shared track, which a manga not yet in the library never has. A blank
// title would match every manga, so it matches none.
// library: Model's library entries; manga: the detail's manga.
function duplicates(library, manga) {
  var title = manga.title.trim().toLowerCase()
  if (!title) return []
  return library.filter(function(m) { return m.id !== manga.id && m.title.toLowerCase().indexOf(title) !== -1 })
}

function markInLibrary(l, mangaId, inLibrary) {
  return copy(l, { items: l.items.map(function(m) { return m.id === mangaId ? copy(m, { inLibrary: inLibrary }) : m }) })
}

// The listing's manga the grid shows, in the source's order. The listing
// keeps every manga, so turning the choice off brings them back in place.
function visible(l, prefs) {
  if (!l) return []
  return prefs.hideInLibrary === "on" ? l.items.filter(function(m) { return !m.inLibrary }) : l.items
}

// Where the cursor goes when the grid shows after instead of before: with
// its manga; from one now hidden, to the next one still shown, else to the
// one before.
function follow(before, after, cursor) {
  var at = {}
  after.forEach(function(m, i) { at[m.id] = i })
  for (var i = cursor; i < before.length; i++) if (before[i].id in at) return at[before[i].id]
  for (var j = Math.min(cursor, before.length) - 1; j >= 0; j--) if (before[j].id in at) return at[before[j].id]
  return 0
}

// A cell of the source grid in pixels, as the library's cells: the cover is
// the cell less one font size, at 2:3. The list is a grid of one column.
function cellSize(display, width, fontSize) {
  if (display === "list") return { width: Math.max(1, width), height: fontSize * 4 }
  var cell = fontSize * 13
  return { width: cell, height: display === "compact" ? (cell - fontSize) * 1.5 + fontSize : cell * 1.5 + fontSize * 3 }
}

function columns(display, width, fontSize) {
  return Math.max(1, Math.floor(width / cellSize(display, width, fontSize).width))
}

// Whether hide in library leaves a page due: the cursor near the end, or
// rows that do not fill the grid's height, where no wheel can reach the end.
function pageDue(l, shown, cursor, columns, cellHeight, height) {
  if (!l || !l.hasNext || !l.items.length) return false
  return nearEnd(shown, cursor, columns) || Math.ceil(shown.length / columns) * cellHeight <= height
}

// Whether the grid cursor sits in the last two rows: the next page loads.
function nearEnd(items, cursor, columns) {
  return cursor >= items.length - columns * 2
}

// Whether a page reply should load the next page at once: it added manga
// and the cursor is still near the end. A page that added nothing never asks
// for another: a source may repeat it forever.
function loadAgain(before, after, hasNext, cursor, columns) {
  if (!hasNext || after.length === before.length) return false
  return nearEnd(after, cursor, columns)
}

// How the grid's model goes from the items it shows to the listing's:
// reset (clear it first: a new listing, or manga hidden or shown again
// among the rows), append (the rows to add) and marks ([index, inLibrary]
// rows to update in place). A page more or a library mark leaves the rows
// shown alone, so their covers, the scroll place and a click in progress
// stay.
function gridChanges(shown, items) {
  var reset = items.length < shown.length || shown.some(function(m, i) { return items[i].id !== m.id })
  var marks = []
  if (!reset) shown.forEach(function(m, i) { if (items[i].inLibrary !== m.inLibrary) marks.push([i, items[i].inLibrary]) })
  return { reset: reset, append: items.slice(reset ? 0 : shown.length), marks: marks }
}

// { title, detail } for a listing or detail that failed or came back empty,
// else null. localFolder: where the local source reads, for its how-to.
// shown: the listing's visible() manga.
function notice(s, configPath, localFolder, shown) {
  var p = Model.again(Model.problem(s, configPath), s)
  if (p) return p
  if (s.state === "ok" && s.items && s.items.length === 0 && s.mode !== "search" && s.source && s.source.id === LOCAL_SOURCE) {
    return { title: "No local manga", detail: "Put a folder per manga in " + localFolder + ", holding a folder of images or a .cbz per chapter. Then press p. Settings sets the folder." }
  }
  if (s.state === "ok" && s.items && s.items.length === 0) return { title: "No manga found", detail: s.mode !== "search" ? "" : s.filters.length ? "Try other filters: F." : "Try another search." }
  if (s.state === "ok" && s.items && s.items.length && shown && !shown.length) return { title: "Every manga here is in your library", detail: s.hasNext ? "Scroll, press r or click here to load more pages." : "Click \u201chide in library\u201d above to show them." }
  return null
}

if (typeof module !== "undefined") {
  module.exports = {
    WEBVIEW_HELPER: WEBVIEW_HELPER,
    webviewCommand: webviewCommand,
    webviewResult: webviewResult,
    setCookiesPayload: setCookiesPayload,
    gridChanges: gridChanges,
    toChapters: toChapters,
    nearEnd: nearEnd,
    visible: visible,
    follow: follow,
    cellSize: cellSize,
    columns: columns,
    pageDue: pageDue,
    loadAgain: loadAgain,
    sourcesPayload: sourcesPayload,
    libraryReply: libraryReply,
    sources: sources,
    PREFS: PREFS,
    NOTES_META: NOTES_META,
    LOCAL_SOURCE: LOCAL_SOURCE,
    idList: idList,
    toggled: toggled,
    pinned: pinned,
    togglePin: togglePin,
    sourceRows: sourceRows,
    rowIndex: rowIndex,
    enabled: enabled,
    languageRows: languageRows,
    chooseLanguage: chooseLanguage,
    listing: listing,
    listingPayload: listingPayload,
    reduceListing: reduceListing,
    day: day,
    detail: detail,
    detailPayload: detailPayload,
    reduceDetail: reduceDetail,
    sourceHelp: sourceHelp,
    libraryPayload: libraryPayload,
    setCoverPayload: setCoverPayload,
    resetCoverPayload: resetCoverPayload,
    duplicates: duplicates,
    categoryPayload: categoryPayload,
    markInLibrary: markInLibrary,
    notice: notice,
    notesMarkdown: notesMarkdown,
    endOfDay: endOfDay,
    releaseLabel: releaseLabel,
    releaseOn: releaseOn,
    RELEASE_META: RELEASE_META,
    intervalPayload: intervalPayload,
    savedFor: savedFor,
    savedName: savedName,
    saveSearch: saveSearch,
    deleteSearch: deleteSearch,
    savedRows: savedRows,
    skippedNote: skippedNote,
    related: related,
    relatedPayload: relatedPayload,
    reduceRelated: reduceRelated,
    relatedLine: relatedLine
  }
}
