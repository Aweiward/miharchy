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
Item {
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

  // The scope a click's key runs in (Commands.press), and the item that holds the tooltips.
  property string keyScope: "track"
  property Item tipLayer: null
  // A click on a control whose command has no key here (runFromPointer).
  signal command(string id)

  visible: open
  height: frame.item ? (frame.item as Item).height : 0

  // A field and a list are at the top; back from them the tracker's card shows
  // again, and so does the one j or k went to.
  readonly property bool stepped: editing || picking
  readonly property int cursor: open ? panel.cursor : 0
  onSteppedChanged: Qt.callLater(reveal)
  onCursorChanged: Qt.callLater(reveal)
  function reveal() {
    if (frame.item) (frame.item as Frame).reveal()
  }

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
        act({ type: ({ query: "query", progress: "progress" })[panel.mode] || "date", text: fieldText })
        if (!editing) editEnded()
        break
      case "track.cancel":
        act({ type: "back" })
        editEnded()
        break
    }
  }

  // The open field's text.
  property string fieldText: ""

  // A click on a card, or on a control of it: the cursor comes here first.
  function point(index, cursor) {
    if (!editing) act({ type: "move", delta: index - cursor })
  }

  // A tracker's fields: the command, its label and its value now.
  function fields(row) {
    const r = row.record
    if (!r) return []
    const score = r.score && r.score !== "0" && r.score !== "-" ? r.score : "None"
    return [
      { id: "track.status", label: "Status", value: Trackers.statusName(row.tracker, r.status) },
      { id: "track.chapters", label: "Chapters", value: Trackers.number(r.read) + " / " + (r.total || "?") },
      { id: "track.score", label: "Score", value: score }
    ].concat(row.tracker.dates ? [
      { id: "track.start", label: "Started", value: Trackers.formatDate(r.start) || "Not set" },
      { id: "track.finish", label: "Finished", value: Trackers.formatDate(r.finish) || "Not set" }
    ] : []).concat(row.tracker.privacy ? [{ id: "track.private", label: "Private", value: r.private ? "On" : "Off" }] : [])
  }

  component Glyph: IconButton {
    theme: view.theme
    width: theme.px(30)
    height: width
    hoverFill: theme.activeFill
    disabled: view.editing
    scope: view.keyScope
    tipLayer: view.tipLayer
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.command(id) }
  }

  component Frame: Panel {
    function reveal() {}
  }

  // Made while it shows, so start-up builds none of it.
  Loader {
    id: frame
    width: parent.width
    active: view.open
    sourceComponent: Frame {
      id: card
      function reveal() {
        const at = view.stepped ? null : cards.itemAt(view.cursor)
        scroll.contentY = at ? Math.max(0, Math.min(at.y, Math.max(scroll.contentY, at.y + at.height - scroll.height))) : 0
      }
      theme: view.theme
      title: view.picking ? ({ results: "Pick the manga", status: "Reading status", score: "Score" })[view.panel.pick.kind] : "Tracking"
      // A field's or a list's close button steps back first, as Esc does.
      closeCommand: view.editing ? "" : view.picking ? "track.back" : "track.close"
      scope: view.keyScope
      tipLayer: view.tipLayer
      height: Math.min(view.parent.height - theme.px(48), implicitHeight)
      onClosed: if (view.editing) view.key(Commands.escape())
      onKey: function(event) { view.key(event) }
      onRun: function(id) { view.command(id) }

      Flickable {
        id: scroll
        width: parent.width
        height: Math.min(contentHeight, view.parent.height - card.theme.px(48 + 48 + 16) - standing.height)
        contentHeight: body.height
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
          id: body
          width: parent.width
          spacing: card.theme.px(10)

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
            color: view.problem ? view.theme.urgent : view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }

          Loader {
            width: parent.width
            active: view.editing
            visible: active
            sourceComponent: Column {
              spacing: card.theme.px(8)

              Text {
                textFormat: Text.PlainText
                text: !view.open ? "" : ({ progress: "Chapters read", start: "Started (YYYY-MM-DD)", finish: "Finished (YYYY-MM-DD)" })[view.panel.mode] || "Search for the manga"
                color: view.theme.textSecondary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(12)
              }

              Row {
                width: parent.width
                spacing: card.theme.px(8)

                Field {
                  theme: view.theme
                  width: parent.width - save.width - cancel.width - parent.spacing * 2
                  input: field

                  TextInput {
                    id: field
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    color: view.theme.textPrimary
                    selectionColor: view.theme.accentWash
                    selectedTextColor: view.theme.textPrimary
                    font.family: view.theme.fontFamily
                    font.pixelSize: view.theme.px(13)
                    onTextChanged: view.fieldText = text
                    Keys.onPressed: function(event) { view.key(event) }
                    Component.onCompleted: {
                      text = Trackers.fieldStart(view.panel)
                      view.fieldText = text
                      selectAll()
                      forceActiveFocus()
                    }
                  }
                }

                Button {
                  id: save
                  theme: view.theme
                  text: view.open && view.panel.mode === "query" ? "Search" : "Save"
                  onClicked: view.key(Commands.enter())
                }

                Button {
                  id: cancel
                  theme: view.theme
                  text: "Cancel"
                  onClicked: view.key(Commands.escape())
                }
              }
            }
          }

          Repeater {
            id: cards
            model: view.open && !view.picking ? view.panel.rows : []

            Rectangle {
              id: row
              required property var modelData
              required property int index
              readonly property bool current: view.open && index === view.panel.cursor
              width: body.width
              height: inside.height + card.theme.px(20)
              radius: card.theme.px(8)
              color: view.theme.surface
              border.width: current ? 2 : 1
              border.color: current ? view.theme.accent : view.theme.borderSubtle

              MouseArea {
                anchors.fill: parent
                onClicked: view.point(row.index, view.panel.cursor)
                onDoubleClicked: {
                  if (view.editing) return
                  view.point(row.index, view.panel.cursor)
                  view.key(Commands.enter())
                }
              }

              Column {
                id: inside
                x: card.theme.px(12)
                y: card.theme.px(10)
                width: parent.width - card.theme.px(24)
                spacing: card.theme.px(8)

                Item {
                  width: parent.width
                  height: card.theme.px(34)

                  Column {
                    anchors.left: parent.left
                    anchors.right: glyphs.left
                    anchors.rightMargin: card.theme.px(8)
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      elide: Text.ElideRight
                      text: row.modelData.tracker.name
                      color: view.theme.textPrimary
                      font.family: view.theme.fontFamily
                      font.pixelSize: view.theme.px(14)
                      font.weight: Font.DemiBold
                    }

                    // The title on the tracker; without one, why.
                    Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      elide: Text.ElideRight
                      text: row.modelData.record && row.modelData.tracker.loggedIn ? row.modelData.record.title : Trackers.summary(row.modelData)
                      color: view.theme.textSecondary
                      font.family: view.theme.fontFamily
                      font.pixelSize: view.theme.px(12)
                    }
                  }

                  Row {
                    id: glyphs
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    Glyph { icon: "search"; tip: "Find the manga"; command: "track.search"; onClicked: view.point(row.index, view.panel.cursor) }
                    Glyph { visible: !!row.modelData.record; icon: "external"; tip: "Open in the browser"; command: "track.openWeb"; onClicked: view.point(row.index, view.panel.cursor) }
                    Glyph { visible: !!row.modelData.record; icon: "link"; tip: "Copy the link"; command: "track.copyLink"; onClicked: view.point(row.index, view.panel.cursor) }
                    Glyph { visible: !!row.modelData.record; icon: "trash"; ink: view.theme.urgent; tip: "Stop tracking"; command: "track.unbind"; onClicked: view.point(row.index, view.panel.cursor) }
                  }
                }

                Flow {
                  width: parent.width
                  spacing: card.theme.px(6)

                  Repeater {
                    model: view.fields(row.modelData)

                    Clickable {
                      id: cell
                      required property var modelData
                      theme: view.theme
                      width: (inside.width - card.theme.px(12)) / 3
                      height: card.theme.px(44)
                      radius: card.theme.px(6)
                      restFill: view.theme.elevated
                      hoverFill: view.theme.activeFill
                      disabled: view.editing || !row.modelData.tracker.loggedIn
                      reason: view.editing ? "" : "Log in under Settings to change it"
                      tip: modelData.label
                      tipLayer: view.tipLayer
                      command: modelData.id
                      scope: view.keyScope
                      onClicked: view.point(row.index, view.panel.cursor)
                      onKey: function(event) { view.key(event) }
                      onRun: function(id) { view.command(id) }

                      Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: card.theme.px(10)
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                          textFormat: Text.PlainText
                          text: cell.modelData.label
                          color: view.theme.textMuted
                          font.family: view.theme.fontFamily
                          font.pixelSize: view.theme.px(11)
                        }

                        Text {
                          textFormat: Text.PlainText
                          width: parent.width
                          elide: Text.ElideRight
                          text: cell.modelData.value
                          color: view.theme.textPrimary
                          font.family: view.theme.fontFamily
                          font.pixelSize: view.theme.px(13)
                        }
                      }
                    }
                  }
                }
              }
            }
          }

          ListView {
            id: pickList
            width: parent.width
            height: Math.min(contentHeight, card.theme.px(32) * 12, view.parent.height - card.theme.px(48 + 48 + 16 + 90))
            visible: view.picking
            clip: true
            model: view.picking ? view.panel.pick.items : []
            currentIndex: view.picking ? view.panel.pick.cursor : -1
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: OptionRow {
              required property var modelData
              required property int index
              width: pickList.width
              theme: view.theme
              text: modelData.label
              detail: modelData.detail
              current: view.picking && index === view.panel.pick.cursor
              command: "track.choose"
              scope: view.keyScope
              onClicked: view.point(index, view.panel.pick.cursor)
              onKey: function(event) { view.key(event) }
              onRun: function(id) { view.command(id) }
            }
          }

          Button {
            theme: view.theme
            visible: view.picking
            icon: "back"
            text: "Back"
            command: "track.back"
            scope: view.keyScope
            onKey: function(event) { view.key(event) }
            onRun: function(id) { view.command(id) }
          }
        }
      }

      // Under what scrolls, so it shows from any card and beside a field.
      Text {
        id: standing
        textFormat: Text.PlainText
        anchors.top: scroll.bottom
        width: parent.width
        // The panel counts the height of a hidden one too.
        height: text !== "" ? implicitHeight : 0
        topPadding: card.theme.px(10)
        wrapMode: Text.Wrap
        visible: text !== ""
        text: !view.open ? "" : view.panel.busy ? "Saving" : view.panel.refreshing ? "Refreshing from the trackers" : view.panel.error || view.note
        color: view.open && (view.panel.busy || view.panel.refreshing || !view.panel.error) ? view.theme.textSecondary : view.theme.urgent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(12)
      }
    }
  }
}
