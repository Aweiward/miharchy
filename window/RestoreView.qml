pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Restore.js" as Restore
import "Session.js" as Session

// Restore a backup: a panel over the window, the same shape as the sync
// result. Restore.js decides; Main.qml forwards every "restore." command
// to run(). Closing the panel leaves a running restore to finish.
Rectangle {
  id: view

  required property Theme theme
  // The sync folder, where the path starts.
  property string folder: ""
  property bool open: false
  property var restore: Restore.initial()
  readonly property bool editing: open && restore.step === "path"
  readonly property var panelItem: panelLoader.item
  readonly property var pathField: panelItem ? panelItem.pathField : null
  property var config: null
  property string keyScope: "restore-" + restore.step
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool live: open && !blocked && keyScope === "restore-" + restore.step
  property var presses: Menus.presses()

  signal key(var event)
  signal editEnded()
  // A restore finished and changed the desktop library.
  signal restored()

  visible: open
  color: theme.scrim

  onRestoreChanged: if (restore.step === "confirm") confirmSettle.restart()

  Timer {
    id: confirmSettle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  function close() {
    open = false
    editEnded()
  }

  // Opens the panel; a path fills the field over the last one.
  function openFile(path) {
    open = true
    restore = Restore.reduce(restore, { type: "open", folder: folder, path: path })
    if (editing && pathField) {
      pathField.text = restore.path
      pathField.forceActiveFocus()
    }
  }

  // Core's undo of the last sync: core names the file, which lives in its data folder.
  function openPreSync() {
    if (restore.step === "checking" || restore.step === "running") {
      open = true
      return
    }
    open = true
    restore = Restore.reduce(restore, { type: "check-presync" })
    coreSend(Restore.checkPayload(restore), "checked-reply")
  }

  function coreSend(payload, type) {
    var done = function(reply) {
      view.restore = Restore.reduce(view.restore, { type: type, reply: reply })
      if (view.restore.step === "done") view.restored()
    }
    // A missing core.json leaves config null: say so, never "Reading" for ever.
    if (!config) return done({ state: "no-config" })
    Session.send(config, payload, done)
  }

  function press(id, once) {
    if (!live || !Menus.takes(presses, id, undefined, once === true)) return
    if (id === "restore.commit") {
      key(Commands.enter())
      return
    }
    if (id === "restore.cancel") {
      key(Commands.escape())
      return
    }
    const event = Commands.press(id, "restore-" + restore.step)
    if (event) key(event)
    else run(id)
  }

  function run(id) {
    switch (id) {
      case "restore.open":
        openFile("")
        break
      case "restore.commit":
        restore = Restore.reduce(restore, { type: "check", text: pathField ? pathField.text : "", home: Quickshell.env("HOME") })
        if (restore.step !== "checking") break
        editEnded()
        coreSend(Restore.checkPayload(restore), "checked-reply")
        break
      case "restore.confirm":
        if (restore.step !== "confirm") break
        restore = Restore.reduce(restore, { type: "start" })
        coreSend(Restore.importPayload(restore), "finish-reply")
        break
      case "restore.cancel":
      case "restore.close":
        close()
        break
    }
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
    id: panelLoader
    anchors.fill: parent
    active: view.open
    sourceComponent: Item {
      readonly property alias pathField: field

      Panel {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(view.theme.px(24), parent.height * 0.12)
        width: Math.min(parent.width - view.theme.px(48), view.theme.px(560))
        readonly property real maxBody: Math.max(view.theme.px(160), parent.height - y * 2 - view.theme.px(64))
        readonly property real linesHeight: Math.min(reportColumn.implicitHeight, Math.max(view.theme.px(80), maxBody - (pathRow.visible ? pathRow.height + view.theme.px(12) : 0) - buttons.height - hintBar.height - view.theme.px(36)))
        height: view.theme.px(48 + 16) + (pathRow.visible ? pathRow.height + view.theme.px(12) : 0) + linesHeight + buttons.height + hintBar.height + view.theme.px(24)
        implicitHeight: 0
        theme: view.theme
        title: "Restore a backup"
        tipLayer: view.tipLayer || view
        onClosed: view.press(view.editing ? "restore.cancel" : "restore.close")

        Item {
          id: pathRow
          width: parent.width
          height: view.theme.px(34)
          visible: view.restore.step === "path"

          Field {
            anchors.fill: parent
            theme: view.theme
            input: field
            placeholder: "/path/to/backup.tachibk"
            tipLayer: view.tipLayer || view
            onCleared: {
              field.text = ""
              field.forceActiveFocus()
            }

            TextInput {
              id: field
              anchors.fill: parent
              verticalAlignment: TextInput.AlignVCenter
              clip: true
              color: view.theme.textPrimary
              selectionColor: view.theme.accentWash
              selectedTextColor: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              Keys.onPressed: function(event) { view.key(event) }
            }
          }
        }

        Flickable {
          id: reportFlick
          anchors.top: pathRow.visible ? pathRow.bottom : parent.top
          anchors.topMargin: pathRow.visible ? view.theme.px(12) : 0
          width: parent.width
          height: panel.linesHeight
          contentHeight: reportColumn.implicitHeight
          boundsBehavior: Flickable.StopAtBounds
          clip: true

          Column {
            id: reportColumn
            width: reportFlick.width
            spacing: view.theme.px(4)

            Repeater {
              model: Restore.lines(view.restore)

              Text {
                textFormat: Text.PlainText
                required property string modelData
                width: reportColumn.width
                wrapMode: Text.Wrap
                text: modelData
                color: view.restore.step === "failed" || view.restore.error ? view.theme.urgent : view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
              }
            }
          }
        }

        Row {
          id: buttons
          anchors.bottom: hintBar.top
          anchors.bottomMargin: view.theme.px(10)
          anchors.right: parent.right
          spacing: view.theme.px(8)

          Button {
            visible: view.restore.step === "path"
            theme: view.theme
            height: view.theme.px(34)
            text: "Cancel"
            tipLayer: view.tipLayer || view
            onClicked: view.press("restore.cancel")
          }

          Button {
            visible: view.restore.step === "path"
            theme: view.theme
            height: view.theme.px(34)
            variant: "primary"
            text: "Check"
            tipLayer: view.tipLayer || view
            onClicked: view.press("restore.commit", true)
          }

          Button {
            visible: view.restore.step === "confirm"
            theme: view.theme
            height: view.theme.px(34)
            text: "Cancel"
            command: "restore.close"
            tipLayer: view.tipLayer || view
            onKey: view.press("restore.close")
            onRun: view.press("restore.close")
          }

          Button {
            visible: view.restore.step === "confirm"
            theme: view.theme
            height: view.theme.px(34)
            variant: "primary"
            holdOff: confirmSettle.running
            text: "Restore"
            command: "restore.confirm"
            tipLayer: view.tipLayer || view
            onKey: view.press("restore.confirm", true)
            onRun: view.press("restore.confirm", true)
          }

          Button {
            visible: view.restore.step === "checking" || view.restore.step === "running"
            theme: view.theme
            height: view.theme.px(34)
            text: "Hide"
            command: "restore.close"
            tipLayer: view.tipLayer || view
            onKey: view.press("restore.close")
            onRun: view.press("restore.close")
          }

          Button {
            visible: view.restore.step === "done" || view.restore.step === "failed"
            theme: view.theme
            height: view.theme.px(34)
            variant: "primary"
            text: "Close"
            command: "restore.close"
            tipLayer: view.tipLayer || view
            onKey: view.press("restore.close")
            onRun: view.press("restore.close")
          }
        }

        HintBar {
          id: hintBar
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          theme: view.theme
          maxWidth: parent.width
          text: Restore.hint(view.restore)
          scope: view.editing ? "" : "restore-" + view.restore.step
          confirming: view.restore.step === "confirm"
          commandOf: function(event) { return Commands.dispatch({ view: "restore-" + view.restore.step, editing: view.editing ? "restore" : "" }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
          onKey: function(event) { if (view.live) view.key(event) }
        }
      }
    }
  }
}
