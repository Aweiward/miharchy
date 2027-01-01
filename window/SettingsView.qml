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
  readonly property string loginNoteText: trackers.state !== "ok" && trackers.state !== "loading" ? (Model.problem(trackers, configPath) || { title: "" }).title : Trackers.note(trackers)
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

  // Settings.MAIN grouped by section once, so only 8 section headers exist.
  readonly property var mainSections: {
    const groups = []
    let current = null
    for (let i = 0; i < Settings.MAIN.length; i++) {
      const r = Settings.MAIN[i]
      if (!current || current.title !== r.section) {
        current = { title: r.section, rows: [] }
        groups.push(current)
      }
      current.rows.push(r)
    }
    return groups
  }

  readonly property var bodyItem: contentLoader.item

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
    if (twice && same && !armSettle.running) key(Commands.enter())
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
    var note = bodyItem ? bodyItem.loginNote : null
    if (!note || !note.text) return
    if (note.selectedText) {
      note.copy()
    } else {
      note.selectAll()
      note.copy()
      note.deselect()
    }
    var field = bodyItem ? bodyItem.loginField : null
    if (loginEditing && field) field.forceActiveFocus()
  }

  // Everything inside Settings is built on first open so coldstart builds
  // nothing hidden behind the Library.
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
    var field = bodyItem ? bodyItem.loginField : null
    trackers = Trackers.reduce(trackers, id === "login.commit" ? { type: "commit", text: field ? field.text : "" } : { type: "cancel" })
    advance()
    if (!loginEditing) editEnded()
  }

  // The user's browser, opened by the Enter that started the login.
  Process { id: browser }

  // Each step of a login starts with an empty field.
  onLoginStepChanged: {
    if (!loginStep) return
    var field = bodyItem ? bodyItem.loginField : null
    if (!field) return
    field.text = ""
    Qt.callLater(field.forceActiveFocus)
  }

  function reveal(item) {
    if (bodyItem) bodyItem.reveal(item)
  }

  function revealRow(item, header) {
    if (bodyItem) bodyItem.revealRow(item, header)
  }

  Flickable {
    id: flick
    objectName: "settingsFlick"
    anchors.fill: parent
    anchors.leftMargin: view.pad
    anchors.rightMargin: view.pad
    anchors.topMargin: view.theme.px(16)
    anchors.bottomMargin: view.theme.px(16)
    contentHeight: contentLoader.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Loader {
      id: contentLoader
      width: flick.width
      active: view.seen

      sourceComponent: Column {
        id: content
        width: flick.width
        spacing: view.theme.px(12)

        readonly property var loginRowItem: loginRowLoader.item
        readonly property var loginNoteItem: loginNoteLoader.item
        readonly property var loginField: loginRowItem ? loginRowItem.field : null
        readonly property var loginNote: loginNoteItem ? loginNoteItem.note : null

        function reveal(item) {
          if (!item) return
          for (let i = 0; i < mainRows.children.length; i++) {
            const ch = mainRows.children[i]
            if (ch && ch.forceLayout) ch.forceLayout()
          }
          mainRows.forceLayout()
          trackerRows.forceLayout()
          content.forceLayout()
          const y = item.mapToItem(content, 0, 0).y
          if (y < flick.contentY) flick.contentY = y
          else if (y + item.height > flick.contentY + flick.height) flick.contentY = y + item.height - flick.height
        }

        function revealRow(item, includeHeader) {
          if (view.cursor === 0) {
            flick.contentY = 0
            return
          }
          if (includeHeader && item && item.parent && item.parent.children.length > 0) {
            reveal(item.parent.children[0])
          }
          reveal(item)
        }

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

        // Lightweight switch for bool setting rows: matches Switch.qml without
        // per-row timers, tooltip loaders, cursor rings or extra mouse areas.
        Component {
          id: boolCtrl

          Rectangle {
            id: sw
            readonly property var row: parent ? parent.parent : null
            property bool selected: row ? view.values[row.modelData.key] === true : false
            readonly property bool hovered: row ? row.overCtrl : false
            readonly property bool down: row ? row.ctrlDown : false
            width: view.theme.px(34)
            height: view.theme.px(20)
            radius: height / 2
            color: down ? (selected ? view.theme.accentFillPressed : view.theme.activeFill)
              : selected ? (hovered ? view.theme.accentFillHover : view.theme.accentFill)
              : hovered ? view.theme.elevated : view.theme.canvas
            border.width: 1
            border.color: selected ? "transparent" : hovered ? view.theme.textMuted : view.theme.borderStrong

            Rectangle {
              width: sw.height - view.theme.px(6)
              height: width
              radius: width / 2
              y: (sw.height - height) / 2
              x: sw.selected ? sw.width - width - y : y
              color: sw.selected ? view.theme.accentOn : view.theme.textSecondary
              Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            }
          }
        }

        // Lightweight value/action box for non-bool setting rows.
        Component {
          id: valueCtrl

          Rectangle {
            id: pill
            readonly property var row: parent ? parent.parent : null
            readonly property bool hovered: row ? row.overCtrl : false
            readonly property bool down: row ? row.ctrlDown : false
            readonly property string pillText: !row ? "" : row.isAction && row.shownValue === "" ? (row.modelData.key === "createBackup" ? "Create" : "Open") : row.shownValue
            height: view.theme.px(28)
            width: Math.min(view.maxRowWidth * 0.52, valueText.implicitWidth + view.theme.px(20))
            radius: view.theme.px(6)
            color: down ? view.theme.activeFill : hovered ? view.theme.elevated : view.theme.surface
            border.width: 1
            border.color: hovered ? view.theme.borderStrong : view.theme.borderSubtle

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
              text: pill.pillText
              color: pill.row && pill.row.isAction ? view.theme.textPrimary : view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
              font.weight: Font.Medium
            }
          }
        }

        // Edit field + Save/Cancel + validation error: built only for the active row.
        Component {
          id: editBlock

          Column {
            id: editCol
            readonly property var row: parent ? parent.parent : null
            leftPadding: view.theme.px(10)
            rightPadding: view.theme.px(10)
            bottomPadding: view.theme.px(8)
            spacing: view.theme.px(6)

            Row {
              width: parent.width - view.theme.px(20)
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
                  onTextChanged: if (editCol.row && editCol.row.editingThis) view.editValue = text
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

            Text {
              textFormat: Text.PlainText
              visible: view.editError !== ""
              width: parent.width - view.theme.px(20)
              wrapMode: Text.Wrap
              text: view.editError
              color: view.theme.urgent
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }
          }
        }

        // Row note, refusal or downloads-move message: built only when shown.
        Component {
          id: noteBlock

          Text {
            readonly property var row: parent ? parent.parent : null
            textFormat: Text.PlainText
            leftPadding: view.theme.px(10)
            rightPadding: view.theme.px(10)
            bottomPadding: view.theme.px(8)
            wrapMode: Text.Wrap
            text: !row ? "" : row.refused ? view.refusal.message : row.moved ? view.moveNote : row.note
            color: row && (row.refused || (row.moved && view.moveFailed)) ? view.theme.urgent : view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }
        }

        Component {
          id: settingRow

          Rectangle {
            id: row
            required property var modelData
            readonly property int index: Settings.cursorOf(modelData, Storage.ACTIONS.length)
            readonly property bool current: index === view.cursor
            readonly property bool editingThis: current && view.editing
            readonly property bool isBool: modelData.type === "bool"
            readonly property bool isAction: modelData.type === "action"
            readonly property string shownValue: isBool ? "" : Settings.display(modelData, isAction ? view.notes[modelData.key] : view.values[modelData.key], view.categories)
            readonly property bool refused: !view.editing && view.refusal.key === modelData.key
            readonly property bool moved: !view.editing && !refused && modelData.key === "downloadsPath" && view.moveNote !== ""
            readonly property string note: [modelData.note || "", (view.unapplied.indexOf(modelData.key) >= 0 ? "miharchy-core keeps this value but does not use it yet." : "")].filter(function(n) { return n }).join(" ")
            readonly property bool hasNote: !editingThis && (refused || moved || (current && !view.editing && !!note))
            readonly property bool overCtrl: !editingThis && rowArea.containsMouse && rowArea.mouseY < view.theme.px(42) && ctrlLoader.item !== null && rowArea.mouseX >= ctrlLoader.x && rowArea.mouseX <= ctrlLoader.x + ctrlLoader.width
            readonly property bool ctrlDown: overCtrl && rowArea.pressed && rowArea.pressedOverCtrl

            width: parent ? parent.width : 0
            height: view.theme.px(42) + (extraLoader.active ? extraLoader.height : 0)
            radius: view.theme.px(8)
            color: rowArea.containsMouse ? view.theme.surface : "transparent"
            border.width: current ? 2 : 0
            border.color: view.live && !view.editing && !view.loginEditing ? view.theme.accent : view.theme.cursorIdle
            onCurrentChanged: if (current) view.revealRow(row, Settings.startsSection(modelData))
            onHeightChanged: if (current) view.revealRow(row, Settings.startsSection(modelData))

            MouseArea {
              id: rowArea
              property bool pressedOverCtrl: false
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: row.overCtrl ? Qt.PointingHandCursor : Qt.ArrowCursor
              function inCtrl(x, y) {
                return !row.editingThis && y < view.theme.px(42) && ctrlLoader.item !== null && x >= ctrlLoader.x && x <= ctrlLoader.x + ctrlLoader.width
              }
              onPressed: function(mouse) {
                pressedOverCtrl = inCtrl(mouse.x, mouse.y)
              }
              onClicked: function(mouse) {
                if (pressedOverCtrl && inCtrl(mouse.x, mouse.y)) {
                  view.activateRow(row.index, row.isAction)
                } else if (!pressedOverCtrl) {
                  view.point(row.index, false)
                }
              }
              onDoubleClicked: function(mouse) {
                if (pressedOverCtrl && inCtrl(mouse.x, mouse.y)) {
                  view.activateRow(row.index, row.isAction)
                } else if (!pressedOverCtrl) {
                  view.point(row.index, true)
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: view.theme.px(10)
              anchors.right: ctrlLoader.left
              anchors.rightMargin: view.theme.px(12)
              height: view.theme.px(42)
              verticalAlignment: Text.AlignVCenter
              elide: Text.ElideRight
              text: row.modelData.label
              color: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              font.weight: Font.Medium
            }

            Loader {
              id: ctrlLoader
              anchors.right: parent.right
              anchors.rightMargin: view.theme.px(10)
              y: (view.theme.px(42) - height) / 2
              visible: !row.editingThis
              sourceComponent: row.isBool ? boolCtrl : valueCtrl
            }

            Loader {
              id: extraLoader
              active: row.editingThis || row.hasNote
              anchors.top: parent.top
              anchors.topMargin: view.theme.px(42)
              anchors.left: parent.left
              anchors.right: parent.right
              sourceComponent: row.editingThis ? editBlock : noteBlock
            }
          }
        }

        Loader {
          active: view.problem !== null
          width: view.maxRowWidth
          sourceComponent: Text {
            textFormat: Text.PlainText
            width: view.maxRowWidth
            leftPadding: view.theme.px(10)
            wrapMode: Text.Wrap
            text: view.problem ? view.problem.title + ". " + view.problem.detail : ""
            color: view.theme.urgent
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }
        }

        Column {
          id: mainRows
          width: view.maxRowWidth
          spacing: view.theme.px(2)

          Repeater {
            model: view.mainSections

            Column {
              id: sec
              required property var modelData
              required property int index
              width: mainRows.width
              spacing: view.theme.px(2)

              Text {
                textFormat: Text.PlainText
                topPadding: sec.index > 0 ? view.theme.px(16) : view.theme.px(4)
                leftPadding: view.theme.px(10)
                bottomPadding: view.theme.px(6)
                text: sec.modelData.title
                color: view.theme.textMuted
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(11)
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 0.6
              }

              Repeater {
                model: sec.modelData.rows
                delegate: settingRow
              }
            }
          }
        }

        Row {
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
              id: clearArea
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
            model: Storage.ACTIONS

            Rectangle {
              id: action
              required property var modelData
              required property int index
              readonly property int row: Settings.MAIN.length + 1 + index
              readonly property bool current: view.cursor === row
              readonly property bool armed: view.armedAction === index
              readonly property bool destructive: !!modelData.armed
              readonly property string noteText: armed ? modelData.armed : view.actionNotes[index] || ""
              width: parent.width
              height: view.theme.px(42) + (actionNoteLoader.active ? actionNoteLoader.height + view.theme.px(6) : 0)
              radius: view.theme.px(8)
              color: actionOver.hovered ? view.theme.surface : "transparent"
              border.width: current ? 2 : 0
              border.color: view.live && !view.editing && !view.loginEditing ? view.theme.accent : view.theme.cursorIdle
              onCurrentChanged: if (current) view.reveal(action)

              HoverHandler { id: actionOver }

              MouseArea {
                id: actionArea
                anchors.fill: parent
                onClicked: view.point(action.row, false)
                onDoubleClicked: view.point(action.row, true)
              }

              Text {
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.leftMargin: view.theme.px(10)
                anchors.right: actionControls.left
                anchors.rightMargin: view.theme.px(12)
                height: view.theme.px(42)
                verticalAlignment: Text.AlignVCenter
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
                y: (view.theme.px(42) - height) / 2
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

                // Confirm and Keep buttons are created only while this action is armed.
                Loader {
                  active: action.armed
                  sourceComponent: Row {
                    spacing: view.theme.px(6)

                    Button {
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
                      theme: view.theme
                      height: view.theme.px(28)
                      holdOff: armSettle.running
                      text: "Keep"
                      tipLayer: view.tipLayer || view
                      onClicked: view.keepAction()
                    }
                  }
                }
              }

              Loader {
                id: actionNoteLoader
                active: action.noteText !== ""
                anchors.top: parent.top
                anchors.topMargin: view.theme.px(42)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: view.theme.px(10)
                anchors.rightMargin: view.theme.px(10)
                sourceComponent: Text {
                  textFormat: Text.PlainText
                  width: parent ? parent.width : 0
                  wrapMode: Text.Wrap
                  text: action.noteText
                  color: action.armed ? view.theme.urgent : view.theme.textSecondary
                  font.family: view.theme.fontFamily
                  font.pixelSize: view.theme.px(12)
                }
              }
            }
          }
        }

        Column {
          id: trackerRows
          width: view.maxRowWidth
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
            model: Settings.TRACKER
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
                id: trackerArea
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

          // Built only while a tracker login asks for input.
          Loader {
            id: loginRowLoader
            width: parent.width
            active: view.loginEditing

            sourceComponent: Row {
              id: loginRow
              readonly property alias field: loginField
              width: trackerRows.width
              topPadding: view.theme.px(8)
              leftPadding: view.theme.px(10)
              rightPadding: view.theme.px(10)
              spacing: view.theme.px(8)
              Component.onCompleted: {
                view.reveal(loginRow)
                Qt.callLater(loginField.forceActiveFocus)
              }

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
                    var note = content.loginNote
                    if (event.matches(StandardKey.Copy) && !loginField.selectedText && note && note.selectedText) {
                      note.copy()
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
          }

          // Selectable login link/error note: built only when non-empty.
          Loader {
            id: loginNoteLoader
            width: parent.width
            active: view.loginNoteText !== ""

            sourceComponent: Item {
              id: loginNoteRow
              readonly property alias note: loginNote
              width: trackerRows.width
              height: Math.max(loginNote.implicitHeight, copyNoteBtn.height) + view.theme.px(8)
              Component.onCompleted: if (view.trackers.login || view.trackers.error) Qt.callLater(view.reveal, loginNoteRow)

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
                activeFocusOnPress: false
                onTextChanged: if (text && (view.trackers.login || view.trackers.error)) Qt.callLater(view.reveal, loginNoteRow)
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                text: view.loginNoteText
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
  }
}
