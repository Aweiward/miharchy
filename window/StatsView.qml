pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session
import "Stats.js" as Stats

// Reading statistics over the window (#451): s on History or the palette,
// beside the reading card. One stats.get; Stats.js words it.
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property bool open: false
  // Calls back once what the stats count is stored (ReaderView.settled).
  property var settle: function(done) { done() }
  property string keyScope: "stats"
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool live: open && !blocked && keyScope === "stats"
  property var presses: Menus.presses()

  // "loading" | "ok" | a failed connection state.
  property string phase: "loading"
  property string message: ""
  property var rows: []
  property string line: ""
  // Only the latest load may set the rows.
  property int seq: 0

  readonly property var problem: Model.problem({ state: phase, message: message }, configPath)
  readonly property string hint: "r reload   esc close"

  // A click on a key in the hint sends that key, as typed.
  signal key(var event)

  visible: open
  color: theme.scrim

  function press(id) {
    if (!live || !Menus.takes(presses, id)) return
    const event = Commands.press(id, "stats")
    if (event) key(event)
    else run(id)
  }

  function run(id) {
    switch (id) {
      case "stats.open":
        open = true
        load()
        break
      case "stats.close":
        open = false
        break
      case "stats.reload":
        load()
        break
    }
  }

  function load() {
    rows = []
    line = ""
    // Before the config check, so a reply in flight never lands after it.
    var s = ++seq
    if (!config) {
      phase = "no-config"
      return
    }
    phase = "loading"
    var cfg = config
    settle(function() {
      if (s !== view.seq) return
      Session.send(cfg, Stats.PAYLOAD, function(reply) {
        if (s !== view.seq) return
        if (reply.state !== "ok") {
          view.message = reply.message || ""
          view.phase = reply.state
          return
        }
        view.rows = Stats.rows(reply.data)
        view.line = Stats.line(reply.data)
        view.phase = "ok"
      })
    })
  }

  // Sees each press first and leaves it to what is under the pointer.
  MouseArea {
    anchors.fill: parent
    z: 100
    acceptedButtons: Qt.AllButtons
    onPressed: function(mouse) {
      Menus.pressed(view.presses, mouse.x, mouse.y, Date.now(), Application.styleHints.mouseDoubleClickInterval, Application.styleHints.startDragDistance)
      mouse.accepted = false
    }
  }

  // The window's views stay out of reach while the statistics show.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  Loader {
    anchors.fill: parent
    active: view.open
    sourceComponent: Item {
      Panel {
        id: face
        anchors.centerIn: parent
        width: Math.min(parent.width - view.theme.px(48), view.theme.px(560))
        height: view.theme.px(48 + 16) + body.implicitHeight
        implicitHeight: 0
        theme: view.theme
        title: "Statistics"
        tipLayer: view.tipLayer || view
        onClosed: view.press("stats.close")

        Column {
          id: body
          width: parent.width
          spacing: view.theme.px(14)

          Grid {
            id: tiles
            width: parent.width
            columns: 2
            columnSpacing: view.theme.px(10)
            rowSpacing: view.theme.px(10)
            visible: view.rows.length > 0
            readonly property real tileWidth: Math.floor((width - columnSpacing) / 2)

            Repeater {
              model: view.rows

              Rectangle {
                id: tile
                required property var modelData
                width: tiles.tileWidth
                height: view.theme.px(74)
                radius: view.theme.px(8)
                color: view.theme.surface
                border.width: 1
                border.color: view.theme.borderSubtle

                Column {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: view.theme.px(14)
                  anchors.rightMargin: view.theme.px(14)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: view.theme.px(2)

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    elide: Text.ElideRight
                    text: tile.modelData.value
                    color: view.theme.accentText
                    font.family: view.theme.fontFamily
                    font.pixelSize: view.theme.px(24)
                    font.weight: Font.Bold
                  }

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    elide: Text.ElideRight
                    text: tile.modelData.label
                    color: view.theme.textSecondary
                    font.family: view.theme.fontFamily
                    font.pixelSize: view.theme.px(12)
                    font.weight: Font.Medium
                  }
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            visible: text !== ""
            text: Stats.note(view.phase, view.problem, view.line)
            color: view.problem ? view.theme.urgent : view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          HintBar {
            theme: view.theme
            maxWidth: parent.width
            text: view.hint
            scope: "stats"
            commandOf: function(event) { return Commands.dispatch({ view: "stats" }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
            onKey: function(event) { if (view.live) view.key(event) }
          }
        }
      }

      // Header reload button beside Panel's Close button.
      IconButton {
        anchors.top: face.top
        anchors.topMargin: view.theme.px(7)
        anchors.right: face.right
        anchors.rightMargin: view.theme.px(46)
        theme: view.theme
        icon: "reload"
        tip: "Count again"
        tipLayer: view.tipLayer || view
        hoverFill: view.theme.activeFill
        command: "stats.reload"
        scope: "stats"
        onKey: view.press("stats.reload")
        onRun: view.press("stats.reload")
      }
    }
  }
}
