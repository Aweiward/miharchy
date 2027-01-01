pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus

// The base of every control (SPEC.md section 3): the hover, pressed,
// selected, keyboard cursor and disabled states, the tooltip, and the one
// click path. It never takes focus: Tab already means "next category".
Item {
  id: control

  required property Theme theme

  // The command a click runs, and the scope its key runs in (Commands.press).
  // With a key there, key() hands it to handleKey; with none, run() the id.
  property string command: ""
  property string scope: ""
  signal key(var event)
  signal run(string id)
  signal clicked()

  property bool hovered: area.containsMouse && !disabled
  property bool down: area.pressed && !disabled
  property bool selected: false
  // The keyboard cursor. cursorColor drops to theme.cursorIdle while the pane has the keys.
  property bool cursor: false
  property color cursorColor: theme.accent
  property bool disabled: false
  // Why it is disabled, for the tooltip.
  property string reason: ""
  // A press while holdOff is true goes to what lies beneath.
  property bool holdOff: false

  property color restFill: "transparent"
  property color hoverFill: theme.elevated
  property color pressFill: theme.activeFill
  property color selectedFill: theme.accentWash
  // The fill now; the background fades to it.
  readonly property color fill: down ? pressFill : selected ? selectedFill : hovered ? hoverFill : restFill
  property color restBorder: "transparent"
  // The border on a selected control under the pointer, whose fill cannot show
  // the hover. Elsewhere hover is a fill step only: an Omarchy theme's
  // borderStrong can be the accent, the cursor ring's color.
  property color hoverBorder: theme.borderStrong
  property real radius: theme.px(8)
  // false for a control that draws its own shape in fill.
  property bool framed: true

  // The tooltip: tip and the command's key, or reason. tipLayer is the item
  // that holds it, so no view clips it; the window's content item without one.
  property string tip: ""
  property Item tipLayer: null
  // To the control's right instead: the rail, whose next item is below.
  property bool tipBeside: false
  readonly property string tipText: disabled && reason !== "" ? reason : tip
  // Read as the tooltip shows: keys.json binds after the control is made.
  readonly property string tipKey: disabled || !tipShown ? "" : Menus.keyOf(command)
  property bool tipShown: false

  // The command as it was at the click: what clicked() does can change it.
  function activate() {
    const id = command
    clicked()
    if (id === "") return
    const event = Commands.press(id, scope)
    if (event) key(event)
    else run(id)
  }

  opacity: disabled ? 0.4 : 1

  Rectangle {
    anchors.fill: parent
    visible: control.framed
    radius: control.radius
    color: control.fill
    border.width: 1
    border.color: control.hovered && control.selected ? control.hoverBorder : control.restBorder
    Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
  }

  // The ring, 2 px wide and 2 px outside the control.
  Rectangle {
    anchors.fill: parent
    anchors.margins: -4
    visible: control.cursor
    color: "transparent"
    radius: control.radius + 4
    border.width: 2
    border.color: control.cursorColor
  }

  MouseArea {
    id: area
    anchors.fill: parent
    z: 1
    hoverEnabled: true
    cursorShape: control.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
    onPressed: function(mouse) { mouse.accepted = !control.holdOff; control.tipShown = false }
    onContainsMouseChanged: if (!containsMouse) control.tipShown = false
    onClicked: if (!control.disabled) control.activate()
  }

  Timer {
    interval: 420
    running: area.containsMouse && !area.pressed && control.tipText !== ""
    onTriggered: control.tipShown = true
  }

  Loader {
    active: control.tipShown
    sourceComponent: Tooltip {
      id: bubble
      theme: control.theme
      text: control.tipText
      keycap: control.tipKey
      parent: control.tipLayer || control.Window.contentItem
      // Below the control, above it at the bottom edge, inside the layer; or beside it.
      readonly property point at: parent ? control.mapToItem(parent, control.width / 2, 0) : Qt.point(0, 0)
      x: control.tipBeside ? at.x + control.width / 2 + 8 : Math.max(4, Math.min(at.x - width / 2, (parent ? parent.width : 0) - width - 4))
      y: control.tipBeside ? at.y + (control.height - height) / 2
        : parent && at.y + control.height + height + 8 > parent.height ? at.y - height - 6 : at.y + control.height + 6
    }
  }
}
