pragma ComponentBehavior: Bound

import QtQuick

// A row of the manga page's and the pane's chapter list. A click moves the
// cursor; the check box, the bookmark, the download and the "…" act at once,
// as their keys do, on this row's chapter.
Rectangle {
  id: row

  required property Theme theme
  property color accent: theme.accent
  property string name: ""
  property string scanlator: ""
  property string date: ""
  property bool read: false
  property bool bookmarked: false
  property bool downloaded: false
  // Downloads.marker(): "", "downloaded", or how the queue stands.
  property string marker: ""
  // A local manga has nothing to download.
  property bool offered: true
  property bool current: false
  property bool chosen: false
  property bool selecting: false
  property color cursorColor: theme.accent
  // The pane's row: one line, no scanlator.
  property bool narrow: false
  property string scope: ""
  property Item tipLayer: null
  readonly property bool hovered: hover.hovered

  // Before a click on a control of the row: the cursor comes here.
  signal pointed()
  signal opened()
  signal checked()
  signal menu(real x, real y)
  signal key(var event)
  signal run(string id)

  height: theme.px(narrow ? 40 : 48)
  radius: theme.px(6)
  color: current ? theme.selected : chosen ? theme.accentWash : hovered ? theme.surface : "transparent"

  HoverHandler { id: hover }

  Rectangle {
    visible: row.chosen
    width: 3
    height: parent.height
    color: row.accent
  }

  // Inside the row, since the rows touch.
  Rectangle {
    anchors.fill: parent
    visible: row.current
    color: "transparent"
    radius: row.radius
    border.width: 2
    border.color: row.cursorColor
  }

  MouseArea {
    anchors.fill: parent
    onClicked: row.pointed()
    onDoubleClicked: row.opened()
  }

  TapHandler {
    acceptedButtons: Qt.RightButton
    onTapped: function(eventPoint) { row.menu(eventPoint.scenePosition.x, eventPoint.scenePosition.y) }
  }

  component Tool: IconButton {
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    width: row.theme.px(28)
    height: width
    radius: row.theme.px(6)
    theme: row.theme
    hoverFill: row.theme.activeFill
    scope: row.scope
    tipLayer: row.tipLayer
    onClicked: row.pointed()
    onKey: function(event) { row.key(event) }
    onRun: function(id) { row.run(id) }
  }

  Item {
    id: checkSlot
    x: row.theme.px(row.narrow ? 6 : 10)
    width: row.theme.px(24)
    height: parent.height

    Loader {
      anchors.centerIn: parent
      active: row.hovered || row.selecting
      sourceComponent: Clickable {
        theme: row.theme
        width: row.theme.px(24)
        height: width
        radius: row.theme.px(6)
        hoverFill: row.theme.activeFill
        tip: row.chosen ? "Deselect" : "Select"
        tipLayer: row.tipLayer
        onClicked: row.checked()

        Rectangle {
          anchors.centerIn: parent
          width: row.theme.px(16)
          height: width
          radius: row.theme.px(4)
          color: row.chosen ? row.theme.accentFill : "transparent"
          border.width: row.chosen ? 0 : 1
          border.color: row.theme.textMuted

          Icon {
            anchors.centerIn: parent
            visible: row.chosen
            name: "check"
            color: row.theme.accentOn
            size: row.theme.px(12)
          }
        }
      }
    }
  }

  Rectangle {
    id: dot
    anchors.left: checkSlot.right
    anchors.leftMargin: row.theme.px(4)
    anchors.verticalCenter: parent.verticalCenter
    width: row.theme.px(7)
    height: width
    radius: width / 2
    color: row.read ? "transparent" : row.accent
  }

  Column {
    anchors.left: dot.right
    anchors.leftMargin: row.theme.px(10)
    anchors.right: day.left
    anchors.rightMargin: row.theme.px(10)
    anchors.verticalCenter: parent.verticalCenter
    spacing: row.theme.px(2)

    Text {
      textFormat: Text.PlainText
      width: parent.width
      elide: Text.ElideRight
      text: row.name
      color: row.read ? row.theme.textMuted : row.bookmarked ? row.theme.bookmark : row.theme.textPrimary
      font.family: row.theme.fontFamily
      font.pixelSize: row.theme.px(13)
      font.weight: Font.Medium
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      visible: !row.narrow && text !== ""
      elide: Text.ElideRight
      text: row.scanlator
      color: row.theme.textMuted
      font.family: row.theme.fontFamily
      font.pixelSize: row.theme.px(11)
    }
  }

  Text {
    id: day
    textFormat: Text.PlainText
    anchors.right: tools.left
    anchors.rightMargin: row.theme.px(row.narrow ? 4 : 12)
    anchors.verticalCenter: parent.verticalCenter
    // The pane's date makes room for the row's buttons under the pointer.
    visible: !(row.narrow && row.hovered && !row.selecting)
    width: visible ? implicitWidth : 0
    text: row.date
    color: row.theme.textMuted
    font.family: row.theme.fontFamily
    font.pixelSize: row.theme.px(row.narrow ? 11 : 12)
  }

  // A state shows always, and its button under the pointer. While selecting
  // only the states show: the keys act on the whole selection then.
  Row {
    id: tools
    anchors.right: parent.right
    anchors.rightMargin: row.theme.px(row.narrow ? 4 : 10)
    height: parent.height
    readonly property bool live: row.hovered && !row.selecting
    // The page keeps the slots, so the columns line up; the pane has no room to.
    readonly property bool slots: !row.narrow

    Item {
      width: bookmark.active || tools.slots ? row.theme.px(28) : 0
      height: parent.height

      Loader {
        id: bookmark
        anchors.centerIn: parent
        active: row.bookmarked || tools.live
        sourceComponent: Tool {
          icon: "bookmark"
          ink: row.bookmarked ? row.theme.bookmark : hovered ? row.theme.textPrimary : row.theme.textSecondary
          enabled: !row.selecting
          tip: row.bookmarked ? "Remove the bookmark" : "Bookmark"
          command: "manga.bookmark"
        }
      }
    }

    Item {
      visible: row.offered
      width: disk.active ? disk.width : tools.slots ? row.theme.px(28) : 0
      height: parent.height

      Loader {
        id: disk
        anchors.centerIn: parent
        active: row.marker !== "" || tools.live
        sourceComponent: row.marker === "" || row.marker === "downloaded" || row.marker === "failed" ? diskButton : queued
      }
    }

    Item {
      width: more.active || tools.slots ? row.theme.px(28) : 0
      height: parent.height

      Loader {
        id: more
        anchors.centerIn: parent
        active: tools.live
        sourceComponent: Tool {
          id: moreButton
          icon: "more"
          tip: "More"
          onClicked: {
            const at = moreButton.mapToItem(null, 0, height + 4)
            row.menu(at.x, at.y)
          }
        }
      }
    }
  }

  Component {
    id: diskButton
    Tool {
      icon: row.marker === "downloaded" ? "onDisk" : row.marker === "failed" ? "reload" : "downloads"
      ink: row.marker === "downloaded" ? row.theme.download : row.marker === "failed" ? row.theme.urgent : hovered ? row.theme.textPrimary : row.theme.textSecondary
      enabled: !row.selecting
      tip: row.marker === "downloaded" ? "Delete the download" : row.marker === "failed" ? "The download failed. Download again" : "Download"
      command: row.marker === "downloaded" ? "manga.deleteDownload" : "manga.download"
    }
  }

  Component {
    id: queued
    Rectangle {
      width: Math.max(row.theme.px(28), standing.implicitWidth + row.theme.px(12))
      height: row.theme.px(22)
      radius: row.theme.px(6)
      color: row.theme.elevated

      Text {
        id: standing
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: row.marker
        color: row.theme.textSecondary
        font.family: row.theme.fontFamily
        font.pixelSize: row.theme.px(11)
      }
    }
  }
}
