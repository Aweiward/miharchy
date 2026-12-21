pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Model.js" as Model
import "Session.js" as Session
import "History.js" as History
import "Browse.js" as Browse

// The History view: one row per manga, its last opened chapter, grouped by
// day. It talks to the server itself; History.js decides. Main.qml
// forwards every "history." command to run() and starts the reader on
// resume.
Item {
  id: view

  required property Theme theme
  property var config: null
  // Set by Main.qml; config is miharchy-core's.
  property string configPath: ""
  property bool active: false

  property var history: History.initial()
  property int cursor: 0
  // "" | "clear" | a manga id as text: what waits for a second x or X.
  property string armed: ""
  property string error: ""
  // The manga detail a resume loads for the reader's chapter list.
  property var opening: null
  property real now: Date.now() / 1000
  // Only the latest request may update the history or the resume.
  property int seq: 0

  // The search text, and whether its field is open. It does not persist,
  // as in Mihon.
  property string query: ""
  property bool editing: false
  readonly property alias searchField: field

  // Pane.mode of the window: the pane's key shows in the hint.
  property string paneMode: "none"
  property string paneNote: ""

  readonly property var entries: History.search(history.entries, query)
  readonly property var notice: History.notice(history, configPath, query)
  readonly property string paneHint: paneMode === "docked" ? "i pane   " : paneMode === "drawer" ? "p pane   " : ""
  readonly property string hint: "j k move   enter open manga   space resume   x remove   X clear all   " + paneHint + "c reading card   s statistics   " + (query ? "esc clear search   " : "/ search   ")

  // chapters: newest first, as the manga detail holds them.
  signal resume(var manga, var chapters, int chapterId)
  // Enter opens the manga's full page, matching Library.
  signal openManga(int mangaId)
  // A click on a history row returns focus from the pane.
  signal poked()
  // Right-click on a history row opens the context menu at x, y (window coords).
  signal menuRequested(real x, real y)
  // A double click sends Enter, as typed.
  signal key(var event)
  signal editEnded()

  onActiveChanged: if (active) reload()
  onQueryChanged: cursor = 0
  // A missing core.json leaves config null from the start, so onConfigChanged never fires.
  Component.onCompleted: if (!config) history = History.reduce(history, { type: "config-missing" })
  onConfigChanged: {
    seq++
    opening = null
    history = config ? History.initial() : History.reduce(history, { type: "config-missing" })
    if (active) reload()
  }
  onCursorChanged: list.positionViewAtIndex(cursor, ListView.Contain)

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  function reload() {
    if (!config) return
    var s = ++seq
    var cfg = config
    opening = null
    history = History.reduce(history, { type: "request" })
    History.load(function(payload, done) { Session.send(cfg, payload, done) }, function(reply) {
      if (s !== view.seq) return
      view.now = Date.now() / 1000
      view.history = History.reduce(view.history, { type: "reply", reply: reply, config: cfg })
      view.cursor = Math.max(0, Math.min(view.entries.length - 1, view.cursor))
    })
  }

  function mutate(payload) {
    if (!payload || !config) return
    error = ""
    send(payload, function(reply) {
      if (reply.state !== "ok") view.error = reply.message || Model.problem(reply, view.configPath).title
      view.reload()
    })
  }

  // The reader needs the manga's chapter list to go on to the next one, so
  // a resume reads the detail first, as the manga detail does.
  function open(entry) {
    var s = ++seq
    var cfg = config
    opening = Browse.detail(entry.mangaId, false)
    var step = function() {
      var payload = Browse.detailPayload(view.opening)
      if (!payload) {
        var d = view.opening
        view.opening = null
        if (d.state === "ok") view.resume(d.manga, d.chapters, entry.chapterId)
        else view.error = Browse.notice(d, view.configPath).title
        return
      }
      view.send(payload, function(reply) {
        if (s !== view.seq) return
        view.opening = Browse.reduceDetail(view.opening, { type: "reply", reply: reply, config: cfg })
        step()
      })
    }
    step()
  }

  function menuContext() {
    const entry = entries[cursor]
    if (!entry) return null
    return { config: !!config }
  }

  function cursorCorner() {
    const item = list.itemAtIndex(cursor)
    const fs = theme.fontSize
    return item ? item.mapToItem(null, fs, fs) : view.mapToItem(null, fs * 2, fs * 4)
  }

  function run(id) {
    var entry = entries[cursor] || null
    var wasArmed = armed
    armed = ""
    switch (id) {
      case "history.up":
      case "history.down":
        if (entries.length) cursor = Math.max(0, Math.min(entries.length - 1, cursor + (id === "history.up" ? -1 : 1)))
        break
      case "history.reload":
        reload()
        break
      case "history.open":
        if (entry) openManga(entry.mangaId)
        break
      case "history.resume":
        if (entry && !opening) open(entry)
        break
      case "history.remove":
        if (!entry) break
        if (wasArmed === String(entry.mangaId)) mutate(History.removePayload(entry))
        else armed = String(entry.mangaId)
        break
      // All of it, whatever the search shows: the cutoff is the newest entry.
      case "history.clear":
        if (!history.entries.length) break
        if (wasArmed === "clear") mutate(History.clearPayload(history.entries))
        else armed = "clear"
        break
      case "history.search":
        editing = true
        field.text = query
        field.forceActiveFocus()
        break
      case "history.commit":
        editing = false
        editEnded()
        break
      case "history.cancel":
        query = ""
        editing = false
        editEnded()
        break
      case "history.clearSearch":
        query = ""
        break
    }
  }

  Row {
    id: searchRow
    x: view.theme.fontSize * 2.5
    y: view.theme.fontSize
    height: visible ? view.theme.fontSize * 1.5 : 0
    spacing: view.theme.fontSize * 0.5
    visible: view.editing || view.query !== ""

    Text {
      textFormat: Text.PlainText
      text: "/"
      color: view.theme.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    TextInput {
      id: field
      width: view.theme.fontSize * 30
      enabled: view.editing
      clip: true
      color: view.theme.foreground
      selectionColor: view.theme.selected
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
      onTextChanged: if (view.editing) view.query = text
      Keys.onPressed: function(event) { view.key(event) }
    }
  }

  Text {
    id: head
    textFormat: Text.PlainText
    anchors.top: searchRow.visible ? searchRow.bottom : parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    wrapMode: Text.Wrap
    visible: text !== ""
    text: view.armed === "clear" ? "X again to clear all history. Read state stays." : view.error ? view.error : view.opening && view.entries[view.cursor] ? "Opening " + view.entries[view.cursor].title : view.paneNote
    color: view.armed === "clear" || view.error ? view.theme.urgent : view.theme.muted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.fontSmall
  }

  ListView {
    id: list
    anchors.top: head.visible ? head.bottom : searchRow.visible ? searchRow.bottom : parent.top
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: view.theme.fontSize * 2
    anchors.rightMargin: view.theme.fontSize * 2
    anchors.topMargin: head.visible ? view.theme.fontSize : view.theme.fontSize * 2
    visible: view.notice === null
    clip: true
    model: RowModel {
      items: view.entries
      key: function(e) { return e.mangaId }
    }

    delegate: Column {
      id: entry
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property string day: History.day(modelData.at, view.now)
      // While the rows catch up with entries, index - 1 may be past its end.
      readonly property bool firstOfDay: index === 0 || !view.entries[index - 1] || History.day(view.entries[index - 1].at, view.now) !== day
      width: list.width

      Text {
        textFormat: Text.PlainText
        visible: entry.firstOfDay
        topPadding: entry.index === 0 ? 0 : view.theme.fontSize
        bottomPadding: view.theme.fontSize * 0.5
        text: entry.day
        color: view.theme.accent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      Rectangle {
        width: parent.width
        height: view.theme.fontSize * 5
        color: entry.current ? view.theme.selected : "transparent"

        MouseArea {
          anchors.fill: parent
          // Not while the search field types, as the keys do.
          enabled: !view.editing
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: function(mouse) {
            if (mouse.button !== Qt.RightButton) return
            view.poked()
            view.cursor = entry.index
            const pt = mapToItem(null, mouse.x, mouse.y)
            view.menuRequested(pt.x, pt.y)
          }
          onClicked: function(mouse) {
            if (mouse.button !== Qt.LeftButton) return
            view.poked()
            view.cursor = entry.index
          }
          onDoubleClicked: function(mouse) {
            if (mouse.button !== Qt.LeftButton) return
            view.poked()
            view.cursor = entry.index
            view.key(Commands.enter())
          }
        }

        Cover {
          id: coverBox
          anchors.left: parent.left
          anchors.leftMargin: view.theme.fontSize * 0.5
          anchors.verticalCenter: parent.verticalCenter
          height: parent.height - view.theme.fontSize * 0.5
          width: height / 1.5
          theme: view.theme
          config: view.config
          source: entry.modelData.cover
          title: entry.modelData.title
        }

        Column {
          anchors.left: coverBox.right
          anchors.leftMargin: view.theme.fontSize
          anchors.right: status.left
          anchors.rightMargin: view.theme.fontSize
          anchors.verticalCenter: parent.verticalCenter
          spacing: view.theme.fontSize * 0.25

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: entry.modelData.title
            color: entry.current ? view.theme.selectedText : view.theme.foreground
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSize
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: entry.modelData.chapter + "   " + History.progress(entry.modelData)
            color: view.theme.muted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
          }
        }

        Text {
          id: status
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.rightMargin: view.theme.fontSize * 0.75
          anchors.verticalCenter: parent.verticalCenter
          text: view.armed === String(entry.modelData.mangaId) ? "x again to remove" : History.time(entry.modelData.at)
          color: view.armed === String(entry.modelData.mangaId) ? view.theme.urgent : view.theme.muted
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
}
