pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import Quickshell.Io
import "Backup.js" as Backup
import "Model.js" as Model
import "Session.js" as Session
import "Settings.js" as Settings
import "Sync.js" as Sync
import "Storage.js" as Storage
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
  // Any move, or leaving the view, drops an armed action.
  onCursorChanged: armedAction = -1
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
  signal editEnded()
  signal healthWanted()
  signal checkWanted()
  // A click puts Main.qml's cursor on a row; a double click then sends Enter.
  signal picked(int index)

  function point(index, twice) {
    if (editing || loginEditing) return
    picked(index)
    if (twice) key(Commands.enter())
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
    anchors.margins: view.theme.fontSize * 2
    contentHeight: content.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Column {
      id: content
      width: flick.width
      spacing: view.theme.fontSize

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
            topPadding: slot.index > 0 ? view.theme.fontSize : 0
            leftPadding: view.theme.fontSize * 0.75
            bottomPadding: view.theme.fontSize * 0.5
            text: slot.modelData.section
            color: view.theme.accent
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
          }

            Rectangle {
              id: row
              readonly property var modelData: slot.modelData
              readonly property int index: slot.cursorIndex
              readonly property bool current: index === view.cursor
              readonly property bool editingThis: current && view.editing
              width: parent.width
              height: band.height + (rowError.visible ? rowError.height : 0)
              color: current ? view.theme.selected : "transparent"
              onCurrentChanged: if (current) view.revealRow(slot)
              // A commit's error, or the row's note, shows under the row.
              onHeightChanged: if (current) view.revealRow(slot)

              Item {
                id: band
                width: parent.width
                height: view.theme.fontSize * 2.4
              }

              Text {
                id: rowError
                textFormat: Text.PlainText
                anchors.top: band.bottom
                width: parent.width
                leftPadding: view.theme.fontSize * 0.75
                rightPadding: view.theme.fontSize * 0.75
                bottomPadding: view.theme.fontSize * 0.5
                readonly property bool failed: row.editingThis && view.editError !== ""
                // A save core refused, under its row until the next save.
                readonly property bool refused: !view.editing && view.refusal.key === row.modelData.key
                // The move of the downloads shows on its row whether or not the cursor is there.
                readonly property bool moved: !view.editing && !refused && row.modelData.key === "downloadsPath" && view.moveNote !== ""
                readonly property string note: [row.modelData.note || "", (view.unapplied.indexOf(row.modelData.key) >= 0 ? "miharchy-core keeps this value but does not use it yet." : "")].filter(function(n) { return n }).join(" ")
                visible: failed || refused || moved || (row.current && !view.editing && !!note)
                wrapMode: Text.Wrap
                text: failed ? view.editError : refused ? view.refusal.message : moved ? view.moveNote : note
                color: failed || refused || (moved && view.moveFailed) ? view.theme.urgent : view.theme.selectedText
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.fontSmall
              }

              MouseArea {
                anchors.fill: parent
                onClicked: view.point(row.index, false)
                onDoubleClicked: view.point(row.index, true)
              }

              Text {
                id: label
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.leftMargin: view.theme.fontSize * 0.75
                anchors.verticalCenter: band.verticalCenter
                text: row.modelData.label
                color: row.current ? view.theme.selectedText : view.theme.foreground
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.fontSize
              }

              Text {
                textFormat: Text.PlainText
                anchors.left: label.right
                anchors.leftMargin: view.theme.fontSize * 2
                anchors.right: parent.right
                anchors.rightMargin: view.theme.fontSize * 0.75
                anchors.verticalCenter: band.verticalCenter
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                visible: !row.editingThis
                text: Settings.display(row.modelData, row.modelData.type === "action" ? view.notes[row.modelData.key] : view.values[row.modelData.key], view.categories)
                color: row.current ? view.theme.selectedText : view.theme.muted
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.fontSize
              }

              TextInput {
                id: field
                anchors.right: parent.right
                anchors.rightMargin: view.theme.fontSize * 0.75
                anchors.verticalCenter: band.verticalCenter
                width: parent.width / 2
                visible: row.editingThis
                horizontalAlignment: TextInput.AlignRight
                clip: true
                color: view.theme.selectedText
                selectionColor: view.theme.accent
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.fontSize
                onTextChanged: if (row.editingThis) view.editValue = text
                Keys.onPressed: function(event) { view.key(event) }
              }

              onEditingThisChanged: {
                if (!editingThis) return
                field.text = view.editStart
                view.editValue = field.text
                field.selectAll()
                field.forceActiveFocus()
              }
            }
        }
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        visible: view.problem !== null
        wrapMode: Text.Wrap
        text: view.problem ? view.problem.title + ". " + view.problem.detail : ""
        color: view.theme.urgent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
      }

      Column {
        id: mainRows
        width: Math.min(parent.width, view.theme.fontSize * 60)

        Repeater {
          model: view.seen ? Settings.MAIN : []
          delegate: settingRow
        }
      }

      Column {
        width: Math.min(parent.width, view.theme.fontSize * 60)

        Text {
          textFormat: Text.PlainText
          leftPadding: view.theme.fontSize * 0.75
          bottomPadding: view.theme.fontSize * 0.5
          text: "Storage   downloads " + (view.storage ? Storage.format(view.storage.downloads) : view.storageNote ? "not measured" : "measuring")
          color: view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }

        Rectangle {
          id: clearRow
          readonly property bool current: view.cursor === Settings.MAIN.length
          width: parent.width
          height: view.theme.fontSize * 2.4
          color: current ? view.theme.selected : "transparent"
          onCurrentChanged: if (current) view.reveal(clearRow)

          MouseArea {
            anchors.fill: parent
            onClicked: view.point(Settings.MAIN.length, false)
            onDoubleClicked: view.point(Settings.MAIN.length, true)
          }

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.leftMargin: view.theme.fontSize * 0.75
            anchors.verticalCenter: parent.verticalCenter
            text: "Clear the cache"
            color: parent.current ? view.theme.selectedText : view.theme.foreground
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSize
          }

          Text {
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.rightMargin: view.theme.fontSize * 0.75
            anchors.verticalCenter: parent.verticalCenter
            text: view.clearing ? "clearing" : (view.storageNote ? view.storageNote + "   " : "") + (view.storage ? Storage.format(view.storage.cache) : view.storageNote ? "not measured" : "measuring")
            color: parent.current ? view.theme.selectedText : view.theme.muted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSize
          }
        }
      }

      Column {
        width: Math.min(parent.width, view.theme.fontSize * 60)

        Text {
          textFormat: Text.PlainText
          leftPadding: view.theme.fontSize * 0.75
          bottomPadding: view.theme.fontSize * 0.5
          text: "Data"
          color: view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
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
            width: parent.width
            height: view.theme.fontSize * 2.4
            color: current ? view.theme.selected : "transparent"
            onCurrentChanged: if (current) view.reveal(action)

            MouseArea {
              anchors.fill: parent
              onClicked: view.point(action.row, false)
              onDoubleClicked: view.point(action.row, true)
            }

            Text {
              id: actionLabel
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: view.theme.fontSize * 0.75
              anchors.verticalCenter: parent.verticalCenter
              text: action.modelData.label
              color: action.current ? view.theme.selectedText : view.theme.foreground
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSize
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: actionLabel.right
              anchors.leftMargin: view.theme.fontSize * 2
              anchors.right: parent.right
              anchors.rightMargin: view.theme.fontSize * 0.75
              anchors.verticalCenter: parent.verticalCenter
              horizontalAlignment: Text.AlignRight
              elide: Text.ElideLeft
              text: action.armed ? action.modelData.armed : view.runningAction === action.index ? "running" : view.actionNotes[action.index] || ""
              color: action.armed ? view.theme.urgent : action.current ? view.theme.selectedText : view.theme.muted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSize
            }
          }
        }
      }

      Column {
        id: trackerRows
        width: Math.min(parent.width, view.theme.fontSize * 60)

        Text {
          textFormat: Text.PlainText
          leftPadding: view.theme.fontSize * 0.75
          bottomPadding: view.theme.fontSize * 0.5
          text: view.trackers.state === "loading" && !view.trackers.list.length ? "Trackers   loading" : "Trackers"
          color: view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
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
            readonly property bool current: index + view.trackerStart === view.cursor
            width: parent.width
            height: view.theme.fontSize * 2.4
            color: current ? view.theme.selected : "transparent"
            onCurrentChanged: if (current) view.reveal(tracker)

            MouseArea {
              anchors.fill: parent
              onClicked: view.point(tracker.index + view.trackerStart, false)
              onDoubleClicked: view.point(tracker.index + view.trackerStart, true)
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: view.theme.fontSize * 0.75
              anchors.verticalCenter: parent.verticalCenter
              text: tracker.modelData.name
              color: tracker.current ? view.theme.selectedText : view.theme.foreground
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSize
            }

            Text {
              textFormat: Text.PlainText
              anchors.right: parent.right
              anchors.rightMargin: view.theme.fontSize * 0.75
              anchors.verticalCenter: parent.verticalCenter
              text: Trackers.status(view.trackers, tracker.index)
              color: tracker.current ? view.theme.selectedText : tracker.modelData.loggedIn ? view.theme.accent : view.theme.muted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSize
            }
          }
        }

        // The field and its note sit below every tracker row, so a login
        // scrolls them into view.
        Row {
          id: loginRow
          visible: view.loginEditing
          width: parent.width
          height: view.theme.fontSize * 2.4
          leftPadding: view.theme.fontSize * 0.75
          spacing: view.theme.fontSize
          onVisibleChanged: if (visible) view.reveal(loginRow)

          Text {
            id: loginPrompt
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: view.loginEditing ? view.trackers.login.name + " " + Trackers.prompt(view.trackers.login) : ""
            color: view.theme.muted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSize
          }

          // The whole row height takes the click, and the underline shows
          // where to paste.
          TextInput {
            id: loginField
            objectName: "loginField"
            width: parent.width - loginPrompt.width - parent.spacing - parent.leftPadding * 2
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            echoMode: view.loginStep === "password" ? TextInput.Password : TextInput.Normal
            color: view.theme.selectedText
            selectionColor: view.theme.accent
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSize
            // Ctrl+C with nothing selected here copies the note's selection.
            Keys.onPressed: function(event) {
              if (event.matches(StandardKey.Copy) && !loginField.selectedText && loginNote.selectedText) {
                loginNote.copy()
                event.accepted = true
                return
              }
              view.key(event)
            }

            Rectangle {
              anchors.bottom: parent.bottom
              anchors.bottomMargin: view.theme.fontSize * 0.4
              width: parent.width
              height: 1
              color: loginField.activeFocus ? view.theme.accent : view.theme.muted
            }
          }
        }

        // Selectable, so the login link can be copied when no browser opens.
        // A click here never takes focus from the field, so Enter and
        // Ctrl+V stay in the field.
        TextEdit {
          id: loginNote
          objectName: "loginNote"
          textFormat: TextEdit.PlainText
          width: parent.width
          visible: text !== ""
          activeFocusOnPress: false
          onTextChanged: if (text && (view.trackers.login || view.trackers.error)) Qt.callLater(view.reveal, loginNote)
          leftPadding: view.theme.fontSize * 0.75
          topPadding: view.theme.fontSize * 0.5
          readOnly: true
          selectByMouse: true
          wrapMode: TextEdit.WrapAnywhere
          text: view.trackers.state !== "ok" && view.trackers.state !== "loading" ? (Model.problem(view.trackers, view.configPath) || { title: "" }).title : Trackers.note(view.trackers)
          color: view.trackers.error || (view.trackers.login && view.trackers.login.error) ? view.theme.urgent : view.theme.muted
          selectionColor: view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }
      }
    }
  }
}
