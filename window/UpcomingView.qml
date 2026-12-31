pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Session.js" as Session
import "Upcoming.js" as Upcoming

// Upcoming (#446): the library manga expected to get chapters soon, grouped
// by day. Like the library check, a screen and not a view: c on Updates and
// the palette open it, Esc goes back to Updates. It loads each time it
// shows; Upcoming.js decides. Main.qml forwards every "upcoming." command
// to run().
Item {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property bool active: false

  property var upcoming: Upcoming.initial()
  property int cursor: 0
  property real now: Date.now()
  property int seq: 0

  readonly property var entries: upcoming.entries
  readonly property var notice: Upcoming.notice(upcoming, configPath)
  readonly property string headText: Upcoming.head(upcoming, configPath)
  readonly property string hint: "j k move   enter open manga   esc back   "

  signal key(var event)
  signal openManga(int mangaId)

  // As the other lists: a click acts only while the keys are here.
  property string keyScope: "upcoming"
  property bool blocked: false
  readonly property bool live: !blocked && keyScope === "upcoming"
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)

  // A click moves the cursor as j and k do; a double click then sends Enter.
  function point(index, twice) {
    if (!live) return
    cursor = index
    if (twice) key(Commands.enter())
  }

  onActiveChanged: if (active) load()
  Component.onCompleted: if (!config) upcoming = Upcoming.reduce(upcoming, { type: "config-missing" })
  onConfigChanged: {
    seq++
    upcoming = config ? Upcoming.initial() : Upcoming.reduce(upcoming, { type: "config-missing" })
    if (active) load()
  }
  onCursorChanged: list.positionViewAtIndex(cursor, ListView.Contain)

  function load() {
    if (!config) return
    var s = ++seq
    var cfg = config
    upcoming = Upcoming.reduce(upcoming, { type: "request" })
    Session.send(cfg, Upcoming.PAYLOAD, function(reply) {
      if (s !== view.seq) return
      view.now = Date.now()
      view.upcoming = Upcoming.reduce(view.upcoming, { type: "reply", reply: reply, config: cfg })
      view.cursor = Math.max(0, Math.min(view.entries.length - 1, view.cursor))
    })
  }

  function run(id) {
    switch (id) {
      case "upcoming.up":
      case "upcoming.down":
        if (entries.length) cursor = Math.max(0, Math.min(entries.length - 1, cursor + (id === "upcoming.up" ? -1 : 1)))
        break
      case "upcoming.open":
        if (entries[cursor]) openManga(entries[cursor].mangaId)
        break
    }
  }

  Item {
    id: bar
    x: view.pad
    y: view.theme.px(16)
    width: parent.width - x * 2
    height: view.theme.px(56)

    IconButton {
      id: back
      theme: view.theme
      restFill: theme.surface
      restBorder: theme.borderSubtle
      icon: "back"
      tip: "Back to Updates"
      command: "upcoming.back"
      scope: "upcoming"
      onKey: function(event) { if (view.live) view.key(event) }
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: back.right
      anchors.leftMargin: view.theme.px(12)
      anchors.verticalCenter: back.verticalCenter
      text: "Upcoming"
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(20)
      font.weight: Font.DemiBold
    }

    Text {
      textFormat: Text.PlainText
      anchors.bottom: parent.bottom
      width: parent.width
      elide: Text.ElideRight
      visible: view.notice === null
      text: view.headText
      color: view.upcoming.state === "ok" || view.upcoming.state === "loading" ? view.theme.textMuted : view.theme.urgent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
    }
  }

  ListView {
    id: list
    anchors.top: bar.bottom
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
      // While the rows catch up with entries, index - 1 may be past its end.
      readonly property bool firstOfDay: index === 0 || !view.entries[index - 1] || view.entries[index - 1].day !== modelData.day
      width: list.width
      spacing: view.theme.px(2)

      Text {
        textFormat: Text.PlainText
        visible: entry.firstOfDay
        x: view.theme.px(8)
        height: view.theme.px(entry.index ? 38 : 26)
        verticalAlignment: Text.AlignBottom
        bottomPadding: view.theme.px(6)
        text: Upcoming.dayLabel(entry.modelData.day, view.now)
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
        border.color: view.keyScope === "upcoming" ? view.theme.accent : view.theme.cursorIdle

        HoverHandler { id: over }

        MouseArea {
          anchors.fill: parent
          onClicked: view.point(entry.index, false)
          onDoubleClicked: view.point(entry.index, true)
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
          file: entry.modelData.file
          title: entry.modelData.title
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: coverBox.right
          anchors.leftMargin: view.theme.px(12)
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: entry.modelData.title
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.Medium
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
