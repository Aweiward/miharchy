.pragma library
.import "Commands.js" as Commands

// The context menu's rows (GLOSSARY.md). A menu lists commands the window
// already has, never an action of its own: each row is a command id, its
// label, and the key the command table gives it now (keys.json included).
// tests/menus.test.js pins every id against Commands.js, so the menu cannot
// drift from the key table. ContextMenu.qml draws what items() returns.

var SEP = "-"

// What a click on a cover offers, in order. The library.* commands act on
// the selection, or on the cursor's manga with none selected.
var COVER = ["library.continue", "library.open", "library.select", SEP, "library.markRead", "library.markUnread", "library.download", "library.setCategories", "library.migrate", SEP, "library.remove"]

// What a click on a chapter offers: the chapter commands act on the chapter
// under the cursor, the last three on the manga.
var CHAPTER = ["manga.read", SEP, "manga.markRead", "manga.markUnread", "manga.markPrevious", "manga.bookmark", "manga.download", SEP, "manga.categories", "manga.migrate", "manga.library"]

// What a click on an Updates row offers.
var UPDATE = ["updates.read", "updates.open", "updates.select", SEP, "updates.markRead", "updates.markUnread", "updates.bookmark", "updates.download", "updates.deleteDownload"]

// What a click on a History row offers.
var HISTORY = ["history.resume", "history.open", SEP, "history.remove"]

// What a click on a reader page offers: save, copy, set as cover.
var PAGE = ["reader.savePage", "reader.copyPage", "reader.setAsCover"]

// The "…" of the Library's toolbar, and of its selection bar.
var LIBRARY = ["library.update", SEP, "library.group", "library.showHidden", "library.categories", SEP, "feed.open"]
var SELECTION = ["library.deleteDownloads"]

// The "…" of the manga page and the pane: what has no button there.
var MANGA = ["manga.migrate", "manga.related", "manga.searchTitle", "manga.interval", SEP, "manga.copyTitle", SEP, "manga.setCover", "manga.resetCover", "manga.saveCover", "manga.copyCover"]

// The "…" of a download row and its right click, and the queue's "Sort".
var DOWNLOAD = ["downloads.startNow", SEP, "downloads.top", "downloads.bottom", "downloads.mangaTop", "downloads.mangaBottom", SEP, "downloads.retry", "downloads.dequeue", "downloads.dequeueManga"]
var DOWNLOAD_SORT = ["downloads.sortNumber", "downloads.sortDate"]

// A right click on a source of Migrate, the "…" of a matched row, and a right
// click on a row with no match, which has nothing to copy.
var MIGRATE_SOURCE = ["migrate.open", "migrate.copyId"]
var MIGRATE_ROW = ["migrate.copy", "migrate.skip", "migrate.inspect"]
var MIGRATE_UNMATCHED = ["migrate.skip", "migrate.inspect"]

// The "…" of the reader's top bar: what has no button there.
var READER = ["reader.autoScroll", "reader.shiftPairs", "reader.original", SEP, "reader.openWeb", "reader.copyLink"]

// The list screens' clicks. A double click's second press may land on what the
// first one put there (a confirm, what Keep brings back, the chips under a
// closed field): takes() drops that, and a quick repeat of a one-shot action.
// Chips, toggles and arrows take every click.
var ONCE = { "library.remove": true, "library.removeWithDownloads": true, "library.deleteDownloads": true, "library.clearSearch": true, "manga.library": true, "manga.removeWithDownloads": true, "manga.deleteDownload": true, "extensions.remove": true, "extension.uninstall": true, "feed.remove": true, "feed.removeYes": true, "source.savedDelete": true, "source.savedYes": true, "track.unbind": true, "source.retry": true, "global.retry": true, "migrate.retry": true, "migrate.copy": true, "migrate.copyAll": true, "migrate.now": true, "migrate.verify": true, "history.clearSearch": true, "updates.clearSelection": true, "updates.deleteDownload": true, "history.remove": true, "history.clear": true, "categories.remove": true, "downloads.dequeue": true, "downloads.dequeueManga": true, "downloads.retry": true, "downloads.clear": true, "check.dismiss": true, "check.mergeKeep": true, "restore.confirm": true, "sync.apply": true, "setup.confirm": true, "trackAsk.yes": true, "trackAsk.no": true, "readingCard.save": true, "readingCard.copy": true, "reader.close": true, "reader.retry": true, "reader.catchUpContinue": true, "reader.catchUpNext": true, "reader.commit": true, "reader.cancel": true, "reader.chaptersChoose": true, "reader.settingsClose": true, "reader.chaptersClose": true }
// The row moves away under the pointer, so the next press is on another row's.
var MOVES = { "categories.moveUp": true, "categories.moveDown": true, "downloads.moveUp": true, "downloads.moveDown": true }
// Row controls that also take a click right after the rows changed.
var EVERY = Object.assign({ "categories.autoDownload": true, "categories.update": true, "categories.keepDownloads": true, "categories.hide": true, "updates.select": true }, MOVES)

// Whether the window's scope is the pane's: a click on a list view then takes
// the keys back from it. The tracker question and the overlays keep theirs.
function paneHas(scope) {
  return /^manga(?!-track)/.test(scope)
}

function presses() {
  return { n: 0, at: 0, x: 0, y: 0, interval: 0, again: false, last: null }
}

// Every pointer press on the screen, a control's or not.
function pressed(p, x, y, now, interval, distance) {
  p.again = now - p.at < interval && Math.abs(x - p.x) <= distance && Math.abs(y - p.y) <= distance
  p.interval = interval
  p.at = now
  p.x = x
  p.y = y
  p.n++
}

// Whether the last press runs command id on row. once: this command is a
// one-shot right now, as a key that answers a waiting confirm.
function takes(p, id, row, once) {
  var last = p.last
  var same = !!last && last.id === id && last.row === row
  if (same && (once || ONCE[id]) && p.at - last.at < p.interval) return false
  if (p.again && !(last && last.n === p.n - 1 && last.id === id && (same || MOVES[id]))) return false
  p.last = { id: id, row: row, n: p.n, at: p.at }
  return true
}

var TABLES = { download: DOWNLOAD, downloadSort: DOWNLOAD_SORT, cover: COVER, chapter: CHAPTER, update: UPDATE, history: HISTORY, page: PAGE, reader: READER, library: LIBRARY, selection: SELECTION, manga: MANGA, migrateSource: MIGRATE_SOURCE, migrateRow: MIGRATE_ROW, migrateUnmatched: MIGRATE_UNMATCHED }

var LABELS = {
  "library.continue": "Resume",
  "library.open": "Open full page",
  "library.select": "Select",
  "library.markRead": "Mark read",
  "library.markUnread": "Mark unread",
  "library.download": "Download",
  "library.setCategories": "Change categories",
  "library.migrate": "Migrate",
  "library.remove": "Remove from library",
  "library.update": "Check for new chapters",
  "library.group": "Change the grouping",
  "library.showHidden": "Show hidden categories",
  "library.categories": "Edit categories",
  "library.deleteDownloads": "Delete downloads",
  "feed.open": "Feed",
  "manga.read": "Read",
  "manga.markRead": "Mark read",
  "manga.markUnread": "Mark unread",
  "manga.markPrevious": "Mark previous read",
  "manga.bookmark": "Bookmark",
  "manga.download": "Download",
  "manga.categories": "Categories",
  "manga.migrate": "Migrate",
  "manga.library": "Remove from library",
  "manga.related": "Related titles",
  "manga.searchTitle": "Search every source for the title",
  "manga.interval": "Change the update interval",
  "manga.copyTitle": "Copy title",
  "manga.setCover": "Set the cover from a file",
  "manga.resetCover": "Reset the cover",
  "manga.saveCover": "Save the cover",
  "manga.copyCover": "Copy the cover",
  "reader.savePage": "Save page",
  "reader.copyPage": "Copy page",
  "reader.setAsCover": "Set as cover",
  "reader.autoScroll": "Auto-scroll",
  "reader.shiftPairs": "Shift two-page pairs",
  "reader.original": "Original pages",
  "reader.openWeb": "Open in browser",
  "reader.copyLink": "Copy chapter link",
  "updates.read": "Read chapter",
  "updates.open": "Open full page",
  "updates.select": "Select",
  "updates.markRead": "Mark read",
  "updates.markUnread": "Mark unread",
  "updates.bookmark": "Bookmark",
  "updates.download": "Download",
  "updates.deleteDownload": "Delete download",
  "downloads.startNow": "Start downloading now",
  "downloads.top": "Move to the top",
  "downloads.bottom": "Move to the bottom",
  "downloads.mangaTop": "Move the manga to the top",
  "downloads.mangaBottom": "Move the manga to the bottom",
  "downloads.retry": "Try again",
  "downloads.dequeue": "Take out of the queue",
  "downloads.dequeueManga": "Take the manga out",
  "downloads.sortNumber": "Sort by chapter number",
  "downloads.sortDate": "Sort by upload date",
  "history.resume": "Resume",
  "history.open": "Open full page",
  "history.remove": "Remove from history",
  "migrate.open": "Open",
  "migrate.copyId": "Copy source ID",
  "migrate.copy": "Copy now",
  "migrate.skip": "Skip",
  "migrate.inspect": "Inspect"
}

// The command's first key as the hint lines write it ("Space", "R").
function keyOf(id) {
  var row = Commands.commands.filter(function(c) { return c.id === id && c.keys.length > 0 })[0]
  return row ? row.keys[0] : ""
}

// Whether a row runs now, from the predicates the keys already use. ctx for
// a cover: { config, unread (the manga's), chosen, count (selected) }; for a
// chapter: { chapter (one is under the cursor), previous (some chapter is
// before it), offered (Downloads.offered), inLibrary }; for the manga page's
// "…": { inLibrary, related (its row shows), interval (the release period is on) }.
var ENABLED = {
  "library.continue": function(c) { return c.config && c.unread > 0 },
  "library.markRead": function(c) { return c.config },
  "library.markUnread": function(c) { return c.config },
  "library.download": function(c) { return c.config },
  "library.setCategories": function(c) { return c.config },
  "library.migrate": function(c) { return c.config },
  "library.remove": function(c) { return c.config },
  "library.update": function(c) { return c.config },
  "library.showHidden": function(c) { return c.hidden },
  "library.deleteDownloads": function(c) { return c.config },
  "feed.open": function(c) { return c.config },
  "manga.read": function(c) { return c.chapter },
  "manga.markRead": function(c) { return c.chapter },
  "manga.markUnread": function(c) { return c.chapter },
  "manga.markPrevious": function(c) { return c.previous },
  "manga.bookmark": function(c) { return c.chapter },
  "manga.download": function(c) { return c.chapter && c.offered },
  "manga.migrate": function(c) { return c.inLibrary },
  "manga.related": function(c) { return c.related },
  "manga.interval": function(c) { return c.inLibrary && c.interval },
  "reader.savePage": function(c) { return c.ready },
  "reader.copyPage": function(c) { return c.ready },
  "reader.setAsCover": function(c) { return c.ready },
  "reader.autoScroll": function(c) { return c.ready || c.autoScroll },
  "reader.shiftPairs": function(c) { return c.dual },
  "reader.original": function(c) { return c.open },
  "reader.openWeb": function(c) { return c.open },
  "reader.copyLink": function(c) { return c.open },
  "updates.read": function(c) { return c.config && !c.failed },
  "updates.open": function(c) { return c.config },
  "updates.select": function(c) { return !c.failed },
  "updates.markRead": function(c) { return c.config && !c.failed },
  "updates.markUnread": function(c) { return c.config && !c.failed },
  "updates.bookmark": function(c) { return c.config && !c.failed },
  "updates.download": function(c) { return c.config && !c.failed },
  "updates.deleteDownload": function(c) { return c.config && c.downloaded },
  "history.resume": function(c) { return c.config },
  "history.open": function(c) { return c.config },
  "history.remove": function(c) { return c.config },
  "downloads.retry": function(c) { return c.failed }
}

var ICONS = {
  "library.continue": "play",
  "library.open": "external",
  "library.select": "selectAll",
  "library.markRead": "check",
  "library.markUnread": "unread",
  "library.download": "downloads",
  "library.setCategories": "tag",
  "library.migrate": "migrate",
  "library.remove": "trash",
  "library.update": "reload",
  "library.group": "grid",
  "library.showHidden": "list",
  "library.categories": "tag",
  "library.deleteDownloads": "trash",
  "feed.open": "browse",
  "manga.read": "play",
  "manga.markRead": "check",
  "manga.markUnread": "unread",
  "manga.markPrevious": "check",
  "manga.bookmark": "bookmark",
  "manga.download": "downloads",
  "manga.categories": "tag",
  "manga.migrate": "migrate",
  "manga.library": "trash",
  "manga.related": "library",
  "manga.searchTitle": "search",
  "manga.interval": "history",
  "manga.copyTitle": "link",
  "manga.setCover": "notes",
  "manga.resetCover": "reload",
  "manga.saveCover": "downloads",
  "manga.copyCover": "link",
  "reader.savePage": "downloads",
  "reader.copyPage": "link",
  "reader.setAsCover": "notes",
  "reader.autoScroll": "play",
  "reader.shiftPairs": "pane",
  "reader.original": "filter",
  "reader.openWeb": "external",
  "reader.copyLink": "link",
  "updates.read": "play",
  "updates.open": "external",
  "updates.select": "selectAll",
  "updates.markRead": "check",
  "updates.markUnread": "unread",
  "updates.bookmark": "bookmark",
  "updates.download": "downloads",
  "updates.deleteDownload": "trash",
  "downloads.startNow": "play",
  "downloads.top": "sort",
  "downloads.bottom": "sort",
  "downloads.mangaTop": "sort",
  "downloads.mangaBottom": "sort",
  "downloads.retry": "reload",
  "downloads.dequeue": "trash",
  "downloads.dequeueManga": "trash",
  "downloads.sortNumber": "sort",
  "downloads.sortDate": "sort",
  "history.resume": "play",
  "history.open": "external",
  "history.remove": "trash",
  "migrate.open": "chevronRight",
  "migrate.copyId": "copy",
  "migrate.copy": "copy",
  "migrate.skip": "close",
  "migrate.inspect": "eye"
}

var DANGER = {
  "library.remove": true,
  "library.deleteDownloads": true,
  "updates.deleteDownload": true,
  "history.remove": true,
  "downloads.dequeue": true,
  "downloads.dequeueManga": true
}

function iconOf(id, ctx) {
  if (id === "manga.library" && !ctx.inLibrary) return "heart"
  return ICONS[id] || ""
}

function isDanger(id, ctx) {
  if (id === "manga.library") return !!ctx.inLibrary
  return !!DANGER[id]
}

function label(id, ctx) {
  if ((id === "library.select" || id === "updates.select") && ctx.chosen) return "Deselect"
  if (id === "manga.library" && !ctx.inLibrary) return "Add to library"
  if (id === "library.showHidden" && ctx.showHidden) return "Hide hidden categories"
  if (id === "reader.autoScroll" && ctx.autoScroll) return "Stop auto-scroll"
  if (id === "reader.original" && ctx.original) return "Exit original pages"
  return LABELS[id]
}

// kind: a key of TABLES -> [{ id, label, key, icon, danger, enabled, separator }]. "tabs" is
// the category chips' "More": a row for each of ctx.tabs, { id, label }.
function items(kind, ctx) {
  if (kind === "tabs") return ctx.tabs.map(function(t) { return { id: "library.tab:" + t.id, label: t.label, key: "", icon: "tag", danger: false, enabled: true, separator: false } })
  return TABLES[kind].map(function(id) {
    if (id === SEP) return { id: "", label: "", key: "", icon: "", danger: false, enabled: false, separator: true }
    var ok = ENABLED[id]
    return { id: id, label: label(id, ctx), key: keyOf(id), icon: iconOf(id, ctx), danger: isDanger(id, ctx), enabled: ok ? !!ok(ctx) : true, separator: false }
  })
}

// The commands a chosen row runs, in order. M takes the selection only, so
// a click on a manga with none selected selects it first.
function plan(item, ctx) {
  if (item.id === "library.migrate" && ctx.count === 0) return ["library.select", "library.migrate"]
  return [item.id]
}

// A right click on a manga outside the selection ends the selection, so the
// actions take the clicked manga alone; on one inside it they take them all.
function clears(selected, id) {
  return selected.length > 0 && selected.indexOf(id) === -1
}

// The row after cursor in direction by (1 or -1) that can run, wrapping;
// cursor when none can.
function move(list, cursor, by) {
  for (var i = 1; i <= list.length; i++) {
    var at = ((cursor + by * i) % list.length + list.length) % list.length
    if (list[at].enabled) return at
  }
  return cursor
}

// The first row that can run, or -1.
function first(list) {
  for (var i = 0; i < list.length; i++) if (list[i].enabled) return i
  return -1
}

// Where a w by h menu opens for a request at (x, y) in a window of ww by wh:
// at the point, flipped to its other side where it would leave the window,
// and never past the top or left edge.
function place(x, y, w, h, ww, wh) {
  var px = x + w > ww ? x - w : x
  var py = y + h > wh ? y - h : y
  return { x: Math.max(0, px), y: Math.max(0, py) }
}

if (typeof module !== "undefined") {
  module.exports = {
    COVER: COVER,
    CHAPTER: CHAPTER,
    UPDATE: UPDATE,
    HISTORY: HISTORY,
    DOWNLOAD: DOWNLOAD,
    DOWNLOAD_SORT: DOWNLOAD_SORT,
    PAGE: PAGE,
    READER: READER,
    LIBRARY: LIBRARY,
    SELECTION: SELECTION,
    MANGA: MANGA,
    MIGRATE_SOURCE: MIGRATE_SOURCE,
    MIGRATE_ROW: MIGRATE_ROW,
    MIGRATE_UNMATCHED: MIGRATE_UNMATCHED,
    LABELS: LABELS,
    keyOf: keyOf,
    items: items,
    plan: plan,
    clears: clears,
    move: move,
    first: first,
    place: place,
    paneHas: paneHas,
    presses: presses,
    pressed: pressed,
    takes: takes
  }
}
