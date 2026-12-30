import QtQuick

// A category, filter, toggle or segment chip, with an optional count.
// selected is "on".
Clickable {
  id: chip

  // "category", "filter", "toggle" or "segment".
  property string kind: "filter"
  property string text: ""
  // -1 shows no count.
  property int count: -1
  // A category or a segment fills when on; a filter or a toggle washes and checks.
  readonly property bool filled: kind === "category" || kind === "segment"
  readonly property color ink: selected && filled ? theme.canvas : selected || hovered || down ? theme.textPrimary : theme.textSecondary

  radius: filled ? height / 2 : theme.px(6)
  restFill: theme.surface
  restBorder: theme.borderSubtle
  selectedFill: filled ? theme.textPrimary : theme.accentWash

  implicitWidth: row.implicitWidth + theme.px(24)
  implicitHeight: theme.px(32)

  Row {
    id: row
    anchors.centerIn: parent
    spacing: chip.theme.px(6)

    Icon {
      anchors.verticalCenter: parent.verticalCenter
      visible: chip.selected && !chip.filled
      name: "check"
      color: chip.theme.accent
      size: chip.theme.px(14)
    }

    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, chip.theme.px(140))
      elide: Text.ElideRight
      text: chip.text
      color: chip.ink
      font.family: chip.theme.fontFamily
      font.pixelSize: chip.theme.px(12)
      font.weight: Font.Medium
    }

    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      visible: chip.count >= 0
      text: chip.count
      color: chip.selected && chip.filled ? chip.theme.canvas : chip.theme.textMuted
      font.family: chip.theme.fontFamily
      font.pixelSize: chip.theme.px(11)
      font.weight: Font.DemiBold
    }
  }
}
