import QtQuick
import "Menus.js" as Menus

// A labeled button: primary (filled), secondary, or danger (an outline with
// an icon and a verb, never filled).
Clickable {
  id: button

  property string variant: "secondary"
  property string text: ""
  property string icon: ""
  property bool showKey: false
  readonly property bool primary: variant === "primary"
  readonly property color ink: primary ? theme.accentOn : variant === "danger" ? theme.urgent : theme.textPrimary

  restFill: primary ? theme.accentFill : variant === "danger" ? "transparent" : theme.surface
  hoverFill: primary ? theme.accentFillHover : theme.elevated
  pressFill: primary ? theme.accentFillPressed : theme.activeFill
  // A wash would put accentOn on a dark fill.
  selectedFill: primary ? theme.accentFill : theme.accentWash
  restBorder: primary ? "transparent" : variant === "danger" ? theme.urgent : theme.borderSubtle
  hoverBorder: primary ? "transparent" : variant === "danger" ? theme.urgent : theme.borderStrong
  // scope too: the owner passes it once keys.json is bound, as to HintBar.
  readonly property string keyName: showKey && scope !== null && visible ? Menus.keyOf(command) : ""

  implicitWidth: row.implicitWidth + theme.px(28)
  implicitHeight: theme.px(primary ? 40 : 34)

  Row {
    id: row
    anchors.centerIn: parent
    spacing: button.theme.px(8)

    Icon {
      anchors.verticalCenter: parent.verticalCenter
      visible: button.icon !== ""
      name: button.icon
      color: button.ink
      size: button.theme.px(16)
    }

    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: button.text
      color: button.ink
      font.family: button.theme.fontFamily
      font.pixelSize: button.theme.px(13)
      font.weight: button.primary ? Font.DemiBold : Font.Medium
    }

    Keycap {
      anchors.verticalCenter: parent.verticalCenter
      theme: button.theme
      text: button.keyName
      textColor: button.primary ? button.theme.accentOn : button.theme.textSecondary
      fill: button.primary ? "transparent" : button.theme.canvas
      outline: button.primary ? button.theme.fillOutline : button.theme.borderStrong
    }
  }
}
