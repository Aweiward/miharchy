.pragma library

// The overlay stack (GLOSSARY.md): which overlay is on top, and so which
// command scope, editing prefix and hint the window uses. Pure, so
// tests/overlays.test.js pins it; Main.qml passes its items as s, keyed by
// their ids, and plain objects of the same shape stand in for them in tests.
//
// A new overlay is one row in ROWS. A row is open(s) and scope(s); hint(s,
// edit) gives the hint text, or undefined to fall through to the next open
// row. edit is the editing or confirming hint, or "" when nothing edits.

var SUFFIX = ": commands   q quit"

function own(text) {
  return function(s, edit) { return edit || text(s) + SUFFIX }
}

// The manga scope of a MangaDetail (the full page or the pane).
function mangaScope(m) {
  return m.removing || m.deleting ? "manga-remove" : m.dupesOpen ? "manga-duplicates" : m.picking ? "manga-categories" : m.optionsOpen ? "manga-options" : m.downloadsOpen ? "manga-download" : m.selecting ? "manga-select" : m.relatedFocus ? "manga-related" : "manga"
}

// Top first, in the order Main.qml draws them.
var ROWS = [
  // The context menu (Menus.js) takes the keys over everything it opened on.
  { open: function(s) { return s.contextMenu.open },
    scope: function() { return "menu" },
    hint: function() { return "j k move   enter run   esc close   " } },
  { open: function(s) { return !!s.trackAsk },
    scope: function() { return "track-ask" },
    hint: function() { return "y update   n keep" } },
  { open: function(s) { return s.readingCard.open },
    scope: function() { return "reading-card" } },
  { open: function(s) { return s.stats.open },
    scope: function() { return "stats" } },
  { open: function(s) { return s.restoreView.open },
    scope: function(s) { return "restore-" + s.restoreView.restore.step },
    hint: function() { return "" } },
  { open: function(s) { return s.syncView.open },
    scope: function(s) { return s.syncView.sync.state === "held" && !s.syncView.healthMode ? "sync-held" : "sync" },
    hint: function() { return "" } },
  { open: function(s) { return s.nextChapters.open },
    scope: function() { return "next-chapters" },
    hint: own(function(s) { return s.nextChapters.hint }) },
  { open: function(s) { return s.downloadsView.open },
    scope: function() { return "downloads" } },
  { open: function(s) { return s.reader.open },
    scope: function(s) { return s.reader.chaptersOpen ? "reader-chapters" : s.reader.panelOpen ? "reader-settings" : "reader" } },
  // Migrate's "Browse with filters" is a whole Browse source screen.
  { open: function(s) { return s.migrateView.open },
    scope: function(s) { return s.migrateView.browser ? s.migrateView.browser.scope : "migrate-" + s.migrateView.step },
    hint: own(function(s) { return s.migrateView.browser ? s.migrateView.browser.hint : s.migrateView.hint }) },
  { open: function(s) { return s.trackPanel.open },
    scope: function(s) { return s.trackPanel.picking ? "manga-track-pick" : "manga-track" },
    hint: own(function(s) { return s.trackPanel.hint }) },
  { open: function(s) { return s.mangaDetail.open },
    scope: function(s) { return mangaScope(s.mangaDetail) },
    hint: own(function(s) { return s.mangaDetail.hint }) },
  // The Library's pane, once Ctrl+Right gave it the keys (s.pane is its
  // MangaDetail, null until it exists). Under every overlay it can open.
  { open: function(s) { return !!s.pane && s.pane.focused && !s.mangaDetail.open },
    scope: function(s) { return mangaScope(s.pane) },
    hint: own(function(s) { return s.pane.hint }) }
]

// The scope with no overlay open: the view, or a screen or panel inside it.
function viewScope(s) {
  var v = s.view
  if (v === "browse") return s.browseView.scope === "extensions" && s.extensionsView.details ? "extension" : s.browseView.scope
  if (v === "library") return s.libraryView.scope
  if (v === "check" && s.checkView.merging) return "check-merge"
  if (v === "updates" && s.updatesView.filterOpen) return "updates-filter"
  return v
}

function viewHint(s) {
  var b = s.browseView
  var text = ({
    library: s.libraryView.hint,
    updates: s.updatesView.hint,
    history: s.historyView.hint,
    settings: "j k move   enter change   ",
    browse: b.panel || b.screen !== "extensions" ? b.hint : s.extensionsView.hint + (s.extensionsView.details ? "" : b.hint),
    setup: "j k move   enter act   ",
    check: s.checkView.hint,
    upcoming: s.upcomingView.hint
  })[s.view] || ""
  return text + ": commands   " + (s.view === "browse" ? "" : "r reload   ") + "q quit"
}

// Every field that takes typed text: its command prefix when it edits, and
// the hint while it does. A field can edit while its overlay or view is not
// on top, so the walk reads all of them.
var KEEP = "enter keep   esc clear"
var SAVE = "enter save   esc cancel"
var EDITORS = [
  { on: function(s) { return s.nextChapters.editing }, name: "nextChapters", hint: SAVE },
  { on: function(s) { return s.restoreView.editing }, name: "restore", hint: "" },
  { on: function(s) { return s.reader.editing }, name: "reader", hint: "" },
  { on: function(s) { return s.settingsEditing }, name: "settings", hint: SAVE },
  // With no match, Enter leaves the search for every source.
  { on: function(s) { return s.libraryView.editing }, name: "library", hint: function(s) { return (s.libraryView.noHits ? "enter search every source   esc clear" : KEEP) + "   -not   a || b   title:   genre:   unread>0" } },
  { on: function(s) { return s.historyView.editing }, name: "history", hint: KEEP },
  { on: function(s) { return s.settingsView.loginEditing }, name: "login", hint: SAVE },
  { on: function(s) { return s.trackPanel.editing }, name: "track", hint: SAVE },
  { on: function(s) { return s.mangaDetail.editing || !!s.pane && s.pane.editing }, name: "manga", hint: SAVE },
  { on: function(s) { return s.migrateView.editing }, name: "migrate", hint: KEEP },
  { on: function(s) { return !!s.migrateView.browser && s.migrateView.browser.editing }, name: function(s) { return s.migrateView.browser.editing }, hint: SAVE },
  { on: function(s) { return s.extensionsView.editing }, name: "extensions", hint: SAVE },
  { on: function(s) { return s.setupView.editing }, name: "setup", hint: SAVE },
  { on: function(s) { return s.categoriesView.editing }, name: "categories", hint: SAVE },
  // Browse edits under the prefix of its screen or panel.
  { on: function(s) { return s.browseView.editing }, name: function(s) { return s.browseView.editing }, hint: SAVE }
]

function editor(s) {
  for (var i = 0; i < EDITORS.length; i++) if (EDITORS[i].on(s)) return EDITORS[i]
  return null
}

function editHint(s, e) {
  if (e && e.name === "manga" && (s.mangaDetail.writing || !!s.pane && s.pane.writing)) return "enter save   shift+enter new line   esc cancel"
  if (e && e.hint) return typeof e.hint === "function" ? e.hint(s) : e.hint
  return s.setupView.confirming ? "y run   n cancel" : ""
}

// Whether a two-press confirm can be waiting in scope: its own scope, or the
// armed flag of the view under that scope. Main.qml drops auto-repeat then, so
// a held key never confirms. A new confirm is one row here.
var always = function() { return true }
var ARMED = {
  "library-remove": always,
  // MangaDetail's two, on the page and in the pane: a, the library remove, and x, the downloads delete.
  "manga-remove": always,
  // Enter both opens and confirms these.
  "check-merge": always,
  "restore-confirm": always,
  "migrate-options": always,
  "migrate-confirm": always,
  "migrate-stop": always,
  library: function(s) { return s.libraryView.armed !== "" },
  updates: function(s) { return s.updatesView.armed },
  history: function(s) { return s.historyView.armed !== "" },
  downloads: function(s) { return s.downloadsView.armed },
  categories: function(s) { return s.categoriesView.armed !== -1 },
  extensions: function(s) { return s.extensionsView.armed !== "" },
  extension: function(s) { return s.extensionsView.armed !== "" },
  settings: function(s) { return s.settingsView.armedAction !== -1 }
}

function armed(scope, s) {
  return !!ARMED[scope] && ARMED[scope](s)
}

// { scope, editing, hint } for the window state s.
function top(s) {
  var e = editor(s)
  var edit = editHint(s, e)
  var scope = null, hint
  for (var i = 0; i < ROWS.length; i++) {
    var row = ROWS[i]
    if (!row.open(s)) continue
    if (scope === null) scope = row.scope(s)
    if (hint === undefined && row.hint) hint = row.hint(s, edit)
    if (scope !== null && hint !== undefined) break
  }
  return {
    scope: scope === null ? viewScope(s) : scope,
    editing: e ? (typeof e.name === "function" ? e.name(s) : e.name) : "",
    hint: hint === undefined ? edit || viewHint(s) : hint
  }
}

if (typeof module !== "undefined") {
  module.exports = {
    ROWS: ROWS,
    armed: armed,
    top: top
  }
}
