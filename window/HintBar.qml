pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Hints.js" as Hints

// The key hints: each part is a keycap and a label, and a part that takes a
// click sends its key through the same path as the keyboard
// (Commands.hintParts decides which parts). It is one line as wide as its
// parts, up to maxWidth; past that they wrap to a second line, and the rest
// fold behind "More".
Item {
  id: bar

  required property Theme theme
  property string text: ""
  property color color: theme.muted
  property int pixelSize: theme.fontSmall
  property real maxWidth: Infinity
  // The command scope the hint's keys run in, for keys.json's rebound keys
  // (Commands.hintText); "" keeps the text as written.
  required property string scope
  // Text alone, three spaces apart: the selection bar, until its redesign.
  property bool plain: false

  signal key(var event)

  // visible too: keys.json binds after the bars are made, and a bar hidden
  // then reads it when it shows.
  readonly property var parts: Commands.hintParts(Commands.hintText(text, visible ? scope : ""))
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

  // Bumped when the repeater's items change, which a binding does not see.
  property int made: 0
  readonly property var widths: {
    const all = []
    for (let i = 0; made >= 0 && i < items.count; i++) all.push(items.itemAt(i) ? items.itemAt(i).implicitWidth : 0)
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
      textColor: bar.color === bar.theme.muted ? bar.theme.textSecondary : bar.color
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
    model: bar.parts
    onItemAdded: bar.made++
    onItemRemoved: bar.made++

    Part {
      required property var modelData
      required property int index
      readonly property var halves: bar.plain ? { keys: "", label: modelData.text } : Hints.split(modelData.text)
      keys: halves.keys
      label: halves.label
      // A bar with its own color (an accent) keeps it for a note too.
      labelColor: !bar.plain && index < bar.noteCount && bar.color === bar.theme.muted ? bar.theme.textPrimary : bar.color
      clickable: modelData.key !== null
      place: bar.placed.places[index] || null
      onClicked: bar.key(Object.assign({}, modelData.key))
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
