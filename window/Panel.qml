import QtQuick
import QtQuick.Effects

// The frame of a side panel, menu or dialog: a header with a close button,
// at elevation 2. It takes the clicks and the wheel, so none reach beneath.
Item {
  id: panel

  required property Theme theme
  property string title: ""
  // What the title is about, beside it.
  property string subtitle: ""
  default property alias content: body.data
  readonly property alias closeButton: close

  property string closeCommand: ""
  property string scope: ""
  property Item tipLayer: null
  signal closed()
  signal key(var event)
  signal run(string id)

  implicitWidth: theme.px(320)
  implicitHeight: head.height + body.childrenRect.height + theme.px(16)

  RectangularShadow {
    anchors.fill: frame
    offset.y: 16
    blur: 40
    radius: frame.radius
    color: Qt.rgba(0, 0, 0, 0.62)
  }

  Rectangle {
    id: frame
    anchors.fill: parent
    radius: panel.theme.px(12)
    color: panel.theme.elevated
    border.width: 1
    border.color: panel.theme.borderStrong
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  Item {
    id: head
    width: parent.width
    height: panel.theme.px(48)

    Text {
      id: name
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.leftMargin: panel.theme.px(16)
      width: Math.min(implicitWidth, close.x - x)
      anchors.verticalCenter: parent.verticalCenter
      text: panel.title
      elide: Text.ElideRight
      color: panel.theme.textPrimary
      font.family: panel.theme.fontFamily
      font.pixelSize: panel.theme.px(15)
      font.weight: Font.DemiBold
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: name.right
      anchors.leftMargin: panel.theme.px(8)
      anchors.right: close.left
      anchors.baseline: name.baseline
      visible: text !== ""
      text: panel.subtitle
      elide: Text.ElideRight
      color: panel.theme.textMuted
      font.family: panel.theme.fontFamily
      font.pixelSize: panel.theme.px(12)
    }

    IconButton {
      id: close
      anchors.right: parent.right
      anchors.rightMargin: panel.theme.px(8)
      anchors.verticalCenter: parent.verticalCenter
      theme: panel.theme
      icon: "close"
      tip: "Close"
      tipLayer: panel.tipLayer
      hoverFill: panel.theme.activeFill
      command: panel.closeCommand
      scope: panel.scope
      onClicked: panel.closed()
      onKey: function(event) { panel.key(event) }
      onRun: function(id) { panel.run(id) }
    }
  }

  Item {
    id: body
    anchors.top: head.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.leftMargin: panel.theme.px(16)
    anchors.rightMargin: panel.theme.px(16)
    anchors.bottomMargin: panel.theme.px(16)
  }
}
