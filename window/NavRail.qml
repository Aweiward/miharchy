pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "Icons.js" as Icons

// The rail: labeled at 222 wide when the window is 1280 or wider, icons only
// at 64 below that. It is never in the keyboard cursor's path.
Rectangle {
  id: rail

  required property Theme theme
  property real windowWidth: 1440
  readonly property bool labeled: windowWidth >= theme.px(1280)

  // The shown view: "library", "updates", "history", "browse" or "settings".
  property string view: ""
  property int queued: 0
  // syncView.sync.state; "running", "held" and "failed" show a dot.
  property string syncState: ""
  property bool downloadedOnly: false
  property bool incognito: false
  property bool newVersion: false
  property string connectionText: ""
  property bool connected: true

  property string scope: ""
  property Item tipLayer: null
  signal key(var event)
  signal run(string id)

  implicitWidth: theme.px(labeled ? 222 : 64)
  width: implicitWidth
  color: theme.rail

  component Entry: Clickable {
    id: entry
    property string name: ""
    property string label: ""
    property string badge: ""
    property color dot: "transparent"
    property bool mode: false
    property bool on: false

    theme: rail.theme
    scope: rail.scope
    tipLayer: rail.tipLayer
    tip: label
    tipBeside: true
    selected: mode ? on && !rail.labeled : rail.view !== "" && command === "view." + rail.view
    onKey: function(event) { rail.key(event) }
    onRun: function(id) { rail.run(id) }

    width: parent.width
    height: rail.theme.px(40)

    Rectangle {
      visible: entry.selected && !entry.mode
      x: -rail.theme.px(8)
      y: rail.theme.px(8)
      width: 3
      height: parent.height - y * 2
      radius: 2
      color: rail.theme.accent
    }

    Icon {
      id: glyph
      x: rail.labeled ? rail.theme.px(10) : (entry.width - width) / 2
      anchors.verticalCenter: parent.verticalCenter
      name: entry.name
      color: entry.selected && !entry.mode ? rail.theme.accent : entry.selected || entry.hovered ? rail.theme.textPrimary : rail.theme.textSecondary
      size: rail.theme.px(18)
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: glyph.right
      anchors.leftMargin: rail.theme.px(11)
      anchors.verticalCenter: parent.verticalCenter
      visible: rail.labeled
      text: entry.label
      color: entry.selected || entry.hovered ? rail.theme.textPrimary : rail.theme.textSecondary
      font.family: rail.theme.fontFamily
      font.pixelSize: rail.theme.px(13)
      font.weight: entry.selected ? Font.DemiBold : Font.Medium
    }

    // The entry takes the click: the switch only shows the mode.
    Switch {
      anchors.right: parent.right
      anchors.rightMargin: rail.theme.px(8)
      anchors.verticalCenter: parent.verticalCenter
      visible: entry.mode && rail.labeled
      enabled: false
      theme: rail.theme
      selected: entry.on
    }

    Rectangle {
      anchors.right: parent.right
      anchors.rightMargin: rail.labeled ? rail.theme.px(10) : rail.theme.px(2)
      y: rail.labeled ? (entry.height - height) / 2 : rail.theme.px(2)
      visible: entry.badge !== ""
      width: Math.max(height, count.implicitWidth + rail.theme.px(10))
      height: rail.theme.px(16)
      radius: height / 2
      color: rail.theme.activeFill

      Text {
        id: count
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: entry.badge
        color: rail.theme.textPrimary
        font.family: rail.theme.fontFamily
        font.pixelSize: rail.theme.px(11)
        font.weight: Font.DemiBold
      }
    }

    Rectangle {
      anchors.right: parent.right
      anchors.rightMargin: rail.theme.px(rail.labeled ? 12 : 8)
      y: rail.labeled ? (entry.height - height) / 2 : rail.theme.px(8)
      visible: entry.dot.a > 0
      width: rail.theme.px(8)
      height: width
      radius: width / 2
      color: entry.dot
    }
  }

  component Separator: Rectangle {
    width: parent.width
    height: 1
    color: rail.theme.borderSubtle
  }

  // A window too short for both groups scrolls them, so neither draws over the other.
  Flickable {
    id: scroll
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: Math.max(height, upper.height + foot.height + rail.theme.px(24))

    Item {
      width: scroll.width
      height: scroll.contentHeight

      Column {
        id: upper
        x: rail.theme.px(8)
        y: x
        width: parent.width - x * 2
        spacing: rail.theme.px(3)

        Item {
          width: parent.width
          height: rail.theme.px(48)

          Shape {
            id: logo
            x: rail.labeled ? rail.theme.px(10) : (parent.width - rail.theme.px(28)) / 2
            y: (parent.height - rail.theme.px(28)) / 2
            width: 48
            height: 48
            scale: rail.theme.px(28) / 48
            transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
              strokeWidth: -1
              fillColor: rail.theme.accent
              fillRule: ShapePath.WindingFill
              PathSvg { path: Icons.LOGO_SLASH }
            }
            ShapePath {
              strokeWidth: -1
              fillColor: rail.theme.textPrimary
              fillRule: ShapePath.WindingFill
              PathSvg { path: Icons.LOGO_M }
            }
          }

          Text {
            textFormat: Text.PlainText
            x: rail.theme.px(48)
            anchors.verticalCenter: parent.verticalCenter
            visible: rail.labeled
            text: "Miharchy"
            color: rail.theme.textPrimary
            font.family: rail.theme.fontFamily
            font.pixelSize: rail.theme.px(15)
            font.weight: Font.Bold
          }
        }

        Entry { name: "library"; label: "Library"; command: "view.library" }
        Entry { name: "updates"; label: "Updates"; command: "view.updates" }
        Entry { name: "history"; label: "History"; command: "view.history" }
        Entry { name: "browse"; label: "Browse"; command: "view.browse" }
        Separator {}
        Entry { name: "downloads"; label: "Downloads"; command: "downloads.open"; badge: rail.queued > 0 ? String(rail.queued) : "" }
        Entry {
          name: "sync"
          label: "Sync"
          command: "sync.now"
          dot: rail.syncState === "running" ? rail.theme.download : rail.syncState === "held" ? rail.theme.bookmark : rail.syncState === "failed" ? rail.theme.urgent : "transparent"
        }
        Separator {}
        Entry { mode: true; on: rail.downloadedOnly; name: "downloadedOnly"; label: "Downloaded only"; command: "mode.downloadedOnly" }
        Entry { mode: true; on: rail.incognito; name: "incognito"; label: "Incognito"; command: "mode.incognito" }
      }

      Column {
        id: foot
        x: rail.theme.px(8)
        y: parent.height - height - x
        width: parent.width - x * 2
        spacing: rail.theme.px(3)

        Entry { name: "commands"; label: "Commands"; command: "palette.open" }
        Entry { name: "settings"; label: "Settings"; command: "view.settings" }
        Entry { name: "restart"; label: "New version"; command: "window.restart"; visible: rail.newVersion }

        Item {
          width: parent.width
          height: rail.theme.px(32)

          Rectangle {
            id: light
            x: rail.labeled ? rail.theme.px(14) : (parent.width - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: rail.theme.px(8)
            height: width
            radius: width / 2
            color: rail.connected ? rail.theme.download : rail.theme.urgent
          }

          Text {
            textFormat: Text.PlainText
            anchors.left: light.right
            anchors.leftMargin: rail.theme.px(8)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: rail.labeled
            text: rail.connectionText
            elide: Text.ElideRight
            color: rail.connected ? rail.theme.textMuted : rail.theme.urgent
            font.family: rail.theme.fontFamily
            font.pixelSize: rail.theme.px(12)
          }
        }
      }
    }
  }
}
