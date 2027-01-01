import QtQuick

// A 34 x 34 button with an icon. Its tooltip is tip and the command's key.
Clickable {
  id: button

  property string icon: ""
  property real iconSize: theme.px(16)
  property color ink: selected ? theme.accent : hovered || down ? theme.textPrimary : theme.textSecondary

  implicitWidth: theme.px(34)
  implicitHeight: theme.px(34)

  Icon {
    anchors.centerIn: parent
    name: button.icon
    color: button.ink
    size: button.iconSize
  }
}
