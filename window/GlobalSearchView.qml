pragma ComponentBehavior: Bound

import QtQuick
import "GlobalSearch.js" as GlobalSearch
import "Migrate.js" as Migrate

// A search across every source: one row per source with its status and a
// strip of covers. BrowseView owns the state, and shows its Feed here too;
// MigrateView searches here with the query field on top.
Item {
  id: view

  required property Theme theme
  property var config: null
  property var search: null
  property var cursor: ({ row: 0, col: 0 })
  property bool editing: false
  property string configPath: ""
  // The line in place of an empty list (GlobalSearch.empty).
  property string empty: ""
  // Browse's screens: "global", "feed" (a row's label in place of its
  // source's name), or "" for Migrate's, which owns its own query field and
  // offers more on each source and cover.
  property string screen: ""
  readonly property bool feed: screen === "feed"
  readonly property bool migrate: screen === ""
  // The global search's two filters.
  property bool pinnedOnly: false
  property bool onlyResults: false
  // The Feed asks whether to remove the cursor's row.
  property bool confirming: false

  readonly property bool anyFailed: !!search && search.groups.some(function(g) { return ["idle", "loading", "ok", "unavailable"].indexOf(g.state) === -1 })
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)

  signal key(var event)
  // A click on a control: the command to run, on a row first (-1: none).
  signal command(string id, int row)
  // A click on a source's row (col -1) or a cover; twice: a double click
  // on a cover, which opens it.
  signal picked(int row, int col, bool twice)
  // A click on a cover's Inspect, on Migrate's screen.
  signal inspected(int row, int col)

  onCursorChanged: groups.positionViewAtIndex(cursor.row, ListView.Contain)

  // The confirm appears under the pointer that asked for it: the second press
  // of a double click must not answer it.
  onConfirmingChanged: if (confirming) settle.restart()
  Timer {
    id: settle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  // Browse's heading.
  Item {
    id: head
    visible: view.screen !== ""
    x: view.pad
    y: view.theme.px(16)
    width: parent.width - x * 2
    height: view.theme.px(34)

    IconButton {
      id: back
      theme: view.theme
      restFill: theme.surface
      restBorder: theme.borderSubtle
      icon: "back"
      tip: "Back to the sources"
      command: "browse.back"
      onRun: function(id) { view.command(id, -1) }
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: back.right
      anchors.leftMargin: view.theme.px(12)
      anchors.right: tools.left
      anchors.rightMargin: view.theme.px(12)
      anchors.verticalCenter: parent.verticalCenter
      elide: Text.ElideRight
      text: view.feed ? "Feed" : view.search ? "\u201c" + view.search.query + "\u201d in every source" : "Search every source"
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(20)
      font.weight: Font.DemiBold
    }

    Row {
      id: tools
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: view.theme.px(8)

      Chip {
        theme: view.theme
        visible: !view.feed
        text: "Pinned only"
        selected: view.pinnedOnly
        tip: "Search the pinned sources only"
        command: "global.pinnedOnly"
        onRun: function(id) { view.command(id, -1) }
      }

      Chip {
        theme: view.theme
        visible: !view.feed
        text: "With results"
        selected: view.onlyResults
        tip: "Show only the sources with results"
        command: "global.onlyResults"
        onRun: function(id) { view.command(id, -1) }
      }

      Button {
        theme: view.theme
        visible: view.feed || view.anyFailed
        height: view.theme.px(32)
        icon: "reload"
        text: view.feed ? "Reload all" : "Try again"
        tip: view.feed ? "Reload every row" : "Search the failed sources again"
        command: view.feed ? "feed.reload" : "global.retry"
        onRun: function(id) { view.command(id, -1) }
      }
    }
  }

  ListView {
    id: groups
    anchors.top: view.screen === "" ? parent.top : head.bottom
    anchors.topMargin: view.screen === "" ? 0 : view.theme.px(12)
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    // The cells have half a gap of their own.
    anchors.leftMargin: view.pad - view.theme.px(6)
    anchors.rightMargin: anchors.leftMargin
    clip: true
    spacing: view.theme.px(12)
    model: RowModel {
      items: view.search ? view.search.groups : []
      // The Feed can have more than one row of a source.
      key: function(g) { return g.entry ? JSON.stringify([g.entry.source, g.entry.savedSearch]) : g.source.id }
    }

    delegate: Column {
      id: group
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor.row
      readonly property bool asked: view.confirming && current
      readonly property var parts: view.migrate ? Migrate.nameParts(modelData.source.name) : null
      readonly property bool blocked: view.migrate && modelData.kind === "verification"
      width: groups.width

      Item {
        width: parent.width
        height: view.theme.px(36)

        // With covers the ring is on one of them.
        Rectangle {
          anchors.fill: parent
          visible: group.current && !strip.visible
          color: "transparent"
          radius: view.theme.px(8)
          border.width: 2
          border.color: view.editing ? view.theme.cursorIdle : view.theme.accent
        }

        MouseArea {
          anchors.fill: parent
          onClicked: view.picked(group.index, -1, false)
        }

        WidgetPanel.SourceTile {
          id: tile
          visible: view.migrate
          x: view.theme.px(6)
          width: visible ? view.theme.px(30) : 0
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          config: view.config
          url: visible ? group.modelData.source.icon : ""
          name: group.parts ? group.parts.name : ""
        }

        Text {
          id: name
          textFormat: Text.PlainText
          x: view.theme.px(view.migrate ? 46 : 6)
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, parent.width * 0.6)
          elide: Text.ElideRight
          text: group.modelData.label || (group.parts ? group.parts.name : group.modelData.source.name)
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(15)
          font.weight: Font.DemiBold
        }

        Badge {
          id: lang
          anchors.left: name.right
          anchors.leftMargin: text !== "" ? view.theme.px(10) : 0
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          text: group.parts ? group.parts.lang || group.modelData.source.lang.toUpperCase() : ""
          color: view.theme.activeFill
          ink: view.theme.textSecondary
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: lang.right
          anchors.leftMargin: view.theme.px(12)
          anchors.right: group.asked ? answers.left : remove.visible ? remove.left : filters.visible ? filters.left : parent.right
          anchors.rightMargin: view.theme.px(8)
          anchors.baseline: name.baseline
          elide: Text.ElideRight
          text: group.asked ? "Remove from the feed?" : group.blocked ? "Needs a human check" : GlobalSearch.status(group.modelData, view.configPath)
          color: group.asked ? view.theme.textPrimary : ["idle", "loading", "ok"].indexOf(group.modelData.state) === -1 ? view.theme.urgent : view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }

        Button {
          id: filters
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(6)
          anchors.verticalCenter: parent.verticalCenter
          height: view.theme.px(28)
          visible: view.migrate
          theme: view.theme
          restFill: group.current ? theme.surface : "transparent"
          restBorder: group.current ? theme.borderSubtle : "transparent"
          text: "Browse with filters ›"
          tip: "Browse this source alone"
          command: "migrate.browse"
          onKey: view.command(command, group.index)
          onRun: function(id) { view.command(id, group.index) }
        }

        IconButton {
          id: remove
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(6)
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          width: view.theme.px(30)
          height: width
          visible: view.feed && !group.asked
          icon: "trash"
          tip: "Remove from the feed"
          command: "feed.remove"
          onRun: function(id) { view.command(id, group.index) }
        }

        // A press between the answers, or one that comes too soon, does nothing.
        MouseArea {
          anchors.fill: answers
          visible: group.asked
        }

        Row {
          id: answers
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(6)
          anchors.verticalCenter: parent.verticalCenter
          visible: group.asked
          spacing: view.theme.px(6)

          Button {
            theme: view.theme
            height: view.theme.px(30)
            variant: "danger"
            holdOff: settle.running
            icon: "trash"
            text: "Remove"
            command: "feed.removeYes"
            onRun: function(id) { view.command(id, -1) }
          }

          Button {
            theme: view.theme
            height: view.theme.px(30)
            holdOff: settle.running
            text: "Keep"
            command: "feed.removeNo"
            onRun: function(id) { view.command(id, -1) }
          }
        }
      }

      Rectangle {
        width: parent.width
        height: view.theme.px(44)
        visible: group.blocked
        radius: view.theme.px(8)
        color: view.theme.surface
        border.width: 1
        border.color: Qt.alpha(view.theme.urgent, 0.4)

        Icon {
          id: shield
          x: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          name: "shield"
          color: view.theme.urgent
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: shield.right
          anchors.leftMargin: view.theme.px(10)
          anchors.right: verify.left
          anchors.rightMargin: view.theme.px(10)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: (group.parts ? group.parts.name : "") + " asked for a human check. Verify & retry can open the verification window."
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }

        Button {
          id: verify
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          height: view.theme.px(30)
          theme: view.theme
          variant: "warn"
          icon: "shield"
          text: "Verify & retry"
          command: "migrate.verify"
          onKey: view.command(command, group.index)
          onRun: function(id) { view.command(id, group.index) }
        }
      }

      ListView {
        id: strip
        width: parent.width
        // The cover between half gaps, then a title of one line.
        height: visible ? cellWidth * 1.5 + view.theme.px(6 + 6 + 20) : 0
        visible: group.modelData.items.length > 0
        orientation: ListView.Horizontal
        clip: true
        model: RowModel { items: group.modelData.items }
        currentIndex: group.current ? view.cursor.col : -1
        highlightFollowsCurrentItem: false
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
        readonly property real cellWidth: view.theme.px(view.migrate ? 118 : 112)

        delegate: Item {
          id: cell
          required property var modelData
          required property int index
          readonly property bool current: group.current && index === view.cursor.col
          width: strip.cellWidth + view.theme.px(12)
          height: strip.height

          MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            onClicked: view.picked(group.index, cell.index, false)
            onDoubleClicked: view.picked(group.index, cell.index, true)
          }

          Cover {
            id: coverBox
            x: view.theme.px(6)
            y: view.theme.px(6)
            width: strip.cellWidth
            height: width * 1.5
            theme: view.theme
            config: view.config
            source: cell.modelData.cover
            title: cell.modelData.title
            card: true
            current: cell.current
            cursorColor: view.editing || view.confirming ? view.theme.cursorIdle : view.theme.accent

            Rectangle {
              anchors.fill: parent
              visible: cell.modelData.inLibrary
              color: Qt.alpha(view.theme.canvas, 0.5)
            }

            Rectangle {
              anchors.fill: parent
              z: 3
              visible: area.containsMouse && !cell.current
              color: "transparent"
              radius: view.theme.px(8)
              border.width: 1
              border.color: view.theme.borderStrong
            }

            Badge {
              x: view.theme.px(8)
              y: view.theme.px(8)
              z: 4
              theme: view.theme
              text: cell.modelData.inLibrary ? "In library" : ""
              color: view.theme.elevated
              ink: view.theme.textPrimary
            }

            Button {
              anchors.right: parent.right
              anchors.rightMargin: view.theme.px(6)
              y: view.theme.px(cell.modelData.inLibrary ? 32 : 6)
              z: 4
              height: view.theme.px(24)
              visible: view.migrate && (cell.current || hover.hovered)
              theme: view.theme
              icon: "eye"
              text: "Inspect"
              tip: "See its chapters first"
              command: "migrate.inspect"
              onKey: view.inspected(group.index, cell.index)
              onRun: view.inspected(group.index, cell.index)
            }
          }

          HoverHandler { id: hover }

          Text {
            textFormat: Text.PlainText
            anchors.top: coverBox.bottom
            anchors.topMargin: view.theme.px(6)
            anchors.left: coverBox.left
            width: coverBox.width
            text: cell.modelData.title
            color: cell.modelData.inLibrary ? view.theme.textSecondary : view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
            font.weight: Font.Medium
            elide: Text.ElideRight
          }
        }
      }
    }
  }

  Text {
    textFormat: Text.PlainText
    anchors.centerIn: groups
    width: Math.min(implicitWidth, groups.width - view.theme.px(32))
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.Wrap
    visible: text !== ""
    text: view.empty
    color: view.theme.textMuted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(13)
  }
}
