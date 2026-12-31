pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Extensions.js" as Extensions
import "LibraryCheck.js" as LibraryCheck
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session

// The library check: the problems LibraryCheck.js finds, grouped by kind and
// source. Like Setup, a screen and not a view. It loads each time it shows,
// and when the Settings row asks for its count. Main.qml forwards every
// "check." command to run().
Item {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property bool active: false
  property string keyScope: merging ? "check-merge" : "check"
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool live: active && !blocked && keyScope === "check"
  readonly property bool mergeLive: active && !blocked && keyScope === "check-merge"
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)

  // state: the connection states (Model.problem words a failure), "idle"
  // before the first load.
  property var check: ({ state: "idle", message: "", problems: [] })
  property bool showDismissed: false
  property int cursor: 0
  // { problem key: true }; selectedIds is what a batch action takes.
  property var selected: ({})
  property string error: ""
  property int seq: 0
  // Enter on a duplicate: { copies: LibraryCheck.mergeCopies(), cursor },
  // the prompt that asks which copy stays.
  property var merge: null
  readonly property bool merging: merge !== null

  readonly property var rows: LibraryCheck.rows(check.problems, showDismissed)
  readonly property var selectedIds: LibraryCheck.selectedIds(selected, rows)
  readonly property int count: LibraryCheck.count(check.problems)
  // The Settings row's value: empty until the first load answers.
  readonly property string countText: check.state === "ok" ? LibraryCheck.countText(count) : ""
  readonly property var current: rows[cursor] || null
  // A failed load, worded; null while it loads or after it answers.
  readonly property var problem: Model.problem(check, configPath)
  readonly property string hint: merging ? (merge.cursor === -1 ? "esc close   " : "j k move   enter keep this one   esc cancel   ") : "j k move   space select   x " + (showDismissed ? "bring back" : "dismiss") + "   X " + (showDismissed ? "problems" : "dismissed") + "   "
    + (current && current.kind === "extension" && current.type === "problem" ? "enter update   " : "")
    + (current && current.kind === "duplicate" && current.type === "problem" ? "enter merge   " : "") + "M migrate   "

  signal key(var event)
  // The copy chosen to stay: LibraryCheck.mergeJob().
  signal mergeChosen(var job)

  property var presses: Menus.presses()

  onActiveChanged: {
    merge = null
    if (active) load()
  }
  onConfigChanged: if (active) load()
  onCursorChanged: list.positionViewAtIndex(cursor, ListView.Contain)
  onMergingChanged: if (merging) mergeSettle.restart()

  Timer {
    id: mergeSettle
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

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  function load() {
    if (!config) return
    var s = ++seq
    check = { state: "loading", message: "", problems: check.problems }
    LibraryCheck.load(send, function(reply) {
      if (s !== view.seq) return
      view.check = reply.state === "ok"
        ? { state: "ok", message: "", problems: LibraryCheck.problems(reply.data, Date.now()) }
        : { state: reply.state, message: reply.message, problems: view.check.problems }
      view.cursor = Math.max(0, Math.min(view.rows.length - 1, view.cursor))
    })
  }

  function mutate(payload) {
    if (!payload || !config) return
    error = ""
    send(payload, function(reply) {
      if (reply.state !== "ok") view.error = reply.message || Model.problem(reply, view.configPath).title
      view.load()
    })
  }

  // What M migrates: the selection, else the group or row under the cursor.
  function migrateList() {
    return LibraryCheck.migrateList(LibraryCheck.targets(rows, selected, cursor), check.problems)
  }

  function groupSelected(index) {
    var total = 0, picked = 0
    for (var i = index + 1; i < rows.length && rows[i].type === "problem"; i++) {
      total++
      if (selected[rows[i].key] === true) picked++
    }
    return total > 0 && picked === total ? "on" : picked > 0 ? "some" : "off"
  }

  // A click moves the cursor as j and k do; a double click then sends Enter.
  function point(index, twice) {
    if (!live) return
    const keyId = rows[index] ? rows[index].key : index
    const same = Menus.takes(presses, "row", keyId)
    cursor = index
    if (twice && same) {
      if (!Menus.takes(presses, "check.activate", keyId, true)) return
      key(Commands.enter())
    }
  }

  function press(id, index, once) {
    const scope = merging ? "check-merge" : "check"
    if (merging ? !mergeLive : !live) return
    const rowKey = index !== undefined && rows[index] ? rows[index].key : index
    if (!Menus.takes(presses, id, rowKey, once === true)) return
    if (index !== undefined && !merging) cursor = index
    const event = Commands.press(id, scope)
    if (event) key(event)
    else run(id)
  }

  function pointMerge(index, twice) {
    if (!mergeLive || !merge) return
    const same = Menus.takes(presses, "mergeRow", index)
    merge = { copies: merge.copies, cursor: index }
    if (twice && same && !mergeSettle.running) {
      if (!Menus.takes(presses, "check.mergeKeep", index, true)) return
      key(Commands.enter())
    }
  }

  function run(id) {
    switch (id) {
      case "check.up":
      case "check.down":
        if (rows.length) cursor = Math.max(0, Math.min(rows.length - 1, cursor + (id === "check.up" ? -1 : 1)))
        break
      case "check.select":
        selected = LibraryCheck.select(selected, rows, cursor)
        break
      case "check.dismiss":
        mutate(LibraryCheck.dismissPayload(LibraryCheck.targets(rows, selected, cursor), Date.now(), showDismissed))
        selected = {}
        break
      case "check.dismissed":
        showDismissed = !showDismissed
        selected = {}
        cursor = 0
        break
      case "check.activate":
        if (current && current.type === "problem" && current.kind === "extension") mutate(Extensions.actionPayload(current.pkgName, "update"))
        if (current && current.type === "problem" && current.kind === "duplicate") openMerge(current)
        break
      case "check.mergeUp":
      case "check.mergeDown":
        if (merge.cursor !== -1) merge = { copies: merge.copies, cursor: LibraryCheck.mergeMove(merge.copies, merge.cursor, id === "check.mergeUp" ? -1 : 1) }
        break
      case "check.mergeKeep":
        if (merge.cursor === -1) break
        const job = LibraryCheck.mergeJob(merge.copies, merge.cursor)
        merge = null
        mergeChosen(job)
        break
      case "check.mergeClose":
        merge = null
        break
    }
  }

  function openMerge(problem) {
    error = ""
    var s = seq
    LibraryCheck.mergeLoad(send, problem, function(reply) {
      if (s !== view.seq || !view.active) return
      if (reply.state !== "ok") view.error = reply.message || Model.problem(reply, view.configPath).title
      else {
        var copies = LibraryCheck.mergeCopies(reply.data)
        view.merge = { copies: copies, cursor: LibraryCheck.mergeStart(copies) }
      }
    })
  }

  Item {
    id: head
    x: view.pad
    y: view.theme.px(16)
    width: parent.width - x * 2
    height: view.theme.px(64)

    Text {
      id: title
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.top: parent.top
      text: "Library check"
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(20)
      font.weight: Font.DemiBold
    }

    Row {
      id: tools
      anchors.right: parent.right
      anchors.verticalCenter: title.verticalCenter
      spacing: view.theme.px(8)

      Chip {
        theme: view.theme
        kind: "filter"
        selected: view.showDismissed
        text: "Dismissed"
        command: "check.dismissed"
        tipLayer: view.tipLayer || view
        onKey: view.press("check.dismissed")
        onRun: view.press("check.dismissed")
      }

      Button {
        visible: view.selectedIds.length > 0
        theme: view.theme
        height: view.theme.px(32)
        text: view.showDismissed ? "Bring back" : "Dismiss"
        command: "check.dismiss"
        tipLayer: view.tipLayer || view
        onKey: view.press("check.dismiss", undefined, true)
        onRun: view.press("check.dismiss", undefined, true)
      }

      Button {
        theme: view.theme
        height: view.theme.px(32)
        variant: "primary"
        icon: "migrate"
        disabled: !view.rows.length
        reason: "Nothing to migrate"
        text: "Migrate"
        command: "check.migrate"
        tipLayer: view.tipLayer || view
        onKey: view.press("check.migrate", undefined, true)
        onRun: view.press("check.migrate", undefined, true)
      }
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      elide: Text.ElideRight
      text: view.error ? view.error
        : view.problem ? view.problem.title
        : (view.showDismissed ? "Dismissed problems. Bring one back to track it again." : "Problems in the library, found from what the server knows.")
          + (view.selectedIds.length ? "   " + view.selectedIds.length + " selected" : "")
      color: view.error || view.problem ? view.theme.urgent : view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
    }
  }

  Text {
    textFormat: Text.PlainText
    anchors.centerIn: list
    visible: view.check.state === "ok" && !view.rows.length
    text: view.showDismissed ? "No dismissed problems" : "No problems found"
    color: view.theme.textSecondary
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(15)
    font.weight: Font.Medium
  }

  ListView {
    id: list
    anchors.top: head.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: view.pad - view.theme.px(8)
    anchors.rightMargin: view.pad - view.theme.px(8)
    anchors.topMargin: view.theme.px(8)
    clip: true
    spacing: view.theme.px(2)
    model: RowModel {
      items: view.rows
      key: function(r) { return r.key }
    }

    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool group: modelData.type === "group"
      readonly property bool picked: !group && view.selected[modelData.key] === true
      readonly property string groupState: group ? view.groupSelected(index) : "off"
      width: list.width
      height: view.theme.px(group ? 38 : 54)
      radius: view.theme.px(8)
      color: picked ? view.theme.accentWash : over.hovered ? view.theme.surface : "transparent"
      border.width: current ? 2 : 0
      border.color: view.live ? view.theme.accent : view.theme.cursorIdle

      HoverHandler { id: over }

      MouseArea {
        anchors.fill: parent
        onClicked: view.point(row.index, false)
        onDoubleClicked: view.point(row.index, true)
      }

      // Checkbox for group or problem row.
      Rectangle {
        id: checkBox
        x: view.theme.px(row.group ? 10 : 24)
        anchors.verticalCenter: parent.verticalCenter
        width: view.theme.px(16)
        height: width
        radius: view.theme.px(4)
        readonly property string markState: row.group ? row.groupState : (row.picked ? "on" : "off")
        color: markState !== "off" ? view.theme.accentFill : "transparent"
        border.width: markState !== "off" ? 0 : 1
        border.color: view.theme.textMuted

        Icon {
          anchors.centerIn: parent
          visible: checkBox.markState !== "off"
          name: checkBox.markState === "some" ? "minus" : "check"
          color: view.theme.accentOn
          size: view.theme.px(12)
        }

        MouseArea {
          anchors.fill: parent
          anchors.margins: -view.theme.px(6)
          cursorShape: Qt.PointingHandCursor
          onClicked: view.press("check.select", row.index)
        }
      }

      Row {
        visible: row.group
        anchors.left: checkBox.right
        anchors.leftMargin: view.theme.px(10)
        anchors.right: parent.right
        anchors.rightMargin: view.theme.px(12)
        anchors.verticalCenter: parent.verticalCenter
        spacing: view.theme.px(8)

        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: (row.modelData.label || "").replace(/ \(\d+\)$/, "")
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.DemiBold
        }

        Badge {
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          text: row.modelData.size ? String(row.modelData.size) : ""
          color: view.theme.elevated
          ink: view.theme.textSecondary
        }
      }

      Column {
        visible: !row.group
        anchors.left: checkBox.right
        anchors.leftMargin: view.theme.px(12)
        anchors.right: rowActs.left
        anchors.rightMargin: view.theme.px(12)
        anchors.verticalCenter: parent.verticalCenter
        spacing: view.theme.px(2)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: row.modelData.title || ""
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.Medium
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: row.modelData.reason || ""
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }
      }

      MouseArea {
        anchors.fill: rowActs
        visible: !row.group
        onDoubleClicked: function() {}
      }

      Row {
        id: rowActs
        visible: !row.group
        anchors.right: parent.right
        anchors.rightMargin: view.theme.px(10)
        anchors.verticalCenter: parent.verticalCenter
        spacing: view.theme.px(6)

        Button {
          visible: row.modelData.kind === "extension" || row.modelData.kind === "duplicate"
          theme: view.theme
          height: view.theme.px(28)
          text: row.modelData.kind === "extension" ? "Update" : "Merge"
          command: "check.activate"
          tipLayer: view.tipLayer || view
          onKey: view.press("check.activate", row.index, true)
          onRun: view.press("check.activate", row.index, true)
        }

        IconButton {
          theme: view.theme
          width: view.theme.px(28)
          height: width
          hoverFill: view.theme.activeFill
          icon: view.showDismissed ? "reload" : "close"
          tip: view.showDismissed ? "Bring back" : "Dismiss"
          command: "check.dismiss"
          tipLayer: view.tipLayer || view
          onKey: view.press("check.dismiss", row.index, true)
          onRun: view.press("check.dismiss", row.index, true)
        }
      }
    }
  }

  // Merge prompt: lazy Panel over scrim, blocking all clicks beneath.
  Loader {
    anchors.fill: parent
    active: view.merging
    sourceComponent: Rectangle {
      color: view.theme.scrim

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: function(wheel) { wheel.accepted = true }
      }

      Panel {
        anchors.centerIn: parent
        width: Math.min(parent.width - view.theme.px(48), view.theme.px(560))
        height: view.theme.px(48 + 16) + mergeColumn.implicitHeight
        implicitHeight: 0
        theme: view.theme
        title: "Merge duplicates"
        tipLayer: view.tipLayer || view
        onClosed: view.press("check.mergeClose")

        Column {
          id: mergeColumn
          width: parent.width
          spacing: view.theme.px(10)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            text: view.merge && view.merge.cursor === -1 ? "No copy can be kept: both sources are missing. Install one, then merge."
              : "Pick the copy that stays; the other migrates into it and leaves the library. A copy whose source is missing cannot stay."
            color: view.merge && view.merge.cursor === -1 ? view.theme.urgent : view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          Column {
            width: parent.width
            spacing: view.theme.px(6)

            Repeater {
              model: view.merge ? view.merge.copies : []

              Rectangle {
                id: copyRow
                required property var modelData
                required property int index
                readonly property bool current: view.merge !== null && index === view.merge.cursor
                width: parent.width
                height: copyText.implicitHeight + view.theme.px(16)
                radius: view.theme.px(8)
                color: current ? view.theme.activeFill : copyOver.hovered && !modelData.missing ? view.theme.surface : "transparent"
                border.width: current ? 2 : 1
                border.color: current ? (view.mergeLive ? view.theme.accent : view.theme.cursorIdle) : view.theme.borderSubtle
                opacity: modelData.missing ? 0.45 : 1

                HoverHandler { id: copyOver }

                MouseArea {
                  anchors.fill: parent
                  enabled: !copyRow.modelData.missing
                  cursorShape: Qt.PointingHandCursor
                  onClicked: view.pointMerge(copyRow.index, false)
                  onDoubleClicked: view.pointMerge(copyRow.index, true)
                }

                Column {
                  id: copyText
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: view.theme.px(12)
                  anchors.rightMargin: view.theme.px(12)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: view.theme.px(2)

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    elide: Text.ElideRight
                    text: copyRow.modelData.title
                    color: view.theme.textPrimary
                    font.family: view.theme.fontFamily
                    font.pixelSize: view.theme.px(13)
                    font.weight: Font.Medium
                  }

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: LibraryCheck.copyText(copyRow.modelData)
                    color: view.theme.textSecondary
                    font.family: view.theme.fontFamily
                    font.pixelSize: view.theme.px(12)
                  }
                }
              }
            }
          }

          Row {
            anchors.right: parent.right
            spacing: view.theme.px(8)

            Button {
              theme: view.theme
              height: view.theme.px(34)
              text: "Cancel"
              command: "check.mergeClose"
              tipLayer: view.tipLayer || view
              onKey: view.press("check.mergeClose")
              onRun: view.press("check.mergeClose")
            }

            Button {
              theme: view.theme
              height: view.theme.px(34)
              variant: "primary"
              disabled: !view.merge || view.merge.cursor === -1
              holdOff: mergeSettle.running
              text: "Keep this one"
              command: "check.mergeKeep"
              tipLayer: view.tipLayer || view
              onKey: view.press("check.mergeKeep", undefined, true)
              onRun: view.press("check.mergeKeep", undefined, true)
            }
          }
        }
      }
    }
  }
}
