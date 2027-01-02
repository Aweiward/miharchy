pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Model.js" as Model
import "Session.js" as Session
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Settings.js" as Settings
import "Setup.js" as Setup
import "Chapters.js" as Chapters
import "Downloads.js" as Downloads
import "DownloadsMove.js" as DownloadsMove
import "Library.js" as Library
import "Browse.js" as Browse
import "Storage.js" as Storage
import "Restart.js" as Restart
import "Images.js" as Images
import "Runtime.js" as Runtime
import "UpNext.js" as UpNext
import "Overlays.js" as Overlays
import "Pane.js" as Pane

// The Miharchy window, run as its own Quickshell process (ADR 0003):
// `quickshell -p shell`, which loads this file from outside its own root
// (shell/shell.qml): Qt caches the compiled QML of a file loaded this way,
// not of one under the root. Decisions live in Model.js and Commands.js;
// this file wires them to the server, the theme and the views.
Scope {
  id: root

  // This folder as a path: no file:// and no trailing slash.
  readonly property string windowDir: decodeURIComponent(Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, ""))

  // Suwayomi's server.json: Setup's move reads a Suwayomi install from it.
  readonly property string suwayomiConfigPath: Quickshell.env("MIHARCHY_SERVER_JSON") || Quickshell.env("HOME") + "/.config/miharchy/server.json"
  // miharchy-core is the only server (ADR 0010, #373).
  readonly property string configPath: Quickshell.env("MIHARCHY_CORE_CONFIG") || Quickshell.env("HOME") + "/.config/miharchy/core.json"
  property var config: null
  // The library and categories on miharchy-core.
  property var connection: Model.initial()
  property int requestSeq: 0
  property int openSeq: 0

  // The launcher's open-updates starts a window on Updates.
  property string view: Quickshell.env("MIHARCHY_OPEN_VIEW") === "updates" ? "updates" : "library"
  property bool paletteOpen: false
  // A mark read's question to the trackers (Chapters.trackAsk), or null.
  property var trackAsk: null
  property var trackAskPresses: Menus.presses()
  onTrackAskChanged: if (trackAsk !== null) trackAskSettle.restart()

  Timer {
    id: trackAskSettle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  property real menuGuardX: 0
  property real menuGuardY: 0

  Timer {
    id: paletteGuard
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  Timer {
    id: menuGuard
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  function armMenuGuard(x, y) {
    menuGuardX = x
    menuGuardY = y
    menuGuard.restart()
  }

  function answerTrackAsk(id) {
    if (!trackAsk || paletteOpen || contextMenu.open) return
    if (!Menus.takes(trackAskPresses, id, undefined, true)) return
    libraryView.keyed(id)
    updatesView.paneNote = ""
    historyView.paneNote = ""
    updatesView.armed = false
    downloadsView.armed = false
    historyView.armed = ""
    categoriesView.armed = -1
    settingsView.armedAction = -1
    run(id)
  }
  // The top overlay's scope, editing prefix and hint (Overlays.js).
  // A view's commands are listed once, over the whole table (about 1 ms): as the view shows, not on its first key.
  onOverlayChanged: Qt.callLater(Commands.commandsIn, overlay.scope)
  readonly property var overlay: Overlays.top({ trackAsk: trackAsk, contextMenu: contextMenu, readingCard: readingCard, stats: stats, nextChapters: nextChapters, restoreView: restoreView, syncView: syncView, downloadsView: downloadsView, reader: reader, migrateView: migrateView, trackPanel: trackPanel, mangaDetail: mangaDetail, pane: paneDetail, view: view, browseView: browseView, extensionsView: extensionsView, checkView: checkView, upcomingView: upcomingView, updatesView: updatesView, settingsEditing: settingsEditing, libraryView: libraryView, historyView: historyView, settingsView: settingsView, setupView: setupView, categoriesView: categoriesView })
  readonly property bool downloadedOnly: settingsState.values.downloadedOnly === true

  // The detail pane (Pane.js), shared across Library (grid), Updates, and History:
  // its state, and its choices once core has sent them (paneReady), so a pane
  // stored as off never flashes.
  property var paneState: Pane.initial()
  property bool paneReady: false
  readonly property int windowWidth: window.width
  // The window without the rail: the pane's rules read this width. The rail
  // reads only the window's, so neither can move the other.
  readonly property int contentWidth: windowWidth - navRail.width
  readonly property bool paneSupported: Pane.supportsPane(view, libraryView.screen)
  readonly property bool paneOpen: paneReady && Pane.visible(paneState)
  readonly property bool paneShown: paneSupported && paneOpen
  // View-independent right margin for Library, Updates, and History so switching
  // views never resizes an incoming or outgoing view on the GUI thread.
  readonly property int paneMargin: paneOpen ? paneWidth : 0
  readonly property var paneDetail: paneLoader.item
  readonly property bool paneFocused: paneShown && paneState.focus === "pane" && paneDetail !== null && paneDetail.open
  // The manga view that takes the manga.* keys: the pane once Ctrl+Right gave it
  // the keys and the full page is closed.
  readonly property var keyedDetail: paneFocused && !mangaDetail.open ? paneDetail : mangaDetail
  // The width while the splitter drags, else the stored one the window can give.
  property int paneDrag: 0
  readonly property int paneGridMin: Pane.gridMin(Library.cellWidth(libraryView.prefs, theme.fontSize), theme.fontSize)
  readonly property int paneWidth: paneDrag || Pane.width(Pane.storedWidth(paneStore.values.paneWidth) || Pane.MIN_WIDTH, contentWidth, paneGridMin)
  readonly property bool followsHover: paneStore.values.paneFollowsHover === "on"
  // The manga the pane shows across Library, Updates, and History, or null.
  readonly property var paneTarget: Pane.viewTarget(view, libraryView.upNextId !== -1 && libraryView.hoverId === -1 ? libraryView.upNextId : Pane.target(libraryView.manga, libraryView.cursor, libraryView.hoverId, followsHover), updatesView.rows, updatesView.cursor, historyView.entries, historyView.cursor)
  readonly property bool paneOn: paneState.on
  // The sort and filter panel sits in the pane's column, over the pane.
  readonly property bool optionsDocked: view === "library" && libraryView.optionsOpen && Pane.panelMode(contentWidth, paneShown) === "docked"
  onContentWidthChanged: paneState = Pane.reduce(paneState, { type: "width", width: contentWidth })
  onPaneTargetChanged: paneDebounce.restart()
  onPaneShownChanged: {
    if (paneShown) paneSync()
    else paneState = Pane.reduce(paneState, { type: "focusGrid" })
  }
  onPaneOnChanged: if (paneReady && (paneStore.values.paneOn !== "off") !== paneOn) paneStore.set([{ key: "paneOn", value: paneOn ? "on" : "off" }])
  onConfigChanged: if (config) paneStore.load()

  PrefStore {
    id: paneStore
    config: root.config
    table: Pane.PREFS
    onValuesChanged: {
      root.paneReady = true
      root.paneState = Pane.reduce(root.paneState, { type: "on", on: values.paneOn !== "off" })
    }
  }

  // Holding j across ten covers loads one or two manga, not ten.
  Timer {
    id: paneDebounce
    interval: 150
    onTriggered: root.paneSync()
  }

  // The pane shows its target. Its view is made at the first sync, after the
  // Library's first rows, so the start-up path never builds it.
  function paneSync() {
    if (!paneShown) return
    if (!paneLoader.active) {
      if (paneTarget !== null) paneLoader.active = true
      return
    }
    var d = paneDetail
    if (!d) return
    if (paneTarget === null) d.close()
    else if (!d.open || d.detail.mangaId !== paneTarget) d.openManga(paneTarget, false)
  }

  // A click in the pane gives it the keys; a click on a cover takes them back.
  function paneFocusNow() {
    paneState = Pane.reduce(paneState, { type: "focusPane" })
  }

  // Before a click on a control in the pane runs its command: a search field
  // closes and keeps its query, and the pane takes the keys, so the command's
  // key means what it means there.
  function panePointed() {
    if (libraryView.editing) libraryView.closeSearch()
    if (historyView.editing) historyView.run("history.commit")
    paneFocusNow()
  }

  function reloadDetails() {
    mangaDetail.reload()
    if (paneDetail) paneDetail.reload()
  }

  property var settingsState: Settings.initial()
  // The folder core's local source reads (settings.get and settings.set), for Browse's empty-listing notice.
  property string localFolder: ""
  property int settingsCursor: 0
  property bool settingsEditing: false
  property string settingsError: ""
  // A save core refused: { key, message }, shown under that row until the next save.
  property var settingsRefusal: ({ key: "", message: "" })
  // The move of the downloads a Download folder save started (core's download.queue `move`), null when none.
  property var downloadsMove: null
  property real downloadsMoveSentAt: 0
  property int settingsSeq: 0
  // { mangaId, chapterId } to read once the config loads, or null.
  property var pendingChapter: Model.chapterTarget(Quickshell.env("MIHARCHY_OPEN_CHAPTER"))
  // The launcher's peek starts a window with MIHARCHY_PEEK=1, its
  // peek-next with MIHARCHY_PEEK=next, its peek-open with
  // MIHARCHY_PEEK="<mangaId> <chapterId>"; "" for none.
  property string pendingPeek: Quickshell.env("MIHARCHY_PEEK") || ""
  // The manga ids of Up next when the run of next presses began
  // (UpNext.after); in memory only.
  property var upNextOrder: []

  Theme {
    id: theme
    followOmarchy: root.settingsState.values.followOmarchyTheme === true
  }

  // keys.json (#449): action ids to keys, read once at start. keyProblems
  // is null until then; the bars in view wait for it.
  property var keyProblems: null

  FileView {
    id: keysFile
    path: Quickshell.env("HOME") + "/.config/miharchy/keys.json"
    blockLoading: true
    printErrors: false
  }

  Component.onCompleted: {
    paneState = Pane.reduce(paneState, { type: "width", width: contentWidth })
    var problems = Commands.bind(keysFile.text())
    problems.forEach(function(p) { console.warn("miharchy: keys.json: " + p) })
    if (problems.length) libraryView.reduce({ type: "note", text: "keys.json: " + problems.join("; ") + " (ignored)" })
    keyProblems = problems
  }

  // Whether the window's code on disk differs from what this process loaded,
  // as after `omarchy plugin update`. Q restarts on the new code.
  property var code: Restart.INITIAL
  property bool restarting: false

  Process {
    id: codeCheck
    command: Restart.fingerprintCommand(root.windowDir)
    stdout: StdioCollector {
      onStreamFinished: root.code = Restart.check(root.code, text)
    }
  }

  // The runtime folder (Runtime.js) is decided before the config applies:
  // all that writes there (server images, the reading card, Setup's QR
  // code) follows the config. heldConfig waits for it.
  property bool runtimeChecked: runtimeCheck.dir === ""
  property var heldConfig: null

  Process {
    id: runtimeCheck
    readonly property string dir: Runtime.candidate(Quickshell.env("XDG_RUNTIME_DIR"))
    command: Runtime.checkCommand(dir)
    running: dir !== ""
    stdout: StdioCollector {
      onStreamFinished: {
        var folder = Runtime.decide(runtimeCheck.dir, text)
        if (folder) {
          imageSweep.dir = folder + "/images/"
          imageSweep.running = true
        }
        root.runtimeChecked = true
        if (root.heldConfig !== null) root.applyCoreConfig(root.heldConfig)
      }
    }
  }

  // Server images left in the runtime folder by windows that crashed or
  // were killed go at start (Images.sweep).
  Process {
    id: imageSweep
    property string dir: ""
    command: Images.sweepCommand(dir)
    stdout: StdioCollector {
      onStreamFinished: {
        var paths = Images.sweep(text, imageSweep.dir, Quickshell.processId)
        if (paths.length) Quickshell.execDetached(["rm", "-f", "--"].concat(paths))
      }
    }
  }

  Timer {
    interval: 30000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!codeCheck.running) codeCheck.running = true
  }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyCoreConfig(text())
    onLoadFailed: root.applyCoreConfig("")
    onFileChanged: coreConfigReload.restart()
  }

  Timer {
    id: coreConfigReload
    interval: 300
    onTriggered: configFile.reload()
  }

  function applyCoreConfig(text) {
    if (!runtimeChecked) {
      heldConfig = text
      return
    }
    var next = Model.parseCoreConfig(text)
    if (next && root.config && JSON.stringify(next) === JSON.stringify(root.config)) return
    // The library's request leaves before the views react to the config: Qt
    // sends six requests at a time to one host, and the views start more.
    if (next) fetchLibrary(next)
    root.config = next
    if (root.config) {
      libraryView.reload()
      loadSettings()
      applyPending()
      return
    }
    requestSeq++
    root.connection = Model.reduce(root.connection, { type: "config-missing" })
    settingsSeq++
    settingsState = Settings.reduce(settingsState, { type: "config-missing" })
  }

  // A launcher target that came before core's config: it tries again when
  // the config loads.
  function applyPending() {
    var peekTarget = Model.chapterTarget(pendingPeek)
    if (pendingChapter) openChapter(pendingChapter)
    else if (peekTarget) {
      if (!targetReady(peekTarget)) return
      pendingPeek = ""
      peekOpen(peekTarget)
    }
    else if (pendingPeek) peek(pendingPeek === "next")
  }

  function targetReady(target) {
    return !!root.config
  }

  // Every path that opens a view or a chapter closes these first. A running
  // sync or restore goes on under its closed panel; a running migration
  // keeps Migrate open (MigrateView.close).
  function closeOverlays() {
    syncView.open = false
    restoreView.close()
    migrateView.close()
    if (reader.open) reader.close()
    mangaDetail.close()
    downloadsView.open = false
    readingCard.open = false
    stats.open = false
    contextMenu.close()
    paneState = Pane.reduce(paneState, { type: "focusGrid" })
  }

  // The mark's update rows land here, through the launcher's open-chapter.
  // peek: a peek opens it, so Catch-up counts from 0 in the new reader;
  // every peek that opens a manga comes through here.
  // A target with or without the mark's trailing "core" holds core's ids.
  function openChapter(target, peek) {
    pendingChapter = target
    if (!targetReady(target)) return
    pendingChapter = null
    closeOverlays()
    view = "updates"
    openOn(target, peek)
  }

  // The mark's new-chapter notification lands here, through the
  // launcher's open-updates.
  function openUpdates() {
    closeOverlays()
    view = "updates"
  }

  // The launcher's peek: the reader on the head of Up next, else the
  // Library with its search open. next (the launcher's peek-next): the
  // manga after the reader's in Up next (UpNext.after).
  function peek(next) {
    pendingPeek = next ? "next" : "1"
    if (!root.config) return
    pendingPeek = ""
    var library = function(reply) {
      root.closeOverlays()
      root.view = "library"
      if (reply && reply.state !== "ok") libraryView.report(reply)
      else libraryView.openSearch()
    }
    loadUpNext(function(reply) {
      if (reply.state !== "ok") return library(reply)
      var list = reply.data
      if (!next) root.upNextOrder = list.map(function(e) { return e.mangaId })
      var target = next ? root.nextInOrder(list, reader.open ? reader.reader.mangaId : null) : list[0]
      if (!target) library()
      else root.openOn(target, true)
    })
  }

  function loadUpNext(done) {
    var cfg = root.config
    UpNext.load(function(payload, d) { Session.send(cfg, payload, d) }, root.downloadedOnly, done)
  }

  // A chapter in the reader, as Updates opens one.
  function openOn(target, peek) {
    var cfg = root.config
    var seq = ++openSeq
    var d = Browse.detail(target.mangaId, false)
    Session.send(cfg, Browse.detailPayload(d), function(reply) {
      if (seq !== root.openSeq) return
      d = Browse.reduceDetail(d, { type: "reply", reply: reply, config: cfg })
      root.closeOverlays()
      if (!d.manga) {
        root.view = "library"
        return libraryView.fail(Browse.notice(d, root.configPath).title)
      }
      reader.start(d.manga, d.chapters, target.chapterId, root.settingsState.values.defaultReadingMode, peek === true)
    })
  }

  // The launcher's peek-open (the popup's Up next rows): that chapter as a
  // peek opens it, and the next key starts a new run from it.
  function peekOpen(target) {
    root.upNextOrder = []
    root.openChapter(target, true)
  }

  // The next key's pick from list: the manga after current in the run's
  // order, which starts over when current is not in it.
  function nextInOrder(list, current) {
    if (current === null || root.upNextOrder.indexOf(current) === -1)
      root.upNextOrder = list.map(function(e) { return e.mangaId })
    return UpNext.after(list, root.upNextOrder, current)
  }

  // A Catch-up stop names the manga the next key would open; n then runs
  // the next key (peek(true)). Itself again, or none, is nothing to offer.
  function lookUpNext(mangaId) {
    if (!root.config) return
    loadUpNext(function(reply) {
      if (!reader.open || reader.reader.mangaId !== mangaId) return
      var next = reply.state === "ok" ? root.nextInOrder(reply.data, mangaId) : null
      if (next && next.mangaId === mangaId) next = null
      var manga = next ? (root.connection.manga || []).filter(function(m) { return m.id === next.mangaId })[0] : null
      reader.upNext = next ? { target: next, title: manga ? manga.title : "Manga " + next.mangaId } : null
    })
  }

  IpcHandler {
    target: "miharchy"

    function peek(): void {
      root.peek(false)
    }

    function peekNext(): void {
      root.peek(true)
    }

    function peekOpen(mangaId: int, chapterId: int): void {
      root.peekOpen({ mangaId: mangaId, chapterId: chapterId })
    }

    function openChapter(mangaId: int, chapterId: int): void {
      root.openChapter({ mangaId: mangaId, chapterId: chapterId })
    }

    // The launcher's open-chapter and peek-open with a trailing server name.
    function openChapterOn(mangaId: int, chapterId: int, backend: string): void {
      root.openChapter(Model.chapterTarget(mangaId + " " + chapterId + (backend === "core" ? " core" : "")))
    }

    function peekOpenOn(mangaId: int, chapterId: int, backend: string): void {
      root.peekOpen(Model.chapterTarget(mangaId + " " + chapterId + (backend === "core" ? " core" : "")))
    }

    function openUpdates(): void {
      root.openUpdates()
    }
  }

  // Loads and saves alike: every reply carries the values it touched.
  function settingsConfig() {
    return root.config
  }

  // The load: two requests, each after the last succeeded, so a later
  // success never hides an earlier failure.
  function loadSettings() {
    var cfg = settingsConfig()
    if (!cfg) {
      settingsState = Settings.reduce(settingsState, { type: "config-missing" })
      return
    }
    var list = Settings.loadPayloads()
    var seq = ++settingsSeq
    settingsState = Settings.reduce(settingsState, { type: "request" })
    var next = function(i) {
      Session.send(cfg, list[i], function(reply) {
        if (seq !== root.settingsSeq) return
        root.settingsState = Settings.reduce(root.settingsState, { type: "response", reply: reply })
        if (list[i].route === "settings.get") root.localFolder = Storage.localFolderOf(reply)
        if (reply.state === "ok" && i + 1 < list.length) next(i + 1)
      })
    }
    next(0)
  }

  function saveSetting(row, value) {
    var cfg = settingsConfig()
    if (!cfg) return
    settingsRefusal = { key: "", message: "" }
    if (row.key === "downloadsPath") {
      downloadsMove = null
      downloadsMoveSentAt = Date.now()
    }
    settingsState = Settings.reduce(settingsState, { type: "request" })
    Session.send(cfg, Settings.savePayload(row, value), function(reply) {
      // Core refuses a value its rules do not take: the row says why, and the view stays.
      var refused = Settings.refused(reply)
      if (refused) {
        root.settingsRefusal = { key: row.key, message: reply.message }
        reply = { state: "ok", message: "", data: {}, kind: "" }
      }
      root.settingsState = Settings.reduce(root.settingsState, { type: "response", reply: reply })
      if (row.key === "localSourcePath" && Storage.localFolderOf(reply)) root.localFolder = Storage.localFolderOf(reply)
      // A new folder starts a move in core, which the row follows.
      if (row.key === "downloadsPath" && !refused && reply.state === "ok") root.pollDownloadsMove()
    })
  }

  // Asks core how the move of the downloads stands, and again every second while it copies.
  function pollDownloadsMove() {
    var cfg = settingsConfig()
    if (!cfg) return
    var sentAt = downloadsMoveSentAt
    Session.send(cfg, DownloadsMove.PAYLOAD, function(reply) {
      // A newer save has taken over.
      if (sentAt !== root.downloadsMoveSentAt) return
      var prev = root.downloadsMove
      var next = DownloadsMove.moveOf(reply, sentAt)
      root.downloadsMove = next
      downloadsMoveTimer.running = DownloadsMove.polling(next)
      if (DownloadsMove.reload(prev, next)) root.loadSettings()
    })
  }

  Timer {
    id: downloadsMoveTimer
    interval: DownloadsMove.POLL_MS
    repeat: true
    onTriggered: root.pollDownloadsMove()
  }

  // A folder row saves once the folder exists, checked as Setup checks it.
  Process {
    id: folderCheck
    property var row: null
    property string folder: ""

    function check(r, f) {
      folderCheck.row = r
      folderCheck.folder = f
      folderCheck.command = Setup.runCommand("syncFolder", { folder: f })
      folderCheck.running = true
    }

    stdout: StdioCollector {
      onStreamFinished: {
        var job = Setup.parseJob(text, Setup.LIMITS.syncFolder[0])
        if (job.code !== 0) {
          root.settingsError = job.output
          return
        }
        root.endEdit()
        root.saveSetting(folderCheck.row, folderCheck.folder)
      }
    }
  }

  function endEdit() {
    settingsEditing = false
    settingsError = ""
    keyRoot.forceActiveFocus()
  }

  function send(payload, done) {
    return Session.send(root.config, payload, done)
  }

  // The one path that marks chapters, from any view. action: "read",
  // "unread" or "bookmark" (a toggle). The trackers hear of a mark read, and
  // every view showing read state or bookmarks reloads.
  function markChapters(chapters, action, mangaIds) {
    var payload = action === "bookmark" ? Chapters.bookmarkPayload(chapters) : Chapters.markPayload(chapters, action === "read")
    if (!payload || !root.config) return
    var marked = chapters.filter(function(c) { return !c.read }).map(function(c) { return c.id })
    Session.send(root.config, payload, function(reply) {
      var read = reply.state === "ok" && action === "read"
      var after = read ? Chapters.afterMarkRead(root.settingsState.values.trackOnMarkRead) : null
      if (after === "push") root.pushTrackers(mangaIds)
      if (after === "check") root.askTrackers(mangaIds)
      if (read && root.settingsState.values.deleteAfterMarkRead) root.deleteRead(marked, refresh)
      else refresh()
      function refresh() {
        if (mangaDetail.open && mangaIds.indexOf(mangaDetail.detail.mangaId) !== -1) mangaDetail.markReply(reply)
        if (paneDetail && paneDetail.open && mangaIds.indexOf(paneDetail.detail.mangaId) !== -1) paneDetail.markReply(reply)
        root.fetchLibrary()
        updatesView.load()
      }
    })
  }

  function pushTrackers(mangaIds) {
    var track = Chapters.trackPayload(mangaIds)
    var cfg = root.config
    if (track && cfg) Session.send(cfg, track, function() {})
  }

  // Mihon's question before a push: asked only when a logged-in tracker
  // sits below the chapter the push would send.
  function askTrackers(mangaIds) {
    var cfg = root.config
    if (!cfg) return
    Chapters.trackCheckLoad(function(payload, d) { Session.send(cfg, payload, d) }, mangaIds, function(r) {
      var ask = r.state === "ok" ? Chapters.trackAsk(r.data) : null
      root.trackAsk = ask ? ask : null
    })
  }

  // Deletes the downloads of the read chapters that Downloads.autoDeletePayload
  // lets go, then calls done, whatever happened.
  function deleteRead(chapterIds, done) {
    var cfg = root.config
    var on = function(payload, d) { Session.send(cfg, payload, d) }
    Downloads.autoDeleteLoad(on, chapterIds, function(reply) {
      var payload = reply.state === "ok" ? Downloads.autoDeletePayload(reply.data, root.settingsState.values.deleteBookmarked, []) : null
      if (payload) on(payload, done)
      else done()
    })
  }

  // Mihon's default category: a manga the detail adds goes to the chosen
  // category, or the detail's categories picker opens to ask.
  function addedToLibrary(mangaId) {
    var cats = root.connection.categories
    var to = Library.defaultCategory(settingsState.values.defaultCategory, cats)
    if (to === -1 && mangaDetail.open && mangaDetail.detail.mangaId === mangaId) mangaDetail.run("manga.categories")
    else if (to === -1 && paneDetail && paneDetail.open && paneDetail.detail.mangaId === mangaId) paneDetail.run("manga.categories")
    if (to === -1 || !cats.length) return fetchLibrary()
    Session.send(root.config, Library.moveToPayload(mangaId, to, cats), function(reply) {
      libraryView.report(reply)
      root.reloadDetails()
      root.fetchLibrary()
    })
  }

  // Only the latest library request may update root.connection.
  function fetchLibrary(cfg) {
    var ccfg = cfg || root.config
    if (!ccfg) return
    var cseq = ++requestSeq
    root.connection = Model.reduce(root.connection, { type: "request" })
    Session.send(ccfg, Model.libraryPayload(), function(reply) {
      if (cseq !== root.requestSeq) return
      var first = !root.connection.manga
      root.connection = Model.reduce(root.connection, { type: "response", reply: reply, config: ccfg })
      // The first library leaves a heap whose first collection would otherwise run inside the reader's page turns. A
      // reload does not: it can come while a chapter is open.
      if (first && root.connection.state === "ok") Qt.callLater(gc)
    })
  }

  // The one key path: the window and the palette field both land here.
  // Returns whether a command took the key.
  function handleKey(event) {
    if (event.isAutoRepeat && !paletteOpen && !overlay.editing && Overlays.armed(overlay.scope, { libraryView: libraryView, updatesView: updatesView, historyView: historyView, downloadsView: downloadsView, categoriesView: categoriesView, extensionsView: extensionsView, settingsView: settingsView })) return true
    var id = Commands.dispatch({ palette: paletteOpen, view: overlay.scope, editing: overlay.editing, confirming: setupView.confirming }, Commands.keyEvent(event.key, event.text, event.modifiers))
    // Every key, even one no command takes, clears the Library's note; all
    // but x and X also disarm and clear its error (Library.reduce "key").
    libraryView.keyed(id)
    updatesView.paneNote = ""
    historyView.paneNote = ""
    if (id !== "updates.deleteDownload") updatesView.armed = false
    if (id !== "downloads.clear") downloadsView.armed = false
    if (id !== "history.remove" && id !== "history.clear") historyView.armed = ""
    if (id !== "categories.remove") categoriesView.armed = -1
    if (id !== "settings.activate") settingsView.armedAction = -1
    if (id !== null) run(id)
    return id !== null
  }

  // A click on a control whose command has no key in this scope (SPEC.md
  // section 3): handleKey's clean-up, then the command. Nothing while a field
  // edits, Setup asks y/n, the palette, the menu or the tracker question is open;
  // an armed manga remove takes the click as its cancel.
  function runFromPointer(id) {
    if (overlay.editing || setupView.confirming || paletteOpen || trackAsk !== null || contextMenu.open) return
    const command = overlay.scope === "manga-remove" ? "manga.disarm" : id
    libraryView.keyed(command)
    updatesView.paneNote = ""
    historyView.paneNote = ""
    if (command !== "updates.deleteDownload") updatesView.armed = false
    if (command !== "downloads.clear") downloadsView.armed = false
    if (command !== "history.remove" && command !== "history.clear") historyView.armed = ""
    if (command !== "categories.remove") categoriesView.armed = -1
    if (command !== "settings.activate") settingsView.armedAction = -1
    run(command)
  }

  // Letting go of the pause key resumes auto-scroll. A repeat's release is
  // not the real one.
  function handleRelease(event) {
    if (event.isAutoRepeat || !reader.open) return
    var id = Commands.dispatch({ palette: paletteOpen, view: overlay.scope, editing: overlay.editing, confirming: setupView.confirming }, Commands.keyEvent(event.key, event.text, event.modifiers))
    if (id === "reader.pause") reader.paused = false
  }

  // A sync or a restore changed the library, and the source names in meta.
  function reloadAfterImport() {
    fetchLibrary()
    libraryView.reload()
    updatesView.load()
    loadSettings()
  }

  function closePalette() {
    paletteOpen = false
    keyRoot.forceActiveFocus()
  }

  // The context menu (Menus.js) on the Library's cursor manga ("cover"),
  // an Updates row ("update"), a History row ("history"), the keyed manga
  // view's cursor chapter ("chapter"), or the reader's shown page ("page"),
  // at point (window coordinates), or at the cursor's item.
  function showMenu(kind, point) {
    var from = kind === "cover" ? libraryView : kind === "update" ? updatesView : kind === "history" ? historyView : kind === "page" ? reader : keyedDetail
    var state = from.menuContext()
    if (!state) return
    var at = point || from.cursorCorner()
    contextMenu.show(kind, state, at.x, at.y)
  }

  function run(id) {
    if (id.indexOf("menu.") === 0) {
      contextMenu.run(id)
      return
    }
    if (id === "library.menu" || id === "manga.menu" || id === "updates.menu" || id === "history.menu") {
      showMenu(id === "library.menu" ? "cover" : id === "updates.menu" ? "update" : id === "history.menu" ? "history" : "chapter")
      return
    }
    if (id.indexOf("view.") === 0) {
      closeOverlays()
      paneState = Pane.reduce(paneState, { type: "focusGrid" })
      view = id.slice(5)
      return
    }
    if (id.indexOf("extensions.") === 0 || id.indexOf("extension.") === 0) {
      extensionsView.run(id)
      return
    }
    if (id === "feed.open") {
      closeOverlays()
      view = "browse"
      browseView.openFeed()
      return
    }
    if (/^(browse|sources|source|global|panel|feed)\./.test(id)) {
      (migrateView.browser || browseView).run(id)
      return
    }
    if (id === "library.paneFocus" || id === "updates.paneFocus" || id === "history.paneFocus") {
      // On Library, refused moves right, as Ctrl+Right did before the pane.
      const focused = Pane.reduce(paneState, { type: "focusPane" })
      if (focused === paneState || !paneDetail || !paneDetail.open) {
        if (id === "library.paneFocus") run("library.right")
      } else paneState = focused
      return
    }
    if (id === "library.paneToggle" || id === "library.paneDrawer" || id === "updates.paneToggle" || id === "updates.paneDrawer" || id === "history.paneToggle" || id === "history.paneDrawer") {
      const kind = id.indexOf("Toggle") !== -1 ? "toggle" : "drawer"
      const changed = Pane.reduce(paneState, { type: kind })
      if (changed === paneState) {
        const msg = Pane.refusal(paneState, kind)
        if (id.indexOf("library.") === 0) libraryView.reduce({ type: "note", text: msg })
        else if (id.indexOf("updates.") === 0) updatesView.paneNote = msg
        else historyView.paneNote = msg
      } else paneState = changed
      return
    }
    if ((id.indexOf("library.") === 0 || id === "categories.back") && libraryView.run(id)) return
    if (id.indexOf("categories.") === 0) {
      categoriesView.run(id)
      return
    }
    if (id === "trackAsk.yes" || id === "trackAsk.no") {
      if (id === "trackAsk.yes") pushTrackers(trackAsk.mangaIds)
      trackAsk = null
      return
    }
    if (id === "manga.paneBack" || (id === "manga.back" && keyedDetail !== mangaDetail)) {
      paneState = Pane.reduce(paneState, { type: "focusGrid" })
      return
    }
    if (id === "manga.track") {
      trackPanel.show(keyedDetail.manga)
      return
    }
    if (id.indexOf("track.") === 0) {
      trackPanel.run(id)
      return
    }
    if (id.indexOf("login.") === 0) {
      settingsView.run(id)
      return
    }
    if (id === "manga.searchTitle") {
      var title = keyedDetail.manga ? keyedDetail.manga.title : ""
      if (!title) return
      run("view.browse")
      browseView.searchEverywhere(title)
      return
    }
    if (id === "manga.migrate") {
      migrateView.startSingle(keyedDetail.manga)
      return
    }
    if (id === "manga.duplicateMigrate") {
      const detail = keyedDetail
      const dupe = detail.dupes[detail.dupesCursor]
      detail.dupes = []
      migrateView.startWith(dupe, detail.manga)
      return
    }
    if (id === "nextChapters.upNext") {
      nextChapters.openUpNext()
      return
    }
    if (id.indexOf("nextChapters.") === 0) {
      nextChapters.run(id)
      return
    }
    if (id === "migrate.batch") {
      migrateView.startBatch()
      return
    }
    if (id === "check.migrate") {
      migrateView.startList(checkView.migrateList())
      return
    }
    if (id.indexOf("migrate.") === 0) {
      migrateView.run(id)
      return
    }
    if (id.indexOf("manga.") === 0) {
      keyedDetail.run(id)
      return
    }
    if (id.indexOf("downloads.") === 0) {
      downloadsView.run(id)
      return
    }
    if (id.indexOf("reader.") === 0) {
      reader.run(id)
      return
    }
    if (id.indexOf("readingCard.") === 0) {
      readingCard.run(id)
      return
    }
    if (id.indexOf("stats.") === 0) {
      stats.run(id)
      return
    }
    if (id === "history.clearSearch" && !historyView.query) {
      run("window.quit")
      return
    }
    if (id.indexOf("history.") === 0) {
      historyView.run(id)
      return
    }
    if (id.indexOf("setup.") === 0) {
      setupView.run(id)
      return
    }
    if (id.indexOf("check.") === 0) {
      checkView.run(id)
      return
    }
    if (id === "upcoming.back") {
      run("view.updates")
      return
    }
    if (id.indexOf("upcoming.") === 0) {
      upcomingView.run(id)
      return
    }
    if (id === "updates.clearSelection" && !updatesView.selected.length) {
      run("window.quit")
      return
    }
    if (id.indexOf("updates.") === 0) {
      updatesView.run(id)
      return
    }
    if (id === "sync.undo") {
      // Core keeps the file in its own data folder and names it.
      restoreView.openPreSync()
      return
    }
    if (id.indexOf("sync.") === 0) {
      syncView.run(id)
      return
    }
    if (id.indexOf("restore.") === 0) {
      restoreView.run(id)
      return
    }
    switch (id) {
      // Its row in Settings shows the outcome.
      case "backup.create":
        view = "settings"
        settingsCursor = Settings.cursorOf(Settings.ROWS.filter(function(r) { return r.command === id })[0], Storage.ACTIONS.length)
        settingsView.createBackup()
        break
      case "mode.incognito":
      case "mode.downloadedOnly":
        var mode = Settings.toggle(id.slice(5), settingsState.values)
        saveSetting(mode.row, mode.value)
        break
      case "palette.open":
        paletteOpen = true
        palette.open()
        break
      case "palette.close":
        closePalette()
        break
      case "palette.up":
      case "palette.down":
        palette.cursor = Commands.moveCursor(palette.cursor, id === "palette.up" ? -1 : 1, palette.rows.length)
        break
      case "palette.run":
        var row = palette.currentRow()
        closePalette()
        if (row) run(row.id)
        break
      case "settings.up":
      case "settings.down":
        settingsCursor = Commands.moveCursor(settingsCursor, id === "settings.up" ? -1 : 1, settingsView.trackerStart + settingsView.trackers.list.length)
        break
      case "settings.activate":
        // The rows, the cache clear, the data actions, the tracker rows, then the logins (Settings.target).
        var srow = Settings.target(settingsCursor, Storage.ACTIONS.length)
        if (srow.cache) {
          settingsView.clearCache()
          break
        }
        if ("login" in srow) {
          settingsView.startLogin(srow.login)
          break
        }
        if ("action" in srow) {
          settingsView.runAction(srow.action)
          break
        }
        srow = srow.row
        var act = Settings.activate(srow, settingsState.values[srow.key], root.connection.categories)
        if ("run" in act) {
          run(act.run)
        } else if ("save" in act) {
          saveSetting(srow, act.save)
        } else {
          settingsView.editStart = act.edit
          settingsEditing = true
        }
        break
      case "settings.commit":
        var erow = Settings.target(settingsCursor, Storage.ACTIONS.length).row
        var done = Settings.commit(erow, settingsView.editValue, Quickshell.env("HOME"), settingsState.values)
        if ("error" in done) {
          settingsError = done.error
        } else if ("folder" in done) {
          folderCheck.check(erow, done.folder)
        } else {
          endEdit()
          saveSetting(erow, done.save)
        }
        break
      case "settings.cancel":
        endEdit()
        break
      case "library.reload":
        fetchLibrary()
        libraryView.reload()
        updatesView.load()
        loadSettings()
        settingsView.reload()
        if (view === "check") checkView.load()
        if (view === "upcoming") upcomingView.load()
        configFile.reload()
        break
      case "window.fullscreen":
        // xdg-shell's own fullscreen request, so the compositor acts on
        // this window and no other.
        window.fullscreen = !window.fullscreen
        break
      case "window.quit":
        // In the reader, q never quits the window (even with the page menu open).
        if (reader.open && contextMenu.open) {
          contextMenu.close()
          break
        }
        reader.quit()
        break
      case "window.restart":
        // The new window starts once this process is gone, after the quit
        // path's saves.
        if (restarting) break
        restarting = true
        Quickshell.execDetached(Restart.relaunchCommand(Quickshell.processId, root.windowDir + "/miharchy"))
        reader.quit()
        break
    }
  }

  // Mihon's keep screen on: the compositor's idle inhibit holds hypridle
  // off while the reader shows and the window is visible.
  IdleInhibitor {
    id: idleInhibitor
    window: window
    enabled: reader.open && root.settingsState.values.keepScreenOn
  }

  FloatingWindow {
    id: window
    title: "Miharchy"
    color: theme.canvas
    implicitWidth: 1280
    implicitHeight: 800
    minimumSize: Qt.size(560, 360)

    onVisibleChanged: if (!visible) reader.quit()

    FocusScope {
      id: keyRoot
      anchors.fill: parent
      focus: true

      Keys.onPressed: function(event) {
        root.handleKey(event)
        event.accepted = true
      }

      Keys.onReleased: function(event) { root.handleRelease(event) }

      NavRail {
        id: navRail
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        // Not "theme: theme": the id shadows the property, and qmllint says so.
        theme: libraryView.theme
        windowWidth: root.windowWidth
        view: root.view
        queued: downloadsView.queue.items.length
        syncState: syncView.sync.state
        downloadedOnly: root.downloadedOnly
        incognito: root.settingsState.values.incognito === true
        newVersion: root.code.changed
        connectionText: ({ loading: "connecting", ok: "connected", "no-config": "no server config", down: "server down", unauthorized: "unauthorized", error: "server error" })[root.connection.state] || ""
        connected: root.connection.state === "ok" || root.connection.state === "loading"
        scope: root.overlay.scope
        tipLayer: keyRoot
        // A click while a field edits or a blocking overlay waits does nothing.
        onKey: function(event) { if (!root.overlay.editing && !setupView.confirming && !root.paletteOpen && root.trackAsk === null && !contextMenu.open) root.handleKey(event) }
        onRun: function(id) { root.runFromPointer(id) }
      }

      Item {
        anchors.top: parent.top
        anchors.bottom: hintArea.top
        anchors.left: navRail.right
        anchors.right: parent.right

        LibraryView {
          id: libraryView
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.rightMargin: root.paneMargin
          visible: root.view === "library" && screen === "grid"
          paneMode: Pane.mode(root.contentWidth)
          paneShown: root.paneShown
          paneFocused: root.paneFocused
          paneManga: root.paneDetail !== null && root.paneDetail.open && root.paneDetail.next ? root.paneDetail.detail.mangaId : -1
          paneChapter: paneManga !== -1 ? root.paneDetail.next.number : -1
          uncovered: !root.paletteOpen && !mangaDetail.open && !trackPanel.open && /^(library|manga|menu|track-ask)/.test(root.overlay.scope)
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" && root.overlay.editing !== "library"
          tipLayer: keyRoot
          onCommand: function(id) { root.runFromPointer(id) }
          onToolMenuRequested: function(kind, context, x, y) { contextMenu.show(kind, context, x, y) }
          optionsDocked: root.optionsDocked
          hoverTracked: root.paneShown && root.followsHover
          onPoked: root.paneState = Pane.reduce(root.paneState, { type: "focusGrid" })
          theme: theme
          config: root.config
          configPath: root.configPath
          connection: root.connection
          downloadedOnly: root.downloadedOnly
          categoriesHint: categoriesView.hint
          queue: downloadsView.queue.items
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
          onMark: function(chapters, action, mangaIds) { root.markChapters(chapters, action, mangaIds) }
          onDownloads: function(reply) { downloadsView.apply(reply) }
          onEdited: {
            root.fetchLibrary()
            if (root.paneDetail) root.paneDetail.reload()
          }
          onRead: function(manga, chapters, chapterId) { reader.start(manga, chapters, chapterId, root.settingsState.values.defaultReadingMode, false) }
          onOpenManga: function(mangaId) { mangaDetail.openManga(mangaId, false) }
          onDownloadMenu: function(set) { nextChapters.openFor(set) }
          onSearchSources: function(query) {
            root.run("view.browse")
            browseView.searchEverywhere(query)
          }
          onMigrate: function(list) { migrateView.startList(list) }
          onCheck: function(categories, done) { done(updatesView.check(categories)) }
          onQuit: root.run("window.quit")
          menuOpen: contextMenu.open
          onMenuRequested: function(x, y) { root.showMenu("cover", Qt.point(x, y)) }
        }

        CategoriesView {
          id: categoriesView
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
          anchors.fill: parent
          visible: root.view === "library" && libraryView.screen === "categories"
          theme: theme
          config: root.config
          categories: root.connection.categories
          manga: root.connection.manga
          hiddenIds: libraryView.hiddenIds
          loading: root.connection.state === "loading"
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
          onEdited: if (config) root.fetchLibrary()
          onHide: function(id) { libraryView.toggleHidden(id) }
        }

        SettingsView {
          id: settingsView
          keyScope: root.overlay.scope
          blocked: root.paletteOpen || setupView.confirming || (root.overlay.editing !== "" && root.overlay.editing !== "settings" && root.overlay.editing !== "login")
          tipLayer: keyRoot
          anchors.fill: parent
          visible: root.view === "settings"
          theme: theme
          config: root.settingsConfig()
          configPath: root.configPath
          unapplied: root.settingsState.unapplied || []
          refusal: root.settingsRefusal
          moveNote: DownloadsMove.note(root.downloadsMove)
          moveFailed: !!root.downloadsMove && root.downloadsMove.state === "failed"
          values: root.settingsState.values
          categories: root.connection.categories
          cursor: root.settingsCursor
          editing: root.settingsEditing
          problem: Model.problem(root.settingsState, root.configPath)
          editError: root.settingsError
          health: syncView.health
          onHealthWanted: syncView.refreshHealth()
          checkCount: checkView.countText
          onCheckWanted: checkView.load()
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onCommand: function(id) { root.runFromPointer(id) }
          onPicked: function(index) { root.settingsCursor = index }
          onEditEnded: keyRoot.forceActiveFocus()
        }

        ExtensionsView {
          id: extensionsView
          anchors.fill: parent
          visible: root.view === "browse" && browseView.screen === "extensions"
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
          theme: theme
          config: root.config
          configPath: root.configPath
          active: visible
          showNsfw: root.settingsState.values.showNsfw
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
          onOpenSettings: function(source) { browseView.openPanel("preferences", source) }
        }

        // Over the extensions, it shows only its settings panel there.
        BrowseView {
          id: browseView
          anchors.fill: parent
          visible: root.view === "browse" && (screen !== "extensions" || panel !== null)
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
          theme: theme
          config: root.config
          configPath: root.configPath
          active: root.view === "browse"
          showNsfw: root.settingsState.values.showNsfw
          localFolder: root.localFolder
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
          onOpenManga: function(mangaId) { mangaDetail.openManga(mangaId, true) }
          onCommand: function(id) { root.runFromPointer(id) }
        }

        HistoryView {
          id: historyView
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.rightMargin: root.paneMargin
          visible: root.view === "history"
          paneMode: Pane.mode(root.contentWidth)
          onPoked: root.paneState = Pane.reduce(root.paneState, { type: "focusGrid" })
          theme: theme
          config: root.config
          configPath: root.configPath
          // Off while the reader shows, so closing it reloads what it read.
          active: root.view === "history" && !reader.open
          onResume: function(manga, chapters, chapterId) { reader.start(manga, chapters, chapterId, root.settingsState.values.defaultReadingMode, false) }
          onOpenManga: function(mangaId) { mangaDetail.openManga(mangaId, false) }
          onMenuRequested: function(x, y) { root.showMenu("history", Qt.point(x, y)) }
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
        }

        UpdatesView {
          id: updatesView
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.rightMargin: root.paneMargin
          visible: root.view === "updates"
          paneMode: Pane.mode(root.contentWidth)
          onPoked: root.paneState = Pane.reduce(root.paneState, { type: "focusGrid" })
          downloadedOnly: root.downloadedOnly
          theme: theme
          config: root.config
          configPath: root.configPath
          active: visible
          queue: downloadsView.queue.items
          categories: root.connection.categories
          onRead: function(manga, chapters, chapterId, peek) { reader.start(manga, chapters, chapterId, root.settingsState.values.defaultReadingMode, peek) }
          onMark: function(chapters, action, mangaIds) { root.markChapters(chapters, action, mangaIds) }
          onOpenManga: function(mangaId) { mangaDetail.openManga(mangaId, false) }
          onDownloads: function(reply) { downloadsView.apply(reply) }
          onMenuRequested: function(x, y) { root.showMenu("update", Qt.point(x, y)) }
          onKey: function(event) { event.accepted = root.handleKey(event) }
        }

        SetupView {
          id: setupView
          keyScope: root.overlay.scope
          blocked: root.paletteOpen || (root.overlay.editing !== "" && root.overlay.editing !== "setup")
          tipLayer: keyRoot
          anchors.fill: parent
          visible: root.view === "setup"
          theme: theme
          config: root.config
          suwayomiConfigPath: root.suwayomiConfigPath
          coreConfigPath: root.configPath
          home: Quickshell.env("HOME")
          windowDir: root.windowDir
          onKey: function(event) { event.accepted = root.handleKey(event) }
          offers: Setup.offersOnStart({ MIHARCHY_PEEK: Quickshell.env("MIHARCHY_PEEK"), MIHARCHY_OPEN_CHAPTER: Quickshell.env("MIHARCHY_OPEN_CHAPTER"), MIHARCHY_OPEN_VIEW: Quickshell.env("MIHARCHY_OPEN_VIEW") })
          onNeeded: if (root.view === "library") root.view = "setup"
          onWrote: {
            configFile.reload()
          }
          onMoved: {
            root.fetchLibrary()
            libraryView.reload()
            root.loadSettings()
          }
          onEditEnded: keyRoot.forceActiveFocus()
        }

        LibraryCheckView {
          id: checkView
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
          tipLayer: keyRoot
          anchors.fill: parent
          visible: root.view === "check"
          active: visible
          theme: theme
          config: root.config
          configPath: root.configPath
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onMergeChosen: function(job) { migrateView.startWith(job.old, job.kept) }
        }

        UpcomingView {
          id: upcomingView
          keyScope: root.overlay.scope
          blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
          anchors.fill: parent
          visible: root.view === "upcoming"
          // Off under the manga detail, so closing it shows a changed interval.
          active: visible && !mangaDetail.open
          theme: theme
          config: root.config
          configPath: root.configPath
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onOpenManga: function(mangaId) { mangaDetail.openManga(mangaId, false) }
        }

        Text {
          textFormat: Text.PlainText
          anchors.centerIn: parent
          visible: Model.viewIndex(root.view) !== -1 && ["library", "updates", "history", "settings", "browse"].indexOf(root.view) === -1
          text: visible ? Model.VIEWS[Model.viewIndex(root.view)].title + " comes in a later version" : ""
          color: theme.textMuted
          font.family: theme.fontFamily
          font.pixelSize: theme.fontSize
        }

        // The Library's pane, under every overlay that can open over it.
        Item {
          id: paneBox
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          anchors.right: parent.right
          width: root.paneShown ? root.paneWidth : 0
          visible: root.paneShown
          clip: true

          Loader {
            id: paneLoader
            anchors.fill: parent
            anchors.leftMargin: 2
            active: false
            asynchronous: true
            onLoaded: root.paneSync()

            sourceComponent: MangaDetail {
              id: paneItem
              pane: true
              paneBack: root.view === "updates" ? "updates" : root.view === "history" ? "history" : "grid"
              focused: root.paneFocused
              theme: theme
              config: root.config
              downloadedOnly: root.downloadedOnly
              configPath: root.configPath
              coverAccent: root.settingsState.values.coverAccent === true
              categories: root.connection.categories
              onCategorized: if (config) root.fetchLibrary()
              onCoverSet: if (config) root.fetchLibrary()
              onTextsEdited: libraryView.staleTexts()
              pageFolder: root.settingsState.values.pageFolder || ""
              onLibraryChanged: function(mangaId, inLibrary) {
                browseView.markInLibrary(mangaId, inLibrary)
                if (inLibrary) root.addedToLibrary(mangaId)
                else root.fetchLibrary()
              }
              queue: downloadsView.queue.items
              onDownloads: function(reply) { downloadsView.apply(reply) }
              libraryManga: root.connection.manga
              onRead: function(chapters, chapterId) { reader.start(paneItem.manga, chapters, chapterId, root.settingsState.values.defaultReadingMode, false) }
              onMark: function(chapters, action, mangaId) { root.markChapters(chapters, action, [mangaId]) }
              // As the overlay's, once the click has given the pane the keys.
              keyScope: root.trackAsk ? root.overlay.scope : ownScope
              tipLayer: keyRoot
              onPoked: root.panePointed()
              onToolMenuRequested: function(kind, context, x, y) {
                root.panePointed()
                contextMenu.show(kind, context, x, y)
              }
              // "Open full page" is the list's own command, on its cursor.
              onCommand: function(id) {
                if (id.indexOf("manga.") === 0) root.panePointed()
                root.runFromPointer(id)
              }
              onMenuRequested: function(x, y) { root.showMenu("chapter", Qt.point(x, y)) }
              onKey: function(event) {
                root.panePointed()
                event.accepted = root.handleKey(event)
              }
              onEditEnded: keyRoot.forceActiveFocus()
              skipFiltered: root.settingsState.values.skipFiltered
            }
          }

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            visible: root.paneDetail === null || !root.paneDetail.open
            text: root.paneTarget === null ? "No manga" : "Loading"
            color: theme.textMuted
            font.family: theme.fontFamily
            font.pixelSize: theme.fontSmall
          }

          // Its left edge: the accent while the pane holds the keys.
          Rectangle {
            width: root.paneFocused ? 2 : 1
            height: parent.height
            color: root.paneFocused ? theme.accent : theme.borderStrong
          }

          // Drag to resize; a release saves the width.
          MouseArea {
            width: 6
            height: parent.height
            cursorShape: Qt.SplitHCursor
            property real startX: 0
            property real startWidth: 0
            onPressed: function(mouse) {
              startX = mapToItem(null, mouse.x, 0).x
              startWidth = paneBox.width
            }
            onPositionChanged: function(mouse) {
              if (pressed) root.paneDrag = Pane.width(startWidth - (mapToItem(null, mouse.x, 0).x - startX), root.contentWidth, root.paneGridMin)
            }
            onReleased: {
              if (root.paneDrag) paneStore.set([{ key: "paneWidth", value: String(root.paneDrag) }])
              root.paneDrag = 0
            }
          }
        }

        // The sort and filter panel, docked: the pane's column and edge, over
        // the pane, which keeps its state under it. The grid keeps its width.
        // Loaded only while open so cold start builds none of its rows.
        Loader {
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          anchors.right: parent.right
          width: paneBox.width
          active: root.optionsDocked
          sourceComponent: Rectangle {
            color: theme.canvas

            // Under the panel: a click never reaches the pane beneath it.
            MouseArea {
              anchors.fill: parent
            }

            LibraryOptions {
              anchors.fill: parent
              anchors.margins: libraryView.theme.px(8)
              theme: libraryView.theme
              tipLayer: keyRoot
              onKey: function(event) { root.handleKey(event) }
              onRun: function(id) { root.runFromPointer(id) }
              rows: libraryView.optionRows
              cursor: libraryView.optionsCursor
              scope: root.overlay.scope
              onPointed: function(index) { libraryView.pointOption(index) }
              onClosed: libraryView.ready()
            }

            Rectangle {
              width: 1
              height: parent.height
              color: theme.borderStrong
            }
          }
        }

        MangaDetail {
          id: mangaDetail
          anchors.fill: parent
          theme: theme
          config: root.config
          downloadedOnly: root.downloadedOnly
          configPath: root.configPath
          coverAccent: root.settingsState.values.coverAccent === true
          categories: root.connection.categories
          onCategorized: if (config) root.fetchLibrary()
          onCoverSet: if (config) root.fetchLibrary()
          onTextsEdited: libraryView.staleTexts()
          pageFolder: root.settingsState.values.pageFolder || ""
          onLibraryChanged: function(mangaId, inLibrary) {
            browseView.markInLibrary(mangaId, inLibrary)
            if (inLibrary) root.addedToLibrary(mangaId)
            else root.fetchLibrary()
          }
          queue: downloadsView.queue.items
          onDownloads: function(reply) { downloadsView.apply(reply) }
          libraryManga: root.connection.manga
          onRead: function(chapters, chapterId) { reader.start(mangaDetail.manga, chapters, chapterId, root.settingsState.values.defaultReadingMode, false) }
          onMark: function(chapters, action, mangaId) { root.markChapters(chapters, action, [mangaId]) }
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
          backLabel: Model.viewIndex(root.view) === -1 ? "Back" : Model.VIEWS[Model.viewIndex(root.view)].title
          keyScope: root.overlay.scope
          tipLayer: keyRoot
          onCommand: function(id) { root.runFromPointer(id) }
          onToolMenuRequested: function(kind, context, x, y) { contextMenu.show(kind, context, x, y) }
          onMenuRequested: function(x, y) { root.showMenu("chapter", Qt.point(x, y)) }
          skipFiltered: root.settingsState.values.skipFiltered
        }

        // Under the tracking panel: a click outside it never reaches a chapter.
        MouseArea {
          anchors.fill: parent
          visible: trackPanel.open
          hoverEnabled: true
          onWheel: function(wheel) { wheel.accepted = true }
        }

        TrackPanel {
          id: trackPanel
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: libraryView.theme.px(24)
          width: Math.min(parent.width - libraryView.theme.px(48), libraryView.theme.px(520))
          keyScope: root.overlay.scope
          tipLayer: keyRoot
          onCommand: function(id) { root.runFromPointer(id) }
          theme: theme
          config: root.config
          configPath: root.configPath
          active: mangaDetail.open || root.paneFocused
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
          onChaptersChanged: root.reloadDetails()
        }

        MigrateView {
          id: migrateView
          keyScope: root.overlay.scope
          blocked: root.paletteOpen || setupView.confirming || (root.overlay.editing !== "" && root.overlay.editing !== "migrate")
          tipLayer: keyRoot
          anchors.fill: parent
          theme: theme
          config: root.config
          configPath: root.configPath
          showNsfw: root.settingsState.values.showNsfw
          library: root.connection.manga
          categories: root.connection.categories
          browsePrefs: browseView.prefs
          onMenuRequested: function(kind, x, y) { contextMenu.show(kind, {}, x, y) }
          onKey: function(event) { event.accepted = root.handleKey(event) }
          onEditEnded: keyRoot.forceActiveFocus()
          onApplied: {
            root.fetchLibrary()
            if (checkView.active) checkView.load()
          }
          onMigrated: function(mangaId) { mangaDetail.openManga(mangaId, false) }
        }
      }

      Rectangle {
        id: hintArea
        anchors.bottom: parent.bottom
        anchors.left: navRail.right
        anchors.right: parent.right
        // A hint that wraps grows the bar up to hold it.
        height: Math.max(theme.px(32), hintBar.height + theme.px(12))
        color: theme.rail

        HintBar {
          id: hintBar
          anchors.left: parent.left
          anchors.leftMargin: theme.fontSize * 2
          anchors.verticalCenter: parent.verticalCenter
          text: root.overlay.hint
          // An edit field's or a consent's hint names fixed keys.
          scope: root.keyProblems === null || root.overlay.editing || setupView.confirming ? "" : root.overlay.scope
          maxWidth: parent.width - theme.fontSize * 4
          theme: theme
          commandOf: function(event) { return Commands.dispatch({ palette: root.paletteOpen, view: root.overlay.scope, editing: root.overlay.editing, confirming: setupView.confirming }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
          confirming: Overlays.armed(root.overlay.scope, { libraryView: libraryView, updatesView: updatesView, historyView: historyView, downloadsView: downloadsView, categoriesView: categoriesView, extensionsView: extensionsView, settingsView: settingsView })
          onKey: function(event) { root.handleKey(event) }
        }
      }

      ReaderView {
        id: reader
        anchors.fill: parent
        keyScope: root.overlay.scope
        blocked: root.paletteOpen || setupView.confirming || (root.overlay.editing !== "" && root.overlay.editing !== "reader")
        tipLayer: keyRoot
        theme: theme
        config: root.config
        configPath: root.configPath
        downloadsOff: false
        values: root.settingsState.values
        menuOpen: contextMenu.open && (contextMenu.kind === "page" || contextMenu.kind === "reader")
        readerMenuOpen: contextMenu.open && contextMenu.kind === "reader"
        onMenuRequested: function(x, y) { root.showMenu("page", Qt.point(x, y)) }
        onToolMenuRequested: function(kind, context, x, y) { contextMenu.show(kind, context, x, y) }
        onCommand: function(id) { root.runFromPointer(id) }
        onChapterChanged: if (contextMenu.open && (contextMenu.kind === "page" || contextMenu.kind === "reader")) contextMenu.close()
        onOpenChanged: if (!open && contextMenu.open && (contextMenu.kind === "page" || contextMenu.kind === "reader")) contextMenu.close()
        onCoverSet: {
          root.fetchLibrary()
          root.reloadDetails()
        }
        onKey: function(event) { event.accepted = root.handleKey(event) }
        onEditEnded: keyRoot.forceActiveFocus()
        onSetting: function(row, value) { root.saveSetting(row, value) }
        onClosed: function(chapterId) {
          if (contextMenu.open && (contextMenu.kind === "page" || contextMenu.kind === "reader")) contextMenu.close()
          mangaDetail.reread(chapterId)
          if (root.paneDetail) root.paneDetail.reread(chapterId)
          updatesView.load()
          root.fetchLibrary()
        }
        onDeleted: root.reloadDetails()
        onCaughtUpOn: function(mangaId) { root.lookUpNext(mangaId) }
        onNextManga: root.peek(true)
        covered: syncView.open || restoreView.open || downloadsView.open || readingCard.open || stats.open
      }

      DownloadsView {
        id: downloadsView
        keyScope: root.overlay.scope
        blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
        anchors.fill: parent
        theme: theme
        config: root.config
        configPath: root.configPath
        flareOn: root.settingsState.values.flareSolverrEnabled === true
        lastRun: nextChapters.lastRun
        onLeftQueue: function(items) {
          mangaDetail.downloadsLeft(items)
          if (root.paneDetail) root.paneDetail.downloadsLeft(items)
          updatesView.load()
        }
        onKey: function(event) { root.handleKey(event) }
        onToolMenuRequested: function(kind, context, x, y) { contextMenu.show(kind, context, x, y) }
        // The menu acts on the cursor's download: it closes when that is another one.
        onCursorChapterChanged: if (contextMenu.open && contextMenu.kind === "download") contextMenu.close()
      }

      NextChaptersMenu {
        id: nextChapters
        anchors.fill: parent
        theme: theme
        config: root.config
        queueItems: downloadsView.queue.items
        onDownloads: function(reply) { downloadsView.apply(reply) }
        onQueued: {
          downloadsView.cursor = -1
          downloadsView.run("downloads.open")
        }
        onKey: function(event) { event.accepted = root.handleKey(event) }
        scope: root.overlay.scope
        onCommand: function(id) { root.runFromPointer(id) }
        onEditEnded: keyRoot.forceActiveFocus()
      }

      SyncView {
        id: syncView
        keyScope: root.overlay.scope
        blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
        tipLayer: keyRoot
        anchors.fill: parent
        theme: theme
        config: root.config
        onSynced: root.reloadAfterImport()
        onKey: function(event) { root.handleKey(event) }
      }

      RestoreView {
        id: restoreView
        keyScope: root.overlay.scope
        blocked: root.paletteOpen || setupView.confirming || (root.overlay.editing !== "" && root.overlay.editing !== "restore")
        tipLayer: keyRoot
        anchors.fill: parent
        theme: theme
        folder: root.settingsState.values.syncFolder
        config: root.config
        onKey: function(event) { event.accepted = root.handleKey(event) }
        onEditEnded: keyRoot.forceActiveFocus()
        onRestored: root.reloadAfterImport()
      }

      StatsView {
        id: stats
        keyScope: root.overlay.scope
        blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
        tipLayer: keyRoot
        anchors.fill: parent
        theme: theme
        config: root.config
        configPath: root.configPath
        onKey: function(event) { root.handleKey(event) }
        settle: reader.settled
      }

      ReadingCard {
        id: readingCard
        keyScope: root.overlay.scope
        blocked: root.overlay.editing !== "" || root.paletteOpen || setupView.confirming
        tipLayer: keyRoot
        anchors.fill: parent
        theme: theme
        config: root.config
        configPath: root.configPath
        folder: root.settingsState.values.pageFolder || ""
        onKey: function(event) { root.handleKey(event) }
      }

      // While the tracker question shows, everything beneath waits for its answer.
      MouseArea {
        anchors.top: parent.top
        anchors.bottom: reader.open ? parent.bottom : hintArea.top
        anchors.left: parent.left
        anchors.right: parent.right
        visible: root.trackAsk !== null
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: function(wheel) { wheel.accepted = true }
      }

      // Mihon's snackbar after a mark read, kept until answered (Yes, No, Esc).
      Loader {
        id: trackAskBar
        active: root.trackAsk !== null
        anchors.bottom: reader.open ? parent.bottom : hintArea.top
        anchors.bottomMargin: reader.open ? Math.max(reader.bottomBarHeight, theme.px(12)) + theme.px(12) : theme.px(12)
        anchors.horizontalCenter: reader.open ? parent.horizontalCenter : hintArea.horizontalCenter
        sourceComponent: Item {
          id: snackbar
          readonly property real maxW: Math.max(theme.px(280), hintArea.width - theme.px(32))
          width: Math.min(maxW, snackRow.implicitWidth + theme.px(32))
          height: snackRow.implicitHeight + theme.px(20)

          MouseArea {
            anchors.fill: parent
            z: 100
            acceptedButtons: Qt.AllButtons
            onPressed: function(mouse) {
              const at = mapToItem(null, mouse.x, mouse.y)
              Menus.pressed(root.trackAskPresses, at.x, at.y, Date.now(), Application.styleHints.mouseDoubleClickInterval, Application.styleHints.startDragDistance)
              mouse.accepted = false
            }
          }

          RectangularShadow {
            anchors.fill: snackFrame
            offset.y: 16
            blur: 40
            radius: snackFrame.radius
            color: Qt.rgba(0, 0, 0, 0.62)
          }

          Rectangle {
            id: snackFrame
            anchors.fill: parent
            radius: theme.px(12)
            color: theme.elevated
            border.width: 1
            border.color: theme.borderStrong
          }

          MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onWheel: function(wheel) { wheel.accepted = true }
          }

          Row {
            id: snackRow
            anchors.centerIn: parent
            spacing: theme.px(12)

            Icon {
              anchors.verticalCenter: parent.verticalCenter
              name: "tracking"
              color: theme.accent
              size: theme.px(16)
            }

            Text {
              id: askText
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              width: Math.min(implicitWidth, snackbar.maxW - yesBtn.width - noBtn.width - theme.px(88))
              elide: Text.ElideRight
              text: root.trackAsk ? Chapters.trackAskText(root.trackAsk) : ""
              color: theme.textPrimary
              font.family: theme.fontFamily
              font.pixelSize: theme.px(13)
              font.weight: Font.Medium
            }

            Button {
              id: yesBtn
              anchors.verticalCenter: parent.verticalCenter
              theme: libraryView.theme
              height: libraryView.theme.px(32)
              variant: "primary"
              holdOff: trackAskSettle.running
              text: "Yes"
              showKey: true
              command: "trackAsk.yes"
              scope: root.overlay.scope
              tipLayer: keyRoot
              onKey: root.answerTrackAsk("trackAsk.yes")
              onRun: root.answerTrackAsk("trackAsk.yes")
            }

            Button {
              id: noBtn
              anchors.verticalCenter: parent.verticalCenter
              theme: libraryView.theme
              height: libraryView.theme.px(32)
              holdOff: trackAskSettle.running
              text: "No"
              showKey: true
              command: "trackAsk.no"
              scope: root.overlay.scope
              tipLayer: keyRoot
              onKey: root.answerTrackAsk("trackAsk.no")
              onRun: root.answerTrackAsk("trackAsk.no")
            }
          }
        }
      }

      // Over the views, the hint bar, the overlays and the reader (for page
      // right-click); only the palette is over it.
      ContextMenu {
        id: contextMenu
        anchors.fill: parent
        // Not "theme: theme": the id shadows the property, and qmllint says so.
        theme: libraryView.theme
        blocked: root.paletteOpen
        onPointerClosed: function(x, y) {
          if (contextMenu.kind === "reader" || contextMenu.kind === "page") root.armMenuGuard(x, y)
        }
        onChosen: function(ids) {
          ids.forEach(function(id) {
            libraryView.keyed(id)
            updatesView.paneNote = ""
            historyView.paneNote = ""
            if (id !== "updates.deleteDownload") updatesView.armed = false
            if (id !== "downloads.clear") downloadsView.armed = false
            if (id !== "history.remove" && id !== "history.clear") historyView.armed = ""
            if (id !== "categories.remove") categoriesView.armed = -1
            if (id !== "settings.activate") settingsView.armedAction = -1
            root.run(id)
          })
        }
      }

      // Keeps only the second press of a double click (within ~10 px and one
      // double-click interval of the menu click) from landing on the page beneath.
      // Clicks elsewhere and wheel events pass straight through.
      MouseArea {
        readonly property real radius: 10
        x: root.menuGuardX - radius
        y: root.menuGuardY - radius
        width: radius * 2 + 1
        height: radius * 2 + 1
        visible: menuGuard.running && !contextMenu.open
        acceptedButtons: Qt.AllButtons
        onWheel: function(wheel) { wheel.accepted = false }
      }

      CommandPalette {
        id: palette
        anchors.fill: parent
        visible: root.paletteOpen
        theme: theme
        tipLayer: keyRoot
        onKey: function(event) { event.accepted = root.handleKey(event) }
        onPointerClosed: paletteGuard.restart()
      }

      // Keeps the second press of a double click that closed the palette from
      // landing on the view beneath it.
      MouseArea {
        anchors.fill: parent
        visible: paletteGuard.running && !root.paletteOpen
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: function(wheel) { wheel.accepted = true }
      }
    }
  }
}
