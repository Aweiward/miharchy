import QtQuick

// A 34 x 34 button with an icon. Its tooltip is tip and the command's key.
Clickable {
  id: button

  property string icon: ""
  property real iconSize: theme.px(16)

  implicitWidth: theme.px(34)
  implicitHeight: theme.px(34)

  Icon {
    anchors.centerIn: parent
    name: button.icon
    color: button.selected ? button.theme.accent : button.hovered || button.down ? button.theme.textPrimary : button.theme.textSecondary
    size: button.iconSize
  }
}
