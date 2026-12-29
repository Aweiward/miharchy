pragma ComponentBehavior: Bound

import QtQuick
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

  // The window's views stay out of reach while the statistics show.
  MouseArea { anchors.fill: parent }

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

  Rectangle {
    id: face
    anchors.centerIn: parent
    width: Math.min(parent.width - view.theme.fontSize * 4, view.theme.fontSize * 44)
    height: body.implicitHeight + view.theme.fontSize * 4
    color: view.theme.panel
    border.width: 1
    border.color: view.theme.panelBorder

    Column {
      id: body
      x: view.theme.fontSize * 2
      y: view.theme.fontSize * 2
      width: parent.width - view.theme.fontSize * 4
      spacing: view.theme.fontSize

      Text {
        textFormat: Text.PlainText
        text: "Statistics"
        color: view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize * 1.5
        font.bold: true
      }

      Grid {
        columns: 2
        columnSpacing: view.theme.fontSize * 3
        rowSpacing: view.theme.fontSize
        visible: view.rows.length > 0

        Repeater {
          model: view.rows

          Column {
            required property var modelData
            Text {
              textFormat: Text.PlainText
              text: parent.modelData.value
              color: view.theme.accent
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSize * 2
              font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              text: parent.modelData.label
              color: view.theme.muted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSize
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
        color: view.problem ? view.theme.urgent : view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
      }

      HintBar {
        theme: view.theme
        text: view.hint
        scope: "stats"
        onKey: function(event) { view.key(event) }
      }
    }
  }
}
