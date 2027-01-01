pragma ComponentBehavior: Bound

import QtQuick
import "Browse.js" as Browse

// The open source: its header (what it is and what can be done with it, then
// popular, latest or a search, and how the manga show), its manga as a cover
// grid or a list, and a notice in place of the grid when the list failed or
// came back empty. BrowseView owns the state.
Item {
  id: view

  required property Theme theme
  property var config: null
  property var listing: null
  property bool pinned: false
  // The listing's manga to show, and Browse.PREFS' choices of how.
  property var items: []
  property string display: "comfortable"
  property bool hideInLibrary: false
  property int savedCount: 0
  property int cursor: 0
  // Whether the keys are here: the red ring, else a quiet one.
  property bool keyed: true
  // One pane at a time: the header has a way back to the sources.
  property bool alone: false
  property bool editing: false
  // The field takes the name of a search to save.
  property bool saving: false
  property bool webviewBusy: false
  property var notice: null

  readonly property alias searchField: search.field
  readonly property int columns: Browse.columns(display, grid.width, theme.fontSize)
  readonly property int screenRows: Math.ceil(grid.height / grid.cellHeight)
  readonly property real cellHeight: grid.cellHeight
  readonly property real viewHeight: grid.height

  readonly property var source: listing ? listing.source : null
  readonly property bool latest: source !== null && source.supportsLatest
  readonly property bool failed: listing !== null && ["idle", "loading", "ok"].indexOf(listing.state) === -1
  readonly property int pad: theme.px(width < theme.px(720) ? 16 : 24)
  // Too narrow for words on the buttons.
  readonly property bool compact: width < theme.px(860)

  // The search field's keys, and its two buttons' as keys.
  signal key(var event)
  // A click on a control: the command to run.
  signal command(string id)
  signal nearEnd()
  // The user scrolled or clicked for more.
  signal more()
  // A click on a cover; twice: a double click.
  signal picked(int index, bool twice)
  // A click on a header control: the Browse.PREFS choice it makes.
  signal chosen(string key, string value)

  onCursorChanged: show()
  // Later: the cells have their new size and the rows are back by then.
  onDisplayChanged: Qt.callLater(show)
  onColumnsChanged: Qt.callLater(show)
  onScreenRowsChanged: Qt.callLater(show)
  onCellHeightChanged: Qt.callLater(show)

  function show() {
    // Laid out first: a pending reflow after this would reset the scroll.
    grid.forceLayout()
    grid.positionViewAtIndex(cursor, GridView.Contain)
  }

  // A ListModel, not the items array: a new array as the model rebuilds
  // every cell and jumps to the top, which reported the grid's end and
  // started the next page on each reply (#214).
  property var shown: []
  onItemsChanged: {
    var c = Browse.gridChanges(shown, items)
    if (c.reset) rows.clear()
    c.marks.forEach(function(m) { rows.setProperty(m[0], "inLibrary", m[1]) })
    c.append.forEach(function(m) { rows.append({ title: m.title, cover: m.cover, inLibrary: m.inLibrary }) })
    shown = items
    if (c.reset) Qt.callLater(show)
  }

  ListModel { id: rows }

  component Act: Button {
    // The label, dropped where there is no room for it.
    property string label: ""
    theme: view.theme
    text: view.compact ? "" : label
    width: text === "" ? height : implicitWidth
    onRun: function(id) { view.command(id) }
  }

  component Tool: IconButton {
    theme: view.theme
    restFill: theme.surface
    restBorder: theme.borderSubtle
    onRun: function(id) { view.command(id) }
  }

  component Mode: WidgetPanel.Segment {
    theme: view.theme
    primary: true
    selected: view.listing !== null && command === "source." + view.listing.mode
    onRun: function(id) { view.command(id) }
  }

  component Display: WidgetPanel.Segment {
    theme: view.theme
    selected: view.display === text
    onClicked: if (!selected) view.chosen("sourceDisplay", text)
  }

  Item {
    id: head
    width: parent.width
    height: (controls.wraps ? controls.y : tools.y) + view.theme.px(34 + 14)

    Row {
      id: names
      x: view.pad
      y: view.theme.px(16)
      height: view.theme.px(40)
      spacing: view.theme.px(12)

      Tool {
        anchors.verticalCenter: parent.verticalCenter
        visible: view.alone
        icon: "back"
        tip: "Back to the sources"
        command: "browse.back"
      }

      WidgetPanel.SourceTile {
        anchors.verticalCenter: parent.verticalCenter
        theme: view.theme
        config: view.config
        width: view.theme.px(38)
        url: view.source ? view.source.icon || "" : ""
        name: view.source ? view.source.name : ""
      }

      Column {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, acts.x - x - names.x - view.theme.px(12))

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: view.source ? view.source.name : ""
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(20)
          font.weight: Font.DemiBold
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: view.source ? [Browse.languageName(view.source.lang).toUpperCase()].concat(view.pinned ? ["Pinned"] : [], view.source.configurable ? ["Configurable"] : [], view.listing.state === "loading" ? ["loading"] : []).join(" · ") : ""
          color: view.theme.textSecondary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }
      }
    }

    Row {
      id: acts
      anchors.right: parent.right
      anchors.rightMargin: view.pad
      y: view.theme.px(19)
      spacing: view.theme.px(6)

      Act { icon: "plus"; label: "Add to feed"; tip: "Add the source to the feed"; command: "feed.add" }
      Tool {
        visible: view.source !== null && !!view.source.baseUrl
        disabled: view.webviewBusy
        reason: "The WebView is open"
        icon: "external"
        tip: "Open in WebView"
        command: "source.webview"
      }
      Tool { visible: view.source !== null && view.source.configurable; icon: "settings"; tip: "Source settings"; command: "source.settings" }
    }

    Row {
      id: tools
      x: view.pad
      y: names.y + names.height + view.theme.px(12)
      spacing: view.theme.px(8)

      WidgetPanel.Segments {
        id: modes
        theme: view.theme

        Mode {
          text: "Popular"
          command: "source.popular"
        }

        Mode {
          visible: view.latest
          text: "Latest"
          command: "source.latest"
        }
      }

      WidgetPanel.Entry {
        id: search
        theme: view.theme
        width: Math.max(view.theme.px(120), Math.min(view.theme.px(240), head.width - view.pad * 2 - modes.width - filter.width - saved.width - save.width - view.theme.px(32) - (controls.fits ? controls.width + view.theme.px(12) : 0)))
        placeholder: view.saving ? "Name the search" : "Search " + (view.source ? view.source.name : "")
        icon: view.saving ? "bookmark" : "search"
        doneTip: view.saving ? "Save the search" : "Search"
        typing: view.editing
        shown: view.listing && view.listing.mode === "search" ? view.listing.query : ""
        command: "source.search"
        onOpened: view.command("source.search")
        onEmptied: view.command("source.popular")
        onSent: function(event) { view.key(event) }
      }

      Act {
        id: filter
        readonly property int count: view.listing ? view.listing.filterCount : 0
        icon: "filter"
        text: [view.compact ? "" : "Filters", count || ""].join(" ").trim()
        tip: "Filter this source"
        selected: count > 0
        command: "source.filters"
      }

      Act {
        id: saved
        icon: "bookmark"
        text: [view.compact ? "" : "Saved", view.savedCount || ""].join(" ").trim()
        tip: "Saved searches"
        command: "source.saved"
      }

      Tool {
        id: save
        icon: "plus"
        tip: "Save this search"
        command: "source.save"
      }
    }

    // The controls take a line of their own where they do not fit beside the others.
    Row {
      id: controls
      anchors.right: parent.right
      anchors.rightMargin: view.pad
      readonly property bool fits: view.pad * 2 + modes.width + filter.width + saved.width + save.width + width + view.theme.px(120 + 32 + 12) <= head.width
      readonly property bool wraps: !fits
      y: tools.y + (wraps ? view.theme.px(34 + 8) : 0)
      spacing: view.theme.px(8)

      Clickable {
        id: hide
        readonly property string text: "Hide in library"
        theme: view.theme
        width: hideLabel.implicitWidth + hideSwitch.width + theme.px(28)
        height: theme.px(34)
        restFill: theme.surface
        restBorder: theme.borderSubtle
        tip: "Hide the manga that are in your library"
        onClicked: view.chosen("hideInLibrary", view.hideInLibrary ? "off" : "on")

        Text {
          id: hideLabel
          textFormat: Text.PlainText
          x: hide.theme.px(10)
          anchors.verticalCenter: parent.verticalCenter
          text: "Hide in library"
          color: hide.theme.textSecondary
          font.family: hide.theme.fontFamily
          font.pixelSize: hide.theme.px(12)
          font.weight: Font.Medium
        }

        // Under the frame's own click, which is the switch's too.
        Switch {
          id: hideSwitch
          anchors.right: parent.right
          anchors.rightMargin: hide.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          theme: hide.theme
          selected: view.hideInLibrary
        }
      }

      WidgetPanel.Segments {
        theme: view.theme

        Display { text: "comfortable"; icon: "grid"; tip: "Covers with titles under them" }
        Display { text: "compact"; icon: "library"; tip: "Covers with titles on them" }
        Display { text: "list"; icon: "list"; tip: "List" }
      }
    }

    Rectangle {
      anchors.bottom: parent.bottom
      width: parent.width
      height: 1
      color: view.theme.borderSubtle
    }
  }

  GridView {
    id: grid
    anchors.top: head.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    // Half the gap between two covers lies in the cell.
    anchors.leftMargin: view.pad - (listed ? 0 : view.theme.fontSize / 2)
    anchors.rightMargin: anchors.leftMargin
    topMargin: view.theme.px(8)
    visible: view.notice === null
    clip: true
    readonly property bool listed: view.display === "list"
    // The columns share the width.
    cellWidth: listed ? Math.max(1, width) : Math.max(1, Math.floor(width / view.columns))
    readonly property real coverWidth: listed ? view.theme.px(26) : cellWidth - view.theme.fontSize
    cellHeight: listed ? view.theme.px(48) : coverWidth * 1.5 + view.theme.fontSize * (view.display === "compact" ? 1 : 4.5)
    model: rows
    // Not an emptied grid: a new listing has its first page in flight.
    onAtYEndChanged: if (atYEnd && count) moving ? view.more() : view.nearEnd()

    delegate: Item {
      id: cell
      required property string title
      required property string cover
      required property bool inLibrary
      required property int index
      readonly property bool current: index === view.cursor
      readonly property color ink: inLibrary ? view.theme.textSecondary : view.theme.textPrimary
      width: grid.cellWidth
      height: grid.cellHeight

      Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        visible: grid.listed && (cell.current || area.containsMouse)
        radius: view.theme.px(8)
        color: area.containsMouse ? view.theme.elevated : "transparent"
        border.width: cell.current ? 2 : 0
        border.color: view.keyed ? view.theme.accent : view.theme.cursorIdle
      }

      MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: view.picked(cell.index, false)
        onDoubleClicked: view.picked(cell.index, true)
      }

      Cover {
        id: coverBox
        x: grid.listed ? view.theme.px(8) : view.theme.fontSize / 2
        y: grid.listed ? (cell.height - height) / 2 : view.theme.fontSize / 2
        width: grid.coverWidth
        height: width * 1.5
        theme: view.theme
        config: view.config
        source: cell.cover
        title: cell.title
        card: true
        corner: view.theme.px(grid.listed ? 4 : 8)
        matte: grid.listed && area.containsMouse ? view.theme.elevated : view.theme.canvas
        // In steps, so a window that changes the width does not decode every cover again.
        decodeWidth: Math.ceil(width / 16) * 16
        current: cell.current && !grid.listed
        cursorColor: view.keyed ? view.theme.accent : view.theme.cursorIdle

        Rectangle {
          anchors.fill: parent
          visible: cell.inLibrary
          color: Qt.alpha(view.theme.canvas, 0.5)
        }

        // Compact: the title over the cover's foot, as the library's.
        Loader {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          active: view.display === "compact"
          sourceComponent: Rectangle {
            height: overlay.implicitHeight + view.theme.px(12)
            color: Qt.alpha(view.theme.canvas, 0.8)

            Text {
              id: overlay
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: view.theme.px(8)
              text: cell.title
              color: cell.ink
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              font.weight: Font.Medium
              elide: Text.ElideRight
              maximumLineCount: 2
              wrapMode: Text.Wrap
            }
          }
        }

        Rectangle {
          anchors.fill: parent
          z: 3
          visible: area.containsMouse && !cell.current && !grid.listed
          color: "transparent"
          radius: view.theme.px(8)
          border.width: 1
          border.color: view.theme.borderStrong
        }
      }

      // On the cover's corner, or at the end of a list row.
      Badge {
        id: mark
        theme: view.theme
        x: grid.listed ? cell.width - width - view.theme.px(10) : coverBox.x + view.theme.px(8)
        y: grid.listed ? (cell.height - height) / 2 : coverBox.y + view.theme.px(8)
        text: cell.inLibrary ? "In library" : ""
        color: view.theme.elevated
        ink: view.theme.textPrimary
      }

      Text {
        textFormat: Text.PlainText
        visible: grid.listed
        anchors.left: coverBox.right
        anchors.leftMargin: view.theme.px(12)
        anchors.right: mark.left
        anchors.rightMargin: view.theme.px(12)
        anchors.verticalCenter: parent.verticalCenter
        text: visible ? cell.title : ""
        color: cell.ink
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(13)
        font.weight: Font.Medium
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        visible: view.display === "comfortable"
        anchors.top: coverBox.bottom
        anchors.topMargin: view.theme.px(8)
        anchors.left: coverBox.left
        anchors.right: coverBox.right
        text: visible ? cell.title : ""
        color: cell.ink
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(13)
        font.weight: Font.Medium
        elide: Text.ElideRight
        maximumLineCount: 2
        wrapMode: Text.Wrap
      }
    }
  }

  // At the grid's end, or over a notice, a wheel has nothing left to scroll.
  MouseArea {
    anchors.fill: grid
    acceptedButtons: Qt.NoButton
    onWheel: function(wheel) {
      if (wheel.angleDelta.y < 0 && (!grid.visible || grid.atYEnd)) view.more()
      wheel.accepted = false
    }
  }

  Column {
    id: message
    anchors.centerIn: grid
    width: Math.min(parent.width - view.theme.px(48), view.theme.px(560))
    spacing: view.theme.px(12)
    visible: view.notice !== null || (view.listing !== null && view.items.length === 0)

    Text {
      textFormat: Text.PlainText
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: view.notice ? view.notice.title : "Loading"
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(15)
      font.weight: Font.DemiBold
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: view.notice ? view.notice.detail : ""
      color: view.theme.textSecondary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(13)
    }

    Act {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: view.failed
      icon: "reload"
      text: "Try again"
      command: "source.retry"
    }
  }

  // The notice over a listing with every manga hidden loads more on a click.
  MouseArea {
    anchors.fill: message
    visible: view.notice !== null && view.items.length === 0 && view.listing !== null && view.listing.items.length > 0 && view.listing.hasNext && !view.failed
    cursorShape: Qt.PointingHandCursor
    onClicked: view.more()
  }
}
