pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session
import "Reader.js" as Reader
import "ReadingCard.js" as ReadingCard
import "Runtime.js" as Runtime

// The reading card over the window: c on History or the palette. It pages
// History's chapters itself; ReadingCard.js decides. S saves the card at 2x
// into the "Save pages to" folder, Y copies it, as the reader's page
// actions; h hides the covers, remembered in global meta.
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  // The "Save pages to" setting; empty for ~/Pictures/Miharchy.
  property string folder: ""
  property bool open: false
  property string keyScope: "reading-card"
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool live: open && !blocked && keyScope === "reading-card"
  property var presses: Menus.presses()

  // "loading" | "ok" | a failed connection state.
  property string phase: "loading"
  property string message: ""
  property var rows: []
  property var card: null
  property real now: 0
  property string note: ""
  // The S or Y that waits for the covers to load.
  property string pending: ""
  // Only the latest load may set the card.
  property int seq: 0

  readonly property bool coversShown: prefs.values.readingCardCovers !== "hidden"
  readonly property var problem: Model.problem({ state: phase, message: message }, configPath)
  readonly property string hint: "S save   Y copy   h " + (coversShown ? "hide" : "show") + " covers   esc close"

  // A click on a key in the hint sends that key, as typed.
  signal key(var event)

  visible: open
  color: theme.scrim

  function press(id) {
    if (!live || !Menus.takes(presses, id)) return
    const event = Commands.press(id, "reading-card")
    if (event) key(event)
    else run(id)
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

  // The window's views stay out of reach while the card shows.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  PrefStore {
    id: prefs
    config: view.config
    table: ReadingCard.PREFS
    onConfigChanged: load()
  }

  function run(id) {
    switch (id) {
      case "readingCard.open":
        open = true
        note = ""
        load()
        break
      case "readingCard.close":
        open = false
        pending = ""
        break
      case "readingCard.covers":
        prefs.set([{ key: "readingCardCovers", value: coversShown ? "hidden" : "shown" }])
        break
      case "readingCard.save":
      case "readingCard.copy":
        if (!card) {
          note = "The card has not loaded yet"
          break
        }
        pending = id
        note = ""
        waitTimer.restart()
        flush()
        break
    }
  }

  function load() {
    if (!config) {
      phase = "no-config"
      return
    }
    var s = ++seq
    now = Date.now() / 1000
    phase = "loading"
    rows = []
    card = null
    page(null, s)
  }

  function page(after, s) {
    Session.send(config, ReadingCard.payload(after), function(reply) {
      if (s !== view.seq) return
      if (reply.state !== "ok") {
        view.message = reply.message || ""
        view.phase = reply.state
        return
      }
      view.rows = view.rows.concat(ReadingCard.rows(reply.data))
      var info = ReadingCard.pageInfo(reply.data, after)
      if (ReadingCard.more(view.rows, info, view.now)) return view.page(info.endCursor, s)
      view.card = ReadingCard.card(view.rows, view.now, view.config)
      view.phase = "ok"
    })
  }

  function coversLoaded() {
    for (var i = 0; i < covers.count; i++) {
      var image = covers.itemAt(i) as ServerImage
      if (image && image.status !== Image.Ready && !image.failed) return false
    }
    return true
  }

  // Runs the waiting S or Y once the covers loaded, or after waitTimer
  // gives up on them.
  function flush(force) {
    if (!pending || pageProcess.running || !(force || !coversShown || coversLoaded())) return
    var id = pending
    pending = ""
    waitTimer.stop()
    if (!Runtime.folder()) {
      view.note = "No runtime folder: XDG_RUNTIME_DIR is not set or not private"
      return
    }
    var grabFile = Runtime.folder() + "/reading-card.png"
    face.grabToImage(function(result) {
      if (!result.saveToFile(grabFile)) {
        view.note = "Could not draw the card"
        return
      }
      if (id === "readingCard.save") {
        var target = ReadingCard.target(view.folder, Quickshell.env("HOME"), view.now)
        pageProcess.done = "Saved to " + target.dir + "/" + target.name
        pageProcess.failed = "Saving failed"
        pageProcess.command = Reader.saveCommand(grabFile, target)
      } else {
        pageProcess.done = "Card copied"
        pageProcess.failed = "Copying failed"
        pageProcess.command = Reader.copyCommand(grabFile, "image/png")
      }
      pageProcess.running = true
    }, Qt.size(face.width * 2, face.height * 2))
  }

  Timer {
    id: waitTimer
    interval: 10000
    onTriggered: view.flush(true)
  }

  Process {
    id: pageProcess
    property string done: ""
    property string failed: ""
    stdout: StdioCollector {
      onStreamFinished: view.note = Reader.pageResult(text, pageProcess.done, pageProcess.failed)
    }
  }

  // Header bar over the card: Save, Copy, Hide/Show covers, Close.
  Loader {
    active: view.open
    anchors.bottom: face.verticalCenter
    anchors.bottomMargin: face.height * face.scale / 2 + view.theme.px(10)
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.max(view.theme.px(420), face.width * face.scale)
    height: view.theme.px(48)

    sourceComponent: Rectangle {
      radius: view.theme.px(12)
      color: view.theme.elevated
      border.width: 1
      border.color: view.theme.borderStrong

      Text {
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.leftMargin: view.theme.px(16)
        anchors.verticalCenter: parent.verticalCenter
        text: "Reading card"
        color: view.theme.textPrimary
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(15)
        font.weight: Font.DemiBold
      }

      Row {
        anchors.right: parent.right
        anchors.rightMargin: view.theme.px(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: view.theme.px(6)

        Button {
          theme: view.theme
          height: view.theme.px(32)
          text: view.coversShown ? "Hide covers" : "Show covers"
          command: "readingCard.covers"
          tipLayer: view.tipLayer || view
          onKey: view.press("readingCard.covers")
          onRun: view.press("readingCard.covers")
        }

        Button {
          theme: view.theme
          height: view.theme.px(32)
          icon: "link"
          text: "Copy"
          disabled: !view.card
          reason: "The card has not loaded yet"
          command: "readingCard.copy"
          tipLayer: view.tipLayer || view
          onKey: view.press("readingCard.copy")
          onRun: view.press("readingCard.copy")
        }

        Button {
          theme: view.theme
          height: view.theme.px(32)
          variant: "primary"
          icon: "downloads"
          text: "Save"
          disabled: !view.card
          reason: "The card has not loaded yet"
          command: "readingCard.save"
          tipLayer: view.tipLayer || view
          onKey: view.press("readingCard.save")
          onRun: view.press("readingCard.save")
        }

        IconButton {
          theme: view.theme
          icon: "close"
          tip: "Close"
          tipLayer: view.tipLayer || view
          hoverFill: view.theme.activeFill
          command: "readingCard.close"
          scope: "reading-card"
          onKey: view.press("readingCard.close")
          onRun: view.press("readingCard.close")
        }
      }
    }
  }

  // The card at its own size, 1200 x 675, scaled down to fit the window.
  // The grab takes it unscaled. Its layout is unchanged from stage 2.
  Rectangle {
    id: face
    width: 1200
    height: 675
    anchors.centerIn: parent
    anchors.verticalCenterOffset: view.theme.px(4)
    scale: Math.min(1, (view.width - view.theme.px(48)) / width, (view.height - view.theme.px(164)) / height)
    color: view.theme.canvas
    border.width: 1
    border.color: view.theme.borderStrong

    Row {
      id: brand
      x: 64
      y: 56
      spacing: 16

      // icons/miharchy-symbolic.svg in the theme's colors: the slash in the accent,
      // the M in the foreground. Paths from icons/mark.py.
      Shape {
        width: 40
        height: 40
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { xScale: 40 / 48; yScale: 40 / 48 }
        ShapePath {
          fillColor: view.theme.accent
          fillRule: ShapePath.WindingFill
          strokeColor: "transparent"
          strokeWidth: 0
          PathSvg { path: "M47.00 14.58L24.52 39.00L9.41 43.50Z" }
        }
        ShapePath {
          fillColor: view.theme.textPrimary
          strokeColor: "transparent"
          strokeWidth: 0
          PathSvg { path: "M1.00 1.69L22.75 18.42L44.50 1.69L44.50 12.85L22.75 29.58L10.51 20.16L10.51 39.00L1.00 46.31ZM44.50 21.58L44.50 39.00L34.99 46.31L34.99 31.90Z" }
        }
      }

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: "Miharchy"
        color: view.theme.textPrimary
        font.family: view.theme.fontFamily
        font.pixelSize: 28
      }
    }

    Text {
      textFormat: Text.PlainText
      anchors.right: parent.right
      anchors.rightMargin: 64
      anchors.verticalCenter: brand.verticalCenter
      text: view.card ? view.card.range : ""
      color: view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: 24
    }

    // The body: one band centered under the header. With covers, the
    // numbers column and the covers share its top and bottom; without, the
    // numbers stand in one row.
    Item {
      id: band
      x: 64
      width: parent.width - 128
      height: view.coversShown ? 336 : numbers.implicitHeight
      y: brand.y + brand.height + (parent.height - brand.y - brand.height - height) / 2
      visible: view.card !== null

      Grid {
        id: numbers
        columns: view.coversShown ? 1 : 3
        columnSpacing: 96

        Repeater {
          model: view.card ? [
            [view.card.chapters, (view.card.chapters === 1 ? "chapter" : "chapters") + ", last 7 days"],
            [view.card.inProgress, "manga in progress"],
            [view.card.streak, "day streak"]
          ] : []

          Column {
            required property var modelData
            height: view.coversShown ? band.height / 3 : implicitHeight
            Text {
              textFormat: Text.PlainText
              text: String(parent.modelData[0])
              color: view.theme.accent
              font.family: view.theme.fontFamily
              font.pixelSize: view.coversShown ? 64 : 104
              font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              text: parent.modelData[1]
              color: view.theme.textMuted
              font.family: view.theme.fontFamily
              font.pixelSize: view.coversShown ? 22 : 28
            }
          }
        }
      }

      Row {
        anchors.right: parent.right
        height: parent.height
        spacing: 20
        visible: view.coversShown

        Repeater {
          id: covers
          model: view.card ? view.card.covers : []

          ServerImage {
            required property var modelData
            width: height / 1.5
            height: band.height
            config: view.config
            url: modelData
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            onStatusChanged: view.flush()
            onFailedChanged: view.flush()
          }
        }
      }
    }

    Text {
      textFormat: Text.PlainText
      x: 64
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 48
      visible: text !== ""
      text: view.card ? view.card.line : view.problem ? view.problem.title : "Reading the history"
      color: view.problem ? view.theme.urgent : view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: 26
    }
  }

  // A panel under the hints: the scrim alone lets the Library's covers show through (#339).
  Rectangle {
    anchors.centerIn: hints
    width: hints.width + view.theme.px(24)
    height: hints.height + view.theme.px(12)
    radius: view.theme.px(8)
    color: view.theme.elevated
    border.width: 1
    border.color: view.theme.borderStrong
  }

  Column {
    id: hints
    anchors.top: face.verticalCenter
    anchors.topMargin: face.height * face.scale / 2 + view.theme.px(12)
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: view.theme.px(4)

    HintBar {
      anchors.horizontalCenter: parent.horizontalCenter
      theme: view.theme
      text: view.hint
      scope: "reading-card"
      commandOf: function(event) { return Commands.dispatch({ view: "reading-card" }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
      onKey: function(event) { if (view.live) view.key(event) }
    }

    Text {
      textFormat: Text.PlainText
      anchors.horizontalCenter: parent.horizontalCenter
      visible: text !== ""
      text: view.pending ? "Waiting for the covers" : view.note
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
    }
  }
}
