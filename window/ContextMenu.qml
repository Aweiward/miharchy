pragma ComponentBehavior: Bound

import QtQuick
import "Menus.js" as Menus

// The context menu (GLOSSARY.md): the rows Menus.items() gives for a cover
// or a chapter, at a point of the window, over the views. Main.qml hosts one
// and runs what chosen() names through its own run(), as a key would. The
// keys (menu.*) come through Main.qml's one key path, to run().
Item {
  id: menu

  required property Theme theme
  property bool open: false
  property string kind: ""
  property var context: ({})
  property var rows: []
  property int cursor: -1
  property point at: Qt.point(0, 0)

  // The command ids to run, in order (Menus.plan).
  signal chosen(var ids)

  visible: open
  // A resize moves what the menu was opened on.
  onWidthChanged: close()
  onHeightChanged: close()

  // x and y are window coordinates, as Item.mapToItem(null, ...) gives them.
  function show(of, state, x, y) {
    kind = of
    context = state
    rows = Menus.items(of, state)
    cursor = Menus.first(rows)
    at = mapFromItem(null, x, y)
    open = true
  }

  function close() {
    open = false
  }

  function choose(index) {
    var row = rows[index]
    if (!row || row.separator || !row.enabled) return
    var ids = Menus.plan(row, context)
    close()
    chosen(ids)
  }

  function run(id) {
    if (id === "menu.close") close()
    else if (id === "menu.run") choose(cursor)
    else cursor = Menus.move(rows, cursor, id === "menu.up" ? -1 : 1)
  }

  // A click outside the menu closes it and goes no further.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    // Nothing behind the menu shows a hover or a tooltip.
    hoverEnabled: true
    onPressed: menu.close()
  }

  Rectangle {
    id: box
    readonly property var spot: Menus.place(menu.at.x, menu.at.y, width, height, menu.width, menu.height)
    x: spot.x
    y: spot.y
    width: menu.theme.fontSize * 22
    height: column.height + 2
    color: menu.theme.panel
    border.width: 1
    border.color: menu.theme.panelBorder

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
    }

    Column {
      id: column
      x: 1
      y: 1
      width: parent.width - 2

      Repeater {
        model: menu.rows

        Item {
          id: row
          required property var modelData
          required property int index
          readonly property bool current: index === menu.cursor
          width: column.width
          height: modelData.separator ? menu.theme.fontSize * 0.5 : menu.theme.fontSize * 2

          Rectangle {
            anchors.fill: parent
            visible: !row.modelData.separator && row.current
            color: menu.theme.selected
          }

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: menu.theme.fontSize * 0.75
            height: 1
            visible: row.modelData.separator
            color: menu.theme.panelBorder
          }

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.leftMargin: menu.theme.fontSize * 0.75
            anchors.right: keyName.left
            anchors.rightMargin: menu.theme.fontSize * 0.75
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: row.modelData.label
            color: !row.modelData.enabled ? menu.theme.muted : row.current ? menu.theme.selectedText : menu.theme.foreground
            font.family: menu.theme.fontFamily
            font.pixelSize: menu.theme.fontSize
          }

          Text {
            id: keyName
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.rightMargin: menu.theme.fontSize * 0.75
            anchors.verticalCenter: parent.verticalCenter
            text: row.modelData.key
            color: row.current && row.modelData.enabled ? menu.theme.selectedText : menu.theme.muted
            font.family: menu.theme.fontFamily
            font.pixelSize: menu.theme.fontSmall
          }

          MouseArea {
            anchors.fill: parent
            enabled: !row.modelData.separator && row.modelData.enabled
            hoverEnabled: true
            onEntered: menu.cursor = row.index
            onClicked: menu.choose(row.index)
          }
        }
      }
    }
  }
}
