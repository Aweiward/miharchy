pragma ComponentBehavior: Bound

import QtQuick
import "Session.js" as Session
import "Chapters.js" as Chapters
import "Commands.js" as Commands
import "Downloads.js" as Downloads
import "NextChapters.js" as NextChapters
import "UpNext.js" as UpNext

// The download menu for a set of manga (NextChapters.js): d on the Library,
// or the palette for Up next. A row fetches each manga's chapters, one at a
// time, then queues what pick() takes and opens the download queue. run
// keeps the last run in memory; Main.qml forwards every "nextChapters."
// command to run().
Item {
  id: view

  required property Theme theme
  property var config: null
  // The download queue's items: a queued chapter is not queued again.
  property var queueItems: []
  // { label, manga: [{ id, title }] } while the menu shows, else null.
  property var set: null
  property int cursor: 0
  property bool counting: false
  // The scope a key runs in now, which the tracker question can hold.
  property string scope: "next-chapters"
  property string note: ""
  // NextChapters.start()'s run, the last one; null before the first.
  property var lastRun: null

  readonly property bool open: set !== null
  readonly property bool busy: lastRun !== null && lastRun.state === "refreshing"
  readonly property bool editing: counting
  readonly property string hint: "j k move   enter download   esc close   "

  // A download request's reply, which carries the queue.
  signal downloads(var reply)
  // The run queued chapters; the window shows the queue.
  signal queued()
  signal key(var event)
  // A click whose command has no key in scope (runFromPointer).
  signal command(string id)
  signal editEnded()

  visible: open

  PrefStore {
    id: menuPrefs
    config: view.config
    table: NextChapters.MENU_PREFS
    onConfigChanged: load()
  }

  onCountingChanged: {
    if (!counting) return
    countField.text = ""
    countField.forceActiveFocus()
  }

  function openFor(s) {
    set = s
    cursor = NextChapters.rowIndex(menuPrefs.values.downloadMenuSet)
    note = busy ? "Still fetching chapters for " + lastRun.label : s.manga.length ? "" : "No manga in " + s.label
  }

  function openUpNext() {
    var cfg = config
    if (!cfg) return
    UpNext.load(function(payload, done) { Session.send(cfg, payload, done) }, false, function(reply) {
      if (reply.state !== "ok") return
      view.openFor(NextChapters.upNextSet(reply.data))
    })
  }

  function close() {
    endEdit()
    set = null
  }

  function endEdit() {
    if (!counting) return
    counting = false
    editEnded()
  }

  function start(row, count) {
    if (busy || !set.manga.length || !config) return
    var cfg = config
    var manga = set.manga
    lastRun = NextChapters.start(set, row, count)
    var i = 0
    var step = function() {
      if (i === manga.length) return view.pick(cfg, row, count)
      var m = manga[i++]
      view.note = "Fetching chapters: " + i + " of " + manga.length
      Session.send(cfg, NextChapters.refreshPayload(m.id), function(reply) {
        if (reply.state !== "ok") view.lastRun = NextChapters.failed(view.lastRun, m, reply.message || reply.state)
        step()
      })
    }
    step()
  }

  function pick(cfg, row, count) {
    var end = function(text) {
      view.lastRun = NextChapters.queued(view.lastRun, [])
      view.note = text
    }
    NextChapters.readLoad(function(payload, done) { Session.send(cfg, payload, done) }, lastRun.mangaIds, function(reply) {
      if (reply.state !== "ok") return end(reply.message || reply.state)
      var list = NextChapters.pick(reply.data, row, count, view.queueItems)
      var payload = Downloads.enqueuePayload(list)
      var failures = view.lastRun.failures.length
      if (!payload) return end("Nothing to download" + (failures ? "; " + failures + " manga could not fetch chapters" : ""))
      Session.send(cfg, payload, function(done) {
        view.downloads(done)
        if (done.state !== "ok") return end(done.message || done.state)
        view.lastRun = NextChapters.queued(view.lastRun, Downloads.ids(list))
        view.note = ""
        if (view.open) view.close()
        view.queued()
      })
    })
  }

  function run(id) {
    switch (id) {
      case "nextChapters.close":
        close()
        break
      case "nextChapters.up":
      case "nextChapters.down":
        cursor = Math.max(0, Math.min(Chapters.DOWNLOADS.length - 1, cursor + (id === "nextChapters.up" ? -1 : 1)))
        if (!busy) note = ""
        break
      case "nextChapters.choose":
        var row = Chapters.DOWNLOADS[cursor]
        if (busy) break
        menuPrefs.set([{ key: "downloadMenuSet", value: NextChapters.rowKey(row) }])
        if (row.id === "next" && !row.count) counting = true
        else start(row, row.count)
        break
      case "nextChapters.commit":
        var n = Chapters.count(countField.text)
        if (!n) {
          note = "Type a whole number above 0"
          break
        }
        endEdit()
        start(Chapters.DOWNLOADS[cursor], n)
        break
      case "nextChapters.cancel":
        endEdit()
        break
    }
  }

  // Under the menu: a click outside it reaches nothing behind.
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
  }

  Panel {
    id: menu
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.px(24)
    width: view.theme.px(360)
    theme: view.theme
    title: view.set ? "Download for " + view.set.label + (view.set.label === view.set.manga.length + " manga" ? "" : " (" + view.set.manga.length + " manga)") : ""
    closeCommand: "nextChapters.close"
    scope: view.scope
    tipLayer: view.parent
    // Its key would only leave the number field.
    onClosed: view.endEdit()
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.command(id) }

    Column {
      x: -view.theme.px(8)
      width: parent.width + view.theme.px(16)

      Repeater {
        model: Chapters.DOWNLOADS

        OptionRow {
          required property var modelData
          required property int index
          width: parent.width
          theme: view.theme
          text: modelData.label
          current: index === view.cursor
          disabled: view.counting
          command: "nextChapters.choose"
          scope: view.scope
          onClicked: view.cursor = index
          onKey: function(event) { view.key(event) }
          onRun: function(id) { view.command(id) }
        }
      }

      Row {
        x: view.theme.px(8)
        visible: view.counting
        topPadding: view.theme.px(8)
        spacing: view.theme.px(8)

        Field {
          theme: view.theme
          width: view.theme.px(130)
          input: countField
          placeholder: "How many"

          TextInput {
            id: countField
            anchors.fill: parent
            verticalAlignment: TextInput.AlignVCenter
            color: view.theme.textPrimary
            selectionColor: view.theme.accentWash
            selectedTextColor: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
            Keys.onPressed: function(event) { view.key(event) }
          }
        }

        Button {
          theme: view.theme
          text: "Download"
          onClicked: view.key(Commands.enter())
        }

        Button {
          theme: view.theme
          text: "Cancel"
          onClicked: view.key(Commands.escape())
        }
      }

      Text {
        textFormat: Text.PlainText
        x: view.theme.px(8)
        width: parent.width - view.theme.px(16)
        visible: text !== ""
        topPadding: view.theme.px(10)
        wrapMode: Text.Wrap
        text: view.note
        color: view.theme.accentText
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(12)
      }
    }
  }
}
