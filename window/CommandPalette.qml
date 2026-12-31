pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus

// The `:` command palette. Its field sends every key to `key` first, so the
// window's one dispatcher decides what Esc, Enter and the arrows do.
Rectangle {
  id: pal

  required property Theme theme
  property Item tipLayer: null
  property string query: ""
  readonly property var rows: Commands.paletteRows(query)
  property int cursor: 0
  // Built at first open so coldstart creates no panel, shadow or rows.
  property bool seen: false
  readonly property var panelItem: panelLoader.item
  property var presses: Menus.presses()

  signal key(var event)
  // A pointer click closed the palette; the window blocks clicks for one
  // double-click interval so a second press cannot land on the view behind it.
  signal pointerClosed()

  function open() {
    seen = true
    query = ""
    cursor = 0
    if (panelItem) {
      panelItem.reset()
    }
  }

  function currentRow() {
    return rows[cursor] || null
  }

  function choose(index) {
    if (!visible || !Menus.takes(presses, "palette.run", index, true)) return
    cursor = index
    key(Commands.enter())
    pointerClosed()
  }

  color: theme.scrim
  onVisibleChanged: if (visible) seen = true
  onRowsChanged: cursor = 0

  // Sees each press first and leaves it to what is under the pointer.
  MouseArea {
    anchors.fill: parent
    z: 100
    acceptedButtons: Qt.AllButtons
    onPressed: function(mouse) {
      Menus.pressed(pal.presses, mouse.x, mouse.y, Date.now(), Application.styleHints.mouseDoubleClickInterval, Application.styleHints.startDragDistance)
      mouse.accepted = false
    }
  }

  // A click outside the panel closes the palette as Esc does; right-clicks
  // and wheel events stay blocked so nothing underneath reacts.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
    onClicked: function(mouse) {
      if (mouse.button === Qt.LeftButton) {
        pal.key(Commands.escape())
        pal.pointerClosed()
      }
    }
  }

  Loader {
    id: panelLoader
    anchors.fill: parent
    active: pal.seen
    sourceComponent: Item {
      id: holder
      readonly property alias field: queryInput

      function reset() {
        queryInput.text = ""
        list.positionViewAtBeginning()
        queryInput.forceActiveFocus()
      }

      Connections {
        target: pal
        function onCursorChanged() {
          if (pal.cursor >= 0 && pal.cursor < list.count) list.positionViewAtIndex(pal.cursor, ListView.Contain)
        }
      }

      Panel {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(pal.theme.px(24), parent.height * 0.14)
        width: Math.min(parent.width - pal.theme.px(32), pal.theme.px(560))
        // Header (48) + field (34) + gap (10) + list + bottom margin (16).
        readonly property real listMax: Math.max(pal.theme.px(120), parent.height - y - pal.theme.px(128))
        readonly property real listWant: pal.rows.length > 0 ? pal.rows.length * pal.theme.px(36) : pal.theme.px(44)
        height: pal.theme.px(48 + 34 + 10 + 16) + Math.min(listMax, listWant)
        implicitHeight: 0
        theme: pal.theme
        title: "Commands"
        tipLayer: pal.tipLayer || pal
        onClosed: {
          pal.key(Commands.escape())
          pal.pointerClosed()
        }

        Field {
          id: searchFrame
          width: parent.width
          theme: pal.theme
          input: queryInput
          icon: "search"
          placeholder: "Type a command"
          tipLayer: pal.tipLayer || pal
          onCleared: {
            queryInput.text = ""
            queryInput.forceActiveFocus()
          }

          TextInput {
            id: queryInput
            anchors.fill: parent
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: pal.theme.textPrimary
            selectionColor: pal.theme.accentWash
            selectedTextColor: pal.theme.textPrimary
            font.family: pal.theme.fontFamily
            font.pixelSize: pal.theme.px(13)
            onTextChanged: pal.query = text
            Keys.onPressed: function(event) { pal.key(event) }
          }
        }

        ListView {
          id: list
          anchors.top: searchFrame.bottom
          anchors.topMargin: pal.theme.px(10)
          anchors.bottom: parent.bottom
          width: parent.width
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: pal.rows

          delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: index === pal.cursor
            width: list.width
            height: pal.theme.px(36)
            radius: pal.theme.px(6)
            color: current || over.hovered ? pal.theme.activeFill : "transparent"
            border.width: current ? 2 : 0
            border.color: pal.theme.accent

            HoverHandler { id: over }

            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(mouse) {
                if (mouse.button === Qt.LeftButton) pal.choose(row.index)
              }
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: pal.theme.px(10)
              anchors.right: caps.left
              anchors.rightMargin: pal.theme.px(8)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              text: row.modelData.title
              color: pal.theme.textPrimary
              font.family: pal.theme.fontFamily
              font.pixelSize: pal.theme.px(13)
              font.weight: Font.Medium
            }

            Row {
              id: caps
              anchors.right: parent.right
              anchors.rightMargin: pal.theme.px(10)
              anchors.verticalCenter: parent.verticalCenter
              spacing: pal.theme.px(4)

              Repeater {
                model: row.modelData.keys

                Keycap {
                  required property string modelData
                  theme: pal.theme
                  text: modelData
                  textColor: row.current ? pal.theme.textPrimary : pal.theme.textSecondary
                  fill: pal.theme.surface
                  outline: pal.theme.borderStrong
                }
              }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          anchors.centerIn: list
          visible: pal.rows.length === 0
          text: "No matching command"
          color: pal.theme.textMuted
          font.family: pal.theme.fontFamily
          font.pixelSize: pal.theme.px(13)
        }
      }
    }
  }
}
