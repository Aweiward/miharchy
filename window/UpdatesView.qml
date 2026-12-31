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

  // The window's command scope, and whether a field, the palette or Setup's
  // confirm has the keys. A click acts only while the keys are here, so it
  // never skips one of those, the tracker question or an overlay.
  readonly property string scope: filterOpen ? "updates-filter" : "updates"
  property string keyScope: scope
  property bool blocked: false
  readonly property bool live: !blocked && keyScope === scope
  // The pane or an overlay has the keys: the cursor's ring goes quiet.
  readonly property color ring: !blocked && keyScope === "updates" ? theme.accent : theme.cursorIdle

  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  readonly property bool compact: width < theme.px(760)
  readonly property bool barShown: selected.length > 0
  readonly property bool busy: updates.running || updates.checking
  // Only the selection bar asks, and the queue changes on every page.
  readonly property bool deletable: {
    if (!visible || !barShown) return false
    const queued = {}
    queue.forEach(function(i) { queued[i.chapterId] = true })
    return targets.some(function(c) { return c.downloaded || queued[c.id] })
  }
  readonly property string order: rows.map(function(r) { return r.id }).join()
  readonly property string targetKey: targets.map(function(r) { return r.id }).join()

  // What a waiting x was asked about changed: it is not asked about the rest.
  onTargetKeyChanged: armed = false
  // A confirm does not wait behind an overlay, a panel or the focused pane.
  onLiveChanged: if (!live) armed = false
  // Rows, or Check and Stop, moved under the pointer on their own.
  onOrderChanged: settle.restart()
  onBusyChanged: settle.restart()

  Timer {
    id: settle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  property var presses: Menus.presses()

  // Sees each press first and leaves it to what is under the pointer.
  MouseArea {
    anchors.fill: parent
    z: 100
    acceptedButtons: Qt.AllButtons
    onPressed: function(mouse) {
      Menus.pressed(view.presses, mouse.x, mouse.y, Date.now(), Application.styleHints.mouseDoubleClickInterval, Application.styleHints.startDragDistance)
      mouse.accepted = false
    }
  }

  // A click on a control: its command's key. rowKey: the row it is on, where
  // the cursor goes first.
  function press(id, rowKey) {
    if (blocked) return
    // A click while the pane asks to remove its manga is that question's cancel.
    const asking = keyScope === "manga-remove"
    if (Menus.paneHas(keyScope)) poked()
    // Under the filters, only Filter's own button.
    if (asking || !live || (filterOpen && id !== "updates.filterClose")) return
    const moved = rowKey !== undefined ? !Menus.EVERY[id] : id === "updates.check" || id === "updates.stop"
    if ((moved && settle.running) || !Menus.takes(presses, id, rowKey)) return
    // Esc with no selection quits the window.
    if (id === "updates.clearSelection" && !selected.length) return
    if (rowKey !== undefined) cursorId = rowKey
    const event = Commands.press(id, scope)
    if (event) key(event)
    else run(id)
  }

  // Any key but x keeps what x asked to delete, and so does Keep. Not the
  // key Esc, which quits from here.
  function keep() {
    if (live && Menus.takes(presses, "keep")) armed = false
  }

  // A click moves the cursor as j and k do; a double click then sends Enter.
  function point(rowKey, twice) {
    if (blocked) return
    const asking = keyScope === "manga-remove"
    if (Menus.paneHas(keyScope)) poked()
    if (asking || !live) return
    // A double click opens only if its first press was on this row too.
    const same = Menus.takes(presses, "row", rowKey)
    armed = false
    cursorId = rowKey
    if (twice && same) key(Commands.enter())
  }

  // The menu at x, y (window coordinates) for the clicked row.
  function context(rowKey, x, y) {
    if (blocked) return
    const asking = keyScope === "manga-remove"
    if (Menus.paneHas(keyScope)) poked()
    if (asking || !live || !Menus.takes(presses, "menu", rowKey)) return
    armed = false
    if (Menus.clears(selected, rowKey)) selected = []
    cursorId = rowKey
    menuRequested(x, y)
  }

  function problem(reply) {
    return reply.message || Model.problem(reply, configPath).title
  }

  onCursorChanged: list.positionViewAtIndex(cursor, ListView.Contain)
  onActiveChanged: {
    armed = false
    load()
  }
  // Only when a row left: a new array while the hint reads this one is a binding loop.
  onRowsChanged: {
    const kept = Updates.keep(selected, rows)
    if (kept.length !== selected.length) selected = kept
  }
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

  component Act: Button {
    property var row
    theme: view.theme
    height: view.theme.px(34)
    width: text === "" ? height : implicitWidth
    onRun: function(id) { view.press(id, row) }
    onKey: view.press(command, row)
  }

  component Tool: IconButton {
    property var row
    theme: view.theme
    onRun: function(id) { view.press(id, row) }
    onKey: view.press(command, row)
  }

  // The two answers to x, where the click that asked for them was.
  component Confirm: Row {
    property var row
    spacing: view.theme.px(6)

    Act {
      variant: "danger"
      height: view.theme.px(32)
      icon: "trash"
      text: "Delete downloads"
      command: "updates.deleteDownload"
      row: parent.row
    }

    Act {
      height: view.theme.px(32)
      text: "Keep"
      onClicked: view.keep()
    }
  }

  Item {
    id: head
    x: view.pad
    y: view.theme.px(16)
    width: parent.width - x * 2
    height: view.theme.px(34)

    Text {
      textFormat: Text.PlainText
      visible: !view.barShown
      anchors.left: parent.left
      anchors.right: tools.left
      anchors.rightMargin: view.theme.px(12)
      anchors.verticalCenter: parent.verticalCenter
      elide: Text.ElideRight
      text: Updates.progress(view.updates, Date.now()) + (view.error ? "   " + view.error : "") + (view.paneNote ? "   " + view.paneNote : "")
      color: view.error ? view.theme.urgent : view.busy ? view.theme.accentText : view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
    }

    // A press between the toolbar's buttons does nothing.
    MouseArea {
      anchors.fill: view.barShown ? bar : tools
    }

    Loader {
      id: tools
      active: view.visible
      visible: !view.barShown
      anchors.right: parent.right
      sourceComponent: Row {
        spacing: view.theme.px(6)

        Act {
          visible: !view.busy
          icon: "reload"
          text: view.compact ? "" : "Check"
          tip: "Check for new chapters"
          command: "updates.check"
        }

        Act {
          visible: view.busy
          icon: "close"
          text: view.compact ? "" : "Stop"
          tip: "Stop the library update"
          command: "updates.stop"
        }

        Act {
          icon: "filter"
          text: view.compact ? "" : "Filter"
          tip: "Filter updates"
          selected: view.filterOpen
          command: view.filterOpen ? "updates.filterClose" : "updates.filter"
        }

        Act {
          icon: "history"
          text: view.compact ? "" : "Upcoming"
          tip: "Manga expected to get chapters soon"
          command: "view.upcoming"
        }

        Tool {
          visible: view.paneMode !== "none"
          restFill: theme.surface
          restBorder: theme.borderSubtle
          icon: "pane"
          tip: "Show the pane"
          command: view.paneMode === "drawer" ? "updates.paneDrawer" : "updates.paneToggle"
        }
      }
    }

    Loader {
      id: bar
      active: view.visible && view.barShown
      visible: view.barShown
      width: parent.width
      sourceComponent: Row {
        spacing: view.theme.px(6)

        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(implicitWidth, view.theme.px(90))
          text: view.selected.length + " selected"
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.DemiBold
        }

        Confirm { visible: view.armed }

        Repeater {
          model: view.armed ? [] : [
            { id: "updates.markRead", label: "Read", icon: "check", tip: "Mark read" },
            { id: "updates.markUnread", label: "Unread", icon: "unread", tip: "Mark unread" },
            { id: "updates.bookmark", label: "Bookmark", icon: "bookmark", tip: "Bookmark or unbookmark" },
            { id: "updates.download", label: "Download", icon: "downloads", tip: "Download the chapters" },
            { id: "updates.deleteDownload", label: "Delete", icon: "trash", tip: "Delete downloads" },
            { id: "updates.selectAll", label: "All", icon: "selectAll", tip: "Select all" },
            { id: "updates.invert", label: "Invert", icon: "invert", tip: "Invert the selection" },
            { id: "updates.clearSelection", label: "Clear", icon: "close", tip: "Clear the selection" }
          ]

          Act {
            required property var modelData
            readonly property bool delete_: modelData.id === "updates.deleteDownload"
            variant: delete_ ? "danger" : "secondary"
            disabled: delete_ && !view.deletable
            reason: "No download to delete"
            icon: view.compact || delete_ ? modelData.icon : ""
            text: view.compact ? "" : modelData.label
            tip: modelData.tip
            command: modelData.id
          }
        }
      }
    }
  }

  ListView {
    id: list
    anchors.top: head.bottom
    anchors.topMargin: view.theme.px(8)
    anchors.bottom: parent.bottom
    x: view.pad - view.theme.px(8)
    width: parent.width - x * 2
    visible: view.notice === null
    clip: true
    model: RowModel { items: view.rows }

    delegate: Column {
      id: entry
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool chosen: view.selected.indexOf(modelData.id) !== -1
      readonly property bool failed: !!modelData.failed
      readonly property string marker: Downloads.marker(modelData, view.queue)
      // With a selection, the bar asks.
      readonly property bool asked: view.armed && current && !view.barShown
      width: list.width
      spacing: view.theme.px(2)

      Text {
        textFormat: Text.PlainText
        visible: entry.modelData.header !== ""
        x: view.theme.px(8)
        height: view.theme.px(entry.index ? 38 : 26)
        verticalAlignment: Text.AlignBottom
        bottomPadding: view.theme.px(6)
        text: entry.modelData.header
        color: entry.failed ? view.theme.urgent : view.theme.textPrimary
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(15)
        font.weight: Font.DemiBold
      }

      Rectangle {
        width: parent.width
        height: view.theme.px(56)
        radius: view.theme.px(8)
        color: entry.chosen ? view.theme.accentWash : over.hovered ? view.theme.surface : "transparent"
        border.width: entry.current ? 2 : 0
        border.color: view.ring

        HoverHandler { id: over }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: function(mouse) {
            if (mouse.button !== Qt.RightButton) return
            const pt = mapToItem(null, mouse.x, mouse.y)
            view.context(entry.modelData.id, pt.x, pt.y)
          }
          onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(entry.modelData.id, false) }
          onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(entry.modelData.id, true) }
        }

        Loader {
          active: !entry.failed && (over.hovered || view.barShown)
          x: view.theme.px(4)
          anchors.verticalCenter: parent.verticalCenter
          width: view.theme.px(32)
          sourceComponent: OptionRow {
            theme: view.theme
            mark: "check"
            value: entry.chosen ? "on" : "off"
            onClicked: view.press("updates.select", entry.modelData.id)
          }
        }

        Cover {
          id: coverBox
          x: view.theme.px(40)
          anchors.verticalCenter: parent.verticalCenter
          height: view.theme.px(46)
          width: view.theme.px(31)
          visible: !entry.failed
          theme: view.theme
          config: view.config
          source: entry.modelData.cover
          title: entry.modelData.title
        }

        // A failed update has no cover: a mark that says so.
        Rectangle {
          anchors.centerIn: coverBox
          visible: entry.failed
          width: view.theme.px(24)
          height: width
          radius: width / 2
          color: "transparent"
          border.width: 2
          border.color: view.theme.urgent

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: "!"
            color: view.theme.urgent
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
            font.weight: Font.Bold
          }
        }

        Column {
          anchors.left: coverBox.right
          anchors.leftMargin: view.theme.px(12)
          anchors.right: entry.asked ? confirm.left : status.left
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          spacing: view.theme.px(3)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: entry.modelData.title
            // Mihon dims a read update.
            color: entry.modelData.read ? view.theme.textMuted : view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
            font.weight: Font.Medium
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: entry.modelData.chapter
            color: entry.failed ? view.theme.urgent : entry.modelData.read ? view.theme.textMuted : view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }
        }

        Row {
          id: status
          visible: !entry.asked
          anchors.right: acts.left
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          spacing: view.theme.px(10)

          Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: entry.modelData.bookmarked
            name: "bookmark"
            color: view.theme.bookmark
            size: view.theme.px(15)
          }

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: entry.marker
            color: entry.marker === "failed" ? view.theme.urgent : view.theme.download
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== "" && !view.compact
            text: entry.modelData.date
            color: view.theme.textMuted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }
        }

        // A press between the buttons does nothing; a double click on one is
        // no double click on the row.
        MouseArea {
          anchors.fill: entry.asked ? confirm : acts
          // Only over buttons that are there: a click with no hover first is the row's.
          enabled: entry.asked || over.hovered || entry.current
          onDoubleClicked: function() {}
        }

        Item {
          id: acts
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          width: view.theme.px(66)
          height: view.theme.px(30)
          visible: !entry.asked

          Loader {
            active: !entry.asked && (over.hovered || entry.current)
            sourceComponent: Row {
              spacing: view.theme.px(6)

              Tool {
                width: view.theme.px(30)
                height: width
                icon: "play"
                tip: entry.failed ? "Open the manga" : "Read the chapter"
                command: "updates.read"
                row: entry.modelData.id
              }

              IconButton {
                id: more
                theme: view.theme
                width: view.theme.px(30)
                height: width
                icon: "more"
                tip: "Menu"
                onClicked: {
                  const pt = more.mapToItem(null, 0, more.height + 4)
                  view.context(entry.modelData.id, pt.x, pt.y)
                }
              }
            }
          }
        }

        Loader {
          id: confirm
          active: entry.asked
          visible: entry.asked
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          sourceComponent: Confirm {
            row: entry.modelData.id
          }
        }
      }
    }
  }

  Column {
    anchors.centerIn: parent
    width: Math.min(parent.width - view.pad * 2, view.theme.px(600))
    spacing: view.theme.px(12)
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
      color: view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(13)
    }
  }

  // Under the filter panel: nothing beneath it takes a click or the wheel.
  // The toolbar stays above: its Filter button closes the panel.
  MouseArea {
    anchors.fill: parent
    anchors.topMargin: head.y + head.height
    visible: view.filterOpen
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  Loader {
    anchors.top: head.bottom
    anchors.topMargin: view.theme.px(8)
    anchors.right: head.right
    width: view.theme.px(288)
    height: Math.min(parent.height - y - view.theme.px(16), view.theme.px(64 + view.filterRows.length * 32))
    active: view.visible && view.filterOpen
    visible: view.filterOpen
    sourceComponent: WidgetPanel {
      theme: view.theme
      title: "Filter updates"
      closeCommand: "updates.filterClose"
      scope: "updates-filter"
      rows: view.filterRows
      cursor: view.filterCursor
      onKey: function(event) { if (view.live) view.key(event) }
      // One click changes a filter; the second press of a double click is dropped.
      onPicked: function(index, twice) {
        if (twice || !view.live) return
        view.filterCursor = index
        view.key(Commands.enter())
      }
    }
  }
}
