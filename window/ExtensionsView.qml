pragma ComponentBehavior: Bound

import QtQuick
import "Commands.js" as Commands
import "Model.js" as Model
import "Session.js" as Session
import "Extensions.js" as Extensions

// The Browse view's extension list and extension repos. It talks to the
// server itself; Extensions.js decides. Main.qml forwards every
// "extensions.*" command to run(), and its edit field sends every key to
// `key` first, so the window's one dispatcher decides what Esc and Enter do.
Item {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property bool active: false
  property bool showNsfw: false

  property var ext: Extensions.initial()
  property string query: ""
  property bool allLanguages: false
  // "" | "filter" | "repo": the edit field that is open.
  property string editing: ""
  property string editError: ""
  property string cursorKey: ""
  // The row whose remove waits for a second x.
  property string armed: ""
  // Only the latest load request may advance the load.
  property int loadSeq: 0
  // An installed extension's details (Extensions.details) over the list,
  // or null.
  property var details: null

  readonly property var rows: Extensions.rows(ext, { query: query, allLanguages: allLanguages, showNsfw: showNsfw })
  readonly property int cursor: Math.max(0, rows.findIndex(function(r) { return r.key === view.cursorKey }))
  readonly property var problem: Model.problem(ext, configPath)
  readonly property var detailsExtension: details ? Extensions.find(ext, details.pkgName) : null
  readonly property int updates: ext.extensions.filter(function(e) { return e.installed && e.hasUpdate }).length
  readonly property bool updatable: updates > 0
  // How many rows each group has, for its heading.
  readonly property var counts: {
    const n = {}
    rows.forEach(function(r) { n[r.group] = (n[r.group] || 0) + 1 })
    return n
  }
  // What BrowseView's header takes at the top.
  readonly property real headHeight: theme.px(62)
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  readonly property string hint: !details ? "j k move   enter install/details   u update   " + (updatable ? "U update all   " : "") + "x remove   a add repo   / filter   l languages   "
    : "j k move   enter settings   " + (detailsExtension && detailsExtension.hasUpdate ? "u update   " : "") + "x uninstall   esc back   "

  // The window sets event.accepted.
  signal key(var event)
  signal editEnded()
  // Enter on a source in the details: BrowseView's settings panel opens.
  signal openSettings(var source)

  readonly property string scope: details ? "extension" : "extensions"
  // The window's command scope, and whether a field, the palette or Setup's
  // confirm has the keys. A click acts only while the keys are here, so it
  // never skips one of those, the tracker question or an overlay.
  property string keyScope: scope
  property bool blocked: editing !== ""
  readonly property bool live: !blocked && keyScope === scope

  // A click on a control: its command's key, or the command. rowKey: the row
  // it is on, where the cursor goes first.
  function press(id, rowKey) {
    if (!live) return
    if (rowKey) cursorKey = rowKey
    const event = Commands.press(id, scope)
    if (event) key(event)
    else run(id)
  }

  // Any key but x keeps what x asked to remove, and so does a click elsewhere.
  function keep() {
    if (live) armed = ""
  }

  // The confirm, or the details, appear under the pointer that asked for them:
  // the second press of a double click must not act there.
  onArmedChanged: if (armed !== "") settle.restart()
  Timer {
    id: settle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  // A click moves the cursor as j and k do; a double click then sends Enter.
  function pointSource(index, twice) {
    if (!live) return
    armed = ""
    details = Extensions.reduceDetails(details, { type: "move", delta: index - details.cursor })
    if (twice) key(Commands.enter())
  }

  function point(rowKey, twice) {
    if (!live) return
    armed = ""
    cursorKey = rowKey
    if (twice) key(Commands.enter())
  }

  onActiveChanged: {
    armed = ""
    if (active && ext.state === "idle") load()
  }
  onConfigChanged: {
    if (editing) closeField()
    loadSeq++
    closeDetails()
    ext = config ? Extensions.initial() : Extensions.reduce(Extensions.initial(), { type: "config-missing" })
    if (active) load()
  }
  onCursorChanged: list.positionViewAtIndex(cursor, ListView.Contain)

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  function load() {
    // Without core.json nothing else says so.
    if (!config) {
      ext = Extensions.reduce(Extensions.initial(), { type: "config-missing" })
      return
    }
    ext = Extensions.reduce(ext, { type: "load" })
    advance()
  }

  function advance() {
    var payload = Extensions.next(ext)
    if (!payload) return
    var seq = ++loadSeq
    var cfg = config
    send(payload, function(reply) {
      if (seq !== view.loadSeq) return
      view.ext = Extensions.reduce(view.ext, { type: "reply", reply: reply, config: cfg })
      view.advance()
    })
  }

  function showDetails(pkgName) {
    details = Extensions.details(pkgName, ext)
    settle.restart()
  }

  function closeDetails() {
    details = null
  }

  function act(a) {
    var cfg = config
    if (a.removeRepo) {
      send(Extensions.removeRepoPayload(a.removeRepo), function(reply) {
        view.ext = Extensions.reduce(view.ext, { type: "repo-reply", reply: reply, removed: a.removeRepo })
      })
      return
    }
    ext = Extensions.reduce(ext, { type: "action", pkgName: a.pkgName, action: a.action })
    send(Extensions.actionPayload(a.pkgName, a.action), function(reply) {
      view.ext = Extensions.reduce(view.ext, { type: "action-reply", pkgName: a.pkgName, reply: reply, config: cfg })
      // An uninstall from the details ends them.
      var left = Extensions.find(view.ext, a.pkgName)
      if (view.details && view.details.pkgName === a.pkgName && (!left || !left.installed)) view.closeDetails()
    })
  }

  function openField(kind, text) {
    const field = kind === "repo" ? repo.field : filter.field
    editing = kind
    editError = ""
    field.text = text
    field.selectAll()
    field.forceActiveFocus()
  }

  function closeField() {
    editing = ""
    editError = ""
    editEnded()
  }

  function run(id) {
    var row = rows[cursor] || null
    var wasArmed = armed
    armed = ""
    switch (id) {
      case "extensions.up":
      case "extensions.down":
        if (rows.length) cursorKey = rows[Commands.moveCursor(cursor, id === "extensions.up" ? -1 : 1, rows.length)].key
        break
      case "extensions.activate":
      case "extensions.update":
        var a = Extensions.actionFor(ext, row, id)
        if (!a || !config) break
        if (a.details) showDetails(a.details)
        else act(a)
        break
      case "extensions.updateAll":
        var all = Extensions.updateAll(ext)
        if (!all || !config) break
        var cfg = config
        ext = Extensions.reduce(ext, { type: "update-all", pkgNames: all.pkgNames })
        send(all.payload, function(reply) {
          view.ext = Extensions.reduce(view.ext, { type: "update-all-reply", pkgNames: all.pkgNames, reply: reply, config: cfg })
        })
        break
      case "extension.up":
      case "extension.down":
        details = Extensions.reduceDetails(details, { type: "move", delta: id === "extension.up" ? -1 : 1 })
        break
      case "extension.back":
        closeDetails()
        break
      case "extension.settings":
      case "extension.update":
      case "extension.uninstall":
        var da = Extensions.detailsAction(ext, details, id)
        if (!da || !config) break
        if (da.settings) openSettings(da.settings)
        else if (id !== "extension.uninstall" || wasArmed === details.pkgName) act(da)
        else armed = details.pkgName
        break
      case "extensions.remove":
        var r = Extensions.actionFor(ext, row, id)
        if (!r || !config) break
        if (wasArmed === row.key) act(r)
        else armed = row.key
        break
      case "extensions.addRepo":
        openField("repo", "")
        break
      case "extensions.filter":
        openField("filter", query)
        break
      case "extensions.languages":
        allLanguages = !allLanguages
        break
      case "extensions.refresh":
        load()
        break
      case "extensions.commit":
        if (editing === "repo") {
          var p = Extensions.parseRepoUrl(repo.field.text)
          if (p.error) {
            editError = p.error
            break
          }
          send(Extensions.addRepoPayload(p.url), function(reply) {
            view.ext = Extensions.reduce(view.ext, { type: "repo-reply", reply: reply })
            view.advance()
          })
        }
        closeField()
        break
      case "extensions.cancel":
        if (editing === "filter") query = ""
        closeField()
        break
    }
  }

  component Act: Button {
    theme: view.theme
    height: view.theme.px(32)
    onRun: function(id) { view.press(id, "") }
  }

  component Caption: Text {
    textFormat: Text.PlainText
    color: view.theme.textMuted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(11)
    font.weight: Font.DemiBold
    font.capitalization: Font.AllUppercase
    font.letterSpacing: 0.6
  }

  // The two answers to x, in place of a row's or the details' buttons.
  component Confirm: Row {
    id: confirm
    property string id_: ""
    property bool repo: false
    spacing: view.theme.px(6)

    Act {
      variant: "danger"
      holdOff: settle.running
      icon: "trash"
      text: confirm.repo ? "Remove" : "Uninstall"
      command: confirm.id_
    }

    Act {
      holdOff: settle.running
      text: "Keep"
      onClicked: view.keep()
    }
  }

  Item {
    id: head
    visible: !view.details
    x: view.pad
    y: view.headHeight + view.theme.px(16)
    width: parent.width - x * 2
    height: bar.height + below.height

    Item {
      id: bar
      width: parent.width
      height: view.theme.px(34)

      WidgetPanel.Entry {
        id: filter
        theme: view.theme
        width: Math.max(view.theme.px(120), Math.min(view.theme.px(260), parent.width - every.width - tools.width - view.theme.px(20)))
        placeholder: "Filter extensions"
        doneTip: "Keep the filter"
        command: "extensions.filter"
        typing: view.editing === "filter"
        disabled: view.editing === "repo"
        shown: view.query
        onOpened: view.press("extensions.filter", "")
        onSent: function(event) { view.key(event) }
        // As / and then Esc.
        onEmptied: {
          view.press("extensions.filter", "")
          if (view.editing) view.key(Commands.escape())
        }
      }

      Connections {
        target: filter.field
        function onTextChanged() { if (view.editing === "filter") view.query = filter.field.text }
      }

      Chip {
        id: every
        theme: view.theme
        anchors.left: filter.right
        anchors.leftMargin: view.theme.px(8)
        anchors.verticalCenter: parent.verticalCenter
        text: "Every language"
        selected: view.allLanguages
        tip: view.allLanguages ? "Show English only" : "Show every language"
        command: "extensions.languages"
        onRun: function(id) { view.press(id, "") }
      }

      Row {
        id: tools
        anchors.right: parent.right
        spacing: view.theme.px(6)
        readonly property bool compact: view.width < view.theme.px(720)

        Act {
          height: view.theme.px(34)
          width: text === "" ? height : implicitWidth
          icon: "plus"
          text: tools.compact ? "" : "Add repo"
          tip: "Add an extension repo by its URL"
          command: "extensions.addRepo"
        }

        IconButton {
          theme: view.theme
          restFill: theme.surface
          restBorder: theme.borderSubtle
          icon: "reload"
          tip: "Refresh the extensions"
          command: "extensions.refresh"
          onRun: function(id) { view.press(id, "") }
        }

        Act {
          visible: view.updatable
          variant: "primary"
          height: view.theme.px(34)
          text: (tools.compact ? "Update " : "Update all ") + view.updates
          tip: "Update every extension"
          command: "extensions.updateAll"
        }
      }
    }

    Column {
      id: below
      anchors.top: bar.bottom
      width: parent.width
      topPadding: visibleChildren.length ? view.theme.px(12) : 0
      spacing: view.theme.px(6)

      WidgetPanel.Entry {
        id: repo
        theme: view.theme
        width: Math.min(parent.width, view.theme.px(560))
        visible: view.editing === "repo"
        icon: "link"
        placeholder: "https://…/index.min.json"
        doneTip: "Add the repo"
        typing: view.editing === "repo"
        onSent: function(event) { view.key(event) }
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        text: view.editError || view.ext.repoError
        color: view.theme.urgent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(12)
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        text: view.problem ? view.problem.title + ". " + view.problem.detail : view.ext.state === "loading" && view.rows.length ? "Refreshing" : ""
        color: view.problem ? view.theme.urgent : view.theme.textMuted
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(12)
      }
    }
  }

  ListView {
    id: list
    visible: !view.details
    anchors.top: head.bottom
    anchors.topMargin: view.theme.px(4)
    anchors.bottom: parent.bottom
    x: view.pad - view.theme.px(8)
    width: parent.width - x * 2
    clip: true
    model: view.rows

    delegate: Column {
      id: entry
      required property var modelData
      required property int index
      readonly property string group: modelData.group
      readonly property bool current: index === view.cursor
      readonly property bool firstOfGroup: index === 0 || view.rows[index - 1].group !== group
      readonly property bool repo: modelData.kind === "repo"
      readonly property bool asked: view.armed === modelData.key
      readonly property string status: Extensions.status(view.ext, modelData)
      width: list.width

      Caption {
        visible: entry.firstOfGroup
        x: view.theme.px(8)
        height: view.theme.px(entry.index === 0 ? 26 : 38)
        verticalAlignment: Text.AlignBottom
        bottomPadding: view.theme.px(6)
        text: entry.group + " · " + (view.counts[entry.group] || 0)
      }

      Rectangle {
        width: parent.width
        height: view.theme.px(48)
        radius: view.theme.px(8)
        color: over.hovered ? view.theme.surface : "transparent"
        border.width: entry.current ? 2 : 0
        border.color: view.editing ? view.theme.cursorIdle : view.theme.accent

        HoverHandler { id: over }

        MouseArea {
          anchors.fill: parent
          onClicked: view.point(entry.modelData.key, false)
          onDoubleClicked: view.point(entry.modelData.key, true)
        }

        WidgetPanel.SourceTile {
          id: icon
          x: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          config: view.config
          visible: !entry.repo
          width: entry.repo ? 0 : view.theme.px(28)
          url: entry.modelData.icon
          name: entry.modelData.title
        }

        Text {
          id: name
          textFormat: Text.PlainText
          anchors.left: icon.right
          anchors.leftMargin: view.theme.px(entry.repo ? 0 : 12)
          y: view.theme.px(6)
          width: Math.min(implicitWidth, parent.width * 0.5)
          elide: Text.ElideRight
          text: entry.modelData.title
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.DemiBold
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: name.right
          anchors.leftMargin: view.theme.px(8)
          anchors.baseline: name.baseline
          text: entry.modelData.marker
          color: entry.modelData.marker === "18+" ? view.theme.urgent : view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(11)
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: name.left
          anchors.right: entry.asked ? confirm.left : acts.left
          anchors.rightMargin: view.theme.px(12)
          y: view.theme.px(25)
          elide: Text.ElideRight
          text: entry.status || entry.modelData.detail
          color: entry.status && entry.status === view.ext.errors[entry.modelData.key] ? view.theme.urgent : view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }

        // A press between the buttons, or one that comes too soon, does nothing; a
        // double click on one is no double click on the row. The handler stops it.
        MouseArea {
          anchors.fill: entry.asked ? confirm : acts
          onDoubleClicked: function() {}
        }

        Row {
          id: acts
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          visible: !entry.asked
          spacing: view.theme.px(6)

          IconButton {
            anchors.verticalCenter: parent.verticalCenter
            theme: view.theme
            width: view.theme.px(30)
            height: width
            visible: (over.hovered || entry.current) && entry.group !== "Available"
            icon: "trash"
            tip: entry.repo ? "Remove the repo" : "Uninstall"
            command: "extensions.remove"
            onRun: function(id) { view.press(id, entry.modelData.key) }
          }

          // No Act: its own onRun would run too, on the cursor's row.
          Button {
            theme: view.theme
            height: view.theme.px(32)
            visible: !entry.repo
            disabled: !!view.ext.busy[entry.modelData.key]
            variant: entry.group === "Updates" ? "primary" : "secondary"
            text: entry.group === "Updates" ? "Update" : entry.group === "Installed" ? "Details" : "Install"
            command: entry.group === "Updates" ? "extensions.update" : "extensions.activate"
            onRun: function(id) { view.press(id, entry.modelData.key) }
          }
        }

        Confirm {
          id: confirm
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          visible: entry.asked
          repo: entry.repo
          id_: "extensions.remove"
        }
      }
    }
  }

  Text {
    textFormat: Text.PlainText
    anchors.centerIn: list
    visible: !view.details && view.rows.length === 0 && view.problem === null
    text: view.ext.state === "loading" || view.ext.state === "idle" ? "Loading extensions"
      : view.ext.repos.length ? "No extension matches" : "No extension repo. Press a to add one by URL."
    color: view.theme.textMuted
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(13)
  }

  // Mihon's extension details: what the extension is, then its sources.
  Item {
    x: view.pad
    y: view.headHeight + view.theme.px(16)
    width: parent.width - x * 2
    height: parent.height - y
    visible: view.details !== null

    Row {
      id: detailsHead
      width: parent.width
      spacing: view.theme.px(12)

      IconButton {
        theme: view.theme
        restFill: theme.surface
        restBorder: theme.borderSubtle
        icon: "back"
        tip: "Back to the extensions"
        command: "extension.back"
        onRun: function(id) { view.press(id, "") }
      }

      WidgetPanel.SourceTile {
        id: tile
        theme: view.theme
        config: view.config
        width: view.theme.px(48)
        url: view.detailsExtension ? view.detailsExtension.icon : ""
        name: view.detailsExtension ? view.detailsExtension.name : ""
      }

      Column {
        width: parent.width - x
        spacing: view.theme.px(3)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: view.detailsExtension ? view.detailsExtension.name : ""
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(20)
          font.weight: Font.DemiBold
        }

        Repeater {
          model: view.details ? Extensions.detailsHeader(view.ext, view.details) : []

          Text {
            textFormat: Text.PlainText
            required property var modelData
            width: parent ? parent.width : 0
            elide: Text.ElideRight
            text: modelData
            color: view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }
        }

        Text {
          textFormat: Text.PlainText
          readonly property bool failed: view.details !== null && (["ok", "loading"].indexOf(view.details.state) === -1 || text === view.ext.errors[view.details.pkgName])
          width: parent.width
          visible: text !== ""
          wrapMode: Text.Wrap
          text: !view.details ? ""
            : view.details.state === "loading" ? "Loading sources"
            : view.details.state !== "ok" ? view.details.message || view.details.state
            : Extensions.status(view.ext, { kind: "extension", key: view.details.pkgName })
          color: failed ? view.theme.urgent : view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }

        Item {
          id: does
          readonly property bool asked: view.details !== null && view.armed === view.details.pkgName
          readonly property bool busy: view.details !== null && !!view.ext.busy[view.details.pkgName]
          width: parent.width
          height: view.theme.px(42)

          Row {
            y: view.theme.px(8)
            visible: !does.asked
            spacing: view.theme.px(6)

            Act {
              visible: view.detailsExtension !== null && view.detailsExtension.hasUpdate
              disabled: does.busy
              variant: "primary"
              text: "Update"
              command: "extension.update"
            }

            Act {
              disabled: does.busy
              variant: "danger"
              icon: "trash"
              text: "Uninstall"
              command: "extension.uninstall"
            }
          }

          Confirm {
            y: view.theme.px(8)
            visible: does.asked
            id_: "extension.uninstall"
          }
        }
      }
    }

    Caption {
      id: sourcesTitle
      anchors.top: detailsHead.bottom
      anchors.topMargin: view.theme.px(20)
      text: view.details && view.details.state === "ok" ? (view.details.sources.length === 1 ? "1 source" : view.details.sources.length + " sources") : "Sources"
    }

    ListView {
      id: sourceList
      anchors.top: sourcesTitle.bottom
      anchors.topMargin: view.theme.px(6)
      anchors.bottom: parent.bottom
      x: -view.theme.px(8)
      width: parent.width - x * 2
      clip: true
      model: view.details ? view.details.sources : []
      currentIndex: view.details ? view.details.cursor : -1
      onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

      delegate: Rectangle {
        id: source
        required property var modelData
        required property int index
        readonly property bool current: view.details !== null && index === view.details.cursor
        width: sourceList.width
        height: view.theme.px(44)
        radius: view.theme.px(8)
        color: on.hovered ? view.theme.surface : "transparent"
        border.width: current ? 2 : 0
        border.color: view.theme.accent

        HoverHandler { id: on }

        MouseArea {
          anchors.fill: parent
          onClicked: view.pointSource(source.index, false)
          onDoubleClicked: view.pointSource(source.index, true)
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.leftMargin: view.theme.px(8)
          anchors.right: lang.left
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: source.modelData.name
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.Medium
        }

        Text {
          id: lang
          textFormat: Text.PlainText
          anchors.right: gear.left
          anchors.rightMargin: view.theme.px(8)
          anchors.verticalCenter: parent.verticalCenter
          text: source.modelData.lang.toUpperCase()
          color: view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(12)
        }

        MouseArea {
          anchors.fill: gear
          visible: gear.visible
          onDoubleClicked: function() {}
        }

        IconButton {
          id: gear
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(6)
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          width: view.theme.px(30)
          height: width
          visible: source.modelData.configurable
          icon: "settings"
          tip: "Source settings"
          command: "extension.settings"
          onRun: function(id) {
            view.pointSource(source.index, false)
            view.press(id, "")
          }
        }
      }
    }

    // The second press of a double click on Details, which has just opened this.
    MouseArea {
      anchors.fill: parent
      visible: settle.running
    }
  }
}
