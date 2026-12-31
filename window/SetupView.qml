pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Runtime.js" as Runtime
import "Session.js" as Session
import "Settings.js" as Settings
import "Setup.js" as Setup
import "Storage.js" as Storage

// The setup screen: one row per Setup.steps() entry. It owns the one Process
// that runs checks and confirmed steps, and sends its own server reads and
// writes. The window's dispatcher hands it keys through run().
Item {
  id: view

  required property Theme theme
  // Setup's server reads and writes: core's config.
  property var config: null
  // Suwayomi's server.json: the probe checks it, and the move reads it.
  property string suwayomiConfigPath: ""
  property string home: ""
  // The window folder, a path: Setup writes launcher lines that name it.
  property string windowDir: ""
  property string coreConfigPath: ""

  property string keyScope: "setup"
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool live: !blocked && keyScope === "setup"
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  property bool seen: false

  property var setup: Setup.initial()
  property int cursor: 0
  property bool editing: false
  property string message: ""
  readonly property bool confirming: setup.confirm !== null
  // The folder waiting on its existence check.
  property string folder: ""
  property bool checked: false
  property bool offered: false
  // Setup.offersOnStart() for this window.
  property bool offers: true
  // The window runs from the repo's window/, beside server/ and sync/.
  readonly property var steps: Setup.steps(setup)
  readonly property var current: steps[cursor]
  readonly property var currentStatus: Setup.status(setup, current.id)
  readonly property var bodyItem: bodyLoader.item
  readonly property var field: bodyItem ? bodyItem.field : null

  signal key(var event)
  // The first check found a required step not done.
  signal needed()
  // A step changed the server's config or settings.
  signal wrote()
  // The move filled core's library and settings.
  signal moved()
  signal editEnded()

  property var presses: Menus.presses()

  onConfirmingChanged: if (confirming) {
    confirmSettle.restart()
    if (bodyItem) Qt.callLater(bodyItem.revealDetail)
  }
  onEditingChanged: if (editing && bodyItem) Qt.callLater(bodyItem.revealDetail)
  onCurrentStatusChanged: if (currentStatus.qr && bodyItem) Qt.callLater(bodyItem.revealDetail)

  Timer {
    id: confirmSettle
    interval: Application.styleHints.mouseDoubleClickInterval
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

  // A click moves the cursor as j and k do; a double click then sends Enter.
  function point(index, twice) {
    if (!live || editing || confirming) return
    const same = Menus.takes(presses, "row", index)
    cursor = index
    if (twice && same) {
      if (!Menus.takes(presses, "setup.activate", index, true)) return
      key(Commands.enter())
    }
  }

  function activateStep(index) {
    if (!live || editing || confirming) return
    if (!Menus.takes(presses, "setup.activate", index, true)) return
    cursor = index
    const event = Commands.press("setup.activate", "setup")
    if (event) key(event)
    else run("setup.activate")
  }

  function answerConfirm(yes) {
    if (!live || !confirming || editing) return
    if (!Menus.takes(presses, yes ? "setup.confirm" : "setup.cancel", undefined, true)) return
    key(yes ? { key: Qt.Key_Y, text: "y", modifiers: 0 } : Commands.escape())
  }

  function finishEdit(save) {
    if (!live || !editing) return
    if (!Menus.takes(presses, save ? "setup.commit" : "setup.cancel", undefined, true)) return
    key(save ? Commands.enter() : Commands.escape())
  }

  Component.onCompleted: {
    if (visible) seen = true
    check()
  }
  onVisibleChanged: if (visible) seen = true
  onConfigChanged: readServer()

  function start(id, command) {
    message = ""
    setup = Setup.reduce(setup, { type: "start", id: id })
    proc.job = id
    proc.command = command
    proc.running = true
  }

  function check() {
    if (!setup.job) start("probe", Setup.probeCommand(suwayomiConfigPath, "", view.windowDir, false, coreConfigPath))
  }

  function post(payload, done) {
    return Session.send(config, payload, done)
  }

  function readServer() {
    if (!config) return
    post(Setup.serverPayload(), function(reply) {
      view.setup = Setup.reduce(view.setup, { type: "server", reply: reply })
      view.checkPhones()
      view.offer()
    })
    post(Setup.FLARE_SETTINGS, function(reply) {
      view.setup = Setup.reduce(view.setup, { type: "flare", reply: reply })
      view.offer()
    })
    // A move core runs goes on while the window is closed: read where it stands.
    readMove()
  }

  function readMove() {
    if (!config) return
    post(Setup.MOVE_STATUS, function(reply) {
      var was = view.setup.move && view.setup.move.state
      view.setup = Setup.reduce(view.setup, { type: "move", reply: reply })
      if (was !== "running" || view.setup.move.state === "running") return
      // The move wrote core's metas (the sync folder too) and library.
      if (view.setup.move.state === "done") view.moved()
      view.check()
    })
  }

  function startMove() {
    setup = Setup.reduce(setup, { type: "start", id: "move" })
    if (!config) return setup = Setup.reduce(setup, { type: "move", reply: { state: "no-config", message: "" } })
    post(Setup.movePayload({
      serverConfig: suwayomiConfigPath,
      serverRoot: Storage.root({ HOME: home, MIHARCHY_SERVER_ROOT: Quickshell.env("MIHARCHY_SERVER_ROOT") }),
      home: home
    }), function(reply) {
      view.setup = Setup.reduce(view.setup, { type: "move", reply: reply })
    })
  }

  // Core runs the move as a job: follow it until it ends.
  Timer {
    interval: 1000
    repeat: true
    running: !!view.setup.move && view.setup.move.state === "running"
    onTriggered: view.readMove()
  }

  // Core does not answer yet, as right after its unit starts: read again.
  Timer {
    interval: 3000
    repeat: true
    running: view.visible && !!view.setup.move && view.setup.move.state === "unknown"
    onTriggered: view.readServer()
  }

  // The sync folder lives in server meta, so the phone check follows the
  // server reply; the offer waits for it (Setup.offers). Never over a y/n
  // prompt or the folder field: a job start would clear them.
  function checkPhones() {
    if (!setup.job && !setup.confirm && !editing && setup.server && setup.server.syncFolder) start("phones", Setup.phoneProbeCommand(setup.server.syncFolder))
  }

  // Where Syncthing stands, while no phone backup has landed: the step's text,
  // its y and the QR code of this desktop's ID follow from it. With no
  // runtime folder (Runtime.js) the ID shows as text only.
  function checkSyncthing() {
    var p = setup.phones
    if (setup.job || setup.confirm || editing || !p || p.count || p.autobackup) return
    start("syncthing", Setup.syncthingProbeCommand(setup.server.syncFolder, Runtime.folder() ? Runtime.folder() + "/syncthing-id.png" : ""))
  }

  // The install terminal returns at once: check again until the packages are in.
  Timer {
    interval: 5000
    repeat: true
    running: view.visible && Setup.installing(view.setup)
    onTriggered: if (!view.setup.confirm && !view.editing) view.check()
  }

  // A phone backup lands while Setup is open: check again on our own. Also
  // while still checking, in case the first check was skipped over a prompt.
  Timer {
    interval: 15000
    repeat: true
    running: view.visible && ["todo", "checking"].indexOf(Setup.status(view.setup, "phoneBackups").state) !== -1
    onTriggered: view.checkPhones()
  }

  // Once a session: open on optional steps the user has not been shown, then
  // record them so a skipped step stays quiet until it changes.
  function offer() {
    if (offered || !offers || !Setup.unoffered(setup).length) return
    offered = true
    needed()
    post(Setup.offerPayload(setup), function() {})
  }

  function finished(id, text) {
    setup = Setup.reduce(setup, { type: "finish", id: id, text: text })
    if (id === "phones") {
      checkSyncthing()
      return offer()
    }
    if (id === "syncthing") return
    if (id === "probe") {
      readServer()
      if (checked) return
      checked = true
      cursor = Setup.next(setup)
      if (Setup.incomplete(setup)) needed()
      return
    }
    var save = Setup.savePayload(id, setup.results[id], folder)
    if (save) {
      post(save, function(reply) {
        if (reply.state !== "ok") view.message = "Saving to the server failed: " + (reply.message || reply.state) + "."
        view.wrote()
        view.readServer()
      })
    }
    if (id === "coreService") wrote()
    check()
  }

  function endEdit() {
    editing = false
    message = ""
    editEnded()
  }

  // id: a setup.* command id from Commands.js.
  function run(id) {
    switch (id) {
      case "setup.up":
      case "setup.down":
        cursor = Commands.moveCursor(cursor, id === "setup.up" ? -1 : 1, steps.length)
        break
      case "setup.activate":
        var act = Setup.action(setup, current.id)
        if (act === "check") check()
        if (act === "confirm") setup = Setup.reduce(setup, { type: "confirm", id: current.id })
        if (act === "edit") {
          seen = true
          if (field) field.text = setup.server.syncFolder || home + "/"
          editing = true
          if (field) field.forceActiveFocus()
        }
        break
      case "setup.confirm":
        if (setup.confirm === "move") return startMove()
        start(setup.confirm, Setup.runCommand(setup.confirm, { windowDir: view.windowDir, coreConfigPath: coreConfigPath, folder: setup.server ? setup.server.syncFolder : "", pair: Setup.pairing(setup), install: Setup.status(setup, setup.confirm).command || "" }))
        break
      case "setup.cancel":
        if (editing) endEdit()
        else setup = Setup.reduce(setup, { type: "cancel" })
        break
      case "setup.commit":
        var c = Settings.commitFolder(field ? field.text : "", home)
        if ("error" in c) {
          message = c.error
        } else {
          endEdit()
          folder = c.folder
          start("syncFolder", Setup.runCommand("syncFolder", { folder: folder }))
        }
        break
    }
  }

  Process {
    id: proc
    property string job: ""
    stdout: StdioCollector {
      id: output
      // Live text, so a long step such as the core build shows progress.
      waitForEnd: false
      onStreamFinished: view.finished(proc.job, text)
    }
  }

  Loader {
    id: bodyLoader
    anchors.fill: parent
    active: view.seen

    sourceComponent: Flickable {
      id: flick
      readonly property alias field: folderInput
      function revealDetail() {
        detailCol.forceLayout()
        col.forceLayout()
        flick.contentY = Math.max(0, col.implicitHeight - flick.height)
      }
      anchors.fill: parent
      anchors.leftMargin: view.pad
      anchors.rightMargin: view.pad
      anchors.topMargin: view.theme.px(16)
      anchors.bottomMargin: view.theme.px(16)
      contentHeight: col.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      clip: true

      readonly property real maxWidth: Math.min(width, view.theme.px(720))

      Column {
        id: col
        width: flick.maxWidth
        spacing: view.theme.px(16)
        onImplicitHeightChanged: if (view.confirming || view.editing || !!view.currentStatus.qr) flick.contentY = Math.max(0, implicitHeight - flick.height)

        Column {
          width: parent.width
          spacing: view.theme.px(4)

          Text {
            textFormat: Text.PlainText
            text: "Setup"
            color: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(20)
            font.weight: Font.DemiBold
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            text: "Miharchy needs these pieces. Nothing on the system changes until you confirm a step."
            color: view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }
        }

        Column {
          width: parent.width
          spacing: view.theme.px(4)

          Repeater {
            model: view.steps

            Rectangle {
              id: row
              required property var modelData
              required property int index
              readonly property bool current: index === view.cursor
              readonly property var info: Setup.status(view.setup, modelData.id)
              readonly property string status: info.state
              readonly property string act: Setup.action(view.setup, modelData.id) || ""
              readonly property bool busy: status === "running" || status === "checking"
              width: parent.width
              height: view.theme.px(44)
              radius: view.theme.px(8)
              color: over.hovered ? view.theme.surface : "transparent"
              border.width: current ? 2 : 0
              border.color: view.live && !view.editing && !view.confirming ? view.theme.accent : view.theme.cursorIdle

              HoverHandler { id: over }

              MouseArea {
                anchors.fill: parent
                onClicked: view.point(row.index, false)
                onDoubleClicked: view.point(row.index, true)
              }

              Icon {
                id: stateIcon
                anchors.left: parent.left
                anchors.leftMargin: view.theme.px(12)
                anchors.verticalCenter: parent.verticalCenter
                name: row.status === "done" ? "check" : row.busy ? "sync" : row.status === "todo" || row.status === "outdated" ? "unread" : "minus"
                size: view.theme.px(15)
                color: row.status === "done" ? view.theme.download : row.status === "todo" || row.status === "outdated" ? view.theme.urgent : view.theme.textMuted
              }

              Text {
                anchors.left: stateIcon.right
                anchors.leftMargin: view.theme.px(10)
                anchors.right: rightRow.left
                anchors.rightMargin: view.theme.px(12)
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                // Styled for the number's color; Setup.STEPS titles are constant text.
                textFormat: Text.StyledText
                text: "<font color='" + view.theme.textMuted + "'>" + (row.index + 1) + "</font> " + row.modelData.title
                color: view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
                font.weight: Font.Medium
              }

              Row {
                id: rightRow
                anchors.right: parent.right
                anchors.rightMargin: view.theme.px(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: view.theme.px(10)

                Text {
                  textFormat: Text.PlainText
                  anchors.verticalCenter: parent.verticalCenter
                  text: row.info.label || ({ todo: "to do", outdated: "out of date", unavailable: "no docker" })[row.status] || row.status
                  color: row.status === "todo" || row.status === "outdated" ? view.theme.urgent : row.status === "done" ? view.theme.download : view.theme.textMuted
                  font.family: view.theme.fontFamily
                  font.pixelSize: view.theme.px(12)
                  font.weight: Font.Medium
                }

                Button {
                  visible: row.act !== ""
                  theme: view.theme
                  height: view.theme.px(28)
                  variant: row.act === "confirm" && (row.status === "todo" || row.status === "outdated") ? "primary" : "secondary"
                  disabled: view.editing || view.confirming
                  text: row.act === "edit" ? "Set folder" : row.act === "check" ? "Check" : "Run"
                  tipLayer: view.tipLayer || view
                  onClicked: view.activateStep(row.index)
                }
              }
            }
          }
        }

        Rectangle {
          width: parent.width
          height: detailCol.implicitHeight + view.theme.px(24)
          radius: view.theme.px(12)
          color: view.theme.surface
          border.width: 1
          border.color: view.theme.borderSubtle

          Column {
            id: detailCol
            x: view.theme.px(16)
            y: view.theme.px(12)
            width: parent.width - view.theme.px(32)
            spacing: view.theme.px(10)

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.Wrap
              visible: text !== ""
              text: view.currentStatus.detail
              color: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
            }

            // This desktop's Syncthing ID, for the phone to scan: black on white.
            Rectangle {
              visible: !!view.currentStatus.qr
              width: qrImg.width + view.theme.px(16)
              height: qrImg.height + view.theme.px(16)
              radius: view.theme.px(8)
              color: "#FFFFFF"

              Image {
                id: qrImg
                anchors.centerIn: parent
                source: view.currentStatus.qr ? "file://" + view.currentStatus.qr : ""
                cache: false
                smooth: false
                width: view.theme.px(144)
                height: width
                fillMode: Image.PreserveAspectFit
              }
            }

            Rectangle {
              visible: !!view.currentStatus.command && view.currentStatus.state === "todo"
              width: parent.width
              height: cmdText.implicitHeight + view.theme.px(12)
              radius: view.theme.px(6)
              color: view.theme.canvas
              border.width: 1
              border.color: view.theme.borderSubtle

              Text {
                id: cmdText
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: view.theme.px(10)
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: Text.WrapAnywhere
                text: "$ " + (view.currentStatus.command || "")
                color: view.theme.accentText
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(12)
              }
            }

            // y/n confirm: two buttons in place.
            Column {
              visible: view.confirming
              width: parent.width
              spacing: view.theme.px(10)

              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: view.currentStatus.prompt || view.current.prompt || ""
                color: view.theme.accentText
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
                font.weight: Font.DemiBold
              }

              Row {
                spacing: view.theme.px(8)

                Button {
                  theme: view.theme
                  height: view.theme.px(34)
                  variant: "primary"
                  holdOff: confirmSettle.running
                  text: "Run"
                  tipLayer: view.tipLayer || view
                  onClicked: view.answerConfirm(true)
                }

                Button {
                  theme: view.theme
                  height: view.theme.px(34)
                  holdOff: confirmSettle.running
                  text: "Cancel"
                  tipLayer: view.tipLayer || view
                  onClicked: view.answerConfirm(false)
                }
              }
            }

            // Sync folder editor: Field + Save and Cancel buttons.
            Row {
              visible: view.editing
              width: parent.width
              spacing: view.theme.px(8)

              Field {
                width: parent.width - setupSave.width - setupCancel.width - view.theme.px(16)
                theme: view.theme
                input: folderInput
                placeholder: "~/Sync/Mihon"
                tipLayer: view.tipLayer || view
                onCleared: {
                  folderInput.text = ""
                  folderInput.forceActiveFocus()
                }

                TextInput {
                  id: folderInput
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

              Button {
                id: setupSave
                theme: view.theme
                height: view.theme.px(34)
                variant: "primary"
                text: "Save"
                tipLayer: view.tipLayer || view
                onClicked: view.finishEdit(true)
              }

              Button {
                id: setupCancel
                theme: view.theme
                height: view.theme.px(34)
                text: "Cancel"
                tipLayer: view.tipLayer || view
                onClicked: view.finishEdit(false)
              }
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              visible: text !== ""
              wrapMode: Text.Wrap
              text: view.message
              color: view.theme.urgent
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              // The running shell job's output; core runs the move, so it has none here.
              visible: view.currentStatus.state === "running" && view.current.id === proc.job && proc.running && text !== ""
              wrapMode: Text.Wrap
              text: output.text.replace(/\s+$/, "").split("\n").slice(-12).join("\n")
              color: view.theme.textMuted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }

            Text {
              textFormat: Text.PlainText
              readonly property var result: view.setup.results[view.current.id] || null
              width: parent.width
              visible: result !== null && view.currentStatus.state !== "running"
              wrapMode: Text.Wrap
              text: result ? (result.code === 0 ? "" : "Failed with exit status " + result.code + ".\n") + result.output : ""
              color: result && result.code !== 0 ? view.theme.urgent : view.theme.textMuted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }
          }
        }
      }
    }
  }
}
