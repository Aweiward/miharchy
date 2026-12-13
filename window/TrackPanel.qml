pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "Commands.js" as Commands
import "Model.js" as Model
import "Session.js" as Session
import "Trackers.js" as Trackers

// The tracking panel over a manga's detail: one row per tracker, its
// status, chapters read and score. It talks to the server itself;
// Trackers.js decides. Main.qml forwards every "track." command to run().
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  // False once the manga detail closes, which closes the panel too.
  property bool active: false
  property var panel: null
  // Only the latest panel load may update it.
  property int loadSeq: 0
  // What the last link key did, until the next key.
  property string note: ""

  readonly property bool open: panel !== null
  readonly property bool editing: open && ["query", "progress", "start", "finish"].indexOf(panel.mode) !== -1
  readonly property bool picking: open && panel.mode === "pick"
  readonly property var problem: open ? Model.problem(panel, configPath) : null
  readonly property string hint: !open ? ""
    : picking ? "j k move   enter choose   esc back   "
    : "j k trackers   enter find the manga   s status   c chapters   S score   d started   D finished   p private   o open   y copy link   x stop tracking   esc close   "

  signal key(var event)
  signal editEnded()
  // An enhanced tracker's refresh or bind may have marked chapters read.
  signal chaptersChanged()

  visible: open
  color: Qt.alpha(theme.panel, 1)
  border.width: 1
  border.color: theme.panelBorder
  height: Math.min(parent.height - theme.fontSize * 4, body.implicitHeight + theme.fontSize * 2)

  onActiveChanged: if (!active) close()
  onConfigChanged: close()

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  function show(manga) {
    if (!manga || !config) return
    panel = Trackers.panel(manga.id, manga.title, manga.sourceId)
    var seq = ++loadSeq
    Trackers.panelLoad(send, panel, function(reply) {
      if (seq !== view.loadSeq || !view.panel) return
      var r = Trackers.act(view.panel, { type: "loaded", reply: reply })
      view.panel = r.panel
      if (r.payload) view.send(r.payload, function(fresh) {
        if (seq !== view.loadSeq || !view.panel) return
        view.panel = Trackers.act(view.panel, { type: "refreshed", reply: fresh }).panel
        if (fresh.state === "ok" && Trackers.marksChapters(view.panel)) view.chaptersChanged()
      })
    })
  }

  function close() {
    loadSeq++
    if (editing) editEnded()
    panel = null
  }

  // A write's reply finds its row by tracker, so a move meanwhile is fine.
  function act(event) {
    var mangaId = panel.mangaId
    var row = panel.rows[panel.cursor]
    var r = Trackers.act(panel, event)
    panel = r.panel
    if (!r.payload) return
    var answer = r.panel.mode === "searching" ? "results" : "written"
    send(r.payload, function(reply) {
      if (!view.panel || view.panel.mangaId !== mangaId) return
      view.panel = Trackers.act(view.panel, { type: answer, trackerId: row.tracker.id, reply: reply }).panel
      if (reply.state === "ok" && row.tracker.enhanced && r.payload.route === "track.bind") view.chaptersChanged()
    })
  }

  function run(id) {
    note = ""
    switch (id) {
      case "track.close":
        close()
        break
      case "track.back":
        act({ type: "back" })
        break
      case "track.up":
      case "track.down":
        act({ type: "move", delta: id === "track.up" ? -1 : 1 })
        break
      case "track.search":
      case "track.status":
      case "track.score":
      case "track.chapters":
      case "track.unbind":
      case "track.choose":
      case "track.start":
      case "track.finish":
      case "track.private":
        act({ type: id.slice(6) })
        break
      case "track.openWeb":
      case "track.copyLink":
        var url = Trackers.link(panel)
        if (!url) note = "This tracker has no link for the manga"
        else if (id === "track.openWeb") Quickshell.execDetached(["xdg-open", url])
        else {
          Quickshell.execDetached(["wl-copy", "--", url])
          note = "Link copied"
        }
        break
      case "track.commit":
        act({ type: ({ query: "query", progress: "progress" })[panel.mode] || "date", text: field.text })
        if (!editing) editEnded()
        break
      case "track.cancel":
        act({ type: "back" })
        editEnded()
        break
    }
  }

  onEditingChanged: {
    if (!editing) return
    field.text = Trackers.fieldStart(panel)
    field.selectAll()
    field.forceActiveFocus()
  }

  // A click on the panel never reaches the manga detail below.
  MouseArea {
    anchors.fill: parent
  }

  // A click moves the cursor there as j and k do; a double click sends Enter.
  function point(index, cursor, twice) {
    if (editing) return
    act({ type: "move", delta: index - cursor })
    if (twice) key(Commands.enter())
  }

  Column {
    id: body
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: view.theme.fontSize
    spacing: view.theme.fontSize * 0.5

    Text {
      textFormat: Text.PlainText
      width: parent.width
      elide: Text.ElideRight
      text: !view.open ? "" : view.picking ? ({ results: "Pick the manga", status: "Reading status", score: "Score" })[view.panel.pick.kind] : "Tracking"
      color: view.theme.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== ""
      text: !view.open ? ""
        : view.problem ? view.problem.title + ". " + view.problem.detail
        : view.panel.state === "loading" ? "Loading"
        : view.panel.mode === "searching" ? "Searching"
        : view.panel.rows.length ? "" : "No tracker is logged in. Log in under Settings, Trackers."
      color: view.problem ? view.theme.urgent : view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Row {
      width: parent.width
      visible: view.editing
      spacing: view.theme.fontSize

      Text {
        id: prompt
        textFormat: Text.PlainText
        text: !view.open ? "" : ({ progress: "Chapters read", start: "Started (YYYY-MM-DD)", finish: "Finished (YYYY-MM-DD)" })[view.panel.mode] || "Search"
        color: view.theme.muted
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
      }

      TextInput {
        id: field
        width: parent.width - prompt.width - parent.spacing
        clip: true
        color: view.theme.foreground
        selectionColor: view.theme.selected
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
        Keys.onPressed: function(event) { view.key(event) }
      }
    }

    Repeater {
      model: view.open && !view.picking ? view.panel.rows : []

      Rectangle {
        id: row
        required property var modelData
        required property int index
        readonly property bool current: index === view.panel.cursor
        width: body.width
        height: view.theme.fontSize * 3.6
        color: current ? view.theme.selected : "transparent"

        MouseArea {
          anchors.fill: parent
          onClicked: view.point(row.index, view.panel.cursor, false)
          onDoubleClicked: view.point(row.index, view.panel.cursor, true)
        }

        Column {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: view.theme.fontSize * 0.5
          anchors.rightMargin: view.theme.fontSize * 0.5

          Item {
            width: parent.width
            height: name.implicitHeight

            Text {
              id: name
              textFormat: Text.PlainText
              text: row.modelData.tracker.name
              color: row.current ? view.theme.selectedText : view.theme.foreground
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSize
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: name.right
              anchors.leftMargin: view.theme.fontSize
              anchors.right: parent.right
              horizontalAlignment: Text.AlignRight
              elide: Text.ElideLeft
              text: Trackers.summary(row.modelData)
              color: row.current ? view.theme.selectedText : view.theme.muted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.fontSmall
            }
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: row.modelData.record ? row.modelData.record.title : ""
            color: row.current ? view.theme.selectedText : view.theme.muted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
          }
        }
      }
    }

    ListView {
      id: pickList
      width: parent.width
      height: Math.min(contentHeight, view.theme.fontSize * 2.2 * 12)
      visible: view.picking
      clip: true
      model: view.picking ? view.panel.pick.items : []
      currentIndex: view.picking ? view.panel.pick.cursor : -1
      onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

      delegate: Rectangle {
        id: item
        required property var modelData
        required property int index
        readonly property bool current: index === view.panel.pick.cursor
        width: pickList.width
        height: view.theme.fontSize * 2.2
        color: current ? view.theme.selected : "transparent"

        MouseArea {
          anchors.fill: parent
          onClicked: view.point(item.index, view.panel.pick.cursor, false)
          onDoubleClicked: view.point(item.index, view.panel.pick.cursor, true)
        }

        Text {
          id: label
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.leftMargin: view.theme.fontSize * 0.5
          anchors.right: detail.left
          anchors.rightMargin: view.theme.fontSize
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: item.modelData.label
          color: item.current ? view.theme.selectedText : view.theme.foreground
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSize
        }

        Text {
          id: detail
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.rightMargin: view.theme.fontSize * 0.5
          anchors.verticalCenter: parent.verticalCenter
          text: item.modelData.detail
          color: view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== ""
      text: !view.open ? "" : view.panel.busy ? "saving" : view.panel.refreshing ? "refreshing from the trackers" : view.panel.error || view.note
      color: view.open && (view.panel.busy || view.panel.refreshing || !view.panel.error) ? view.theme.muted : view.theme.urgent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }
  }
}
