pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "Session.js" as Session
import "Browse.js" as Browse
import "Downloads.js" as Downloads
import "Chapters.js" as Chapters
import "Commands.js" as Commands
import "Prefs.js" as Prefs
import "NextChapters.js" as NextChapters
import "Reader.js" as Reader
import "Scan.js" as Scan

// A manga's detail over the view that opened it, Library or Browse: cover
// and metadata beside the chapter list, filtered and sorted as the manga's
// chapter choices say (Chapters.js). It talks to the server itself;
// Browse.js decides. Main.qml forwards every "manga."
// command to run().
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property var detail: null
  property int cursor: 0
  // The user's categories, from the library; the checklist lists them.
  property var categories: []
  property bool picking: false

  // Cover accent (Scan.accent): the detail's accent from the cover, once per
  // cover URL ("" in the cache: the cover gave none). Off, nothing loads.
  property bool coverAccent: false
  property var accents: ({})
  readonly property string coverKey: coverAccent ? coverBox.imageUrl : ""
  readonly property string accent: coverKey && accents[coverKey] ? accents[coverKey] : theme.accent
  readonly property color selectedText: coverKey && accents[coverKey] ? accents[coverKey] : theme.selectedText
  // A picked color was read against one background.
  readonly property string themeBg: theme.palette.background
  readonly property string coverFile: coverAccent ? coverBox.fileUrl : ""
  onThemeBgChanged: { accents = ({}); accentWant() }
  onCoverFileChanged: accentWant()
  function accentWant() {
    var url = coverBox.loadedUrl
    if (coverFile === "" || !url || url in accents || !accentLoader.item) return
    (accentLoader.item as AccentProbe).scan(url, coverFile, themeBg)
  }
  function accentIn(url, color) {
    var add = {}
    add[url] = color
    accents = Object.assign({}, accents, add)
  }

  Loader {
    id: accentLoader
    active: view.coverAccent
    onLoaded: view.accentWant()
    sourceComponent: AccentProbe {}
  }

  component AccentProbe: Canvas {
    id: probe
    // Drawn, or it never becomes available; never seen.
    opacity: 0
    width: 256
    height: 256
    property var queue: []
    function scan(url, file, bg) {
      if (queue.some(function(q) { return q.url === url })) return
      queue = queue.concat([{ url: url, file: file, bg: bg, at: Date.now() }])
      if (available) start(queue[queue.length - 1])
    }
    function start(q) {
      q.at = Date.now()
      loadImage(q.file)
    }
    onAvailableChanged: if (available) queue.forEach(function(q) { probe.start(q) })
    onImageLoaded: done()
    // A file that never answers fails after 5 s, to the theme's accent.
    Timer {
      interval: 1000
      running: probe.available && probe.queue.length > 0
      repeat: true
      onTriggered: probe.done()
    }
    function done() {
      queue = queue.filter(function(q) {
        if (!isImageLoaded(q.file) && !isImageError(q.file) && Date.now() - q.at < 5000) return true
        var color = ""
        try {
          if (isImageLoaded(q.file)) {
            let px = getContext("2d").createImageData(q.file)
            color = Scan.accent(px.data, px.width, px.height, q.bg)
          }
        } catch (e) {
          color = ""
        }
        unloadImage(q.file)
        // Read against an old background: the theme changed meanwhile, so read it again.
        if (q.bg === view.themeBg) view.accentIn(q.url, color)
        else Qt.callLater(view.accentWant)
        return false
      })
    }
  }

  // The Library's pane (GLOSSARY.md): this view laid out narrow, beside the
  // grid, for the manga under the cursor. Everything else is the full page's.
  property bool pane: false
  // The pane holds the keys (Main.qml sets it; Overlays.js reads it).
  property bool focused: false
  // The pane's description, shown in full.
  property bool descOpen: false
  readonly property int shownId: detail ? detail.mangaId : -1
  onShownIdChanged: descOpen = false
  readonly property real pad: pane ? theme.fontSize : theme.fontSize * 2

  property int pickCursor: 0
  // -1, or the chapter where v started a selection.
  property int anchor: -1
  // null while v's range is the selection; else the chapter ids A or I chose.
  // An inverted selection is not always one contiguous range.
  property var picked: null
  // a on a manga in the library waits here, as the Library's remove confirm.
  property bool removing: false
  // The ids of the chapters whose downloads x waits to delete, in the same
  // scope, or null. Ids, so a reload under the confirm changes nothing.
  property var deleting: null
  // The download queue's items, for each chapter's marker.
  property var queue: []
  // Only the latest detail request may update it.
  property int detailSeq: 0
  // The library's manga (Model's entries): "save as default for every
  // manga" resets them, and adding checks them for duplicates.
  property var libraryManga: []
  readonly property var libraryIds: libraryManga.map(function(m) { return m.id })
  // The library manga a, adding, found with a similar title (Mihon's
  // possible duplicates); the panel shows while there is one.
  property var dupes: []
  property int dupesCursor: 0
  readonly property bool dupesOpen: dupes.length > 0
  property bool optionsOpen: false
  property int optionsCursor: 0
  property string optionsNote: ""
  // The download menu (Chapters.DOWNLOADS); counting: its number field is open.
  property bool downloadsOpen: false
  property int downloadsCursor: 0
  property bool counting: false
  property string downloadsNote: ""
  // The skipFiltered reader setting, which the download menu follows as Mihon's does.
  property bool skipFiltered: true
  // writing: the notes editor is open; notesNote says how its save went.
  property bool writing: false
  property string notesNote: ""
  // The cover path field is open (e); coverNote says what core made of the path.
  property bool coverEditing: false
  property string coverNote: ""
  // The interval field is open (i, #440); intervalNote says what core made of it.
  property bool intervalEditing: false
  property string intervalNote: ""
  // The release period setting, read on open: off hides the line and the key.
  property bool releasePeriod: true
  // The Save pages to setting, where S saves the cover as the reader saves a page.
  property string pageFolder: ""
  readonly property bool editing: counting || writing || coverEditing || intervalEditing
  // What the last o, y, Y or a cover command did, until the next manga command.
  property string note: ""
  // The source's suggestions (Browse.related), asked once the detail has
  // loaded. relatedFocus: s put the cursor on the Related row.
  property var related: Browse.related(0)
  property bool relatedFocus: false
  property int relatedCursor: 0
  readonly property bool relatedShown: related.state === "ok"

  readonly property bool open: detail !== null
  // Set by Main.qml for the Library/Updates/History pane: names the view Esc returns to.
  property string paneBack: "grid"
  readonly property var manga: detail ? detail.manga : null
  // A local manga has nothing to download or delete.
  readonly property bool offered: Downloads.offered(manga)
  readonly property bool selecting: anchor >= 0 || picked !== null
  // The chapters as listed; cursor and anchor index it. detail.chapters
  // stays in source order, newest first, for the reader.
  // The chapter choices and the excluded scanlators, as Chapters.js takes them.
  property bool downloadedOnly: false
  readonly property var prefs: Object.assign({}, chapterPrefs.values, scanlatorPrefs.values)
  readonly property var shown: detail ? Chapters.apply(detail.chapters, prefs) : []
  readonly property var next: Chapters.nextUnread(shown, prefs)
  readonly property string resume: detail ? Chapters.resumeLabel(detail.chapters, next) : ""
  readonly property var optionRows: optionsOpen ? Chapters.rows(prefs, detail ? Chapters.scanlators(detail.chapters) : []) : []
  readonly property var notice: detail ? Browse.notice(detail, configPath) : null
  readonly property string hint: deleting ? "x again to delete " + (deleting.length === 1 ? "the download" : deleting.length + " downloads") + "   esc keep   "
    : removing ? "a again to remove from the library   " + (offered ? "d also delete the downloads   " : "") + "esc keep   "
    : dupesOpen ? "j k move   enter open   M migrate to this   a add anyway   esc cancel   "
    : picking ? "j k move   space in or out   esc close   "
    : optionsOpen ? "j k move   enter change   esc close   "
    : downloadsOpen ? "j k move   enter download   esc close   "
    : relatedFocus ? "h l move   enter open   esc chapters   "
    : selecting ? (picked ? "j k move" : "j k extend") + "   A all   I invert   R read   u unread   b bookmark   " + (offered ? "d download   x delete download   " : "") + "esc end   "
    : (note ? note + "   " : "") + "j k chapters   enter read   R read   u unread   P read before   b bookmark   F filter & sort   " + (offered ? "d download   " : "") + "v select   A all   I invert   " + (offered ? "U download menu   x delete   " : "") + "D queue   " + (manga && manga.inLibrary ? "M migrate   " : "") + (manga && manga.inLibrary && releasePeriod ? "i interval   " : "") + (relatedShown ? "s related   " : "") + "c categories   t tracking   n notes   e cover   E reset cover   S save cover   C copy cover   o browser   y copy link   Y copy title   / search title   r refresh   esc " + (pane ? paneBack : "back") + "   "

  // A click in the pane: Main.qml gives it the keys.
  signal poked()
  // A right click on a chapter: the context menu opens at x, y (window
  // coordinates).
  signal menuRequested(real x, real y)
  signal libraryChanged(int mangaId, bool inLibrary)
  signal read(var chapters, int chapterId)
  // Main.qml's markChapters() applies it and answers with markReply().
  // action: "read", "unread" or "bookmark".
  signal mark(var chapters, string action, int mangaId)
  signal categorized()
  // A download request's reply, which carries the queue.
  signal downloads(var reply)
  // A double click sends Enter, a click on a key label its key, as typed.
  signal key(var event)
  // A text field closed; the window takes the keys back.
  signal editEnded()
  // The cover changed, so the library grid lists it again.
  signal coverSet()
  // Core has a new description, notes or update estimate, which the
  // Library's search reads.
  signal textsEdited()

  visible: open
  color: theme.background

  onCursorChanged: chapters.positionViewAtIndex(cursor, ListView.Contain)
  onRelatedCursorChanged: relatedList.positionViewAtIndex(relatedCursor, ListView.Contain)
  onRelatedShownChanged: if (!relatedShown) relatedFocus = false
  onConfigChanged: close()
  // A mark or a filter change can take rows away under the cursor.
  onShownChanged: {
    if (!shown.length) endSelect()
    else if (anchor >= 0) anchor = Math.min(anchor, shown.length - 1)
    cursor = Math.max(0, Math.min(shown.length - 1, cursor))
  }

  // An armed remove never outlives the look at it.
  onFocusedChanged: if (!focused) disarm()
  onVisibleChanged: if (!visible) disarm()

  function disarm() {
    removing = false
    deleting = null
  }

  PrefStore {
    id: chapterPrefs
    config: view.config
    table: Chapters.PREFS
    onFailed: function(reply) { view.optionsNote = reply.message || reply.state }
  }

  PrefStore {
    id: scanlatorPrefs
    config: view.config
    table: Chapters.SCANLATOR_PREFS
    onFailed: function(reply) { view.optionsNote = reply.message || reply.state }
  }

  // The download menu's last row (NextChapters.MENU_PREFS), global.
  PrefStore {
    id: menuPrefs
    config: view.config
    table: NextChapters.MENU_PREFS
  }

  // Menus.items()' ctx for the chapter under the cursor and the manga.
  function menuContext() {
    return { chapter: !!shown[cursor], previous: Chapters.previous(shown, cursor, prefs).length > 0, offered: offered, inLibrary: !!manga && manga.inLibrary }
  }

  // Where the keyboard's menu opens: the cursor's row, in window coordinates.
  function cursorCorner() {
    var row = chapters.itemAtIndex(cursor)
    return row ? row.mapToItem(null, theme.fontSize, row.height) : view.mapToItem(null, theme.fontSize * 2, theme.fontSize * 4)
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  // fromSource: opened while browsing a source, so it refreshes once.
  function openManga(mangaId, fromSource) {
    dupes = []
    disarm()
    endSelect()
    detail = Browse.detail(mangaId, fromSource)
    related = Browse.related(mangaId)
    relatedFocus = false
    relatedCursor = 0
    chapterPrefs.open(mangaId)
    scanlatorPrefs.open(mangaId)
    menuPrefs.load()
    send({ route: "meta.get", body: { scope: "global", keys: [Browse.RELEASE_META] } }, function(reply) {
      if (reply.state === "ok") view.releasePeriod = Browse.releaseOn(reply.data.metas)
    })
    cursor = 0
    optionsCursor = 0
    detailSeq++
    advance()
  }

  function close() {
    dupes = []
    picking = false
    optionsOpen = false
    downloadsOpen = false
    disarm()
    endEdit()
    endSelect()
    detailSeq++
    detail = null
    related = Browse.related(0)
  }

  function endSelect() {
    anchor = -1
    picked = null
  }

  // The chapters mark, bookmark, download and delete act on: the set A or I
  // made, else the v range, else the cursor. Hidden chapters never join.
  function markedChapters() {
    return Chapters.marked(shown, cursor, anchor, picked)
  }

  // After the reader: show what it marked read, on the chapter it left.
  function reread(chapterId) {
    if (!detail) return
    for (var i = 0; i < shown.length; i++) if (shown[i].id === chapterId) cursor = i
    reload()
  }

  // Reads the cached chapters again, as after a download finished.
  function reload() {
    if (!detail) return
    detailSeq++
    detail = Browse.reduceDetail(detail, { type: "reread" })
    advance()
  }

  function advance() {
    var payload = Browse.detailPayload(detail)
    if (!payload) {
      askRelated()
      return
    }
    var seq = detailSeq
    var cfg = config
    send(payload, function(reply) {
      // Before the guard: core applied it, whatever the detail shows now.
      if (payload.route === "manga.refresh" && reply.state === "ok") view.textsEdited()
      if (seq !== view.detailSeq) return
      view.detail = Browse.reduceDetail(view.detail, { type: "reply", reply: reply, config: cfg, now: Date.now() })
      view.advance()
    })
  }

  // Never before the detail has loaded, so it never slows the detail down.
  function askRelated() {
    if (pane) return
    var payload = Browse.relatedPayload(related, detail)
    if (!payload) return
    var mangaId = detail.mangaId
    var cfg = config
    related = Browse.reduceRelated(related, { type: "request" })
    send(payload, function(reply) {
      if (view.related.mangaId !== mangaId || view.related.state !== "loading" || view.config !== cfg) return
      view.related = Browse.reduceRelated(view.related, { type: "reply", reply: reply, config: cfg })
    })
  }

  // Matched by manga, not by request number: a refresh or Back while the
  // toggle is in flight must not strand it, since the server applies it.
  // force: add even with possible duplicates in the library.
  function toggleLibrary(force) {
    var payload = Browse.libraryPayload(detail)
    if (!payload) return
    if (!force && !manga.inLibrary) {
      dupes = Browse.duplicates(libraryManga, manga)
      dupesCursor = 0
      if (dupes.length) return
    }
    var mangaId = detail.mangaId
    var cfg = config
    detail = Browse.reduceDetail(detail, { type: "library-request" })
    send(payload, function(reply) {
      if (view.detail && view.detail.mangaId === mangaId && view.config === cfg) view.detail = Browse.reduceDetail(view.detail, { type: "library-reply", reply: reply })
      if (reply.state === "ok") view.libraryChanged(mangaId, Browse.libraryReply(reply))
    })
  }

  function downloadsLeft(items) {
    if (detail && items.some(function(i) { return i.mangaId === view.detail.mangaId })) reload()
  }

  function sendDownloads(payload) {
    endSelect()
    if (!payload) return
    var mangaId = detail.mangaId
    send(payload, function(reply) {
      if (view.detail && view.detail.mangaId === mangaId) view.detail = Browse.reduceDetail(view.detail, { type: "downloads-reply", reply: reply })
      view.downloads(reply)
    })
  }

  function sendMark(list, action) {
    endSelect()
    if (!list.length) return
    mark(list, action, detail.mangaId)
  }

  function chooseOption() {
    var row = optionRows[optionsCursor]
    optionsNote = ""
    if (!row) return
    if (row.kind === "reset") {
      resetChapterPrefs()
      return
    }
    if (row.kind !== "default") {
      (row.kind === "scanlator" ? scanlatorPrefs : chapterPrefs).set(Chapters.choose(prefs, row))
      return
    }
    chapterPrefs.saveDefault(row.id === "defaultAll" ? libraryIds : [])
    optionsNote = row.id === "defaultAll" ? "Saved as the default for every manga" : "Saved as the default"
  }

  // Drops this manga's filter, sort, direction and label choices, so it
  // follows the global defaults again, a later Save as default too. Excluded
  // scanlators stay.
  function resetChapterPrefs() {
    if (!detail) return
    var mangaId = detail.mangaId
    var cfg = config
    send(Prefs.loadPayload(Chapters.PREFS), function(reply) {
      if (!view.detail || view.detail.mangaId !== mangaId || view.config !== cfg) return
      if (reply.state !== "ok") {
        view.optionsNote = reply.message || reply.state
        return
      }
      // Through the store's queue, after the saves already sent; one still
      // waiting for this manga would undo the reset.
      var scope = Prefs.scope(mangaId)
      chapterPrefs.queue = chapterPrefs.queue.filter(function(e) { return e.scope !== scope })
      chapterPrefs.save(scope, "reset", Prefs.resetPayload(Chapters.PREFS, [mangaId]))
      chapterPrefs.values = Prefs.read(Chapters.PREFS, reply.data, Prefs.defaults(Chapters.PREFS))
      chapterPrefs.pump()
      view.optionsNote = "Reset to the defaults"
    })
  }

  // Remove, and when asked take the downloads off the disk first, as the
  // Library's remove confirm does.
  function removeFromLibrary(withDownloads) {
    removing = false
    if (!manga || !manga.inLibrary || detail.busy) return
    var payload = withDownloads && offered ? Downloads.removePayload(detail.chapters, queue) : null
    if (!payload) {
      toggleLibrary(false)
      return
    }
    var mangaId = detail.mangaId
    var cfg = config
    send(payload, function(reply) {
      view.downloads(reply)
      if (!view.detail || view.detail.mangaId !== mangaId || view.config !== cfg) return
      view.detail = Browse.reduceDetail(view.detail, { type: "downloads-reply", reply: reply })
      if (reply.state === "ok" && view.manga.inLibrary) view.toggleLibrary(false)
    })
  }

  function endEdit() {
    if (!editing) return
    counting = false
    writing = false
    coverEditing = false
    intervalEditing = false
    editEnded()
  }

  // Saved as manga meta, which sync maps to Mihon's notes.
  function saveNotes() {
    var mangaId = detail.mangaId
    var text = notesField.text
    var cfg = config
    notesNote = "Saving"
    send(Prefs.savePayload("notes", text, mangaId), function(reply) {
      if (reply.state === "ok") view.textsEdited()
      if (!view.detail || view.detail.mangaId !== mangaId || view.config !== cfg) return
      if (reply.state !== "ok") {
        view.notesNote = reply.message || reply.state
        return
      }
      view.endEdit()
      view.reload()
    })
  }

  // Sends a cover change (#437). The detail reads the manga again and the
  // library lists it again: core gives the new cover a new URL and grid file.
  function sendCover(payload, done) {
    var mangaId = detail.mangaId
    var cfg = config
    send(payload, function(reply) {
      if (reply.state === "ok") view.coverSet()
      if (!view.detail || view.detail.mangaId !== mangaId || view.config !== cfg) return
      if (reply.state !== "ok") {
        if (view.coverEditing) view.coverNote = reply.message || reply.state
        else view.note = "Cover not reset: " + (reply.message || reply.state)
        return
      }
      view.endEdit()
      view.note = done
      view.reload()
    })
  }

  function setCover() {
    var made = Browse.setCoverPayload(detail, coverField.text, Quickshell.env("HOME"))
    if (made.error) {
      coverNote = made.error
      return
    }
    coverNote = "Setting"
    sendCover(made.payload, "Cover set")
  }

  // Saves the interval field (#440); the detail reads the new next update back.
  function setInterval() {
    var made = Browse.intervalPayload(detail, intervalField.text)
    if (made.error) {
      intervalNote = made.error
      return
    }
    var mangaId = detail.mangaId
    var cfg = config
    intervalNote = "Saving"
    send(made.payload, function(reply) {
      if (reply.state === "ok") view.textsEdited()
      if (!view.detail || view.detail.mangaId !== mangaId || view.config !== cfg) return
      if (reply.state !== "ok") {
        view.intervalNote = reply.message || reply.state
        return
      }
      view.endEdit()
      view.note = "Interval saved"
      view.reload()
    })
  }

  onIntervalEditingChanged: {
    if (!intervalEditing) return
    intervalNote = ""
    intervalField.text = manga && manga.fetchInterval < 0 ? String(-manga.fetchInterval) : "0"
    intervalField.selectAll()
    intervalField.forceActiveFocus()
  }

  // S saves the cover shown, C copies it, as S and Y do a page in the
  // reader. The whole cover, not the grid's smaller copy, loads first.
  property string coverWanted: ""
  function coverAction(id) {
    if (!manga || !manga.cover) {
      note = "This manga has no cover"
      return
    }
    if (coverWanted || coverProcess.running) return
    if (coverImage.loadedUrl !== manga.cover || !coverImage.filePath) {
      coverWanted = id
      if (coverImage.url === manga.cover) coverImage.load()
      else coverImage.url = manga.cover
      return
    }
    var target = Reader.coverTarget(manga.title, pageFolder, Quickshell.env("HOME"), coverImage.contentType)
    if (id === "manga.saveCover") {
      coverProcess.done = "Saved to " + target.dir + "/" + target.name
      coverProcess.failed = "Saving failed"
      coverProcess.command = Reader.saveCommand(coverImage.filePath, target)
    } else {
      coverProcess.done = "Cover copied"
      coverProcess.failed = "Copying failed"
      coverProcess.command = Reader.copyCommand(coverImage.filePath, coverImage.contentType)
    }
    coverProcess.running = true
  }

  function coverIn() {
    var id = coverWanted
    coverWanted = ""
    if (!manga || coverImage.loadedUrl !== manga.cover) return
    if (coverImage.failed) note = "The cover did not load"
    else coverAction(id)
  }

  ServerImage {
    id: coverImage
    visible: false
    config: view.config
    hold: true
    keepIdle: false
    // Later: show() sets filePath before contentType, which names the file saved.
    onFilePathChanged: if (filePath && view.coverWanted) Qt.callLater(view.coverIn)
    onFailedChanged: if (failed && view.coverWanted) Qt.callLater(view.coverIn)
  }

  Process {
    id: coverProcess
    property string done: ""
    property string failed: ""
    stdout: StdioCollector {
      onStreamFinished: view.note = Reader.pageResult(text, coverProcess.done, coverProcess.failed)
    }
  }

  onCoverEditingChanged: {
    if (!coverEditing) return
    coverNote = ""
    coverField.text = ""
    coverField.forceActiveFocus()
  }

  // Queues what the menu row picks, and closes the menu, as Mihon's does.
  // A queued chapter counts as on its way, as Mihon's download state does.
  function downloadRow(row, n) {
    var list = Chapters.toDownload(detail.chapters, prefs, skipFiltered, row, n).filter(function(c) { return !Downloads.find(view.queue, c.id) })
    if (!list.length) {
      downloadsNote = "Nothing to download"
      return
    }
    downloadsOpen = false
    sendDownloads(Downloads.enqueuePayload(list))
  }

  onWritingChanged: {
    if (!writing) return
    notesNote = ""
    notesField.text = manga.notes
    notesField.cursorPosition = notesField.length
    notesField.forceActiveFocus()
  }

  function markReply(reply) {
    if (!detail) return
    detail = Browse.reduceDetail(detail, { type: "mark-reply", reply: reply })
    reload()
  }

  function toggleCategory() {
    var c = categories[pickCursor]
    var payload = c ? Browse.categoryPayload(detail, c.id) : null
    if (!payload) return
    var mangaId = detail.mangaId
    detail = Browse.reduceDetail(detail, { type: "library-request" })
    send(payload, function(reply) {
      if (view.detail && view.detail.mangaId === mangaId) view.detail = Browse.reduceDetail(view.detail, { type: "categories-reply", reply: reply })
      if (reply.state === "ok") view.categorized()
    })
  }

  function run(id) {
    note = ""
    // The confirms (scope manga-remove): x deletes the downloads it armed on;
    // a removes and d removes with downloads. Any other command only keeps them.
    if (deleting) {
      const doomed = deleting
      disarm()
      if (id === "manga.deleteDownload") sendDownloads(Downloads.removePayload(detail.chapters.filter(function(c) { return doomed.indexOf(c.id) !== -1 }), queue))
      return
    }
    if (removing) {
      removing = false
      if (id === "manga.library") removeFromLibrary(false)
      else if (id === "manga.removeWithDownloads" && offered) removeFromLibrary(true)
      return
    }
    switch (id) {
      case "manga.openWeb":
      case "manga.copyLink":
        if (!manga || !manga.url) note = "The server has no link for this manga"
        else if (id === "manga.openWeb") Quickshell.execDetached(["xdg-open", manga.url])
        else {
          Quickshell.execDetached(["wl-copy", "--", manga.url])
          note = "Link copied"
        }
        break
      case "manga.copyTitle":
        if (!manga) break
        Quickshell.execDetached(["wl-copy", "--", manga.title])
        note = "Title copied"
        break
      case "manga.categories":
        picking = true
        pickCursor = 0
        break
      case "manga.categoriesClose":
        picking = false
        break
      case "manga.categoryUp":
      case "manga.categoryDown":
        if (categories.length) pickCursor = Math.max(0, Math.min(categories.length - 1, pickCursor + (id === "manga.categoryUp" ? -1 : 1)))
        break
      case "manga.categoryToggle":
        toggleCategory()
        break
      case "manga.back":
        close()
        break
      case "manga.up":
      case "manga.down":
        if (shown.length) cursor = Math.max(0, Math.min(shown.length - 1, cursor + (id === "manga.up" ? -1 : 1)))
        break
      case "manga.read":
        var c = shown[cursor]
        if (c) read(detail.chapters, c.id)
        break
      case "manga.resume":
        if (next) read(detail.chapters, next.id)
        break
      case "manga.options":
        optionsOpen = true
        optionsCursor = Math.max(0, Math.min(optionRows.length - 1, optionsCursor))
        optionsNote = ""
        break
      case "manga.optionsClose":
        optionsOpen = false
        break
      case "manga.optionsUp":
      case "manga.optionsDown":
        optionsCursor = Math.max(0, Math.min(optionRows.length - 1, optionsCursor + (id === "manga.optionsUp" ? -1 : 1)))
        break
      case "manga.optionsChoose":
        chooseOption()
        break
      case "manga.library":
        if (manga && manga.inLibrary) {
          removing = true
          break
        }
        toggleLibrary(false)
        break
      case "manga.addAnyway":
        dupes = []
        toggleLibrary(true)
        break
      case "manga.duplicatesClose":
        dupes = []
        break
      case "manga.duplicatesUp":
      case "manga.duplicatesDown":
        dupesCursor = Math.max(0, Math.min(dupes.length - 1, dupesCursor + (id === "manga.duplicatesUp" ? -1 : 1)))
        break
      case "manga.duplicateOpen":
        openManga(dupes[dupesCursor].id, false)
        break
      case "manga.select":
        if (!shown.length) break
        picked = null
        anchor = cursor
        break
      case "manga.selectAll":
        if (!shown.length) break
        picked = Chapters.selectAll(shown)
        if (anchor < 0) anchor = cursor
        break
      case "manga.invert":
        if (!shown.length) break
        picked = Chapters.invertShown(shown, cursor, anchor, picked, selecting)
        if (anchor < 0) anchor = cursor
        break
      case "manga.selectEnd":
        endSelect()
        break
      case "manga.download":
        if (!offered) break
        sendDownloads(Downloads.enqueuePayload(markedChapters()))
        break
      case "manga.downloads":
        if (!offered) break
        downloadsOpen = true
        downloadsCursor = NextChapters.rowIndex(menuPrefs.values.downloadMenuManga)
        downloadsNote = ""
        break
      case "manga.downloadsClose":
        downloadsOpen = false
        break
      case "manga.downloadsUp":
      case "manga.downloadsDown":
        downloadsCursor = Math.max(0, Math.min(Chapters.DOWNLOADS.length - 1, downloadsCursor + (id === "manga.downloadsUp" ? -1 : 1)))
        downloadsNote = ""
        break
      case "manga.downloadsChoose":
        var row = Chapters.DOWNLOADS[downloadsCursor]
        downloadsNote = ""
        menuPrefs.set([{ key: "downloadMenuManga", value: NextChapters.rowKey(row) }])
        if (row.id === "next" && !row.count) counting = true
        else downloadRow(row, row.count)
        break
      case "manga.notes":
        if (manga) writing = true
        break
      case "manga.setCover":
        if (manga) coverEditing = true
        break
      case "manga.interval":
        if (manga && manga.inLibrary && releasePeriod) intervalEditing = true
        break
      case "manga.resetCover":
        if (manga) sendCover(Browse.resetCoverPayload(detail), "Cover reset to the source's")
        break
      case "manga.saveCover":
      case "manga.copyCover":
        coverAction(id)
        break
      case "manga.commit":
        if (writing) {
          saveNotes()
          break
        }
        if (coverEditing) {
          setCover()
          break
        }
        if (intervalEditing) {
          setInterval()
          break
        }
        var n = Chapters.count(downloadMenu.countText)
        if (!n) {
          downloadsNote = "Type a whole number above 0"
          break
        }
        endEdit()
        downloadRow(Chapters.DOWNLOADS[downloadsCursor], n)
        break
      case "manga.cancel":
        endEdit()
        break
      case "manga.deleteDownload":
        if (!offered) break
        const held = Downloads.removePayload(markedChapters(), queue)
        if (held) deleting = held.body.ids
        else endSelect()
        break
      case "manga.markRead":
      case "manga.markUnread":
        sendMark(markedChapters(), id === "manga.markRead" ? "read" : "unread")
        break
      case "manga.bookmark":
        sendMark(markedChapters(), "bookmark")
        break
      case "manga.markPrevious":
        sendMark(Chapters.previous(shown, cursor, prefs), "read")
        break
      case "manga.related":
        if (relatedShown) relatedFocus = true
        break
      case "manga.relatedClose":
        relatedFocus = false
        break
      case "manga.relatedLeft":
      case "manga.relatedRight":
        relatedCursor = Math.max(0, Math.min(related.items.length - 1, relatedCursor + (id === "manga.relatedLeft" ? -1 : 1)))
        break
      case "manga.relatedOpen":
        // As Browse opens a result: from a source, so it refreshes once.
        var chosen = related.items[relatedCursor]
        if (chosen) openManga(chosen.id, true)
        break
      case "manga.refresh":
        related = Browse.reduceRelated(related, { type: "retry" })
        detailSeq++
        detail = Browse.reduceDetail(detail, { type: "refresh" })
        advance()
        break
    }
  }

  // Over the view it opened from: a click never reaches the grid below.
  MouseArea {
    anchors.fill: parent
  }

  Cover {
    id: coverBox
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.margins: view.pad
    width: view.pane ? 104 : view.theme.fontSize * 16
    height: view.pane ? 156 : width * 1.5
    theme: view.theme
    config: view.config
    source: view.manga ? view.manga.cover : ""
    title: view.manga ? view.manga.title : ""
  }

  Column {
    id: info
    anchors.top: parent.top
    anchors.left: coverBox.right
    anchors.right: parent.right
    anchors.margins: view.pad
    spacing: view.theme.fontSize * 0.5

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      maximumLineCount: view.pane ? 3 : 2147483647
      elide: view.pane ? Text.ElideRight : Text.ElideNone
      text: view.manga ? view.manga.title : "Loading"
      color: view.theme.foreground
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontHeading
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== ""
      text: {
        if (!view.manga) return ""
        var people = [view.manga.author, view.manga.artist].filter(function(p, i, all) { return p && all.indexOf(p) === i })
        return people.join(", ")
      }
      color: view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSize
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      text: view.manga ? [view.manga.status, view.manga.source].filter(function(s) { return s }).join("   ") : ""
      color: view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== ""
      text: view.detail ? Browse.sourceHelp(view.manga, view.detail.extension) : ""
      color: view.theme.urgent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      maximumLineCount: view.pane ? 2 : 2147483647
      elide: view.pane ? Text.ElideRight : Text.ElideNone
      visible: text !== ""
      text: view.manga ? view.manga.genres : ""
      color: view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== "" && !view.pane
      text: Browse.releaseLabel(view.manga, view.releasePeriod)
      color: view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    HintBar {
      theme: view.theme
      scope: "manga"
      maxWidth: view.pane ? parent.width : Infinity
      text: !view.manga ? "" : view.detail.busy ? "saving" : view.manga.inLibrary ? "In library   a remove from library" : "a add to library"
      color: view.manga && view.manga.inLibrary ? view.accent : view.theme.foreground
      pixelSize: view.theme.fontSize
      onKey: function(event) { view.key(event) }
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== ""
      text: !view.manga || !view.manga.inLibrary || !view.categories.length ? "" : view.categories.filter(function(c) { return view.manga.categories.indexOf(c.id) !== -1 }).map(function(c) { return c.name }).join(", ") || "Default"
      color: view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== ""
      text: view.detail && view.detail.libraryError ? view.detail.libraryError : view.notice ? view.notice.title + ". " + view.notice.detail : ""
      color: view.theme.urgent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    // Six lines until a click; then whole, and scrolled once past a third of
    // the view, so the chapters stay.
    Flickable {
      width: parent.width
      height: Math.min(fullDesc.implicitHeight, view.descOpen ? view.height * 0.35 : fullDesc.implicitHeight)
      visible: !view.pane && fullDesc.text !== ""
      clip: true
      contentHeight: fullDesc.implicitHeight
      interactive: view.descOpen
      boundsBehavior: Flickable.StopAtBounds
      onContentHeightChanged: contentY = 0

      Text {
        id: fullDesc
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        maximumLineCount: view.descOpen ? 2147483647 : 6
        elide: Text.ElideRight
        text: view.manga ? view.manga.description : ""
        color: view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall

        MouseArea {
          anchors.fill: parent
          enabled: fullDesc.truncated || view.descOpen
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: view.descOpen = !view.descOpen
        }
      }
    }

    // Mihon's notes section, Markdown. maximumLineCount does not cap
    // Markdown, so the height does: long notes must leave the chapters room.
    Text {
      width: parent.width
      height: Math.min(implicitHeight, view.theme.fontSize * 9)
      clip: true
      visible: text !== "" && !view.pane
      wrapMode: Text.Wrap
      // Markdown, as Mihon shows notes; Browse.notesMarkdown keeps out images, HTML and links.
      textFormat: Text.MarkdownText
      text: view.manga ? Browse.notesMarkdown(view.manga.notes) : ""
      color: view.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }
  }

  // The source's suggestions, under the details. No row for a source
  // without them or an empty reply; one line for an error.
  Column {
    id: relatedBox
    anchors.top: (info.height > coverBox.height ? info : coverBox).bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: view.theme.fontSize * 2
    anchors.rightMargin: view.theme.fontSize * 2
    anchors.topMargin: visible ? view.theme.fontSize * 2 : 0
    height: visible ? implicitHeight : 0
    visible: !view.pane && (view.relatedShown || relatedError.text !== "")
    spacing: view.theme.fontSize * 0.5

    Text {
      id: relatedError
      textFormat: Text.PlainText
      width: parent.width
      elide: Text.ElideRight
      visible: text !== ""
      text: Browse.relatedLine(view.related)
      color: view.theme.urgent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Text {
      textFormat: Text.PlainText
      visible: view.relatedShown
      text: "Related"
      color: view.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    ListView {
      id: relatedList
      width: parent.width
      height: view.theme.fontSize * 11
      visible: view.relatedShown
      orientation: ListView.Horizontal
      spacing: view.theme.fontSize
      clip: true
      model: view.related.items

      delegate: Item {
        id: suggestion
        required property var modelData
        required property int index
        readonly property bool current: view.relatedFocus && index === view.relatedCursor
        width: view.theme.fontSize * 6
        height: relatedList.height

        Column {
          id: suggestionColumn
          width: parent.width
          spacing: view.theme.fontSize * 0.25

          Cover {
            width: parent.width
            height: width * 1.5
            theme: view.theme
            config: view.config
            source: suggestion.modelData.cover
            title: suggestion.modelData.title
            current: suggestion.current
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: suggestion.modelData.title
            color: suggestion.current ? view.accent : suggestion.modelData.inLibrary ? view.theme.muted : view.theme.foreground
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
          }
        }

        MouseArea {
          anchors.fill: parent
          onClicked: {
            view.relatedFocus = true
            view.relatedCursor = suggestion.index
          }
          onDoubleClicked: {
            view.relatedFocus = true
            view.relatedCursor = suggestion.index
            view.key(Commands.enter())
          }
        }
      }
    }
  }

  // The pane's description (a click shows it whole) and its count line
  // with the Resume button, where the full page has the related row and the
  // list's header.
  Column {
    id: paneBlock
    visible: view.pane
    anchors.top: (info.height > coverBox.height ? info : coverBox).bottom
    anchors.topMargin: view.pad * 0.5
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: view.pad
    anchors.rightMargin: view.pad
    spacing: view.theme.fontSize * 0.5

    Flickable {
      width: parent.width
      height: Math.min(descText.implicitHeight, view.descOpen ? view.height * 0.35 : descText.implicitHeight)
      visible: descText.text !== ""
      clip: true
      contentHeight: descText.implicitHeight
      interactive: view.descOpen
      boundsBehavior: Flickable.StopAtBounds

      Text {
        id: descText
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        maximumLineCount: view.descOpen ? 2147483647 : 4
        elide: Text.ElideRight
        text: view.manga ? view.manga.description : ""
        color: view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall

        MouseArea {
          anchors.fill: parent
          onClicked: {
            view.descOpen = !view.descOpen
            view.poked()
          }
        }
      }
    }

    Item {
      width: parent.width
      height: view.theme.fontSize * 2

      Text {
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.right: resumeButton.visible ? resumeButton.left : parent.right
        anchors.rightMargin: view.theme.fontSize
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        text: {
          if (!view.detail) return ""
          if (view.detail.state === "loading") return "Loading chapters"
          var hidden = view.detail.chapters.length - view.shown.length
          return [view.detail.chapters.length + " chapters", hidden ? hidden + " hidden" : ""].filter(function(s) { return s }).join("   ")
        }
        color: view.accent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      Rectangle {
        id: resumeButton
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: view.resume !== ""
        width: Math.min(resumeText.implicitWidth + view.theme.fontSize, parent.width * 0.7)
        height: resumeText.implicitHeight + view.theme.fontSize * 0.5
        color: view.accent

        Text {
          id: resumeText
          textFormat: Text.PlainText
          anchors.centerIn: parent
          width: parent.width - view.theme.fontSize
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          text: view.resume.replace(/^Resume chapter /, "Resume Ch.") + "  space"
          color: view.theme.background
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            view.poked()
            view.run("manga.resume")
          }
        }
      }
    }
  }

  ListView {
    id: chapters
    anchors.top: view.pane ? paneBlock.bottom : relatedBox.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.margins: view.pad
    clip: true
    model: view.shown

    header: Text {
      textFormat: Text.PlainText
      visible: !view.pane
      height: view.pane ? 0 : implicitHeight
      bottomPadding: view.theme.fontSize * 0.5
      text: {
        if (!view.detail) return ""
        if (view.detail.state === "loading") return "Loading chapters"
        var hidden = view.detail.chapters.length - view.shown.length
        return [view.detail.chapters.length + " chapters", hidden ? hidden + " hidden by the filter" : "", view.resume ? view.resume + ": space" : ""].filter(function(s) { return s }).join("   ")
      }
      color: view.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property bool current: index === view.cursor
      readonly property bool inRange: {
        if (!view.selecting) return false
        if (!view.picked) return index >= Math.min(view.cursor, view.anchor) && index <= Math.max(view.cursor, view.anchor)
        for (let i = 0; i < view.picked.length; i++) if (view.picked[i] === modelData.id) return true
        return false
      }
      readonly property string marker: Downloads.marker(modelData, view.queue)
      width: chapters.width
      height: view.theme.fontSize * 2
      // While selecting, the background marks the cursor and the bar the
      // selected rows, as in the Library.
      color: current ? view.theme.selected : "transparent"

      Rectangle {
        visible: row.inRange
        width: view.theme.fontSize * 0.25
        height: parent.height
        color: view.accent
      }

      MouseArea {
        anchors.fill: parent
        onClicked: {
          view.cursor = row.index
          view.poked()
        }
        onDoubleClicked: {
          view.cursor = row.index
          view.poked()
          view.key(Commands.enter())
        }
      }

      // A right click ends a chapter selection, so the menu's actions take
      // this chapter alone.
      TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: function(eventPoint) {
          view.endSelect()
          view.cursor = row.index
          view.poked()
          view.menuRequested(eventPoint.scenePosition.x, eventPoint.scenePosition.y)
        }
      }

      Text {
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.leftMargin: view.theme.fontSize * 0.5
        anchors.right: mark.left
        anchors.rightMargin: view.theme.fontSize
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        // Mihon marks a bookmark with an icon and the accent color.
        text: (row.modelData.bookmarked ? "★ " : "") + Chapters.label(row.modelData.name, row.modelData.number, view.prefs.chapterDisplay)
        color: row.current ? view.selectedText : row.modelData.read ? view.theme.muted : row.modelData.bookmarked ? view.accent : view.theme.foreground
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
      }

      Text {
        id: mark
        textFormat: Text.PlainText
        anchors.right: meta.left
        anchors.rightMargin: text ? view.theme.fontSize * 1.5 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: row.marker
        color: row.marker === "failed" ? view.theme.urgent : view.accent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      Text {
        id: meta
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: view.theme.fontSize * 0.5
        anchors.verticalCenter: parent.verticalCenter
        // The pane has no room for the scanlator.
        text: (view.pane ? [row.modelData.date] : [row.modelData.scanlator, row.modelData.date]).filter(function(s) { return s }).join("   ")
        color: view.theme.muted
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }
    }
  }

  // Under an open panel: a click outside it never reaches a chapter.
  MouseArea {
    anchors.fill: parent
    visible: view.optionsOpen || view.picking || view.downloadsOpen || view.writing || view.coverEditing || view.intervalEditing || view.dupesOpen || view.removing || view.deleting !== null
    // An armed confirm takes every button, so a right click opens no menu.
    acceptedButtons: view.removing || view.deleting !== null ? Qt.AllButtons : Qt.LeftButton
    onClicked: view.disarm()
  }

  // The cover path field (e): an image file's path, as Settings takes a folder's.
  Rectangle {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: Math.min(parent.width - view.theme.fontSize * 4, view.theme.fontSize * 44)
    height: coverColumn.height + view.theme.fontSize * 2
    visible: view.coverEditing
    color: Qt.alpha(view.theme.panel, 1)
    border.width: 1
    border.color: view.theme.panelBorder

    Column {
      id: coverColumn
      x: view.theme.fontSize
      y: view.theme.fontSize
      width: parent.width - view.theme.fontSize * 2
      spacing: view.theme.fontSize * 0.5

      Text {
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        text: "Cover image file" + (view.coverNote ? "   " + view.coverNote : "")
        color: view.theme.muted
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      TextInput {
        id: coverField
        width: parent.width
        clip: true
        color: view.theme.foreground
        selectionColor: view.theme.selected
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
        Keys.onPressed: function(event) { view.key(event) }
      }
    }
  }

  // The interval field (i, #440): days between library updates, 0 for automatic.
  Rectangle {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: Math.min(parent.width - view.theme.fontSize * 4, view.theme.fontSize * 44)
    height: intervalColumn.height + view.theme.fontSize * 2
    visible: view.intervalEditing
    color: Qt.alpha(view.theme.panel, 1)
    border.width: 1
    border.color: view.theme.panelBorder

    Column {
      id: intervalColumn
      x: view.theme.fontSize
      y: view.theme.fontSize
      width: parent.width - view.theme.fontSize * 2
      spacing: view.theme.fontSize * 0.5

      Text {
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        text: "Days between updates, 0 for automatic" + (view.intervalNote ? "   " + view.intervalNote : "")
        color: view.theme.muted
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      TextInput {
        id: intervalField
        width: parent.width
        clip: true
        color: view.theme.foreground
        selectionColor: view.theme.selected
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
        Keys.onPressed: function(event) { view.key(event) }
      }
    }
  }

  // The notes editor: Markdown as typed, shown rendered on the manga.
  Rectangle {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: Math.min(parent.width - view.theme.fontSize * 4, view.theme.fontSize * 44)
    height: Math.min(parent.height - view.theme.fontSize * 4, view.theme.fontSize * 20)
    visible: view.writing
    color: Qt.alpha(view.theme.panel, 1)
    border.width: 1
    border.color: view.theme.panelBorder

    Text {
      id: notesTitle
      textFormat: Text.PlainText
      x: view.theme.fontSize
      y: view.theme.fontSize
      width: parent.width - view.theme.fontSize * 2
      elide: Text.ElideRight
      text: "Notes" + (view.notesNote ? "   " + view.notesNote : "")
      color: view.theme.muted
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    Flickable {
      id: notesScroll
      anchors.top: notesTitle.bottom
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.margins: view.theme.fontSize
      clip: true
      contentHeight: notesField.contentHeight

      TextEdit {
        id: notesField
        textFormat: TextEdit.PlainText
        width: notesScroll.width
        wrapMode: TextEdit.Wrap
        color: view.theme.foreground
        selectionColor: view.theme.selected
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSize
        onCursorRectangleChanged: {
          if (cursorRectangle.y < notesScroll.contentY) notesScroll.contentY = cursorRectangle.y
          else if (cursorRectangle.y + cursorRectangle.height > notesScroll.contentY + notesScroll.height) notesScroll.contentY = cursorRectangle.y + cursorRectangle.height - notesScroll.height
        }
        // Shift+Enter is a new line; the window takes Enter (save) and Esc.
        Keys.onPressed: function(event) {
          if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ShiftModifier)) event.accepted = false
          else view.key(event)
        }
      }
    }
  }

  // Mihon's download menu.
  DownloadMenu {
    id: downloadMenu
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    visible: view.downloadsOpen
    width: Math.min(view.theme.fontSize * 30, view.width - view.theme.fontSize * 4)
    theme: view.theme
    cursor: view.downloadsCursor
    counting: view.counting
    note: view.downloadsNote
    onMoved: function(index) { view.downloadsCursor = index }
    onKey: function(event) { view.key(event) }
  }

  // The chapter filter and sort, drawn as the Library's panel.
  Rectangle {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    // The clamp binds only while the panel is open: bound all the time it costs +20 MB of peak VRAM at start-up.
    width: view.optionsOpen ? Math.min(view.theme.fontSize * 30, view.width - view.theme.fontSize * 4) : view.theme.fontSize * 30
    // A manga with many scanlators scrolls the rows rather than run off.
    height: Math.min(parent.height - view.theme.fontSize * 4, options.contentHeight + optionsNoteText.height + view.theme.fontSize * 2)
    visible: view.optionsOpen
    color: Qt.alpha(view.theme.panel, 1)
    border.width: 1
    border.color: view.theme.panelBorder

    ListView {
      id: options
      x: view.theme.fontSize
      y: view.theme.fontSize
      width: parent.width - view.theme.fontSize * 2
      height: parent.height - optionsNoteText.height - view.theme.fontSize * 2
      clip: true
      model: view.optionRows
      currentIndex: view.optionsCursor
      onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

      delegate: Column {
        id: option
        required property var modelData
        required property int index
        readonly property bool current: index === view.optionsCursor
        readonly property bool on: modelData.state !== "" && modelData.state !== "off"
        width: options.width

        Text {
          textFormat: Text.PlainText
          visible: option.index === 0 || !view.optionRows[option.index - 1] || option.modelData.kind !== view.optionRows[option.index - 1].kind
          topPadding: option.index === 0 ? 0 : view.theme.fontSize * 0.8
          text: ({ filter: "Filter", scanlator: "Scanlators (exclude)", sort: "Sort", display: "Chapter label", "default": "Default", reset: "Reset" })[option.modelData.kind]
          color: view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSmall
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          elide: Text.ElideRight
          text: ({ off: "[ ] ", include: "[+] ", exclude: "[-] ", "": "    ", asc: " ↑  ", desc: " ↓  ", on: " *  " })[option.modelData.state] + option.modelData.label
          color: option.current ? view.accent : option.on || option.modelData.kind === "default" ? view.theme.foreground : view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSize

          MouseArea {
            anchors.fill: parent
            onClicked: view.optionsCursor = option.index
            onDoubleClicked: {
              view.optionsCursor = option.index
              view.key(Commands.enter())
            }
          }
        }
      }
    }

    Text {
      id: optionsNoteText
      textFormat: Text.PlainText
      anchors.top: options.bottom
      x: options.x
      width: options.width
      height: text === "" ? 0 : implicitHeight
      topPadding: view.theme.fontSize * 0.8
      wrapMode: Text.Wrap
      text: view.optionsNote
      color: view.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }
  }

  Rectangle {
    id: picker
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: Math.min(view.theme.fontSize * 28, view.width - view.theme.fontSize * 4)
    height: Math.min(parent.height - view.theme.fontSize * 4, pickList.contentHeight + view.theme.fontSize * 2)
    visible: view.picking
    color: Qt.alpha(view.theme.panel, 1)
    border.width: 1
    border.color: view.theme.panelBorder

    ListView {
      id: pickList
      anchors.fill: parent
      anchors.margins: view.theme.fontSize
      clip: true
      model: view.categories
      currentIndex: view.pickCursor

      header: Text {
        textFormat: Text.PlainText
        width: pickList.width
        bottomPadding: view.theme.fontSize * 0.5
        wrapMode: Text.Wrap
        text: !view.manga || view.manga.inLibrary ? (view.categories.length ? "Categories" : "No categories yet. Press c in the Library to make one.") : "Add the manga to the library first: a"
        color: view.accent
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.fontSmall
      }

      delegate: Rectangle {
        id: pick
        required property var modelData
        required property int index
        readonly property bool current: index === view.pickCursor
        readonly property bool member: view.manga !== null && view.manga.categories.indexOf(modelData.id) !== -1
        width: pickList.width
        height: view.theme.fontSize * 2
        color: current ? view.theme.selected : "transparent"

        MouseArea {
          anchors.fill: parent
          onClicked: view.pickCursor = pick.index
          onDoubleClicked: {
            view.pickCursor = pick.index
            view.key(Commands.enter())
          }
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.leftMargin: view.theme.fontSize * 0.5
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: (pick.member ? "[x] " : "[ ] ") + pick.modelData.name
          color: pick.current ? view.selectedText : pick.member ? view.theme.foreground : view.theme.muted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.fontSize
        }
      }
    }
  }

  // Mihon's DuplicateMangaDialog: Enter opens the library manga, M
  // migrates it to this one, a adds this one anyway.
  Rectangle {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: view.theme.fontSize * 2
    width: Math.min(view.theme.fontSize * 40, view.width - view.theme.fontSize * 4)
    height: Math.min(parent.height - view.theme.fontSize * 4, dupesHead.height + dupeList.contentHeight + dupesHint.height + view.theme.fontSize * 3)
    visible: view.dupesOpen
    color: Qt.alpha(view.theme.panel, 1)
    border.width: 1
    border.color: view.theme.panelBorder

    Text {
      id: dupesHead
      textFormat: Text.PlainText
      x: view.theme.fontSize
      y: view.theme.fontSize
      width: parent.width - view.theme.fontSize * 2
      bottomPadding: view.theme.fontSize * 0.5
      wrapMode: Text.Wrap
      text: "Possible duplicates. You have manga in your library with a similar name."
      color: view.accent
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.fontSmall
    }

    ListView {
      id: dupeList
      anchors.top: dupesHead.bottom
      x: dupesHead.x
      width: dupesHead.width
      height: parent.height - dupesHead.height - dupesHint.height - view.theme.fontSize * 3
      clip: true
      model: view.dupes
      currentIndex: view.dupesCursor
      onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

      delegate: Rectangle {
        id: dupe
        required property var modelData
        required property int index
        readonly property bool current: index === view.dupesCursor
        width: dupeList.width
        height: dupeText.implicitHeight + view.theme.fontSize * 0.6
        color: current ? view.theme.selected : "transparent"

        MouseArea {
          anchors.fill: parent
          onClicked: view.dupesCursor = dupe.index
          onDoubleClicked: {
            view.dupesCursor = dupe.index
            view.key(Commands.enter())
          }
        }

        Column {
          id: dupeText
          anchors.left: parent.left
          anchors.leftMargin: view.theme.fontSize * 0.5
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: dupe.modelData.title
            color: dupe.current ? view.selectedText : view.theme.foreground
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSize
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: [dupe.modelData.source, dupe.modelData.author, dupe.modelData.total + (dupe.modelData.total === 1 ? " chapter" : " chapters")].filter(function(t) { return t !== "" }).join("   ")
            color: dupe.current ? view.selectedText : view.theme.muted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.fontSmall
          }
        }
      }
    }

    HintBar {
      id: dupesHint
      anchors.top: dupeList.bottom
      anchors.topMargin: view.theme.fontSize
      x: dupesHead.x
      maxWidth: dupesHead.width
      theme: view.theme
      text: "enter open   M migrate to this   a add anyway   esc cancel"
      scope: "manga-duplicates"
      color: view.theme.foreground
      pixelSize: view.theme.fontSmall
      onKey: function(event) { view.key(event) }
    }
  }
}
