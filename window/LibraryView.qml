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
import "UpNext.js" as UpNext

// The Library view: the toolbar (GLOSSARY.md) or the selection bar, a line
// for the search, filters and sort in use, the Up next row, which scrolls with
// what is under it, then the shown category as a cover
// grid in its style and size or a list (Library.PREFS) with its cursor, or a
// notice in its place, and the sort, filter and display panel or the change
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
    Qt.callLater(loadUpNext)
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
  onQueryChanged: if (field.text !== query) field.text = query
  readonly property string summary: Library.summary(tabbed, editing ? "" : query)
  readonly property var optionRows: optionsOpen ? Library.rows(tabbed) : []
  readonly property alias searchField: field

  readonly property bool listed: prefs.libraryDisplay === "list"
  // GridView's own column count, in list mode too: cells that changed size with the display would put the
  // cursor's row out of view on the way back.
  readonly property int gridColumns: Library.columns(Object.assign({}, prefs, { libraryDisplay: "grid" }), grid.width, theme.fontSize)
  // How far j and k move the cursor.
  readonly property int columns: listed ? 1 : gridColumns
  // The cover size sets the count, and the cells then share the whole width.
  readonly property var cellPrefs: Object.assign({}, prefs, { libraryColumns: String(gridColumns) })
  // The grid style (Library.GRID_STYLES): where the title shows.
  readonly property string gridStyle: prefs.libraryGridStyle

  // Up next (UpNext.load), asked again with each library load, so the start-up
  // path asks after the first rows and the row's items come with its reply.
  property var upNextList: []
  property int upNextSeq: 0
  readonly property var upNextCards: UpNext.cards(upNextList, visibleLibrary.manga)
  // How many cards share the width.
  readonly property int upNextSlots: width < theme.px(560) ? 1 : compact ? 2 : 3
  readonly property int upNextCount: Math.min(upNextSlots, upNextCards.length)
  readonly property bool upNextWanted: upNextCount > 0 && !searching && notice === null
  // upNextWanted, once the lists took it: at the top they stay there.
  property bool upNextShown: false
  // The card with the cursor, or -1. A selection and a confirm are the covers'.
  readonly property int upNextCursor: upNextShown && !barShown ? Math.min(library.upNext, upNextCount - 1) : -1
  readonly property int upNextId: upNextCursor === -1 ? -1 : upNextCards[upNextCursor].id
  onUpNextWantedChanged: {
    const items = listed ? list : grid
    const top = items.atYBeginning
    upNextShown = upNextWanted
    if (top) items.positionViewAtBeginning()
  }
  onUpNextCursorChanged: {
    hoverId = -1
    Qt.callLater(show)
  }
  onDownloadedOnlyChanged: loadUpNext()

  function loadUpNext() {
    if (!config || connection.state !== "ok") return
    const seq = ++upNextSeq
    UpNext.load(function(payload, done) { view.send(payload, done) }, downloadedOnly, function(reply) {
      if (seq !== view.upNextSeq || reply.state !== "ok") return
      const next = reply.data || []
      if (JSON.stringify(next) === JSON.stringify(view.upNextList)) return
      // Reading moves a manga to the head: the cursor goes with its card.
      const on = view.upNextId
      view.upNextList = next
      const at = view.upNextCards.findIndex(function(c) { return c.id === on })
      if (on !== -1 && at !== -1) view.reduce({ type: "upNext", index: Math.min(at, view.upNextCount - 1) })
    })
  }

  // The ring's color: quiet while the pane or the Up next row has the cursor.
  readonly property color cursorColor: paneFocused || upNextCursor !== -1 ? theme.cursorIdle : theme.accent

  readonly property string scope: Library.scope(library)
  // The scope a key runs in now: the window's, which the tracker question or
  // the pane can hold. A click's command goes by it (Commands.press).
  property string keyScope: scope
  readonly property string hint: Library.hint(library, { categoriesHint: categoriesHint, targets: targets.length, prefs: prefs, tabs: switcher.length > 1, hidden: hiddenIds.length > 0, showHidden: showHidden, pane: paneMode, noHits: noHits, upNext: upNextCursor !== -1 })

  // Pane.mode of the window: the pane's key shows in the hint.
  property string paneMode: "none"
  property bool paneShown: false
  // The pane has the keys: the cursor's ring goes quiet.
  property bool paneFocused: false
  // The manga the pane shows, and its next chapter's number; -1 for none.
  property int paneManga: -1
  property real paneChapter: -1
  // Whether nothing covers the view, so the pointer may act on what it is over.
  property bool uncovered: true
  // The item that holds the tooltips, so the view does not clip them.
  property Item tipLayer: null
  // Main.qml asks for hover while the pane follows the pointer (the
  // paneFollowsHover experiment). hovered: the manga under the pointer;
  // hoverId: the one it rested on for 250 ms, or -1.
  property bool hoverTracked: false
  property int hovered: -1
  property int hoverId: -1
  // Another field edits, the pane's notes say: the search takes no focus from it.
  property bool blocked: false
  // The pane took the keys, so x is its own now: a waiting confirm ends, as a key ends it.
  onPaneFocusedChanged: if (paneFocused && armed !== "") keyed(null)
  // A click on a cover: the pane gives the keys back.
  signal poked()
  // A right click on a manga: the context menu opens at x, y (window
  // coordinates). Main.qml sets menuOpen while it shows.
  signal menuRequested(real x, real y)
  property bool menuOpen: false
  // A click on a "…" or on "More": the menu kind (Menus.js) opens at x, y.
  signal toolMenuRequested(string kind, var context, real x, real y)
  // A click on a control whose command has no key here (runFromPointer).
  signal command(string id)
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
    cursorBanner.cursorMoved()
    Qt.callLater(show)
  }
  onHoverTrackedChanged: if (!hoverTracked) hoverGone()
  onListedChanged: {
    hoverCell = null
    Qt.callLater(function() {
      view.show()
      // The list or grid that takes over starts under its Up next row.
      if (view.upNextShown && view.cursor < view.columns) (view.listed ? list : grid).positionViewAtBeginning()
    })
  }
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

  // A click on a panel row moves its cursor, before the row's own command.
  function pointOption(index) {
    ready()
    reduce({ type: "optionsPoint", index: index })
  }

  // Before a click on a control runs its command: the search closes and keeps
  // its query, and the keys come back from the pane, so the command's key
  // means what it means here.
  function ready() {
    if (blocked) return
    if (editing) closeSearch()
    poked()
  }

  // Mihon's continue reading: the reader opens on the manga's next unread
  // chapter, by its own chapter filters and sort, without the manga detail.
  // chapterId: the chapter an Up next card names, opened while the manga has it.
  function continueReading(m, chapterId) {
    if (chapterId === undefined && !m.unread) return reduce({ type: "note", text: "Every chapter of " + m.title + " is read." })
    var cfg = config
    var d = Browse.detail(m.id, false)
    send(Browse.detailPayload(d), function(reply) {
      d = Browse.reduceDetail(d, { type: "reply", reply: reply, config: cfg })
      if (!d.manga) return view.fail(Browse.notice(d, view.configPath).title)
      if (d.chapters.some(function(c) { return c.id === chapterId })) return view.read(d.manga, d.chapters, chapterId)
      view.send(Prefs.loadPayload(Library.CHAPTER_PREFS, m.id), function(saved) {
        var next = Library.continueChapter(d.chapters, Library.chapterPrefs(saved.state === "ok" ? saved.data : {}, view.downloadedOnly))
        if (next) view.read(d.manga, d.chapters, next.id)
        else view.reduce({ type: "note", text: "No next chapter of " + m.title + " passes its chapter filters." })
      })
    })
  }

  function show() {
    const items = listed ? list : grid
    if (upNextCursor !== -1) return items.positionViewAtBeginning()
    const was = items.contentY
    if (listed) list.positionViewAtIndex(cursor, ListView.Contain)
    else grid.positionViewAtIndex(cursor, GridView.Contain)
    // Back up at the first covers, the Up next row over them shows too.
    if (upNextShown && items.contentY < was && cursor < columns && items.headerItem.height + (listed ? theme.px(48) : grid.cellHeight) <= items.height) items.positionViewAtBeginning()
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
    if (!m || upNextCursor !== -1) return null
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

  // The cell or the row under the pointer, and the cursor's cell. One hover
  // handler and one set of controls serve them all: whatever a delegate holds
  // counts once per manga.
  property var hoverCell: null
  property var cursorCell: null
  readonly property bool pointable: uncovered && notice === null && !optionsOpen && !picking
  onPointableChanged: if (!pointable) hoverCell = null
  onVisibleChanged: if (!visible) hoverCell = null

  function pointerAt(x, y) {
    const items = listed ? list : grid
    const at = items.mapFromItem(view, x, y)
    const over = at.x >= 0 && at.y >= 0 && at.x < items.width && at.y < items.height
    hoverCell = pointable && over ? items.itemAt(at.x + items.contentX, at.y + items.contentY) : null
    if (hoverCell) hover(hoverCell.modelData.id)
    else hoverGone()
  }

  HoverHandler {
    enabled: view.uncovered
    onPointChanged: if (hovered) view.pointerAt(point.position.x, point.position.y)
    // The pointer left the covers: the pane goes back to the cursor's manga.
    onHoveredChanged: if (!hovered) {
      view.hoverCell = null
      view.hoverGone()
    }
  }

  function openSearch() {
    editing = true
    warm()
    field.text = query
    field.forceActiveFocus()
  }

  function closeSearch() {
    editing = false
    // The field can stay in view, and would keep the focus of its scope.
    field.focus = false
    editEnded()
  }

  // The "library." commands, a tab the "More" menu names, and categories.back; false for the rest,
  // library.reload among them, which Main.qml runs.
  function run(id) {
    if (id.indexOf("library.tab:") === 0) {
      showCategory({ type: "tab", id: Number(id.slice(12)) })
      return true
    }
    if (upNextCursor !== -1 && Library.ON_COVER.indexOf(id) !== -1) {
      reduce({ type: "note", text: "That key is for the covers. j goes back to them." })
      return true
    }
    switch (id) {
      case "library.left":
      case "library.right":
      case "library.up":
      case "library.down":
        const card = upNextCursor
        reduce({ type: "upNext", index: UpNext.step(id, card, barShown || !upNextShown ? 0 : upNextCount, cursor, columns) })
        if (card === -1 && upNextCursor === -1) reduce({ type: "move", by: Library.step(id, columns), count: manga.length })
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
        if (upNextCursor !== -1) continueReading(upNextCards[upNextCursor], upNextCards[upNextCursor].chapterId)
        else if (manga[cursor] && config) continueReading(manga[cursor])
        break
      case "library.open":
        if (upNextCursor !== -1) openManga(upNextCards[upNextCursor].id)
        else if (manga[cursor]) openManga(manga[cursor].id)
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

  readonly property int pad: theme.px(paneMode === "docked" ? 24 : 16)
  // The toolbar (GLOSSARY.md): the category chips on the left, the controls on
  // the right, or the selection bar in their place.
  readonly property bool toolbarShown: connection.manga.length > 0 || connection.state === "ok"
  // Too narrow for words: the search is an icon until it opens, and Filter has no label.
  readonly property bool compact: paneMode !== "docked" || width < theme.px(850)
  readonly property bool fieldShown: !compact || editing || query !== ""
  readonly property bool barShown: selected.length > 0 || armed !== ""
  // Whether a cover offers its next chapter: not while a click there means the selection or the confirm.
  readonly property bool resumable: !!config && !menuOpen && !barShown
  // With the tabs hidden, the line under the toolbar names the shown category first.
  readonly property string header: switcher.length > 1 && !tabbedShown && shown ? shown.name : ""

  // A toolbar control: its command runs as its key does, back in the grid.
  component Tool: IconButton {
    theme: view.theme
    scope: view.keyScope
    tipLayer: view.tipLayer
    restFill: theme.surface
    restBorder: theme.borderSubtle
    onClicked: view.ready()
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.command(id) }
  }

  component LabeledTool: Button {
    theme: view.theme
    scope: view.keyScope
    tipLayer: view.tipLayer
    width: text === "" ? height : implicitWidth - theme.px(4)
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.command(id) }
  }

  Item {
    id: toolbar
    width: parent.width
    height: view.toolbarShown ? view.theme.px(62) : view.pad - view.theme.fontSize / 2
    visible: view.toolbarShown

    Row {
      id: chips
      x: view.pad
      y: view.theme.px(17)
      spacing: view.theme.px(6)
      visible: !view.barShown

      property int made: 0
      readonly property var widths: {
        const all = []
        for (let i = 0; made >= 0 && i < tabs.count; i++) all.push(tabs.itemAt(i) ? tabs.itemAt(i).implicitWidth : 0)
        return all
      }
      readonly property var fold: Library.foldTabs(widths, view.switcherIndex, controls.x - x - view.theme.px(12), spacing, moreTabs.implicitWidth)

      Repeater {
        id: tabs
        // The count, not the tabs: each tab holds its manga, and a view converts its whole model (about 100 ms of
        // the start-up at 5000 manga).
        model: view.tabbedShown ? view.switcher.length : 0
        onItemAdded: chips.made++
        onItemRemoved: chips.made++

        Chip {
          id: tabChip
          required property int index
          readonly property var tab: view.switcher[index] || null
          theme: view.theme
          kind: "category"
          visible: chips.fold.shown[index] === true
          text: tab ? tab.name : ""
          // As Library.tabLabel(): with the setting on, or while a search runs.
          count: tab && Library.tabLabel(tab, view.prefs, view.query) !== tab.name ? tab.manga.length : -1
          selected: index === view.switcherIndex
          onClicked: {
            view.ready()
            view.showCategory({ type: "tab", id: view.switcher[tabChip.index].id })
          }
        }
      }

      Chip {
        id: moreTabs
        theme: view.theme
        kind: "category"
        text: "More"
        visible: chips.fold.more
        // Too narrow for the shown category's chip: this one stands for it.
        selected: chips.fold.more && !chips.fold.shown[view.switcherIndex]
        onClicked: {
          view.ready()
          const hidden = view.switcher.filter(function(_, i) { return !chips.fold.shown[i] })
          const at = mapToItem(null, 0, height + 4)
          view.toolMenuRequested("tabs", { tabs: hidden.map(function(t) { return { id: t.id, label: Library.tabLabel(t, view.prefs, view.query) } }) }, at.x, at.y)
        }
      }
    }

    Row {
      id: controls
      anchors.right: parent.right
      anchors.rightMargin: view.pad
      y: view.theme.px(16)
      spacing: view.theme.px(6)
      visible: !view.barShown
      // While it types, the search in a narrow toolbar takes the room of the other icons.
      // A kept search does too when they would reach "More". full: the field, Filter, the icons and the gaps.
      readonly property real full: view.theme.px(172 + 6 + 6 + 40 * (view.paneMode === "none" ? 4 : 5) + 12) + filterTool.width + (view.tabbedShown ? moreTabs.implicitWidth : 0)
      readonly property bool roomy: !view.compact || !view.editing && (!view.fieldShown || full <= view.width - view.pad * 2)

      Tool {
        visible: !view.fieldShown
        icon: "search"
        tip: "Search the library"
        command: "library.search"
      }

      Field {
        visible: view.fieldShown
        width: view.theme.px(172)
        theme: view.theme
        input: field
        icon: "search"
        placeholder: "Search library"
        disabled: view.blocked
        clearCommand: "library.clearSearch"
        scope: view.keyScope
        tipLayer: view.tipLayer
        onKey: function(event) { view.key(event) }
        // No key of its own under the tracker question, where runFromPointer waits for the field: Esc is the field's.
        onRun: function(id) {
          if (view.editing) view.key(Commands.escape())
          else view.command(id)
        }

        TextInput {
          id: field
          anchors.fill: parent
          verticalAlignment: TextInput.AlignVCenter
          color: view.theme.textPrimary
          selectionColor: view.theme.accentWash
          selectedTextColor: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          onTextChanged: if (view.editing) view.reduce({ type: "query", query: text })
          // A click in the field opens the search, as its key does.
          onActiveFocusChanged: if (activeFocus && !view.editing) {
            view.poked()
            view.command("library.search")
          }
          Keys.onPressed: function(event) { view.key(event) }
        }

        Keycap {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          text: !view.editing && view.query === "" && view.visible ? Menus.keyOf("library.search") : ""
        }
      }

      LabeledTool {
        id: filterTool
        icon: "filter"
        text: [view.compact ? "" : "Filter", Library.filterCount(view.prefs) || ""].join(" ").trim()
        tip: "Sort and filter"
        selected: view.optionsOpen
        command: view.optionsOpen ? "library.optionsClose" : "library.options"
        onClicked: {
          view.ready()
          view.reduce({ type: "optionsPoint", index: Library.firstRow(view.tabbed, "filter") })
        }
      }

      LabeledTool {
        visible: !view.compact
        text: Library.sortLabel(view.tabbed)
        tip: "Sort"
        command: "library.options"
        onClicked: {
          view.ready()
          view.reduce({ type: "optionsPoint", index: Library.firstRow(view.tabbed, "sort") })
        }
      }

      Tool { visible: controls.roomy; icon: "random"; tip: "Open a random manga"; command: "library.random" }
      Tool { visible: controls.roomy; icon: "reload"; tip: "Reload the library"; command: "library.reload" }
      Tool { visible: controls.roomy; icon: view.listed ? "grid" : "list"; tip: view.listed ? "Show the cover grid" : "Show the list"; command: "library.display" }

      Tool {
        icon: "more"
        tip: "More"
        onClicked: {
          const at = mapToItem(null, 0, height + 4)
          view.toolMenuRequested("library", { config: !!view.config, hidden: view.hiddenIds.length > 0, showHidden: view.showHidden }, at.x, at.y)
        }
      }

      Tool {
        visible: view.paneMode !== "none"
        icon: "pane"
        tip: view.paneShown ? "Hide the pane" : "Show the pane"
        selected: view.paneShown
        // p opens the drawer only; docked, i is the key.
        command: view.paneMode === "drawer" ? "library.paneDrawer" : "library.paneToggle"
      }
    }

    Loader {
      active: view.barShown
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: view.pad
      anchors.rightMargin: view.pad
      y: view.theme.px(13)
      height: view.theme.px(40)
      sourceComponent: SelectionBar {
        theme: view.theme
        count: view.selected.length
        armed: view.armed
        targets: view.targets.length
        scope: view.keyScope
        tipLayer: view.tipLayer
        onKey: function(event) {
          view.poked()
          view.key(event)
        }
        // A click while the pane asks to remove its manga is that question's cancel (runFromPointer).
        onRun: function(id) {
          if (view.keyScope !== "manga-remove") view.ready()
          view.command(id)
        }
        onMore: function(x, y) {
          view.ready()
          view.toolMenuRequested("selection", { config: !!view.config }, x, y)
        }
      }
    }
  }

  // The shown category when its chip is hidden, and what narrows it.
  Row {
    id: headerRow
    anchors.top: toolbar.bottom
    x: view.pad
    height: visible ? view.theme.px(28) : 0
    spacing: view.theme.px(10)
    visible: view.toolbarShown && (view.header !== "" || view.summary !== "")

    Text {
      id: headerName
      textFormat: Text.PlainText
      visible: text !== ""
      width: Math.min(implicitWidth, view.width / 2)
      elide: Text.ElideRight
      text: view.header
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(15)
      font.weight: Font.DemiBold
    }

    Text {
      textFormat: Text.PlainText
      y: view.theme.px(2)
      width: view.width - view.pad * 2 - (headerName.visible ? headerName.width + parent.spacing : 0)
      elide: Text.ElideRight
      text: view.summary
      color: view.theme.textSecondary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
      font.weight: Font.Medium
    }
  }

  Component {
    id: upNextHeader

    UpNextRow {
      width: ListView.view ? ListView.view.width : GridView.view ? GridView.view.width : 0
      height: implicitHeight
      inset: view.listed ? 0 : theme.fontSize / 2
      theme: view.theme
      config: view.config
      cards: view.upNextCards
      slots: view.upNextSlots
      cursor: view.upNextCursor
      cursorColor: view.paneFocused ? theme.cursorIdle : theme.accent
      disabled: view.barShown
      scope: view.keyScope
      tipLayer: view.tipLayer
      onPicked: function(index) {
        view.ready()
        view.reduce({ type: "upNext", index: index })
      }
      // The pane's notes keep their text: Enter is theirs while they edit.
      onKey: function(event) { if (!view.blocked) view.key(event) }
      onRun: function(id) { view.command(id) }
    }
  }

  // One of the two resume banners, on the cell it is given. Its tail reaches
  // into the gap to the next cover.
  component CellBanner: ResumeBanner {
    property var cell: null
    readonly property bool on: cell !== null && cell.modelData.unread > 0 && view.resumable
    z: 10
    visible: on
    x: cell ? cell.x + theme.fontSize / 2 : 0
    y: cell ? cell.y + theme.fontSize / 2 + cell.coverHeight - height - theme.px(12) : 0
    width: cell ? cell.coverWidth + theme.px(8) : 0
    height: implicitHeight
    theme: view.theme
    scope: view.keyScope
    tipLayer: view.tipLayer
    chapter: cell && view.paneShown && cell.modelData.id === view.paneManga ? view.paneChapter : -1
    // The cursor goes to the manga, then its key reads on.
    onClicked: {
      view.ready()
      view.point(cell.index, false, 0)
    }
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.command(id) }
  }

  // A control over the hovered cover.
  component CellTool: IconButton {
    theme: view.theme
    width: theme.px(26)
    height: width
    radius: theme.px(6)
    scope: view.keyScope
    tipLayer: view.tipLayer
    restFill: theme.elevated
    restBorder: theme.borderStrong
    hoverFill: theme.activeFill
    onClicked: {
      view.ready()
      if (view.hoverCell) view.point(view.hoverCell.index, false, 0)
    }
  }

  // Clips for the grid, wider than it: the last column's banner passes its edge.
  Item {
    id: gridBox
    anchors.top: headerRow.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    clip: true

    GridView {
      id: grid
      anchors.fill: parent
      // Half the gap between two covers lies in the cell.
      anchors.leftMargin: view.pad - view.theme.fontSize / 2
      anchors.rightMargin: anchors.leftMargin
      visible: view.notice === null && !view.listed
      model: view.listed ? [] : rows
      header: view.upNextShown && !view.listed ? upNextHeader : null
      cellWidth: Library.cellWidth(view.cellPrefs, view.theme.fontSize, width)
      cellHeight: Library.cellHeight(view.cellPrefs, view.theme.fontSize, width)
      onContentYChanged: if (view.hoverCell) view.hoverCell = null

      CellBanner {
        id: cursorBanner
        parent: grid.contentItem
        cell: view.upNextCursor === -1 && view.cursorCell && view.cursorCell.current ? view.cursorCell : null
      }

      CellBanner {
        parent: grid.contentItem
        cell: !view.listed && view.hoverCell !== cursorBanner.cell ? view.hoverCell : null
        onCellChanged: if (cell) fade.restart()
        NumberAnimation on opacity { id: fade; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
      }

      // The hovered cover's outline, its check box and its "…".
      Item {
        parent: grid.contentItem
        z: 11
        visible: !view.listed && view.hoverCell !== null && !view.menuOpen
        x: view.hoverCell ? view.hoverCell.x + view.theme.fontSize / 2 : 0
        y: view.hoverCell ? view.hoverCell.y + view.theme.fontSize / 2 : 0
        width: visible ? view.hoverCell.coverWidth : 0
        height: visible ? view.hoverCell.coverHeight : 0

        Rectangle {
          anchors.fill: parent
          color: "transparent"
          radius: view.theme.px(8)
          border.width: 1
          border.color: view.theme.borderStrong
        }

        Column {
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: view.theme.px(8)
          spacing: view.theme.px(4)

          CellTool {
            readonly property bool chosen: view.hoverCell !== null && view.hoverCell.chosen === true
            icon: chosen ? "check" : ""
            tip: chosen ? "Deselect" : "Select"
            command: "library.select"
            onKey: function(event) { view.key(event) }
            onRun: function(id) { view.command(id) }
            restFill: chosen ? theme.accentFill : theme.elevated
            hoverFill: chosen ? theme.accentFillHover : theme.activeFill
            pressFill: chosen ? theme.accentFillPressed : theme.activeFill
            ink: chosen ? theme.accentOn : theme.textPrimary
          }

          CellTool {
            icon: "more"
            tip: "More"
            command: "library.menu"
            // Its menu opens at the button, not at the cover's corner, and takes this cover alone (context).
            onKey: open()
            onRun: open()
            function open() {
              const at = mapToItem(null, 0, height + 4)
              view.context(view.cursor, at.x, at.y)
            }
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
        readonly property real coverWidth: width - view.theme.fontSize
        readonly property real coverHeight: coverWidth * 1.5
        width: grid.cellWidth
        height: grid.cellHeight
        onCurrentChanged: if (current) view.cursorCell = cell
        Component.onCompleted: if (current) view.cursorCell = cell

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: function(mouse) {
            if (mouse.button !== Qt.RightButton) return
            const pt = mapToItem(null, mouse.x, mouse.y)
            view.context(cell.index, pt.x, pt.y)
          }
          onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(cell.index, false, mouse.modifiers) }
          onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(cell.index, true, mouse.modifiers) }
        }

        Cover {
          id: coverBox
          x: view.theme.fontSize / 2
          y: view.theme.fontSize / 2
          width: cell.coverWidth
          height: cell.coverHeight
          theme: view.theme
          config: view.config
          source: cell.modelData.cover
          file: cell.modelData.coverFile || ""
          title: cell.modelData.title
          card: true
          current: cell.current
          selected: cell.chosen
          cursorColor: view.cursorColor
          // In steps, so a pane or a window that changes the width does not decode every cover again.
          decodeWidth: Math.ceil(cell.coverWidth / 16) * 16
          readonly property var badges: Library.badges(cell.modelData, view.prefs)
          badge: badges.unread
          downloads: badges.downloads
          lang: badges.lang

          // Compact: the title over the cover's foot. Cover only: just the
          // armed note there.
          Loader {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            active: view.gridStyle === "compact" || view.gridStyle === "covers" && cell.armed
            sourceComponent: Rectangle {
              height: overlay.implicitHeight + view.theme.px(12)
              color: Qt.alpha(view.theme.canvas, 0.8)

              Text {
                id: overlay
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: view.theme.px(8)
                text: cell.armed ? view.armedText : cell.modelData.title
                color: cell.armed ? view.theme.urgent : view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.Wrap
              }
            }
          }
        }

        Text {
          id: cellTitle
          textFormat: Text.PlainText
          visible: view.gridStyle === "comfortable"
          anchors.top: coverBox.bottom
          anchors.topMargin: view.theme.px(8)
          anchors.left: coverBox.left
          anchors.right: coverBox.right
          text: visible ? cell.armed ? view.armedText : cell.modelData.title : ""
          color: cell.armed ? view.theme.urgent : view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.Medium
          elide: Text.ElideRight
          maximumLineCount: 2
          wrapMode: Text.Wrap
        }

        // The second line, when the title leaves it free.
        Text {
          textFormat: Text.PlainText
          visible: cellTitle.visible && cellTitle.lineCount < 2 && !cell.armed
          anchors.top: cellTitle.bottom
          anchors.left: coverBox.left
          anchors.right: coverBox.right
          text: visible ? cell.modelData.source + " · " + cell.modelData.total + " ch" : ""
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
          elide: Text.ElideRight
        }
      }
    }
  }

  // Mihon's list: a small cover, the title with its source under it, and
  // the badges.
  ListView {
    id: list
    anchors.fill: gridBox
    anchors.leftMargin: view.pad
    anchors.rightMargin: view.pad
    visible: view.notice === null && view.listed
    clip: true
    model: view.listed ? rows : []
    header: view.upNextShown && view.listed ? upNextHeader : null
    onContentYChanged: if (view.hoverCell) view.hoverCell = null

    IconButton {
      parent: list.contentItem
      z: 10
      visible: view.listed && view.hoverCell !== null && view.hoverCell.modelData.unread > 0 && view.resumable
      x: list.width - width - theme.px(8)
      y: view.hoverCell ? view.hoverCell.y + (view.hoverCell.height - height) / 2 : 0
      theme: view.theme
      icon: "play"
      hoverFill: theme.activeFill
      tip: "Read the next unread chapter"
      tipLayer: view.tipLayer
      scope: view.keyScope
      command: "library.continue"
      onClicked: {
        view.ready()
        view.point(view.hoverCell.index, false, 0)
      }
      onKey: function(event) { view.key(event) }
      onRun: function(id) { view.command(id) }
    }

    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool chosen: view.selected.indexOf(modelData.id) !== -1
      readonly property bool armed: view.armed !== "" && view.targetIds.indexOf(modelData.id) !== -1
      width: list.width
      height: view.theme.px(48)
      radius: view.theme.px(8)
      color: chosen ? view.theme.accentWash : view.hoverCell === row ? view.theme.elevated : "transparent"
      // Inside the row, since the rows touch.
      border.width: current ? 2 : 0
      border.color: view.cursorColor

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: function(mouse) {
          if (mouse.button !== Qt.RightButton) return
          const pt = mapToItem(null, mouse.x, mouse.y)
          view.context(row.index, pt.x, pt.y)
        }
        onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(row.index, false, mouse.modifiers) }
        onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(row.index, true, mouse.modifiers) }
      }

      Cover {
        id: rowCover
        x: view.theme.px(12)
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height - view.theme.px(10)
        width: height / 1.5
        theme: view.theme
        config: view.config
        source: row.modelData.cover
        file: row.modelData.coverFile || ""
        title: row.modelData.title
      }

      Column {
        anchors.left: rowCover.right
        anchors.leftMargin: view.theme.px(12)
        anchors.right: rowBadges.left
        anchors.rightMargin: view.theme.px(12)
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: row.modelData.title
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.Medium
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: row.armed ? view.armedText : row.modelData.source
          color: row.armed ? view.theme.urgent : view.theme.textSecondary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }
      }

      Row {
        id: rowBadges
        anchors.right: parent.right
        // Room for the play button.
        anchors.rightMargin: view.theme.px(50)
        anchors.verticalCenter: parent.verticalCenter
        spacing: view.theme.px(6)
        readonly property var badges: Library.badges(row.modelData, view.prefs)

        Icon { visible: row.chosen; name: "check"; color: view.theme.accent; size: view.theme.px(18) }
        Badge { theme: view.theme; text: rowBadges.badges.lang; color: view.theme.activeFill; ink: view.theme.textPrimary }
        Badge { theme: view.theme; text: rowBadges.badges.downloads || ""; color: view.theme.download; ink: view.theme.badgeInk }
        Badge { theme: view.theme; text: rowBadges.badges.unread || "" }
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
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(20)
      font.weight: Font.DemiBold
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: view.notice ? view.notice.detail : ""
      color: view.theme.textSecondary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(13)
    }

    LabeledTool {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: view.noHits
      icon: "search"
      text: "Search every source for “" + (view.query.trim().length > 40 ? view.query.trim().slice(0, 40) + "…" : view.query.trim()) + "”"
      showKey: true
      command: "library.open"
      onClicked: view.ready()
    }

    LabeledTool {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: ["down", "unauthorized", "error"].indexOf(view.connection.state) !== -1
      icon: "reload"
      text: "Try again"
      showKey: true
      command: "library.reload"
      onClicked: view.ready()
    }
  }

  // Under the open panel: a click outside it never reaches a cover, where a
  // double click's Enter would change the option under the panel's cursor.
  // The toolbar stays live over the options: its Filter button closes them.
  MouseArea {
    anchors.fill: parent
    anchors.topMargin: view.picking ? 0 : toolbar.height
    visible: view.optionsOpen || view.picking
    hoverEnabled: true
  }

  // Under a page or a panel over the view: no control here shows a hover or a tooltip.
  MouseArea {
    anchors.fill: parent
    z: 1
    visible: !view.uncovered
    acceptedButtons: Qt.NoButton
    hoverEnabled: true
  }

  // Mihon's change category dialog: a check for a category every chosen manga
  // is in, a dash for one that some are in.
  Loader {
    anchors.top: toolbar.bottom
    anchors.right: parent.right
    anchors.rightMargin: view.pad
    width: view.theme.px(300)
    active: view.picking
    sourceComponent: Panel {
      height: Math.min(picks.contentHeight + view.theme.px(48 + 16), view.height - toolbar.height - view.pad)
      theme: view.theme
      title: "Categories"
      closeCommand: "library.pickClose"
      scope: view.keyScope
      tipLayer: view.tipLayer
      onKey: function(event) { view.key(event) }
      onRun: function(id) { view.command(id) }

      ListView {
        id: picks
        anchors.fill: parent
        anchors.leftMargin: -view.theme.px(8)
        anchors.rightMargin: -view.theme.px(8)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // The count: a new array would make every row again, under the pointer.
        model: view.pickRows.length

        Connections {
          target: view
          function onPickCursorChanged() { picks.positionViewAtIndex(view.pickCursor, ListView.Contain) }
        }

        delegate: OptionRow {
          required property int index
          readonly property var row: view.pickRows[index] || { name: "", state: "none" }
          width: picks.width
          theme: view.theme
          mark: "check"
          value: ({ all: "on", some: "some" })[row.state] || "off"
          text: row.name
          current: index === view.pickCursor
          command: "library.pickToggle"
          scope: view.keyScope
          onClicked: view.reduce({ type: "pickPoint", index: index })
          onKey: function(event) { view.key(event) }
          onRun: function(id) { view.command(id) }
        }
      }
    }
  }

  // The sort, filter and display panel scrolls once its rows pass the
  // window's height. Docked, Main.qml shows it in the pane's column instead.
  Loader {
    anchors.top: toolbar.bottom
    anchors.right: parent.right
    anchors.rightMargin: view.pad
    width: view.theme.px(300)
    active: view.visible && view.optionsOpen && !view.optionsDocked
    sourceComponent: LibraryOptions {
      height: Math.min(fullHeight, view.height - toolbar.height - view.pad)
      theme: view.theme
      scope: view.keyScope
      rows: view.optionRows
      cursor: view.optionsCursor
      tipLayer: view.tipLayer
      onPointed: function(index) { view.pointOption(index) }
      onClosed: view.ready()
      onKey: function(event) { view.key(event) }
      onRun: function(id) { view.command(id) }
    }
  }
}
