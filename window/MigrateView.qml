pragma ComponentBehavior: Bound

import QtQuick
import "Browse.js" as Browse
import "Commands.js" as Commands
import "GlobalSearch.js" as GlobalSearch
import "Menus.js" as Menus
import "Migrate.js" as Migrate
import "Model.js" as Model
import "Session.js" as Session

// Migrate over the view that opened it: one manga from its detail (search
// every other source for its title, pick the match, confirm), or a batch:
// every library manga of one source, or the library check's selection.
// A batch searches each manga's same-named and pinned sources in order,
// or with neither the one target picked for all; then each match. It
// talks to the server itself; Migrate.js decides. Main.qml forwards every
// "migrate." command to run().
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property bool showNsfw: false
  // The library's categories, to name the ones that move.
  property var categories: []
  // Browse.pinned(): the pinned source ids, in pin order.
  property var pinned: []

  // "" (closed) | "search" | "from" | "to" | "match" | "confirm" | "busy" | "done"
  property string step: ""
  property bool batchMode: false
  // One manga: its detail's manga, and the search across the other sources.
  property var old: null
  property var search: null
  property var searchCursor: ({ row: 0, col: 0 })
  property bool editing: false
  // A batch: Migrate.librarySources() and the one chosen (null for the
  // library check's), the manga, the targets and the one chosen when no
  // manga has a source to search, and the batch.
  property var froms: []
  property var from: null
  property var manga: []
  property var tos: []
  property var to: null
  property var batch: null
  property int cursor: 0
  // Each { old: { id, title }, target: { id, title, source }, result, ok }, and
  // once read: oldNode, chapters and plan.
  property var jobs: []
  property bool deleteDownloads: true
  property bool withTracks: true
  property bool running: false
  property string busyText: ""
  // Bumped on close and on going back, so stale replies drop.
  property int seq: 0
  // The searches' requests by group index, to abort.
  property var searchXhrs: []
  property var batchXhrs: []
  // The compare panel's reads by key (Migrate.compare()); a new batch starts over.
  property var cmp: ({})

  property string keyScope: "migrate-" + step
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool open: step !== ""
  readonly property bool live: open && !blocked && keyScope === "migrate-" + step
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  readonly property var job: jobs.length ? jobs[0] : null
  readonly property int downloads: !batchMode && job && job.oldNode ? Migrate.downloaded(job.oldNode).length : 0
  readonly property var tracks: !batchMode && job && job.oldNode ? Migrate.movingTracks(job.oldNode, job.merge) : []
  readonly property bool anyFailed: (step === "search" && !!search && search.groups.some(function(g) { return ["idle", "loading", "ok", "unavailable"].indexOf(g.state) === -1 }))
    || (step === "match" && !!batch && batch.search.groups.some(function(g) { return ["idle", "loading", "ok", "unavailable"].indexOf(g.state) === -1 }))
  readonly property string hint: ({
    search: "hjkl move   enter choose   / search   r retry   esc cancel   ",
    from: "j k move   enter choose   esc cancel   ",
    to: "j k move   enter choose   esc back   ",
    match: "j k move   h l another match or skip   enter continue   r retry   esc back   ",
    confirm: "enter migrate   c copy   " + (batchMode || downloads ? "d downloads   " : "") + (batchMode || tracks.length ? "t tracks   " : "") + "esc back   ",
    busy: running ? "" : "esc close   ",
    done: "j k move   enter close   "
  })[step] || ""

  readonly property var rows: {
    if (step === "from") return froms.map(function(s) { return { id: "from:" + s.id, left: s.name, right: s.manga.length + " manga" } })
    if (step === "to") return tos.map(function(s) { return { id: "to:" + s.id, left: s.name, right: s.lang } })
    if (step === "match" && batch) return batch.manga.map(function(m, i) { return { id: "match:" + m.id, left: m.title, right: Migrate.matchStatus(view.batch, i, view.configPath) } })
    if (step === "done") return jobs.map(function(j) { return { id: "done:" + j.old.id, left: j.old.title + "   to   " + j.target.title, right: j.result } })
    return []
  }

  // The panel under the match list: the cursor's manga beside its chosen match.
  readonly property var compared: step === "match" && batch ? Migrate.compare(cmp, batch, cursor) : null

  readonly property string heading: {
    if (step === "search" && old) return "Migrate " + old.title + " from " + old.source
    if (step === "from") return "Migrate a source"
    if (step === "to") return "Move " + manga.length + " manga" + (from ? " from " + from.name : "") + " to"
    if (step === "match") return to ? "Matches on " + to.name : "Matches"
    if (step === "confirm") return "Confirm migration"
    if (step === "busy") return running ? "Migrating" : "Migration"
    if (step === "done") return "Migration complete"
    return ""
  }

  signal key(var event)
  signal editEnded()
  // The library changed.
  signal libraryChanged()
  // One manga migrated: show its target.
  signal migrated(int mangaId)

  visible: open
  color: theme.canvas

  readonly property var bodyItem: bodyLoader.item
  property var presses: Menus.presses()

  onStepChanged: if (step === "confirm") confirmSettle.restart()

  Timer {
    id: confirmSettle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  onConfigChanged: close()
  // Frees the connections a dropped search still holds.
  onSeqChanged: {
    searchXhrs.concat(batchXhrs).forEach(function(x) { x.abort() })
    searchXhrs = []
    batchXhrs = []
  }
  onCursorChanged: {
    if (bodyItem) bodyItem.revealCursor(cursor)
    loadCompare()
  }
  onBatchChanged: loadCompare()

  // Reads what the compare panel shows for the cursor's row, once each.
  // Display only: nothing here touches the batch.
  function loadCompare() {
    if (step !== "match" || !batch) return
    var s = seq
    Migrate.compareReads(cmp, batch, cursor).forEach(function(r) {
      var started = Object.assign({}, view.cmp)
      started[r.key] = null
      view.cmp = started
      send(r.payload, function(reply) {
        if (s !== view.seq) return
        var done = Object.assign({}, view.cmp)
        done[r.key] = Migrate.compareFacts(reply, r.source)
        view.cmp = done
      })
    })
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  // A running apply keeps the view open, against a view key, a launcher
  // path or a config reset alike: closing it would drop the jobs still to
  // run. finish() then shows the result.
  function close() {
    if (running) return
    if (editing) endEdit()
    seq++
    step = ""
    search = null
    batch = null
    jobs = []
  }

  function fail(reply) {
    var p = Model.problem(reply, configPath)
    busyText = p ? p.title + ". " + p.detail : reply.message
    step = "busy"
  }

  function loadSources(done) {
    var s = seq
    var cfg = config
    busyText = "Loading sources"
    step = "busy"
    send(Browse.sourcesPayload(), function(reply) {
      if (s !== view.seq) return
      var src = Browse.sources(reply, cfg, view.showNsfw, false)
      if (src.state !== "ok") view.fail(src)
      else done(src.sources)
    })
  }

  // manga: the open detail's manga. Only a library manga migrates.
  function startSingle(manga) {
    if (!config || !manga || !manga.inLibrary || running) return
    seq++
    batchMode = false
    old = manga
    jobs = []
    loadSources(function(sources) {
      view.search = GlobalSearch.search(Migrate.targets(sources, manga.sourceId, manga.sourceName), manga.title)
      view.searchCursor = { row: 0, col: 0 }
      view.step = "search"
      view.pumpSearch()
    })
  }

  // A migration whose target is already chosen: old, a library manga, to
  // manga, the open detail's (Mihon's migrate from the duplicate dialog), or
  // the library check's copy that stays.
  function startWith(old, manga) {
    if (!config || !old || !manga || running) return
    seq++
    batchMode = false
    search = null
    view.old = old
    pick({ id: manga.id, title: manga.title, source: manga.sourceName })
  }

  // target: { id, title, source } for the single migration of old.
  function pick(target) {
    jobs = [{ old: { id: old.id, title: old.title }, target: target, result: "" }]
    busyText = "Reading " + target.title
    step = "busy"
    prepare(0, function(failed) {
      if (view.step !== "busy") return
      if (failed) view.fail(failed)
      else view.step = "confirm"
    })
  }

  function startBatch() {
    if (!config || running) return
    seq++
    batchMode = true
    from = null
    jobs = []
    busyText = "Loading the library"
    step = "busy"
    var s = seq
    Migrate.libraryLoad(send, function(reply) {
      if (s !== view.seq) return
      if (reply.state !== "ok") return view.fail(reply)
      view.froms = Migrate.librarySources(reply.data)
      view.cursor = 0
      view.step = "from"
    })
  }

  // list: LibraryCheck.migrateList(). A stalled manga needs its highest
  // chapter number first.
  function startList(list) {
    if (!config || running || !list.length) return
    seq++
    batchMode = true
    from = null
    jobs = []
    var s = seq
    var go = function(withHighest) { view.loadSources(function(sources) { view.begin(withHighest, sources) }) }
    if (!list.some(function(m) { return m.stalled })) return go(list)
    busyText = "Reading the manga"
    step = "busy"
    Migrate.highestLoad(send, list.map(function(m) { return m.id }), function(reply) {
      if (s !== view.seq) return
      if (reply.state !== "ok") return view.fail(reply)
      go(Migrate.withHighest(list, reply.data))
    })
  }

  // list: the batch's manga with sourceId and sourceName. With no
  // same-named or pinned source for any, the user picks one target.
  function begin(list, sources) {
    manga = list
    to = null
    var each = Migrate.withTargets(list, sources, pinned)
    if (each) return match(each)
    tos = sources.filter(function(s) { return !list.every(function(m) { return String(m.sourceId) === s.id }) })
    cursor = 0
    step = "to"
  }

  function match(each) {
    seq++
    cmp = ({})
    batch = Migrate.batch(each)
    cursor = 0
    step = "match"
    pumpBatch()
  }

  function pumpSearch() {
    var s = seq
    var cfg = config
    GlobalSearch.due(search).forEach(function(i) {
      var payload = GlobalSearch.payload(view.search.groups[i])
      view.search = GlobalSearch.reduce(view.search, i, { type: "request", now: Date.now() })
      var attempt = view.search.groups[i].attempt
      view.searchXhrs[i] = send(payload, function(reply) {
        if (s !== view.seq) return
        view.search = GlobalSearch.reduce(view.search, i, { type: "reply", attempt: attempt, reply: reply, config: cfg })
        view.pumpSearch()
      })
    })
  }

  function pumpBatch() {
    var s = seq
    var cfg = config
    Migrate.checks(batch).forEach(function(i) {
      var payload = Migrate.checkPayload(view.batch, i)
      view.batch = Migrate.reduceBatch(view.batch, i, { type: "check", now: Date.now() })
      view.batchXhrs[i] = send(payload, function(reply) {
        if (s !== view.seq) return
        view.batch = Migrate.reduceBatch(view.batch, i, { type: "checked", reply: reply })
        view.pumpBatch()
      })
    })
    Migrate.due(batch).forEach(function(i) {
      var payload = GlobalSearch.payload(view.batch.search.groups[i])
      view.batch = Migrate.reduceBatch(view.batch, i, { type: "request", now: Date.now() })
      var attempt = view.batch.search.groups[i].attempt
      view.batchXhrs[i] = send(payload, function(reply) {
        if (s !== view.seq) return
        view.batch = Migrate.reduceBatch(view.batch, i, { type: "reply", attempt: attempt, reply: reply, config: cfg })
        view.pumpBatch()
      })
    })
  }

  // Times out before aborting: abort() answers at once with status 0,
  // which would read as a server that is down.
  function expire() {
    var now = Date.now()
    if (search) GlobalSearch.expired(search, now).forEach(function(i) {
      view.search = GlobalSearch.reduce(view.search, i, { type: "timeout" })
      view.searchXhrs[i].abort()
    })
    if (batch) Migrate.expired(batch, now).forEach(function(i) {
      view.batch = Migrate.reduceBatch(view.batch, i, { type: "timeout" })
      view.batchXhrs[i].abort()
    })
    if (search) pumpSearch()
    if (batch) pumpBatch()
  }

  function setJob(i, changes) {
    jobs = jobs.map(function(j, k) { return k === i ? Object.assign({}, j, changes) : j })
  }

  // Reads the old manga from the server's database, never its source, and
  // fetches the target with its chapters. done(failedReply or null).
  function prepare(i, done) {
    var j = jobs[i]
    Migrate.oldLoad(send, j.old.id, function(f1, oldNode) {
      if (f1) return done(f1)
      Migrate.targetLoad(view.send, j.target.id, function(f2, target) {
        if (f2) return done(f2)
        view.setJob(i, { oldNode: oldNode, chapters: target.chapters, plan: Migrate.plan(oldNode.chapters.nodes, target.chapters), merge: Migrate.mergeInto(target.manga) })
        done(null)
      })
    })
  }

  function errorText(reply) {
    var p = Model.problem(reply, configPath)
    return reply.message || (p ? p.title : reply.state)
  }

  // Runs to the end: close() waits for it, and each manga's writes are
  // already on their way.
  function apply(replace) {
    running = true
    step = "busy"
    runJob(0, replace)
  }

  function runJob(i, replace) {
    if (i >= jobs.length) return finish()
    var j = jobs[i]
    busyText = (replace ? "Migrating " : "Copying ") + (i + 1) + " of " + jobs.length + ": " + j.old.title
    var next = function(result, ok) {
      view.setJob(i, { result: result, ok: ok === true })
      view.runJob(i + 1, replace)
    }
    var write = function() {
      var p = view.jobs[i]
      var tracks = view.withTracks ? Migrate.movingTracks(p.oldNode, p.merge).length : 0
      Migrate.writeTarget(view.send, p.oldNode, p.target.id, p.plan, view.withTracks, p.merge, function(reply) {
        if (reply.state !== "ok") return next("Failed: " + view.errorText(reply))
        var done = (p.merge ? "Merged. " : replace ? "Migrated. " : "Copied. ") + Migrate.planText(p.plan, p.chapters.length) + (tracks ? " " + tracks + (tracks === 1 ? " track" : " tracks") + " along." : "")
        Migrate.writeOld(view.send, p.oldNode, replace, view.deleteDownloads, function(r) {
          if (!r || r.state === "ok") next(done, true)
          else next(done + " Failed on the old manga: " + view.errorText(r))
        })
      })
    }
    if (j.plan) return write()
    prepare(i, function(failed) {
      if (failed) next("Failed: " + view.errorText(failed))
      else write()
    })
  }

  function finish() {
    running = false
    libraryChanged()
    var j = jobs[0]
    if (!batchMode && step === "busy" && j && j.ok) {
      close()
      migrated(j.target.id)
      return
    }
    cursor = 0
    if (step === "busy") step = "done"
  }

  function endEdit() {
    editing = false
    editEnded()
  }

  // A click moves the cursor as the keys do (move() makes the change); a
  // double click then sends Enter. Not while the search field types.
  function point(move, twice, rowKey) {
    if (!live || editing) return
    const same = Menus.takes(presses, "row", rowKey)
    move()
    if (twice && same) key(Commands.enter())
  }

  function press(id, rowIndex, once) {
    if (!live || editing) return
    if (!Menus.takes(presses, id, rowIndex, once === true)) return
    if (rowIndex !== undefined) cursor = rowIndex
    const event = Commands.press(id, "migrate-" + step)
    if (event) key(event)
    else run(id)
  }

  function moveList(delta) {
    if (rows.length) cursor = Math.max(0, Math.min(rows.length - 1, cursor + delta))
  }

  function run(id) {
    switch (id) {
      case "migrate.back":
        if (step === "busy" && running) break
        if (step === "busy" && !batchMode && search) {
          step = "search"
          break
        }
        // The searches keep running under the confirm, so going back to
        // them drops nothing.
        if (step === "confirm" && (batchMode || search)) {
          step = batchMode ? "match" : "search"
          break
        }
        if (step === "match") {
          seq++
          batch = null
        }
        if (step === "match" && to) {
          step = "to"
        } else if ((step === "to" || step === "match") && from) {
          step = "from"
        } else {
          close()
        }
        cursor = 0
        break
      case "migrate.up":
      case "migrate.down":
      case "migrate.left":
      case "migrate.right":
        var dRow = id === "migrate.up" ? -1 : id === "migrate.down" ? 1 : 0
        var dCol = id === "migrate.left" ? -1 : id === "migrate.right" ? 1 : 0
        if (step === "search") searchCursor = GlobalSearch.move(search, searchCursor, dRow, dCol)
        else if (step === "match" && dCol) batch = Migrate.pick(batch, cursor, dCol)
        else moveList(dRow)
        break
      case "migrate.retry":
        if (step === "search") {
          search = GlobalSearch.retry(search)
          pumpSearch()
        } else {
          batch = Migrate.retry(batch)
          pumpBatch()
        }
        break
      case "migrate.search":
        editing = true
        if (bodyItem) {
          bodyItem.searchField.text = search.query
          bodyItem.searchField.selectAll()
          bodyItem.searchField.forceActiveFocus()
        }
        break
      case "migrate.commit":
        var q = bodyItem ? bodyItem.searchField.text.trim() : ""
        endEdit()
        if (!q) break
        seq++
        search = GlobalSearch.search(search.groups.map(function(g) { return g.source }), q)
        searchCursor = { row: 0, col: 0 }
        pumpSearch()
        break
      case "migrate.cancel":
        endEdit()
        break
      case "migrate.open":
        if (step === "search") {
          var t = GlobalSearch.current(search, searchCursor)
          if (t) pick({ id: t.id, title: t.title, source: search.groups[searchCursor.row].source.name })
        } else if (step === "from") {
          from = froms[cursor] || null
          if (!from) break
          var chosen = from
          loadSources(function(sources) {
            view.begin(chosen.manga.map(function(m) { return { id: m.id, title: m.title, sourceId: chosen.id, sourceName: chosen.sourceName } }), sources)
          })
        } else if (step === "to") {
          to = tos[cursor] || null
          if (to) match(Migrate.withTarget(manga, to))
        } else if (step === "match") {
          jobs = Migrate.jobs(batch).map(function(j) { return { old: j.old, target: j.target, result: "" } })
          if (jobs.length) step = "confirm"
        } else if (step === "confirm") {
          apply(true)
        } else if (step === "done") {
          close()
        }
        break
      case "migrate.copy":
        apply(false)
        break
      case "migrate.downloads":
        deleteDownloads = !deleteDownloads
        break
      case "migrate.tracks":
        withTracks = !withTracks
        break
    }
  }

  Timer {
    interval: 1000
    repeat: true
    running: [view.search, view.batch && view.batch.search].some(function(s) { return s && s.groups.some(function(g) { return g.state === "loading" }) })
      || !!(view.batch && view.batch.held.some(function(h) { return h && h.state === "loading" }))
    onTriggered: view.expire()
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

  // Over the whole window: clicks, right-clicks and wheel never reach beneath.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  Loader {
    id: bodyLoader
    anchors.fill: parent
    active: view.open

    sourceComponent: Item {
      id: body
      readonly property alias searchField: searchEntry.field

      function revealCursor(idx) {
        list.positionViewAtIndex(idx, ListView.Contain)
      }

      Item {
        id: head
        x: view.pad
        y: view.theme.px(16)
        width: parent.width - x * 2
        height: view.theme.px(40)

        IconButton {
          id: backIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          restFill: theme.surface
          restBorder: theme.borderSubtle
          icon: "back"
          tip: "Back"
          disabled: view.step === "busy" && view.running
          command: "migrate.back"
          tipLayer: view.tipLayer || view
          onKey: view.press("migrate.back")
          onRun: view.press("migrate.back")
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: backIcon.right
          anchors.leftMargin: view.theme.px(12)
          anchors.right: headTools.left
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: view.heading
          color: view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(18)
          font.weight: Font.DemiBold
        }

        Row {
          id: headTools
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: view.theme.px(8)

          WidgetPanel.Entry {
            id: searchEntry
            visible: view.step === "search"
            width: view.theme.px(240)
            theme: view.theme
            typing: view.editing
            shown: view.search ? view.search.query : ""
            doneTip: "Search"
            placeholder: "Search title"
            command: "migrate.search"
            tipLayer: view.tipLayer || view
            onOpened: view.press("migrate.search")
            onEmptied: {
              view.press("migrate.search")
              if (view.editing) {
                searchEntry.field.text = ""
                searchEntry.field.forceActiveFocus()
              }
            }
            onSent: function(event) { view.key(event) }
          }

          Button {
            visible: view.anyFailed
            theme: view.theme
            height: view.theme.px(32)
            icon: "reload"
            text: "Try again"
            command: "migrate.retry"
            tipLayer: view.tipLayer || view
            onKey: view.press("migrate.retry", undefined, true)
            onRun: view.press("migrate.retry", undefined, true)
          }
        }
      }

      GlobalSearchView {
        id: globalView
        anchors.top: head.bottom
        anchors.topMargin: view.theme.px(12)
        anchors.bottom: foot.top
        anchors.left: parent.left
        anchors.right: parent.right
        visible: view.step === "search"
        theme: view.theme
        config: view.config
        search: view.search
        cursor: view.searchCursor
        editing: view.editing
        configPath: view.configPath
        onKey: function(event) { view.key(event) }
        onPicked: function(row, col, twice) { view.point(function() { view.searchCursor = { row: row, col: Math.max(0, col) } }, twice, row + ":" + col) }
      }

      ListView {
        id: list
        anchors.top: head.bottom
        anchors.topMargin: view.theme.px(12)
        anchors.bottom: compare.visible ? compare.top : foot.top
        anchors.bottomMargin: view.theme.px(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: view.pad - view.theme.px(8)
        anchors.rightMargin: view.pad - view.theme.px(8)
        visible: ["from", "to", "match", "done"].indexOf(view.step) !== -1
        clip: true
        spacing: view.theme.px(2)
        model: RowModel {
          items: view.rows
          key: function(r) { return r.id }
        }

        delegate: Rectangle {
          id: row
          required property var modelData
          required property int index
          readonly property bool current: index === view.cursor
          readonly property bool matchStep: view.step === "match"
          width: list.width
          height: view.theme.px(42)
          radius: view.theme.px(8)
          color: over.hovered ? view.theme.surface : "transparent"
          border.width: current ? 2 : 0
          border.color: view.live ? view.theme.accent : view.theme.cursorIdle

          HoverHandler { id: over }

          MouseArea {
            anchors.fill: parent
            onClicked: view.point(function() { view.cursor = row.index }, false, row.index)
            onDoubleClicked: view.point(function() { view.cursor = row.index }, true, row.index)
          }

          Text {
            id: left
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.leftMargin: view.theme.px(12)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width * 0.48)
            elide: Text.ElideRight
            text: row.modelData && row.modelData.left ? row.modelData.left : ""
            color: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
            font.weight: Font.Medium
          }

          MouseArea {
            anchors.fill: matchNav
            visible: row.matchStep
            onDoubleClicked: function() {}
          }

          Row {
            id: matchNav
            anchors.right: parent.right
            anchors.rightMargin: view.theme.px(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.theme.px(6)

            IconButton {
              visible: row.matchStep
              theme: view.theme
              width: view.theme.px(28)
              height: width
              hoverFill: view.theme.activeFill
              icon: "back"
              tip: "Previous match"
              command: "migrate.left"
              tipLayer: view.tipLayer || view
              onKey: view.press("migrate.left", row.index)
              onRun: view.press("migrate.left", row.index)
            }

            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              width: Math.min(implicitWidth, row.width * 0.42 - (row.matchStep ? view.theme.px(72) : 0))
              horizontalAlignment: Text.AlignRight
              elide: Text.ElideRight
              text: row.modelData && row.modelData.right ? row.modelData.right : ""
              color: row.modelData && row.modelData.right && /Failed|^skip|^No manga|^No source|needs|error|not running|rejected/.test(row.modelData.right) ? view.theme.urgent : view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }

            IconButton {
              visible: row.matchStep
              theme: view.theme
              width: view.theme.px(28)
              height: width
              hoverFill: view.theme.activeFill
              tip: "Next match"
              command: "migrate.right"
              tipLayer: view.tipLayer || view
              onKey: view.press("migrate.right", row.index)
              onRun: view.press("migrate.right", row.index)

              Icon {
                anchors.centerIn: parent
                name: "back"
                rotation: 180
                color: parent.ink
                size: view.theme.px(16)
              }
            }
          }
        }
      }

      // Two-column compare card under the match list.
      Rectangle {
        id: compare
        anchors.bottom: foot.top
        anchors.bottomMargin: view.theme.px(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: view.pad
        anchors.rightMargin: view.pad
        height: visible ? compareCol.implicitHeight + view.theme.px(24) : 0
        visible: view.compared !== null
        radius: view.theme.px(12)
        color: view.theme.surface
        border.width: 1
        border.color: view.theme.borderSubtle

        Column {
          id: compareCol
          x: view.theme.px(16)
          y: view.theme.px(12)
          width: parent.width - view.theme.px(32)
          spacing: view.theme.px(6)

          Row {
            width: parent.width
            spacing: view.theme.px(12)
            visible: !!view.compared && view.compared.state === "ok"

            Item { width: view.theme.px(130); height: 1 }

            Text {
              textFormat: Text.PlainText
              width: (parent.width - view.theme.px(154)) / 2
              text: "Current entry"
              color: view.theme.textMuted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(11)
              font.weight: Font.DemiBold
              font.capitalization: Font.AllUppercase
              font.letterSpacing: 0.6
            }

            Text {
              textFormat: Text.PlainText
              width: (parent.width - view.theme.px(154)) / 2
              text: "Chosen match"
              color: view.theme.textMuted
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(11)
              font.weight: Font.DemiBold
              font.capitalization: Font.AllUppercase
              font.letterSpacing: 0.6
            }
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: !!view.compared && view.compared.state !== "ok"
            elide: Text.ElideRight
            text: !view.compared ? "" : view.compared.state === "loading" ? "Reading the match to compare" : "The comparison could not be read. Choosing and skipping still work."
            color: view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
          }

          Repeater {
            model: view.compared ? view.compared.rows : []

            Row {
              id: line
              required property var modelData
              width: compareCol.width
              spacing: view.theme.px(12)

              Text {
                textFormat: Text.PlainText
                width: view.theme.px(130)
                elide: Text.ElideRight
                text: line.modelData.label
                color: view.theme.textMuted
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(12)
                font.weight: Font.Medium
              }

              Text {
                textFormat: Text.PlainText
                width: (line.width - view.theme.px(154)) / 2
                elide: Text.ElideRight
                text: line.modelData.cur
                color: view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
              }

              Text {
                textFormat: Text.PlainText
                width: (line.width - view.theme.px(154)) / 2
                elide: Text.ElideRight
                text: line.modelData.next
                color: view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: !!view.compared && view.compared.state === "ok" && (view.compared.downgrade || view.compared.unknown)
            width: parent.width
            wrapMode: Text.Wrap
            text: !view.compared ? "" : view.compared.downgrade ? "Fewer chapters than the current entry: " + view.compared.drop + " fewer." : "A chapter count is unknown, so the two cannot be compared."
            color: !view.compared || !view.compared.downgrade ? view.theme.textSecondary : view.theme.urgent
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
            font.weight: Font.Medium
          }
        }
      }

      // Confirm and busy cards.
      Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - view.pad * 2, view.theme.px(580))
        height: confirmCol.implicitHeight + view.theme.px(32)
        visible: view.step === "confirm" || view.step === "busy"
        radius: view.theme.px(12)
        color: view.theme.surface
        border.width: 1
        border.color: view.theme.borderSubtle

        Column {
          id: confirmCol
          x: view.theme.px(20)
          y: view.theme.px(16)
          width: parent.width - view.theme.px(40)
          spacing: view.theme.px(10)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            text: view.step === "busy" ? view.busyText
              : view.batchMode && view.batch ? "Migrate " + view.jobs.length + " of " + view.batch.manga.length + " manga" + (view.from ? " from " + view.from.name : "") + (view.to ? " to " + view.to.name : " to their matches") + "."
              : !view.batchMode && view.job && view.old ? (view.job.merge ? "Merge " : "Migrate ") + view.old.title + " from " + view.old.source + (view.job.merge ? " into " : " to ") + view.job.target.title + " on " + view.job.target.source + "."
              : ""
            color: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(15)
            font.weight: Font.DemiBold
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            visible: view.step === "confirm" && text !== ""
            text: !view.job ? "" : view.batchMode ? "Each keeps its read chapters, bookmarks and categories, matched by chapter number."
              : Migrate.planText(view.job.plan, view.job.chapters.length)
            color: view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            visible: view.step === "confirm" && !view.batchMode && !!view.job
            text: {
              if (!view.job || !view.job.oldNode) return ""
              var names = view.categories.filter(function(c) { return view.job.oldNode.categories.nodes.some(function(n) { return n.id === c.id }) }).map(function(c) { return c.name })
              return view.job.merge ? "Keeps its own categories and adds: " + (names.join(", ") || "none") : "Categories: " + (names.join(", ") || "Default")
            }
            color: view.theme.textSecondary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          Column {
            width: parent.width
            visible: view.step === "confirm"
            spacing: view.theme.px(4)

            OptionRow {
              width: parent.width
              visible: view.batchMode || view.downloads > 0
              theme: view.theme
              mark: "check"
              value: view.deleteDownloads ? "on" : "off"
              text: view.batchMode ? "Delete the old manga's downloads" : "Delete its " + view.downloads + " downloaded chapters"
              command: "migrate.downloads"
              tipLayer: view.tipLayer || view
              onKey: view.press("migrate.downloads")
              onRun: view.press("migrate.downloads")
            }

            OptionRow {
              width: parent.width
              visible: view.batchMode || view.tracks.length > 0
              theme: view.theme
              mark: "check"
              value: view.withTracks ? "on" : "off"
              text: view.batchMode ? "Take the old manga's tracks along" : "Take its tracks along (" + view.tracks.map(function(t) { return t.tracker }).join(", ") + ")"
              command: "migrate.tracks"
              tipLayer: view.tipLayer || view
              onKey: view.press("migrate.tracks")
              onRun: view.press("migrate.tracks")
            }
          }

          Column {
            visible: view.step === "confirm"
            width: parent.width
            spacing: view.theme.px(2)

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.Wrap
              text: "Migrate: the old manga leaves the library."
              color: view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.Wrap
              text: "Copy: the old manga stays in the library."
              color: view.theme.textSecondary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
            }
          }

          Row {
            visible: view.step === "confirm"
            anchors.right: parent.right
            spacing: view.theme.px(8)

            Button {
              theme: view.theme
              height: view.theme.px(34)
              text: "Back"
              command: "migrate.back"
              tipLayer: view.tipLayer || view
              onKey: view.press("migrate.back")
              onRun: view.press("migrate.back")
            }

            Button {
              theme: view.theme
              height: view.theme.px(34)
              holdOff: confirmSettle.running
              text: "Copy"
              command: "migrate.copy"
              tipLayer: view.tipLayer || view
              onKey: view.press("migrate.copy", undefined, true)
              onRun: view.press("migrate.copy", undefined, true)
            }

            Button {
              theme: view.theme
              height: view.theme.px(34)
              variant: "primary"
              holdOff: confirmSettle.running
              text: "Migrate"
              command: "migrate.open"
              tipLayer: view.tipLayer || view
              onKey: view.press("migrate.open", undefined, true)
              onRun: view.press("migrate.open", undefined, true)
            }
          }
        }
      }

      // Bottom bar: Back and Continue / Choose / Close.
      Item {
        id: foot
        anchors.bottom: parent.bottom
        anchors.bottomMargin: view.theme.px(14)
        x: view.pad
        width: parent.width - x * 2
        height: visible ? view.theme.px(36) : 0
        visible: view.step !== "confirm" && !(view.step === "busy" && view.running)

        Button {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          visible: view.step !== "done"
          theme: view.theme
          height: view.theme.px(34)
          text: view.step === "search" || view.step === "from" ? "Cancel" : view.step === "busy" ? "Close" : "Back"
          command: "migrate.back"
          tipLayer: view.tipLayer || view
          onKey: view.press("migrate.back")
          onRun: view.press("migrate.back")
        }

        Button {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: view.step !== "busy"
          theme: view.theme
          height: view.theme.px(34)
          variant: "primary"
          disabled: view.step === "search" ? (!view.search || !GlobalSearch.current(view.search, view.searchCursor))
            : view.step === "match" ? (!view.batch || !Migrate.jobs(view.batch).length)
            : (view.step === "from" || view.step === "to") ? !view.rows.length
            : false
          text: view.step === "done" ? "Close" : view.step === "search" ? "Choose" : "Continue"
          command: "migrate.open"
          tipLayer: view.tipLayer || view
          onKey: view.press("migrate.open", undefined, true)
          onRun: view.press("migrate.open", undefined, true)
        }
      }
    }
  }
}
