import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus

// A list of rows in a side panel (Widgets.rows): a source's filters or
// settings, the languages, the saved searches, the Updates filter. A text
// field shows at the bottom while a text row is typed. The owner has the
// state; the field sends every key to `key`, so the window's one dispatcher
// decides what Esc and Enter do.
//
// What the Browse files share is here too: Segments, Entry, SourceTile and
// KeyCheck. So this file has no "pragma ComponentBehavior: Bound", which would
// keep them from other files: a delegate reaches the panel through its parent.
Panel {
  id: view

  property var rows: []
  property int cursor: 0
  property bool editing: false
  property string editLabel: ""
  // Why there are no rows, or the last save's error; failed: in red.
  property string problem: ""
  property bool failed: false
  // Icons at the end of each row, and buttons under the rows: { id, icon, text, tip, primary, danger }.
  property var tools: []
  property var actions: []
  // A confirm in place of the buttons, with its two answers as actions.
  property string question: ""
  property var answers: []

  readonly property alias field: edit.field
  // The Updates filter sizes itself for rows of two font sizes, and closes from its key.
  readonly property bool tight: closeCommand === ""

  // A click on a row; twice: a double click.
  signal picked(int index, bool twice)
  // A click on a row's icon.
  signal tool(int index, string id)

  property int lastRow: -1
  property real lastAt: 0
  function pick(index) {
    const now = Date.now()
    const twice = index === lastRow && now - lastAt < Application.styleHints.mouseDoubleClickInterval
    lastRow = twice ? -1 : index
    lastAt = now
    picked(index, twice)
  }

  function show() {
    list.positionViewAtIndex(cursor, ListView.Contain)
  }

  Component.onCompleted: closeButton.visible = Qt.binding(function() { return !view.tight })
  onCursorChanged: Qt.callLater(show)
  // Rows kept in place: a new array as the model makes each row again under
  // the pointer, and scrolls to the top.
  onRowsChanged: {
    while (slots.count < rows.length) slots.append({ slot: 0 })
    if (slots.count > rows.length) slots.remove(rows.length, slots.count - rows.length)
    Qt.callLater(show)
  }

  // The confirm can appear under the pointer that asked for it: the second
  // press of a double click must not answer it.
  onQuestionChanged: if (question !== "") settle.restart()
  Timer {
    id: settle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  ListModel { id: slots }

  // Choices side by side in one frame, one Segment each.
  component Segments: Rectangle {
    id: segments
    required property Theme theme
    default property alias content: line.data

    implicitWidth: line.implicitWidth + theme.px(6)
    implicitHeight: theme.px(34)
    radius: theme.px(8)
    color: theme.surface
    border.width: 1
    border.color: theme.borderSubtle

    Row {
      id: line
      x: segments.theme.px(3)
      y: x
      height: segments.height - y * 2
      spacing: segments.theme.px(2)
    }
  }

  // With an icon, text is only its name.
  component Segment: Clickable {
    id: segment
    property string text: ""
    property string icon: ""
    property int count: 0
    // The one that is on fills with the accent.
    property bool primary: false
    readonly property color ink: selected && primary ? theme.accentOn : selected || hovered || down ? theme.textPrimary : theme.textSecondary
    width: icon !== "" ? height : parts.implicitWidth + theme.px(22)
    height: parent ? parent.height : 0
    radius: theme.px(6)
    selectedFill: primary ? theme.accentFill : theme.activeFill
    hoverBorder: "transparent"

    Row {
      id: parts
      anchors.centerIn: parent
      spacing: segment.theme.px(7)

      Icon {
        visible: segment.icon !== ""
        name: segment.icon
        color: segment.ink
        size: segment.theme.px(15)
      }

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        visible: segment.icon === ""
        text: segment.text
        color: segment.ink
        font.family: segment.theme.fontFamily
        font.pixelSize: segment.theme.px(13)
        font.weight: Font.Medium
      }

      Badge {
        anchors.verticalCenter: parent.verticalCenter
        theme: segment.theme
        text: segment.count > 0 ? segment.count : ""
      }
    }
  }

  // A text field that opens on a click, with Enter and Esc as buttons while it
  // types. The owner's command opens it and sets its text; every key goes to
  // sent, so the window's one dispatcher decides what Enter and Esc do.
  component Entry: Field {
    id: entry
    readonly property alias field: typed
    property bool typing: false
    // Its text while it does not type.
    property string shown: ""
    property string doneTip: "Search"
    // The command that opens it, for its key.
    property string command: ""
    signal opened()
    signal sent(var event)
    signal emptied()

    input: typed
    icon: "search"
    onShownChanged: if (!typing) typed.text = shown
    // Still shown, it would keep the focus: a scope around it gives the keys back to it.
    onTypingChanged: if (!typing) {
      typed.text = shown
      typed.focus = false
    }
    onCleared: if (typing) sent(Commands.escape()); else emptied()

    TextInput {
      id: typed
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: ends.left
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      color: entry.theme.textPrimary
      selectionColor: entry.theme.accentWash
      selectedTextColor: entry.theme.textPrimary
      font.family: entry.theme.fontFamily
      font.pixelSize: entry.theme.px(13)
      Keys.onPressed: function(event) { entry.sent(event) }
    }

    // Over the whole frame, so a click the owner refuses takes no focus.
    MouseArea {
      parent: entry
      anchors.fill: parent
      anchors.rightMargin: typed.text === "" ? 0 : entry.theme.px(32)
      visible: !entry.typing
      cursorShape: Qt.IBeamCursor
      onClicked: entry.opened()
    }

    Row {
      id: ends
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter

      IconButton {
        theme: entry.theme
        visible: entry.typing
        width: entry.theme.px(26)
        height: width
        icon: "check"
        tip: entry.doneTip
        onClicked: entry.sent(Commands.enter())
      }

      // The clear button is there only once there is text.
      IconButton {
        theme: entry.theme
        visible: entry.typing && typed.text === ""
        width: entry.theme.px(26)
        height: width
        icon: "close"
        tip: "Cancel"
        onClicked: entry.sent(Commands.escape())
      }

      Keycap {
        theme: entry.theme
        text: !entry.typing && typed.text === "" && entry.visible ? Menus.keyOf(entry.command) : ""
      }
    }
  }

  // A source's or an extension's icon, or its initials.
  component SourceTile: Rectangle {
    id: tile
    required property Theme theme
    property var config: null
    property string url: ""
    property string name: ""
    width: theme.px(28)
    height: width
    radius: theme.px(7)
    color: icon.status === Image.Ready ? "transparent" : theme.activeFill

    Text {
      textFormat: Text.PlainText
      anchors.centerIn: parent
      visible: icon.status !== Image.Ready
      text: tile.name.split(/\s+/).slice(0, 2).map(function(w) { return w.charAt(0) }).join("").toUpperCase()
      color: tile.theme.textSecondary
      font.family: tile.theme.fontFamily
      font.pixelSize: Math.max(1, tile.width * 0.4)
      font.weight: Font.Bold
    }

    ServerImage {
      id: icon
      anchors.fill: parent
      config: tile.config
      url: tile.url
      sourceSize.width: width
      asynchronous: true
    }
  }

  // Whether the window gives a view its keys now. A click asks this first, so
  // it never acts under a text field, a confirm or the tracker question, which
  // take the keys and do not cover the view. It presses a key of the view's
  // scope and sees whether that key's command comes back; run() gives heard()
  // each command first, so the command itself does nothing.
  component KeyCheck: QtObject {
    id: check
    property string scope: ""
    // The commands the window gives the view's run().
    property var mine: /./
    property bool asking: false
    property bool answered: false
    signal key(var event)

    // A key the question, a field or the palette would take is no use: it would act there.
    function probe() {
      const list = Commands.commandsIn(scope).filter(function(c) { return c.view && check.mine.test(c.id) })
      const elsewhere = [{ view: "track-ask" }, { editing: "field" }, { palette: true }, { confirming: true }]
      for (let i = 0; i < list.length; i++) for (let j = 0; j < list[i].keys.length; j++) {
        const event = Commands.labelEvent(list[i].keys[j])
        const as = Commands.keyEvent(event.key, event.text, event.modifiers)
        if (Commands.dispatch({ view: scope }, as) === list[i].id && elsewhere.every(function(s) { return Commands.dispatch(s, as) === null })) return event
      }
      return null
    }

    function live() {
      const event = probe()
      if (!event) return false
      answered = false
      asking = true
      key(event)
      asking = false
      // Nobody set accepted: no window has the keys (a test's view on its own).
      return answered || event.accepted === undefined
    }

    function heard() {
      if (asking) answered = true
      return asking
    }
  }

  component Line: Item {
    id: row
    required property int index
    readonly property var list: ListView.view
    readonly property var panel: list.panel
    readonly property Theme theme: panel.theme
    readonly property var entry: panel.rows[index] || { label: "", mark: "", detail: "", summary: "", depth: 0, enabled: true, kind: "" }
    readonly property bool heading: entry.kind === "header"
    readonly property bool current: index === panel.cursor
    readonly property string glyph: entry.mark.charAt(1)
    // An option of an open sort: its arrow, or none.
    readonly property bool sorts: entry.kind === "sort" && entry.option >= 0
    // More than one line, or no option: the ring goes around all of it.
    readonly property bool tall: summary.visible || heading
    width: ListView.view.width
    height: line.height + (summary.visible ? summary.implicitHeight + theme.px(6) : 0)

    OptionRow {
      id: line
      x: row.theme.px(16) * row.entry.depth
      width: parent.width - x
      height: row.theme.px(row.panel.tight ? 22 : 32)
      theme: row.theme
      visible: !row.heading
      disabled: !row.entry.enabled
      mark: row.sorts || row.entry.mark.charAt(0) === "(" ? "radio" : row.entry.mark.charAt(0) === "[" ? "check" : ""
      value: row.sorts ? (row.glyph.trim() ? "on" : "off") : ({ x: "on", "+": "on", "\u2022": "on", "-": "exclude" })[row.glyph] || "off"
      text: row.entry.label
      detail: row.panel.tools.length ? "" : (row.entry.detail + (mark === "" || row.sorts ? "  " + row.entry.mark.trim() : "")).trim()
      current: row.current && !row.tall
      onClicked: row.panel.pick(row.index)
    }

    Text {
      textFormat: Text.PlainText
      anchors.verticalCenter: line.verticalCenter
      x: line.x + row.theme.px(8)
      width: line.width - row.theme.px(16)
      visible: row.heading
      elide: Text.ElideRight
      text: row.entry.label
      color: row.theme.textMuted
      font.family: row.theme.fontFamily
      font.pixelSize: row.theme.px(11)
      font.weight: Font.DemiBold
    }

    Text {
      id: summary
      textFormat: Text.PlainText
      anchors.top: line.bottom
      x: line.x + row.theme.px(line.mark === "" ? 10 : 34)
      width: row.width - x - row.theme.px(10) - (icons.visible ? icons.width : 0)
      visible: text !== ""
      wrapMode: Text.Wrap
      text: row.panel.tools.length ? row.entry.detail : row.entry.summary
      color: row.theme.textMuted
      font.family: row.theme.fontFamily
      font.pixelSize: row.theme.px(12)

      MouseArea {
        anchors.fill: parent
        onClicked: if (row.entry.enabled) row.panel.pick(row.index)
      }
    }

    Rectangle {
      anchors.fill: parent
      visible: row.current && row.tall
      color: "transparent"
      radius: row.theme.px(6)
      border.width: 2
      border.color: row.theme.accent
    }

    Row {
      id: icons
      readonly property var line: row
      anchors.right: parent.right
      anchors.rightMargin: row.theme.px(4)
      anchors.verticalCenter: parent.verticalCenter
      visible: row.panel.question === ""

      Repeater {
        model: row.panel.tools

        IconButton {
          required property var modelData
          readonly property var row: parent
          readonly property var line: row.line
          theme: line.theme
          width: theme.px(28)
          height: width
          hoverFill: theme.activeFill
          icon: modelData.icon
          tip: modelData.tip
          command: modelData.id
          onRun: function(id) { line.panel.tool(line.index, id) }
        }
      }
    }
  }

  Text {
    id: problemText
    textFormat: Text.PlainText
    width: parent.width
    visible: text !== ""
    wrapMode: Text.Wrap
    text: view.problem
    color: view.failed ? view.theme.urgent : view.theme.textSecondary
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(12)
  }

  ListView {
    id: list
    readonly property var panel: view
    anchors.top: problemText.visible ? problemText.bottom : parent.top
    anchors.topMargin: view.tight ? -view.theme.px(6) : problemText.visible ? view.theme.px(8) : 0
    anchors.bottom: foot.top
    anchors.bottomMargin: view.tight ? -view.theme.px(8) : 0
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: -view.theme.px(8)
    anchors.rightMargin: -view.theme.px(8)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: slots
    delegate: Line {}
  }

  Column {
    id: foot
    anchors.bottom: parent.bottom
    width: parent.width
    spacing: view.theme.px(8)
    topPadding: visibleChildren.length ? view.theme.px(10) : 0

    Text {
      textFormat: Text.PlainText
      width: parent.width
      visible: text !== ""
      wrapMode: Text.Wrap
      text: view.editing ? view.editLabel : view.question
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(13)
      font.weight: Font.DemiBold
    }

    Entry {
      id: edit
      width: parent.width
      visible: view.editing
      theme: view.theme
      icon: ""
      typing: view.editing
      doneTip: "Save"
      onSent: function(event) { view.key(event) }
    }

    Row {
      readonly property var panel: view
      readonly property bool early: settle.running
      visible: !view.editing && (view.question !== "" || view.actions.length > 0)
      spacing: view.theme.px(8)

      Repeater {
        model: view.question !== "" ? view.answers : view.actions

        Button {
          required property var modelData
          readonly property var row: parent
          readonly property var panel: row.panel
          theme: panel.theme
          height: theme.px(34)
          variant: modelData.primary ? "primary" : modelData.danger ? "danger" : "secondary"
          holdOff: row !== null && row.early
          icon: modelData.icon || ""
          text: modelData.text
          tip: modelData.tip || ""
          command: modelData.id
          onRun: function(id) { panel.run(id) }
        }
      }
    }
  }
}
