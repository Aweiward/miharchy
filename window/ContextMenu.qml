pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "Menus.js" as Menus

// The context menu (GLOSSARY.md): the rows Menus.items() gives for a cover
// or a chapter, at a point of the window, over the views. Main.qml hosts one
// and runs what chosen() names through its own run(), as a key would. The
// keys (menu.*) come through Main.qml's one key path, to run().
Item {
  id: menu

  required property Theme theme
  property bool open: false
  property bool blocked: false
  property string kind: ""
  property var context: ({})
  property var rows: []
  property int cursor: -1
  property point at: Qt.point(0, 0)
  // Built at first open so coldstart creates no menu box or shadow.
  property bool seen: false

  // The command ids to run, in order (Menus.plan).
  signal chosen(var ids)
  // A pointer click (row choice or outside press) closed the menu at x, y (menu coords).
  signal pointerClosed(real x, real y)

  visible: open
  // A resize moves what the menu was opened on.
  onWidthChanged: close()
  onHeightChanged: close()
  onOpenChanged: if (open) seen = true

  // x and y are window coordinates, as Item.mapToItem(null, ...) gives them.
  function show(of, state, x, y) {
    kind = of
    context = state
    rows = Menus.items(of, state)
    cursor = Menus.first(rows)
    at = mapFromItem(null, x, y)
    seen = true
    open = true
  }

  function close() {
    open = false
  }

  function choose(index) {
    if (!open || blocked) return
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

  // A click, right-click or wheel outside the menu closes it and goes no further.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    // Nothing behind the menu shows a hover or a tooltip.
    hoverEnabled: true
    onPressed: function(mouse) {
      if (menu.blocked) return
      menu.close()
      menu.pointerClosed(mouse.x, mouse.y)
    }
    onWheel: function(wheel) { wheel.accepted = true }
  }

  Loader {
    anchors.fill: parent
    active: menu.seen
    sourceComponent: Item {
      id: boxLayer

      readonly property var spot: Menus.place(menu.at.x, menu.at.y, box.width, box.height, menu.width, menu.height)

      RectangularShadow {
        anchors.fill: box
        offset.y: 16
        blur: 40
        radius: box.radius
        color: Qt.rgba(0, 0, 0, 0.62)
      }

      Rectangle {
        id: box
        x: boxLayer.spot.x
        y: boxLayer.spot.y
        width: menu.theme.px(268)
        height: column.height + menu.theme.px(12)
        radius: menu.theme.px(12)
        color: menu.theme.elevated
        border.width: 1
        border.color: menu.theme.borderStrong

        // Nothing on separators, disabled rows or padding reaches beneath.
        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.AllButtons
          hoverEnabled: true
          onWheel: function(wheel) { wheel.accepted = true }
        }

        Column {
          id: column
          x: menu.theme.px(6)
          y: menu.theme.px(6)
          width: parent.width - menu.theme.px(12)

          Repeater {
            model: menu.rows

            Item {
              id: row
              required property var modelData
              required property int index
              readonly property bool current: index === menu.cursor
              readonly property bool active: !modelData.separator && !!modelData.enabled
              readonly property bool urgent: !!modelData.danger
              width: column.width
              height: modelData.separator ? menu.theme.px(9) : menu.theme.px(36)

              Rectangle {
                anchors.fill: parent
                visible: !row.modelData.separator && row.current
                radius: menu.theme.px(6)
                color: menu.theme.activeFill
                border.width: 2
                border.color: menu.theme.accent
              }

              Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: menu.theme.px(8)
                anchors.rightMargin: menu.theme.px(8)
                height: 1
                visible: row.modelData.separator
                color: menu.theme.borderSubtle
              }

              Icon {
                id: glyph
                anchors.left: parent.left
                anchors.leftMargin: menu.theme.px(10)
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.modelData.separator && !!row.modelData.icon
                name: row.modelData.icon || ""
                size: menu.theme.px(15)
                opacity: row.active ? 1 : 0.4
                color: !row.active ? menu.theme.textMuted : row.urgent ? menu.theme.urgent : row.current ? menu.theme.textPrimary : menu.theme.textSecondary
              }

              Text {
                textFormat: Text.PlainText
                anchors.left: glyph.visible ? glyph.right : parent.left
                anchors.leftMargin: menu.theme.px(10)
                anchors.right: keyCap.visible ? keyCap.left : parent.right
                anchors.rightMargin: menu.theme.px(8)
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.modelData.separator
                elide: Text.ElideRight
                text: row.modelData.label
                opacity: row.active ? 1 : 0.4
                color: !row.active ? menu.theme.textMuted : row.urgent ? menu.theme.urgent : menu.theme.textPrimary
                font.family: menu.theme.fontFamily
                font.pixelSize: menu.theme.px(13)
                font.weight: Font.Medium
              }

              Keycap {
                id: keyCap
                anchors.right: parent.right
                anchors.rightMargin: menu.theme.px(10)
                anchors.verticalCenter: parent.verticalCenter
                theme: menu.theme
                text: !row.modelData.separator ? (row.modelData.key || "") : ""
                opacity: row.active ? 1 : 0.4
                textColor: row.current && row.active ? menu.theme.textPrimary : menu.theme.textSecondary
                fill: menu.theme.surface
                outline: menu.theme.borderStrong
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                enabled: row.active
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true
                cursorShape: row.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                onEntered: if (!menu.blocked) menu.cursor = row.index
                onClicked: function(mouse) {
                  if (mouse.button !== Qt.LeftButton || menu.blocked) return
                  const pt = rowMouse.mapToItem(menu, mouse.x, mouse.y)
                  menu.pointerClosed(pt.x, pt.y)
                  menu.choose(row.index)
                }
              }
            }
          }
        }
      }
    }
  }
}
