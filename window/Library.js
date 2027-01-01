.pragma library
.import "Prefs.js" as Prefs
.import "Chapters.js" as Chapters
.import "Commands.js" as Commands
.import "Model.js" as Model
.import "Updates.js" as Updates
.import "Search.js" as Search

// The Library view's state (initial, reduce, scope, hint), and its search,
// filters and sort, after Mihon's library sheet and toolbar search. Pure, so
// tests/library.test.js pins it; LibraryView.qml runs apply() on the library
// before Model.switcher() groups it by category.
// The choices live in server meta through Prefs.js (PREFS); the search
// does not persist, as in Mihon.

var STATES = Prefs.TRI_STATE

// The Library view's state. category: the shown category's id in
// Model.switcher() (a deleted one falls back to All); screen: "grid" or
// "categories"; selected: manga ids picked with v; armed: what a second x
// ("remove") or X ("delete") does to the targets, or ""; pickIds: the manga
// the change categories panel changes, [] while it is closed; note: what
// u and friends started, in place of the hint until the next key; upNext:
// the card of the Up next row with the cursor, -1 while the covers have it.
function initial() {
  return { cursor: 0, category: -1, screen: "grid", query: "", options: false, optionsCursor: 0, selected: [], armed: "", pickIds: [], pickCursor: 0, note: "", error: "", upNext: -1 }
}

function copy(l, changes) {
  return Object.assign({}, l, changes)
}

// event.type:
//   "move"         { by, count }: the cursor moves, inside the shown manga
//   "point"        { index }: a click on a cover; it disarms x and X
//   "upNext"       { index }: the cursor on a card of the Up next row, or -1
//   "tab"          { id }: a click on a category; it disarms x and X
//   "switch"       { by, switcher }: tab and shift-tab, wrapping
//   "shown"        { was, shown }: the shown category changed from was (null
//                  at first); the cursor stays on its manga when rows move
//                  or leave, or goes to the nearest one when its own leaves;
//                  another category starts at the top. A manga that left
//                  leaves the selection. The same state comes back when
//                  neither changes, so the caller writes nothing.
//   "query"        { query }
//   "screen"       { screen }: "grid" or "categories"
//   "options"      { open }: the sort, filter and display panel
//   "optionsMove"  { by, count }, wrapping
//   "optionsPoint" { index }
//   "arm"          { kind, ready }: x ("remove") or X ("delete") arms once
//                  when ready (targets and a server); the same key again
//                  disarms, and the caller acts (acts())
//   "key"          { id }: any key, even one no command takes, clears the
//                  note; all but x and X also clear the arm and the error
//   "select"       { id }: v on a manga; "selectAll" and "invert" { manga }
//   "range"        { manga, cursor, anchor? }: V extends the selection to the
//                  cursor; a shift click gives the clicked index as cursor and
//                  the old cursor as anchor
//   "deselect"     an action ended the selection, as in Mihon
//   "escape"       Esc: the selection goes first, then the search
//                  (escapes() says whether either is there)
//   "note"         { text }; "error" { message }
//   "pickOpen"     { ids, hasCategories }: the change categories panel on the
//                  targets, or a note when no category exists
//   "pickMove"     { by, count }; "pickPoint" { index }
//   "pickClose"    the panel closes and the selection ends
function reduce(l, event) {
  switch (event.type) {
    case "move":
      return copy(l, { cursor: Math.max(0, Math.min(event.count - 1, l.cursor + event.by)) })
    case "point":
      return copy(l, { armed: "", cursor: event.index, upNext: -1 })
    case "upNext":
      return l.upNext === event.index ? l : copy(l, { upNext: event.index })
    case "tab":
      return copy(l, { armed: "", category: event.id, upNext: -1 })
    case "switch":
      var list = event.switcher
      return copy(l, { category: list[Commands.moveCursor(Model.switcherIndex(list, l.category), event.by, list.length)].id, upNext: -1 })
    case "shown":
      var was = event.was, shown = event.shown
      var cursor = was && was.id === shown.id ? Model.follow(was.manga, shown.manga, l.cursor) : 0
      var selected = Updates.keep(l.selected, shown.manga)
      if (cursor === l.cursor && selected.length === l.selected.length) return l
      return copy(l, { cursor: cursor, selected: selected })
    case "query":
      return copy(l, { query: event.query })
    case "screen":
      return copy(l, { screen: event.screen })
    case "options":
      return copy(l, { options: event.open })
    case "optionsMove":
      return copy(l, { optionsCursor: Commands.moveCursor(l.optionsCursor, event.by, event.count) })
    case "optionsPoint":
      return copy(l, { optionsCursor: event.index })
    case "arm":
      if (l.armed === event.kind) return copy(l, { armed: "" })
      return event.ready ? copy(l, { armed: event.kind }) : l
    case "key":
      if (event.id === "library.remove" || event.id === "library.deleteDownloads") return l.note === "" ? l : copy(l, { note: "" })
      return l.armed === "" && l.error === "" && l.note === "" ? l : copy(l, { armed: "", error: "", note: "" })
    case "select":
      return copy(l, { selected: Updates.toggle(l.selected, event.id) })
    case "range":
      return copy(l, { selected: rangeSelect(l.selected, event.manga, event.cursor, event.anchor) })
    case "selectAll":
      return copy(l, { selected: event.manga.map(function(m) { return m.id }) })
    case "invert":
      return copy(l, { selected: Updates.invert(l.selected, event.manga) })
    case "deselect":
      return copy(l, { selected: [] })
    case "escape":
      return l.selected.length ? copy(l, { selected: [] }) : copy(l, { query: "" })
    case "note":
      return copy(l, { note: event.text })
    case "error":
      return copy(l, { error: event.message })
    case "pickOpen":
      if (!event.hasCategories) return copy(l, { note: "No categories yet. Press c to make one." })
      return event.ids.length ? copy(l, { pickIds: event.ids, pickCursor: 0 }) : l
    case "pickMove":
      return copy(l, { pickCursor: Math.max(0, Math.min(event.count - 1, l.pickCursor + event.by)) })
    case "pickPoint":
      return copy(l, { pickCursor: event.index })
    case "pickClose":
      return copy(l, { pickIds: [], selected: [] })
  }
  return l
}

// V: the selection plus every manga from the last one selected to the
// cursor, in manga (the shown tab as searched, filtered and sorted), the
// cursor's last so a second V goes on from there. With nothing selected the
// cursor's manga starts it. anchor: where a range starts with nothing
// selected, the cursor when not given.
function rangeSelect(selected, manga, cursor, anchor) {
  if (!manga[cursor]) return selected
  var shown = function(id) { return manga.some(function(m) { return m.id === id }) }
  // Only manga the tab shows stay: one it hides never rides along, and
  // never serves as the anchor.
  var kept = selected.filter(shown)
  var from = kept.length ? manga.findIndex(function(m) { return m.id === kept[kept.length - 1] }) : manga[anchor] ? anchor : cursor
  var step = from <= cursor ? 1 : -1
  var ids = []
  for (var i = from; i !== cursor + step; i += step) ids.push(manga[i].id)
  return kept.filter(function(id) { return ids.indexOf(id) === -1 }).concat(ids)
}

// M: the selected manga of manga (so never one the tab hides) as the batch
// migration takes them, in tab order.
function migrationList(manga, selected) {
  return manga.filter(function(m) { return selected.indexOf(m.id) !== -1 }).map(function(m) {
    return { id: m.id, title: m.title, sourceId: m.sourceId, sourceName: m.sourceName, stalled: false }
  })
}

// The commands on the cover under the cursor, which do nothing while a card of
// the Up next row has the cursor.
var ON_COVER = ["library.select", "library.rangeSelect", "library.remove", "library.deleteDownloads", "library.markRead", "library.markUnread", "library.setCategories"]

// Whether a second x or X acts: the arm is already that kind.
function acts(l, kind) {
  return l.armed === kind
}

// Whether Esc has a selection or a search to clear; without, it quits.
function escapes(l) {
  return l.selected.length > 0 || l.query !== ""
}

// The command scope (Commands.js) while the Library view shows.
function scope(l) {
  if (l.screen === "categories") return "categories"
  if (l.armed === "remove") return "library-remove"
  if (l.pickIds.length) return "library-categories"
  if (l.options) return "library-options"
  return "library"
}

// The hint before ": commands". ctx: { categoriesHint (the categories
// screen's), targets (how many manga an action takes), prefs, tabs (whether
// the category switcher shows), upNext (whether a card has the cursor), pane
// (Pane.mode: the key that shows it) }.
function hint(l, ctx) {
  if (l.screen === "categories") return ctx.categoriesHint
  if (l.pickIds.length) return "j k move   enter in or out   esc close   "
  if (l.options) return "j k move   enter change   esc close   "
  if (l.note) return l.note + "   "
  if (l.armed === "remove") return "x again to remove " + count(ctx.targets) + " from the library   d also delete the downloads   esc keep   "
  if (l.armed === "delete") return "X again to delete the downloads of " + count(ctx.targets) + ", any other key keeps them   "
  if (ctx.upNext) return (l.error ? l.error + "   " : "") + "h l move   enter open   space resume   j covers   " + (ctx.pane === "docked" ? "i pane   " : ctx.pane === "drawer" ? "p pane   " : "")
  return (l.error ? l.error + "   " : "") + (l.selected.length
    ? l.selected.length + " selected   v select   V range   A all   I invert   R read   U unread   d download   X delete downloads   C categories   M migrate   x remove   esc clear   "
    : (ctx.noHits ? "enter search every source   " : "enter open   space read   v select   V range   M migrate   x remove   ") + (l.query ? "esc clear search   " : "/ search   ") + "F sort & filter   " + (ctx.prefs.libraryDisplay === "list" ? "L grid   " : "L list   ") + (ctx.tabs ? "tab category   " : "") + "g group   " + (ctx.hidden ? (ctx.showHidden ? "H hide hidden   " : "H show hidden   ") : "") + "u update   c categories   e feed   D queue   s sync   " + (ctx.pane === "docked" ? "i pane   " : ctx.pane === "drawer" ? "p pane   " : ""))
}

// A manga is the shape Model.fromResponse() builds.
var FILTERS = [
  { id: "downloaded", label: "Downloaded", test: function(m) { return m.downloads > 0 } },
  { id: "unread", label: "Unread", test: function(m) { return m.unread > 0 } },
  { id: "started", label: "Started", test: function(m) { return m.read > 0 } },
  { id: "bookmarked", label: "Bookmarked", test: function(m) { return m.bookmarks > 0 } },
  { id: "completed", label: "Completed", test: function(m) { return m.status === "COMPLETED" } },
  { id: "tracked", label: "Tracked", test: function(m) { return m.tracks > 0 } }
]

// Mihon's order. Chapter fetch date reads the newest chapter's fetch time,
// as Last update does: core keeps no other time the chapter list changed.
// Tracker mean reads the logged-in trackers' scores (meanScore()); random
// orders by RANDOM_SEED, and choosing it again shuffles again, as in Mihon.
var SORTS = [
  { id: "title", label: "Title" },
  { id: "total", label: "Total chapters", value: function(m) { return m.total } },
  { id: "lastRead", label: "Last read", value: function(m) { return m.lastRead } },
  { id: "lastUpdate", label: "Last update", value: function(m) { return m.lastUpdate } },
  { id: "unread", label: "Unread count" },
  { id: "latestChapter", label: "Latest chapter", value: function(m) { return m.latestUpload } },
  { id: "chapterFetch", label: "Chapter fetch date", value: function(m) { return m.lastUpdate } },
  { id: "added", label: "Date added", value: function(m) { return m.added } },
  { id: "trackerMean", label: "Tracker mean score" },
  { id: "random", label: "Random" }
]

var RANDOM_SEED = "libraryRandomSeed"
var TRACKER_FILTERS = "libraryFilterTrackers"
// The hidden categories' ids, a JSON list in global meta. Core's database
// and the backup know nothing of it (ADR 0004).
var HIDDEN_CATEGORIES = "libraryHiddenCategories"

// How the tabs group the library (g cycles them), kept in global meta as
// miharchy.libraryGroup: by category as Mihon does, by source, or by
// publishing status. Core's database and the backup know nothing of it
// (ADR 0004).
var GROUP = "libraryGroup"
var GROUPS = [
  { id: "categories", label: "" },
  { id: "source", label: "by source" },
  { id: "status", label: "by status" }
]

// The grouping after the stored one, wrapping; an unknown value counts as
// categories.
function cycleGroup(prefs) {
  var i = Math.max(0, GROUPS.map(function(g) { return g.id }).indexOf(prefs[GROUP]))
  return { key: GROUP, value: GROUPS[(i + 1) % GROUPS.length].id }
}

// The mode's name for the note under the tabs, "" for categories.
function groupLabel(prefs) {
  return (GROUPS.filter(function(g) { return g.id === prefs[GROUP] })[0] || GROUPS[0]).label
}

var STATUS_NAMES = { ONGOING: "Ongoing", COMPLETED: "Completed", LICENSED: "Licensed", PUBLISHING_FINISHED: "Publishing finished", CANCELLED: "Cancelled", ON_HIATUS: "On hiatus" }

// The tab a manga sits in when grouped by source or by status; a status the
// list does not know, or none, is "Unknown". A source no longer installed
// keeps the name Model.sourceLabel() gives it.
function groupName(m, mode) {
  return mode === "status" ? (Object.prototype.hasOwnProperty.call(STATUS_NAMES, m.status) ? STATUS_NAMES[m.status] : "Unknown") : String(m.source || "Unknown")
}

// The Library's tabs for a mode: Model.switcher()'s entries, { id, name,
// manga }. connection ({ manga, categories }) is already without the
// hidden categories (unhidden()); found, the manga the search and filters
// leave (apply()), is shown inside every tab. By source or by status the
// tabs are All and one per name, sorted by name, each manga in one tab;
// their ids are below -1 and come from the mode and the name, so neither a
// search, H nor g moves a tab's id onto another tab.
function tabId(mode, name, taken) {
  var h = 7
  var key = mode + ":" + name
  for (var i = 0; i < key.length; i++) h = (Math.imul(h, 31) + key.charCodeAt(i)) | 0
  var id = -2 - (Math.abs(h) % 1000000000)
  while (taken[id]) id--
  taken[id] = true
  return id
}

function tabs(connection, found, mode) {
  if (mode !== "source" && mode !== "status") {
    return Model.switcher({ manga: found, categories: connection.categories })
  }
  var names = Object.create(null)
  connection.manga.forEach(function(m) { names[groupName(m, mode)] = true })
  var order = Object.keys(names).sort(function(a, b) { return a.toLowerCase() < b.toLowerCase() ? -1 : a.toLowerCase() > b.toLowerCase() ? 1 : a < b ? -1 : a > b ? 1 : 0 })
  var visible = Object.create(null)
  connection.manga.forEach(function(m) { visible[m.id] = true })
  var mine = found.filter(function(m) { return visible[m.id] === true })
  var taken = Object.create(null)
  return [{ id: Model.ALL, name: "All", manga: mine }].concat(order.map(function(name) {
    return { id: tabId(mode, name, taken), name: name, manga: mine.filter(function(m) { return groupName(m, mode) === name }) }
  }))
}

// The mean of a manga's scores (Mihon's 10 points) from the logged-in
// trackers, or -1 with none, as Mihon: an untracked manga sorts first
// ascending. A track with no score (0) leaves the mean alone. prefs.loggedInTrackers: [{ id, name }], set by the view.
function meanScore(m, prefs) {
  var on = (prefs.loggedInTrackers || []).map(function(t) { return t.id })
  var scores = (m.trackers || []).filter(function(t) { return on.indexOf(t.id) !== -1 && t.score > 0 }).map(function(t) { return t.score })
  return scores.length ? scores.reduce(function(a, b) { return a + b }, 0) / scores.length : -1
}

// A manga's place in the random order: a hash of its id and the seed, so
// one seed keeps one order across loads.
function scramble(id, seed) {
  var h = Math.imul((id ^ seed) >>> 0, 2654435761) >>> 0
  h = Math.imul(h ^ (h >>> 16), 2246822507) >>> 0
  return (h ^ (h >>> 13)) >>> 0
}

// Mihon's tracker filter: each logged-in tracker with its state from the
// stored { trackerId: state } JSON, "off" when it holds none.
function storedTrackerFilters(prefs) {
  var stored
  try { stored = JSON.parse(prefs[TRACKER_FILTERS] || "{}") } catch (e) { stored = {} }
  return stored && typeof stored === "object" && !Array.isArray(stored) ? stored : {}
}

function trackerRows(prefs) {
  var stored = storedTrackerFilters(prefs)
  return (prefs.loggedInTrackers || []).map(function(t) {
    var state = STATES.indexOf(stored[t.id]) !== -1 ? stored[t.id] : "off"
    return { kind: "tracker", id: t.id, label: t.name, state: state }
  })
}

// As Mihon: a manga with an excluded tracker's track goes; with any tracker
// included, a manga stays only with a track of one of them.
function trackerTest(prefs) {
  var rows = trackerRows(prefs)
  var ids = function(state) { return rows.filter(function(r) { return r.state === state }).map(function(r) { return r.id }) }
  var include = ids("include"), exclude = ids("exclude")
  if (!include.length && !exclude.length) return function() { return true }
  return function(m) {
    var has = (m.trackers || []).map(function(t) { return t.id })
    var any = function(list) { return list.some(function(id) { return has.indexOf(id) !== -1 }) }
    return !any(exclude) && (!include.length || any(include))
  }
}

// tracker.list's reply -> the logged-in trackers, [{ id, name }], for
// prefs.loggedInTrackers.
function loggedInTrackers(data) {
  return ((data && data.trackers) || []).filter(function(n) { return n.isLoggedIn === true }).map(function(n) {
    return { id: Number(n.id), name: String(n.name) }
  })
}

// The panel's scroll (Flickable contentY) that shows the cursor's row
// whole, moving as little as it can: top, the scroll now; view, the
// panel's height; at and size, the row's place and height; content, every
// row's height.
function scrollTo(top, view, at, size, content) {
  var next = at < top ? at : at + size > top + view ? at + size - view : top
  return Math.max(0, Math.min(next, content - view))
}

// One of the manga, at rand in [0, 1), or null for none.
function randomPick(manga, rand) {
  return manga.length ? manga[Math.min(manga.length - 1, Math.floor(rand * manga.length))] : null
}

function filterKey(f) {
  return "libraryFilter" + f.id.charAt(0).toUpperCase() + f.id.slice(1)
}

// Mihon's display modes: the cover grid, in one of GRID_STYLES, or the list.
var DISPLAYS = [
  { id: "grid", label: "Cover grid" },
  { id: "list", label: "List" }
]

// Mihon's three cover grids: the title under the cover, over its foot, or
// not at all.
var GRID_STYLES = [
  { id: "comfortable", label: "Comfortable" },
  { id: "compact", label: "Compact" },
  { id: "covers", label: "Cover only" }
]

// The grid's cell width in font sizes; the columns follow the window width
// (columns()). Large stays within core's 512 px grid file at 2x (ADR 0010).
var COVER_SIZES = [
  { id: "small", label: "Small", width: 10 },
  { id: "medium", label: "Medium", width: 13 },
  { id: "large", label: "Large", width: 17 }
]

function coverSize(prefs) {
  return COVER_SIZES.filter(function(s) { return s.id === prefs.libraryCoverSize })[0] || COVER_SIZES[1]
}

// Mihon's columns setting: 1 to 10, 0 for as many as the cover size fits.
var MAX_COLUMNS = 10

function fixedColumns(prefs) {
  return Number(prefs.libraryColumns) || 0
}

// A grid cell's width and height in pixels. The cover is the cell less one
// font size, at 2:3; comfortable adds two title lines under it. A fixed count
// of columns shares the width; before the width is known the cover size stands.
function cellWidth(prefs, fontSize, width) {
  var n = fixedColumns(prefs)
  return n && width > 0 ? Math.floor(width / n) : coverSize(prefs).width * fontSize
}

function cellHeight(prefs, fontSize, width) {
  var cover = Math.max(0, cellWidth(prefs, fontSize, width) - fontSize) * 1.5
  return cover + (prefs.libraryGridStyle === "comfortable" ? fontSize * 4.5 : fontSize)
}

// How many manga one row shows, as GridView lays them out: never below 1,
// for a view not yet sized too.
function columns(prefs, width, fontSize) {
  if (prefs.libraryDisplay === "list") return 1
  if (fixedColumns(prefs)) return fixedColumns(prefs)
  var cell = cellWidth(prefs, fontSize)
  return cell > 0 ? Math.max(1, Math.floor(width / cell) || 0) : 1
}

// How far a library.left, right, up or down command moves the cursor.
function step(id, columns) {
  return ({ "library.left": -1, "library.right": 1, "library.up": -columns, "library.down": columns })[id] || 0
}

// Mihon's overlay badges and tab settings, each on or off, with Mihon's
// defaults.
var TOGGLES = [
  { kind: "badge", key: "libraryBadgeUnread", label: "Unread chapters", default: "on" },
  { kind: "badge", key: "libraryBadgeDownloads", label: "Downloaded chapters", default: "off" },
  { kind: "badge", key: "libraryBadgeLocal", label: "Local source", default: "on" },
  { kind: "badge", key: "libraryBadgeLanguage", label: "Language", default: "off" },
  { kind: "tabs", key: "libraryTabs", label: "Category tabs", default: "on" },
  { kind: "tabs", key: "libraryTabCounts", label: "Number of items", default: "off" },
  { kind: "tabs", key: "libraryPerCategorySort", label: "Sort per category", default: "off" }
]

// The category last shown, kept in global meta so a new window opens on it.
var LAST_CATEGORY = "libraryCategory"

// Whether the category tabs show: hidden by the setting, a search shows
// them anyway, as in Mihon.
function tabsShown(prefs, query) {
  return prefs.libraryTabs !== "off" || words(query).length > 0
}

var SORT_IDS = SORTS.map(function(s) { return s.id })
var DIRECTIONS = ["asc", "desc"]

// One sort for the whole library, as Mihon keeps it unless its per-category
// setting (libraryPerCategorySort) is on; then tabPrefs() applies. All's own
// sort is "" until it has one.
var PREFS = [
  { key: "librarySort", default: "title", options: SORT_IDS },
  { key: "librarySortDirection", default: "asc", options: DIRECTIONS },
  { key: "libraryAllSort", default: "", options: SORT_IDS },
  { key: "libraryAllSortDirection", default: "", options: DIRECTIONS },
  { key: "libraryDisplay", default: "grid", options: DISPLAYS.map(function(d) { return d.id }) },
  { key: "libraryGridStyle", default: "comfortable", options: GRID_STYLES.map(function(s) { return s.id }) },
  { key: "libraryCoverSize", default: "medium", options: COVER_SIZES.map(function(s) { return s.id }) },
  { key: RANDOM_SEED, default: "0" },
  { key: TRACKER_FILTERS, default: "{}" },
  { key: HIDDEN_CATEGORIES, default: "[]" },
  { key: GROUP, default: "categories", options: GROUPS.map(function(g) { return g.id }) },
  { key: "libraryColumns", default: "0", options: Array.from({ length: MAX_COLUMNS + 1 }, function(_, i) { return String(i) }) },
  { key: LAST_CATEGORY, default: "-1" }
].concat(FILTERS.map(function(f) { return { key: filterKey(f), default: "off", options: STATES } }))
  .concat(TOGGLES.map(function(t) { return { key: t.key, default: t.default, options: ["off", "on"] } }))

// The ids stored as hidden; a value that is no list reads as none.
function hiddenIds(prefs) {
  var ids
  try { ids = JSON.parse(prefs[HIDDEN_CATEGORIES]) } catch (e) { return [] }
  return Array.isArray(ids) ? ids.filter(function(id) { return Number.isInteger(id) }) : []
}

function hiddenChange(ids) {
  return { key: HIDDEN_CATEGORIES, value: JSON.stringify(ids.sort(function(a, b) { return a - b })) }
}

// The save that hides the category, or shows it again if hidden.
function toggleHidden(prefs, id) {
  var ids = hiddenIds(prefs)
  return hiddenChange(ids.indexOf(id) === -1 ? ids.concat([id]) : ids.filter(function(h) { return h !== id }))
}

// The save that drops ids of deleted categories, or null with none. A new
// category must not be born hidden by an id core reuses.
function pruneHidden(prefs, categories) {
  var ids = hiddenIds(prefs)
  var live = ids.filter(function(id) { return categories.some(function(c) { return c.id === id }) })
  return live.length === ids.length ? null : hiddenChange(live)
}

// connection ({ manga, categories }) without the hidden categories, and
// without manga that sit only in them; with show, all of it, the hidden
// tabs marked. Default (no category) and All are never hidden.
function unhidden(connection, prefs, show) {
  var hidden = hiddenIds(prefs)
  if (!hidden.length) return connection
  var isHidden = function(id) { return hidden.indexOf(id) !== -1 }
  if (show) {
    return { manga: connection.manga, categories: connection.categories.map(function(c) { return isHidden(c.id) ? Object.assign({}, c, { name: c.name + " (hidden)" }) : c }) }
  }
  return {
    manga: connection.manga.filter(function(m) { return !m.categories.length || !m.categories.every(isHidden) }),
    categories: connection.categories.filter(function(c) { return !isHidden(c.id) })
  }
}

function sortOf(prefs) {
  return SORTS.filter(function(s) { return s.id === prefs.librarySort })[0] || SORTS[0]
}

function words(query) {
  return String(query || "").toLowerCase().split(/\s+/).filter(function(w) { return w })
}

// The manga of list the query finds (Search.js, Mihon's grammar), in list's
// order; the list itself with no query. index: Search.build() over a
// library that holds list's manga, built here when not given.
function searched(list, query, index) {
  if (!String(query || "").trim()) return list
  var built = index || Search.build(list, {})
  return Search.matching(built, Search.find(built, query), list)
}

// Each title is lowercased once, kept on the manga: a sort compares a title about a dozen times. Not enumerable, so
// Model.listChanges' row comparison and the row model never see it.
function lower(m) {
  if (m.lower === undefined) Object.defineProperty(m, "lower", { value: m.title.toLowerCase() })
  return m.lower
}

function byTitle(a, b) {
  return lower(a).localeCompare(lower(b))
}

function comparator(prefs) {
  var sort = sortOf(prefs)
  var dir = prefs.librarySortDirection === "desc" ? -1 : 1
  var primary = function(a, b) {
    if (sort.id === "title") return dir * byTitle(a, b)
    if (sort.id === "trackerMean") return dir * (meanScore(a, prefs) - meanScore(b, prefs))
    if (sort.id === "random") {
      var seed = Number(prefs[RANDOM_SEED]) || 0
      return dir * (scramble(a.id, seed) - scramble(b.id, seed))
    }
    if (sort.id !== "unread") return dir * (sort.value(a) - sort.value(b))
    // Manga with nothing unread go last either way.
    if (a.unread === b.unread) return 0
    if (a.unread === 0) return 1
    if (b.unread === 0) return -1
    return dir * (a.unread - b.unread)
  }
  return function(a, b) { return primary(a, b) || byTitle(a, b) || a.id - b.id }
}

// The manga that pass every active filter and match the search, sorted.
function apply(manga, prefs, query) {
  var tracked = trackerTest(prefs)
  var active = FILTERS.filter(function(f) { return prefs[filterKey(f)] !== "off" }).map(function(f) {
    return { test: f.test, include: prefs[filterKey(f)] === "include" }
  })
  return searched(manga.filter(function(m) {
    return tracked(m) && active.every(function(f) { return f.test(m) === f.include })
  }).sort(comparator(prefs)), query)
}

// The manga, sorted as prefs says.
function sorted(manga, prefs) {
  return manga.slice().sort(comparator(prefs))
}

// Mihon's per-category sort: while libraryPerCategorySort is on, each tab
// keeps its own sort and direction. A category's lives in its meta (meta:
// its Model categoryMeta entry, or undefined), All's in libraryAllSort. A
// tab with no valid sort of its own shows the library sort, which no tab
// changes while the setting is on. Off: prefs as they are.
function tabPrefs(prefs, id, meta) {
  if (prefs.libraryPerCategorySort !== "on") return prefs
  var sort = id === Model.ALL ? prefs.libraryAllSort : meta && meta[Prefs.PREFIX + "librarySort"]
  var dir = id === Model.ALL ? prefs.libraryAllSortDirection : meta && meta[Prefs.PREFIX + "librarySortDirection"]
  if (SORT_IDS.indexOf(sort) === -1 || DIRECTIONS.indexOf(dir) === -1) return prefs
  var next = {}
  for (var k in prefs) next[k] = prefs[k]
  next.librarySort = sort
  next.librarySortDirection = dir
  return next
}

// What Enter on a panel row saves in tab id, prefs as tabPrefs() gives them:
// { prefs: [{ key, value }] } for the view's PrefStore, or, for a sort in a
// category while sorts are per category, { meta, payload }: the category's
// new sort meta and the meta.set that keeps it. A tab saves its sort whole.
function save(prefs, row, id) {
  var change = choose(prefs, row)
  // Random shuffles afresh each time it is picked, as in Mihon.
  var seed = row.kind === "sort" && row.id === "random" && !row.state ? [newSeed()] : []
  if (row.kind !== "sort" || change.key === RANDOM_SEED || prefs.libraryPerCategorySort !== "on") return { prefs: seed.concat([change]) }
  var sort = { librarySort: prefs.librarySort, librarySortDirection: prefs.librarySortDirection }
  sort[change.key] = change.value
  if (id === Model.ALL) return { prefs: seed.concat([{ key: "libraryAllSort", value: sort.librarySort }, { key: "libraryAllSortDirection", value: sort.librarySortDirection }]) }
  var meta = {}
  var metas = ["librarySort", "librarySortDirection"].map(function(k) {
    meta[Prefs.PREFIX + k] = sort[k]
    return { scope: "category", owner: id, key: Prefs.PREFIX + k, value: sort[k] }
  })
  var saved = { meta: meta, payload: { route: "meta.set", body: { metas: metas } } }
  if (seed.length) saved.prefs = seed
  return saved
}

// The category sorts saved this session that a library load has not yet
// brought back: an older load in flight keeps a newer save, and a gone
// category drops its own. saves: { id: meta } as save() gives them.
function pendingSorts(saves, categoryMeta) {
  var left = {}
  for (var id in saves) {
    var have = categoryMeta[id]
    if (have && Object.keys(saves[id]).some(function(k) { return have[k] !== saves[id][k] })) left[id] = saves[id]
  }
  return left
}

// The panel: each filter with its state, then each logged-in tracker with
// its state, then each sort with "asc" or
// "desc" on the chosen one and "" on the rest, then each display mode with
// "picked" on the chosen one and "unpicked" on the rest, the grid styles
// and the cover sizes the same way, then the badges and the tab count, "on"
// or "off".
function picks(kind, list, chosen) {
  return list.map(function(d) {
    return { kind: kind, id: d.id, label: d.label, state: d.id === chosen ? "picked" : "unpicked" }
  })
}

function rows(prefs) {
  return FILTERS.map(function(f) {
    return { kind: "filter", id: f.id, label: f.label, state: prefs[filterKey(f)] }
  }).concat(trackerRows(prefs)).concat(SORTS.map(function(s) {
    return { kind: "sort", id: s.id, label: s.label, state: s === sortOf(prefs) ? prefs.librarySortDirection : "" }
  })).concat(picks("display", DISPLAYS, prefs.libraryDisplay))
    .concat(picks("style", GRID_STYLES, prefs.libraryGridStyle))
    .concat(picks("size", COVER_SIZES, coverSize(prefs).id))
    .concat([{ kind: "columns", id: "columns", label: "‹ " + (fixedColumns(prefs) || "Auto") + " ›", state: "" }])
    .concat(TOGGLES.map(function(t) {
    return { kind: t.kind, id: t.key, label: t.label, state: prefs[t.key] }
  }))
}

// The other display mode, as { key, value } for Prefs: one key switches
// between the grid and the list.
function toggleDisplay(prefs) {
  return { key: "libraryDisplay", value: prefs.libraryDisplay === "list" ? "grid" : "list" }
}

function newSeed() {
  return { key: RANDOM_SEED, value: String(Math.floor(Math.random() * 2147483647) + 1) }
}

// The column count one step (by) on, Auto after 10 going up and held at the
// ends going down, or null for another row.
function stepColumns(row, prefs, by) {
  if (row.kind !== "columns") return null
  var n = Math.max(0, Math.min(MAX_COLUMNS, fixedColumns(prefs) + by))
  return { key: "libraryColumns", value: String(n) }
}

// What Enter on a panel row changes, as { key, value } for Prefs.
function choose(prefs, row) {
  if (row.kind === "columns") return { key: "libraryColumns", value: String((fixedColumns(prefs) + 1) % (MAX_COLUMNS + 1)) }
  if (row.kind === "filter") return { key: filterKey(row), value: STATES[(STATES.indexOf(row.state) + 1) % STATES.length] }
  if (row.kind === "display") return { key: "libraryDisplay", value: row.id }
  if (row.kind === "style") return { key: "libraryGridStyle", value: row.id }
  if (row.kind === "size") return { key: "libraryCoverSize", value: row.id }
  if (row.kind === "tracker") {
    // A logged-out tracker's state stays for its next login.
    var states = {}, stored = storedTrackerFilters(prefs)
    for (var k in stored) if (STATES.indexOf(stored[k]) > 0) states[k] = stored[k]
    var next = STATES[(STATES.indexOf(row.state) + 1) % STATES.length]
    if (next === "off") delete states[row.id]
    else states[row.id] = next
    return { key: TRACKER_FILTERS, value: JSON.stringify(states) }
  }
  // Random chosen again shuffles again, as in Mihon.
  if (row.id === "random" && row.state) return newSeed()
  if (row.kind === "badge" || row.kind === "tabs") return { key: row.id, value: row.state === "on" ? "off" : "on" }
  if (row.state) return { key: "librarySortDirection", value: row.state === "asc" ? "desc" : "asc" }
  return { key: "librarySort", value: row.id }
}

// What a manga's cover shows, each badge on or off; 0 and "" show nothing.
// A local manga's language badge says so.
function badges(m, prefs) {
  return {
    unread: prefs.libraryBadgeUnread === "on" ? m.unread : 0,
    downloads: prefs.libraryBadgeDownloads === "on" ? m.downloads : 0,
    lang: m.sourceId === "0" && prefs.libraryBadgeLocal === "on" ? "local" : prefs.libraryBadgeLanguage === "on" ? m.lang.toUpperCase() : ""
  }
}

// A category tab's name, with its manga count when the tab count is on or
// a search runs, as Mihon. entry: a Model.switcher() entry, already
// searched and filtered.
function tabLabel(entry, prefs, query) {
  return entry.name + (prefs.libraryTabCounts === "on" || words(query).length ? " (" + entry.manga.length + ")" : "")
}

// Mihon's continue reading button: the manga's next unread chapter, by its
// own chapter filters and sort (Chapters.PREFS), or null. chapters: as
// Browse.toChapters() builds them.
// A manga's chapter choices for its next chapter: its chapter prefs and
// excluded scanlators over the global defaults, with Downloaded only
// forced on. data: a reply to Prefs.loadPayload(CHAPTER_PREFS, mangaId).
var CHAPTER_PREFS = Chapters.PREFS.concat(Chapters.SCANLATOR_PREFS)

function chapterPrefs(data, downloadedOnly) {
  return Prefs.force(Prefs.read(CHAPTER_PREFS, data, Prefs.defaults(CHAPTER_PREFS)), "chapterFilterDownloaded", "include", downloadedOnly)
}

function continueChapter(chapters, chapterPrefs) {
  return Chapters.nextUnread(Chapters.apply(chapters, chapterPrefs), chapterPrefs)
}

// The actions on selected manga (Mihon's library selection) take their
// chapters from one route; Browse.toChapters() gives them the shape the
// chapter actions read.
function chaptersPayload(mangaIds) {
  return { route: "chapter.list", body: { mangaIds: mangaIds } }
}

// What only the search reads of each manga: description, notes and the
// update estimate (core's library.texts).
function textsPayload() {
  return { route: "library.texts" }
}

// The reply -> { id: { description, notes, nextUpdate, fetchInterval } }.
function texts(data) {
  var out = {}
  ;((data && data.mangas) || []).forEach(function(m) { out[m.id] = m })
  return out
}

// Takes the manga out of the library. Their chapters, read state and
// downloads stay, as in Mihon.
function removePayload(mangaIds) {
  return { route: "manga.update", body: { ids: mangaIds, inLibrary: false } }
}

// Mihon's change category dialog for many manga: each user category is
// "all" when every manga is in it, "some" when a few are, else "none".
// manga: the chosen manga, as Model.fromResponse() builds them.
function categoryRows(categories, manga) {
  return categories.map(function(c) {
    var n = manga.filter(function(m) { return m.categories.indexOf(c.id) !== -1 }).length
    return { id: c.id, name: c.name, state: n === 0 ? "none" : n === manga.length ? "all" : "some" }
  })
}

// Choosing a row puts every manga in that category, or takes every manga
// out once all are in it.
function categoryPayload(row, mangaIds) {
  var out = row.state === "all"
  return { route: "manga.update", body: out ? { ids: mangaIds, removeFromCategories: [row.id] } : { ids: mangaIds, addToCategories: [row.id] } }
}

// Where Mihon puts a manga added to the library, from the default category
// setting: a category id, 0 for none (Default), or -1 to ask. A deleted
// category asks; with no categories there is nothing to ask.
function defaultCategory(setting, categories) {
  if (!categories.length || setting === "0") return 0
  var id = Number(setting)
  return categories.some(function(c) { return c.id === id }) ? id : -1
}

// Mihon moves an added manga to exactly that category, or to none for
// Default: a manga that left the library keeps its old categories on the
// server.
function moveToPayload(mangaId, to, categories) {
  return { route: "manga.update", body: { ids: [mangaId], clearCategories: true, addToCategories: to > 0 ? [to] : [] } }
}

// chaptersPayload's reply -> its chapters.
function chapterNodes(data) {
  return data.chapters
}

// "the manga" for one, "3 manga" for more: what an armed x or X acts on.
function count(n) {
  return n === 1 ? "the manga" : n + " manga"
}

// How many filters are on, tracker filters included.
function filterCount(prefs) {
  return FILTERS.filter(function(f) { return prefs[filterKey(f)] !== "off" }).length
    + trackerRows(prefs).filter(function(r) { return r.state !== "off" }).length
}

// Whether the search or a filter may hide manga.
function narrowed(prefs, query) {
  return words(query).length > 0 || filterCount(prefs) > 0
}

// The toolbar's sort: the sort's name and its direction, as the summary
// writes the direction.
function sortLabel(prefs) {
  return sortOf(prefs).label + " " + (prefs.librarySortDirection === "desc" ? "↓" : "↑")
}

// The panel row a toolbar click puts the cursor on: the first of a kind.
function firstRow(prefs, kind) {
  return Math.max(0, rows(prefs).findIndex(function(r) { return r.kind === kind }))
}

// Which category chips of these widths show in room, in order: { shown: [bool],
// more }. When they do not all fit, a "More" chip of moreWidth holds the rest,
// and the current one takes the last place it needs. Too narrow for even the
// current one, only "More" shows.
function foldTabs(widths, current, room, gap, moreWidth) {
  var span = function(on) { return widths.reduce(function(sum, w, i) { return on[i] ? sum + w + gap : sum }, 0) }
  var all = widths.map(function() { return true })
  if (span(all) - gap <= room) return { shown: all, more: false }
  var left = room - moreWidth
  var shown = widths.map(function(_, i) { return i === current })
  if (span(shown) > left) return { shown: widths.map(function() { return false }), more: true }
  for (var i = 0; i < widths.length; i++) {
    if (shown[i]) continue
    shown[i] = true
    if (span(shown) <= left) continue
    shown[i] = false
    break
  }
  return { shown: shown, more: true }
}

// The category header's note: the search, the active filters, and the sort
// when it is not the default; "" for none.
function summary(prefs, query) {
  var parts = []
  var q = String(query || "").trim()
  if (groupLabel(prefs)) parts.push(groupLabel(prefs))
  if (q) parts.push("/ " + q)
  var on = FILTERS.filter(function(f) { return prefs[filterKey(f)] !== "off" }).map(function(f) {
    return (prefs[filterKey(f)] === "exclude" ? "not " : "") + f.label.toLowerCase()
  }).concat(trackerRows(prefs).filter(function(r) { return r.state !== "off" }).map(function(r) {
    return (r.state === "exclude" ? "not on " : "on ") + r.label
  }))
  if (on.length) parts.push(on.join(", "))
  var sort = sortOf(prefs)
  if (sort !== SORTS[0] || prefs.librarySortDirection !== "asc") parts.push(sort.label.toLowerCase() + (prefs.librarySortDirection === "desc" ? " ↓" : " ↑"))
  return parts.join("   ")
}

if (typeof module !== "undefined") {
  module.exports = {
    chapterNodes: chapterNodes,
    PREFS: PREFS,
    searched: searched,
    textsPayload: textsPayload,
    texts: texts,
    GROUP: GROUP,
    GROUPS: GROUPS,
    cycleGroup: cycleGroup,
    groupLabel: groupLabel,
    groupName: groupName,
    tabs: tabs,
    hiddenIds: hiddenIds,
    toggleHidden: toggleHidden,
    pruneHidden: pruneHidden,
    unhidden: unhidden,
    tabsShown: tabsShown,
    LAST_CATEGORY: LAST_CATEGORY,
    stepColumns: stepColumns,
    initial: initial,
    reduce: reduce,
    rangeSelect: rangeSelect,
    migrationList: migrationList,
    ON_COVER: ON_COVER,
    acts: acts,
    escapes: escapes,
    scope: scope,
    hint: hint,
    apply: apply,
    sorted: sorted,
    tabPrefs: tabPrefs,
    save: save,
    pendingSorts: pendingSorts,
    rows: rows,
    randomPick: randomPick,
    loggedInTrackers: loggedInTrackers,
    scrollTo: scrollTo,
    toggleDisplay: toggleDisplay,
    cellWidth: cellWidth,
    cellHeight: cellHeight,
    columns: columns,
    step: step,
    badges: badges,
    CHAPTER_PREFS: CHAPTER_PREFS,
    chapterPrefs: chapterPrefs,
    continueChapter: continueChapter,
    chaptersPayload: chaptersPayload,
    removePayload: removePayload,
    categoryRows: categoryRows,
    categoryPayload: categoryPayload,
    count: count,
    defaultCategory: defaultCategory,
    moveToPayload: moveToPayload,
    tabLabel: tabLabel,
    choose: choose,
    filterCount: filterCount,
    narrowed: narrowed,
    sortLabel: sortLabel,
    firstRow: firstRow,
    foldTabs: foldTabs,
    summary: summary
  }
}
