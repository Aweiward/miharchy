pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "Browse.js" as Browse
import "Commands.js" as Commands
import "GlobalSearch.js" as GlobalSearch
import "Library.js" as Library
import "Menus.js" as Menus
import "Migrate.js" as Migrate
import "Model.js" as Model
import "Session.js" as Session
import "Updates.js" as Updates

// Migrate over the view that opened it, as Mihon's two flows: one manga (the
// target sources, a search, the options), or many (a source and its manga, or
// a selection, then the target sources, the options, the matches to review,
// the outcome). Migrate.js decides; core's manga.migrate writes. Its steps
// are drawn by MigrateLists, GlobalSearchView, MigrateReview and, over them,
// MigratePanel. Main.qml forwards every "migrate." command to run().
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property bool showNsfw: false
  // The library's manga and categories, as Model.fromResponse gives them.
  property var library: []
  // The reply that names the sources that are gone.
  property var names: null
  // Whether that reply came, also when it failed.
  property bool namesReady: false
  readonly property var entries: names && open ? Migrate.withNames(library, names) : library
  property var categories: []
  // BrowseView's prefs: the pinned sources, the languages, the hidden sources.
  property var browsePrefs: ({ pinnedSources: "[]", enabledLanguages: "[]", disabledSources: "[]" })

  // "" (closed) | "from" | "select" | "targets" | "search" | "browse" | "match" | "done",
  // or a panel over one: "options" | "bulk" | "stop" | "confirm" | "busy" | "inspect"
  property string step: ""
  // The step a panel lies over; "" when Migrate opened with the panel.
  property string under: ""
  readonly property bool panel: isPanel(step)
  readonly property string screen: panel ? under : step
  // The cursor and the filter of each step, so going back finds them again.
  property var cursors: ({})
  property var queries: ({})
  readonly property int cursor: cursors[step] || 0
  readonly property int listCursor: cursors[screen] || 0
  readonly property string query: queries[screen] || ""
  property bool editing: false

  // The sources with library manga, the one chosen, and its selected manga.
  readonly property var froms: screen === "from" ? Migrate.librarySources(entries, query, prefs.migrationSort) : []
  property var from: null
  readonly property var picks: from ? Migrate.named(from.manga, query, "title") : []
  property var selected: []
  // The highest chapter number by manga id, as far as it has been read.
  property var latest: ({})

  // The manga this run migrates: library entries, with stalled.
  property var manga: []
  readonly property bool single: manga.length === 1
  property var src: ({ state: "idle", message: "", sources: [] })
  readonly property var prefs: store.values
  property bool prefsReady: false
  // The sources to choose from, the ids chosen in order (null until the saved
  // ones are read), and the column with the keys.
  readonly property var candidates: Migrate.targetSources(src.sources, browsePrefs, manga)
  property var targetIds: null
  // Migrate.suggestion, as long as the user leaves it first: never saved.
  property var suggestion: null
  property bool inAvailable: false
  readonly property var targets: (targetIds || []).map(function(id) { return view.candidates.filter(function(s) { return s.id === id })[0] }).filter(Boolean)
  readonly property var available: candidates.filter(function(s) { return (view.targetIds || []).indexOf(s.id) === -1 })

  // The search for one manga's target; manualId: the review row it is for.
  property var search: null
  property var searchCursor: ({ row: 0, col: 0 })
  property bool onlyResults: false
  property int manualId: -1
  readonly property var searchShown: search ? Migrate.searchShown(search, onlyResults) : null
  readonly property var searched: manualId !== -1 && Migrate.rowOf(rows, manualId) ? Migrate.rowOf(rows, manualId).old : manga[0] || null
  // What reading the chosen target says, under the search and in the options.
  property string note: ""
  property bool noteFailed: false
  // { old, target, chapters, plan, match } once both are read.
  property var job: null

  // The matches (Migrate.rows), and what the review shows of them.
  property var rows: []
  property string filter: "all"
  property bool showHidden: false
  property string keywords: ""
  property int searchingId: -1
  // The row whose source is searched in the open, and whether its
  // verification window is up.
  property int verifyingId: -1
  property bool presenting: false
  readonly property var listed: showHidden ? rows : Migrate.listed(rows, prefs)
  readonly property var shown: screen === "match" ? Migrate.filtered(listed, filter) : listed
  readonly property var ready: Migrate.ready(listed)
  readonly property bool settled: Migrate.searchingCount(rows) === 0

  // While core migrates: the row it is on, and what the panel says.
  property bool running: false
  property int applyingId: -1
  property bool replacing: true
  property int doneCount: 0
  property int totalCount: 0
  // The user ended the run early.
  property bool stopped: false
  // The manga the inspect panel shows: Migrate.facts(), or what went wrong.
  property var inspected: null
  property string inspectNote: ""
  // The step that asked for it, a screen or the options.
  property string inspectFrom: ""

  property string keyScope: "migrate-" + step
  property bool blocked: false
  property Item tipLayer: null
  readonly property bool open: step !== ""
  readonly property bool live: open && !blocked && keyScope === "migrate-" + step
  readonly property int pad: theme.px(width < theme.px(1000) ? 16 : 24)
  readonly property alias settling: settle.running
  // Browse's source screen under "Browse with filters", which then has the keys.
  readonly property var browser: step === "browse" ? browseLoader.item : null
  readonly property var bodyItem: bodyLoader.item
  readonly property bool anyFailed: screen === "search" ? !!search && search.groups.some(function(g) { return ["idle", "loading", "ok"].indexOf(g.state) === -1 })
    : screen === "match" && rows.some(function(r) { return !r.skipped && (r.state === "failed" || r.state === "blocked") })

  readonly property string hint: ({
    from: "j k move   enter open source   s sort name / count   o asc / desc   / filter   c copy source id   esc close   ",
    select: "j k move   space select   V range   a all   i invert   o inspect   / filter   enter continue   esc " + (selected.length ? "clear   " : "back   "),
    targets: "j k move   tab switch column   space add / remove   J K reorder   p pinned   e enabled   a all   n none   / filter   enter continue   esc back   ",
    search: "h j k l move   enter choose   i inspect   b browse source   / search   f with results   " + (searchShown && searchShown.groups[searchCursor.row] && searchShown.groups[searchCursor.row].kind === "verification" ? "v verify   " : "") + (anyFailed ? "r retry   " : "") + "esc back   ",
    options: job ? "1-5 toggle option   o show target   c copy   enter " + (job.target.inLibrary ? "merge" : "migrate") + "   esc back   " : "esc back   ",
    bulk: "j k move   space toggle   / keywords   enter start matching   esc back   ",
    match: "j k move   m search manually   M migrate now   c copy now   " + (rows.some(function(r) { return r.state === "blocked" && !r.skipped }) ? "v verify   " : "") + "x skip   i inspect   " + (anyFailed ? "r retry failed   " : "") + "tab filter   " + (listed.length < rows.length || showHidden ? "H " + (showHidden ? "hide" : "show hidden") + " rows   " : "") + "C copy all   enter migrate all   esc stop   ",
    stop: "enter stop   esc keep going   ",
    confirm: "enter " + (replacing ? "migrate" : "copy") + "   esc back   ",
    busy: "esc cancel   ",
    done: "j k move   enter open manga / retry   r retry failed   esc close   ",
    inspect: "j k scroll   esc back   "
  })[step] || ""

  signal key(var event)
  signal editEnded()
  // The library changed.
  signal applied()
  // Show the manga: one was migrated to it, or the outcome's Open manga.
  signal migrated(int mangaId)
  // A context menu (Menus.js) at x, y in window coordinates.
  signal menuRequested(string kind, real x, real y)

  visible: open
  color: theme.canvas

  property var presses: Menus.presses()

  // A panel opens under the pointer, or under the Enter, that asked for it.
  onStepChanged: if (panel) settle.restart()

  Timer {
    id: settle
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  onConfigChanged: {
    prefsReady = false
    names = null
    namesReady = false
    close()
  }
  onCursorChanged: if (bodyItem) bodyItem.reveal()
  onListCursorChanged: if (bodyItem) bodyItem.reveal()

  PrefStore {
    id: store
    config: view.config
    table: Migrate.PREFS
    onLoaded: {
      view.prefsReady = true
      view.settleTargets()
    }
  }

  function isPanel(s) {
    return ["options", "bulk", "stop", "confirm", "busy", "inspect"].indexOf(s) !== -1
  }

  // The work under way. A task's requests stop together, and each one that
  // takes longer than a search may ends as a timeout.
  property var tasks: []

  function task() {
    const t = { over: false, waiting: [] }
    t.send = function(payload, done) {
      const q = { deadline: Date.now() + GlobalSearch.TIMEOUT, over: false, xhr: null }
      q.end = function(reply) {
        if (q.over) return
        q.over = true
        t.waiting = t.waiting.filter(function(o) { return o !== q })
        if (!t.over) done(reply)
      }
      if (t.over) return
      t.waiting.push(q)
      q.xhr = Session.send(view.config, payload, q.end)
    }
    t.stop = function() {
      t.over = true
      t.waiting.forEach(function(q) { if (q.xhr) q.xhr.abort() })
      view.tasks = view.tasks.filter(function(o) { return o !== t })
    }
    tasks.push(t)
    return t
  }

  // Ends before aborting: abort() answers at once with status 0, which would
  // read as a server that is down.
  function expire() {
    const now = Date.now()
    // The user gets the time a human check takes.
    if (presenting) tasks.forEach(function(t) { t.waiting.forEach(function(q) { q.deadline = now + GlobalSearch.TIMEOUT }) })
    tasks.slice().forEach(function(t) {
      t.waiting.filter(function(q) { return q.deadline <= now }).forEach(function(q) {
        q.end({ state: "timeout", message: "The source did not answer in time.", data: null, kind: "" })
        if (q.xhr) q.xhr.abort()
      })
    })
  }

  Timer {
    interval: 1000
    repeat: true
    running: view.open
    onTriggered: view.expire()
  }

  LiveSocket {
    config: view.config
    topic: "webview"
    running: view.open && view.config !== null
    onRunningChanged: if (!running) view.presenting = false
    onResult: function(data) { view.presenting = !!(data && data.presenting) }
  }

  property var searchTask: null
  property var matchTask: null
  property var verifyTask: null
  property var pickTask: null

  function halt(name) {
    if (view[name]) view[name].stop()
    view[name] = null
  }

  function errorText(reply) {
    if (reply.kind === "verification") return "The source asked for a human check. Choose it again to open the verification window."
    const p = Model.problem(reply, configPath)
    return reply.message || (p ? p.title + ". " + p.detail : reply.state)
  }

  // A running migration keeps the view open, against a view key, a launcher
  // path or a config reset alike: closing it would hide what became of the
  // manga still to run.
  function close() {
    if (running) return
    if (editing) endEdit()
    tasks.slice().forEach(function(t) { t.stop() })
    searchTask = matchTask = verifyTask = pickTask = null
    step = ""
    under = ""
  }

  // The state stays until the next begin(): cleared in close(), it would
  // change the covers that are about to go, and each would load once more.
  function begin(to) {
    close()
    cursors = ({})
    queries = ({})
    from = null
    selected = []
    latest = ({})
    manga = []
    targetIds = null
    inAvailable = false
    search = null
    searchCursor = { row: 0, col: 0 }
    manualId = -1
    note = ""
    noteFailed = false
    job = null
    rows = []
    filter = "all"
    showHidden = false
    keywords = ""
    searchingId = -1
    verifyingId = -1
    stopped = false
    inspected = null
    if (!prefsReady) store.load()
    loadSources()
    const t = task()
    t.send(Migrate.NAMES_PAYLOAD, function(reply) {
      t.stop()
      view.namesReady = true
      if (reply.state === "ok") {
        view.names = reply
        view.manga = Migrate.withNames(view.manga, reply)
      }
      view.settleTargets()
    })
    go(to)
  }

  function go(to) {
    if (editing) endEdit()
    if (isPanel(to) && !panel) under = step
    step = to
    if (to === "targets") {
      if (!prefsReady) store.load()
      settleTargets()
    }
  }

  function point(n, of) {
    const next = Object.assign({}, cursors)
    next[of || step] = n
    cursors = next
  }

  function loadSources() {
    const cfg = config
    src = { state: "loading", message: "", sources: src.sources }
    const t = task()
    t.send(Browse.sourcesPayload(), function(reply) {
      t.stop()
      view.src = Browse.sources(reply, cfg, view.showNsfw, true)
      view.settleTargets()
    })
  }

  // The first targets need the sources, the saved list, and the name of a
  // source that is gone.
  function settleTargets() {
    if (targetIds !== null || !prefsReady || !namesReady || src.state !== "ok" || !manga.length) return
    const ids = Migrate.firstTargets(prefs.migrationSources, candidates, browsePrefs)
    suggestion = Migrate.suggestion(ids, candidates, manga)
    targetIds = Migrate.suggested(ids, suggestion)
  }

  function loadLatest(ids, then) {
    const t = task()
    Migrate.latestLoad(t.send, ids, function(failed, found) {
      t.stop()
      if (!failed) view.latest = Object.assign({}, view.latest, found)
      if (then) then(failed)
    })
  }

  // The library's entry for m, or as much of one as m has.
  function entry(m) {
    const known = entries.filter(function(e) { return e.id === m.id })[0]
    return Object.assign({}, known || { id: m.id, title: m.title, sourceId: String(m.sourceId), sourceName: m.sourceName || m.source || "", missing: false, cover: m.cover || "", coverFile: "", categories: [], total: 0, read: 0, unread: 0, downloads: 0, tracks: 0 }, { stalled: m.stalled === true })
  }

  // One manga, from its detail. Only a library manga migrates.
  function startSingle(m) {
    if (!config || !m || !m.inLibrary || running) return
    startList([m])
  }

  // A migration whose target is already chosen: old, a library manga, to m,
  // the open detail's (Mihon's migrate from the duplicate dialog), or the
  // library check's copy that stays.
  function startWith(old, m) {
    if (!config || !old || !m || running) return
    begin("options")
    manga = [entry(old)]
    prepare(m, { id: "", name: m.sourceName || "", lang: "" })
  }

  function startBatch() {
    if (!config || running) return
    begin("from")
  }

  // list: Library.migrationList() or LibraryCheck.migrateList().
  function startList(list) {
    if (!config || running || !list.length) return
    begin("targets")
    manga = list.map(entry)
    loadLatest(list.map(function(m) { return m.id }))
    settleTargets()
  }

  function openSource(s) {
    from = s
    selected = s.manga.map(function(m) { return m.id })
    point(0, "select")
    queries = Object.assign({}, queries, { select: "" })
    loadLatest(selected)
    go("select")
  }

  function chooseManga() {
    const chosen = from.manga.filter(function(m) { return view.selected.indexOf(m.id) !== -1 })
    if (!chosen.length) return
    manga = chosen.map(entry)
    targetIds = null
    go("targets")
  }

  // ids: a preset's, or with one added or taken out (toggled).
  function setTargets(ids, toggled) {
    targetIds = ids
    if (suggestion && (!toggled || ids[0] !== suggestion.id)) suggestion = null
    point(Math.max(0, Math.min(cursor, columnItems().length - 1)))
  }

  function columnItems() {
    return Migrate.named(inAvailable ? available : targets, query, "name")
  }

  function reorder(id, to) {
    const next = Migrate.moved(targetIds, targetIds.indexOf(id), to)
    if (next === targetIds) return
    targetIds = next
    suggestion = null
    if (!inAvailable) point(Math.max(0, columnItems().findIndex(function(s) { return s.id === id })))
  }

  function chooseTargets() {
    if (!targets.length) return
    store.set([{ key: "migrationSources", value: Migrate.savedTargets(Migrate.unsuggested(targets.map(function(s) { return s.id }), suggestion), prefs.migrationSources, candidates) }])
    if (single) startSearch(-1, targets, manga[0].title)
    else go("bulk")
  }

  function startSearch(rowId, sources, text) {
    halt("searchTask")
    halt("pickTask")
    note = ""
    manualId = rowId
    search = GlobalSearch.search(sources, text)
    searchCursor = { row: 0, col: 0 }
    searchTask = task()
    go("search")
    pumpSearch()
  }

  // Interactive, unlike the source migration's: a source may ask for its
  // human check here.
  function pumpSearch() {
    const cfg = config
    const t = searchTask
    GlobalSearch.due(search).forEach(function(i) {
      const payload = GlobalSearch.payload(view.search.groups[i])
      view.search = GlobalSearch.reduce(view.search, i, { type: "request", now: Date.now() })
      const attempt = view.search.groups[i].attempt
      t.send(payload, function(reply) {
        view.search = GlobalSearch.reduce(view.search, i, { type: "reply", attempt: attempt, reply: reply, config: cfg })
        view.pumpSearch()
      })
    })
  }

  // target: { id, title }, of source. Its chapters come from the source, so a
  // manga with none is refused here and not after the move.
  function choose(target, source) {
    if (manualId === -1) return prepare(target, source)
    halt("pickTask")
    pickTask = task()
    const id = manualId
    say("Reading " + target.title + "…", false)
    Migrate.targetLoad(pickTask.send, target.id, function(failed, got) {
      view.halt("pickTask")
      if (failed) return view.say(view.errorText(failed), true)
      if (view.searchingId === id) view.stopMatching()
      if (view.verifyingId === id) view.stopVerifying()
      view.rows = Migrate.change(view.rows, id, { state: "matched", match: Migrate.asMatch(got, source, 0), manual: true, skipped: false, retry: null, result: null })
      view.leaveManual()
    })
  }

  function prepare(target, source) {
    halt("pickTask")
    const t = pickTask = task()
    const old = manga[0]
    job = null
    say("Reading " + target.title + "…", false)
    Migrate.oldLoad(t.send, old.id, function(failed, node) {
      if (failed) return view.say(view.errorText(failed), true)
      Migrate.targetLoad(t.send, target.id, function(failed2, got) {
        view.halt("pickTask")
        if (failed2) return view.say(view.errorText(failed2), true)
        view.say("", false)
        view.job = { old: node, target: got.manga, chapters: got.chapters, plan: Migrate.plan(node.chapters.nodes, got.chapters), match: Migrate.asMatch(got, source, 0) }
        if (view.step !== "options") view.go("options")
      })
    })
  }

  function say(text, failed) {
    note = text
    noteFailed = failed
  }

  function leaveManual() {
    halt("searchTask")
    halt("pickTask")
    search = null
    note = ""
    manualId = -1
    go("match")
    pump()
  }

  function searchOptions() {
    return { extra: keywords, deep: prefs.migrationDeepSearch === "on", byChapters: prefs.migrationPrioritizeByChapters === "on" }
  }

  // The rows need each manga's latest chapter, to compare and for a stalled one.
  function startMatching() {
    const ids = manga.map(function(m) { return m.id })
    const go = function() {
      view.rows = Migrate.rows(view.manga.map(function(m) { return Object.assign({}, m, { latest: view.latest[m.id], highest: view.latest[m.id] }) }), view.targets)
      view.filter = "all"
      view.showHidden = false
      view.point(0, "match")
      view.go("match")
      view.pump()
    }
    if (ids.every(function(id) { return id in view.latest })) return go()
    loadLatest(ids, function(failed) {
      if (failed) view.say(view.errorText(failed), true)
      else if (view.step === "bulk") go()
    })
  }

  function pump() {
    // Every end of a verify() pumps again.
    if (searchingId !== -1 || verifyingId !== -1) return
    const row = Migrate.nextRow(rows)
    if (!row) return
    const t = matchTask = task()
    searchingId = row.id
    rows = Migrate.change(rows, row.id, { state: "searching" })
    Migrate.matchManga(t.send, row.old, row.retry || row.sources, searchOptions(), function(source, at) {
      if (!t.over) view.rows = Migrate.change(view.rows, row.id, { searching: source, at: at })
    }, function(o) {
      if (t.over) return
      view.stopMatching()
      view.rows = Migrate.change(view.rows, row.id, Migrate.found(Migrate.rowOf(view.rows, row.id), o))
      view.pump()
    })
  }

  function stopMatching() {
    halt("matchTask")
    rows = Migrate.change(rows, searchingId, { state: "waiting" })
    searchingId = -1
  }

  // One search in the open of the source that blocked the row, so its
  // verification window can show. The background searches wait for it: one of
  // the same source would be blocked again.
  function verify(row) {
    if (!row || row.state !== "blocked" || row.skipped || verifyingId !== -1) return
    stopMatching()
    const source = row.problems[0].source
    const t = verifyTask = task()
    verifyingId = row.id
    rows = Migrate.change(rows, row.id, { state: "searching", searching: source })
    Migrate.searchSource(t.send, row.old, source, searchOptions(), false, function(o) {
      view.stopVerifying()
      view.rows = Migrate.verified(view.rows, row.id, source, o)
      view.pump()
    })
  }

  function stopVerifying() {
    halt("verifyTask")
    rows = Migrate.change(rows, verifyingId, { state: "blocked" })
    verifyingId = -1
  }

  function migrateRow(row, done) {
    const replace = replacing
    applyingId = row.id
    Session.send(config, { route: "manga.migrate", body: { fromId: row.id, toId: row.match.id, replace: replace, flags: Migrate.flags(prefs) } }, function(reply) {
      view.applyingId = -1
      view.rows = Migrate.change(view.rows, row.id, { result: Migrate.migrated(reply, replace, reply.state === "ok" ? "" : view.errorText(reply)) })
      done()
    })
  }

  // One row of the review at once, while the searches go on.
  function applyOne(row, replace) {
    if (running || !row || !Migrate.ready([row]).length) return
    running = true
    replacing = replace
    migrateRow(row, function() {
      view.running = false
      view.applied()
    })
  }

  // Every ready row, one after the other. Each is whole or not at all, so
  // Cancel waits for the one under way.
  function applyAll() {
    if (running || !ready.length) return
    const list = ready
    running = true
    stopped = false
    doneCount = 0
    totalCount = list.length
    go("busy")
    const next = function() {
      if (view.doneCount === list.length || view.stopped) return view.finish()
      view.migrateRow(list[view.doneCount], function() {
        view.doneCount++
        next()
      })
    }
    next()
  }

  function applySingle(replace) {
    if (!job || running) return
    replacing = replace
    rows = Migrate.change(Migrate.rows(manga, []), manga[0].id, { state: "matched", match: job.match, manual: true })
    applyAll()
  }

  function finish() {
    running = false
    stopped = stopped && doneCount < totalCount
    applied()
    const only = single && rows[0].result
    if (only && only.state !== "failed" && !only.warning) {
      openManga(rows[0].match.id)
      return
    }
    point(0, "done")
    go("done")
  }

  function openManga(id) {
    close()
    migrated(id)
  }

  // Back to the review. asked: the blocked row to search in the open.
  function reopen(asked) {
    if (single) {
      go("options")
      return
    }
    rows = Migrate.reopened(rows, asked ? asked.problems[0].source.id : "")
    stopped = false
    go("match")
    if (asked) {
      setFilter("all")
      point(Math.max(0, shown.findIndex(function(r) { return r.id === asked.id })))
      verify(asked)
    } else pump()
  }

  function searchManually(row) {
    if (!row || row.result && row.result.state !== "failed") return
    startSearch(row.id, row.sources, row.old.title)
  }

  // old: the manga is in the library, so core's own copy of it will do. Else
  // it comes from its source.
  function inspect(id, known) {
    inspected = null
    inspectNote = "Loading"
    inspectFrom = step
    go("inspect")
    halt("pickTask")
    pickTask = task()
    pickTask.send({ route: known ? "manga.get" : "manga.refresh", body: { id: id } }, function(reply) {
      view.halt("pickTask")
      view.inspectNote = reply.state === "ok" ? "" : view.errorText(reply)
      if (reply.state === "ok") view.inspected = Migrate.facts(reply.data)
    })
  }

  function copyId() {
    const s = froms[cursor]
    if (s) Quickshell.execDetached(["wl-copy", "--", s.id])
  }

  function endEdit() {
    editing = false
    editEnded()
  }

  function setQuery(text) {
    queries = Object.assign({}, queries, { [screen]: text })
    point(0, screen)
  }

  // A click beside a field ends its edit first, or the key of what it hit would
  // go to the field. A filter applied as it was typed. A search title waits for
  // its Enter, because the click is on the results that are there.
  function leaveField() {
    if (!editing) return
    if (step === "bulk") keywords = field().text.trim()
    endEdit()
  }

  // A click on a control or a row: its command's key, or the command, after
  // the cursor moved to the row. rowKey: what a second press must hit again,
  // for a row that moves.
  function press(id, rowIndex, once, rowKey) {
    if (!live) return
    if (!Menus.takes(presses, id, rowKey === undefined ? rowIndex : rowKey, once === true)) return
    leaveField()
    if (rowIndex !== undefined) point(rowIndex)
    const event = Commands.press(id, "migrate-" + step)
    if (event) key(event)
    else run(id)
  }

  function pressSource(id, row, col) {
    if (!live || !Menus.takes(presses, id, row + ":" + col)) return
    leaveField()
    searchCursor = { row: row, col: col }
    const event = Commands.press(id, "migrate-search")
    if (event) key(event)
    else run(id)
  }

  function pointSearch(row, col, twice) {
    if (!live) return
    leaveField()
    const same = Menus.takes(presses, "row", row + ":" + col)
    searchCursor = { row: row, col: Math.max(0, col) }
    if (twice && same) key(Commands.enter())
  }

  function menu(kind, rowIndex, x, y) {
    if (!live) return
    leaveField()
    point(rowIndex)
    menuRequested(kind, x, y)
  }

  // A click on one of the two covers of a review row, which Inspect alone cannot
  // tell apart.
  function pressCover(rowIndex, id) {
    if (!live || !Menus.takes(presses, "migrate.inspect", id)) return
    point(rowIndex)
    inspect(id, true)
  }

  function rowCount() {
    return step === "from" ? froms.length : step === "select" ? picks.length : step === "targets" ? columnItems().length : step === "bulk" ? Migrate.OPTIONS.length : shown.length
  }

  function back() {
    switch (step) {
      case "select":
        go("from")
        break
      case "targets":
        if (from) go("select")
        else close()
        break
      case "search":
        if (manualId !== -1) return leaveManual()
        halt("searchTask")
        halt("pickTask")
        note = ""
        go("targets")
        break
      case "options":
        halt("pickTask")
        if (under) go(under)
        else close()
        break
      case "inspect":
        halt("pickTask")
        go(inspectFrom)
        break
      case "bulk":
      case "confirm":
      case "stop":
        go(under)
        break
      case "match":
        go("stop")
        break
      case "busy":
        stopped = true
        break
      default:
        close()
    }
  }

  // Leaves the review: what already migrated stays so.
  function stopReview() {
    stopMatching()
    stopVerifying()
    if (rows.some(function(r) { return r.result })) {
      stopped = true
      point(0, "done")
      go("done")
    } else go("targets")
  }

  function run(id) {
    const row = step === "match" || step === "done" ? shown[cursor] || null : null
    switch (id) {
      case "migrate.back":
        if (step === "select" && selected.length) selected = []
        else back()
        break
      // The Back button, which never clears the selection first.
      case "migrate.leave":
        back()
        break
      case "migrate.open":
        open_(row)
        break
      case "migrate.up":
      case "migrate.down":
      case "migrate.left":
      case "migrate.right":
        const dRow = id === "migrate.up" ? -1 : id === "migrate.down" ? 1 : 0
        const dCol = id === "migrate.left" ? -1 : id === "migrate.right" ? 1 : 0
        if (step === "search") searchCursor = GlobalSearch.move(searchShown, searchCursor, dRow, dCol)
        else if (step === "inspect") bodyItem.scroll(dRow)
        else if (dCol) turn(dCol > 0)
        else point(Math.max(0, Math.min(rowCount() - 1, cursor + dRow)))
        break
      case "migrate.tab":
        if (step === "targets") turn(!inAvailable)
        else setFilter(({ all: "matched", matched: "attention", attention: "all" })[filter])
        break
      case "migrate.search":
        editing = true
        const entry = field()
        entry.text = step === "search" ? search.query : step === "bulk" ? keywords : query
        entry.selectAll()
        entry.forceActiveFocus()
        break
      case "migrate.commit":
      case "migrate.cancel":
        const text = field().text.trim()
        const commit = id === "migrate.commit"
        endEdit()
        if (step === "search") {
          if (commit && text) startSearch(manualId, search.groups.map(function(g) { return g.source }), text)
        } else if (step === "bulk") {
          if (commit) keywords = text
        } else setQuery(commit ? text : "")
        break
      case "migrate.sort":
      case "migrate.direction":
        const sort = prefs.migrationSort.split("-")
        if (id === "migrate.sort") sort[0] = sort[0] === "name" ? "count" : "name"
        else sort[1] = sort[1] === "asc" ? "desc" : "asc"
        store.set([{ key: "migrationSort", value: sort.join("-") }])
        break
      case "migrate.copyId":
        copyId()
        break
      case "migrate.toggle":
        if (step === "select" && picks[cursor]) selected = Updates.toggle(selected, picks[cursor].id)
        else if (step === "targets" && columnItems()[cursor]) setTargets(Updates.toggle(targetIds || [], columnItems()[cursor].id), true)
        else if (step === "bulk") store.set([Migrate.toggled(prefs, Migrate.OPTIONS[cursor])])
        break
      case "migrate.range":
        selected = Library.rangeSelect(selected, picks, cursor)
        break
      case "migrate.all":
        if (step === "select") selected = picks.map(function(m) { return m.id })
        else setTargets(Migrate.preset("all", candidates, browsePrefs))
        break
      case "migrate.invert":
        selected = Updates.invert(selected, picks)
        break
      case "migrate.pinned":
      case "migrate.enabled":
      case "migrate.none":
        setTargets(Migrate.preset(id.slice(8), candidates, browsePrefs))
        break
      case "migrate.raise":
      case "migrate.lower":
        const moving = inAvailable ? null : columnItems()[cursor]
        if (moving) reorder(moving.id, targetIds.indexOf(moving.id) + (id === "migrate.raise" ? -1 : 1))
        break
      case "migrate.onlyResults":
        onlyResults = !onlyResults
        searchCursor = { row: 0, col: 0 }
        break
      case "migrate.browse":
        if (searchShown.groups[searchCursor.row]) {
          const s = searchShown.groups[searchCursor.row].source
          go("browse")
          browseLoader.item.openSource(s, search.query)
        }
        break
      case "migrate.verify":
        if (step === "match") {
          verify(row)
          break
        }
        const asked = searchShown.groups[searchCursor.row]
        if (!asked || asked.kind !== "verification") break
        search = GlobalSearch.reduce(search, search.groups.indexOf(asked), { type: "retry" })
        pumpSearch()
        break
      case "migrate.retry":
        if (step === "search") {
          search = GlobalSearch.retry(search)
          pumpSearch()
        } else if (step === "done") {
          if (Migrate.tally(shown).failed) reopen()
        } else {
          rows = Migrate.again(rows)
          pump()
        }
        break
      case "migrate.inspect":
        const at = step === "search" ? GlobalSearch.current(searchShown, searchCursor) : step === "select" ? picks[cursor] : row ? row.match || row.old : null
        if (at) inspect(at.id, step !== "search")
        break
      case "migrate.show":
        if (job) inspect(job.target.id, true)
        break
      case "migrate.option1":
      case "migrate.option2":
      case "migrate.option3":
      case "migrate.option4":
      case "migrate.option5":
        const option = job ? Migrate.dataRows(job, categories).filter(function(r) { return r.n === Number(id.slice(-1)) })[0] : null
        if (option) store.set([Migrate.toggled(prefs, option.key)])
        break
      case "migrate.copy":
        if (step === "options") applySingle(false)
        else applyOne(row, false)
        break
      case "migrate.now":
        applyOne(row, true)
        break
      case "migrate.manual":
        searchManually(row)
        break
      case "migrate.skip":
        if (!row) break
        if (row.id === searchingId) stopMatching()
        if (row.id === verifyingId) stopVerifying()
        rows = Migrate.skip(rows, row.id)
        pump()
        break
      case "migrate.copyAll":
        if (settled && ready.length && !running) {
          replacing = false
          go("confirm")
        }
        break
      case "migrate.hidden":
        showHidden = !showHidden
        point(0)
        break
    }
  }

  function open_(row) {
    switch (step) {
      case "from":
        if (froms[cursor]) openSource(froms[cursor])
        break
      case "select":
        chooseManga()
        break
      case "targets":
        chooseTargets()
        break
      case "search":
        const t = GlobalSearch.current(searchShown, searchCursor)
        if (t) choose(t, searchShown.groups[searchCursor.row].source)
        break
      case "options":
        applySingle(true)
        break
      case "bulk":
        startMatching()
        break
      case "match":
        if (settled && ready.length && !running) {
          replacing = true
          go("confirm")
        }
        break
      case "stop":
        stopReview()
        break
      case "confirm":
        applyAll()
        break
      case "done":
        if (row) outcomeAction(row)
        break
    }
  }

  function outcomeAction(row) {
    const action = Migrate.summary(row).action
    if (action === "open") openManga(row.match.id)
    else if (action === "manual") searchManually(row)
    else reopen(action === "verify" ? row : null)
  }

  function turn(toAvailable) {
    if (inAvailable === toAvailable) return
    inAvailable = toAvailable
    point(Math.max(0, Math.min(cursor, columnItems().length - 1)))
  }

  function setFilter(name) {
    filter = name
    point(0, "match")
  }

  function field() {
    return step === "bulk" ? bodyItem.keywordField : bodyItem.searchField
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

  // A button of the header and the footer.
  component Act: Button {
    property bool once: false
    theme: view.theme
    height: view.theme.px(34)
    tipLayer: view.tipLayer || view
    onKey: view.press(command, undefined, once)
    onRun: view.press(command, undefined, once)
  }

  component Option: Chip {
    theme: view.theme
    height: view.theme.px(34)
    tipLayer: view.tipLayer || view
    onKey: view.press(command)
    onRun: view.press(command)
  }

  component Label: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: view.theme.textSecondary
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(12)
  }

  Loader {
    id: bodyLoader
    anchors.fill: parent
    active: view.open

    sourceComponent: Item {
      id: body
      readonly property alias searchField: searchEntry.field
      readonly property var keywordField: panelLoader.item ? (panelLoader.item as MigratePanel).keywordField : null

      function scroll(rows) {
        (panelLoader.item as MigratePanel).scroll(rows)
      }

      function reveal() {
        if (lists.visible) lists.reveal()
        if (review.visible) review.reveal()
        if (panelLoader.item) (panelLoader.item as MigratePanel).reveal()
      }

      Item {
        id: head
        x: view.pad
        y: view.theme.px(16)
        width: parent.width - x * 2
        height: view.theme.px(40)
        visible: view.screen !== "browse"

        readonly property string title: {
          const count = view.listed.length
          switch (view.screen) {
            case "from": return "Migrate"
            case "select": return view.from.name
            case "targets": return "Target sources"
            case "search": return view.searched ? (view.manualId === -1 ? "Migrate " : "Choose match for ") + view.searched.title : ""
            case "match": return (view.from ? "Migrate " + view.from.name : "Migrate manga") + " (" + (count - Migrate.searchingCount(view.listed)) + " / " + count + ")"
            case "done": return view.stopped ? "Migration stopped early" : review.failed ? "Migration finished with " + review.failed + (review.failed === 1 ? " error" : " errors") : "Migration complete"
          }
          return ""
        }
        readonly property string subtitle: {
          const of = view.from ? " from " + view.from.name : ""
          const n = view.manga.length
          switch (view.screen) {
            case "from": return view.froms.length + (view.froms.length === 1 ? " source · " : " sources · ") + view.froms.reduce(function(sum, s) { return sum + s.manga.length }, 0) + " manga in library"
            case "select": return view.from.manga.length + " manga in library"
            case "targets": return view.single ? "For " + view.manga[0].title : "For " + n + " manga" + of
            case "match": return Migrate.countText(view.listed)
            case "done": return (view.from ? "From " + view.from.name + " · " : "") + view.listed.length + " manga"
          }
          return ""
        }

        IconButton {
          id: backIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          visible: view.screen !== ""
          theme: view.theme
          restFill: theme.surface
          restBorder: theme.borderSubtle
          icon: "back"
          tip: "Back"
          command: "migrate.leave"
          tipLayer: view.tipLayer || view
          onRun: view.press("migrate.leave")
        }

        Label {
          id: title
          anchors.left: backIcon.right
          anchors.leftMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, headTools.x - x - view.theme.px(12))
          text: head.title
          color: view.theme.textPrimary
          font.pixelSize: view.theme.px(18)
          font.weight: Font.DemiBold
        }

        Badge {
          id: gone
          anchors.left: title.right
          anchors.leftMargin: visible ? view.theme.px(10) : 0
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          text: view.screen === "select" && view.from.missing ? "Not installed" : ""
          color: Qt.alpha(view.theme.urgent, 0.14)
          ink: view.theme.urgent
        }

        Label {
          anchors.left: gone.right
          anchors.leftMargin: view.theme.px(10)
          anchors.baseline: title.baseline
          width: Math.min(implicitWidth, Math.max(0, headTools.x - x - view.theme.px(12)))
          text: head.subtitle
          color: view.theme.textMuted
        }

        Row {
          id: headTools
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: view.theme.px(8)

          WidgetPanel.Entry {
            id: searchEntry
            readonly property bool searches: view.screen === "search"
            visible: ["from", "select", "targets", "search"].indexOf(view.screen) !== -1
            width: view.theme.px(head.width < view.theme.px(900) ? 160 : 220)
            theme: view.theme
            typing: view.editing && !view.panel
            shown: searches ? (view.search ? view.search.query : "") : view.query
            doneTip: searches ? "Search" : "Keep the filter"
            placeholder: searches ? "Search title" : view.screen === "select" ? "Filter manga" : "Filter sources"
            command: "migrate.search"
            tipLayer: view.tipLayer || view
            onOpened: view.press("migrate.search")
            onEmptied: {
              if (!searches) {
                if (view.live) view.setQuery("")
                return
              }
              view.press("migrate.search")
              if (view.editing) {
                searchEntry.field.text = ""
                searchEntry.field.forceActiveFocus()
              }
            }
            onSent: function(event) { view.key(event) }

            // A filter narrows the list as it is typed.
            Connections {
              target: searchEntry.field
              function onTextEdited() { if (view.editing && !searchEntry.searches) view.setQuery(searchEntry.field.text) }
            }
          }

          WidgetPanel.Segments {
            visible: view.screen === "from"
            theme: view.theme

            Repeater {
              model: [{ key: "name", text: "Name" }, { key: "count", text: "Count" }]

              WidgetPanel.Segment {
                required property var modelData
                theme: view.theme
                text: modelData.text
                selected: view.prefs.migrationSort.indexOf(modelData.key) === 0
                tip: "Sort by " + modelData.key
                command: "migrate.sort"
                tipLayer: view.tipLayer || view
                onKey: if (!selected) view.press("migrate.sort")
                onRun: if (!selected) view.press("migrate.sort")
              }
            }
          }

          Act {
            readonly property bool up: /asc$/.test(view.prefs.migrationSort)
            visible: view.screen === "from"
            icon: up ? "arrowUp" : "arrowDown"
            text: /^name/.test(view.prefs.migrationSort) ? (up ? "A–Z" : "Z–A") : up ? "1–9" : "9–1"
            tip: "Turn the order around"
            command: "migrate.direction"
          }

          Repeater {
            model: view.screen === "targets" ? [{ id: "pinned", text: "Pinned" }, { id: "enabled", text: "Enabled" }, { id: "all", text: "All" }, { id: "none", text: "None" }] : []

            Option {
              required property var modelData
              text: modelData.text
              selected: modelData.id !== "none" && view.targets.length > 0 && Migrate.isPreset(modelData.id, view.targetIds || [], view.candidates, view.browsePrefs)
              tip: ({ pinned: "Choose the pinned sources", enabled: "Choose every source that is not hidden in Browse", all: "Choose every source", none: "Choose no source" })[modelData.id]
              command: "migrate." + modelData.id
            }
          }

          Option {
            visible: view.screen === "search"
            text: "With results"
            selected: view.onlyResults
            tip: "Show only the sources with results"
            command: "migrate.onlyResults"
          }

          Act {
            visible: (view.screen === "search" || view.screen === "match") && view.anyFailed
            once: true
            icon: "reload"
            text: view.screen === "match" ? "Retry failed" : "Try again"
            tip: "Search the failed sources again"
            command: "migrate.retry"
          }

          Act {
            visible: view.screen === "match"
            once: true
            icon: "copy"
            text: "Copy all"
            tip: "Migrate and keep the old manga"
            disabled: !view.settled || !view.ready.length || view.running
            reason: view.settled ? "No match to copy" : "The search still runs"
            command: "migrate.copyAll"
          }

          Act {
            visible: view.screen === "match"
            once: true
            variant: "primary"
            icon: "migrate"
            text: "Migrate " + view.ready.length
            disabled: !view.settled || !view.ready.length || view.running
            reason: view.settled ? "No match to migrate" : "The search still runs"
            command: "migrate.open"
          }

          Act {
            visible: view.screen === "done" && review.failed > 0
            once: true
            variant: "warn"
            icon: "reload"
            text: "Retry " + review.failed + " failed"
            showKey: true
            command: "migrate.retry"
          }
        }
      }

      MigrateLists {
        id: lists
        anchors.top: head.bottom
        anchors.topMargin: view.theme.px(12)
        anchors.bottom: foot.top
        anchors.bottomMargin: view.theme.px(12)
        x: view.pad
        width: parent.width - x * 2
        visible: ["from", "select", "targets"].indexOf(view.screen) !== -1
        view: view
        theme: view.theme
      }

      // The manga to replace, over its search.
      Rectangle {
        id: strip
        readonly property var old: view.searched
        anchors.top: head.bottom
        anchors.topMargin: view.theme.px(12)
        x: view.pad
        width: parent.width - x * 2
        height: visible ? view.theme.px(48) : 0
        visible: view.screen === "search" && old !== null
        radius: view.theme.px(10)
        color: view.theme.surface
        border.width: 1
        border.color: view.theme.borderSubtle

        Cover {
          id: stripCover
          x: view.theme.px(14)
          anchors.verticalCenter: parent.verticalCenter
          width: view.theme.px(26)
          height: view.theme.px(36)
          theme: view.theme
          config: view.config
          source: strip.old ? strip.old.cover : ""
          file: strip.old ? strip.old.coverFile : ""
          title: strip.old ? strip.old.title : ""
          card: true
          color: view.theme.activeFill
          corner: view.theme.px(4)
          matte: strip.color
        }

        Label {
          id: stripCurrent
          anchors.left: stripCover.right
          anchors.leftMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          text: "CURRENT"
          color: view.theme.textMuted
          font.pixelSize: view.theme.px(11)
          font.weight: Font.DemiBold
          font.letterSpacing: 0.6
        }

        Label {
          id: stripTitle
          anchors.left: stripCurrent.right
          anchors.leftMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, stripFacts.x - x - stripSource.width - view.theme.px(24))
          text: strip.old ? strip.old.title : ""
          color: view.theme.textPrimary
          font.pixelSize: view.theme.px(13)
          font.weight: Font.DemiBold
        }

        Badge {
          id: stripSource
          anchors.left: stripTitle.right
          anchors.leftMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          theme: view.theme
          text: strip.old ? Migrate.sourceText(strip.old.sourceName) : ""
          color: view.theme.activeFill
          ink: view.theme.textSecondary
        }

        Label {
          id: stripFacts
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(14)
          anchors.verticalCenter: parent.verticalCenter
          // Numbers and fixed words alone, so no title is read as markup.
          textFormat: Text.StyledText
          text: {
            if (!strip.old) return ""
            const last = Migrate.latestText(view.latest[strip.old.id])
            const ink = function(words, color) { return "<font color=\"" + color + "\">" + words + "</font>" }
            return [strip.old.total + " chapters"].concat(last ? [last] : [], [ink(strip.old.read + " read", view.theme.textPrimary)], strip.old.downloads ? [ink(strip.old.downloads + " downloaded", view.theme.download)] : []).join(" &nbsp;·&nbsp; ")
          }
        }
      }

      GlobalSearchView {
        id: globalView
        anchors.top: strip.bottom
        anchors.topMargin: view.theme.px(12)
        anchors.bottom: foot.top
        anchors.bottomMargin: view.theme.px(12)
        anchors.left: parent.left
        anchors.right: parent.right
        visible: view.screen === "search"
        theme: view.theme
        config: view.config
        search: view.searchShown
        cursor: view.searchCursor
        editing: view.editing || view.panel
        configPath: view.configPath
        empty: !view.search || !view.searchShown || view.searchShown.groups.length ? ""
          : view.search.groups.some(function(g) { return g.state === "idle" || g.state === "loading" }) ? "Searching" : "No source found anything. Press f to show every source."
        onKey: function(event) { view.key(event) }
        onCommand: function(id, row) { view.pressSource(id, row, 0) }
        onPicked: function(row, col, twice) { view.pointSearch(row, col, twice) }
        onInspected: function(row, col) { view.pressSource("migrate.inspect", row, col) }
      }

      MigrateReview {
        id: review
        anchors.top: head.bottom
        anchors.topMargin: view.theme.px(12)
        anchors.bottom: foot.top
        anchors.bottomMargin: view.theme.px(12)
        x: view.pad
        width: parent.width - x * 2
        visible: view.screen === "match" || view.screen === "done"
        view: view
        theme: view.theme
      }

      // The bottom bar: the way back, what the step says, and the way on.
      Item {
        id: foot
        anchors.bottom: parent.bottom
        anchors.bottomMargin: view.theme.px(14)
        x: view.pad
        width: parent.width - x * 2
        height: view.theme.px(44)
        visible: view.screen !== "" && view.screen !== "browse"

        readonly property var selection: view.screen === "search" && view.searchShown ? GlobalSearch.current(view.searchShown, view.searchCursor) : null
        readonly property string say: {
          switch (view.screen) {
            case "from":
              const s = view.froms[view.listCursor]
              return s ? s.name + " · " + s.manga.length + " manga in library" : ""
            case "select": return view.selected.length === 1 ? "Single migration — next: choose target sources" : "Source migration — next: choose target sources"
            case "targets":
              const n = view.targets.length
              return n ? n + (n === 1 ? " target source saved for migration" : " target sources saved for migration · searched in priority order") : "Choose at least one target source"
            case "search": return view.note || (selection ? "Selected: " + selection.title + " on " + Migrate.nameParts(view.searchShown.groups[view.searchCursor.row].source.name).name : "")
            case "match": return "Options: " + Migrate.flagText(view.prefs)
            case "done":
              const gone = view.listed.reduce(function(sum, r) { return sum + (r.result ? r.result.deleted : 0) }, 0)
              return gone ? gone + (gone === 1 ? " old downloaded chapter removed" : " old downloaded chapters removed") : ""
          }
          return ""
        }

        Rectangle {
          width: parent.width
          height: 1
          color: view.theme.borderSubtle
        }

        Act {
          id: footBack
          anchors.left: parent.left
          anchors.bottom: parent.bottom
          visible: view.screen !== "done"
          text: view.screen === "from" ? "Cancel" : view.screen === "match" ? "Stop" : view.screen === "search" ? (view.manualId === -1 ? "Back to sources" : "Back to matches") : "Back"
          command: "migrate.leave"
        }

        Row {
          x: view.screen === "done" ? 0 : Math.max(footBack.width + view.theme.px(12), (parent.width - width) / 2)
          anchors.bottom: parent.bottom
          height: view.theme.px(34)
          spacing: view.theme.px(10)

          Badge {
            anchors.verticalCenter: parent.verticalCenter
            theme: view.theme
            text: view.screen === "select" && view.selected.length ? view.selected.length + " selected" : ""
          }

          Label {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, foot.width - footBack.width - footNext.width - view.theme.px(140))
            text: foot.say
            color: view.screen === "search" && view.noteFailed && view.note ? view.theme.urgent : view.theme.textSecondary
          }
        }

        Label {
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: view.theme.px(34)
          verticalAlignment: Text.AlignVCenter
          visible: view.screen === "match"
          text: view.settled ? "" : "Migrate all enables when search finishes"
          color: view.theme.textMuted
        }

        Act {
          id: footNext
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          visible: view.screen !== "match"
          once: true
          variant: "primary"
          showKey: true
          disabled: view.screen === "from" ? !view.froms.length
            : view.screen === "select" ? !view.selected.length
            : view.screen === "targets" ? !view.targets.length
            : view.screen === "search" ? foot.selection === null || view.note !== "" && !view.noteFailed
            : false
          text: ({ from: "Select manga", select: "Continue", targets: view.single ? "Continue" : "Continue to options", search: "Choose target", done: "Done" })[view.screen] || ""
          command: view.screen === "done" ? "migrate.back" : "migrate.open"
        }
      }

      // Over the screen under a panel.
      Rectangle {
        anchors.fill: parent
        visible: view.panel
        color: view.theme.scrim

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.AllButtons
          hoverEnabled: true
          onWheel: function(wheel) { wheel.accepted = true }
        }
      }

      Loader {
        id: panelLoader
        anchors.fill: parent
        active: view.panel
        sourceComponent: MigratePanel {
          view: view
          theme: view.theme
        }
      }
    }
  }

  Loader {
    id: browseLoader
    anchors.fill: parent
    active: view.step === "browse"
    sourceComponent: BrowseView {
      alone: true
      active: true
      theme: view.theme
      config: view.config
      configPath: view.configPath
      showNsfw: view.showNsfw
      keyScope: view.keyScope
      blocked: view.blocked || editing !== ""
      onKey: function(event) { view.key(event) }
      onEditEnded: view.editEnded()
      onClosed: view.go("search")
      onOpenManga: function(mangaId) {
        const m = gridItems[gridCursor]
        const source = listing.source
        view.go("search")
        view.choose(m, source)
      }
    }
  }
}
