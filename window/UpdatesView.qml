pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session
import "Browse.js" as Browse
import "Updates.js" as Updates
import "Downloads.js" as Downloads
import "Prefs.js" as Prefs

// The Updates view: updates through the user's filters, grouped by fetch
// day, and the library update run. It talks to the server itself; Updates.js decides. Main.qml
// forwards every "updates." command to run() and starts the reader on read.
// Read state goes through Main.qml's markChapters() (mark), downloads
// through the queue (downloads), as on a manga.
Item {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  // Set by Main.qml; config is miharchy-core's.
  // The view shows, so it loads and follows the library update live.
  property bool active: false
  property var updates: Updates.initial()
  property int cursorId: -1
  property string error: ""
  // Only the latest list load and open may land.
  property int listSeq: 0
  property int openSeq: 0
  // Chapter ids; actions take these, or the cursor's update with none.
  property var selected: []
  // x asked once; the next x deletes the downloads, as Mihon's
  // UpdatesDeleteConfirmationDialog. Main.qml disarms it on any other key.
  property bool armed: false
  // The download queue's items, for each update's marker.
  property var queue: []
  // The user's categories (Model's), for the category filters.
  property var categories: []
  property bool filterOpen: false
  property int filterCursor: 0
  // Downloaded only forces the Downloaded filter, as in Mihon, without
  // saving over the user's choice.
  property bool downloadedOnly: false
  readonly property var prefs: Prefs.force(store.values, "updatesFilterDownloaded", "include", downloadedOnly)
  readonly property var filterRows: Updates.filterRows(prefs, categories)

  // Pane.mode of the window: the pane's key shows in the hint.
  property string paneMode: "none"
  property string paneNote: ""

  readonly property var rows: updates.rows
  readonly property int cursor: Math.max(0, rows.findIndex(function(r) { return r.id === view.cursorId }))
  readonly property var notice: Updates.notice(updates, configPath)
  readonly property var targets: Updates.chosen(rows, selected, cursor)
  readonly property string paneHint: paneMode === "docked" ? "i pane   " : paneMode === "drawer" ? "p pane   " : ""
  readonly property string hint: armed ? "x again to delete the downloads, any other key keeps them   "
    : (selected.length ? selected.length + " selected   space select   A all   I invert   " : "j k move   enter open manga   " + (rows[cursor] && rows[cursor].failed ? "" : "o read   ") + "space select   A all   ")
      + "R read   U unread   b bookmark   d download   x delete download   " + (selected.length ? "esc clear   " : "F filter   " + paneHint + (updates.running || updates.checking ? "C stop   " : "u check   ") + "s sync   c upcoming   ")

  signal read(var manga, var chapters, int chapterId, bool peek)
  // action: "read", "unread" or "bookmark".
  signal mark(var chapters, string action, var mangaIds)
  // Enter on an update row opens the manga's full page.
  signal openManga(int mangaId)
  // A download request's reply, which carries the queue.
  signal downloads(var reply)
  // A click on an update row returns focus from the pane.
  signal poked()
  // Right-click on an update row opens the context menu at x, y (window coords).
  signal menuRequested(real x, real y)
  // A double click sends Enter, as typed.
  signal key(var event)

  function problem(reply) {
    return reply.message || Model.problem(reply, configPath).title
  }

  onCursorChanged: list.positionViewAtIndex(cursor, ListView.Contain)
  onActiveChanged: load()
  onRowsChanged: selected = Updates.keep(selected, rows)
  onPrefsChanged: updates = Updates.reduce(updates, { type: "filter", config: config, now: Date.now(), prefs: prefs })
  onConfigChanged: {
    listSeq++
    openSeq++
    updates = Updates.initial()
    selected = []
    load()
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  function load() {
    if (!active) return
    // No core.json: core's no-config problem, not "Loading" for ever.
    if (!config) {
      updates = Updates.reduce(Updates.initial(), { type: "list", reply: { state: "no-config", message: "" } })
      return
    }
    var seq = ++listSeq
    var cfg = config
    updates = Updates.reduce(updates, { type: "request" })
    Updates.load(send, Date.now(), function(reply) {
      if (seq !== view.listSeq) return
      view.updates = Updates.reduce(view.updates, { type: "list", reply: reply, config: cfg, now: Date.now(), prefs: view.prefs })
    })
  }

  // After the frame with the rows: the live socket, whose WebSocket is made at run time (24 ms of the window's one thread,
  // which the list's request would otherwise wait behind). A window that is not shown draws no frame, so a timer does the same.
  property bool watching: false
  property bool rowsSynced: false

  Timer {
    id: wholeTimer
    interval: 150
    repeat: true
    running: view.active && view.updates.state !== "loading" && !view.watching
    onTriggered: view.watching = true
  }

  Connections {
    target: view.Window.window
    enabled: wholeTimer.running
    function onAfterAnimating() { view.rowsSynced = true }
    function onFrameSwapped() { if (view.rowsSynced) view.watching = true }
  }

  // A run, the server's scheduled ones too, ends with a reload of the list.
  function follow(data) {
    var before = updates
    updates = Updates.reduce(before, { type: "live", data: data })
    if (Updates.finished(before, updates)) load()
  }

  // categories: ids for Updates.checkPayload(). Returns whether a run
  // started; one runs at a time. Its progress comes live.
  function check(categories) {
    if (!config || updates.running || updates.checking) return false
    updates = Updates.reduce(updates, { type: "checking" })
    error = ""
    send(Updates.checkPayload(categories), function(reply) {
      // Core's reply is the run's status.
      if (reply.state === "ok") {
        if (reply.data && reply.data.isRunning !== undefined) view.follow(reply.data)
        return
      }
      view.updates = Updates.reduce(view.updates, { type: "failed" })
      view.error = view.problem(reply)
    })
    return true
  }

  function stop() {
    if (!config || !(updates.running || updates.checking)) return
    send(Updates.stopPayload(), function(reply) {
      if (reply.state !== "ok") {
        view.error = view.problem(reply)
        return
      }
      var before = view.updates
      view.updates = Updates.reduce(before, { type: "stopped" })
      if (Updates.finished(before, view.updates)) view.load()
    })
  }

  // Enter opens the manga's full page, matching Library.
  function open() {
    const row = rows[cursor]
    if (!row) return
    openManga(row.mangaId)
  }

  // o reads the update's chapter directly (or opens manga on a failed row).
  function readCurrent() {
    const target = Updates.enter(rows[cursor])
    if (!target) return
    if (target.manga !== undefined) openManga(target.manga)
    else openChapter(target.mangaId, target.chapterId)
  }

  function menuContext() {
    const row = rows[cursor]
    if (!row) return null
    return { config: !!config, failed: !!row.failed, chosen: selected.indexOf(row.id) !== -1, downloaded: Downloads.removePayload(targets, queue) !== null }
  }

  function cursorCorner() {
    const item = list.itemAtIndex(cursor)
    const fs = theme.fontSize
    return item ? item.mapToItem(null, fs, fs) : view.mapToItem(null, fs * 2, fs * 4)
  }

  // Also the mark's way in: Main.qml calls it for the launcher's
  // open-chapter, and for a peek, which Catch-up counts.
  function openChapter(mangaId, chapterId, peek) {
    if (!config) return
    var seq = ++openSeq
    var cfg = config
    var d = Browse.detail(mangaId, false)
    error = ""
    send(Browse.detailPayload(d), function(reply) {
      if (seq !== view.openSeq) return
      d = Browse.reduceDetail(d, { type: "reply", reply: reply, config: cfg })
      if (d.manga) view.read(d.manga, d.chapters, chapterId, peek === true)
      else view.error = Browse.notice(d, view.configPath).title
    })
  }

  // Mihon ends the selection after every action.
  function act(action) {
    var list = targets
    selected = []
    if (list.length) mark(list, action, Updates.mangaIds(list))
  }

  function sendDownloads(payload) {
    selected = []
    if (!payload) return
    send(payload, function(reply) {
      view.downloads(reply)
      view.load()
    })
  }

  function deleteDownloads() {
    var payload = Downloads.removePayload(targets, queue)
    if (!payload) return
    if (!armed) {
      armed = true
      return
    }
    armed = false
    sendDownloads(payload)
  }

  function run(id) {
    switch (id) {
      case "updates.up":
      case "updates.down":
        if (rows.length) cursorId = rows[Math.max(0, Math.min(rows.length - 1, cursor + (id === "updates.up" ? -1 : 1)))].id
        break
      case "updates.open":
        open()
        break
      case "updates.read":
        readCurrent()
        break
      case "updates.check":
        check()
        break
      case "updates.stop":
        stop()
        break
      case "updates.select":
        if (rows[cursor] && !rows[cursor].failed) selected = Updates.toggle(selected, rows[cursor].id)
        break
      case "updates.clearSelection":
        selected = []
        break
      case "updates.selectAll":
        selected = Updates.selectable(rows).map(function(r) { return r.id })
        break
      case "updates.invert":
        selected = Updates.invert(selected, rows)
        break
      case "updates.markRead":
      case "updates.markUnread":
        act(id === "updates.markRead" ? "read" : "unread")
        break
      case "updates.bookmark":
        act("bookmark")
        break
      case "updates.download":
        sendDownloads(Downloads.enqueuePayload(targets))
        break
      case "updates.deleteDownload":
        deleteDownloads()
        break
      case "updates.filter":
        filterOpen = true
        break
      case "updates.filterClose":
        filterOpen = false
        break
      case "updates.filterUp":
      case "updates.filterDown":
        filterCursor = Commands.moveCursor(filterCursor, id === "updates.filterUp" ? -1 : 1, filterRows.length)
        break
      case "updates.filterChoose":
        store.set(Updates.choose(prefs, filterRows[filterCursor]))
        break
    }
  }

  PrefStore {
    id: store
    config: view.config
    table: Updates.PREFS
    onConfigChanged: load()
    onFailed: function(reply) { view.error = view.problem(reply) }
  }

  LiveSocket {
    config: view.config
    topic: "updates"
    running: view.active && view.config !== null && view.watching
    onResult: function(data) { view.follow(data) }
  }

  Text {
    id: progress
    textFormat: Text.PlainText
    x: view.theme.fontSize * 2
    y: view.theme.fontSize
    text: Updates.progress(view.updates, Date.now()) + (view.error ? "   " + view.error : "") + (view.paneNote ? "   " + view.paneNote : "")
    color: view.error ? view.theme.urgent : view.updates.running || view.updates.checking ? view.theme.accent : view.theme.muted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.fontSmall
  }

  ListView {
    id: list
    anchors.top: progress.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    anchors.topMargin: view.theme.fontSize
    visible: view.notice === null
    clip: true
    model: RowModel { items: view.rows }

    delegate: Column {
      id: entry
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool chosen: view.selected.indexOf(modelData.id) !== -1
      readonly property string marker: Downloads.marker(modelData, view.queue)
      width: list.width

      Text {
        textFormat: Text.PlainText
        visible: entry.modelData.header !== ""
        topPadding: entry.index ? view.theme.fontSize : 0
        bottomPadding: view.theme.fontSize * 0.5
        text: entry.modelData.header
        color: view.theme.accent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      Rectangle {
        width: parent.width
        height: view.theme.fontSize * 4
        color: entry.current || entry.chosen ? view.theme.selected : "transparent"

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: function(mouse) {
            if (mouse.button !== Qt.RightButton) return
            view.poked()
            if (Menus.clears(view.selected, entry.modelData.id)) view.selected = []
            view.cursorId = entry.modelData.id
            const pt = mapToItem(null, mouse.x, mouse.y)
            view.menuRequested(pt.x, pt.y)
          }
          onClicked: function(mouse) {
            if (mouse.button !== Qt.LeftButton) return
            view.poked()
            view.cursorId = entry.modelData.id
          }
          onDoubleClicked: function(mouse) {
            if (mouse.button !== Qt.LeftButton) return
            view.poked()
            view.cursorId = entry.modelData.id
            view.key(Commands.enter())
          }
        }

        Rectangle {
          visible: entry.chosen
          width: view.theme.fontSize * 0.25
          height: parent.height
          color: view.theme.accent
        }

        Cover {
          id: coverBox
          x: view.theme.fontSize * 0.5
          anchors.verticalCenter: parent.verticalCenter
          height: parent.height - view.theme.fontSize * 0.6
          width: height / 1.5
          theme: view.theme
          config: view.config
          source: entry.modelData.cover
          title: entry.modelData.title
        }

        Column {
          anchors.left: coverBox.right
          anchors.leftMargin: view.theme.fontSize
          anchors.right: downloadMark.left
          anchors.rightMargin: view.theme.fontSize
          anchors.verticalCenter: parent.verticalCenter

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: entry.modelData.title
            // Mihon dims a read update.
            color: entry.current ? view.theme.selectedText : entry.modelData.read ? view.theme.muted : view.theme.foreground
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSize
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            // Mihon marks a bookmark with an icon and the accent color.
            text: (entry.modelData.bookmarked ? "★ " : "") + entry.modelData.chapter
            color: entry.current ? view.theme.selectedText : entry.modelData.failed ? view.theme.urgent : entry.modelData.bookmarked ? view.theme.accent : view.theme.muted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
          }
        }

        Text {
          id: downloadMark
          textFormat: Text.PlainText
          anchors.right: date.left
          anchors.rightMargin: text ? view.theme.fontSize * 1.5 : 0
          anchors.verticalCenter: parent.verticalCenter
          text: entry.marker
          color: entry.marker === "failed" ? view.theme.urgent : view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }

        Text {
          id: date
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.rightMargin: view.theme.fontSize * 0.5
          anchors.verticalCenter: parent.verticalCenter
          text: entry.modelData.date
          color: view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }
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
  }

  // Under the filter panel: a click outside it never reaches an update,
  // where a double click's Enter would change the filter under the cursor.
  MouseArea {
    anchors.fill: parent
    visible: view.filterOpen
  }

  WidgetPanel {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: view.theme.fontSize * 24
    height: Math.min(parent.height - view.theme.fontSize * 4, view.theme.fontSize * (4 + view.filterRows.length * 2))
    visible: view.filterOpen
    theme: view.theme
    title: "Filter updates"
    rows: view.filterRows
    cursor: view.filterCursor
    onKey: function(event) { view.key(event) }
    onPicked: function(index, twice) {
      view.filterCursor = index
      if (twice) view.key(Commands.enter())
    }
  }
}
