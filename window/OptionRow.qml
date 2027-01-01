import QtQuick

// A row of a panel: a check box or a radio button, a label, and a detail at
// the right. One click chooses it. The cursor's ring is inside the row, since
// the rows touch.
Clickable {
  id: row

  // "check", "radio" or "" for no mark.
  property string mark: ""
  // "on", "off", "exclude" (a filter turned around) or "some" (of many manga).
  property string value: "off"
  property string text: ""
  property string detail: ""
  property bool current: false
  readonly property bool on: value !== "off"

  implicitWidth: theme.px(280)
  implicitHeight: theme.px(32)
  radius: theme.px(6)
  hoverFill: theme.activeFill

  Rectangle {
    anchors.fill: parent
    visible: row.current
    color: "transparent"
    radius: row.radius
    border.width: 2
    border.color: row.theme.accent
  }

  Rectangle {
    id: box
    x: row.theme.px(8)
    anchors.verticalCenter: parent.verticalCenter
    visible: row.mark !== ""
    width: row.theme.px(16)
    height: width
    radius: row.mark === "radio" ? width / 2 : row.theme.px(4)
    color: row.on ? row.theme.accentFill : "transparent"
    border.width: row.on ? 0 : 1
    border.color: row.theme.textMuted

    Rectangle {
      anchors.centerIn: parent
      visible: row.on && row.mark === "radio"
      width: row.theme.px(6)
      height: width
      radius: width / 2
      color: row.theme.accentOn
    }

    Icon {
      anchors.centerIn: parent
      visible: row.on && row.mark === "check"
      name: ({ on: "check", exclude: "close", some: "minus" })[row.value] || ""
      color: row.theme.accentOn
      size: row.theme.px(12)
    }
  }

  Text {
    textFormat: Text.PlainText
    anchors.left: box.visible ? box.right : parent.left
    anchors.leftMargin: row.theme.px(10)
    anchors.right: side.left
    anchors.verticalCenter: parent.verticalCenter
    text: row.text
    elide: Text.ElideRight
    color: row.on || row.mark === "" ? row.theme.textPrimary : row.theme.textSecondary
    font.family: row.theme.fontFamily
    font.pixelSize: row.theme.px(13)
  }

  Text {
    id: side
    textFormat: Text.PlainText
    anchors.right: parent.right
    anchors.rightMargin: row.theme.px(10)
    anchors.verticalCenter: parent.verticalCenter
    text: row.detail
    color: row.theme.textSecondary
    font.family: row.theme.fontFamily
    font.pixelSize: row.theme.px(12)
    font.weight: Font.Medium
  }
}
