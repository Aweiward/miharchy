import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The M and its slash: icons/miharchy-symbolic.svg (paths pasted from icons/mark.py's output).
// The slash is red on the launcher icon. On the bar, slashColor defaults to color.
Item {
  id: root
  property real iconSize: Style.font.icon
  property color color: Commons.Color.foreground
  property color slashColor: color
  property color badgeColor: Commons.Color.urgent
  property bool warning: false

  width: iconSize
  height: iconSize
  implicitWidth: iconSize
  implicitHeight: iconSize

  Item {
    width: 48
    height: 48
    scale: root.iconSize / 48
    transformOrigin: Item.TopLeft

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: root.slashColor
        fillRule: ShapePath.WindingFill
        strokeColor: "transparent"
        strokeWidth: 0
        PathSvg { path: "M47.00 14.58L24.52 39.00L9.41 43.50Z" }
      }
      ShapePath {
        fillColor: root.color
        strokeColor: "transparent"
        strokeWidth: 0
        PathSvg { path: "M1.00 1.69L22.75 18.42L44.50 1.69L44.50 12.85L22.75 29.58L10.51 20.16L10.51 39.00L1.00 46.31ZM44.50 21.58L44.50 39.00L34.99 46.31L34.99 31.90Z" }
      }
    }
  }

  BorderSurface {
    visible: root.warning
    width: Math.max(7, parent.width * 0.38)
    height: width
    radius: 0
    color: root.badgeColor
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    borderSpec: Border.flat(Commons.Color.popups.background, 1)
    Text {
      textFormat: Text.PlainText
      anchors.centerIn: parent
      text: "!"
      color: Commons.Color.background
      font.family: Style.font.family
      font.pixelSize: Math.max(6, parent.height * 0.72)
      font.bold: true
    }
  }
}
