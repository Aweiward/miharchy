pragma ComponentBehavior: Bound

import QtQuick
import "Library.js" as Library

// The sort, filter and display panel's rows (Library.rows()), scrolling so
// the cursor's row shows whole. LibraryView shows one as a popup over the
// grid, Main.qml one docked in the pane's column; the view owns the rows
// and the cursor, the host owns the frame around it.
Flickable {
  id: panel

  required property Theme theme
  property var rows: []
  property int cursor: 0

  // A click on a row, and a double click on it (Enter then).
  signal pointed(int index)
  signal chosen(int index)

  contentHeight: column.implicitHeight
  clip: true
  boundsBehavior: Flickable.StopAtBounds

  onCursorChanged: Qt.callLater(show)
  onVisibleChanged: if (visible) Qt.callLater(show)

  function show() {
    var item = items.itemAt(cursor)
    if (item) contentY = Library.scrollTo(contentY, height, item.y, item.height, column.implicitHeight)
  }

  Column {
    id: column
    width: panel.width

    Repeater {
      id: items
      model: panel.rows

      Column {
        id: option
        required property var modelData
        required property int index
        readonly property bool current: index === panel.cursor
        readonly property bool on: ["", "off", "unpicked"].indexOf(modelData.state) === -1
        width: column.width

        // A heading before the first row of each kind.
        Text {
          textFormat: Text.PlainText
          visible: option.index === 0 || !panel.rows[option.index - 1] || option.modelData.kind !== panel.rows[option.index - 1].kind
          topPadding: option.index === 0 ? 0 : panel.theme.fontSize * 0.8
          text: ({ filter: "Filter", tracker: "Trackers", sort: "Sort", display: "Display", style: "Grid style", size: "Cover size", columns: "Columns", badge: "Badges", tabs: "Tabs" })[option.modelData.kind]
          color: panel.theme.muted
          font.family: panel.theme.fontFamily
          font.pixelSize: panel.theme.fontSmall
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: ({ off: "[ ] ", include: "[+] ", exclude: "[-] ", "": "    ", asc: " ↑  ", desc: " ↓  ", picked: "(•) ", unpicked: "( ) ", on: "[x] " })[option.modelData.state] + option.modelData.label
          color: option.current ? panel.theme.accent : option.on ? panel.theme.foreground : panel.theme.muted
          font.family: panel.theme.fontFamily
          font.pixelSize: panel.theme.fontSize

          MouseArea {
            anchors.fill: parent
            onClicked: panel.pointed(option.index)
            onDoubleClicked: panel.chosen(option.index)
          }
        }
      }
    }
  }
}
