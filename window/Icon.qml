import QtQuick
import QtQuick.Shapes
import "Icons.js" as Icons

// One icon of Icons.js, by name.
Item {
  id: icon

  property string name: ""
  property color color
  property real size: 16

  implicitWidth: size
  implicitHeight: size

  Shape {
    width: 24
    height: 24
    scale: icon.size / 24
    transformOrigin: Item.TopLeft
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeColor: icon.color
      strokeWidth: 1.85
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      PathSvg { path: Icons.PATHS[icon.name] || "" }
    }
  }
}
