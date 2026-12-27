pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Library.js" as Library
import "Menus.js" as Menus
import "Search.js" as Search
import "Model.js" as Model
import "Prefs.js" as Prefs
import "Session.js" as Session
import "Downloads.js" as Downloads
import "Browse.js" as Browse
import "Updates.js" as Updates
import "NextChapters.js" as NextChapters
import "Trackers.js" as Trackers

// The Library view: the category switcher with the search field and a note
// of the search, filters and sort in use, then the shown category as a cover
// grid in its style and size or a list (Library.PREFS) with its cursor, or a notice
// in its place, and the sort, filter and display panel or the change
// categories panel over it. The view owns its state (Library.initial()),
// its prefs and its lists, and sends its own changes to the server.
// Main.qml passes the library in, forwards the "library." commands and
// categories.back to run(), and handles read, openManga, downloadMenu,
// check, quit, mark, downloads and edited.
Item {
  id: view

  required property Theme theme
  property var config: null
  // Set by Main.qml: config and connection are miharchy-core's.
  property string configPath: ""
  // Model.reduce()'s connection: the library manga and categories.
  property var connection: Model.initial()
  property bool downloadedOnly: false
  // The download queue's items, for a downloads delete.
  property var queue: []
  // The categories screen's hint, shown while that screen is.
  property string categoriesHint: ""
  property var library: Library.initial()

  // Typed copies of the fields the lists read: an int or a string signals
  // only a real change.
  readonly property int cursor: library.cursor
  // shown reads these two, and onShownChanged writes library, so they are
  // no bindings on library: reduce() sets them after each write. A binding
  // would still be updating when the "shown" event writes library.
  property int category: -1
  readonly property string screen: library.screen
  property string query: ""
  readonly property bool optionsOpen: library.options
  readonly property int optionsCursor: library.optionsCursor
  readonly property var selected: library.selected
  readonly property string armed: library.armed
  readonly property var pickIds: library.pickIds
  readonly property bool picking: pickIds.length > 0
  readonly property int pickCursor: library.pickCursor
  readonly property string note: library.note
  readonly property string error: library.error

  // The sort and filters, as server meta holds them. Downloaded only forces
  // the Downloaded filter on, as in Mihon.
  // The logged-in trackers ride along for the tracker filter and sort.
  readonly property var prefs: Object.assign({ loggedInTrackers: trackers }, Prefs.force(store.values, "libraryFilterDownloaded", "include", downloadedOnly))
  // Library.loggedInTrackers(): read at start, on a reload and as F opens,
  // so a login in Settings shows.
  property var trackers: []
  onConfigChanged: loadTrackers()
  // Model.switcher(); one entry means no categories, so it hides.
  // The hidden categories (Library.hiddenIds()) leave the tabs, and manga
  // only in them leave every tab, until showHidden brings them back for
  // this session.
  property bool showHidden: false
  readonly property var hiddenIds: Library.hiddenIds(prefs)
  readonly property var staleHidden: connection.state === "ok" ? Library.pruneHidden(prefs, connection.categories) : null
  onStaleHiddenChanged: if (staleHidden) store.set([staleHidden])
  readonly property var visibleLibrary: Library.unhidden(connection, prefs, showHidden)
  // Filtered and sorted once; the search then only leaves manga out, so
  // typing never sorts again.
  readonly property var ordered: Library.apply(visibleLibrary.manga, prefs, "")
  readonly property var found: query.trim() ? matches(query) : ordered
  readonly property var switcher: Library.tabs(visibleLibrary, found, prefs.libraryGroup)
  readonly property int switcherIndex: Model.switcherIndex(switcher, category)
  readonly property var shown: switcher[switcherIndex]
  readonly property int shownId: shown ? shown.id : Model.ALL
  // A category's sort saved this session, by id, over connection's until
  // a library load brings it back (Library.pendingSorts()).
  property var sortSaves: ({})
  onConnectionChanged: if (connection.state === "ok") {
    sortSaves = Library.pendingSorts(sortSaves, connection.categoryMeta)
    if (searching) warm()
  }
  // prefs with the shown tab's own sort while sorts are per category.
  // Only a category has a sort of its own: by source or status, the library's.
  readonly property var tabbed: shownId < Model.ALL ? prefs : Library.tabPrefs(prefs, shownId, sortSaves[shownId] || connection.categoryMeta[shownId])
  // switcher and switcherIndex update one after the other.
  // shown.manga is already sorted by prefs (Library.apply): only a tab with its own sort sorts again.
  readonly property var manga: !shown ? [] : tabbed === prefs ? shown.manga : Library.sorted(shown.manga, tabbed)
  // The selection, or the cursor's manga with none, as on Updates.
  readonly property var targets: Updates.chosen(manga, selected, cursor)
  readonly property var targetIds: targets.map(function(m) { return m.id })
  readonly property string armedText: armed === "remove" ? "x again to remove, d with downloads" : "X again to delete downloads"
  // The change categories panel's rows, shown while picking.
  readonly property var pickRows: Library.categoryRows(connection.categories, connection.manga.filter(function(m) { return view.pickIds.indexOf(m.id) !== -1 }))
  // Model.notice(): null for the grid, otherwise { title, detail }.
  readonly property var notice: Model.notice(connection, configPath, shown, Library.narrowed(prefs, query))
  // A search no manga of the library matches offers every source (Mihon's
  // global search entry).
  readonly property bool noHits: query.trim() !== "" && connection.state === "ok" && textsReady && found.length === 0
  // What only the search reads (Library.textsPayload()), fetched when a
  // search opens: textsFor is the library it was fetched for.
  property var texts: ({})
  property var textsFor: null
  property bool textsBusy: false
  // Edits of what texts holds (staleTexts()), and how many the last fetch saw.
  property int textsEdits: 0
  property int textsFetched: 0
  readonly property bool textsReady: textsFor === connection.manga && textsFetched === textsEdits
  // Search.build()'s index of connection.manga and texts, built at the first
  // search and kept until either changes.
  readonly property var indexed: ({ manga: null, texts: null, index: null })
  readonly property bool searching: editing || query !== ""
  // The category tabs show unless Settings hides them and no search runs.
  readonly property bool tabbedShown: switcher.length > 1 && Library.tabsShown(prefs, query)
  // The saved category is applied once, and never over the user's own pick.
  property bool categoryRestored: false
  // Whether the search field is open.
  property bool editing: false
  readonly property string summary: Library.summary(tabbed, editing ? "" : query)
  readonly property var optionRows: optionsOpen ? Library.rows(tabbed) : []
  readonly property alias searchField: field

  readonly property bool listed: prefs.libraryDisplay === "list"
  // How far j and k move the cursor: GridView's own column count.
  readonly property int columns: Library.columns(prefs, grid.width, theme.fontSize)
  // The grid style (Library.GRID_STYLES): where the title shows.
  readonly property string gridStyle: prefs.libraryGridStyle

  readonly property string scope: Library.scope(library)
  readonly property string hint: Library.hint(library, { categoriesHint: categoriesHint, targets: targets.length, prefs: prefs, tabs: switcher.length > 1, hidden: hiddenIds.length > 0, showHidden: showHidden, pane: paneMode, noHits: noHits })

  // Pane.mode of the window: the pane's key shows in the hint.
  property string paneMode: "none"
  // Main.qml asks for hover while the pane follows the pointer (the
  // paneFollowsHover experiment). hovered: the manga under the pointer;
  // hoverId: the one it rested on for 250 ms, or -1.
  property bool hoverTracked: false
  property int hovered: -1
  property int hoverId: -1
  // A click on a cover: the pane gives the keys back.
  signal poked()
  // A right click on a manga: the context menu opens at x, y (window
  // coordinates). Main.qml sets menuOpen while it shows.
  signal menuRequested(real x, real y)
  property bool menuOpen: false
  // Main.qml shows the sort and filter panel in the pane's column while the
  // pane is there (Pane.panelMode); this view then shows no popup.
  property bool optionsDocked: false

  signal key(var event)
  signal editEnded()
  // R and U: Main.qml's one mark path, which Updates shares.
  signal mark(var chapters, string action, var mangaIds)
  // A download route's reply, which carries the queue.
  signal downloads(var reply)
  // A change reached the server: Main.qml fetches the library again.
  signal edited()
  // Space: the reader opens on chapterId, not as a peek.
  signal read(var manga, var chapters, int chapterId)
  // Enter: the manga detail opens on the cursor's manga.
  signal openManga(int mangaId)
  // d: the next chapters menu opens on NextChapters.librarySet().
  signal downloadMenu(var set)
  // u: a check for new chapters of categories (null for all); Main.qml
  // calls done(started) with whether it began, a bool.
  signal check(var categories, var done)
  // M: the batch migration opens on Library.migrationList().
  signal migrate(var list)
  // Enter or a click on the offer under a search with no match.
  signal searchSources(string query)
  // Esc with no selection and no search.
  signal quit()

  // The shown category as onShownChanged last saw it.
  property var was: null
  onShownChanged: {
    reduce({ type: "shown", was: was, shown: shown })
    was = shown
  }
  // Once the rows changed too: the cursor follows its manga in the same
  // turn as the rows change, in either order.
  onCursorChanged: {
    hoverId = -1
    Qt.callLater(show)
  }
  onHoverTrackedChanged: if (!hoverTracked) hoverGone()
  onListedChanged: { show(); clearHover() }
  // A resize or a cover size change moves the cursor's row.
  onColumnsChanged: Qt.callLater(show)

  PrefStore {
    id: store
    config: view.config
    table: Library.PREFS
    onFailed: function(reply) { view.report(reply) }
    onLoaded: {
      if (view.categoryRestored) return
      view.categoryRestored = true
      var id = Number(values.libraryCategory)
      view.reduce({ type: "tab", id: Number.isFinite(id) ? id : Model.ALL })
    }
  }

  // The ordered manga the query finds.
  function matches(text) {
    return Library.searched(ordered, text, searchIndex())
  }

  function searchIndex() {
    var manga = connection.manga, extra = texts
    if (indexed.manga !== manga || indexed.texts !== extra) {
      indexed.manga = manga
      indexed.texts = extra
      indexed.index = Search.build(manga, extra)
      Qt.callLater(filler.start)
    }
    return indexed.index
  }

  // The search index, a few ms of it at a time, between frames.
  Timer {
    id: filler
    interval: 1
    repeat: true
    onTriggered: if (!view.indexed.index || Search.advance(view.indexed.index, 4)) stop()
  }

  function fetchTexts() {
    if (!config || textsBusy || textsReady || connection.state !== "ok") return
    var manga = connection.manga, edits = textsEdits
    textsBusy = true
    send(Library.textsPayload(), function(reply) {
      view.textsBusy = false
      // A refused fetch leaves the search without descriptions and notes.
      if (reply.state === "ok") view.texts = Library.texts(reply.data)
      else view.report(reply)
      view.textsFetched = edits
      view.textsFor = manga
      if (view.searching) view.warm()
    })
  }

  // The texts and the index before the first key of a search, one build:
  // the index waits for the texts.
  function warm() {
    if (textsReady) searchIndex()
    else fetchTexts()
  }

  // The detail changed a description, notes or an update estimate: an open
  // search fetches them now, else the next one does.
  function staleTexts() {
    textsEdits++
    if (searching) fetchTexts()
  }

  // A tab the user picked: shown, and kept for the next window.
  function showCategory(event) {
    reduce(event)
    categoryRestored = true
    store.remember(Library.LAST_CATEGORY, String(library.category))
  }

  RowModel {
    id: rows
    items: view.manga
  }

  // No write when nothing changed: at start, hint's first evaluation brings
  // shown in, and a write of library then would land mid-update.
  function reduce(event) {
    var next = Library.reduce(library, event)
    if (next === library) return
    library = next
    category = library.category
    query = library.query
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  function report(reply) {
    if (reply.state !== "ok") fail(reply.message || Model.problem(reply, configPath).title)
  }

  // x and X ask once; the same key again acts.
  function arm(kind, action) {
    var acts = Library.acts(library, kind)
    reduce({ type: "arm", kind: kind, ready: targets.length > 0 && !!config })
    if (acts) act(action)
  }

  // Mihon's library selection actions, on the targets: "read" and "unread"
  // mark every chapter, "delete" takes the downloads off the disk, "remove"
  // takes the manga out of the library, and "removeDeleting" does both, as
  // Mihon's remove dialog with both boxes ticked. The selection ends, as in
  // Mihon.
  function act(action) {
    var ids = targetIds
    reduce({ type: "deselect" })
    if (!ids.length || !config) return
    var remove = function() {
      view.send(Library.removePayload(ids), function(reply) {
        view.report(reply)
        view.edited()
      })
    }
    if (action === "remove") return remove()
    send(Library.chaptersPayload(ids), function(reply) {
      if (reply.state !== "ok") return view.report(reply)
      var chapters = Browse.toChapters(Library.chapterNodes(reply.data))
      if (action === "read" || action === "unread") return view.mark(chapters, action, ids)
      var payload = Downloads.removePayload(chapters, view.queue)
      if (action === "removeDeleting") {
        if (!payload) return remove()
        // The manga leave only once their downloads are gone.
        return view.send(payload, function(done) {
          view.downloads(done)
          if (done.state === "ok") remove()
          else view.report(done)
        })
      }
      if (!payload) {
        view.reduce({ type: "note", text: "No chapter is downloaded." })
        return
      }
      view.send(payload, function(done) {
        view.report(done)
        view.downloads(done)
        view.edited()
      })
    })
  }

  function fail(message) {
    reduce({ type: "error", message: message })
  }

  // Every key, from Main.qml's key path, before its command runs.
  function keyed(id) {
    reduce({ type: "key", id: id })
  }

  // Library.save()'s answer: a category's sort shows at once and goes to
  // its meta, the rest to the store.
  function saveOption(saved) {
    if (saved.prefs) store.set(saved.prefs)
    if (!saved.meta) return
    var id = shownId
    var next = Object.assign({}, sortSaves)
    next[id] = saved.meta
    sortSaves = next
    // A refused save shows the stored sort again.
    send(saved.payload, function(reply) {
      if (reply.state === "ok") return view.edited()
      view.report(reply)
      if (view.sortSaves[id] !== saved.meta) return
      var left = Object.assign({}, view.sortSaves)
      delete left[id]
      view.sortSaves = left
    })
  }

  // The categories screen's h: the category hides or shows in the Library.
  function toggleHidden(id) {
    store.set([Library.toggleHidden(prefs, id)])
  }

  function reload() {
    store.load()
    loadTrackers()
  }

  // A list that did not change keeps the rows, so the panel cursor stays.
  function loadTrackers() {
    if (!config) return
    send(Trackers.listPayload(), function(reply) {
      if (reply.state !== "ok") return
      var next = Library.loggedInTrackers(reply.data)
      if (JSON.stringify(next) !== JSON.stringify(view.trackers)) view.trackers = next
    })
  }

  // A click on a panel row moves its cursor; a double click then sends Enter.
  function pointOption(index, twice) {
    reduce({ type: "optionsPoint", index: index })
    if (twice) key(Commands.enter())
  }

  // A toolbar click: the command as its key would run it, the pane's keys
  // back on the grid first, as a click on a cover does.
  function clicked(id) {
    poked()
    keyed(id)
    run(id)
  }

  // The Filter and Sort controls: F opens the panel, the cursor on the
  // first row of that kind.
  function openOptions(kind) {
    clicked("library.options")
    reduce({ type: "optionsPoint", index: Library.firstRow(tabbed, kind) })
  }

  // Mihon's continue reading: the reader opens on the manga's next unread
  // chapter, by its own chapter filters and sort, without the manga detail.
  function continueReading(m) {
    if (!m.unread) return reduce({ type: "note", text: "Every chapter of " + m.title + " is read." })
    var cfg = config
    var d = Browse.detail(m.id, false)
    send(Browse.detailPayload(d), function(reply) {
      d = Browse.reduceDetail(d, { type: "reply", reply: reply, config: cfg })
      if (!d.manga) return view.fail(Browse.notice(d, view.configPath).title)
      view.send(Prefs.loadPayload(Library.CHAPTER_PREFS, m.id), function(saved) {
        var next = Library.continueChapter(d.chapters, Library.chapterPrefs(saved.state === "ok" ? saved.data : {}, view.downloadedOnly))
        if (next) view.read(d.manga, d.chapters, next.id)
        else view.reduce({ type: "note", text: "No next chapter of " + m.title + " passes its chapter filters." })
      })
    })
  }

  function show() {
    if (listed) list.positionViewAtIndex(cursor, ListView.Contain)
    else grid.positionViewAtIndex(cursor, GridView.Contain)
  }

  // A cover click moves the cursor as h, j, k and l do; a double click then
  // sends Enter. Not while the search field types. A click moves the
  // targets, so it disarms x and X as a key does. With Ctrl it toggles the
  // manga as v does, with Shift it selects the range as V does, from the
  // last selected manga or the old cursor; the cursor goes there either way.
  function point(index, twice, modifiers) {
    if (editing) return
    poked()
    if (modifiers & Qt.ShiftModifier && manga[index]) reduce({ type: "range", manga: manga, cursor: index, anchor: cursor })
    else if (modifiers & Qt.ControlModifier && manga[index]) reduce({ type: "select", id: manga[index].id })
    reduce({ type: "point", index: index })
    if (twice && !(modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) key(Commands.enter())
  }

  // A right click on a manga puts the cursor there and opens the menu at the
  // pointer. Outside the selection, the selection ends first, so the menu's
  // actions take this manga alone (Menus.clears).
  function context(index, x, y) {
    if (editing || !manga[index]) return
    poked()
    if (Menus.clears(selected, manga[index].id)) reduce({ type: "deselect" })
    reduce({ type: "point", index: index })
    menuRequested(x, y)
  }

  // Menus.items()' ctx for the cursor's manga, or null with none.
  function menuContext() {
    var m = manga[cursor]
    if (!m) return null
    return { config: !!config, unread: m.unread, chosen: selected.indexOf(m.id) !== -1, count: selected.length }
  }

  // Where the keyboard's menu opens: the cursor's cell, in window coordinates.
  function cursorCorner() {
    var item = (listed ? list : grid).itemAtIndex(cursor)
    var fs = theme.fontSize
    return item ? item.mapToItem(null, fs, fs) : view.mapToItem(null, fs * 2, fs * 4)
  }

  Timer {
    id: dwell
    interval: 250
    onTriggered: view.hoverId = view.hovered
  }

  // The pointer is over a manga, still or moving: hoverId follows after it rests.
  function hover(id) {
    if (!hoverTracked) return
    hovered = id
    dwell.restart()
  }

  function hoverGone() {
    dwell.stop()
    hovered = -1
    hoverId = -1
  }

  function openSearch() {
    editing = true
    warm()
    field.text = query
    field.forceActiveFocus()
  }

  function closeSearch() {
    editing = false
    editEnded()
  }

  // The "library." commands and categories.back; false for the rest,
  // library.reload among them, which Main.qml runs.
  function run(id) {
    switch (id) {
      case "library.left":
      case "library.right":
      case "library.up":
      case "library.down":
        reduce({ type: "move", by: Library.step(id, columns), count: manga.length })
        break
      case "library.nextCategory":
      case "library.previousCategory":
        showCategory({ type: "switch", by: id === "library.nextCategory" ? 1 : -1, switcher: switcher })
        break
      case "library.categories":
        reduce({ type: "screen", screen: "categories" })
        break
      case "categories.back":
        reduce({ type: "screen", screen: "grid" })
        break
      case "library.search":
        openSearch()
        break
      case "library.commit":
        closeSearch()
        if (noHits) searchSources(query.trim())
        break
      case "library.cancel":
        reduce({ type: "query", query: "" })
        closeSearch()
        break
      // Esc clears the selection, then the search; with neither, the window quits.
      case "library.clearSearch":
        if (Library.escapes(library)) reduce({ type: "escape" })
        else quit()
        break
      case "library.continue":
        if (manga[cursor] && config) continueReading(manga[cursor])
        break
      case "library.open":
        if (manga[cursor]) openManga(manga[cursor].id)
        else if (noHits) searchSources(query.trim())
        break
      case "library.download":
        if (manga.length && config) downloadMenu(NextChapters.librarySet(shown, selected))
        reduce({ type: "deselect" })
        break
      // All is the whole library, which skips excluded categories.
      case "library.update":
        if (!config) break
        if (shown.id < Model.ALL) {
          reduce({ type: "note", text: "Update from All or a category: g changes the grouping." })
          break
        }
        var all = shown.id === Model.ALL, name = shown.name
        check(all ? null : [shown.id], function(started) {
          view.reduce({ type: "note", text: started ? "Checking " + (all ? "the library" : name) + " for new chapters. Updates shows the progress." : "A check for new chapters is already running." })
        })
        break
      case "library.options":
        reduce({ type: "options", open: true })
        loadTrackers()
        break
      case "library.optionsClose":
        reduce({ type: "options", open: false })
        break
      case "library.optionsUp":
      case "library.optionsDown":
        reduce({ type: "optionsMove", by: id === "library.optionsUp" ? -1 : 1, count: optionRows.length })
        break
      case "library.showHidden":
        showHidden = !showHidden
        reduce({ type: "note", text: showHidden ? "Showing the hidden categories." : "Hiding the hidden categories." })
        break
      case "library.display":
        store.set([Library.toggleDisplay(prefs)])
        break
      case "library.group":
        store.set([Library.cycleGroup(prefs)])
        showCategory({ type: "tab", id: Model.ALL })
        break
      // The rows change with the trackers, so the cursor may be past them.
      case "library.optionsChoose":
        if (optionRows[optionsCursor]) saveOption(Library.save(shownId < Model.ALL ? Object.assign({}, tabbed, { libraryPerCategorySort: "off" }) : tabbed, optionRows[optionsCursor], shownId))
        break
      case "library.optionsLess":
      case "library.optionsMore":
        const step = optionRows[optionsCursor] ? Library.stepColumns(optionRows[optionsCursor], prefs, id === "library.optionsMore" ? 1 : -1) : null
        if (step) store.set([step])
        break
      // A manga of the shown tab, as searched and filtered.
      case "library.random":
        const lucky = Library.randomPick(manga, Math.random())
        if (lucky) openManga(lucky.id)
        else reduce({ type: "note", text: "No manga in this tab to pick from." })
        break
      case "library.disarm":
        break
      case "library.select":
        if (manga[cursor]) reduce({ type: "select", id: manga[cursor].id })
        break
      case "library.rangeSelect":
        reduce({ type: "range", manga: manga, cursor: cursor })
        break
      case "library.migrate":
        const list = config ? Library.migrationList(manga, selected) : []
        if (list.length) migrate(list)
        else reduce({ type: "note", text: "Nothing selected. v selects a manga, V a range, then M migrates them." })
        break
      case "library.selectAll":
        reduce({ type: "selectAll", manga: manga })
        break
      case "library.invert":
        reduce({ type: "invert", manga: manga })
        break
      case "library.setCategories":
        reduce({ type: "pickOpen", ids: targetIds, hasCategories: connection.categories.length > 0 })
        break
      case "library.pickUp":
      case "library.pickDown":
        reduce({ type: "pickMove", by: id === "library.pickUp" ? -1 : 1, count: pickRows.length })
        break
      case "library.remove":
        arm("remove", "remove")
        break
      case "library.removeWithDownloads":
        act("removeDeleting")
        break
      case "library.deleteDownloads":
        arm("delete", "delete")
        break
      case "library.markRead":
      case "library.markUnread":
        act(id === "library.markRead" ? "read" : "unread")
        break
      case "library.pickToggle":
        var pick = pickRows[pickCursor]
        if (pick) send(Library.categoryPayload(pick, pickIds), function(reply) {
          view.report(reply)
          view.edited()
        })
        break
      case "library.pickClose":
        reduce({ type: "pickClose" })
        break
      default:
        return false
    }
    return true
  }

  // The toolbar's row (GLOSSARY.md): the category tabs and the summary on
  // the left, the search, Filter and Sort controls on the right, or the
  // selection bar in their place. The tabs and the summary elide rather
  // than reach the controls.
  readonly property bool toolbarShown: connection.manga.length > 0
  // Under 700 px the controls shrink to their keys.
  readonly property bool compact: paneMode === "none"
  // The keys as keys.json binds them now.
  readonly property string searchKey: Commands.hintText("/", visible ? "library" : "")
  readonly property string filterKey: Commands.hintText("F", visible ? "library" : "")
  readonly property string randomKey: Commands.hintText("z", visible ? "library" : "")
  // With the tabs hidden, the summary names the shown category first.
  readonly property string header: (switcher.length > 1 && !tabbedShown && shown ? shown.name + "   " : "") + summary
  readonly property var labels: names.visible ? (tabbedShown ? switcher.map(function(e) { return Library.tabLabel(e, prefs, query) }) : []).concat([header]) : []
  readonly property var fits: names.visible ? Library.fitWidths(labels.map(function(t) { return Math.ceil(tabFont.advanceWidth(t)) + 1 }), theme.fontSize * 1.5, width - names.x - theme.fontSize * 2 - controls.width - theme.fontSize * 1.5) : []

  FontMetrics {
    id: tabFont
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.fontSmall
  }

  component Control: Text {
    id: control
    signal activated()
    textFormat: Text.PlainText
    anchors.bottom: parent.bottom
    color: pointer.containsMouse ? view.theme.foreground : view.theme.muted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.fontSmall

    MouseArea {
      id: pointer
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: control.activated()
    }
  }

  Row {
    id: names
    x: view.theme.fontSize * 2.5
    height: visible ? view.theme.fontSize * 2.5 : 0
    spacing: view.theme.fontSize * 1.5
    visible: view.switcher.length > 1 || view.editing || view.summary !== "" || view.toolbarShown

    Repeater {
      // The count, not the tabs: each tab holds its manga, and a view converts its whole model (about 100 ms of
      // the start-up at 5000 manga).
      model: view.tabbedShown ? view.switcher.length : 0

      Text {
        id: tabName
        textFormat: Text.PlainText
        required property int index
        readonly property var tab: view.switcher[index] || null
        anchors.bottom: parent.bottom
        width: view.fits[index] || 0
        visible: width > 0
        elide: Text.ElideRight
        text: tab ? Library.tabLabel(tab, view.prefs, view.query) : ""
        color: index === view.switcherIndex ? view.theme.foreground : view.theme.muted
        font.underline: index === view.switcherIndex
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall

        MouseArea {
          anchors.fill: parent
          onClicked: view.showCategory({ type: "tab", id: view.switcher[tabName.index].id })
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      anchors.bottom: parent.bottom
      width: view.fits[view.fits.length - 1] || 0
      visible: width > 0
      elide: Text.ElideRight
      text: view.header
      color: view.theme.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }
  }

  Row {
    id: controls
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.rightMargin: view.theme.fontSize * 2
    height: names.height
    spacing: view.theme.fontSize * 1.5
    visible: view.toolbarShown

    SelectionBar {
      theme: view.theme
      count: view.selected.length
      compact: view.compact
      maxWidth: view.width - view.theme.fontSize * 4
      onKey: function(event) { view.key(event) }
    }

    // The existing search: the field takes the label's place while it edits.
    Item {
      width: view.editing ? Math.min(view.theme.fontSize * 20, view.width / 2) : searchLabel.implicitWidth
      height: parent.height
      visible: view.editing || view.selected.length === 0

      Control {
        id: searchLabel
        visible: !view.editing
        text: view.compact ? view.searchKey : view.searchKey + " search"
        onActivated: view.clicked("library.search")
      }

      Row {
        anchors.bottom: parent.bottom
        width: parent.width
        visible: view.editing

        Text {
          id: slash
          textFormat: Text.PlainText
          text: "/"
          color: view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }

        TextInput {
          id: field
          width: parent.width - slash.width
          clip: true
          color: view.theme.foreground
          selectionColor: view.theme.selected
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
          onTextChanged: if (view.editing) view.reduce({ type: "query", query: text })
          Keys.onPressed: function(event) { view.key(event) }
        }
      }
    }

    Control {
      visible: view.selected.length === 0
      text: view.compact ? view.filterKey : "Filter" + (Library.filterCount(view.prefs) ? " (" + Library.filterCount(view.prefs) + ")" : "") + "  " + view.filterKey
      onActivated: view.openOptions("filter")
    }

    // Not while the search field is open: it needs the room, and the key types.
    Control {
      visible: view.selected.length === 0 && !view.editing
      text: view.compact ? view.randomKey : "Random  " + view.randomKey
      onActivated: view.clicked("library.random")
    }

    Control {
      visible: view.selected.length === 0 && !view.compact
      text: "Sort: " + Library.sortLabel(view.tabbed) + "  " + view.filterKey
      onActivated: view.openOptions("sort")
    }
  }

  // The pointer left the covers: the pane goes back to the cursor's manga.
  HoverHandler {
    enabled: view.hoverTracked
    onHoveredChanged: if (!hovered) view.hoverGone()
  }

  // Single shared Continue overlay state for whichever grid cover the pointer
  // is over, avoiding per-delegate HoverHandler + Rectangle + Text + MouseArea.
  property Item hoveredCell: null
  property int hoveredCellIndex: -1
  property var hoveredCellManga: null
  property bool cellMouseInside: false
  onVisibleChanged: if (!visible) clearHover()
  onMangaChanged: clearHover()

  function clearHover() {
    cellMouseInside = false
    hoveredCell = null
    hoveredCellIndex = -1
    hoveredCellManga = null
  }

  function cellEntered(cellItem, idx, itemData) {
    cellMouseInside = true
    hoveredCell = cellItem
    hoveredCellIndex = idx
    hoveredCellManga = itemData
  }

  function cellExited(cellItem) {
    if (hoveredCell !== cellItem) return
    cellMouseInside = false
    Qt.callLater(function() {
      if (!view.cellMouseInside && !continueMouse.containsMouse && view.hoveredCell === cellItem) view.clearHover()
    })
  }

  GridView {
    id: grid
    anchors.top: names.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    anchors.topMargin: names.visible ? view.theme.fontSize : view.theme.fontSize * 2
    visible: view.notice === null && !view.listed
    clip: true
    model: view.listed ? [] : rows
    cellWidth: Library.cellWidth(view.prefs, view.theme.fontSize, width)
    cellHeight: Library.cellHeight(view.prefs, view.theme.fontSize, width)
    onMovingChanged: if (moving) view.clearHover()
    onContentYChanged: if (view.hoveredCell) view.clearHover()

    // Hovering a cover offers Continue on its foot, over the title,
    // for a manga with an unread chapter (continueReading's own test).
    Rectangle {
      id: continueOverlay
      parent: grid.contentItem
      z: 10
      readonly property Item host: view.hoveredCell
      readonly property var itemData: view.hoveredCellManga
      readonly property real coverW: host ? host.width - view.theme.fontSize : 0
      readonly property real coverH: coverW * 1.5
      x: host ? host.x + view.theme.fontSize / 2 + 2 : 0
      width: Math.max(0, coverW - 4)
      height: continueLabel.implicitHeight + view.theme.fontSize * 0.6
      y: host ? host.y + coverH - height - 2 : 0
      visible: host !== null && itemData !== null && !view.menuOpen && itemData.unread > 0 && !!view.config
      color: Qt.alpha(view.theme.background, 0.8)

      Text {
        id: continueLabel
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: "Continue"
        color: view.theme.accent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      MouseArea {
        id: continueMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onExited: Qt.callLater(function() { if (!view.cellMouseInside && !continueMouse.containsMouse) view.clearHover() })
        onClicked: {
          if (!continueOverlay.itemData) return
          view.point(view.hoveredCellIndex, false, 0)
          view.continueReading(continueOverlay.itemData)
        }
      }
    }

    delegate: Item {
      id: cell
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool chosen: view.selected.indexOf(modelData.id) !== -1
      readonly property bool armed: view.armed !== "" && view.targetIds.indexOf(modelData.id) !== -1
      width: grid.cellWidth
      height: grid.cellHeight

      Rectangle {
        anchors.fill: parent
        visible: cell.chosen
        color: view.theme.selected
      }

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: function(mouse) {
          if (mouse.button !== Qt.RightButton) return
          const pt = mapToItem(null, mouse.x, mouse.y)
          view.context(cell.index, pt.x, pt.y)
        }
        onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(cell.index, false, mouse.modifiers) }
        onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(cell.index, true, mouse.modifiers) }
        onEntered: view.cellEntered(cell, cell.index, cell.modelData)
        onExited: view.cellExited(cell)
        onPositionChanged: if (view.hoverTracked) view.hover(cell.modelData.id)
      }

      Cover {
        id: coverBox
        x: view.theme.fontSize / 2
        width: cell.width - view.theme.fontSize
        height: width * 1.5
        theme: view.theme
        config: view.config
        source: cell.modelData.cover
        file: cell.modelData.coverFile || ""
        title: cell.modelData.title
        current: cell.current
        readonly property var badges: Library.badges(cell.modelData, view.prefs)
        badge: badges.unread
        downloads: badges.downloads
        lang: badges.lang

        // Compact: the title over the cover's foot. Cover only: just the
        // armed note there.
        Rectangle {
          readonly property bool armedOnly: view.gridStyle === "covers"
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: coverBox.border.width
          height: overlay.implicitHeight + view.theme.fontSize * 0.6
          visible: view.gridStyle === "compact" || armedOnly && cell.armed
          color: Qt.alpha(view.theme.background, 0.8)

          Text {
            id: overlay
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: view.theme.fontSize * 0.3
            text: cell.armed ? view.armedText : cell.modelData.title
            color: cell.armed ? view.theme.urgent : cell.current || cell.chosen ? view.theme.accent : view.theme.foreground
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
            elide: Text.ElideRight
            maximumLineCount: 2
            wrapMode: Text.Wrap
          }
        }
      }

      Text {
        textFormat: Text.PlainText
        visible: view.gridStyle === "comfortable"
        anchors.top: coverBox.bottom
        anchors.topMargin: view.theme.fontSize / 2
        anchors.left: coverBox.left
        anchors.right: coverBox.right
        text: cell.armed ? view.armedText : cell.modelData.title
        color: cell.armed ? view.theme.urgent : cell.current || cell.chosen ? view.theme.accent : view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
        elide: Text.ElideRight
        maximumLineCount: 2
        wrapMode: Text.Wrap
      }
    }
  }

  // Mihon's list: a small cover, the title with its source under it, and
  // the unread count.
  ListView {
    id: list
    anchors.fill: grid
    visible: view.notice === null && view.listed
    clip: true
    model: view.listed ? rows : []

    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool chosen: view.selected.indexOf(modelData.id) !== -1
      readonly property bool armed: view.armed !== "" && view.targetIds.indexOf(modelData.id) !== -1
      width: list.width
      height: view.theme.fontSize * 4
      color: current || chosen ? view.theme.selected : "transparent"

      MouseArea {
        anchors.fill: parent
        hoverEnabled: view.hoverTracked
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: function(mouse) {
          if (mouse.button !== Qt.RightButton) return
          const pt = mapToItem(null, mouse.x, mouse.y)
          view.context(row.index, pt.x, pt.y)
        }
        onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(row.index, false, mouse.modifiers) }
        onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(row.index, true, mouse.modifiers) }
        onPositionChanged: view.hover(row.modelData.id)
      }

      Rectangle {
        visible: row.chosen
        width: view.theme.fontSize * 0.25
        height: parent.height
        color: view.theme.accent
      }

      Cover {
        id: rowCover
        x: view.theme.fontSize * 0.5
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height - view.theme.fontSize * 0.6
        width: height / 1.5
        theme: view.theme
        config: view.config
        source: row.modelData.cover
        file: row.modelData.coverFile || ""
        title: row.modelData.title
      }

      Column {
        anchors.left: rowCover.right
        anchors.leftMargin: view.theme.fontSize
        anchors.right: unread.left
        anchors.rightMargin: view.theme.fontSize
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: row.modelData.title
          color: row.current ? view.theme.selectedText : view.theme.foreground
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSize
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: row.armed ? view.armedText : row.modelData.source
          color: row.armed ? view.theme.urgent : row.current ? view.theme.selectedText : view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }
      }

      Text {
        id: unread
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: view.theme.fontSize * 0.5
        anchors.verticalCenter: parent.verticalCenter
        readonly property var badges: Library.badges(row.modelData, view.prefs)
        text: [badges.lang, badges.downloads ? badges.downloads + " downloaded" : "", badges.unread ? badges.unread + " unread" : ""].filter(function(t) { return t }).join("   ")
        color: row.current ? view.theme.selectedText : view.theme.accent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }
    }
  }

  Column {
    anchors.centerIn: parent
    width: Math.min(parent.width - view.theme.fontSize * 4, view.theme.fontSize * 50)
    spacing: view.theme.fontSize
    visible: view.notice !== null

    Text {
      textFormat: Text.PlainText
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: view.notice ? view.notice.title : ""
      color: view.theme.foreground
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontHeading
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: view.notice ? view.notice.detail : ""
      color: view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSize
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      visible: view.noHits
      text: "Search every source for “" + view.query.trim() + "”  ›  enter"
      color: view.theme.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSize

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          view.poked()
          view.closeSearch()
          view.searchSources(view.query.trim())
        }
      }
    }
  }

  // Under the open panel: a click outside it never reaches a cover, where a
  // double click's Enter would change the option under the panel's cursor.
  MouseArea {
    anchors.fill: parent
    visible: view.optionsOpen || view.picking
  }

  // Mihon's change category dialog: [x] every chosen manga is in the
  // category, [-] some are, [ ] none is.
  Rectangle {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: view.theme.fontSize * 22
    height: picks.implicitHeight + view.theme.fontSize * 2
    visible: view.picking
    color: view.theme.background
    border.width: 1
    border.color: view.theme.muted

    Column {
      id: picks
      x: view.theme.fontSize
      y: view.theme.fontSize
      width: parent.width - view.theme.fontSize * 2

      Text {
        textFormat: Text.PlainText
        text: "Categories"
        color: view.theme.muted
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      Repeater {
        model: view.pickRows

        Text {
          id: pick
          textFormat: Text.PlainText
          required property var modelData
          required property int index
          width: picks.width
          elide: Text.ElideRight
          text: ({ all: "[x] ", some: "[-] ", none: "[ ] " })[modelData.state] + modelData.name
          color: index === view.pickCursor ? view.theme.accent : modelData.state === "none" ? view.theme.muted : view.theme.foreground
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSize

          MouseArea {
            anchors.fill: parent
            onClicked: view.reduce({ type: "pickPoint", index: pick.index })
            onDoubleClicked: {
              view.reduce({ type: "pickPoint", index: pick.index })
              view.key(Commands.enter())
            }
          }
        }
      }
    }
  }

  // The sort, filter and display panel scrolls once its rows pass the
  // window's height. Docked, Main.qml shows it in the pane's column instead.
  Loader {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: view.theme.fontSize * 22
    active: view.visible && view.optionsOpen && !view.optionsDocked
    sourceComponent: Rectangle {
      width: view.theme.fontSize * 22
      height: Math.min(popup.contentHeight + view.theme.fontSize * 2, view.height - view.theme.fontSize * 4)
      color: view.theme.background
      border.width: 1
      border.color: view.theme.muted

      LibraryOptions {
        id: popup
        anchors.fill: parent
        anchors.margins: view.theme.fontSize
        theme: view.theme
        rows: view.optionRows
        cursor: view.optionsCursor
        onPointed: function(index) { view.pointOption(index, false) }
        onChosen: function(index) { view.pointOption(index, true) }
      }
    }
  }
}
