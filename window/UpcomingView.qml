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

  Text {
    id: head
    textFormat: Text.PlainText
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    wrapMode: Text.Wrap
    visible: view.notice === null && text !== ""
    text: view.headText
    color: view.upcoming.state === "ok" || view.upcoming.state === "loading" ? view.theme.muted : view.theme.urgent
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.fontSmall
  }

  ListView {
    id: list
    anchors.top: head.visible ? head.bottom : parent.top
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
      // While the rows catch up with entries, index - 1 may be past its end.
      readonly property bool firstOfDay: index === 0 || !view.entries[index - 1] || view.entries[index - 1].day !== modelData.day
      width: list.width

      Text {
        textFormat: Text.PlainText
        visible: entry.firstOfDay
        topPadding: entry.index === 0 ? 0 : view.theme.fontSize
        bottomPadding: view.theme.fontSize * 0.5
        text: Upcoming.dayLabel(entry.modelData.day, view.now)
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
          onClicked: view.cursor = entry.index
          onDoubleClicked: {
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
          file: entry.modelData.file
          title: entry.modelData.title
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: coverBox.right
          anchors.leftMargin: view.theme.fontSize
          anchors.right: parent.right
          anchors.rightMargin: view.theme.fontSize
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: entry.modelData.title
          color: entry.current ? view.theme.selectedText : view.theme.foreground
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSize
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
