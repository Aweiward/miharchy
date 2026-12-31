pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus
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
  readonly property alias searchField: search.field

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

  // The window's command scope, and whether a field, the palette or Setup's
  // confirm has the keys. A click acts only while the keys are here, so it
  // never skips one of those, the tracker question or an overlay.
  property string keyScope: "history"
  property bool blocked: editing
  readonly property bool live: !blocked && keyScope === "history"
  // The pane or an overlay has the keys: the cursor's ring goes quiet.
  readonly property color ring: !blocked && keyScope === "history" ? theme.accent : theme.cursorIdle

  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  readonly property bool compact: width < theme.px(820)
  readonly property string order: entries.map(function(e) { return e.mangaId }).join()

  // A confirm does not wait behind an overlay or the focused pane.
  onLiveChanged: if (!live) armed = ""
  // Rows moved under the pointer on their own.
  onOrderChanged: settle.restart()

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

  // A click on a control: its command's key. index: the row it is on, where
  // the cursor goes first.
  function press(id, index) {
    if (blocked) return
    // A click while the pane asks to remove its manga is that question's cancel.
    const asking = keyScope === "manga-remove"
    if (Menus.paneHas(keyScope)) poked()
    if (asking || !live || (index !== undefined && settle.running)) return
    if (!Menus.takes(presses, id, index === undefined ? undefined : entries[index] && entries[index].mangaId)) return
    // Esc with no search quits the window.
    if (id === "history.clearSearch" && !query) return
    if (index !== undefined) cursor = index
    const event = Commands.press(id, "history")
    if (event) key(event)
    else run(id)
  }

  // Keep: not the key Esc, which quits from here.
  function keep() {
    if (live && Menus.takes(presses, "keep")) armed = ""
  }

  // A click moves the cursor as j and k do; a double click then sends Enter.
  function point(index, twice) {
    if (blocked) return
    const asking = keyScope === "manga-remove"
    if (Menus.paneHas(keyScope)) poked()
    if (asking || !live) return
    // A double click opens only if its first press was on this row too.
    const same = Menus.takes(presses, "row", entries[index] && entries[index].mangaId)
    armed = ""
    cursor = index
    if (twice && same) key(Commands.enter())
  }

  // The menu at x, y (window coordinates) for the clicked row.
  function context(index, x, y) {
    if (blocked) return
    const asking = keyScope === "manga-remove"
    if (Menus.paneHas(keyScope)) poked()
    if (asking || !live || !Menus.takes(presses, "menu", entries[index] && entries[index].mangaId)) return
    armed = ""
    cursor = index
    menuRequested(x, y)
  }

  onActiveChanged: {
    armed = ""
    if (active) reload()
  }
  onQueryChanged: {
    armed = ""
    cursor = 0
  }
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
        search.field.text = query
        search.field.forceActiveFocus()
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

  Item {
    id: head
    x: view.pad
    y: view.theme.px(16)
    width: parent.width - x * 2
    height: view.theme.px(56)

    WidgetPanel.Entry {
      id: search
      theme: view.theme
      width: Math.max(view.theme.px(160), Math.min(view.theme.px(280), parent.width - tools.width - view.theme.px(12)))
      placeholder: "Search history"
      doneTip: "Keep the search"
      command: "history.search"
      typing: view.editing
      shown: view.query
      onOpened: view.press("history.search")
      onSent: function(event) { view.key(event) }
      // The clear button on a kept search, as Esc.
      onEmptied: view.press("history.clearSearch")
    }

    Connections {
      target: search.field
      function onTextChanged() { if (view.editing) view.query = search.field.text }
    }

    // A press between the toolbar's buttons does nothing.
    MouseArea {
      anchors.fill: tools
    }

    Loader {
      id: tools
      active: view.visible
      anchors.right: parent.right
      sourceComponent: Row {
        spacing: view.theme.px(6)

        Act {
          visible: view.armed !== "clear"
          variant: "danger"
          icon: "trash"
          text: "Clear history"
          disabled: !view.history.entries.length
          reason: "No history"
          command: "history.clear"
        }

        Act {
          visible: view.armed === "clear"
          variant: "danger"
          icon: "trash"
          text: "Clear all history"
          command: "history.clear"
        }

        Act {
          visible: view.armed === "clear"
          text: "Keep"
          onClicked: view.keep()
        }

        Act {
          icon: "heart"
          text: view.compact ? "" : "Reading card"
          tip: "Reading card"
          command: "readingCard.open"
        }

        Act {
          icon: "list"
          text: view.compact ? "" : "Statistics"
          tip: "Statistics"
          command: "stats.open"
        }

        Tool {
          restFill: theme.surface
          restBorder: theme.borderSubtle
          icon: "reload"
          tip: "Reload history"
          command: "history.reload"
        }

        Tool {
          visible: view.paneMode !== "none"
          restFill: theme.surface
          restBorder: theme.borderSubtle
          icon: "pane"
          tip: "Show the pane"
          command: view.paneMode === "drawer" ? "history.paneDrawer" : "history.paneToggle"
        }
      }
    }

    // Its room is always there, so a confirm never moves the list.
    Text {
      textFormat: Text.PlainText
      anchors.bottom: parent.bottom
      width: parent.width
      elide: Text.ElideRight
      text: view.armed === "clear" ? "X again to clear all history. Read state stays." : view.error ? view.error : view.opening && view.entries[view.cursor] ? "Opening " + view.entries[view.cursor].title : view.paneNote
      color: view.armed === "clear" || view.error ? view.theme.urgent : view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
    }
  }

  ListView {
    id: list
    anchors.top: head.bottom
    anchors.topMargin: view.theme.px(4)
    anchors.bottom: parent.bottom
    x: view.pad - view.theme.px(8)
    width: parent.width - x * 2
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
      readonly property bool asked: view.armed === String(modelData.mangaId)
      readonly property string day: History.day(modelData.at, view.now)
      // While the rows catch up with entries, index - 1 may be past its end.
      readonly property bool firstOfDay: index === 0 || !view.entries[index - 1] || History.day(view.entries[index - 1].at, view.now) !== day
      width: list.width
      spacing: view.theme.px(2)

      Text {
        textFormat: Text.PlainText
        visible: entry.firstOfDay
        x: view.theme.px(8)
        height: view.theme.px(entry.index ? 38 : 26)
        verticalAlignment: Text.AlignBottom
        bottomPadding: view.theme.px(6)
        text: entry.day
        color: view.theme.textPrimary
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(15)
        font.weight: Font.DemiBold
      }

      Rectangle {
        width: parent.width
        height: view.theme.px(62)
        radius: view.theme.px(8)
        color: over.hovered ? view.theme.surface : "transparent"
        border.width: entry.current ? 2 : 0
        border.color: view.ring

        HoverHandler { id: over }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: function(mouse) {
            if (mouse.button !== Qt.RightButton) return
            const pt = mapToItem(null, mouse.x, mouse.y)
            view.context(entry.index, pt.x, pt.y)
          }
          onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(entry.index, false) }
          onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(entry.index, true) }
        }

        Cover {
          id: coverBox
          x: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          height: view.theme.px(52)
          width: view.theme.px(35)
          theme: view.theme
          config: view.config
          source: entry.modelData.cover
          title: entry.modelData.title
        }

        Column {
          anchors.left: coverBox.right
          anchors.leftMargin: view.theme.px(12)
          anchors.right: entry.asked ? confirm.left : when.left
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          spacing: view.theme.px(4)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: entry.modelData.title
            color: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
            font.weight: Font.Medium
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: entry.modelData.chapter + "   " + History.progress(entry.modelData)
            color: view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }
        }

        Text {
          id: when
          textFormat: Text.PlainText
          visible: !entry.asked
          anchors.right: acts.left
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          text: History.time(entry.modelData.at)
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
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
          width: view.theme.px(102)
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
                tip: "Resume"
                command: "history.resume"
                row: entry.index
              }

              Tool {
                width: view.theme.px(30)
                height: width
                icon: "trash"
                tip: "Remove from history"
                command: "history.remove"
                row: entry.index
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
                  view.context(entry.index, pt.x, pt.y)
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
          sourceComponent: Row {
            spacing: view.theme.px(6)

            Act {
              variant: "danger"
              height: view.theme.px(32)
              icon: "trash"
              text: "Remove"
              command: "history.remove"
              row: entry.index
            }

            Act {
              height: view.theme.px(32)
              text: "Keep"
              onClicked: view.keep()
            }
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
}
