pragma ComponentBehavior: Bound

import QtQuick

// The selection bar (GLOSSARY.md): a row of the Library's bulk actions while
// manga are selected. Each part is a hint part, so a click sends its key
// through the window's one key path, as the hint bar's do.
Item {
  id: bar

  required property Theme theme
  property int count: 0

  signal key(var event)

  height: count > 0 ? theme.fontSize * 2 : 0
  visible: count > 0

  HintBar {
    anchors.verticalCenter: parent.verticalCenter
    maxWidth: bar.width
    theme: bar.theme
    scope: "library"
    text: bar.count + " selected   R read   U unread   d download   C categories   M migrate   esc clear"
    onKey: function(event) { bar.key(event) }
  }
}
