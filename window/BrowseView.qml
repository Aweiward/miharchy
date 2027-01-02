pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell.Io
import "Commands.js" as Commands
import "Model.js" as Model
import "Session.js" as Session
import "Browse.js" as Browse
import "GlobalSearch.js" as GlobalSearch
import "Feed.js" as Feed
import "Widgets.js" as Widgets

// The Browse view past its extensions: the header of every Browse screen, the
// source list, a source's manga and a search across every source, and a
// source's filters or settings over them. It talks to the server itself; Browse.js, GlobalSearch.js and
// Widgets.js decide. Main.qml forwards every "browse.", "sources.",
// "source.", "global." and "panel." command to run(), reads scope,
// shows ExtensionsView while screen is "extensions", and opens a manga's
// detail on openManga.
Item {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property bool active: false
  property bool showNsfw: false
  // Where the local source reads, for its empty how-to.
  property string localFolder: ""
  // Migrate's "Browse with filters": one source (openSource), with no header
  // and no way to another screen. openManga is the manga chosen.
  property bool alone: false

  // "sources" | "extensions" | "source" | "global" | "feed"
  property string screen: "sources"
  // Two panes: the sources on the left, the open source on the right. Too
  // narrow for both, one at a time. screen says which of them has the keys.
  readonly property bool wide: !alone && width >= theme.px(700)
  readonly property real sideWidth: theme.px(width < theme.px(1000) ? 236 : 276)
  // Every screen lies under the header; ExtensionsView has the same number.
  readonly property real headHeight: alone ? 0 : theme.px(62)
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  // Its sibling, for the header: the update count, and whether it has the keys.
  readonly property var extensions: {
    const all = parent ? parent.children : []
    for (let i = 0; i < all.length; i++) if (all[i] instanceof ExtensionsView) return all[i]
    return null
  }
  // Made when first shown: a cold start needs none of them.
  readonly property var grid: gridLoader.item
  readonly property var globalView: globalLoader.item
  readonly property var panelView: panelLoader.item
  readonly property var headField: head.item ? head.item.field : null
  readonly property bool sideShown: screen === "sources" || wide && screen === "source"
  readonly property bool stageShown: screen === "source" || wide && screen === "sources"
  property var src: ({ state: "idle", message: "", sources: [] })
  property int sourceCursor: 0
  // Browse.PREFS values, and the Sources list they group.
  readonly property var prefs: store.values
  readonly property var sourceRows: Browse.sourceRows(Browse.enabled(src.sources, prefs, true), prefs)
  // The languages panel (l) over the Sources list.
  property bool languagesOpen: false
  property int languagesCursor: 0
  readonly property var languageRows: Browse.languageRows(src.sources, prefs)
  property var listing: null
  // The listing's manga the grid shows; gridCursor counts these.
  readonly property var gridItems: Browse.visible(listing, prefs)
  property var gridBefore: []
  property int gridCursor: 0
  // The pages asked for with no action of the user's since the last one.
  property int autoPages: 0
  property var global: null
  property var globalCursor: ({ row: 0, col: 0 })
  // Mihon's global search filters: pinned sources only, for the window's
  // life as Mihon keeps it for its screen; only sources with results, in
  // Browse.PREFS as Mihon keeps it.
  property bool globalPinnedOnly: false
  readonly property bool globalOnlyResults: prefs.globalSearchHasResults === "on"
  readonly property var globalShown: global ? GlobalSearch.shown(global, globalOnlyResults) : null
  // A source's filters or settings (Widgets.panel) over the screen, or null.
  property var panel: null
  // The saved searches list over a source, its cursor, a delete waiting
  // for y, and a Save name being typed in the search field.
  property bool savedOpen: false
  property int savedCursor: 0
  property bool savedConfirm: false
  // A row delete waiting for y on the Feed.
  property bool feedConfirm: false
  property bool saving: false
  property string savedNote: ""
  readonly property var savedList: Browse.savedFor(prefs, listing ? listing.source.id : "")
  // Each source's filter panel by source id, kept for the window's life
  // as Mihon keeps them for its browse screen; never stored.
  property var filterPanels: ({})
  // The path of the text row the panel field types.
  property var panelEditPath: null
  readonly property var panelRows: panel ? Widgets.rows(panel.widgets, panel.open) : []
  // The command scope: the open panel, else the screen.
  readonly property string scope: panel ? (panel.kind === "filters" ? "source-filters" : "source-settings") : languagesOpen ? "sources-languages" : savedOpen ? (savedConfirm ? "source-saved-confirm" : "source-saved") : screen === "feed" && feedConfirm ? "feed-confirm" : screen
  // "" | "source" | "global" | "panel": a text field is open.
  property string editing: ""
  // Only the latest request of each kind may update its state.
  property int sourcesSeq: 0
  property int listingSeq: 0
  property int globalSeq: 0
  property int panelSeq: 0
  // The global search's requests by group index, to abort.
  property var globalXhrs: []

  // Open in WebView (#98): the source miharchy-webview has open, and what
  // the last one did, shown before the hint.
  property var webviewSource: null
  property string webviewNote: ""
  readonly property var shownSource: screen === "source" && listing ? listing.source : screen === "sources" ? sourceRows[sourceCursor] : null
  readonly property string webviewHint: shownSource && shownSource.baseUrl && !webviewSource ? "W webview   " : ""
  readonly property string settingsHint: {
    var s = screen === "source" && listing ? listing.source : sourceRows[sourceCursor]
    return s && s.configurable ? "S settings   " : ""
  }
  readonly property var hint: (savedNote ? savedNote + "   " : "") + (webviewNote ? webviewNote + "   " : "") + ({
    sources: "j k move   enter open   / search all   a add to feed   " + (sourceRows[sourceCursor] && sourceRows[sourceCursor].pinned ? "p unpin   " : "p pin   ") + "l languages   " + settingsHint + webviewHint + "r refresh   tab extensions   ",
    extensions: "r refresh   tab sources   ",
    source: "hjkl move   enter " + (alone ? "choose" : "open") + "   p popular   n latest   / search   F filter   s save   b saved   a add to feed   " + settingsHint + webviewHint + "r retry   esc back   ",
    global: "hjkl move   enter open   / search   " + (globalPinnedOnly ? "p every source   " : "p pinned only   ") + (globalOnlyResults ? "F every result   " : "F only results   ") + "r retry   esc back   ",
    feed: "hjkl move   enter open   r reload   x remove   esc back   ",
    "feed-confirm": "remove " + (global && global.groups[globalCursor.row] ? "\u201c" + global.groups[globalCursor.row].label + "\u201d" : "the row") + " from the feed?   y remove   n keep   ",
    "source-saved": "j k move   enter run   a add to feed   x delete   esc close   ",
    "source-saved-confirm": "delete " + (savedList[savedCursor] ? "\u201c" + savedList[savedCursor].name + "\u201d" : "it") + "?   y delete   n keep   ",
    "source-filters": "j k move   enter change   a apply   x reset   esc close   ",
    "source-settings": "j k move   enter change   esc close   ",
    "sources-languages": "j k move   enter show or hide   esc close   "
  })[scope]

  // The window sets event.accepted.
  signal key(var event)
  signal editEnded()
  signal openManga(int mangaId)
  // A command of the whole window, from a control here.
  signal command(string id)
  // Back from the one source of alone.
  signal closed()

  // What belongs to one screen: the saved searches, a delete that waits, a note.
  function leave() {
    feedConfirm = false
    savedConfirm = false
    savedNote = ""
    savedOpen = false
  }

  // A note from Open in WebView belongs to the screen it ran on.
  onScreenChanged: {
    leave()
    if (!webviewSource) webviewNote = ""
  }
  onActiveChanged: if (active && screen === "sources" && src.state === "idle") loadSources()
  onConfigChanged: {
    if (editing) closeSearch()
    leave()
    sourcesSeq++
    listingSeq++
    globalSeq++
    panelSeq++
    screen = "sources"
    listing = null
    global = null
    panel = null
    languagesOpen = false
    filterPanels = {}
    webviewSource = null
    webviewNote = ""
    src = config ? { state: "idle", message: "", sources: [] } : { state: "no-config", message: "", sources: [] }
    if (active && config) loadSources()
  }
  onGridItemsChanged: {
    gridCursor = Browse.follow(gridBefore, gridItems, gridCursor)
    gridBefore = gridItems
  }
  onPrefsChanged: Qt.callLater(fillGrid)
  onShowNsfwChanged: if (src.state !== "idle") loadSources()
  // Frees the connections a dropped search still holds.
  onGlobalSeqChanged: {
    globalXhrs.forEach(function(x) { x.abort() })
    globalXhrs = []
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  // then: runs once the sources have loaded.
  function loadSources(then) {
    // Without core.json nothing else says so.
    if (!config) {
      src = { state: "no-config", message: "", sources: [] }
      return
    }
    var seq = ++sourcesSeq
    var cfg = config
    src = { state: "loading", message: "", sources: src.sources }
    send(Browse.sourcesPayload(), function(reply) {
      if (seq !== view.sourcesSeq) return
      view.src = Browse.sources(reply, cfg, view.showNsfw, true)
      view.sourceCursor = Math.min(view.sourceCursor, Math.max(0, view.sourceRows.length - 1))
      if (then) then()
    })
  }

  // The user closed miharchy-webview: hand its cookies and user agent to
  // core, then load the source's listing again if it had failed.
  function webviewDone(text) {
    var source = webviewSource
    webviewSource = null
    // The config changed while the helper ran: its cookies belong to the other core.
    if (!source) return
    var r = Browse.webviewResult(text)
    if (!r.result) {
      webviewNote = r.message
      return
    }
    webviewNote = "Saving the WebView's cookies…"
    send(Browse.setCookiesPayload(source, r.result), function(reply) {
      if (reply.state !== "ok") {
        view.webviewNote = "miharchy-core did not save the cookies: " + reply.message
        return
      }
      view.webviewNote = "Saved " + reply.data.stored + " cookies for " + source.name + "."
      if (view.listing && view.listing.source.id === source.id) {
        view.listing = Browse.reduceListing(view.listing, { type: "retry" })
        view.userMore()
      }
    })
  }

  function startGlobal(query) {
    globalSeq++
    global = GlobalSearch.search(GlobalSearch.sources(Browse.enabled(src.sources, prefs), Browse.pinned(prefs), globalPinnedOnly), query)
    globalCursor = { row: 0, col: 0 }
    pumpGlobal()
  }

  // A manga's title searched in every source, as a tap on the title does in
  // Mihon. Browse may not have loaded its sources yet.
  function searchEverywhere(query) {
    closePanels()
    screen = "global"
    if (src.state === "ok") startGlobal(query)
    else loadSources(function() { if (view.screen === "global") view.startGlobal(query) })
  }

  // The Feed: every row starts at once, through the global search's
  // fan-out. Sources may not be loaded yet.
  function startFeed() {
    globalSeq++
    feedConfirm = false
    global = Feed.build(prefs, src.sources, Browse.enabled(src.sources, prefs, true))
    globalCursor = { row: Math.min(globalCursor.row, Math.max(0, global.groups.length - 1)), col: 0 }
    pumpGlobal()
  }

  // Another view can open the Feed or a global search with a panel open here.
  function closePanels() {
    if (editing) closeSearch()
    if (panel) closePanel()
    panelSeq++
    languagesOpen = false
  }

  function openFeed() {
    closePanels()
    if (screen !== "feed") globalCursor = { row: 0, col: 0 }
    screen = "feed"
    if (src.state === "ok") startFeed()
    else loadSources(function() { if (view.screen === "feed" && view.src.state === "ok") view.startFeed() })
  }

  function addToFeed(row) {
    var r = Feed.add(prefs, row)
    if (r.set) store.set([r.set])
    savedNote = r.set ? "Added to the feed." : r.note
  }

  function openSource(source, query) {
    listing = Browse.listing(source, "search", query)
    screen = "source"
    openListing("search", query)
  }

  function openListing(mode, query, filters, filterCount) {
    // Drops a page still due for the old listing.
    listingSeq++
    listing = Browse.listing(listing.source, mode, query, filters, filterCount)
    gridCursor = 0
    userMore()
  }

  // A page the user asked for starts a new burst.
  function userMore() {
    autoPages = 0
    moreManga()
  }

  // A page the grid asks for on its own. Hide in library can empty page
  // after page, so it asks for three at most, and none from another view.
  function autoMore() {
    if (prefs.hideInLibrary === "on" && (!active || autoPages >= 3)) return
    if (!listing || !Browse.listingPayload(listing)) return
    autoPages++
    moreManga()
  }

  function moreManga() {
    var payload = listing ? Browse.listingPayload(listing) : null
    if (!payload) return
    var seq = listingSeq
    var cfg = config
    listing = Browse.reduceListing(listing, { type: "request" })
    send(payload, function(reply) {
      if (seq !== view.listingSeq) return
      var before = view.listing.items
      view.listing = Browse.reduceListing(view.listing, { type: "reply", reply: reply, config: cfg })
      // A page that added nothing never asks for another: a source may repeat it forever.
      if (view.prefs.hideInLibrary !== "on") {
        if (Browse.loadAgain(before, view.listing.items, view.listing.hasNext, view.gridCursor, grid.columns)) view.autoMore()
      } else if (view.listing.items.length > before.length) view.fillGrid()
    })
  }

  function fillGrid() {
    if (!active || !stageShown || !listing || prefs.hideInLibrary !== "on") return
    if (Browse.pageDue(listing, gridItems, gridCursor, grid.columns, grid.cellHeight, grid.viewHeight)) autoMore()
  }

  function markInLibrary(mangaId, inLibrary) {
    if (listing) {
      listing = Browse.markInLibrary(listing, mangaId, inLibrary)
      fillGrid()
    }
    if (global) global = GlobalSearch.markInLibrary(global, mangaId, inLibrary)
  }

  // Starts every group with a free slot; each reply or timeout starts the
  // next.
  function pumpGlobal() {
    var seq = globalSeq
    var cfg = config
    GlobalSearch.due(global).forEach(function(i) {
      var payload = Feed.payload(view.global.groups[i])
      view.global = Feed.reduce(view.global, i, { type: "request", now: Date.now() })
      var attempt = view.global.groups[i].attempt
      view.globalXhrs[i] = send(payload, function(reply) {
        if (seq !== view.globalSeq) return
        view.global = Feed.reduce(view.global, i, { type: "reply", attempt: attempt, reply: reply, config: cfg })
        view.pumpGlobal()
      })
    })
  }

  // Times out before aborting: abort() answers at once with status 0,
  // which would read as a server that is down.
  function expireGlobal() {
    GlobalSearch.expired(global, Date.now()).forEach(function(i) {
      view.global = GlobalSearch.reduce(view.global, i, { type: "timeout" })
      view.globalXhrs[i].abort()
    })
    pumpGlobal()
  }

  // The window's command scope, and whether a field, the palette or Setup's
  // confirm has the keys. A click acts only while the keys are here, so it
  // never skips one of those, the tracker question or an overlay.
  property string keyScope: scope
  property bool blocked: editing !== ""
  readonly property bool live: !blocked && keyScope === scope
  readonly property bool confirming: savedConfirm || feedConfirm

  // A click moves the cursor as the keys do (move() makes the change); a
  // double click then sends Enter. Not while a field types or a confirm waits.
  function point(move, twice) {
    if (!live || confirming) return
    move()
    if (twice) key(Commands.enter())
  }

  // A click on a control: its command's key, or the command, after move() has
  // given its pane the keys. A confirm takes its two answers alone.
  function press(id, move) {
    if (!live || confirming && !/(Yes|No)$/.test(id)) return
    if (move) move()
    const event = Commands.press(id, scope)
    if (event) key(event)
    else run(id)
  }

  // A click in the header, which shows over the extensions too: to gives
  // "sources", "extensions" or "feed" the keys. False when it may not. An
  // extension's details end first, as Tab has no key there.
  function go(to) {
    const there = screen === "extensions"
    if (panel || languagesOpen || savedOpen || confirming || !(there && extensions ? extensions : view).live) return false
    if (there && extensions && extensions.details) extensions.run("extension.back")
    if (to === (screen === "source" ? "sources" : screen)) return true
    if (to === "feed") {
      openFeed()
      return true
    }
    const step = function(id) {
      const event = Commands.press(id, scope)
      if (event) key(event)
      else run(id)
    }
    if (screen !== "sources") step(there ? "browse.tab" : "browse.back")
    if (to === "extensions") step("browse.tab")
    return true
  }

  function searchAll() {
    if (screen === "global" ? live : go("sources")) {
      turn("sources")
      press("global.search")
    }
  }

  // A click in the other pane gives that pane the keys.
  function turn(to) {
    if (to === "sources" && screen === "source") run("browse.back")
    else if (to === "source" && screen === "sources" && listing) screen = to
  }

  function moveGrid(delta) {
    if (!gridItems.length) return
    gridCursor = Math.max(0, Math.min(gridItems.length - 1, gridCursor + delta))
    if (Browse.nearEnd(gridItems, gridCursor, grid.columns)) userMore()
  }

  function closeSearch() {
    saving = false
    editing = ""
    editEnded()
  }

  // A filter panel reopens as it was left; settings always load fresh.
  function openPanel(kind, source) {
    panelSeq++
    var kept = kind === "filters" ? filterPanels[source.id] : null
    panel = kept || Widgets.panel(kind, source)
    if (kept) return
    var seq = panelSeq
    send(Widgets.loadPayload(panel), function(reply) {
      if (seq !== view.panelSeq) return
      view.panel = Widgets.reducePanel(view.panel, { type: "reply", reply: reply })
      if (view.panel.kind === "filters" && view.panel.state === "ok") view.filterPanels[source.id] = view.panel
    })
  }

  // Settings save at once; filters wait for apply.
  function editPanel(widgets, path) {
    var before = panel.widgets
    panel = Widgets.reducePanel(panel, { type: "edit", widgets: widgets })
    if (panel.kind === "filters") {
      filterPanels[panel.source.id] = panel
      return
    }
    var seq = panelSeq
    send(Widgets.savePayload(panel, path), function(reply) {
      if (seq !== view.panelSeq) return
      view.panel = Widgets.reducePanel(view.panel, { type: "reply", reply: reply, before: before })
    })
  }

  // Closing the open source's settings loads it again, so the listing shows
  // what the new values give.
  function closePanel() {
    if (editing === "panel") closeSearch()
    var stale = panel.kind === "preferences" && panel.saved && listing !== null && listing.source.id === panel.source.id
    panelSeq++
    panel = null
    if (stale) openListing(listing.mode, listing.query, listing.filters, listing.filterCount)
  }

  // Runs a saved search: the source's filters are read fresh, the saved
  // values go back by name, and a filter the source dropped is skipped.
  function runSaved(entry) {
    var source = listing.source
    var seq = ++panelSeq
    var go = function(p) {
      var back = Widgets.restoreFilters(p.widgets, entry.filters)
      view.savedNote = back.missing ? Browse.skippedNote(back.missing) : ""
      view.filterPanels[source.id] = Widgets.reducePanel(p, { type: "edit", widgets: back.widgets })
      view.openListing("search", entry.query, Widgets.filterChanges(back.widgets), Widgets.changedCount(back.widgets))
    }
    var kept = filterPanels[source.id]
    if (kept) return go(kept)
    var fresh = Widgets.panel("filters", source)
    send(Widgets.loadPayload(fresh), function(reply) {
      if (seq !== view.panelSeq || !view.listing || view.listing.source.id !== source.id) return
      fresh = Widgets.reducePanel(fresh, { type: "reply", reply: reply })
      if (fresh.state === "ok") go(fresh)
      else view.savedNote = "Could not read the source's filters."
    })
  }

  function run(id) {
    switch (id) {
      case "migrate.batch":
        command(id)
        break
      case "browse.tab":
        screen = screen === "sources" ? "extensions" : "sources"
        if (screen === "sources") loadSources()
        break
      case "browse.back":
        if (alone) closed()
        else if (screen === "global" || screen === "feed") {
          globalSeq++
          global = null
          screen = "sources"
        } else if (screen === "source") {
          // The listing still shows, so a page on its way still counts.
          screen = "sources"
        }
        break
      case "sources.up":
      case "sources.down":
        sourceCursor = Commands.moveCursor(sourceCursor, id === "sources.up" ? -1 : 1, sourceRows.length)
        break
      case "sources.open":
        var s = sourceRows[sourceCursor]
        if (!s) break
        // A saved search still reading its filters belongs to the listing before.
        panelSeq++
        listing = Browse.listing(s, "popular", "")
        screen = "source"
        openListing("popular", "")
        store.set([{ key: "lastUsedSource", value: s.id }])
        sourceCursor = Browse.rowIndex(sourceRows, s.id)
        break
      case "sources.pin":
        var ps = sourceRows[sourceCursor]
        if (!ps) break
        store.set([Browse.togglePin(prefs, ps.id)])
        sourceCursor = Browse.rowIndex(sourceRows, ps.id)
        break
      case "sources.languages":
        languagesOpen = true
        break
      case "sources.languagesClose":
        languagesOpen = false
        sourceCursor = Math.min(sourceCursor, Math.max(0, sourceRows.length - 1))
        break
      case "sources.languagesUp":
      case "sources.languagesDown":
        languagesCursor = Commands.moveCursor(languagesCursor, id === "sources.languagesUp" ? -1 : 1, languageRows.length)
        break
      case "sources.languagesChoose":
        var lr = languageRows[languagesCursor]
        if (!lr) break
        store.set([Browse.chooseLanguage(prefs, lr)])
        // The row moves as Mihon re-sorts; the cursor goes with it.
        languagesCursor = Math.max(0, languageRows.findIndex(function(r) { return r.kind === lr.kind && r.id === lr.id }))
        break
      case "sources.refresh":
        loadSources()
        break
      case "source.left":
        moveGrid(-1)
        break
      case "source.right":
        moveGrid(1)
        break
      case "source.up":
        moveGrid(-grid.columns)
        break
      case "source.down":
        moveGrid(grid.columns)
        break
      case "source.popular":
        openListing("popular", "")
        break
      case "source.latest":
        openListing("latest", "")
        break
      case "source.search":
        editing = "source"
        grid.searchField.text = listing.mode === "search" ? listing.query : ""
        grid.searchField.selectAll()
        grid.searchField.forceActiveFocus()
        break
      case "source.save":
        var fp = filterPanels[listing.source.id]
        var saveQuery = listing.mode === "search" ? listing.query : ""
        savedNote = ""
        if (!saveQuery && !(listing.filterCount > 0 && fp)) {
          savedNote = "Nothing to save: search or set filters first."
          break
        }
        saving = true
        editing = "source"
        grid.searchField.text = Browse.savedName(saveQuery)
        grid.searchField.selectAll()
        grid.searchField.forceActiveFocus()
        break
      case "source.saved":
        savedNote = ""
        savedCursor = 0
        savedConfirm = false
        savedOpen = true
        break
      case "source.savedUp":
      case "source.savedDown":
        savedCursor = Commands.moveCursor(savedCursor, id === "source.savedUp" ? -1 : 1, savedList.length)
        break
      case "source.savedRun":
        var entry = savedList[savedCursor]
        if (!entry) break
        savedOpen = false
        runSaved(entry)
        break
      case "source.savedDelete":
        if (savedList[savedCursor]) savedConfirm = true
        break
      case "source.savedYes":
        store.set([Browse.deleteSearch(prefs, savedList[savedCursor])])
        savedConfirm = false
        savedCursor = Math.max(0, Math.min(savedCursor, savedList.length - 2))
        break
      case "source.savedNo":
        savedConfirm = false
        break
      case "source.savedClose":
        savedOpen = false
        break
      case "source.commit":
        if (saving) {
          var name = grid.searchField.text.trim()
          var sp = filterPanels[listing.source.id]
          closeSearch()
          store.set([Browse.saveSearch(prefs, {
            source: listing.source.id,
            name: name || Browse.savedName(listing.query),
            query: listing.mode === "search" ? listing.query : "",
            filters: listing.filterCount > 0 && sp ? Widgets.savedFilters(sp.widgets) : []
          })])
          break
        }
        var q = grid.searchField.text.trim()
        closeSearch()
        // As Mihon: a search from a search keeps its filters; from
        // popular or latest it starts without them.
        if (q) openListing("search", q, listing.mode === "search" ? listing.filters : [], listing.mode === "search" ? listing.filterCount : 0)
        break
      case "source.filters":
        openPanel("filters", listing.source)
        break
      case "source.webview":
        var ws = shownSource
        if (webviewProc.running || !ws) break
        if (!ws.baseUrl) {
          webviewNote = ws.name + " has no website to open."
          break
        }
        webviewSource = ws
        webviewNote = "Log in or pass the check in the WebView, then close it to save its cookies."
        webviewProc.command = Browse.webviewCommand(ws.baseUrl)
        webviewProc.running = true
        break
      case "source.settings":
        var ss = screen === "source" ? listing.source : sourceRows[sourceCursor]
        if (ss && ss.configurable) openPanel("preferences", ss)
        break
      case "panel.up":
      case "panel.down":
        panel = Widgets.reducePanel(panel, { type: "move", delta: id === "panel.up" ? -1 : 1 })
        break
      case "panel.choose":
        if (panel.state !== "ok") break
        var row = panelRows[panel.cursor]
        var act = Widgets.activate(panel.widgets, row)
        if (act.toggle) {
          panel = Widgets.reducePanel(panel, { type: "toggle", key: act.toggle })
        } else if (act.widgets) {
          editPanel(act.widgets, row.path)
        } else if (act.edit !== undefined) {
          panelEditPath = row.path
          editing = "panel"
          panelView.field.text = act.edit
          panelView.field.selectAll()
          panelView.field.forceActiveFocus()
        }
        break
      case "panel.commit":
        var typed = panelView.field.text
        closeSearch()
        editPanel(Widgets.setText(panel.widgets, panelEditPath, typed), panelEditPath)
        break
      case "panel.cancel":
        closeSearch()
        break
      case "panel.reset":
        if (panel.state === "ok") editPanel(Widgets.reset(panel.widgets), null)
        break
      case "panel.apply":
        if (panel.state !== "ok") break
        // Filters reach a source only in a search, so applying searches,
        // with the query of a search already showing.
        var applied = Widgets.filterChanges(panel.widgets)
        var count = Widgets.changedCount(panel.widgets)
        closePanel()
        openListing("search", listing.mode === "search" ? listing.query : "", applied, count)
        break
      case "panel.closeFilters":
      case "panel.closeSettings":
        closePanel()
        break
      case "source.cancel":
        closeSearch()
        break
      case "source.retry":
        listing = Browse.reduceListing(listing, { type: "retry" })
        userMore()
        break
      case "source.open":
        var m = gridItems[gridCursor]
        if (m) openManga(m.id)
        break
      case "feed.add":
        if (shownSource) addToFeed(Feed.entry(shownSource.id, null))
        break
      case "feed.addSaved":
        if (savedList[savedCursor]) addToFeed(Feed.entry(savedList[savedCursor].source, savedList[savedCursor].name))
        break
      case "feed.left":
      case "feed.right":
      case "feed.up":
      case "feed.down":
        if (global) globalCursor = GlobalSearch.move(global, globalCursor, id === "feed.up" ? -1 : id === "feed.down" ? 1 : 0, id === "feed.left" ? -1 : id === "feed.right" ? 1 : 0)
        break
      case "feed.manga":
        if (global && GlobalSearch.current(global, globalCursor)) openManga(GlobalSearch.current(global, globalCursor).id)
        break
      case "feed.reload":
        startFeed()
        break
      case "feed.remove":
        if (global && global.groups[globalCursor.row]) feedConfirm = true
        break
      case "feed.removeYes":
        if (global && global.groups[globalCursor.row]) store.set([Feed.remove(prefs, global.groups[globalCursor.row].entry)])
        startFeed()
        break
      case "feed.removeNo":
        feedConfirm = false
        break
      case "global.search":
        screen = "global"
        editing = "global"
        headField.text = global ? global.query : ""
        headField.selectAll()
        headField.forceActiveFocus()
        break
      case "global.commit":
        var gq = headField.text.trim()
        closeSearch()
        if (gq) {
          startGlobal(gq)
        } else if (!global) {
          screen = "sources"
        }
        break
      case "global.cancel":
        closeSearch()
        if (!global) screen = "sources"
        break
      case "global.left":
      case "global.right":
      case "global.up":
      case "global.down":
        if (global) globalCursor = GlobalSearch.move(globalShown, globalCursor, id === "global.up" ? -1 : id === "global.down" ? 1 : 0, id === "global.left" ? -1 : id === "global.right" ? 1 : 0)
        break
      // A new source set searches again, as Mihon's setSourceFilter.
      case "global.pinnedOnly":
        globalPinnedOnly = !globalPinnedOnly
        if (global) startGlobal(global.query)
        break
      case "global.onlyResults":
        store.set([{ key: "globalSearchHasResults", value: globalOnlyResults ? "off" : "on" }])
        globalCursor = { row: 0, col: 0 }
        break
      case "global.retry":
        if (!global) break
        global = GlobalSearch.retry(global)
        pumpGlobal()
        break
      case "global.open":
        var gm = global && GlobalSearch.current(globalShown, globalCursor)
        if (gm) openManga(gm.id)
        break
    }
  }

  PrefStore {
    id: store
    config: view.config
    table: Browse.PREFS
    onConfigChanged: load()
  }

  // miharchy-webview runs until the user closes its window.
  Process {
    id: webviewProc
    stdout: StdioCollector {
      onStreamFinished: view.webviewDone(text)
    }
  }

  component Tab: WidgetPanel.Segment {
    property string to: ""
    theme: view.theme
    selected: to === (view.screen === "source" || view.screen === "global" ? "sources" : view.screen)
    onClicked: view.go(to)
  }

  // Over the extensions too, where this view shows only its settings panel:
  // beside this view, under every sibling, so what covers Browse covers it.
  Loader {
    id: head
    parent: view.parent
    z: -1
    x: view.x
    y: view.y
    width: view.width
    height: view.headHeight
    visible: view.active
    active: !view.alone && (view.active || status === Loader.Ready)
    sourceComponent: Item {
      readonly property alias field: searchAll.field
      // Too narrow for the field beside the sources' controls: an icon opens it.
      readonly property bool tight: view.sideShown && view.width - view.pad * 2 - segments.width - view.theme.px(16) < view.theme.px(310)

      WidgetPanel.Segments {
        id: segments
        x: view.pad
        anchors.verticalCenter: parent.verticalCenter
        height: view.theme.px(38)
        theme: view.theme

        Tab { to: "sources"; text: "Sources" }
        Tab { to: "extensions"; text: "Extensions"; count: view.extensions && view.extensions.ext.state === "ok" ? view.extensions.updates : 0 }
        Tab { to: "feed"; text: "Feed" }
      }

      Row {
        id: tools
        anchors.right: parent.right
        anchors.rightMargin: view.pad
        anchors.verticalCenter: parent.verticalCenter
        spacing: view.theme.px(8)

        WidgetPanel.Entry {
          id: searchAll
          theme: view.theme
          visible: !parent.parent.tight
          width: Math.max(view.theme.px(110), Math.min(view.theme.px(300), view.width - view.pad * 2 - segments.width - view.theme.px(16) - (languages.visible ? languages.width + view.theme.px(34 * 2 + 8 * 3) : 0)))
          placeholder: "Search every source"
          doneTip: "Search every source"
          command: "global.search"
          typing: view.editing === "global"
          shown: view.screen === "global" && view.global ? view.global.query : ""
          onOpened: view.searchAll()
          onEmptied: view.press("browse.back")
          onSent: function(event) { view.key(event) }
        }

        IconButton {
          theme: view.theme
          restFill: theme.surface
          restBorder: theme.borderSubtle
          visible: parent.parent.tight
          icon: "search"
          tip: "Search every source"
          command: "global.search"
          onRun: view.searchAll()
        }

        Button {
          id: languages
          theme: view.theme
          visible: view.sideShown
          readonly property var on: Browse.enabled(view.src.sources, view.prefs, true)
          readonly property var langs: on.map(function(s) { return s.lang }).filter(function(l, i, a) { return l !== "all" && l !== "other" && a.indexOf(l) === i })
          text: (parent.parent.tight ? "" : (langs.length === 1 ? langs[0].toUpperCase() : langs.length + " langs") + " · ") + on.length
          tip: "Languages and sources"
          command: "sources.languages"
          onRun: function(id) { view.press(id, function() { view.turn("sources") }) }
        }

        IconButton {
          theme: view.theme
          restFill: theme.surface
          restBorder: theme.borderSubtle
          visible: view.sideShown
          icon: "migrate"
          tip: "Migrate a source"
          command: "migrate.batch"
          onRun: function(id) { view.press(id, function() { view.turn("sources") }) }
        }

        IconButton {
          theme: view.theme
          restFill: theme.surface
          restBorder: theme.borderSubtle
          visible: view.sideShown
          icon: "reload"
          tip: "Refresh the sources"
          command: "sources.refresh"
          onRun: function(id) { view.press(id, function() { view.turn("sources") }) }
        }
      }

      Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: view.theme.borderSubtle
      }
    }
  }

  Item {
    id: side
    y: view.headHeight
    height: parent.height - y
    width: view.wide ? view.sideWidth : parent.width
    visible: view.sideShown
    // Whether the sources have the keys: the red ring, else a quiet one.
    readonly property bool keyed: view.scope === "sources" && !view.editing

    MouseArea {
      anchors.fill: parent
      onClicked: view.point(function() { view.turn("sources") }, false)
    }

    Rectangle {
      anchors.right: parent.right
      width: 1
      height: parent.height
      visible: view.wide
      color: view.theme.borderSubtle
    }

    Text {
      id: sourcesProblem
      textFormat: Text.PlainText
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.margins: view.theme.px(16)
      visible: text !== ""
      wrapMode: Text.Wrap
      text: { var p = Model.problem(view.src, view.configPath); return p ? p.title + ". " + p.detail : "" }
      color: view.theme.urgent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(13)
    }

    ListView {
      id: sourceList
      anchors.top: sourcesProblem.visible ? sourcesProblem.bottom : parent.top
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: view.theme.px(10)
      anchors.rightMargin: view.theme.px(10)
      clip: true
      model: view.sourceRows
      currentIndex: view.sourceCursor
      highlightFollowsCurrentItem: false
      onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
      footer: Item { height: view.theme.px(10) }

      // A click on a row: Enter's command, but the source that shows on the right
      // stays as it is, and the row stays where it is. The rows are new after an
      // open, so the list starts from the top and only guesses where contentY was.
      function pick(index) {
        view.point(function() {
          const top = itemAtIndex(index).y - contentY, s = view.sourceRows[index]
          settle.restart()
          if (view.stageShown && view.listing && view.listing.source.id === s.id) {
            view.turn("source")
            view.sourceCursor = Browse.rowIndex(view.sourceRows, s.id)
          } else {
            view.turn("sources")
            view.sourceCursor = index
            view.press("sources.open")
          }
          const now = s.lastUsed ? 0 : view.sourceCursor
          positionViewAtIndex(now, ListView.Beginning)
          contentY = Math.max(originY, Math.min(originY + contentHeight - height, itemAtIndex(now).y - top))
          positionViewAtIndex(now, ListView.Contain)
        }, false)
      }

      delegate: Column {
        id: row
        required property var modelData
        required property int index
        readonly property bool current: index === view.sourceCursor
        readonly property bool open: view.listing !== null && view.listing.source.id === modelData.id && !modelData.lastUsed
        function point() {
          view.turn("sources")
          view.sourceCursor = index
        }
        width: sourceList.width

        // Mihon's group headers: Last used, Pinned, then each language.
        Text {
          textFormat: Text.PlainText
          visible: row.modelData.header !== ""
          x: view.theme.px(10)
          topPadding: view.theme.px(14)
          bottomPadding: view.theme.px(6)
          text: row.modelData.header
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(11)
          font.weight: Font.DemiBold
          font.capitalization: Font.AllUppercase
          font.letterSpacing: 0.6
        }

        Rectangle {
          width: parent.width
          height: view.theme.px(44)
          radius: view.theme.px(8)
          color: row.open ? view.theme.accentWash : over.hovered ? view.theme.elevated : "transparent"
          border.width: row.current ? 2 : 0
          border.color: side.keyed ? view.theme.accent : view.theme.cursorIdle

          HoverHandler { id: over }

          MouseArea {
            anchors.fill: parent
            onClicked: sourceList.pick(row.index)
            // The first press opened it, and Last used may have moved the rows.
            onDoubleClicked: function() {}
          }

          WidgetPanel.SourceTile {
            id: sourceIcon
            x: view.theme.px(10)
            anchors.verticalCenter: parent.verticalCenter
            theme: view.theme
            config: view.config
            url: row.modelData.icon
            name: row.modelData.name
          }

          Column {
            anchors.left: sourceIcon.right
            anchors.leftMargin: view.theme.px(10)
            anchors.right: pin.left
            anchors.verticalCenter: parent.verticalCenter

            Text {
              textFormat: Text.PlainText
              width: parent.width
              elide: Text.ElideRight
              text: row.modelData.name
              color: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              font.weight: Font.DemiBold
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              elide: Text.ElideRight
              text: [Browse.languageName(row.modelData.lang).toUpperCase()].concat(row.modelData.configurable ? ["Configurable"] : [], row.modelData.warning === "NSFW" ? ["18+"] : []).join(" · ")
              color: view.theme.textMuted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(11)
            }
          }

          // A pin moves the row: the second press of a double click stops here, or
          // it would open the row that took its place. The handler makes it stop.
          MouseArea {
            anchors.fill: pin
            onDoubleClicked: function() {}
          }

          IconButton {
            id: pin
            anchors.right: parent.right
            anchors.rightMargin: view.theme.px(6)
            anchors.verticalCenter: parent.verticalCenter
            width: view.theme.px(28)
            height: width
            theme: view.theme
            visible: row.modelData.pinned || over.hovered || row.current && side.keyed
            hoverFill: view.theme.activeFill
            holdOff: pinned.running
            tip: row.modelData.pinned ? "Unpin the source" : "Pin the source"
            command: "sources.pin"
            onRun: function(id) {
              pinned.restart()
              view.press(id, row.point)
            }

            Shape {
              anchors.centerIn: parent
              width: 24
              height: 24
              scale: view.theme.px(15) / 24
              preferredRendererType: Shape.CurveRenderer

              ShapePath {
                strokeColor: row.modelData.pinned ? view.theme.accent : view.theme.textMuted
                strokeWidth: 1.85
                fillColor: row.modelData.pinned ? view.theme.accent : "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: "M12 16v5M8 3h8M9 3v6l-3 4v3h12v-3l-3-4V3" }
              }
            }
          }
        }
      }
    }

    Timer {
      id: pinned
      interval: Application.styleHints.mouseDoubleClickInterval
    }

    Text {
      textFormat: Text.PlainText
      anchors.centerIn: sourceList
      width: Math.min(implicitWidth, sourceList.width)
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      // The local source is always listed (#374), so a new install still needs the way to extensions.
      readonly property bool noExtension: !view.src.sources.some(function(s) { return s.id !== Browse.LOCAL_SOURCE })
      visible: (view.sourceRows.length === 0 || noExtension) && Model.problem(view.src, view.configPath) === null
      text: view.src.state !== "ok" ? "Loading sources" : noExtension ? "No source yet. Press tab, then install an extension." : "No source in the languages shown. Press l to pick them."
      color: view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(13)
    }
  }

  Text {
    textFormat: Text.PlainText
    anchors.centerIn: gridLoader
    visible: view.stageShown && view.listing === null && view.src.state === "ok"
    text: "Choose a source"
    color: view.theme.textMuted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(15)
  }

  Loader {
    id: gridLoader
    anchors.fill: parent
    anchors.topMargin: view.headHeight
    anchors.leftMargin: view.wide ? view.sideWidth : 0
    visible: view.stageShown && view.listing !== null
    active: view.listing !== null || status === Loader.Ready
    sourceComponent: SourceGrid {
      theme: view.theme
      config: view.config
      listing: view.listing
      pinned: view.listing !== null && Browse.pinned(view.prefs).indexOf(view.listing.source.id) !== -1
      items: view.gridItems
      display: view.prefs.sourceDisplay
      hideInLibrary: view.prefs.hideInLibrary === "on"
      savedCount: view.savedList.length
      cursor: view.gridCursor
      keyed: view.scope === "source" && !view.editing
      alone: !view.wide
      editing: view.editing === "source"
      saving: view.saving
      webviewBusy: view.webviewSource !== null
      notice: view.listing ? Browse.notice(view.listing, view.configPath, view.localFolder, view.gridItems) : null
      onKey: function(event) { view.key(event) }
      onCommand: function(id) { view.press(id, function() { view.turn("source") }) }
      onNearEnd: view.autoMore()
      onMore: if (view.live && !view.confirming) view.userMore()
      onChosen: function(key, value) {
        view.point(function() {
          view.turn("source")
          view.autoPages = 0
          store.set([{ key: key, value: value }])
        }, false)
      }
      onPicked: function(index, twice) { view.point(function() { view.turn("source"); view.moveGrid(index - view.gridCursor) }, twice) }
    }
  }

  // In one pane the grid takes the place of the row a click opened: the second
  // press of a double click must not reach a cover.
  MouseArea {
    anchors.fill: gridLoader
    visible: settle.running && !view.sideShown
    onDoubleClicked: function() {}
  }

  Timer {
    id: settle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  Timer {
    interval: 1000
    repeat: true
    running: view.global !== null && view.global.groups.some(function(g) { return g.state === "loading" })
    onTriggered: view.expireGlobal()
  }

  Loader {
    id: globalLoader
    anchors.fill: parent
    anchors.topMargin: view.headHeight
    active: view.screen === "global" || view.screen === "feed"
    sourceComponent: GlobalSearchView {
      screen: view.screen
      theme: view.theme
      config: view.config
      search: feed ? view.global : view.globalShown
      cursor: view.globalCursor
      editing: view.editing === "global"
      configPath: view.configPath
      pinnedOnly: view.globalPinnedOnly
      onlyResults: view.globalOnlyResults
      confirming: view.feedConfirm
      empty: feed ? (view.global ? (view.global.groups.length ? "" : "The feed is empty. Press a on a source or a saved search to add a row.") : view.src.state === "ok" || view.src.state === "loading" ? "Loading" : view.src.message || view.src.state) : view.global ? GlobalSearch.empty(view.global, view.globalShown, view.globalPinnedOnly) : ""
      onCommand: function(id, row) { view.press(id, row < 0 ? null : function() { view.globalCursor = { row: row, col: 0 } }) }
      onPicked: function(row, col, twice) { view.point(function() { view.globalCursor = { row: row, col: Math.max(0, col) } }, twice) }
    }
  }

  // Under an open panel: no click, hover or wheel reaches the screen below,
  // where a double click's Enter would act on the panel.
  MouseArea {
    anchors.fill: parent
    visible: view.panel !== null || view.languagesOpen || view.savedOpen
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  component Side: WidgetPanel {
    theme: view.theme
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.press(id) }
  }

  component Drawer: Loader {
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    anchors.margins: view.theme.px(12)
    anchors.topMargin: view.headHeight + view.theme.px(12)
    width: Math.min(parent.width - view.theme.px(24), view.theme.px(380))
  }

  Drawer {
    active: view.savedOpen
    sourceComponent: Side {
      title: "Saved searches" + (view.listing ? " of " + view.listing.source.name : "")
      rows: Browse.savedRows(view.savedList)
      cursor: view.savedCursor
      problem: view.savedList.length ? "" : "No saved search here. Press s on a search to save it."
      closeCommand: "source.savedClose"
      tools: [{ id: "feed.addSaved", icon: "plus", tip: "Add to the feed" }, { id: "source.savedDelete", icon: "trash", tip: "Delete" }]
      question: view.savedConfirm && view.savedList[view.savedCursor] ? "Delete \u201c" + view.savedList[view.savedCursor].name + "\u201d?" : ""
      answers: [{ id: "source.savedYes", icon: "trash", text: "Delete", danger: true }, { id: "source.savedNo", text: "Keep" }]
      onPicked: function(index, twice) { view.point(function() { view.savedCursor = index }, twice) }
      onTool: function(index, id) { view.press(id, function() { view.savedCursor = index }) }
    }
  }

  Drawer {
    active: view.languagesOpen
    sourceComponent: Side {
      title: "Languages and sources"
      rows: view.languageRows
      cursor: view.languagesCursor
      problem: view.languageRows.length ? "" : "No source yet. Press tab, then install an extension."
      closeCommand: "sources.languagesClose"
      // One click chooses. The rows sort again, so a double click's second
      // press would choose the row that took its place.
      onPicked: function(index, twice) { if (!twice) view.press("sources.languagesChoose", function() { view.languagesCursor = index }) }
    }
  }

  Drawer {
    id: panelLoader
    active: view.panel !== null
    sourceComponent: Side {
      readonly property bool filters: view.panel !== null && view.panel.kind === "filters"
      title: !view.panel ? "" : filters ? "Filter " + view.panel.source.name : view.panel.source.name + " settings"
      rows: view.panelRows
      cursor: view.panel ? view.panel.cursor : 0
      editing: view.editing === "panel"
      editLabel: view.editing === "panel" && view.panelEditPath ? (view.panelRows.filter(function(r) { return r.option === -1 && r.path.join("/") === view.panelEditPath.join("/") }).map(function(r) { return r.label })[0] || "") : ""
      problem: {
        if (!view.panel) return ""
        if (view.panel.state === "loading") return "Loading"
        var p = Model.problem(view.panel, view.configPath)
        if (p) return p.title + ". " + p.detail
        if (view.panel.error) return "Not saved: " + view.panel.error
        return view.panel.state === "ok" && view.panelRows.length === 0 ? (filters ? "This source has no filters." : "This source has no settings.") : ""
      }
      failed: view.panel !== null && (view.panel.error !== "" || ["loading", "ok"].indexOf(view.panel.state) === -1)
      closeCommand: filters ? "panel.closeFilters" : "panel.closeSettings"
      actions: filters && view.panel.state === "ok" ? [{ id: "panel.apply", text: "Apply filters", primary: true }, { id: "panel.reset", text: "Reset" }] : []
      onPicked: function(index) { view.press("panel.choose", function() { view.panel = Widgets.reducePanel(view.panel, { type: "move", delta: index - view.panel.cursor }) }) }
    }
  }
}
