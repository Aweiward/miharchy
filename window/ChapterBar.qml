pragma ComponentBehavior: Bound

import QtQuick

// The line over the manga page's and the pane's chapters: the counts, Select
// and Filter & sort. While chapters are selected it is their selection bar
// (GLOSSARY.md), and while a or x is armed the confirm. Each button runs its
// command as the key does.
Item {
  id: bar

  required property Theme theme
  property color accent: theme.accent
  property string counts: ""
  // The pane, or a short window's half column.
  property bool narrow: false
  property bool selecting: false
  property int selected: 0
  // "remove" (the manga), "delete" (the downloads of doomed chapters), or "".
  property string armed: ""
  property int doomed: 0
  property bool offered: true
  property string scope: ""
  property Item tipLayer: null

  signal key(var event)
  signal run(string id)

  readonly property var actions: [
    { id: "manga.markRead", label: "Read", icon: "check" },
    { id: "manga.markUnread", label: "Unread", icon: "unread" },
    { id: "manga.bookmark", label: "Bookmark", icon: "bookmark" }
  ].concat(offered ? [
    { id: "manga.download", label: "Download", icon: "downloads" },
    { id: "manga.deleteDownload", label: "Delete download", icon: "trash", danger: true }
  ] : []).concat([
    { id: "manga.selectAll", label: "All", icon: "selectAll" },
    { id: "manga.invert", label: "Invert", icon: "invert" },
    { id: "manga.selectEnd", label: "Clear", icon: "close" }
  ])

  // The confirm can appear under the pointer that armed it: the second press
  // of a double click must not answer it.
  onArmedChanged: if (armed !== "") settle.restart()
  Timer {
    id: settle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  component Act: Button {
    theme: bar.theme
    height: bar.theme.px(32)
    radius: bar.theme.px(6)
    scope: bar.scope
    tipLayer: bar.tipLayer
    onKey: function(event) { bar.key(event) }
    onRun: function(id) { bar.run(id) }
  }

  Item {
    anchors.fill: parent
    visible: !bar.selecting && bar.armed === ""

    Text {
      id: heading
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "Chapters"
      color: bar.theme.textPrimary
      font.family: bar.theme.fontFamily
      font.pixelSize: bar.theme.px(bar.narrow ? 14 : 17)
      font.weight: Font.DemiBold
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: heading.right
      anchors.leftMargin: bar.theme.px(bar.narrow ? 8 : 12)
      anchors.right: buttons.left
      anchors.rightMargin: bar.theme.px(8)
      anchors.verticalCenter: parent.verticalCenter
      elide: Text.ElideRight
      text: bar.counts
      color: bar.theme.textSecondary
      font.family: bar.theme.fontFamily
      font.pixelSize: bar.theme.px(12)
    }

    Row {
      id: buttons
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: bar.theme.px(8)

      Act {
        text: bar.narrow ? "" : "Select"
        width: bar.narrow ? height : implicitWidth
        icon: "selectAll"
        tip: "Select"
        command: "manga.select"
      }

      Act {
        text: bar.narrow ? "" : "Filter & sort"
        width: bar.narrow ? height : implicitWidth
        icon: "filter"
        tip: "Filter & sort"
        command: "manga.options"
      }
    }
  }

  Rectangle {
    anchors.fill: parent
    anchors.topMargin: bar.theme.px(2)
    anchors.bottomMargin: bar.theme.px(2)
    visible: bar.selecting || bar.armed !== ""
    radius: bar.theme.px(8)
    color: bar.theme.elevated
    border.width: 1
    border.color: bar.theme.borderStrong

    // A press beside the buttons, or one that comes too soon, does nothing.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      hoverEnabled: true
    }

    Text {
      id: label
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.leftMargin: bar.theme.px(10)
      anchors.right: bar.armed !== "" ? confirm.left : tools.left
      anchors.rightMargin: bar.theme.px(8)
      anchors.verticalCenter: parent.verticalCenter
      elide: Text.ElideRight
      text: bar.armed === "remove" ? (bar.width < bar.theme.px(400) ? "" : bar.narrow ? "Remove?" : "Remove from the library?")
        : bar.armed ? (bar.narrow ? "Delete?" : "Delete " + (bar.doomed === 1 ? "the download?" : bar.doomed + " downloads?"))
        : bar.selected + (words.advanceWidth + tools.width + bar.theme.px(26) > bar.width ? "" : " selected")
      color: bar.theme.textPrimary
      font.family: bar.theme.fontFamily
      font.pixelSize: bar.theme.px(13)
      font.weight: Font.DemiBold

      TextMetrics {
        id: words
        font: label.font
        text: bar.selected + " selected"
      }
    }

    Row {
      id: tools
      anchors.right: parent.right
      anchors.rightMargin: bar.theme.px(6)
      anchors.verticalCenter: parent.verticalCenter
      spacing: bar.theme.px(bar.narrow ? 0 : 4)
      visible: bar.armed === ""
      readonly property bool worded: bar.width >= bar.theme.px(880)

      Repeater {
        model: bar.selecting ? bar.actions : []

        // The narrowest bar keeps room for a count of four digits.
        Act {
          required property var modelData
          width: tools.worded ? implicitWidth - bar.theme.px(6) : Math.min(bar.theme.px(34), Math.floor((bar.width - bar.theme.px(56)) / bar.actions.length) - tools.spacing)
          variant: modelData.danger ? "danger" : "secondary"
          restFill: "transparent"
          restBorder: "transparent"
          hoverFill: bar.theme.activeFill
          text: tools.worded ? modelData.label : ""
          icon: modelData.icon
          tip: modelData.label
          command: modelData.id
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
      // A large font leaves the pane too little for the three: each gives its share.
      readonly property real whole: remove.implicitWidth + keep.implicitWidth + (also.visible ? also.implicitWidth + spacing : 0) + spacing
      readonly property real squeeze: Math.min(1, (bar.width - bar.theme.px(8)) / whole)

      Act {
        id: remove
        width: implicitWidth * confirm.squeeze
        variant: "danger"
        holdOff: settle.running
        icon: bar.narrow ? "" : "trash"
        text: bar.armed === "remove" ? "Remove" : "Delete"
        tip: bar.armed === "remove" ? "Remove from the library" : "Delete the downloads"
        command: bar.armed === "remove" ? "manga.library" : "manga.deleteDownload"
      }

      Act {
        id: also
        width: implicitWidth * confirm.squeeze
        visible: bar.armed === "remove" && bar.offered
        variant: "danger"
        holdOff: settle.running
        icon: bar.narrow ? "" : "trash"
        text: bar.narrow ? "With downloads" : "Remove and delete downloads"
        tip: "Remove from the library and delete the downloads"
        command: "manga.removeWithDownloads"
      }

      Act {
        id: keep
        width: implicitWidth * confirm.squeeze
        holdOff: settle.running
        text: "Keep"
        command: "manga.disarm"
      }
    }
  }
}
