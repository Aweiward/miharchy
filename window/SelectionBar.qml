pragma ComponentBehavior: Bound

import QtQuick
import "Library.js" as Library

// The selection bar (GLOSSARY.md): the Library's bulk actions while manga are
// selected, in the toolbar's place. While x or X is armed it is the confirm
// instead. Each button runs its command as the key does.
Rectangle {
  id: bar

  required property Theme theme
  property int count: 0
  // library.armed, and how many manga it acts on.
  property string armed: ""
  property int targets: 0
  property string scope: "library"
  property Item tipLayer: null

  signal key(var event)
  signal run(string id)
  // A click on "…", at x, y in window coordinates.
  signal more(real x, real y)

  readonly property var actions: [
    { id: "library.markRead", label: "Read", icon: "check" },
    { id: "library.markUnread", label: "Unread", icon: "unread" },
    { id: "library.download", label: "Download", icon: "downloads" },
    { id: "library.setCategories", label: "Categories", icon: "tag" },
    { id: "library.migrate", label: "Migrate", icon: "migrate" },
    { id: "library.remove", label: "Remove", icon: "trash", danger: true },
    { id: "library.selectAll", label: "All", icon: "selectAll" },
    { id: "library.invert", label: "Invert", icon: "invert" },
    { id: "library.clearSearch", label: "Clear", icon: "close" }
  ]
  // The words and the keys, the words alone, or icons: the most that fits.
  readonly property real words: metrics.font ? actions.reduce(function(sum, a) { return sum + Math.ceil(metrics.advanceWidth(a.label)) + theme.px(a.danger ? 48 : 24) }, 0) : 0
  // As wide as three digits at least, so a few more manga never change the tier.
  readonly property real counted: metrics.font ? Math.ceil(metrics.advanceWidth(String(count).padStart(3, "0") + " selected")) : 0
  readonly property real rest: counted + theme.px(12 * 2 + 32 + 4 * 11)
  // An icon's width: less when large text in a narrow window would push "…" out.
  readonly property real tile: Math.min(theme.px(32), Math.floor((width - counted - theme.px(12 * 2 + 4 + 4 * 9)) / (actions.length + 1)))
  readonly property bool worded: words + rest <= width
  readonly property bool keyed: words + rest + actions.length * theme.px(26) <= width

  radius: theme.px(8)
  color: theme.elevated
  border.width: 1
  border.color: theme.borderStrong

  FontMetrics {
    id: metrics
    font.family: bar.theme.fontFamily
    font.pixelSize: bar.theme.px(13)
    font.weight: Font.Medium
  }

  component Act: Button {
    theme: bar.theme
    height: bar.theme.px(32)
    radius: bar.theme.px(6)
    hoverFill: bar.theme.activeFill
    restBorder: "transparent"
    restFill: "transparent"
    scope: bar.scope
    tipLayer: bar.tipLayer
    onKey: function(event) { bar.key(event) }
    onRun: function(id) { bar.run(id) }
  }

  Text {
    id: label
    textFormat: Text.PlainText
    anchors.left: parent.left
    anchors.leftMargin: bar.theme.px(12)
    anchors.right: bar.armed ? confirm.left : undefined
    anchors.rightMargin: bar.theme.px(8)
    anchors.verticalCenter: parent.verticalCenter
    elide: Text.ElideRight
    text: bar.armed === "remove" ? "Remove " + Library.count(bar.targets) + (confirm.keyed ? " from the library?" : "?")
      : bar.armed ? "Delete the downloads of " + Library.count(bar.targets) + "?" : bar.count + " selected"
    color: bar.theme.textPrimary
    font.family: bar.theme.fontFamily
    font.pixelSize: bar.theme.px(13)
    font.weight: Font.DemiBold
  }

  Row {
    anchors.left: label.right
    anchors.leftMargin: bar.theme.px(12)
    anchors.verticalCenter: parent.verticalCenter
    spacing: bar.theme.px(4)
    visible: bar.armed === ""

    Repeater {
      model: bar.actions

      Act {
        required property var modelData
        width: bar.worded ? implicitWidth - theme.px(4) : bar.tile
        variant: modelData.danger ? "danger" : "secondary"
        restBorder: modelData.danger ? theme.urgent : "transparent"
        text: bar.worded ? modelData.label : ""
        icon: bar.worded && !modelData.danger ? "" : modelData.icon
        showKey: bar.keyed
        tip: bar.keyed ? "" : modelData.label
        command: modelData.id
      }
    }

    IconButton {
      id: moreButton
      theme: bar.theme
      width: bar.worded ? bar.theme.px(32) : bar.tile
      height: bar.theme.px(32)
      icon: "more"
      tip: "More"
      tipLayer: bar.tipLayer
      hoverFill: bar.theme.activeFill
      onClicked: {
        const at = mapToItem(null, 0, height + 4)
        bar.more(at.x, at.y)
      }
    }
  }

  Row {
    id: confirm
    anchors.right: parent.right
    anchors.rightMargin: bar.theme.px(4)
    anchors.verticalCenter: parent.verticalCenter
    spacing: bar.theme.px(6)
    visible: bar.armed !== ""
    readonly property bool keyed: bar.width >= bar.theme.px(800)

    Act {
      variant: "danger"
      restBorder: theme.urgent
      icon: "trash"
      text: bar.armed === "delete" ? "Delete downloads" : "Remove"
      showKey: confirm.keyed
      command: bar.armed === "delete" ? "library.deleteDownloads" : "library.remove"
    }

    Act {
      visible: bar.armed === "remove"
      variant: "danger"
      restBorder: theme.urgent
      icon: "trash"
      text: "Remove and delete downloads"
      showKey: confirm.keyed
      command: "library.removeWithDownloads"
    }

    // Esc with no selection quits the window, so an armed X takes the command, not the key.
    Act {
      restBorder: theme.borderStrong
      text: "Keep"
      showKey: confirm.keyed && bar.armed === "remove"
      command: "library.disarm"
    }
  }
}
