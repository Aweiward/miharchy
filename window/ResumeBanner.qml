import QtQuick
import QtQuick.Shapes

// The red band over a cover's lower edge: a rectangle and a triangle whose
// cut runs from top right to bottom left, like the logo's slash. The grid
// sets the width (the cover's, plus 8).
Clickable {
  id: banner

  // The chapter "Resume" would open, when the pane holds that manga; -1 otherwise.
  property real chapter: -1
  // The grid calls this when its cursor moves: a press within a double
  // click of that goes to the cover, so the banner never takes a second click.
  function cursorMoved() { guard.restart() }

  readonly property real tail: theme.px(16)
  readonly property var labels: chapter < 0 ? ["Resume"] : ["Resume chapter " + chapter, "Resume ch. " + chapter]
  // The longest label that fits, or "" for the icon alone.
  readonly property string label: {
    const room = width - tail - theme.px(34)
    for (let i = 0; i < labels.length; i++) if (metrics.font && metrics.advanceWidth(labels[i]) <= room) return labels[i]
    return ""
  }

  implicitWidth: theme.px(180)
  implicitHeight: theme.px(38)
  framed: false
  restFill: theme.accentFill
  hoverFill: theme.accentFillHover
  pressFill: theme.accentFillPressed
  command: "library.continue"
  tip: "Read the next unread chapter"
  holdOff: guard.running

  Timer { id: guard; interval: Application.styleHints.mouseDoubleClickInterval }

  FontMetrics {
    id: metrics
    font.family: banner.theme.fontFamily
    font.pixelSize: banner.theme.px(13)
    font.weight: Font.DemiBold
  }

  Rectangle {
    width: banner.width - banner.tail
    height: banner.height
    color: banner.fill
  }

  // 1 px under the rectangle, so no seam shows between them.
  Shape {
    x: banner.width - banner.tail - 1
    width: banner.tail + 1
    height: banner.height
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeWidth: -1
      fillColor: banner.fill
      startX: 0
      startY: 0
      PathLine { x: banner.tail + 1; y: 0 }
      PathLine { x: 1; y: banner.height }
      PathLine { x: 0; y: banner.height }
    }
  }

  Row {
    anchors.left: parent.left
    anchors.leftMargin: banner.theme.px(12)
    anchors.verticalCenter: parent.verticalCenter
    spacing: banner.theme.px(8)

    Icon {
      anchors.verticalCenter: parent.verticalCenter
      name: "play"
      color: banner.theme.accentOn
      size: banner.theme.px(14)
    }

    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      visible: text !== ""
      text: banner.label
      color: banner.theme.accentOn
      font: metrics.font
    }
  }
}
