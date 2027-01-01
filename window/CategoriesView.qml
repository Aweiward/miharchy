pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session
import "Categories.js" as Categories

// The Library's categories screen: add, rename, reorder, delete, flag
// for auto-download, include in or exclude from updates, and keep read
// downloads. It sends the changes itself; Categories.js decides. Main.qml forwards
// every "categories." command to run() and reloads the library on
// edited, which brings the new list back in categories.
Item {
  id: view

  required property Theme theme
  property var config: null
  // Set by Main.qml: config and categories are miharchy-core's.
  property var categories: []
  property var manga: []
  // Set by Main.qml: the ids the Library hides (Library.hiddenIds()).
  property var hiddenIds: []
  property bool loading: false

  // "" | "add" | "rename": the name field that is open.
  property string editing: ""
  property string editError: ""
  property string error: ""
  property int cursorId: -1
  // The category whose delete waits for a second x.
  property int armed: -1
  property bool pending: false

  readonly property var rows: Categories.rows(categories, manga, hiddenIds)
  readonly property int cursor: Math.max(0, rows.findIndex(function(r) { return r.id === view.cursorId }))
  readonly property string hint: "j k move   J K reorder   a add   enter rename   d auto-download   u updates   p keep downloads   h hide   x delete   esc back   "

  signal key(var event)
  signal editEnded()
  signal edited()
  // The Library toggles the category's hiding and saves it.
  signal hide(int id)

  // A click moves the cursor as j and k do; a double click then sends Enter.
  function point(id, twice) {
    if (!live) return
    // A double click renames only if its first press was on this row too.
    const same = Menus.takes(presses, "row", id)
    armed = -1
    cursorId = id
    if (twice && same) key(Commands.enter())
  }

  onCursorChanged: list.positionViewAtIndex(cursor, ListView.Contain)

  // The window's command scope, and whether a field, the palette or Setup's
  // confirm has the keys. A click acts only while the keys are here, so it
  // never skips one of those, the tracker question or an overlay.
  property string keyScope: "categories"
  property bool blocked: editing !== ""
  readonly property bool live: !blocked && keyScope === "categories"
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  // The chips beside the name, or under it.
  readonly property bool wide: width >= theme.px(900)
  readonly property int rowHeight: theme.px(wide ? 56 : 96)
  readonly property string order: rows.map(function(r) { return r.id }).join()

  onVisibleChanged: armed = -1
  // A confirm does not wait behind an overlay.
  onLiveChanged: if (!live) armed = -1
  // Rows moved under the pointer on their own.
  onOrderChanged: settle.restart()

  Timer {
    id: settle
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

  // A click on a control: its command's key. rowId: the row it is on, where
  // the cursor goes first.
  function press(id, rowId) {
    if (!live || (rowId !== undefined && !Menus.EVERY[id] && settle.running) || !Menus.takes(presses, id, rowId)) return
    if (rowId !== undefined) cursorId = rowId
    const event = Commands.press(id, "categories")
    if (event) key(event)
    else run(id)
  }

  // Keep: not the key Esc, which leaves the categories.
  function keep() {
    if (live && Menus.takes(presses, "keep")) armed = -1
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  // One change at a time, each computed from the list the last reload
  // brought back.
  function mutate(payload, done) {
    if (!payload || !config || pending || loading) return
    pending = true
    error = ""
    send(payload, function(reply) {
      view.pending = false
      if (reply.state !== "ok") view.error = reply.message || Model.problem(reply, "core.json").title
      else if (done) done(reply.data)
      view.edited()
    })
  }

  function openField(kind, text) {
    editing = kind
    editError = ""
    name.field.text = text
    name.field.selectAll()
    name.field.forceActiveFocus()
  }

  function closeField() {
    editing = ""
    editError = ""
    editEnded()
  }

  function run(id) {
    var row = rows[cursor] || null
    var wasArmed = armed
    armed = -1
    switch (id) {
      case "categories.up":
      case "categories.down":
        if (rows.length) cursorId = rows[Commands.moveCursor(cursor, id === "categories.up" ? -1 : 1, rows.length)].id
        break
      case "categories.moveUp":
      case "categories.moveDown":
        if (row) cursorId = row.id
        mutate(Categories.movePayload(categories, cursor, id === "categories.moveUp" ? -1 : 1))
        break
      case "categories.add":
        openField("add", "")
        break
      case "categories.rename":
        if (row) openField("rename", row.name)
        break
      case "categories.remove":
        if (!row) break
        if (wasArmed === row.id) mutate(Categories.deletePayload(row.id))
        else armed = row.id
        break
      case "categories.autoDownload":
        if (row) mutate(Categories.includePayload(categories, row.id, "download"))
        break
      case "categories.hide":
        if (row) hide(row.id)
        break
      case "categories.keepDownloads":
        if (row) mutate(Categories.keepPayload(categories, row.id))
        break
      case "categories.update":
        if (row) mutate(Categories.includePayload(categories, row.id, "update"))
        break
      case "categories.commit":
        var checked = Categories.checkName(name.field.text, categories, editing === "rename" && row ? row.id : undefined)
        if (checked.error) {
          editError = checked.error
          break
        }
        if (editing === "add") {
          mutate(Categories.createPayload(checked.name), function(data) { view.cursorId = Categories.createdId(data) })
        } else if (row) {
          mutate(Categories.renamePayload(row.id, checked.name))
        }
        closeField()
        break
      case "categories.cancel":
        closeField()
        break
    }
  }

  component Act: Button {
    property var row
    theme: view.theme
    height: view.theme.px(32)
    onRun: function(id) { view.press(id, row) }
    onKey: view.press(command, row)
  }

  component Tool: IconButton {
    property var row
    theme: view.theme
    width: view.theme.px(30)
    height: width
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

  component Toggle: Chip {
    property var row
    theme: view.theme
    kind: "toggle"
    onRun: function(id) { view.press(id, row) }
    onKey: view.press(command, row)
  }

  Item {
    id: head
    x: view.pad
    y: view.theme.px(16)
    width: parent.width - x * 2
    height: view.theme.px(96)

    IconButton {
      id: back
      theme: view.theme
      restFill: theme.surface
      restBorder: theme.borderSubtle
      icon: "back"
      tip: "Back to the Library"
      command: "categories.back"
      onRun: function(id) { view.press(id) }
      onKey: view.press(command)
    }

    Text {
      textFormat: Text.PlainText
      anchors.left: back.right
      anchors.leftMargin: view.theme.px(12)
      anchors.verticalCenter: back.verticalCenter
      text: "Categories"
      color: view.theme.textPrimary
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(20)
      font.weight: Font.DemiBold
    }

    Act {
      anchors.right: parent.right
      anchors.verticalCenter: back.verticalCenter
      variant: "primary"
      icon: "plus"
      text: "Add category"
      command: "categories.add"
    }

    Text {
      textFormat: Text.PlainText
      y: view.theme.px(42)
      width: parent.width
      visible: view.editing !== "add"
      elide: Text.ElideRight
      text: view.pending || view.loading ? "saving" : "Default holds manga in no category"
      color: view.theme.textMuted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
    }

    Text {
      textFormat: Text.PlainText
      anchors.bottom: parent.bottom
      width: parent.width
      visible: text !== ""
      elide: Text.ElideRight
      text: view.editError || view.error
      color: view.theme.urgent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
    }
  }

  ListView {
    id: list
    anchors.top: head.bottom
    anchors.bottom: parent.bottom
    x: view.pad - view.theme.px(8)
    width: parent.width - x * 2
    clip: true
    spacing: view.theme.px(2)
    model: RowModel { items: view.rows }

    delegate: Rectangle {
      id: entry
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool asked: view.armed === modelData.id
      width: list.width
      height: view.rowHeight
      radius: view.theme.px(8)
      color: over.hovered ? view.theme.surface : "transparent"
      border.width: current ? 2 : 0
      border.color: view.editing !== "" || view.keyScope !== "categories" ? view.theme.cursorIdle : view.theme.accent

      HoverHandler { id: over }

      MouseArea {
        anchors.fill: parent
        onClicked: view.point(entry.modelData.id, false)
        onDoubleClicked: view.point(entry.modelData.id, true)
      }

      Column {
        x: view.theme.px(12)
        y: view.wide ? (entry.height - height) / 2 : view.theme.px(10)
        width: (view.wide ? chips.x : acts.x) - x - view.theme.px(12)
        visible: !(view.editing === "rename" && entry.current)
        spacing: view.theme.px(3)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: entry.modelData.name
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.DemiBold
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: entry.asked ? "x again to delete" : entry.modelData.count + " manga"
          color: entry.asked ? view.theme.urgent : view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }
      }

      // A press between the chips and buttons does nothing.
      MouseArea {
        anchors.fill: chips
        onDoubleClicked: function() {}
      }

      // Fixed widths: a chip that changes its words moves no other.
      Row {
        id: chips
        x: view.wide ? acts.x - width - view.theme.px(16) : view.theme.px(12)
        // Never under the rename field.
        visible: !(view.editing === "rename" && entry.current && view.wide && x < name.x - list.x + name.width)
        y: view.wide ? (entry.height - height) / 2 : entry.height - height - view.theme.px(8)
        spacing: view.theme.px(6)

        Toggle {
          width: view.theme.px(150)
          selected: !!entry.modelData.download && entry.modelData.download !== "UNSET"
          text: entry.modelData.download === "EXCLUDE" ? "No auto-download" : "Auto-download"
          command: "categories.autoDownload"
          row: entry.modelData.id
        }

        Toggle {
          width: view.theme.px(170)
          selected: !!entry.modelData.update && entry.modelData.update !== "UNSET"
          text: entry.modelData.update === "EXCLUDE" ? "Excluded from updates" : entry.modelData.update === "INCLUDE" ? "In updates" : "Updates"
          command: "categories.update"
          row: entry.modelData.id
        }

        Toggle {
          width: view.theme.px(140)
          selected: !!entry.modelData.keep
          text: entry.modelData.keep ? "Keeps downloads" : "Keep downloads"
          command: "categories.keepDownloads"
          row: entry.modelData.id
        }

        Toggle {
          width: view.theme.px(92)
          selected: !!entry.modelData.hidden
          text: entry.modelData.hidden ? "Hidden" : "Hide"
          command: "categories.hide"
          row: entry.modelData.id
        }
      }

      MouseArea {
        anchors.fill: acts
        onDoubleClicked: function() {}
      }

      Item {
        id: acts
        x: entry.width - width - view.theme.px(8)
        y: view.wide ? (entry.height - height) / 2 : view.theme.px(10)
        // Room for Delete and Keep on every row, so arming one moves no chip.
        width: view.theme.px(160)
        height: view.theme.px(32)

        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: !entry.asked
          spacing: view.theme.px(4)

          Arrow {
            up: true
            tip: "Move up"
            command: "categories.moveUp"
            row: entry.modelData.id
          }

          Arrow {
            tip: "Move down"
            command: "categories.moveDown"
            row: entry.modelData.id
          }

          Tool {
            icon: "notes"
            tip: "Rename"
            command: "categories.rename"
            row: entry.modelData.id
          }

          Tool {
            icon: "trash"
            tip: "Delete"
            command: "categories.remove"
            row: entry.modelData.id
          }
        }

        Row {
          anchors.right: parent.right
          visible: entry.asked
          spacing: view.theme.px(6)

          Act {
            variant: "danger"
            icon: "trash"
            text: "Delete"
            command: "categories.remove"
            row: entry.modelData.id
          }

          Act {
            text: "Keep"
            onClicked: view.keep()
          }
        }
      }
    }
  }

  // The name field: over the header for a new category, over the row's name
  // for a rename. One field, so a reload of the rows never takes its text.
  Item {
    anchors.fill: parent
    anchors.topMargin: view.editing === "add" ? 0 : list.y
    clip: true

    WidgetPanel.Entry {
      id: name
      theme: view.theme
      icon: ""
      visible: view.editing !== ""
      typing: view.editing !== ""
      doneTip: "Save"
      placeholder: "Category name"
      width: view.theme.px(view.wide ? 260 : 320)
      x: view.editing === "add" ? view.pad : view.pad - view.theme.px(8) + view.theme.px(4)
      y: view.editing === "add" ? head.y + view.theme.px(38)
        : view.cursor * (view.rowHeight + list.spacing) - (list.contentY - list.originY) + (view.wide ? (view.rowHeight - height) / 2 : view.theme.px(8))
      onSent: function(event) { view.key(event) }
    }
  }

  Text {
    textFormat: Text.PlainText
    anchors.centerIn: list
    visible: view.rows.length === 0
    text: "No categories. Press a to add one."
    color: view.theme.textMuted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(13)
  }
}
