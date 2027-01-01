pragma ComponentBehavior: Bound

import QtQuick
import "Library.js" as Library

// The sort, filter and display panel's rows (Library.rows()), scrolling so
// the cursor's row shows whole. LibraryView shows one as a popup over the
// grid, Main.qml one docked in the pane's column; the view owns the rows
// and the cursor.
Panel {
  id: panel

  property var rows: []
  property int cursor: 0
  // Tall enough for every row.
  readonly property real fullHeight: column.implicitHeight + theme.px(48 + 16)

  // A click on a row: the cursor goes there, then its command runs.
  signal pointed(int index)

  title: "Sort and filter"
  closeCommand: "library.optionsClose"
  scope: "library-options"

  onCursorChanged: Qt.callLater(show)

  function show() {
    const item = items.itemAt(cursor)
    if (item) scroll.contentY = Library.scrollTo(scroll.contentY, scroll.height, item.y, item.height, column.implicitHeight)
  }

  Flickable {
    id: scroll
    anchors.fill: parent
    anchors.leftMargin: -panel.theme.px(8)
    anchors.rightMargin: -panel.theme.px(8)
    contentHeight: column.implicitHeight
    // The rows have their places only once the column is laid out.
    onContentHeightChanged: Qt.callLater(panel.show)
    onHeightChanged: Qt.callLater(panel.show)
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
      id: column
      width: scroll.width

      Repeater {
        id: items
        // The count: a new array of rows would make every row again, under the pointer.
        model: panel.rows.length

        Column {
          id: option
          required property int index
          readonly property var row: panel.rows[index] || { kind: "", label: "", state: "" }
          readonly property var before: panel.rows[index - 1] || null
          readonly property bool stepper: row.kind === "columns"
          width: column.width

          // A heading before the first row of each kind; the columns row names itself.
          Text {
            textFormat: Text.PlainText
            visible: !option.stepper && (option.before === null || option.row.kind !== option.before.kind)
            x: panel.theme.px(8)
            topPadding: option.index === 0 ? 0 : panel.theme.px(14)
            bottomPadding: panel.theme.px(4)
            text: ({ filter: "Filter", tracker: "Trackers", sort: "Sort", display: "Display", style: "Grid style", size: "Cover size", badge: "Badges", tabs: "Tabs" })[option.row.kind] || ""
            color: panel.theme.textMuted
            font.family: panel.theme.fontFamily
            font.pixelSize: panel.theme.px(11)
            font.weight: Font.DemiBold
          }

          OptionRow {
            theme: panel.theme
            width: parent.width
            current: option.index === panel.cursor
            mark: option.stepper ? "" : ["sort", "display", "style", "size"].indexOf(option.row.kind) !== -1 ? "radio" : "check"
            value: ({ include: "on", exclude: "exclude", asc: "on", desc: "on", picked: "on", on: "on" })[option.row.state] || "off"
            text: option.stepper ? "Columns" : option.row.label
            detail: ({ asc: "↑", desc: "↓", exclude: "Not" })[option.row.state] || ""
            // Only the steps change the columns; a click beside them moves the cursor.
            command: option.stepper ? "" : "library.optionsChoose"
            scope: panel.scope
            onClicked: panel.pointed(option.index)
            onKey: function(event) { panel.key(event) }
            onRun: function(id) { panel.run(id) }

            Loader {
              anchors.right: parent.right
              anchors.rightMargin: panel.theme.px(4)
              anchors.verticalCenter: parent.verticalCenter
              // Over the row's own click.
              z: 2
              active: option.stepper
              sourceComponent: Row {
                spacing: panel.theme.px(2)

                Step { icon: "minus"; tip: "One column fewer"; command: "library.optionsLess"; onClicked: panel.pointed(option.index) }

                Text {
                  textFormat: Text.PlainText
                  width: panel.theme.px(34)
                  anchors.verticalCenter: parent.verticalCenter
                  horizontalAlignment: Text.AlignHCenter
                  // Library.rows() writes the count as "‹ 4 ›".
                  text: option.row.label.replace(/[‹› ]/g, "")
                  color: panel.theme.textPrimary
                  font.family: panel.theme.fontFamily
                  font.pixelSize: panel.theme.px(13)
                }

                Step { icon: "plus"; tip: "One column more"; command: "library.optionsMore"; onClicked: panel.pointed(option.index) }
              }
            }
          }
        }
      }
    }
  }

  component Step: IconButton {
    theme: panel.theme
    width: panel.theme.px(26)
    height: width
    radius: panel.theme.px(6)
    iconSize: panel.theme.px(14)
    restBorder: panel.theme.borderStrong
    hoverFill: panel.theme.canvas
    scope: panel.scope
    tipLayer: panel.tipLayer
    onKey: function(event) { panel.key(event) }
    onRun: function(id) { panel.run(id) }
  }
}
