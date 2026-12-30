import QtQuick

// A badge on a cover or a list row (unread, downloaded, language): a pill,
// hidden without a text.
Rectangle {
  id: pill
  required property Theme theme
  property string text: ""
  property color ink: theme.accentOn
  visible: text !== ""
  width: visible ? Math.max(height, label.implicitWidth + theme.px(12)) : 0
  height: theme.px(18)
  radius: height / 2
  color: theme.accentFill

  Text {
    id: label
    textFormat: Text.PlainText
    anchors.centerIn: parent
    text: pill.text
    color: pill.ink
    font.family: pill.theme.fontFamily
    font.pixelSize: pill.theme.px(11)
    font.weight: Font.DemiBold
  }
}
