pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session
import "Downloads.js" as Downloads
import "Failure.js" as Failure
import "NextChapters.js" as NextChapters

// The download queue over the whole window, kept live by miharchy-core's
// "downloads" topic while the overlay shows or anything waits in the queue. Downloads.js decides; Main.qml forwards every
// "downloads." command to run(). The last next-chapters run (NextChapters.js)
// shows as a summary line above the queue, at cursor -1.
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  // Set by Main.qml: the queue is miharchy-core's.
  property bool open: false
  property var queue: Downloads.initial()
  property int cursor: 0
  // Only the latest request may update the queue.
  property int seq: 0
  // Why each failed download failed (Downloads.failed).
  property var reasons: ({})
  // The server's flareSolverrEnabled. Unused: core's failure reasons carry
  // no hint. Main.qml still sets it.
  property bool flareOn: false
  // nextChapters.lastRun; what the queue has shown of it (NextChapters.track),
  // and whether its end has notified.
  property var lastRun: null
  property var marks: ({})
  property bool notified: false
  // A settlePayload request is out.
  property bool settling: false
  readonly property bool summaryShown: NextChapters.shown(lastRun)
  readonly property var tally: lastRun ? NextChapters.tally(lastRun, queue.items, marks) : null

  readonly property var problem: Model.problem(queue, configPath)
  // The first X arms "cancel all"; Main.qml disarms it on any other key.
  property bool armed: false
  readonly property string hint: armed ? "X again to cancel every download, any other key keeps them"
    : "j k move   J K reorder   t top   b bottom   T B its manga   s start now   n sort by number   u by upload date   x take out   C its manga   r retry   X cancel all   space " + (queue.running ? "pause" : "start") + "   esc close"

  // Items gone from the queue since the last reply: finished or taken out.
  signal leftQueue(var items)
  // A click on a key in the hint sends that key, as typed.
  signal key(var event)
  signal toolMenuRequested(string kind, var context, real x, real y)

  visible: open
  color: theme.scrim

  // The window's command scope, and whether a field, the palette or Setup's
  // confirm has the keys. A click acts only while the keys are here, so it
  // never skips one of those, the tracker question or the menu.
  property string keyScope: "downloads"
  property bool blocked: false
  readonly property bool live: open && !blocked && keyScope === "downloads"
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  readonly property string order: queue.items.map(function(i) { return i.chapterId }).join()
  readonly property int cursorChapter: queue.items[cursor] ? queue.items[cursor].chapterId : -1
  // Rows moved under the pointer on their own, or just showed.
  onOrderChanged: guard.restart()
  onOpenChanged: {
    armed = false
    guard.restart()
    if (!open) closedAt = list.contentY - list.originY
    else {
      place(closedAt)
      Qt.callLater(show)
    }
  }
  // The list's place when the queue closed: a closed queue's changes do not keep it.
  property real closedAt: 0
  // A confirm does not wait behind the menu, the palette or the tracker question.
  onLiveChanged: if (!live) armed = false
  onCursorChanged: Qt.callLater(show)

  Timer {
    id: guard
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  property var presses: Menus.presses()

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

  // The list at this far down, after its rows changed.
  function place(at) {
    list.forceLayout()
    list.contentY = list.originY + Math.max(0, Math.min(at, list.contentHeight - list.height))
  }

  function show() {
    if (cursor >= 0) list.positionViewAtIndex(cursor, ListView.Contain)
  }

  // A click on a control: its command's key. chapterId: the row it is on,
  // where the cursor goes first; -1 the summary line.
  function press(id, chapterId) {
    const moved = chapterId !== undefined && chapterId !== -1 && !Menus.EVERY[id]
    if (!live || (moved && guard.running) || !Menus.takes(presses, id, chapterId)) return
    if (chapterId !== undefined) {
      const at = chapterId === -1 ? -1 : queue.items.findIndex(function(i) { return i.chapterId === chapterId })
      if (chapterId !== -1 && at === -1) return
      cursor = at
    }
    const event = Commands.press(id, "downloads")
    if (event) key(event)
    else run(id)
  }

  // Keep: not the key Esc, which closes the queue.
  function keep() {
    if (live && Menus.takes(presses, "keep")) armed = false
  }

  // A click moves the cursor as j and k do. The queue has no Enter.
  function point(index) {
    if (!live) return
    armed = false
    cursor = index
  }

  function menuContext() {
    const item = queue.items[cursor]
    return item ? { failed: item.state === "ERROR" } : null
  }

  // The row's menu, or the sort menu, at x, y (window coordinates). Main.qml
  // shows it and runs what is chosen.
  function openMenu(kind, index, x, y) {
    if (!live || (index !== undefined && guard.running) || !Menus.takes(presses, "menu." + kind, index)) return
    if (index !== undefined) cursor = index
    armed = false
    const state = kind === "download" ? menuContext() : {}
    if (state) toolMenuRequested(kind, state, x, y)
  }

  // The first look at the queue; the subscription takes over once the
  // overlay opens or a download waits.
  onConfigChanged: {
    seq++
    queue = Downloads.initial()
    reasons = {}
    if (!config) queue = { state: "no-config", message: "", running: false, items: [] }
    send(Downloads.statusPayload())
  }
  // A missing core.json leaves config null from the start, so onConfigChanged never fires.
  Component.onCompleted: if (!config) queue = { state: "no-config", message: "", running: false, items: [] }

  onLastRunChanged: {
    if (lastRun && lastRun.state === "refreshing") {
      marks = {}
      notified = false
    }
    follow()
  }

  function update(event) {
    var next = Downloads.reduce(queue, event)
    var gone = Downloads.left(queue.items, next.items)
    // A sort rebuilds most rows, and the list would jump to its top.
    // Progress moves no row, and nobody sees a closed queue's place.
    var shifted = open && queue.items.map(function(i) { return i.chapterId }).join() !== next.items.map(function(i) { return i.chapterId }).join()
    var at = list.contentY - list.originY
    queue = next
    if (shifted) place(at)
    cursor = Math.max(summaryShown ? -1 : 0, Math.min(cursor, queue.items.length - 1))
    reasons = Downloads.failed(queue.items, reasons).reasons
    follow()
    settleGone(NextChapters.goneIds(lastRun, gone))
    if (gone.length) leftQueue(gone)
  }

  // A run chapter that left the queue is on disk or taken out.
  function settleGone(ids) {
    if (!ids.length || !config) return
    var run = lastRun
    Session.send(config, { route: "chapter.list", body: { ids: ids } }, function(reply) {
      if (reply.state === "ok" && run === view.lastRun) view.marks = NextChapters.goneMarks(view.marks, reply.data.chapters)
    })
  }

  function follow() {
    if (!lastRun) return
    marks = NextChapters.track(marks, lastRun, queue.items, [])
    if (!notified && NextChapters.looksOver(lastRun, queue.items)) settle()
  }

  // The server decides the end (NextChapters.settle), once per run: a
  // retry after it shows in the summary line only.
  function settle() {
    if (settling || !config) return
    settling = true
    var run = lastRun
    var cfg = config
    NextChapters.settleLoad(function(payload, done) { Session.send(cfg, payload, done) }, run, function(reply) {
      view.settling = false
      if (reply.state !== "ok" || run !== view.lastRun || view.notified) return
      view.marks = NextChapters.settle(view.marks, run, view.queue.items, reply.data)
      if (!NextChapters.ended(run, view.tally)) return
      view.notified = true
      var command = NextChapters.notifyCommand(run, view.tally)
      if (command) Quickshell.execDetached(command)
    })
  }

  // A retried chapter loses its reason, so its next failure is labelled again.
  function retry(chapterIds) {
    var payload = Downloads.retryPayload(chapterIds)
    if (!payload) return
    var r = Object.assign({}, reasons)
    chapterIds.forEach(function(id) { delete r[id] })
    reasons = r
    send(payload)
  }

  // Any reply that carries the download status: the first look's, or a
  // route's reply, sent from here or from the manga detail. While the
  // topic runs it carries every change, and a reply's status can be
  // older than its last result, so the reply is left out.
  function apply(reply) {
    if (!socket.subscribed) update({ type: "reply", reply: reply })
  }

  function send(payload) {
    if (!config) return
    var s = ++seq
    Session.send(config, payload, function(reply) {
      if (s === view.seq) view.apply(reply)
    })
  }

  // The cursor stays on its download wherever the new order puts it; on the
  // summary line it is on none.
  function reorder(order) {
    var item = queue.items[cursor]
    var payload = Downloads.orderPayload(queue, order)
    if (!payload) return
    if (item) cursor = order.indexOf(item.chapterId)
    send(payload)
  }

  function run(id) {
    var item = queue.items[cursor]
    switch (id) {
      case "downloads.open":
        open = true
        break
      case "downloads.close":
        open = false
        break
      case "downloads.up":
      case "downloads.down":
        cursor = Math.max(summaryShown ? -1 : 0, Math.min(queue.items.length - 1, cursor + (id === "downloads.up" ? -1 : 1)))
        break
      case "downloads.retry":
        retry(cursor === -1 && tally ? tally.failed : item && item.state === "ERROR" ? [item.chapterId] : [])
        break
      case "downloads.moveUp":
      case "downloads.moveDown":
      case "downloads.top":
      case "downloads.bottom":
        if (item) reorder(Downloads.moved(queue, cursor, { "downloads.moveUp": cursor - 1, "downloads.moveDown": cursor + 1, "downloads.top": 0, "downloads.bottom": queue.items.length }[id]))
        break
      case "downloads.mangaTop":
      case "downloads.mangaBottom":
        if (item) reorder(Downloads.movedManga(queue, cursor, id === "downloads.mangaTop"))
        break
      case "downloads.startNow":
        if (!item) break
        // Core puts it first, and the cursor goes with it.
        cursor = 0
        send(Downloads.startNowPayload(item.chapterId))
        break
      case "downloads.sortNumber":
      case "downloads.sortDate":
        reorder(Downloads.sorted(queue, id === "downloads.sortNumber" ? "chapterNumber" : "uploadDate"))
        break
      case "downloads.clear":
        if (armed) send(Downloads.clearPayload())
        armed = !armed && queue.items.length > 0
        break
      case "downloads.dequeue":
        if (item) send(Downloads.dequeuePayload(item.chapterId))
        break
      case "downloads.dequeueManga":
        if (item) send(Downloads.dequeueMangaPayload(queue, cursor))
        break
      case "downloads.toggle":
        send(Downloads.togglePayload(queue))
        break
    }
  }

  // Every result of the topic holds the whole queue.
  LiveSocket {
    id: socket
    config: view.config
    topic: "downloads"
    running: view.config !== null && Downloads.live(view.queue, view.open)
    onResult: function(data) { view.update({ type: "live", data: data }) }
  }

  // Over the whole window: nothing reaches the view below.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  component Act: Button {
    property var row
    theme: view.theme
    height: view.theme.px(32)
    tipLayer: view
    onRun: function(id) { view.press(id, row) }
    onKey: view.press(command, row)
  }

  component Tool: IconButton {
    property var row
    theme: view.theme
    width: view.theme.px(30)
    height: width
    tipLayer: view
    hoverFill: theme.activeFill
    onRun: function(id) { view.press(id, row) }
    onKey: view.press(command, row)
  }

  // An up or down arrow: the back arrow, turned.
  component Arrow: Tool {
    id: arrow
    property bool up: false

    Icon {
      anchors.centerIn: parent
      name: "back"
      rotation: arrow.up ? 90 : -90
      color: arrow.ink
      size: view.theme.px(15)
    }
  }

  Panel {
    id: panel
    anchors.top: parent.top
    anchors.topMargin: view.pad
    anchors.bottom: hintText.top
    anchors.bottomMargin: view.theme.px(12)
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(parent.width - view.pad * 2, view.theme.px(880))
    // Its height is the anchors', not the rows'.
    implicitHeight: 0
    theme: view.theme
    tipLayer: view
    title: "Download queue"
    closeCommand: "downloads.close"
    scope: "downloads"
    onKey: view.press("downloads.close")
    onRun: function(id) { view.press(id) }

    Item {
      id: controls
      width: parent.width
      height: view.theme.px(34)

      Text {
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.right: tools.left
        anchors.rightMargin: view.theme.px(12)
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        text: view.armed ? "Cancel every download?" : !view.queue.items.length ? "" : view.queue.items.length + " chapters   " + (view.queue.running ? "downloading" : "paused")
        color: view.armed ? view.theme.urgent : view.theme.textSecondary
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(12)
      }

      // A press between the buttons does nothing.
      MouseArea {
        anchors.fill: tools
      }

      Loader {
        id: tools
        active: view.open
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: Row {
          spacing: view.theme.px(6)

          Act {
            visible: !view.armed
            disabled: !view.queue.items.length
            reason: "Nothing queued"
            icon: view.queue.running ? "" : "play"
            text: view.queue.running ? "Pause" : "Start"
            command: "downloads.toggle"
          }

          Act {
            id: sort
            visible: !view.armed
            disabled: !view.queue.items.length
            reason: "Nothing queued"
            icon: "sort"
            text: "Sort"
            onClicked: {
              const pt = sort.mapToItem(null, 0, sort.height + 4)
              view.openMenu("downloadSort", undefined, pt.x, pt.y)
            }
          }

          Act {
            visible: !view.armed
            disabled: !view.queue.items.length
            reason: "Nothing queued"
            variant: "danger"
            icon: "trash"
            text: "Cancel all"
            command: "downloads.clear"
          }

          Act {
            visible: view.armed
            variant: "danger"
            icon: "trash"
            text: "Cancel all downloads"
            command: "downloads.clear"
          }

          Act {
            visible: view.armed
            text: "Keep"
            onClicked: view.keep()
          }
        }
      }
    }

    Loader {
      id: summaryBox
      active: view.open && view.summaryShown
      anchors.top: controls.bottom
      anchors.topMargin: view.theme.px(8)
      width: parent.width
      visible: view.summaryShown
      sourceComponent: Column {
        id: summary

        Rectangle {
          width: summary.width
          height: view.theme.px(36)
          radius: view.theme.px(8)
          color: view.theme.surface
          border.width: view.cursor === -1 ? 2 : 0
          border.color: view.live ? view.theme.accent : view.theme.cursorIdle

          MouseArea {
            anchors.fill: parent
            onClicked: view.point(-1)
          }

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: retryFailed.visible ? retryFailed.left : parent.right
            anchors.leftMargin: view.theme.px(10)
            anchors.rightMargin: view.theme.px(10)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: view.summaryShown ? NextChapters.summary(view.lastRun, view.tally) : ""
            color: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          Act {
            id: retryFailed
            visible: !!view.tally && view.tally.failed.length > 0
            anchors.right: parent.right
            anchors.rightMargin: view.theme.px(2)
            anchors.verticalCenter: parent.verticalCenter
            icon: "reload"
            text: "Retry failed"
            command: "downloads.retry"
            row: -1
          }
        }

        // The manga whose chapters could not be fetched: not queue rows.
        Repeater {
          model: view.summaryShown ? view.lastRun.failures : []

          Text {
            textFormat: Text.PlainText
            required property var modelData
            width: summary.width
            leftPadding: view.theme.px(10)
            topPadding: view.theme.px(4)
            elide: Text.ElideRight
            text: modelData.title + "   could not fetch chapters   " + Failure.reason(modelData.message).text
            color: view.theme.urgent
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }
        }
      }
    }

    ListView {
      id: list
      anchors.top: view.summaryShown ? summaryBox.bottom : controls.bottom
      anchors.topMargin: view.theme.px(8)
      anchors.bottom: parent.bottom
      width: parent.width
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: RowModel {
        items: view.queue.items
        key: function(i) { return i.chapterId }
      }

      delegate: Column {
        id: entry
        required property var modelData
        required property int index
        readonly property string heading: Downloads.heading(view.queue.items, index)
        width: list.width
        spacing: view.theme.px(2)

        // The source's name, over its first download.
        Text {
          textFormat: Text.PlainText
          width: list.width
          height: view.theme.px(30)
          leftPadding: view.theme.px(8)
          bottomPadding: view.theme.px(4)
          verticalAlignment: Text.AlignBottom
          elide: Text.ElideRight
          visible: entry.heading !== ""
          text: entry.heading
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.DemiBold
        }

        Rectangle {
          id: card
          readonly property var modelData: entry.modelData
          readonly property int index: entry.index
          readonly property bool current: index === view.cursor
          readonly property bool failed: modelData.state === "ERROR"
          width: list.width
          height: view.theme.px(52)
          radius: view.theme.px(8)
          color: over.hovered ? view.theme.activeFill : "transparent"
          border.width: current ? 2 : 0
          border.color: view.live ? view.theme.accent : view.theme.cursorIdle

          HoverHandler { id: over }

          // The queue has no Enter, so a double click only moves the cursor.
          MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: function(mouse) {
              if (mouse.button !== Qt.RightButton) return
              const pt = mapToItem(null, mouse.x, mouse.y)
              view.openMenu("download", card.index, pt.x, pt.y)
            }
            onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.point(card.index) }
          }

          Column {
            anchors.left: parent.left
            anchors.leftMargin: view.theme.px(8)
            anchors.right: state_.left
            anchors.rightMargin: view.theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.theme.px(3)

            Text {
              textFormat: Text.PlainText
              width: parent.width
              elide: Text.ElideRight
              text: card.modelData.manga
              color: view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              font.weight: Font.Medium
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              elide: Text.ElideRight
              text: card.modelData.chapter
              color: view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }
          }

          Text {
            id: state_
            textFormat: Text.PlainText
            anchors.right: acts.left
            anchors.rightMargin: view.theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, card.width * 0.35)
            elide: Text.ElideRight
            text: Downloads.statusText(card.modelData, view.reasons[card.modelData.chapterId], view.flareOn)
            color: card.failed ? view.theme.urgent : card.modelData.state === "DOWNLOADING" ? view.theme.download : view.theme.textMuted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }

          // A press between the buttons does nothing.
          MouseArea {
            anchors.fill: acts
            onDoubleClicked: function() {}
          }

          Row {
            id: acts
            anchors.right: parent.right
            anchors.rightMargin: view.theme.px(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.theme.px(4)

            Tool {
              visible: card.failed
              icon: "reload"
              tip: "Try again"
              command: "downloads.retry"
              row: entry.modelData.chapterId
            }

            Arrow {
              up: true
              tip: "Move up"
              command: "downloads.moveUp"
              row: entry.modelData.chapterId
            }

            Arrow {
              tip: "Move down"
              command: "downloads.moveDown"
              row: entry.modelData.chapterId
            }

            Tool {
              icon: "close"
              tip: "Take out of the queue"
              command: "downloads.dequeue"
              row: entry.modelData.chapterId
            }

            Tool {
              id: more
              icon: "more"
              tip: "Menu"
              onClicked: {
                const pt = more.mapToItem(null, 0, more.height + 4)
                view.openMenu("download", entry.index, pt.x, pt.y)
              }
            }
          }

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: view.theme.px(8)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            width: (parent.width - view.theme.px(16)) * card.modelData.progress
            height: view.theme.px(3)
            radius: height / 2
            visible: card.modelData.state === "DOWNLOADING"
            color: view.theme.download
          }
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      anchors.centerIn: list
      width: list.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      visible: !view.queue.items.length
      text: view.problem ? view.problem.title + ". " + view.problem.detail : view.queue.state === "loading" ? "Loading the queue" : "Nothing to download. Press d on a chapter to queue it."
      color: view.problem ? view.theme.urgent : view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(13)
    }
  }

  // The window's own hint bar lies under the scrim: two hints never cross.
  Rectangle {
    anchors.bottom: parent.bottom
    width: parent.width
    height: hintText.height + view.theme.fontSize * 3
    color: view.theme.rail
  }

  HintBar {
    id: hintText
    anchors.bottom: parent.bottom
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    theme: view.theme
    text: view.hint
    maxWidth: parent.width - view.theme.fontSize * 4
    scope: "downloads"
    commandOf: function(event) { return Commands.dispatch({ view: "downloads" }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
    onKey: function(event) { if (view.live) view.key(event) }
  }
}
