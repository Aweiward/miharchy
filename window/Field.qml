import QtQuick

// The frame of a text field: an icon, the view's own TextInput, and a clear
// button. Key handling stays in the view.
Item {
  id: field

  required property Theme theme
  // The view's TextInput, a child of this Field.
  property TextInput input: null
  property string icon: ""
  property string placeholder: ""
  property bool disabled: false
  property bool hovered: hover.hovered && !disabled
  property bool focused: !!input && input.activeFocus
  default property alias content: holder.data

  // The clear button, as any control: cleared(), then the command's key or id.
  property string clearCommand: ""
  property string scope: ""
  property Item tipLayer: null
  signal cleared()
  signal key(var event)
  signal run(string id)

  implicitWidth: theme.px(220)
  implicitHeight: theme.px(34)
  opacity: disabled ? 0.4 : 1
  enabled: !disabled

  HoverHandler { id: hover }

  Rectangle {
    anchors.fill: parent
    radius: field.theme.px(6)
    color: field.hovered && !field.focused ? field.theme.elevated : field.theme.surface
    border.width: field.focused ? 2 : 1
    border.color: field.focused ? field.theme.accent : field.theme.borderSubtle
  }

  // A click on the frame focuses the field too.
  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.IBeamCursor
    onClicked: if (field.input) field.input.forceActiveFocus()
  }

  Icon {
    id: glyph
    anchors.left: parent.left
    anchors.leftMargin: field.theme.px(10)
    anchors.verticalCenter: parent.verticalCenter
    visible: field.icon !== ""
    name: field.icon
    color: field.theme.textMuted
    size: field.theme.px(14)
  }

  Item {
    id: holder
    anchors.fill: parent
    anchors.leftMargin: field.theme.px(glyph.visible ? 32 : 10)
    anchors.rightMargin: field.theme.px(clear.visible ? 32 : 10)
    clip: true
  }

  Text {
    textFormat: Text.PlainText
    anchors.fill: holder
    verticalAlignment: Text.AlignVCenter
    visible: !!field.input && field.input.text === "" && field.input.preeditText === ""
    text: field.placeholder
    color: field.theme.textMuted
    elide: Text.ElideRight
    font.family: field.theme.fontFamily
    font.pixelSize: field.theme.px(13)
  }

  IconButton {
    id: clear
    anchors.right: parent.right
    anchors.rightMargin: field.theme.px(4)
    anchors.verticalCenter: parent.verticalCenter
    width: field.theme.px(26)
    height: width
    radius: field.theme.px(6)
    visible: !!field.input && field.input.text !== "" && !field.disabled
    theme: field.theme
    icon: "close"
    iconSize: field.theme.px(14)
    tip: "Clear"
    tipLayer: field.tipLayer
    command: field.clearCommand
    scope: field.scope
    onClicked: field.cleared()
    onKey: function(event) { field.key(event) }
    onRun: function(id) { field.run(id) }
  }
}
