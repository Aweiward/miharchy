pragma ComponentBehavior: Bound

import QtQuick
import "Browse.js" as Browse
import "Migrate.js" as Migrate

// Migrate's lists to choose from: the library's sources, one source's manga,
// and the target sources in their two columns. view is the MigrateView, which
// has the state and runs the commands.
Item {
  id: lists

  required property var view
  required property Theme theme
  readonly property var pins: Browse.pinned(view.browsePrefs)
  // The two columns side by side, or one over the other.
  readonly property bool stacked: width < theme.px(720)

  function reveal() {
    const list = view.screen === "from" ? froms : view.screen === "select" ? picks : view.inAvailable ? offered.list : chosen.list
    list.positionViewAtIndex(view.listCursor, ListView.Contain)
  }

  // A press on a row of a column, which takes the keys first. column: whether
  // it is the available one.
  function pressTarget(id, column, index, sourceId) {
    if (!view.live) return
    view.inAvailable = column
    view.press(id, index, undefined, sourceId)
  }

  component Label: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: lists.theme.textSecondary
    font.family: lists.theme.fontFamily
    font.pixelSize: lists.theme.px(12)
  }

  component Caption: Label {
    color: lists.theme.textMuted
    font.pixelSize: lists.theme.px(11)
    font.weight: Font.DemiBold
    font.letterSpacing: 0.6
    font.capitalization: Font.AllUppercase
  }

  component Pill: Badge {
    theme: lists.theme
    color: theme.activeFill
    ink: theme.textSecondary
  }

  component Ring: Rectangle {
    anchors.fill: parent
    color: "transparent"
    radius: lists.theme.px(8)
    border.width: 2
    border.color: lists.view.live ? lists.theme.accent : lists.theme.cursorIdle
  }

  // Why a list is empty.
  component Empty: Label {
    anchors.centerIn: parent
    font.pixelSize: lists.theme.px(13)
  }

  Item {
    anchors.fill: parent
    visible: lists.view.screen === "from"

    Caption {
      id: fromCaption
      x: lists.theme.px(6)
      text: "Select a source to migrate from"
    }

    Label {
      anchors.right: parent.right
      anchors.rightMargin: lists.theme.px(6)
      anchors.baseline: fromCaption.baseline
      visible: !lists.stacked
      color: lists.theme.textMuted
      font.pixelSize: lists.theme.px(11)
      text: "Click a source to choose manga · Right-click to copy source ID"
    }

    ListView {
      id: froms
      anchors.fill: parent
      anchors.topMargin: lists.theme.px(26)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      spacing: lists.theme.px(4)
      model: lists.view.froms

      delegate: Rectangle {
        id: from
        required property var modelData
        required property int index
        width: froms.width
        height: lists.theme.px(54)
        radius: lists.theme.px(8)
        color: fromArea.containsMouse || index === lists.view.listCursor ? lists.theme.surface : "transparent"

        MouseArea {
          id: fromArea
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          cursorShape: Qt.PointingHandCursor
          onClicked: function(mouse) {
            if (mouse.button === Qt.LeftButton) return lists.view.press("migrate.open", from.index, true)
            const at = mapToItem(null, mouse.x, mouse.y)
            lists.view.menu("migrateSource", from.index, at.x, at.y)
          }
        }

        WidgetPanel.SourceTile {
          id: fromTile
          x: lists.theme.px(16)
          anchors.verticalCenter: parent.verticalCenter
          width: lists.theme.px(32)
          theme: lists.theme
          config: lists.view.config
          url: (lists.view.src.sources.filter(function(s) { return s.id === from.modelData.id })[0] || { icon: "" }).icon
          name: from.modelData.name
        }

        Row {
          id: fromTop
          anchors.left: fromTile.right
          anchors.leftMargin: lists.theme.px(12)
          y: lists.theme.px(8)
          spacing: lists.theme.px(8)

          Label {
            width: Math.min(implicitWidth, from.width * 0.45)
            text: from.modelData.name
            color: lists.theme.textPrimary
            font.pixelSize: lists.theme.px(14)
            font.weight: Font.Medium
          }

          Pill { anchors.verticalCenter: parent.verticalCenter; text: from.modelData.lang }

          Badge {
            anchors.verticalCenter: parent.verticalCenter
            theme: lists.theme
            text: from.modelData.missing ? "Not installed" : ""
            color: Qt.alpha(lists.theme.urgent, 0.14)
            ink: lists.theme.urgent
          }
        }

        Label {
          id: fromId
          anchors.left: fromTop.left
          y: lists.theme.px(30)
          color: lists.theme.textMuted
          font.pixelSize: lists.theme.px(11)
          text: "ID " + from.modelData.id
        }

        Label {
          anchors.left: fromId.right
          anchors.leftMargin: lists.theme.px(8)
          anchors.right: fromCount.left
          anchors.rightMargin: lists.theme.px(8)
          y: fromId.y
          visible: from.modelData.missing
          color: lists.theme.urgent
          font.pixelSize: lists.theme.px(11)
          text: "Extension removed — manga can still migrate from local database"
        }

        Pill {
          id: fromCount
          anchors.right: fromGo.left
          anchors.rightMargin: lists.theme.px(10)
          anchors.verticalCenter: parent.verticalCenter
          height: lists.theme.px(22)
          ink: lists.theme.textPrimary
          text: from.modelData.manga.length + " manga"
        }

        Icon {
          id: fromGo
          anchors.right: parent.right
          anchors.rightMargin: lists.theme.px(16)
          anchors.verticalCenter: parent.verticalCenter
          name: "chevronRight"
          color: lists.theme.textMuted
          size: lists.theme.px(16)
        }

        Ring { visible: from.index === lists.view.listCursor }
      }

      Empty {
        visible: froms.count === 0
        text: lists.view.query ? "No source matches the filter" : "Your library has no manga to migrate"
      }
    }
  }

  Item {
    anchors.fill: parent
    visible: lists.view.screen === "select"

    Rectangle {
      id: bar
      width: parent.width
      height: lists.theme.px(40)
      radius: lists.theme.px(8)
      color: lists.theme.elevated
      border.width: 1
      border.color: lists.theme.borderStrong

      Label {
        id: barCount
        x: lists.theme.px(14)
        anchors.verticalCenter: parent.verticalCenter
        text: lists.view.selected.length + " of " + (lists.view.from ? lists.view.from.manga.length : 0) + " selected"
        color: lists.theme.textPrimary
        font.pixelSize: lists.theme.px(13)
        font.weight: Font.DemiBold
      }

      Row {
        id: barTools
        anchors.left: barCount.right
        anchors.leftMargin: lists.theme.px(18)
        anchors.verticalCenter: parent.verticalCenter
        spacing: lists.theme.px(6)

        Repeater {
          model: [
            { id: "migrate.all", icon: "selectAll", text: "Select all" },
            { id: "migrate.invert", icon: "invert", text: "Invert" },
            { id: "migrate.back", icon: "close", text: "Clear" }
          ]

          Button {
            required property var modelData
            theme: lists.theme
            height: lists.theme.px(30)
            restFill: "transparent"
            restBorder: theme.borderStrong
            icon: modelData.icon
            text: modelData.text
            disabled: modelData.id === "migrate.back" && !lists.view.selected.length
            showKey: true
            command: modelData.id
            tipLayer: lists.view
            onKey: lists.view.press(command)
            onRun: lists.view.press(command)
          }
        }
      }

      Label {
        anchors.right: parent.right
        anchors.rightMargin: lists.theme.px(14)
        anchors.left: barTools.right
        anchors.leftMargin: lists.theme.px(14)
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        color: lists.theme.textMuted
        font.pixelSize: lists.theme.px(11)
        text: "Click any row to toggle · Click cover to inspect"
      }
    }

    ListView {
      id: picks
      anchors.fill: parent
      anchors.topMargin: lists.theme.px(50)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      spacing: lists.theme.px(2)
      model: RowModel { items: lists.view.picks }

      delegate: Rectangle {
        id: pick
        required property var modelData
        required property int index
        readonly property bool on: lists.view.selected.indexOf(modelData.id) !== -1
        width: picks.width
        height: lists.theme.px(66)
        radius: lists.theme.px(8)
        color: on ? lists.theme.accentWash : pickArea.containsMouse ? lists.theme.surface : "transparent"

        MouseArea {
          id: pickArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: function(mouse) {
            lists.view.press(mouse.modifiers & Qt.ShiftModifier ? "migrate.range" : "migrate.toggle", pick.index)
          }
        }

        Rectangle {
          id: pickBox
          x: lists.theme.px(14)
          anchors.verticalCenter: parent.verticalCenter
          width: lists.theme.px(16)
          height: width
          radius: lists.theme.px(4)
          color: pick.on ? lists.theme.accentFill : "transparent"
          border.width: pick.on ? 0 : 1
          border.color: lists.theme.textMuted

          Icon {
            anchors.centerIn: parent
            visible: pick.on
            name: "check"
            color: lists.theme.accentOn
            size: lists.theme.px(12)
          }
        }

        Cover {
          id: pickCover
          anchors.left: pickBox.right
          anchors.leftMargin: lists.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          width: lists.theme.px(36)
          height: lists.theme.px(52)
          theme: lists.theme
          config: lists.view.config
          source: pick.modelData.cover
          file: pick.modelData.coverFile
          title: pick.modelData.title
          radius: lists.theme.px(4)

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: lists.view.press("migrate.inspect", pick.index)
          }
        }

        Row {
          id: pickTop
          anchors.left: pickCover.right
          anchors.leftMargin: lists.theme.px(12)
          y: lists.theme.px(12)
          spacing: lists.theme.px(8)

          Label {
            id: pickTitle
            width: Math.min(implicitWidth, pick.width * 0.55)
            text: pick.modelData.title
            color: lists.theme.textPrimary
            font.pixelSize: lists.theme.px(14)
            font.weight: Font.DemiBold
          }

          Repeater {
            model: lists.view.categories.filter(function(c) { return pick.modelData.categories.indexOf(c.id) !== -1 }).slice(0, lists.stacked ? 1 : 3)

            Pill {
              required property var modelData
              anchors.verticalCenter: pickTitle.verticalCenter
              text: modelData.name
            }
          }
        }

        Row {
          anchors.left: pickTop.left
          y: lists.theme.px(36)
          spacing: lists.theme.px(10)

          Repeater {
            model: {
              const m = pick.modelData
              const plural = function(n, one) { return n + " " + one + (n === 1 ? "" : "s") }
              const latest = Migrate.latestText(lists.view.latest[m.id])
              return [{ text: plural(m.total, "chapter"), tone: "" }].concat(
                latest ? [{ text: latest, tone: "" }] : [],
                [m.unread ? { text: m.unread + " unread", tone: "strong" } : { text: "Caught up", tone: "good" }],
                m.downloads ? [{ text: m.downloads + " downloaded", tone: "good" }] : [],
                m.tracks ? [{ text: plural(m.tracks, "track"), tone: "" }] : [])
            }

            Row {
              id: fact
              required property var modelData
              required property int index
              spacing: lists.theme.px(10)

              Label { visible: fact.index > 0; text: "·" }
              Label {
                text: fact.modelData.text
                color: ({ strong: lists.theme.textPrimary, good: lists.theme.download })[fact.modelData.tone] || lists.theme.textSecondary
              }
            }
          }
        }

        IconButton {
          anchors.right: parent.right
          anchors.rightMargin: lists.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          theme: lists.theme
          hoverFill: theme.activeFill
          icon: "external"
          tip: "Inspect"
          command: "migrate.inspect"
          tipLayer: lists.view
          onKey: lists.view.press(command, pick.index)
          onRun: lists.view.press(command, pick.index)
        }

        Ring { visible: pick.index === lists.view.listCursor }
      }

      Empty {
        visible: picks.count === 0
        text: "No manga matches the filter"
      }
    }
  }

  // One column of the target sources.
  component SourceColumn: Rectangle {
    id: column
    property bool available: false
    property var items: []
    property string caption: ""
    property string help: ""
    property string empty: ""
    readonly property alias list: entries
    readonly property bool keyed: lists.view.inAvailable === available
    width: lists.stacked ? lists.width : (lists.width - lists.theme.px(16)) / 2
    height: lists.stacked ? (lists.height - lists.theme.px(12)) / 2 : lists.height
    radius: lists.theme.px(12)
    color: lists.theme.surface
    border.width: 1
    border.color: lists.theme.borderSubtle

    Caption {
      id: title
      x: lists.theme.px(16)
      height: lists.theme.px(44)
      verticalAlignment: Text.AlignVCenter
      text: column.caption
    }

    Badge {
      anchors.left: title.right
      anchors.leftMargin: lists.theme.px(8)
      anchors.verticalCenter: title.verticalCenter
      theme: lists.theme
      text: column.items.length
      color: column.available ? lists.theme.activeFill : lists.theme.accentFill
      ink: column.available ? lists.theme.textSecondary : lists.theme.accentOn
    }

    Label {
      anchors.right: parent.right
      anchors.rightMargin: lists.theme.px(16)
      width: Math.min(implicitWidth, parent.width - title.width - lists.theme.px(80))
      height: title.height
      verticalAlignment: Text.AlignVCenter
      color: lists.theme.textMuted
      font.pixelSize: lists.theme.px(11)
      text: column.help
    }

    Rectangle {
      anchors.top: title.bottom
      width: parent.width
      height: 1
      color: lists.theme.borderSubtle
    }

    ListView {
      id: entries
      anchors.fill: parent
      anchors.margins: lists.theme.px(8)
      anchors.topMargin: title.height + lists.theme.px(8)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      spacing: lists.theme.px(4)
      model: RowModel { items: column.items }

      delegate: Rectangle {
        id: entry
        required property var modelData
        required property int index
        readonly property string sourceId: modelData.id
        readonly property bool current: column.keyed && index === lists.view.listCursor
        width: entries.width
        height: lists.theme.px(48)
        radius: lists.theme.px(8)
        color: entryArea.containsMouse || current || grip.pressed ? lists.theme.elevated : "transparent"

        MouseArea {
          id: entryArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (column.available) return lists.pressTarget("migrate.toggle", true, entry.index, entry.sourceId)
            if (!lists.view.live) return
            lists.view.leaveField()
            lists.view.inAvailable = false
            lists.view.point(entry.index)
          }
        }

        Label {
          id: place
          x: lists.theme.px(12)
          width: lists.theme.px(18)
          anchors.verticalCenter: parent.verticalCenter
          visible: !column.available
          horizontalAlignment: Text.AlignHCenter
          color: lists.theme.textMuted
          font.weight: Font.DemiBold
          text: (lists.view.targetIds || []).indexOf(entry.sourceId) + 1
        }

        Icon {
          id: handle
          x: lists.theme.px(40)
          anchors.verticalCenter: parent.verticalCenter
          visible: !column.available
          name: "drag"
          color: lists.theme.textMuted
          size: lists.theme.px(16)

          // Each row the pointer crosses changes places with the dragged one.
          MouseArea {
            id: grip
            anchors.fill: parent
            anchors.margins: -lists.theme.px(8)
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            preventStealing: true
            onPositionChanged: function(mouse) {
              if (!pressed || !lists.view.live) return
              lists.view.leaveField()
              const over = entries.indexAt(1, mapToItem(entries.contentItem, mouse.x, mouse.y).y)
              if (over === -1 || over === entry.index) return
              lists.view.inAvailable = false
              lists.view.reorder(entry.sourceId, lists.view.targetIds.indexOf(column.items[over].id))
            }
          }
        }

        WidgetPanel.SourceTile {
          id: entryTile
          x: lists.theme.px(column.available ? 12 : 66)
          anchors.verticalCenter: parent.verticalCenter
          width: lists.theme.px(32)
          theme: lists.theme
          config: lists.view.config
          url: entry.modelData.icon
          name: entryName.text
        }

        Label {
          id: entryName
          anchors.left: entryTile.right
          anchors.leftMargin: lists.theme.px(10)
          anchors.right: entryPills.left
          anchors.rightMargin: lists.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          text: Migrate.nameParts(entry.modelData.name).name
          color: lists.theme.textPrimary
          font.pixelSize: lists.theme.px(13)
          font.weight: Font.Medium
        }

        Row {
          id: entryPills
          anchors.right: entryTools.left
          anchors.rightMargin: lists.theme.px(10)
          anchors.verticalCenter: parent.verticalCenter
          spacing: lists.theme.px(8)

          Pill { text: !column.available && lists.pins.indexOf(entry.sourceId) !== -1 ? "Pinned" : "" }
          Pill { text: entry.modelData.lang.toUpperCase() }
        }

        Row {
          id: entryTools
          anchors.right: parent.right
          anchors.rightMargin: lists.theme.px(10)
          anchors.verticalCenter: parent.verticalCenter

          Repeater {
            model: column.available ? [] : [
              { id: "migrate.raise", icon: "arrowUp", tip: "Search earlier" },
              { id: "migrate.lower", icon: "arrowDown", tip: "Search later" },
              { id: "migrate.toggle", icon: "close", tip: "Remove" }
            ]

            IconButton {
              required property var modelData
              theme: lists.theme
              width: theme.px(30)
              height: width
              iconSize: theme.px(14)
              hoverFill: theme.activeFill
              icon: modelData.icon
              tip: modelData.tip
              command: modelData.id
              tipLayer: lists.view
              onKey: lists.pressTarget(command, false, entry.index, entry.sourceId)
              onRun: lists.pressTarget(command, false, entry.index, entry.sourceId)
            }
          }

          Button {
            visible: column.available
            theme: lists.theme
            height: theme.px(28)
            restFill: "transparent"
            restBorder: theme.borderStrong
            text: "Add"
            command: "migrate.toggle"
            onKey: lists.pressTarget(command, true, entry.index, entry.sourceId)
            onRun: lists.pressTarget(command, true, entry.index, entry.sourceId)
          }
        }

        Ring { visible: entry.current }
      }

      Empty {
        visible: entries.count === 0
        width: Math.min(implicitWidth, parent.width)
        text: lists.view.query ? "No source matches the filter" : column.empty
      }
    }
  }

  SourceColumn {
    id: chosen
    visible: lists.view.screen === "targets"
    items: Migrate.named(lists.view.targets, lists.view.query, "name")
    caption: "Selected (priority order)"
    help: "Drag or press J / K to reorder"
    empty: lists.view.src.state === "loading" ? "Reading the sources" : lists.view.src.state === "ok" ? "Add a source to search" : lists.view.src.message || "The sources could not be read"
  }

  SourceColumn {
    id: offered
    available: true
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    visible: lists.view.screen === "targets"
    items: Migrate.named(lists.view.available, lists.view.query, "name")
    caption: "Available"
    help: "Click or press Space to add"
    empty: lists.view.targets.length ? "Every source is selected" : lists.view.src.state === "ok" ? "No other source is installed in your languages" : ""
  }
}
