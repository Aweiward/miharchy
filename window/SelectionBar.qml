pragma ComponentBehavior: Bound

import QtQuick

// The selection bar (GLOSSARY.md): a row of the Library's bulk actions while
// manga are selected, in the toolbar's place. Each part is a hint part, so a
// click sends its key through the window's one key path, as the hint bar's
// do. compact: the keys alone, for a window too narrow for the words.
Item {
  id: bar

  required property Theme theme
  property int count: 0
  property bool compact: false
  property real maxWidth: Infinity

  signal key(var event)

  width: hints.width
  height: count > 0 ? theme.fontSize * 2.5 : 0
  visible: count > 0

  HintBar {
    id: hints
    anchors.bottom: parent.bottom
    maxWidth: bar.maxWidth
    theme: bar.theme
    plain: true
    scope: "library"
    text: bar.count > 0 ? (bar.compact ? bar.count + " selected   R   U   d   C   M   esc" : bar.count + " selected   R read   U unread   d download   C categories   M migrate   esc clear") : ""
    onKey: function(event) { bar.key(event) }
  }
}
