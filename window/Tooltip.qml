import QtQuick

// A control's tooltip: its label and its key.
Rectangle {
  id: tip

  required property Theme theme
  required property string text
  property string keycap: ""

  implicitWidth: row.implicitWidth + theme.px(20)
  implicitHeight: theme.px(28)
  width: implicitWidth
  height: implicitHeight
  radius: theme.px(8)
  color: theme.elevated
  border.width: 1
  border.color: theme.borderStrong
  z: 100

  NumberAnimation on opacity { from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: tip.theme.px(8)

    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: tip.text
      color: tip.theme.textPrimary
      font.family: tip.theme.fontFamily
      font.pixelSize: tip.theme.px(12)
      font.weight: Font.Medium
    }

    Keycap {
      anchors.verticalCenter: parent.verticalCenter
      theme: tip.theme
      text: tip.keycap
    }
  }
}
