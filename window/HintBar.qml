pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Hints.js" as Hints
import "Menus.js" as Menus

// The key hints: each part is a keycap and a label, and a part that takes a
// click sends its key through the same path as the keyboard
// (Commands.hintParts decides which parts). It is one line as wide as its
// parts, up to maxWidth; past that they wrap to a second line, and the rest
// fold behind "More".
Item {
  id: bar

  required property Theme theme
  property string text: ""
  property color color: theme.textMuted
  property int pixelSize: theme.fontSmall
  property real maxWidth: Infinity
  // The command scope the hint's keys run in, for keys.json's rebound keys
  // (Commands.hintText); "" keeps the text as written.
  required property string scope
  // Text alone, three spaces apart: the selection bar, until its redesign.
  property bool plain: false

  signal key(var event)

  // The command a key runs now. A bar that has it drops a double click's
  // second press as the list screens do (Menus.takes); confirming: a two-press
  // confirm waits, so Enter is a one-shot too.
  property var commandOf: null
  property bool confirming: false
  property var presses: Menus.presses()

  function send(event) {
    if (commandOf && !Menus.takes(presses, commandOf(event), undefined, confirming && event.key === Qt.Key_Return)) return
    key(event)
  }

  // Only a bar that shows makes its parts: most bars sit in closed overlays,
  // and start-up would build them all. visible is true in every item until the
  // window is made, so ready waits for that. keys.json binds after the bars are
  // made, and a bar hidden then reads it when it shows.
  property bool ready: false
  Component.onCompleted: ready = true

  readonly property var parts: ready && visible ? Commands.hintParts(Commands.hintText(text, scope)) : []
  // The parts before the first one with a key are a note or an error.
  readonly property int noteCount: {
    const first = parts.findIndex(function(p) { return Hints.split(p.text).keys !== "" })
    return first < 0 ? parts.length : first
  }

  property bool expanded: false
  onScopeChanged: expanded = false

  readonly property real partHeight: plain ? Math.ceil(metrics.height) : Math.max(theme.px(18), Math.ceil(pixelSize * 1.3))
  readonly property real gap: plain && metrics.font ? metrics.advanceWidth("   ") : theme.px(6)
  readonly property real lineGap: theme.px(2)

  // A new hint keeps the parts it has and sets their texts: it changes a few
  // times before the first frame, and with every move between views.
  onPartsChanged: {
    while (slots.count < parts.length) slots.append({ slot: slots.count })
    if (slots.count > parts.length) slots.remove(parts.length, slots.count - parts.length)
    made = slots.count
  }
  // How many parts are made. Set once they all are: a step per part would
  // place every part again for each one.
  property int made: 0
  readonly property var widths: {
    const all = []
    for (let i = 0; i < made; i++) all.push(items.itemAt(i) ? items.itemAt(i).implicitWidth : 0)
    return all
  }
  readonly property var placed: Hints.fold(widths, width, gap, more.implicitWidth, expanded)

  implicitWidth: Math.ceil(widths.reduce(function(sum, w) { return sum + w + gap }, 0) - (widths.length ? gap : 0))
  implicitHeight: placed.lines * partHeight + Math.max(0, placed.lines - 1) * lineGap
  width: Math.min(maxWidth, implicitWidth)

  FontMetrics {
    id: metrics
    font.family: bar.theme.fontFamily
    font.pixelSize: bar.pixelSize
  }

  component Part: Item {
    id: part
    property string keys: ""
    property string label: ""
    property color labelColor: bar.color
    property bool clickable: false
    property var place: null
    readonly property bool hovered: area.containsMouse
    readonly property color fill: !bar.plain && (area.pressed || hovered) ? bar.theme.activeFill : "transparent"
    signal clicked()

    visible: place !== null
    x: place ? place.x : 0
    y: place ? place.line * (bar.partHeight + bar.lineGap) : 0
    // A note has no key and no hover fill, so no padding: it lines up with the text above.
    property real pad: !bar.plain && (keys !== "" || clickable) ? bar.theme.px(4) : 0
    implicitWidth: cap.implicitWidth + name.implicitWidth + (keys !== "" && label !== "" ? bar.theme.px(4) : 0) + pad * 2
    width: implicitWidth
    height: bar.partHeight

    Rectangle {
      anchors.fill: parent
      radius: bar.theme.px(6)
      color: part.fill
      border.width: area.pressed && !bar.plain ? 1 : 0
      border.color: bar.theme.borderStrong
    }

    Keycap {
      id: cap
      x: part.pad
      anchors.verticalCenter: parent.verticalCenter
      theme: bar.theme
      text: part.keys
      textColor: bar.color === bar.theme.textMuted ? bar.theme.textSecondary : bar.color
    }

    Text {
      id: name
      textFormat: Text.PlainText
      anchors.right: parent.right
      anchors.rightMargin: part.pad
      anchors.verticalCenter: parent.verticalCenter
      text: part.label
      color: part.hovered ? bar.theme.textPrimary : part.labelColor
      font.family: bar.theme.fontFamily
      font.pixelSize: bar.pixelSize
    }

    MouseArea {
      id: area
      anchors.fill: parent
      enabled: part.clickable
      hoverEnabled: true
      cursorShape: part.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: part.clicked()
    }
  }

  Repeater {
    id: items
    model: ListModel { id: slots }

    Part {
      required property int index
      readonly property var modelData: bar.parts[index] || { text: "", key: null }
      readonly property var halves: bar.plain ? { keys: "", label: modelData.text } : Hints.split(modelData.text)
      keys: halves.keys
      label: halves.label
      // A bar with its own color (an accent) keeps it for a note too.
      labelColor: !bar.plain && index < bar.noteCount && bar.color === bar.theme.textMuted ? bar.theme.textPrimary : bar.color
      clickable: modelData.key !== null
      place: bar.placed.places[index] || null
      onClicked: bar.send(Object.assign({}, modelData.key))
    }
  }

  // Sees each press first and leaves it to the key under the pointer. In
  // window coordinates: a new hint can move the bar.
  MouseArea {
    anchors.fill: parent
    z: 100
    visible: bar.commandOf !== null
    onPressed: function(mouse) {
      const at = mapToItem(null, mouse.x, mouse.y)
      Menus.pressed(bar.presses, at.x, at.y, Date.now(), Application.styleHints.mouseDoubleClickInterval, Application.styleHints.startDragDistance)
      mouse.accepted = false
    }
  }

  Part {
    id: more
    label: bar.expanded ? "Less" : "More"
    labelColor: bar.theme.textSecondary
    clickable: true
    place: bar.placed.more
    onClicked: bar.expanded = !bar.expanded

    Rectangle {
      anchors.fill: parent
      radius: bar.theme.px(6)
      color: "transparent"
      border.width: 1
      border.color: bar.theme.borderStrong
    }
  }
}
