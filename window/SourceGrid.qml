pragma ComponentBehavior: Bound

import QtQuick
import "Browse.js" as Browse

// One source's manga as a cover grid or a list: the list header (popular,
// latest or a search, and how the manga show), the grid with its cursor,
// and a notice in place of the grid when the list failed or came back
// empty. BrowseView owns the state.
Item {
  id: view

  required property Theme theme
  property var config: null
  property var listing: null
  // The listing's manga to show, and Browse.PREFS' choices of how.
  property var items: []
  property string display: "comfortable"
  property bool hideInLibrary: false
  property int cursor: 0
  property bool editing: false
  property string prompt: "search "
  property var notice: null

  readonly property alias searchField: field
  readonly property int columns: Browse.columns(display, grid.width, theme.fontSize)
  readonly property int screenRows: Math.ceil(grid.height / grid.cellHeight)
  readonly property real cellHeight: grid.cellHeight
  readonly property real viewHeight: grid.height

  signal key(var event)
  signal nearEnd()
  // The user scrolled or clicked for more.
  signal more()
  // A click on a cover; twice: a double click.
  signal picked(int index, bool twice)
  // A click on a header control: the Browse.PREFS choice it makes.
  signal chosen(string key, string value)

  onCursorChanged: show()
  // Later: the cells have their new size and the rows are back by then.
  onDisplayChanged: Qt.callLater(show)
  onColumnsChanged: Qt.callLater(show)
  onScreenRowsChanged: Qt.callLater(show)

  function show() {
    // Laid out first: a pending reflow after this would reset the scroll.
    grid.forceLayout()
    grid.positionViewAtIndex(cursor, GridView.Contain)
  }

  // A ListModel, not the items array: a new array as the model rebuilds
  // every cell and jumps to the top, which reported the grid's end and
  // started the next page on each reply (#214).
  property var shown: []
  onItemsChanged: {
    var c = Browse.gridChanges(shown, items)
    if (c.reset) rows.clear()
    c.marks.forEach(function(m) { rows.setProperty(m[0], "inLibrary", m[1]) })
    c.append.forEach(function(m) { rows.append({ title: m.title, cover: m.cover, inLibrary: m.inLibrary }) })
    shown = items
    if (c.reset) Qt.callLater(show)
  }

  ListModel { id: rows }

  Item {
    id: head
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    // The controls take a line of their own where they do not fit beside the modes.
    readonly property real line: view.theme.fontSize * 1.6
    readonly property bool wraps: modes.x + modes.width + view.theme.fontSize * 2 + controls.width > width
    height: wraps ? line * 2 : line

    Text {
      id: sourceName
      textFormat: Text.PlainText
      y: (head.line - height) / 2
      text: view.listing ? view.listing.source.name : ""
      color: view.theme.foreground
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSize
    }

    Row {
      id: modes
      anchors.left: sourceName.right
      anchors.leftMargin: view.theme.fontSize * 2
      anchors.verticalCenter: sourceName.verticalCenter
      spacing: view.theme.fontSize * 1.5
      visible: !view.editing

      Repeater {
        model: [
          { mode: "popular", key: "p", label: "p popular" },
          { mode: "latest", key: "n", label: "n latest" },
          { mode: "search", key: "/", label: view.listing && view.listing.mode === "search" ? "/ " + (view.listing.query || "search") : "/ search" },
          { mode: "filters", key: "F", label: view.listing && view.listing.filterCount ? "F " + view.listing.filterCount + " filters" : "F filter" }
        ]

        Text {
          id: modeLabel
          textFormat: Text.PlainText
          required property var modelData
          readonly property bool on: view.listing !== null && (modelData.mode === "filters" ? view.listing.filterCount > 0 : view.listing.mode === modelData.mode)
          visible: modelData.mode !== "latest" || (view.listing && view.listing.source.supportsLatest)
          text: modelData.label
          color: on ? view.theme.accent : view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall

          // A click presses the key the label names.
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: view.key({ key: modeLabel.modelData.key.toUpperCase().charCodeAt(0), text: modeLabel.modelData.key, modifiers: 0 })
          }
        }
      }
    }

    Text {
      id: prompt
      textFormat: Text.PlainText
      anchors.left: sourceName.right
      anchors.leftMargin: view.theme.fontSize * 2
      anchors.verticalCenter: sourceName.verticalCenter
      visible: view.editing
      text: view.prompt
      color: view.theme.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSize
    }

    TextInput {
      id: field
      anchors.left: prompt.right
      anchors.right: parent.right
      anchors.verticalCenter: sourceName.verticalCenter
      visible: view.editing
      clip: true
      color: view.theme.foreground
      selectionColor: view.theme.selected
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSize
      Keys.onPressed: function(event) { view.key(event) }
    }

    Row {
      id: controls
      anchors.right: parent.right
      y: (head.wraps ? head.line : 0) + (head.line - height) / 2
      spacing: view.theme.fontSize * 1.5
      visible: !view.editing

      // Opacity, not visible: it keeps its room, so a page never moves the rest.
      Text {
        textFormat: Text.PlainText
        opacity: view.listing && view.listing.state === "loading" ? 1 : 0
        text: "loading"
        color: view.theme.muted
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      Repeater {
        model: [
          { key: "hideInLibrary", value: "on", label: "hide in library" },
          { key: "sourceDisplay", value: "comfortable", label: "comfortable" },
          { key: "sourceDisplay", value: "compact", label: "compact" },
          { key: "sourceDisplay", value: "list", label: "list" }
        ]

        Text {
          id: control
          textFormat: Text.PlainText
          required property var modelData
          readonly property bool hides: modelData.key === "hideInLibrary"
          readonly property bool on: hides ? view.hideInLibrary : view.display === modelData.value
          text: (hides ? (on ? "[x] " : "[ ] ") : "") + modelData.label
          color: on ? view.theme.accent : view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: if (control.hides || !control.on) view.chosen(control.modelData.key, control.hides && control.on ? "off" : control.modelData.value)
          }
        }
      }
    }
  }

  GridView {
    id: grid
    anchors.top: head.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    visible: view.notice === null
    clip: true
    readonly property bool listed: view.display === "list"
    readonly property var cell: Browse.cellSize(view.display, width, view.theme.fontSize)
    cellWidth: cell.width
    cellHeight: cell.height
    model: rows
    // Not an emptied grid: a new listing has its first page in flight.
    onAtYEndChanged: if (atYEnd && count) moving ? view.more() : view.nearEnd()

    delegate: Item {
      id: cell
      required property string title
      required property string cover
      required property bool inLibrary
      required property int index
      readonly property bool current: index === view.cursor
      width: grid.cellWidth
      height: grid.cellHeight

      Rectangle {
        anchors.fill: parent
        visible: grid.listed && cell.current
        color: view.theme.selected
      }

      MouseArea {
        anchors.fill: parent
        onClicked: view.picked(cell.index, false)
        onDoubleClicked: view.picked(cell.index, true)
      }

      Cover {
        id: coverBox
        x: view.theme.fontSize / 2
        y: grid.listed ? view.theme.fontSize * 0.3 : 0
        width: grid.listed ? view.theme.fontSize * 3.4 / 1.5 : cell.width - view.theme.fontSize
        height: width * 1.5
        theme: view.theme
        config: view.config
        source: cell.cover
        title: cell.title
        current: cell.current && !grid.listed

        // Compact: the title over the cover's foot, as the library's.
        Rectangle {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: coverBox.border.width
          height: overlay.implicitHeight + view.theme.fontSize * 0.6
          visible: view.display === "compact"
          color: Qt.alpha(view.theme.background, 0.8)

          Text {
            id: overlay
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: view.theme.fontSize * 0.3
            text: visible ? cell.title : ""
            color: cell.current ? view.theme.selectedText : view.theme.foreground
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
            elide: Text.ElideRight
            maximumLineCount: 2
            wrapMode: Text.Wrap
          }
        }
      }

      // On the cover's corner, or at the end of a list row.
      Rectangle {
        id: badgeBox
        x: grid.listed ? cell.width - width - view.theme.fontSize / 2 : coverBox.x + coverBox.width - width - view.theme.fontSize / 3
        y: grid.listed ? (cell.height - height) / 2 : view.theme.fontSize / 3
        visible: cell.inLibrary
        width: badge.implicitWidth + view.theme.fontSize * 0.6
        height: badge.implicitHeight + view.theme.fontSize * 0.2
        color: view.theme.accent

        Text {
          id: badge
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: "in library"
          color: view.theme.background
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }
      }

      Text {
        textFormat: Text.PlainText
        visible: grid.listed
        anchors.left: coverBox.right
        anchors.leftMargin: view.theme.fontSize
        anchors.right: badgeBox.visible ? badgeBox.left : parent.right
        anchors.rightMargin: view.theme.fontSize
        anchors.verticalCenter: parent.verticalCenter
        text: visible ? cell.title : ""
        color: cell.current ? view.theme.selectedText : view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        visible: view.display === "comfortable"
        anchors.top: coverBox.bottom
        anchors.topMargin: view.theme.fontSize / 2
        anchors.left: coverBox.left
        anchors.right: coverBox.right
        text: visible ? cell.title : ""
        color: cell.current ? view.theme.selectedText : view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
        elide: Text.ElideRight
        maximumLineCount: 2
        wrapMode: Text.Wrap
      }
    }
  }

  // At the grid's end, or over a notice, a wheel has nothing left to scroll.
  MouseArea {
    anchors.fill: grid
    acceptedButtons: Qt.NoButton
    onWheel: function(wheel) {
      if (wheel.angleDelta.y < 0 && (!grid.visible || grid.atYEnd)) view.more()
      wheel.accepted = false
    }
  }

  Column {
    id: message
    anchors.centerIn: grid
    width: Math.min(parent.width - view.theme.fontSize * 4, view.theme.fontSize * 50)
    spacing: view.theme.fontSize
    visible: view.notice !== null || (view.listing !== null && view.items.length === 0)

    Text {
      textFormat: Text.PlainText
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: view.notice ? view.notice.title : "Loading"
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

  // The notice over a listing with every manga hidden loads more on a click.
  MouseArea {
    anchors.fill: message
    visible: view.notice !== null && view.items.length === 0 && view.listing !== null && view.listing.items.length > 0 && view.listing.hasNext
    cursorShape: Qt.PointingHandCursor
    onClicked: view.more()
  }
}
