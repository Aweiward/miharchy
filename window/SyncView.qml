pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Sync.js" as Sync
import "Session.js" as Session

// Sync now: runs the sync on miharchy-core and shows its result in a panel over the
// window. Sync.js decides; Main.qml forwards every "sync." command to
// run(). Closing the panel leaves a running sync to finish.
Rectangle {
  id: view

  required property Theme theme
  property bool open: false
  property var sync: Sync.initial()
  // "sync" shows the last sync; "health" shows sync health (Enter on its Settings row).
  property string mode: "sync"
  property var health: ({ state: "idle" })
  readonly property bool healthMode: mode === "health"
  property var config: null
  property bool coreHealthBusy: false
  readonly property var report: healthMode ? (health.state === "ready" ? [Sync.healthSummary(health.health, Date.now())] : [])
    : sync.state === "done" || sync.state === "held" ? Sync.report(sync) : []
  readonly property string ownScope: sync.state === "held" && !healthMode ? "sync-held" : "sync"
  property string keyScope: ownScope
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool live: open && !blocked && keyScope === ownScope
  property var presses: Menus.presses()

  // A sync finished and changed the desktop library.
  signal synced()
  // A click on a key in the hint sends that key, as typed.
  signal key(var event)

  visible: open
  color: theme.scrim

  onSyncChanged: if (sync.state === "held" && !healthMode) heldSettle.restart()

  Timer {
    id: heldSettle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  function press(id, once) {
    if (!live || !Menus.takes(presses, id, undefined, once === true)) return
    const event = Commands.press(id, ownScope)
    if (event) key(event)
    else run(id)
  }

  function run(id) {
    switch (id) {
      case "sync.health":
        mode = "health"
        open = true
        refreshHealth()
        break
      case "sync.now":
        mode = "sync"
        open = true
        if (sync.state === "running") return
        sync = Sync.reduce(sync, { type: "start" })
        coreSync(false)
        break
      case "sync.apply":
        // Never from the health panel: a held sync the user kept stays held there.
        if (sync.state !== "held" || healthMode) return
        sync = Sync.reduce(sync, { type: "apply" })
        coreSync(true)
        break
      case "sync.close":
        open = false
        break
    }
  }

  function coreSync(apply) {
    // A missing core.json leaves config null: say so, never "Syncing" for ever.
    if (!config) return finishSync({ state: "no-config" })
    Session.send(config, Sync.corePayload(apply), finishSync)
  }

  function finishSync(reply) {
    sync = Sync.reduce(sync, { type: "reply", reply: reply })
    if (sync.state === "done") synced()
    refreshHealth()
  }

  // Reads only, so it may run beside a sync; the Settings row shows the result too.
  function refreshHealth() {
    if (coreHealthBusy) return
    if (!config) {
      health = Sync.healthReply({ state: "no-config" })
      return
    }
    coreHealthBusy = true
    Session.send(config, Sync.HEALTH_PAYLOAD, function(reply) {
      view.coreHealthBusy = false
      view.health = Sync.healthReply(reply)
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

  // Over the whole window: clicks, right-clicks and wheel never reach beneath.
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
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(view.theme.px(24), parent.height * 0.12)
        width: Math.min(parent.width - view.theme.px(48), view.theme.px(560))
        readonly property real maxBody: Math.max(view.theme.px(160), parent.height - y * 2 - view.theme.px(64))
        readonly property real listSpace: Math.max(0, maxBody - summaryColumn.implicitHeight - buttons.height - hint.height - view.theme.px(32))
        readonly property real listHeight: list.count > 0 ? Math.min(list.contentHeight, listSpace) : 0
        height: view.theme.px(48 + 16) + summaryColumn.implicitHeight + (listHeight > 0 ? listHeight + view.theme.px(8) : 0) + buttons.height + hint.height + view.theme.px(24)
        implicitHeight: 0
        theme: view.theme
        title: view.healthMode ? "Phone sync" : "Sync"
        tipLayer: view.tipLayer || view
        onClosed: view.press("sync.close")

        Column {
          id: summaryColumn
          width: parent.width
          spacing: view.theme.px(6)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: !view.report.length
            wrapMode: Text.Wrap
            text: view.healthMode ? (view.health.state === "failed" ? view.health.message : "Reading the newest phone backup.")
              : view.sync.state === "running" ? "Syncing with the sync folder. This takes a few seconds." : view.sync.message || ""
            color: (view.healthMode ? view.health.state : view.sync.state) === "failed" ? view.theme.urgent : view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          Repeater {
            model: view.report

            Text {
              textFormat: Text.PlainText
              required property string modelData
              width: summaryColumn.width
              wrapMode: Text.Wrap
              text: modelData
              color: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
            }
          }
        }

        ListView {
          id: list
          anchors.top: summaryColumn.bottom
          anchors.topMargin: view.theme.px(8)
          width: parent.width
          height: panel.listHeight
          visible: count > 0
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          spacing: view.theme.px(3)
          model: view.healthMode ? (view.health.state === "ready" ? Sync.healthLines(view.health.health) : [])
            : view.sync.state === "done" ? view.sync.unreachable.map(function(u) {
              return { text: "  " + u.manga + (u.chapter ? ", " + u.chapter : "") + ": " + u.change, urgent: true }
            }) : []

          delegate: Text {
            textFormat: Text.PlainText
            required property var modelData
            width: list.width
            wrapMode: Text.Wrap
            text: modelData.text
            color: modelData.urgent ? view.theme.urgent : view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }
        }

        Row {
          id: buttons
          anchors.bottom: hint.top
          anchors.bottomMargin: view.theme.px(10)
          anchors.right: parent.right
          spacing: view.theme.px(8)

          Button {
            visible: view.sync.state === "held" && !view.healthMode
            theme: view.theme
            height: view.theme.px(34)
            variant: "danger"
            icon: "sync"
            holdOff: heldSettle.running
            text: "Apply"
            command: "sync.apply"
            tipLayer: view.tipLayer || view
            onKey: view.press("sync.apply", true)
            onRun: view.press("sync.apply", true)
          }

          Button {
            visible: view.sync.state === "held" && !view.healthMode
            theme: view.theme
            height: view.theme.px(34)
            text: "Keep"
            command: "sync.close"
            tipLayer: view.tipLayer || view
            onKey: view.press("sync.close")
            onRun: view.press("sync.close")
          }

          Button {
            visible: !(view.sync.state === "held" && !view.healthMode)
            theme: view.theme
            height: view.theme.px(34)
            variant: view.sync.state === "running" && !view.healthMode ? "secondary" : "primary"
            text: view.sync.state === "running" && !view.healthMode ? "Hide" : "Close"
            command: "sync.close"
            tipLayer: view.tipLayer || view
            onKey: view.press("sync.close")
            onRun: view.press("sync.close")
          }
        }

        HintBar {
          id: hint
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          theme: view.theme
          maxWidth: parent.width
          scope: view.ownScope
          text: view.healthMode ? "esc close" : view.sync.state === "running" ? "esc hide (the sync goes on)" : view.sync.state === "held" ? "y apply   esc keep" : "esc close"
          confirming: view.sync.state === "held" && !view.healthMode
          commandOf: function(event) { return Commands.dispatch({ view: view.ownScope }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
          onKey: function(event) { if (view.live) view.key(event) }
        }
      }
    }
  }
}
