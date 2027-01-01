import QtQuick

// A key's name in a small box, as on buttons, tooltips and the hint bar.
Rectangle {
  id: cap

  required property Theme theme
  property string text: ""
  property color textColor: theme.textSecondary
  property color fill: theme.surface
  property color outline: theme.borderStrong

  visible: text !== ""
  // From the text, not visible: a hidden parent must not change the width.
  implicitWidth: text !== "" ? Math.max(implicitHeight, label.implicitWidth + theme.px(8)) : 0
  implicitHeight: theme.px(16)
  radius: theme.px(4)
  color: fill
  border.width: 1
  border.color: cap.outline

  Text {
    id: label
    textFormat: Text.PlainText
    anchors.centerIn: parent
    text: cap.text
    color: cap.textColor
    font.family: cap.theme.fontFamily
    font.pixelSize: cap.theme.px(11)
    font.weight: Font.DemiBold
  }
}
