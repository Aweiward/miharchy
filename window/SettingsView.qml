pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "Backup.js" as Backup
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session
import "Settings.js" as Settings
import "Storage.js" as Storage
import "Sync.js" as Sync
import "Trackers.js" as Trackers

// The Settings view: one row per Settings.MAIN entry under a header per
// section, the cache clear (row Settings.MAIN.length) under the storage
// sizes, one per Storage.ACTIONS entry, the Settings.TRACKER rows, then one
// per tracker the server offers (from trackerStart). Its
// edit fields send every key to `key` first, so the window's one
// dispatcher decides what Esc and Enter do. The tracker rows talk to the
// server themselves; Trackers.js decides.
Item {
  id: view

  required property Theme theme
  // Settings' server is miharchy-core (#385): every row, the trackers,
  // storage and the backup talk to core.
  property var config: null
  property string configPath: ""
  // Rows core stores but does not act on yet (settings.get's unapplied).
  property var unapplied: []
  // A save core refused: { key, message }.
  property var refusal: ({ key: "", message: "" })
  // The Download folder row's move (DownloadsMove.note), and whether it failed.
  property string moveNote: ""
  property bool moveFailed: false
  property var trackers: Trackers.initial()
  readonly property bool loginEditing: Trackers.editing(trackers)
  readonly property string loginStep: loginEditing ? trackers.login.step : ""
  property var values: ({})
  // The user's categories, for the default category row.
  property var categories: []
  property int cursor: 0
  property bool editing: false
  // Model.problem() of the settings state, or null.
  property var problem: null
  property string editError: ""
  // Set editStart before editing turns on; editValue follows the field.
  property string editStart: ""
  property string editValue: ""

  property string keyScope: "settings"
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool live: !blocked && keyScope === "settings"
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  readonly property real maxRowWidth: Math.min(flick.width, theme.px(720))

  // Bytes from core's storage.get, null until it answers; the note is the
  // last clear's outcome.
  property var storage: null
  property string storageNote: ""
  property bool clearing: false
  property bool measuring: false
  // The data actions (#450): the one a first Enter armed (-1 none), the one
  // running (-1 none), and each one's last outcome.
  property int armedAction: -1
  property int runningAction: -1
  property var actionNotes: Storage.ACTIONS.map(function() { return "" })
  readonly property int trackerStart: Settings.cursorCount(Storage.ACTIONS.length, 0)
  // Any move, or leaving the view, or an overlay taking keys drops an armed action.
  onCursorChanged: armedAction = -1
  onLiveChanged: if (!live) armedAction = -1
  onArmedActionChanged: if (armedAction !== -1) armSettle.restart()
  // A string, so a settings load that keeps the folder measures nothing.
  readonly property string downloadsPath: values.downloadsPath || ""

  // Create a backup: the job and its outcome, which the action row
  // shows as its value.
  property var backup: Backup.initial()
  // Sync health, which SyncView reads; healthWanted asks it to read again.
  property var health: ({ state: "idle" })
  // The library check's count, LibraryCheckView.countText; checkWanted asks it to load.
  property string checkCount: ""
  readonly property var notes: ({
    createBackup: Backup.note(backup),
    syncHealth: health.state === "ready" ? Sync.healthSummary(health.health, Date.now()) : health.state === "failed" ? health.message : "",
    libraryCheck: checkCount
  })

  signal key(var event)
  signal command(string id)
  signal editEnded()
  signal healthWanted()
  signal checkWanted()
  // A click puts Main.qml's cursor on a row; a double click then sends Enter.
  signal picked(int index)

  property var presses: Menus.presses()

  Timer {
    id: armSettle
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

  function point(index, twice) {
    if (!live || editing || loginEditing) return
    const same = Menus.takes(presses, "row", index)
    picked(index)
    if (twice && same) {
      const target = Settings.target(index, Storage.ACTIONS.length)
      const isDestructive = target.cache || ("action" in target && !!Storage.ACTIONS[target.action].armed)
      if (!Menus.takes(presses, "settings.activate", index, isDestructive)) return
      key(Commands.enter())
    }
  }

  // One click on a row's switch, choice, field trigger, or action button.
  function activateRow(index, once, tag) {
    if (!live || editing || loginEditing) return
    if (!Menus.takes(presses, tag || "settings.activate", index, once === true)) return
    picked(index)
    key(Commands.enter())
  }

  function keepAction() {
    if (!live || !Menus.takes(presses, "settings.keep")) return
    armedAction = -1
  }

  function runShortcut(id) {
    if (!live || editing || loginEditing) return
    if (!Menus.takes(presses, id, undefined, true)) return
    const event = Commands.press(id, "settings")
    if (event) key(event)
    else command(id)
  }

  function commitEdit(accept) {
    if (!editing || keyScope !== "settings" || blocked) return
    if (!Menus.takes(presses, accept ? "settings.commit" : "settings.cancel", undefined, true)) return
    key(accept ? Commands.enter() : Commands.escape())
  }

  function commitLogin(accept) {
    if (!loginEditing || keyScope !== "settings" || blocked) return
    if (!Menus.takes(presses, accept ? "login.commit" : "login.cancel", undefined, true)) return
    key(accept ? Commands.enter() : Commands.escape())
  }

  function copyLoginNote() {
    if (!loginNote.text) return
    if (loginNote.selectedText) {
      loginNote.copy()
    } else {
      loginNote.selectAll()
      loginNote.copy()
      loginNote.deselect()
    }
    if (loginEditing) loginField.forceActiveFocus()
  }

  // The setting rows are made when the view first shows, and kept: start-up
  // would build all of them behind the Library.
  property bool seen: false
  Component.onCompleted: if (visible) seen = true
  onVisibleChanged: if (visible) {
    seen = true
    armedAction = -1
    healthWanted()
    checkWanted()
    loadTrackers()
    storageNote = ""
    measure()
  } else {
    armedAction = -1
  }
  onDownloadsPathChanged: if (visible) measure()
  onConfigChanged: {
    trackers = Trackers.initial()
    loadTrackers()
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  // Never during a login: reading the trackers makes a new MyAnimeList
  // link, and the old one the browser holds stops working.
  function loadTrackers() {
    if (!visible || trackers.login) return
    if (!config) {
      trackers = Trackers.reduce(trackers, { type: "no-config" })
      return
    }
    trackers = Trackers.reduce(trackers, { type: "request" })
    send(Trackers.listPayload(), function(reply) {
      view.trackers = Trackers.reduce(view.trackers, { type: "list", reply: reply })
    })
  }

  function startLogin(i) {
    trackers = Trackers.begin(trackers, i)
    advance()
  }

  function advance() {
    var payload = Trackers.loginPayload(trackers)
    if (!payload) return
    var answer = trackers.login.step === "link" ? "link" : "reply"
    trackers = Trackers.reduce(trackers, { type: "sent" })
    send(payload, function(reply) {
      view.trackers = Trackers.reduce(view.trackers, { type: answer, reply: reply })
      var l = view.trackers.login
      if (answer === "link" && l && l.step === "paste") {
        browser.command = ["xdg-open", l.url]
        browser.running = true
      }
    })
  }

  // r: the trackers and the storage rows read their server again.
  function reload() {
    loadTrackers()
    if (!visible) return
    storageNote = ""
    measure()
  }

  function measure() {
    if (measuring) return
    if (!config) {
      storageNote = Model.problem({ state: "no-config" }, configPath).title
      return
    }
    measuring = true
    send(Storage.SIZES_PAYLOAD, function(reply) {
      view.measuring = false
      if (reply.state === "ok") view.storage = reply.data
      else view.storageNote = reply.message || Model.problem(reply, view.configPath).title
    })
  }

  function clearCache() {
    if (!config || clearing || measuring || !storage) return
    clearing = true
    storageNote = ""
    send(Storage.CORE_CLEAR_PAYLOAD, function(reply) {
      view.clearing = false
      view.storageNote = reply.state === "ok" ? "Freed " + Storage.format(reply.data.freed) : reply.message || Model.problem(reply, view.configPath).title
      view.measure()
    })
  }

  function runAction(i) {
    if (!config || runningAction !== -1) return
    var p = Storage.press(i, armedAction)
    armedAction = p.armed
    if (!p.run) return
    runningAction = i
    var notes = actionNotes.slice()
    notes[i] = ""
    actionNotes = notes
    send(Storage.ACTIONS[i].payload, function(reply) {
      view.runningAction = -1
      var after = view.actionNotes.slice()
      after[i] = Storage.outcome(i, reply) || reply.message || Model.problem(reply, view.configPath).title
      view.actionNotes = after
    })
  }

  function createBackup() {
    if (backup.state === "running") return
    backup = Backup.reduce(backup, { type: "start" })
    var done = function(reply) { view.backup = Backup.reduce(view.backup, { type: "reply", reply: reply }) }
    if (!config) return done({ state: "no-config" })
    send(Backup.PAYLOAD, done)
  }

  function run(id) {
    trackers = Trackers.reduce(trackers, id === "login.commit" ? { type: "commit", text: loginField.text } : { type: "cancel" })
    advance()
    if (!loginEditing) editEnded()
  }

  // The user's browser, opened by the Enter that started the login.
  Process { id: browser }

  // Each step of a login starts with an empty field.
  onLoginStepChanged: {
    if (!loginStep) return
    loginField.text = ""
    Qt.callLater(loginField.forceActiveFocus)
  }

  // The rows outgrow the window, so the list scrolls: with the wheel, and
  // to keep the cursor's row in view. The Columns place an item they just
  // showed only on the next frame, so the layout runs first.
  function reveal(item) {
    mainRows.forceLayout()
    trackerRows.forceLayout()
    content.forceLayout()
    var y = item.mapToItem(content, 0, 0).y
    if (y < flick.contentY) flick.contentY = y
    else if (y + item.height > flick.contentY + flick.height) flick.contentY = y + item.height - flick.height
  }

  // A setting row, with its section header above it. On the first row the
  // list goes to the top, so General's header and the problem line show.
  function revealRow(slot) {
    reveal(slot)
    if (cursor === 0) flick.contentY = 0
  }

  Flickable {
    id: flick
    objectName: "settingsFlick"
    anchors.fill: parent
    anchors.leftMargin: view.pad
    anchors.rightMargin: view.pad
    anchors.topMargin: view.theme.px(16)
    anchors.bottomMargin: view.theme.px(16)
    contentHeight: content.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Column {
      id: content
      width: flick.width
      spacing: view.theme.px(12)

      Item {
        width: view.maxRowWidth
        height: view.theme.px(36)

        Text {
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.leftMargin: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          text: "Settings"
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(20)
          font.weight: Font.DemiBold
        }

        Button {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          height: view.theme.px(32)
          text: "Setup"
          tip: "Open Setup"
          tipLayer: view.tipLayer || view
          onClicked: view.runShortcut("view.setup")
        }
      }

      Component {
        id: settingRow

        Column {
          id: slot
          required property var modelData
          required property int index
          readonly property int cursorIndex: Settings.cursorOf(modelData, Storage.ACTIONS.length)
          width: parent ? parent.width : 0

          // A section's header, as Storage, Data and Trackers have; the next sections get a gap above.
          Text {
            textFormat: Text.PlainText
            visible: Settings.startsSection(slot.modelData)
            height: visible ? implicitHeight : 0
            topPadding: slot.index > 0 ? view.theme.px(16) : view.theme.px(4)
            leftPadding: view.theme.px(10)
            bottomPadding: view.theme.px(6)
            text: slot.modelData.section
            color: view.theme.textMuted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(11)
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 0.6
          }

          Rectangle {
            id: row
            readonly property var modelData: slot.modelData
            readonly property int index: slot.cursorIndex
            readonly property bool current: index === view.cursor
            readonly property bool editingThis: current && view.editing
            readonly property bool isBool: modelData.type === "bool"
            readonly property bool isAction: modelData.type === "action"
            readonly property string shownValue: Settings.display(modelData, isAction ? view.notes[modelData.key] : view.values[modelData.key], view.categories)
            width: parent.width
            height: band.height + (editLoader.active ? editLoader.height + view.theme.px(8) : 0) + (rowError.visible ? rowError.height : 0)
            radius: view.theme.px(8)
            color: over.hovered ? view.theme.surface : "transparent"
            border.width: current ? 2 : 0
            border.color: view.live && !view.editing && !view.loginEditing ? view.theme.accent : view.theme.cursorIdle
            onCurrentChanged: if (current) view.revealRow(slot)
            onHeightChanged: if (current) view.revealRow(slot)

            HoverHandler { id: over }

            MouseArea {
              anchors.fill: parent
              onClicked: view.point(row.index, false)
              onDoubleClicked: view.point(row.index, true)
            }

            Item {
              id: band
              width: parent.width
              height: view.theme.px(42)

              Text {
                id: label
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.leftMargin: view.theme.px(10)
                anchors.right: controlSlot.left
                anchors.rightMargin: view.theme.px(12)
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: row.modelData.label
                color: view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
                font.weight: Font.Medium
              }

              Item {
                id: controlSlot
                anchors.right: parent.right
                anchors.rightMargin: view.theme.px(10)
                anchors.verticalCenter: parent.verticalCenter
                height: view.theme.px(32)
                width: row.isBool ? toggle.width : valuePill.width
                visible: !row.editingThis

                Switch {
                  id: toggle
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  visible: row.isBool
                  theme: view.theme
                  selected: view.values[row.modelData.key] === true
                  tipLayer: view.tipLayer || view
                  onClicked: view.activateRow(row.index, false)
                }

                Rectangle {
                  id: valuePill
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  visible: !row.isBool
                  height: view.theme.px(28)
                  readonly property string pillText: row.isAction && row.shownValue === "" ? (row.modelData.key === "createBackup" ? "Create" : "Open") : row.shownValue
                  width: Math.min(view.maxRowWidth * 0.52, valueText.implicitWidth + view.theme.px(20))
                  radius: view.theme.px(6)
                  color: pillArea.pressed ? view.theme.activeFill : pillArea.containsMouse ? view.theme.elevated : view.theme.surface
                  border.width: 1
                  border.color: pillArea.containsMouse ? view.theme.borderStrong : view.theme.borderSubtle

                  Text {
                    id: valueText
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: view.theme.px(10)
                    anchors.rightMargin: view.theme.px(10)
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideLeft
                    text: valuePill.pillText
                    color: row.isAction ? view.theme.textPrimary : view.theme.textSecondary
                    font.family: view.theme.fontFamily
                    font.pixelSize: view.theme.px(12)
                    font.weight: Font.Medium
                  }

                  MouseArea {
                    id: pillArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.activateRow(row.index, row.isAction)
                  }
                }
              }
            }

            // Edit field: instantiated only for the one row currently being edited.
            Loader {
              id: editLoader
              active: row.editingThis
              anchors.top: band.bottom
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: view.theme.px(10)
              anchors.rightMargin: view.theme.px(10)
              height: active ? view.theme.px(36) : 0

              sourceComponent: Row {
                id: editRow
                spacing: view.theme.px(8)

                Field {
                  id: editFrame
                  width: parent.width - saveBtn.width - cancelBtn.width - view.theme.px(16)
                  theme: view.theme
                  input: field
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
                    onTextChanged: if (row.editingThis) view.editValue = text
                    Keys.onPressed: function(event) { view.key(event) }
                    Component.onCompleted: {
                      text = view.editStart
                      view.editValue = text
                      selectAll()
                      forceActiveFocus()
                    }
                  }
                }

                Button {
                  id: saveBtn
                  theme: view.theme
                  height: view.theme.px(34)
                  variant: "primary"
                  text: "Save"
                  tipLayer: view.tipLayer || view
                  onClicked: view.commitEdit(true)
                }

                Button {
                  id: cancelBtn
                  theme: view.theme
                  height: view.theme.px(34)
                  text: "Cancel"
                  tipLayer: view.tipLayer || view
                  onClicked: view.commitEdit(false)
                }
              }
            }

            Text {
              id: rowError
              textFormat: Text.PlainText
              anchors.top: editLoader.active ? editLoader.bottom : band.bottom
              anchors.topMargin: editLoader.active ? view.theme.px(6) : 0
              width: parent.width
              leftPadding: view.theme.px(10)
              rightPadding: view.theme.px(10)
              bottomPadding: view.theme.px(8)
              readonly property bool failed: row.editingThis && view.editError !== ""
              // A save core refused, under its row until the next save.
              readonly property bool refused: !view.editing && view.refusal.key === row.modelData.key
              // The move of the downloads shows on its row whether or not the cursor is there.
              readonly property bool moved: !view.editing && !refused && row.modelData.key === "downloadsPath" && view.moveNote !== ""
              readonly property string note: [row.modelData.note || "", (view.unapplied.indexOf(row.modelData.key) >= 0 ? "miharchy-core keeps this value but does not use it yet." : "")].filter(function(n) { return n }).join(" ")
              visible: failed || refused || moved || (row.current && !view.editing && !!note)
              wrapMode: Text.Wrap
              text: failed ? view.editError : refused ? view.refusal.message : moved ? view.moveNote : note
              color: failed || refused || (moved && view.moveFailed) ? view.theme.urgent : view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }
          }
        }
      }

      Text {
        textFormat: Text.PlainText
        width: view.maxRowWidth
        leftPadding: view.theme.px(10)
        visible: view.problem !== null
        wrapMode: Text.Wrap
        text: view.problem ? view.problem.title + ". " + view.problem.detail : ""
        color: view.theme.urgent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(13)
      }

      Column {
        id: mainRows
        width: view.maxRowWidth
        spacing: view.theme.px(2)

        Repeater {
          model: view.seen ? Settings.MAIN : []
          delegate: settingRow
        }
      }

      Row {
        visible: view.seen
        width: view.maxRowWidth
        leftPadding: view.theme.px(10)
        spacing: view.theme.px(8)

        Button {
          theme: view.theme
          height: view.theme.px(32)
          text: "Restore a backup"
          tipLayer: view.tipLayer || view
          onClicked: view.runShortcut("restore.open")
        }

        Button {
          theme: view.theme
          height: view.theme.px(32)
          text: "Undo last sync"
          tipLayer: view.tipLayer || view
          onClicked: view.runShortcut("sync.undo")
        }
      }

      Column {
        width: view.maxRowWidth
        visible: view.seen
        spacing: view.theme.px(2)

        Text {
          textFormat: Text.PlainText
          topPadding: view.theme.px(8)
          leftPadding: view.theme.px(10)
          bottomPadding: view.theme.px(6)
          text: "Storage   downloads " + (view.storage ? Storage.format(view.storage.downloads) : view.storageNote ? "not measured" : "measuring")
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(11)
          font.weight: Font.DemiBold
          font.capitalization: Font.AllUppercase
          font.letterSpacing: 0.6
        }

        Rectangle {
          id: clearRow
          readonly property bool current: view.cursor === Settings.MAIN.length
          width: parent.width
          height: view.theme.px(42)
          radius: view.theme.px(8)
          color: clearOver.hovered ? view.theme.surface : "transparent"
          border.width: current ? 2 : 0
          border.color: view.live && !view.editing && !view.loginEditing ? view.theme.accent : view.theme.cursorIdle
          onCurrentChanged: if (current) view.reveal(clearRow)

          HoverHandler { id: clearOver }

          MouseArea {
            anchors.fill: parent
            onClicked: view.point(Settings.MAIN.length, false)
            onDoubleClicked: view.point(Settings.MAIN.length, true)
          }

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.leftMargin: view.theme.px(10)
            anchors.right: clearRight.left
            anchors.rightMargin: view.theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: "Clear the cache"
            color: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
            font.weight: Font.Medium
          }

          Row {
            id: clearRight
            anchors.right: parent.right
            anchors.rightMargin: view.theme.px(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.theme.px(10)

            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              text: view.clearing ? "clearing" : (view.storageNote ? view.storageNote + "   " : "") + (view.storage ? Storage.format(view.storage.cache) : view.storageNote ? "not measured" : "measuring")
              color: view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }

            Button {
              theme: view.theme
              height: view.theme.px(28)
              disabled: !view.config || view.clearing || view.measuring || !view.storage
              text: "Clear"
              tipLayer: view.tipLayer || view
              onClicked: view.activateRow(Settings.MAIN.length, true, "settings.cache")
            }
          }
        }
      }

      Column {
        width: view.maxRowWidth
        visible: view.seen
        spacing: view.theme.px(2)

        Text {
          textFormat: Text.PlainText
          topPadding: view.theme.px(8)
          leftPadding: view.theme.px(10)
          bottomPadding: view.theme.px(6)
          text: "Data"
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(11)
          font.weight: Font.DemiBold
          font.capitalization: Font.AllUppercase
          font.letterSpacing: 0.6
        }

        Repeater {
          model: view.seen ? Storage.ACTIONS : []

          Rectangle {
            id: action
            required property var modelData
            required property int index
            readonly property int row: Settings.MAIN.length + 1 + index
            readonly property bool current: view.cursor === row
            readonly property bool armed: view.armedAction === index
            readonly property bool destructive: !!modelData.armed
            width: parent.width
            height: view.theme.px(42) + (actionNote.visible ? actionNote.implicitHeight + view.theme.px(6) : 0)
            radius: view.theme.px(8)
            color: actionOver.hovered ? view.theme.surface : "transparent"
            border.width: current ? 2 : 0
            border.color: view.live && !view.editing && !view.loginEditing ? view.theme.accent : view.theme.cursorIdle
            onCurrentChanged: if (current) view.reveal(action)

            HoverHandler { id: actionOver }

            MouseArea {
              anchors.fill: parent
              onClicked: view.point(action.row, false)
              onDoubleClicked: view.point(action.row, true)
            }

            Item {
              id: actionBand
              width: parent.width
              height: view.theme.px(42)

              Text {
                id: actionLabel
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.leftMargin: view.theme.px(10)
                anchors.right: actionControls.left
                anchors.rightMargin: view.theme.px(12)
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: action.modelData.label
                color: view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
                font.weight: Font.Medium
              }

              // Swallows clicks between buttons so double clicks never reach the row.
              MouseArea {
                anchors.fill: actionControls
                onDoubleClicked: function() {}
              }

              Row {
                id: actionControls
                anchors.right: parent.right
                anchors.rightMargin: view.theme.px(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: view.theme.px(6)

                Button {
                  visible: !action.armed
                  theme: view.theme
                  height: view.theme.px(28)
                  disabled: !view.config || view.runningAction !== -1
                  variant: action.destructive ? "danger" : "secondary"
                  icon: action.destructive ? "trash" : "reload"
                  text: view.runningAction === action.index ? "Running" : action.destructive ? "Run" : "Refresh"
                  tipLayer: view.tipLayer || view
                  onClicked: view.activateRow(action.row, true, "settings.action:" + action.index)
                }

                Button {
                  visible: action.armed
                  theme: view.theme
                  height: view.theme.px(28)
                  variant: "danger"
                  icon: "trash"
                  holdOff: armSettle.running
                  text: "Confirm"
                  tipLayer: view.tipLayer || view
                  onClicked: view.activateRow(action.row, true, "settings.confirm:" + action.index)
                }

                Button {
                  visible: action.armed
                  theme: view.theme
                  height: view.theme.px(28)
                  holdOff: armSettle.running
                  text: "Keep"
                  tipLayer: view.tipLayer || view
                  onClicked: view.keepAction()
                }
              }
            }

            Text {
              id: actionNote
              textFormat: Text.PlainText
              anchors.top: actionBand.bottom
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: view.theme.px(10)
              anchors.rightMargin: view.theme.px(10)
              visible: text !== ""
              wrapMode: Text.Wrap
              text: action.armed ? action.modelData.armed : view.actionNotes[action.index] || ""
              color: action.armed ? view.theme.urgent : view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }
          }
        }
      }

      Column {
        id: trackerRows
        width: view.maxRowWidth
        visible: view.seen
        spacing: view.theme.px(2)

        Text {
          textFormat: Text.PlainText
          topPadding: view.theme.px(8)
          leftPadding: view.theme.px(10)
          bottomPadding: view.theme.px(6)
          text: view.trackers.state === "loading" && !view.trackers.list.length ? "Trackers   loading" : "Trackers"
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(11)
          font.weight: Font.DemiBold
          font.capitalization: Font.AllUppercase
          font.letterSpacing: 0.6
        }

        Repeater {
          model: view.seen ? Settings.TRACKER : []
          delegate: settingRow
        }

        Repeater {
          model: view.trackers.list

          Rectangle {
            id: tracker
            required property var modelData
            required property int index
            readonly property int row: index + view.trackerStart
            readonly property bool current: row === view.cursor
            width: parent.width
            height: view.theme.px(42)
            radius: view.theme.px(8)
            color: trackerOver.hovered ? view.theme.surface : "transparent"
            border.width: current ? 2 : 0
            border.color: view.live && !view.editing && !view.loginEditing ? view.theme.accent : view.theme.cursorIdle
            onCurrentChanged: if (current) view.reveal(tracker)

            HoverHandler { id: trackerOver }

            MouseArea {
              anchors.fill: parent
              onClicked: view.point(tracker.row, false)
              onDoubleClicked: view.point(tracker.row, true)
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: view.theme.px(10)
              anchors.right: trackerBtn.left
              anchors.rightMargin: view.theme.px(12)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              text: tracker.modelData.name
              color: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              font.weight: Font.Medium
            }

            Button {
              id: trackerBtn
              anchors.right: parent.right
              anchors.rightMargin: view.theme.px(10)
              anchors.verticalCenter: parent.verticalCenter
              theme: view.theme
              height: view.theme.px(28)
              selected: tracker.modelData.loggedIn
              text: Trackers.status(view.trackers, tracker.index)
              tipLayer: view.tipLayer || view
              onClicked: view.activateRow(tracker.row, true, "settings.login:" + tracker.index)
            }
          }
        }

        // The field and its note sit below every tracker row, so a login
        // scrolls them into view.
        Row {
          id: loginRow
          visible: view.loginEditing
          width: parent.width
          topPadding: view.theme.px(8)
          leftPadding: view.theme.px(10)
          rightPadding: view.theme.px(10)
          spacing: view.theme.px(8)
          onVisibleChanged: if (visible) view.reveal(loginRow)

          Text {
            id: loginPrompt
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: view.loginEditing ? view.trackers.login.name + " " + Trackers.prompt(view.trackers.login) : ""
            color: view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          Field {
            id: loginFrame
            width: Math.max(view.theme.px(160), parent.width - loginPrompt.width - loginSave.width - loginCancel.width - view.theme.px(44))
            theme: view.theme
            input: loginField
            tipLayer: view.tipLayer || view
            onCleared: {
              loginField.text = ""
              loginField.forceActiveFocus()
            }

            TextInput {
              id: loginField
              objectName: "loginField"
              anchors.fill: parent
              verticalAlignment: TextInput.AlignVCenter
              clip: true
              echoMode: view.loginStep === "password" ? TextInput.Password : TextInput.Normal
              color: view.theme.textPrimary
              selectionColor: view.theme.accentWash
              selectedTextColor: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              // Ctrl+C with nothing selected here copies the note's selection.
              Keys.onPressed: function(event) {
                if (event.matches(StandardKey.Copy) && !loginField.selectedText && loginNote.selectedText) {
                  loginNote.copy()
                  event.accepted = true
                  return
                }
                view.key(event)
              }
            }
          }

          Button {
            id: loginSave
            theme: view.theme
            height: view.theme.px(34)
            variant: "primary"
            text: "Save"
            tipLayer: view.tipLayer || view
            onClicked: view.commitLogin(true)
          }

          Button {
            id: loginCancel
            theme: view.theme
            height: view.theme.px(34)
            text: "Cancel"
            tipLayer: view.tipLayer || view
            onClicked: view.commitLogin(false)
          }
        }

        // Selectable, so the login link can be copied when no browser opens.
        // A click here never takes focus from the field, so Enter and
        // Ctrl+V stay in the field.
        Item {
          id: loginNoteRow
          width: parent.width
          height: loginNote.visible ? Math.max(loginNote.implicitHeight, copyNoteBtn.height) + view.theme.px(8) : 0
          visible: loginNote.text !== ""

          TextEdit {
            id: loginNote
            objectName: "loginNote"
            textFormat: TextEdit.PlainText
            anchors.left: parent.left
            anchors.right: copyNoteBtn.left
            anchors.leftMargin: view.theme.px(10)
            anchors.rightMargin: view.theme.px(8)
            anchors.top: parent.top
            anchors.topMargin: view.theme.px(4)
            visible: text !== ""
            activeFocusOnPress: false
            onTextChanged: if (text && (view.trackers.login || view.trackers.error)) Qt.callLater(view.reveal, loginNoteRow)
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            text: view.trackers.state !== "ok" && view.trackers.state !== "loading" ? (Model.problem(view.trackers, view.configPath) || { title: "" }).title : Trackers.note(view.trackers)
            color: view.trackers.error || (view.trackers.login && view.trackers.login.error) ? view.theme.urgent : view.theme.textSecondary
            selectionColor: view.theme.accentWash
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }

          IconButton {
            id: copyNoteBtn
            anchors.right: parent.right
            anchors.rightMargin: view.theme.px(10)
            anchors.top: parent.top
            anchors.topMargin: view.theme.px(2)
            width: view.theme.px(28)
            height: width
            theme: view.theme
            icon: "link"
            tip: "Copy"
            tipLayer: view.tipLayer || view
            onClicked: view.copyLoginNote()
          }
        }
      }
    }
  }
}
