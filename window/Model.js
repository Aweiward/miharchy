.pragma library
.import "Downloads.js" as Downloads

// The window's state model: which view shows, and where the server
// connection stands. Pure, so tests/model.test.js pins it; Main.qml owns
// the I/O and feeds results back through reduce().

var VIEWS = [
  { id: "library", title: "Library", key: "1" },
  { id: "updates", title: "Updates", key: "2" },
  { id: "history", title: "History", key: "3" },
  { id: "browse", title: "Browse", key: "4" },
  { id: "settings", title: "Settings", key: "5" }
]

// The sync helper stores source names from phone backups here, id -> name.
var SOURCE_NAMES_META = "miharchy.sourceNames"

// The library request: core's library.list (ADR 0010).
function libraryPayload() {
  return { route: "library.list" }
}

// Category 0, "Default", holds the manga in no category, as in Mihon. It is
// never a user category.
var DEFAULT_CATEGORY = 0
var ALL = -1

// miharchy-core's core.json (ADR 0010) -> { url, secret },
// or null.
function parseCoreConfig(text) {
  var c
  try {
    c = JSON.parse(text)
  } catch (e) {
    return null
  }
  if (!c || typeof c.url !== "string" || typeof c.secret !== "string" || !c.url || !c.secret) return null
  return { url: c.url.replace(/\/+$/, ""), secret: c.secret }
}

// "http://host:port/path" -> { origin: "http://host:port", rest: "/path" },
// null for anything else. origin is lowercased for comparison.
function splitUrl(url) {
  var m = /^(https?):\/\/([^\/?#]*)(.*)$/i.exec(url)
  return m ? { origin: (m[1] + "://" + m[2]).toLowerCase(), authority: m[2], rest: m[3] } : null
}

// An image URL's path on the server, or null when it is not the server's.
// Thumbnail URLs come from sources, so only a server-relative path or an
// exact match of the server's scheme, host and port counts.
function serverPath(config, url) {
  if (url.charAt(0) === "/" && url.charAt(1) !== "/") return url
  var server = splitUrl(config.url)
  var u = splitUrl(url)
  if (!server || !u || u.authority.indexOf("@") !== -1 || u.origin !== server.origin) return null
  return u.rest
}

// The URL an image loads from: a server path made absolute, anything else
// untouched. It never carries credentials; see serverImageUrl.
function coverUrl(config, thumbnailUrl) {
  if (!thumbnailUrl) return ""
  var url = String(thumbnailUrl)
  var path = serverPath(config, url)
  return path === null ? url : config.url + path
}

// A core cover at the width it is drawn (logical px times the device pixel
// ratio), as core keeps them: a grid cell gets the 512 px grid file core
// makes ahead of time; a wider cover comes in 128 px steps up to 1024, so
// the URL stays the same while the width moves within a step. Before
// layout gives a width there is nothing to load. A custom cover's URL ends
// in ?v=<time> (#437), which the width goes before.
function coverAt(url, width, ratio, gridFile) {
  var m = /^(.*\/api\/cover\/\d+)(\?v=\d+)?$/.exec(url)
  if (!m) return url
  var px = Math.ceil(width * ratio)
  if (px <= 0) return ""
  if (gridFile && px <= 512) return "file://" + gridFile
  return m[1] + "/" + Math.min(1024, Math.ceil(Math.max(px, 512) / 128) * 128) + (m[2] || "")
}

// QML Image can't send an Authorization header, so ServerImage.qml fetches
// a server image itself, with the access token: the absolute URL of the
// server's own images, null for any other host, which gets no token and
// loads as a plain Image.
function serverImageUrl(config, url) {
  if (!config || !url) return null
  var path = serverPath(config, String(url))
  return path === null ? null : config.url + path
}

// Whether a cover shows the title tile instead of the image.
function placeholder(cover, failed) {
  return !cover || failed
}

// connection.state: "loading" | "ok" | "no-config" | "down" | "unauthorized" | "error"
// manga and categories are set only in "ok"; message only in "error".
function initial() {
  return { state: "loading", manga: [], categories: [], categoryMeta: {}, message: "" }
}

function conn(state, extra) {
  var c = { state: state, manga: [], categories: [], categoryMeta: {}, message: "" }
  for (var k in extra) c[k] = extra[k]
  return c
}

// event.type:
//   "config-missing"  server.json is absent or unreadable
//   "request"         a library request went out
//   "response"        { reply, config }, reply as reply() gives
function reduce(connection, event) {
  switch (event.type) {
    case "config-missing":
      return conn("no-config")
    case "request":
      // Keep the shown library while a reload is in flight.
      return conn("loading", connection.state === "ok" ? { manga: connection.manga, categories: connection.categories, categoryMeta: connection.categoryMeta } : {})
    case "response":
      return fromResponse(event.reply, event.config)
  }
  return connection
}

// miharchy-core's answer -> { state, message, data, kind }: state "ok"
// (and the route's object), "down", "unauthorized" or "error" (and a
// message), plus kind on a failure: core's error kind (ADR 0010), so a view can tell
// a Cloudflare challenge or a WebView source from other errors. Core answers
// a failure with a non-200 status and { error: { kind, message } }, and
// success with the route's object itself.
function coreReply(status, body) {
  var fail = function(state, message, kind) { return { state: state, message: message || "", data: null, kind: kind || "" } }
  if (status === 0) return fail("down")
  var json
  try {
    json = JSON.parse(body)
  } catch (e) {
    return fail("error", status === 200 ? "miharchy-core sent a reply that is not JSON." : "miharchy-core answered HTTP " + status + ".")
  }
  if (json && json.error) {
    var kind = String(json.error.kind || "")
    return kind === "unauthorized" ? fail("unauthorized", "", kind) : fail("error", String(json.error.message || kind), kind)
  }
  if (status !== 200 || !json || typeof json !== "object") return fail("error", "miharchy-core answered HTTP " + status + ".")
  return { state: "ok", message: "", data: json, kind: "" }
}

// Reply data with the SOURCE_NAMES_META node -> { sourceId: name }.
function parseNames(data) {
  var node = ((data.metas && data.metas.nodes) || [])[0]
  try {
    var names = JSON.parse(node ? node.value : "{}")
    return names && typeof names === "object" ? names : {}
  } catch (e) {
    return {}
  }
}

// n: a manga node with sourceId and source { displayName }, null when the
// source is not installed. names: parseNames().
function sourceLabel(n, names) {
  if (n.source) return String(n.source.displayName || n.sourceId)
  var name = names[n.sourceId]
  return name ? name + " (not installed)" : "Unknown source " + n.sourceId
}

// core's library.list: plain arrays, with chapterCount, trackCount, the
// tracks and the category ids on each manga.
function fromResponse(r, config) {
  if (r.state !== "ok") return conn(r.state, { message: r.message })
  var data = r.data
  var nodes = data.mangas
  if (!Array.isArray(nodes)) return conn("error", { message: "The server's reply has no library." })
  // Timestamps come as LongString; 0 means never.
  var time = function(chapter, field) { return Number(chapter && chapter[field]) || 0 }
  var names = parseNames(data)
  return conn("ok", {
    manga: nodes.map(function(n) {
      var total = n.chapterCount || 0
      var unread = n.unreadCount || 0
      return {
        id: n.id,
        title: String(n.title || ""),
        // The server fetches a cover through its source, so without one it only fails.
        cover: n.source ? coverUrl(config, n.thumbnailUrl) : "",
        coverFile: n.source && n.coverFile ? String(n.coverFile) : "",
        categories: n.categories || [],
        source: sourceLabel(n, names),
        // Its source is not installed.
        missing: !n.source,
        // What a source migration lists and searches by (Migrate.librarySources()).
        sourceId: String(n.sourceId),
        sourceName: n.source ? sourceLabel(n, names) : String(names[n.sourceId] || ""),
        lang: n.source ? String(n.source.lang || "") : "",
        unread: unread,
        author: String(n.author || ""),
        artist: String(n.artist || ""),
        genre: n.genre || [],
        status: String(n.status || ""),
        total: total,
        // The read count is what is not unread; Mihon's "started" means one is read.
        read: Math.max(0, total - unread),
        downloads: n.downloadCount || 0,
        bookmarks: n.bookmarkCount || 0,
        tracks: n.trackCount || 0,
        // Each track's tracker and score on Mihon's 10 points (#445).
        trackers: (n.tracks || []).map(function(t) { return { id: Number(t.trackerId), score: Number(t.score) || 0 } }),
        lastRead: time(n.lastReadChapter, "lastReadAt"),
        latestUpload: time(n.latestUploadedChapter, "uploadDate"),
        // Mihon's last update is when the chapter list last changed.
        lastUpdate: time(n.latestFetchedChapter, "fetchedAt"),
        added: time(n, "inLibraryAt")
      }
    }),
    categories: (data.categories || [])
      .filter(function(c) { return c.id !== DEFAULT_CATEGORY })
      .map(function(c) { return { id: c.id, name: String(c.name), download: c.includeInDownload || "UNSET", update: c.includeInUpdate || "UNSET", keep: Downloads.keepsDownloads(c.meta || []) } }),
    // { categoryId: { key: value } }, Default's too: each category's meta,
    // where the Library keeps a category's own sort.
    categoryMeta: (data.categories || []).reduce(function(all, c) {
      all[c.id] = (c.meta || []).reduce(function(m, e) { m[e.key] = e.value; return m }, {})
      return all
    }, {})
  })
}

// The Library's category switcher, each entry { id, name, manga }: All, and
// once the user has categories, Default (manga in none) and one per
// category. A manga in several categories shows under each of them.
function switcher(connection) {
  var all = { id: ALL, name: "All", manga: connection.manga }
  if (!connection.categories.length) return [all]
  var on = function(id) {
    return connection.manga.filter(function(m) {
      return id === DEFAULT_CATEGORY ? m.categories.length === 0 : m.categories.indexOf(id) !== -1
    })
  }
  return [all, { id: DEFAULT_CATEGORY, name: "Default", manga: on(DEFAULT_CATEGORY) }].concat(connection.categories.map(function(c) {
    return { id: c.id, name: c.name, manga: on(c.id) }
  }))
}

// The index of the entry with this id, or 0 (All) once it is gone.
function switcherIndex(list, id) {
  for (var i = 0; i < list.length; i++) if (list[i].id === id) return i
  return 0
}

// What the library view shows for a connection and its shown category: null
// for the cover grid, otherwise { title, detail }. narrowed: a search or a
// filter may be what empties the category (Library.narrowed()).
function notice(connection, configPath, shown, narrowed) {
  if (connection.state === "loading") return connection.manga.length ? null : { title: "Loading the library", detail: "" }
  var p = problem(connection, configPath)
  if (p) return p
  if (!connection.manga.length) return { title: "Your library is empty", detail: "Manga you follow show up here." }
  if (shown && !shown.manga.length && narrowed) return { title: "No manga match", detail: "Esc clears the search. F changes the filters." }
  if (shown && !shown.manga.length) return { title: shown.name + " is empty", detail: "Press c on a manga's detail to put it in a category." }
  return null
}

// What a failure says when core cannot reach the source at all, by core's
// error kind. FlareSolverr (#361) passes many Cloudflare sites; Open in
// WebView (W on the source in Browse, #98) passes a challenge or a login by
// hand. ponytail: core runs no WebView for a source's own scripts, so a
// webview source loads only if the cookies are enough.
var BLOCKED = {
  cloudflare: { title: "This source sits behind Cloudflare", detail: "Press W on the source in Browse to pass the challenge in a WebView, or turn FlareSolverr on in Setup or Settings." },
  webview: { title: "This source needs a WebView", detail: "Press W on the source in Browse to log in, or build the WebView helper in Setup." },
  verification: { title: "This source needs a human check", detail: "Open the chapter in the reader to complete the verification window." }
}

// { title, detail } for a failed connection, null for "loading" and "ok".
// Any { state, message, kind? } works, so other views reuse it.
function problem(connection, configPath) {
  if (connection.state === "error" && BLOCKED[connection.kind]) return BLOCKED[connection.kind]
  switch (connection.state) {
    case "no-config":
      return { title: "No miharchy-core config", detail: configPath + " is missing or invalid. Open Miharchy: its Setup builds and starts miharchy-core, which creates it." }
    case "down":
      return { title: "miharchy-core is not running", detail: "Start it with: systemctl --user start miharchy-core. Press r to retry." }
    case "unauthorized":
      return { title: "miharchy-core rejected the secret", detail: "Check the secret in " + configPath + ". Press r to retry." }
    case "error":
      return { title: "miharchy-core sent an error", detail: connection.message + " Press r to retry." }
  }
  return null
}

// A retry that ends in the failure it retried, so r never looks like it
// did nothing. A view keeps retried: failure() of its state as r goes out,
// or "", and failedAt: failedAt() of the reply, else 0.
function failure(s) {
  return s.state === "loading" || s.state === "ok" ? "" : s.state + " " + s.message
}

function failedAt(retried, reply, now) {
  return retried !== "" && retried === failure(reply) ? now : 0
}

function pad(n) {
  return n < 10 ? "0" + n : String(n)
}

// problem p, saying when s failed again.
function again(p, s) {
  if (!p || !s.failedAt) return p
  var t = new Date(s.failedAt)
  return { title: p.title, detail: p.detail + " Failed again at " + pad(t.getHours()) + ":" + pad(t.getMinutes()) + ":" + pad(t.getSeconds()) + "." }
}

// "<mangaId> <chapterId>", as the launcher's open-chapter passes it in
// MIHARCHY_OPEN_CHAPTER -> { mangaId, chapterId }, or null.
// "<mangaId> <chapterId>", with an optional trailing " core" (the bar's rows end in it).
function chapterTarget(text) {
  var m = /^\s*(\d+)\s+(\d+)(\s+core)?\s*$/.exec(text || "")
  if (!m) return null
  return { mangaId: Number(m[1]), chapterId: Number(m[2]) }
}

function viewIndex(id) {
  for (var i = 0; i < VIEWS.length; i++) if (VIEWS[i].id === id) return i
  return -1
}

// How a ListModel that shows `shown` becomes `items`, rows matched by
// key(item), the id by default. A view applies the ops in place
// (RowModel.qml), so the cells of the rows that stay keep their decoded
// covers: a new array as a view's model rebuilds every cell (#219).
// { reset: true } when most rows change, else { reset: false, ops }, ops in
// the order to apply them:
//   ["remove", index, count]   ["insert", index, [item, ...]]
//   ["move", from, to]         ["set", index, item]
// Past one insert or move per two new rows a reset is cheaper: each op is
// a model signal and a layout, and the cells on screen then show other
// manga anyway, as after a sort flips. A remove or a set never counts: it
// brings no other manga in, so a search that narrows stays in place.
function listChanges(shown, items, key) {
  key = key || function(x) { return x.id }
  // Rows are most often the same objects: only others are worth writing out.
  var same = function(a, b) { return a === b || JSON.stringify(a) === JSON.stringify(b) }
  // The first fill: nothing to compare.
  if (!shown.length) return { reset: true }
  // A list that grew at its end, as a first screen of rows does when the rest comes: the new rows are one insert.
  // The check is linear; the general plan below is not.
  if (items.length > shown.length && shown.every(function(x, i) { return key(x) === key(items[i]) && same(x, items[i]) })
      && placesByKey(items, key)) return { reset: false, ops: [["insert", shown.length, items.slice(shown.length)]] }
  var at = placesByKey(items, key)
  var was = placesByKey(shown, key)
  // A key twice (a source can send a manga on two pages) has no one place.
  if (!at || !was) return { reset: true }
  var keys = shown.map(key)
  var ops = []
  // From the end, so each index still holds.
  for (var i = keys.length - 1; i >= 0; i--) {
    if (keys[i] in at) continue
    var end = i
    while (i > 0 && !(keys[i - 1] in at)) i--
    ops.push(["remove", i, end - i + 1])
  }
  keys = keys.filter(function(k) { return k in at })
  var order = keys.map(function(k) { return at[k] })
  if (order.every(function(x, i) { return !i || x > order[i - 1] })) inserts(ops, order, items)
  else {
    var run = rising(order)
    // So many rows out of order is a reset, found before the work below.
    if ((order.length - run.length) * 2 > items.length) return { reset: true }
    var stay = Object.create(null)
    run.forEach(function(place) { stay[place] = true })
    moves(ops, keys, stay, items, key)
  }
  var changed = ops.filter(function(op) { return op[0] !== "remove" }).length
  items.forEach(function(x, n) {
    var i = was[key(x)]
    if (i !== undefined && !same(shown[i], x)) ops.push(["set", n, x])
  })
  return changed * 2 > items.length ? { reset: true } : { reset: false, ops: ops }
}

// Each item's place by its key, or null when a key repeats. A plain object:
// Qt's Map and Set look through every entry, so a big list takes seconds.
function placesByKey(items, key) {
  var at = Object.create(null)
  for (var i = 0; i < items.length; i++) {
    var k = key(items[i])
    if (k in at) return null
    at[k] = i
  }
  return at
}

// The ops for rows that keep their order, as under a search: each run of new
// rows goes in, in one pass. order: where the rows shown now belong.
function inserts(ops, order, items) {
  var next = 0
  var run = null
  for (var i = 0; i < items.length; i++) {
    if (order[next] === i) { next++; run = null }
    else if (run) run.push(items[i])
    else ops.push(["insert", i, run = [items[i]]])
  }
}

// The ops for rows out of order. From the end: each row goes just before the
// row after it, already in place. Rows in `stay` keep their order, so they
// never move.
function moves(ops, keys, stay, items, key) {
  for (var j = items.length - 1; j >= 0; j--) {
    var k = key(items[j])
    var to = j + 1 < items.length ? keys.indexOf(key(items[j + 1])) : keys.length
    var from = keys.indexOf(k)
    var last = ops[ops.length - 1]
    if (from === -1) {
      if (last && last[0] === "insert" && last[1] === to) last[2].unshift(items[j])
      else ops.push(["insert", to, [items[j]]])
      keys.splice(to, 0, k)
    } else if (!stay[j]) {
      keys.splice(from, 1)
      if (from < to) to--
      keys.splice(to, 0, k)
      if (from !== to) ops.push(["move", from, to])
    }
  }
}

// The values of seq in its longest rising run (an LIS), last first.
function rising(seq) {
  // tails[n]: where the lowest end of a rising run of n + 1 values is.
  var tails = []
  var prev = []
  for (var i = 0; i < seq.length; i++) {
    var low = 0
    var high = tails.length
    while (low < high) {
      var mid = (low + high) >> 1
      if (seq[tails[mid]] < seq[i]) low = mid + 1
      else high = mid
    }
    prev[i] = low ? tails[low - 1] : -1
    tails[low] = i
  }
  var out = []
  for (i = tails.length ? tails[tails.length - 1] : -1; i !== -1; i = prev[i]) out.push(seq[i])
  return out
}

// Where a cursor on row `index` of `before` goes in `after`, rows matched
// by key(item), the id by default: onto the same row, else onto the
// nearest row after it that stayed, else the nearest before it, else 0.
function follow(before, after, index, key) {
  key = key || function(x) { return x.id }
  var keys = after.map(key)
  for (var i = index; i < before.length; i++) if (keys.indexOf(key(before[i])) !== -1) return keys.indexOf(key(before[i]))
  for (i = Math.min(index, before.length) - 1; i >= 0; i--) if (keys.indexOf(key(before[i])) !== -1) return keys.indexOf(key(before[i]))
  return 0
}

if (typeof module !== "undefined") {
  module.exports = {
    parseCoreConfig: parseCoreConfig,
    coreReply: coreReply,
    VIEWS: VIEWS,
    ALL: ALL,
    SOURCE_NAMES_META: SOURCE_NAMES_META,
    libraryPayload: libraryPayload,
    parseNames: parseNames,
    sourceLabel: sourceLabel,
    placeholder: placeholder,
    coverUrl: coverUrl,
    serverImageUrl: serverImageUrl,
    coverAt: coverAt,
    initial: initial,
    reduce: reduce,
    switcher: switcher,
    switcherIndex: switcherIndex,
    notice: notice,
    problem: problem,
    failure: failure,
    failedAt: failedAt,
    again: again,
    pad: pad,
    chapterTarget: chapterTarget,
    viewIndex: viewIndex,
    listChanges: listChanges,
    follow: follow
  }
}
