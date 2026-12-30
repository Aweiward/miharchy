import QtQuick

// On or off; selected is "on". A click runs the command: the owner sets selected.
Clickable {
  id: toggle

  implicitWidth: theme.px(34)
  implicitHeight: theme.px(20)
  radius: height / 2
  restFill: theme.canvas
  hoverFill: theme.elevated
  pressFill: selected ? theme.accentFillPressed : theme.activeFill
  selectedFill: hovered ? theme.accentFillHover : theme.accentFill
  restBorder: selected ? "transparent" : theme.borderStrong
  hoverBorder: selected ? "transparent" : theme.textMuted

  Rectangle {
    width: toggle.height - toggle.theme.px(6)
    height: width
    radius: width / 2
    y: (toggle.height - height) / 2
    x: toggle.selected ? toggle.width - width - y : y
    color: toggle.selected ? toggle.theme.accentOn : toggle.theme.textSecondary
    Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
  }
}
