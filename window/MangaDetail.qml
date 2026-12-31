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
import "Overlays.js" as Overlays
import "Reader.js" as Reader
import "Scan.js" as Scan

// A manga's detail over the view that opened it, Library or Browse: the
// hero (cover, details, Related) and the chapters, filtered and sorted as the manga's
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
  readonly property string coverKey: coverAccent && coverBox ? coverBox.imageUrl : ""
  readonly property string accent: coverKey && accents[coverKey] ? accents[coverKey] : theme.accent
  // A picked color was read against one background.
  readonly property string themeBg: theme.palette.background
  readonly property string coverFile: coverAccent && coverBox ? coverBox.fileUrl : ""
  onThemeBgChanged: { accents = ({}); accentWant() }
  onCoverFileChanged: accentWant()
  function accentWant() {
    var url = coverBox ? coverBox.loadedUrl : ""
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
  onShownIdChanged: {
    descOpen = false
    if (page.item) (page.item as PageBody).scroller.contentY = 0
  }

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
  // The open field's text.
  property string fieldText: ""
  // The panel that shows, "" for none.
  readonly property string panel: writing ? "notes" : coverEditing ? "cover" : intervalEditing ? "interval" : dupesOpen ? "duplicates" : picking ? "categories" : optionsOpen ? "options" : downloadsOpen ? "downloads" : ""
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
  // The Back button's text: the view the page lies on.
  property string backLabel: "Back"
  // The scope a click's key runs in (Commands.press), and the item that holds the tooltips.
  readonly property string ownScope: Overlays.mangaScope(view)
  property string keyScope: ownScope
  property Item tipLayer: null
  readonly property var manga: detail ? detail.manga : null
  // A local manga has nothing to download or delete.
  readonly property bool offered: Downloads.offered(manga)
  readonly property bool selecting: anchor >= 0 || picked !== null
  readonly property var pickedIds: Chapters.idSet(picked)
  // Under A or I the cursor changes nothing here, so a held j counts no list.
  readonly property int selectedCount: picked ? Chapters.marked(shown, -1, -1, picked).length : anchor >= 0 ? Math.abs(cursor - anchor) + 1 : 0
  // The chapters as listed; cursor and anchor index it. detail.chapters
  // stays in source order, newest first, for the reader.
  // The chapter choices and the excluded scanlators, as Chapters.js takes them.
  property bool downloadedOnly: false
  readonly property var prefs: Object.assign({}, chapterPrefs.values, scanlatorPrefs.values)
  readonly property var shown: detail ? Chapters.apply(detail.chapters, prefs) : []
  readonly property var next: Chapters.nextUnread(shown, prefs)
  readonly property string resume: detail ? Chapters.resumeLabel(detail.chapters, next) : ""
  readonly property var optionRows: optionsOpen ? Chapters.rows(prefs, detail ? Chapters.scanlators(detail.chapters) : []) : []
  readonly property string counts: {
    if (!detail) return ""
    if (detail.state === "loading") return "Loading"
    const all = detail.chapters
    const count = function(test) { return all.filter(test).length }
    const parts = [all.length + (all.length === 1 ? " chapter" : " chapters"), count(function(c) { return !c.read }) + " unread", count(function(c) { return c.downloaded }) + " downloaded", (all.length - shown.length) + " hidden by the filter"]
    return parts.filter(function(p, i) { return i === 0 || p.indexOf("0 ") !== 0 }).join(" · ")
  }
  readonly property string categoryLine: !manga || !manga.inLibrary || !categories.length ? "" : categories.filter(function(c) { return view.manga.categories.indexOf(c.id) !== -1 }).map(function(c) { return c.name }).join(", ") || "Default"
  readonly property string libraryLabel: detail && detail.busy ? "Saving" : manga && manga.inLibrary ? "In library" : "Add to library"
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
  // A click on the "…": its menu (Menus.js) opens at x, y.
  signal toolMenuRequested(string kind, var context, real x, real y)
  // A click on a control whose command has no key here (runFromPointer).
  signal command(string id)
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

  onOpenChanged: if (open) page.active = true
  onCursorChanged: if (chapterList) chapterList.positionViewAtIndex(cursor, ListView.Contain)
  onRelatedCursorChanged: if (page.item) (page.item as PageBody).relatedRow.positionViewAtIndex(relatedCursor, ListView.Contain)
  // The Related row is the hero's last, and can lie below its edge.
  onRelatedFocusChanged: {
    if (!page.item) return
    const hero = (page.item as PageBody).scroller
    hero.contentY = relatedFocus ? Math.max(0, hero.contentHeight - hero.height) : 0
  }
  onRelatedShownChanged: if (!relatedShown) relatedFocus = false
  onConfigChanged: close()
  // A mark or a filter change can take rows away under the cursor.
  onShownChanged: {
    if (!shown.length) endSelect()
    else if (anchor >= 0) anchor = Math.min(anchor, shown.length - 1)
    cursor = Math.max(0, Math.min(shown.length - 1, cursor))
  }

  // An armed remove never outlives the look at it, nor a panel the pane's keys:
  // without them its field's Enter and Esc would go elsewhere.
  onFocusedChanged: if (!focused) {
    disarm()
    closePanels()
  }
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
    var row = chapterList ? chapterList.itemAtIndex(cursor) : null
    return row ? row.mapToItem(null, theme.fontSize, row.height) : view.mapToItem(null, theme.fontSize * 2, theme.fontSize * 4)
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  // fromSource: opened while browsing a source, so it refreshes once.
  function openManga(mangaId, fromSource) {
    closePanels()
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
    closePanels()
    disarm()
    endSelect()
    detailSeq++
    detail = null
    related = Browse.related(0)
  }

  // Each panel is about one manga, so none stays for the next.
  function closePanels() {
    dupes = []
    picking = false
    optionsOpen = false
    downloadsOpen = false
    endEdit()
  }

  function endSelect() {
    anchor = -1
    picked = null
  }

  // A click on a row, or on a control of it. The Related row lets the keys go.
  function point(index) {
    relatedFocus = false
    cursor = index
    poked()
  }

  // The Related row takes the keys; a chapter selection would keep them.
  function focusRelated(index) {
    endSelect()
    relatedFocus = true
    relatedCursor = index
  }

  // A click on a row's check box: the first starts the selection as v does,
  // the next put rows in and take them out.
  function check(index) {
    if (!selecting) {
      point(index)
      const event = Commands.press("manga.select", keyScope)
      if (event) key(event)
      else command("manga.select")
      return
    }
    picked = Chapters.toggleShown(shown, cursor, anchor, picked, shown[index].id)
    point(index)
    if (!picked.length) endSelect()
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
    var text = fieldText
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
    var made = Browse.setCoverPayload(detail, fieldText, Quickshell.env("HOME"))
    if (made.error) {
      coverNote = made.error
      return
    }
    coverNote = "Setting"
    sendCover(made.payload, "Cover set")
  }

  // Saves the interval field (#440); the detail reads the new next update back.
  function setInterval() {
    var made = Browse.intervalPayload(detail, fieldText)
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
        notesNote = ""
        if (manga) writing = true
        break
      case "manga.setCover":
        coverNote = ""
        if (manga) coverEditing = true
        break
      case "manga.interval":
        intervalNote = ""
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
        var n = Chapters.count(fieldText)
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
        if (relatedShown) focusRelated(relatedCursor)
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
    hoverEnabled: true
    onWheel: function(wheel) { wheel.accepted = true }
  }

  // Made at the first open, so start-up builds none of it, and kept.
  Loader {
    id: page
    anchors.fill: parent
    active: false
    sourceComponent: pageBody
  }
  readonly property Cover coverBox: page.item ? (page.item as PageBody).cover : null
  readonly property ListView chapterList: page.item ? (page.item as PageBody).list : null

  component PageBody: Item {
    property Cover cover
    property ListView list
    property ListView relatedRow
    property Flickable scroller
  }

  // A labeled button of the page.
  component Act: Button {
    theme: view.theme
    height: view.theme.px(36)
    scope: view.keyScope
    tipLayer: view.tipLayer
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.command(id) }
  }

  component Tile: IconButton {
    theme: view.theme
    restFill: theme.surface
    restBorder: theme.borderSubtle
    scope: view.keyScope
    tipLayer: view.tipLayer
    onKey: function(event) { view.key(event) }
    onRun: function(id) { view.command(id) }
  }

  component MoreTile: Tile {
    id: moreTile
    icon: "more"
    tip: "More"
    onClicked: {
      const at = moreTile.mapToItem(null, 0, height + 4)
      view.toolMenuRequested("manga", { inLibrary: !!view.manga && view.manga.inLibrary, related: view.relatedShown, interval: view.releasePeriod }, at.x, at.y)
    }
  }

  component Line: Text {
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    visible: text !== ""
    color: view.theme.textSecondary
    font.family: view.theme.fontFamily
    font.pixelSize: view.theme.px(12)
  }

  component Pill: Rectangle {
    id: pill
    property string text: ""
    property color ink: view.theme.textPrimary
    visible: text !== ""
    width: pillText.width + view.theme.px(22)
    height: view.theme.px(26)
    radius: height / 2
    color: Qt.alpha(view.theme.elevated, 0.8)
    border.width: 1
    border.color: view.theme.borderSubtle

    Text {
      id: pillText
      textFormat: Text.PlainText
      anchors.centerIn: parent
      width: Math.min(implicitWidth, view.theme.px(240))
      elide: Text.ElideRight
      text: pill.text
      color: pill.ink
      font.family: view.theme.fontFamily
      font.pixelSize: view.theme.px(12)
      font.weight: Font.Medium
    }
  }

  Component {
    id: pageBody

    PageBody {
      id: body
      cover: coverItem
      list: chapters
      relatedRow: relatedList
      scroller: hero

      // The hero stands beside the chapters where the page is too short for
      // both; there, and in the pane, it is narrow.
      readonly property bool beside: !view.pane && height < view.theme.px(600)
      readonly property bool narrow: view.pane || beside
      // A pane too short for its cover shows it small.
      readonly property bool low: view.pane && height < view.theme.px(600)
      readonly property bool wide: width >= view.theme.px(1000)
      readonly property real pad: view.theme.px(view.pane ? 12 : wide ? 32 : 20)
      readonly property real heroTop: view.pane ? pad : topBar.y + topBar.height + view.theme.px(16)
      readonly property real barHeight: view.theme.px(view.pane ? 44 : 52)
      readonly property real listGap: view.theme.px(8)
      // The chapters keep five rows, whatever the hero holds.
      readonly property real room: height - heroTop - barHeight - listGap * 2 - 5 * view.theme.px(view.pane ? 40 : 48)

      // The backdrop: the cover decoded tiny and drawn large, so it blurs with
      // no shader and no layer, fading into the canvas.
      Item {
        width: parent.width
        height: view.theme.px(420)
        visible: !view.pane
        clip: true

        Image {
          anchors.fill: parent
          source: view.pane || !view.manga ? "" : coverItem.fileUrl
          sourceSize.width: 32
          sourceSize.height: 48
          fillMode: Image.PreserveAspectCrop
          smooth: true
          asynchronous: true
        }

        Rectangle {
          anchors.fill: parent
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(view.theme.canvas, 0.72) }
            GradientStop { position: 0.45; color: Qt.alpha(view.theme.canvas, 0.5) }
            GradientStop { position: 1; color: Qt.alpha(view.theme.canvas, 0.62) }
          }
        }

        Rectangle {
          anchors.fill: parent
          gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(view.theme.canvas, 0.25) }
            GradientStop { position: 0.62; color: Qt.alpha(view.theme.canvas, 0.68) }
            GradientStop { position: 1; color: view.theme.canvas }
          }
        }
      }

      Item {
        id: topBar
        x: body.pad
        y: view.theme.px(16)
        width: parent.width - body.pad * 2
        height: view.theme.px(34)
        visible: !view.pane

        Act {
          height: parent.height
          radius: height / 2
          icon: "back"
          text: view.backLabel
          tip: "Back"
          command: "manga.back"
        }

        Row {
          anchors.right: parent.right
          spacing: view.theme.px(8)

          Tile { icon: "reload"; tip: "Refresh from the source"; command: "manga.refresh" }
          Tile { icon: "external"; tip: "Open in the browser"; command: "manga.openWeb" }
          Tile { icon: "link"; tip: "Copy the link"; command: "manga.copyLink" }
          MoreTile {}
        }
      }

      Flickable {
        id: hero
        x: body.pad
        y: body.heroTop
        width: body.beside ? Math.round((parent.width - body.pad * 3) * 0.44) : parent.width - body.pad * 2
        height: body.beside ? parent.height - y - body.listGap : Math.max(0, Math.min(contentHeight, body.room))
        contentHeight: heroBody.height
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Item {
          id: heroBody
          // Room at the right for the scroll bar.
          width: hero.width - (hero.interactive ? view.theme.px(10) : 0)
          height: relatedBox.visible ? relatedBox.y + relatedBox.height : Math.max(coverItem.height, details.y + details.height)

          Cover {
            id: coverItem
            width: view.theme.px(body.low ? 48 : body.narrow ? 82 : body.wide ? 212 : 172)
            height: view.theme.px(body.low ? 72 : body.narrow ? 122 : body.wide ? 318 : 258)
            theme: view.theme
            config: view.config
            source: view.manga ? view.manga.cover : ""
            title: view.manga ? view.manga.title : ""
            card: true
            masked: true
            corner: view.theme.px(view.pane ? 8 : 12)
          }

          Column {
            id: head
            anchors.left: coverItem.right
            anchors.leftMargin: view.theme.px(body.narrow ? 12 : 28)
            anchors.right: parent.right
            spacing: view.theme.px(body.narrow ? 4 : 10)

            Flow {
              width: parent.width
              spacing: view.theme.px(8)
              visible: !body.narrow && view.manga !== null

              Pill { text: view.manga ? view.manga.status : ""; ink: view.theme.download }
              Pill { text: view.manga ? view.manga.source : "" }

              // The release label also opens its field.
              Clickable {
                id: release
                theme: view.theme
                visible: releaseText.text !== ""
                width: releaseText.implicitWidth + view.theme.px(16)
                height: view.theme.px(26)
                radius: view.theme.px(6)
                tip: "Change the update interval"
                tipLayer: view.tipLayer
                command: "manga.interval"
                scope: view.keyScope
                onKey: function(event) { view.key(event) }
                onRun: function(id) { view.command(id) }

                Text {
                  id: releaseText
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  text: Browse.releaseLabel(view.manga, view.releasePeriod).replace("   ", " · ")
                  color: release.hovered ? view.theme.textPrimary : view.theme.textSecondary
                  font.family: view.theme.fontFamily
                  font.pixelSize: view.theme.px(12)
                }
              }
            }

            Item {
              width: parent.width
              height: title.height

              Text {
                id: title
                textFormat: Text.PlainText
                width: parent.width - (backToGrid.visible ? backToGrid.width + view.theme.px(6) : 0)
                wrapMode: Text.Wrap
                maximumLineCount: body.low ? 2 : body.narrow ? 3 : 2147483647
                elide: body.narrow ? Text.ElideRight : Text.ElideNone
                text: view.manga ? view.manga.title : "Loading"
                color: view.theme.textPrimary
                font.family: view.theme.fontFamily
                // A long light novel title leaves the buttons in view.
                font.pixelSize: view.theme.px(body.narrow ? 15 : text.length > 80 ? 20 : body.wide ? 28 : 24)
                font.weight: Font.Bold
              }

              // Ctrl+Left: the keys go back, and the pane stays.
              Tile {
                id: backToGrid
                anchors.right: parent.right
                width: view.theme.px(26)
                height: width
                visible: view.pane && view.focused
                icon: "back"
                iconSize: view.theme.px(14)
                tip: "Back to the " + view.paneBack
                command: "manga.paneBack"
              }
            }

            Line {
              width: parent.width
              font.pixelSize: view.theme.px(body.narrow ? 12 : 14)
              maximumLineCount: body.narrow ? 1 : 3
              elide: Text.ElideRight
              text: {
                if (!view.manga) return ""
                const people = [view.manga.author, view.manga.artist].filter(function(p, i, all) { return p && all.indexOf(p) === i }).join(", ")
                return [people, body.narrow ? "" : view.categoryLine].filter(function(s) { return s }).join("   ·   ")
              }
            }

            Line {
              width: parent.width
              visible: body.narrow && !body.low && text !== ""
              maximumLineCount: 1
              elide: Text.ElideRight
              color: view.theme.textMuted
              text: view.manga ? [view.manga.status, view.manga.source].filter(function(s) { return s }).join(" · ") : ""
            }

            Line {
              width: parent.width
              visible: body.narrow && !body.low && text !== ""
              maximumLineCount: 1
              elide: Text.ElideRight
              color: view.theme.textMuted
              text: view.categoryLine
            }
          }

          Column {
            id: details
            x: body.narrow ? 0 : head.x
            y: body.narrow ? Math.max(coverItem.height, head.height) + view.theme.px(body.low ? 8 : 12) : head.height + view.theme.px(16)
            width: parent.width - x
            spacing: view.theme.px(body.low ? 8 : 12)

            Flow {
              width: parent.width
              spacing: view.theme.px(8)
              visible: !body.narrow

              Act {
                variant: "primary"
                height: view.theme.px(40)
                visible: view.resume !== ""
                width: Math.min(implicitWidth, parent.width)
                icon: "play"
                text: view.resume
                tip: "Read the next unread chapter"
                command: "manga.resume"
              }

              Act {
                height: view.theme.px(40)
                icon: "heart"
                text: view.libraryLabel
                selected: !!view.manga && view.manga.inLibrary
                disabled: !view.manga || view.detail.busy
                tip: selected ? "Remove from the library" : "Add to the library"
                command: "manga.library"
              }

              Act { height: view.theme.px(40); icon: "tag"; text: "Categories"; tip: "Categories"; command: "manga.categories" }
              Act { height: view.theme.px(40); icon: "tracking"; text: "Tracking"; tip: "Tracking"; command: "manga.track" }
              Act { height: view.theme.px(40); visible: view.offered; icon: "downloads"; text: "Download"; tip: "Download chapters"; command: "manga.downloads" }
              Act { height: view.theme.px(40); icon: "notes"; text: "Notes"; tip: "Write notes"; command: "manga.notes" }
            }

            Row {
              id: resumeRow
              visible: body.narrow && (view.pane || view.resume !== "")
              spacing: view.theme.px(6)

              Act {
                id: resumeButton
                variant: "primary"
                readonly property real most: details.width - (openPage.visible ? openPage.width + resumeRow.spacing : 0)
                // "Resume ch. N" where "Resume chapter N" does not fit.
                readonly property bool fits: full.advanceWidth + view.theme.px(14 + 28 + 10) <= most
                visible: view.resume !== ""
                width: view.pane ? most : Math.min(implicitWidth, most)
                icon: "play"
                text: fits ? view.resume : view.resume.replace(/^Resume chapter /, "Resume ch. ")
                tip: "Read the next unread chapter"
                command: "manga.resume"

                TextMetrics {
                  id: full
                  font.family: view.theme.fontFamily
                  font.pixelSize: view.theme.px(13)
                  font.weight: Font.DemiBold
                  text: view.resume
                }
              }

              Act {
                id: openPage
                visible: view.pane
                text: "Open full page"
                tip: "Open full page"
                command: view.paneBack === "grid" ? "library.open" : view.paneBack + ".open"
              }
            }

            Row {
              id: tiles
              visible: body.narrow
              spacing: view.theme.px(view.pane ? 4 : 8)
              readonly property int count: (view.pane ? 9 : 5) - (view.offered ? 0 : 1)
              readonly property real tile: Math.min(view.theme.px(34), Math.floor((details.width - (count - 1) * spacing) / count))

              Tile {
                width: tiles.tile
                icon: "heart"
                selected: !!view.manga && view.manga.inLibrary
                disabled: !view.manga || view.detail.busy
                tip: selected ? "In library. Remove" : "Add to the library"
                command: "manga.library"
              }
              Tile { width: tiles.tile; icon: "tag"; tip: "Categories"; command: "manga.categories" }
              Tile { width: tiles.tile; icon: "tracking"; tip: "Tracking"; command: "manga.track" }
              Tile { width: tiles.tile; visible: view.offered; icon: "downloads"; tip: "Download chapters"; command: "manga.downloads" }
              Tile { width: tiles.tile; icon: "notes"; tip: "Notes"; command: "manga.notes" }
              Tile { width: tiles.tile; visible: view.pane; icon: "reload"; tip: "Refresh from the source"; command: "manga.refresh" }
              Tile { width: tiles.tile; visible: view.pane; icon: "external"; tip: "Open in the browser"; command: "manga.openWeb" }
              Tile { width: tiles.tile; visible: view.pane; icon: "link"; tip: "Copy the link"; command: "manga.copyLink" }
              MoreTile { width: tiles.tile; visible: view.pane }
            }

            // What the last command did or could not do, and what is wrong.
            Line {
              width: parent.width
              color: view.theme.urgent
              text: view.detail && view.detail.libraryError ? view.detail.libraryError : view.notice ? view.notice.title + ". " + view.notice.detail : ""
            }

            Line {
              width: parent.width
              color: view.theme.urgent
              text: view.detail ? Browse.sourceHelp(view.manga, view.detail.extension) : ""
            }

            Flow {
              width: parent.width
              spacing: view.theme.px(6)
              visible: !view.pane && genres.count > 0

              Repeater {
                id: genres
                model: view.manga && view.manga.genres ? view.manga.genres.split(", ") : []
                Pill {
                  required property string modelData
                  text: modelData
                  ink: view.theme.textSecondary
                }
              }
            }

            // Six lines until a click, four in the pane; then whole, and
            // scrolled once past a third of the view, so the chapters stay.
            Flickable {
              width: Math.min(parent.width, view.theme.px(760))
              height: Math.min(story.implicitHeight, view.descOpen ? view.height * 0.35 : story.implicitHeight)
              visible: story.text !== ""
              clip: true
              contentHeight: story.implicitHeight
              interactive: view.descOpen
              boundsBehavior: Flickable.StopAtBounds
              onContentHeightChanged: contentY = 0

              Text {
                id: story
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: view.descOpen ? 2147483647 : view.pane ? 4 : 6
                elide: Text.ElideRight
                lineHeight: 1.25
                text: view.manga ? view.manga.description : ""
                color: view.theme.textSecondary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(view.pane ? 12 : 13)

                MouseArea {
                  id: storyArea
                  anchors.fill: parent
                  enabled: story.truncated || view.descOpen
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: {
                    view.descOpen = !view.descOpen
                    view.poked()
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              visible: story.text !== "" && storyArea.enabled
              text: view.descOpen ? "Show less" : "Show more"
              color: view.accent
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(12)
              font.weight: Font.Medium

              MouseArea {
                anchors.fill: parent
                anchors.margins: -view.theme.px(4)
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  view.descOpen = !view.descOpen
                  view.poked()
                }
              }
            }

            Line {
              width: parent.width
              visible: view.pane && text !== ""
              maximumLineCount: 2
              elide: Text.ElideRight
              color: view.theme.textMuted
              text: view.manga ? view.manga.genres : ""
            }

            // Mihon's notes section, Markdown. maximumLineCount does not cap
            // Markdown, so the height does.
            Rectangle {
              width: Math.min(parent.width, notes.implicitWidth + view.theme.px(24), view.theme.px(760))
              height: notes.height + view.theme.px(16)
              visible: notes.text !== "" && !view.pane
              radius: view.theme.px(8)
              color: Qt.alpha(view.theme.bookmark, 0.1)
              border.width: 1
              border.color: Qt.alpha(view.theme.bookmark, 0.4)

              Text {
                id: notes
                x: view.theme.px(12)
                y: view.theme.px(8)
                width: Math.min(details.width, view.theme.px(760)) - view.theme.px(24)
                height: Math.min(implicitHeight, view.theme.px(108))
                clip: true
                wrapMode: Text.Wrap
                // Markdown, as Mihon shows notes; Browse.notesMarkdown keeps out images, HTML and links.
                textFormat: Text.MarkdownText
                text: view.manga ? Browse.notesMarkdown(view.manga.notes) : ""
                color: view.theme.bookmark
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(12)
              }
            }
          }

          // The source's suggestions, under the details. No row for a source
          // without them or an empty reply; one line for an error.
          Column {
            id: relatedBox
            y: Math.max(coverItem.height, details.y + details.height) + view.theme.px(20)
            width: parent.width
            visible: !view.pane && (view.relatedShown || relatedError.text !== "")
            spacing: view.theme.px(8)

            Line {
              id: relatedError
              width: parent.width
              color: view.theme.urgent
              text: Browse.relatedLine(view.related)
            }

            Item {
              width: parent.width
              height: view.theme.px(26)
              visible: view.relatedShown

              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Related"
                color: view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(15)
                font.weight: Font.DemiBold
              }

              Tile {
                anchors.right: parent.right
                width: view.theme.px(26)
                height: width
                visible: view.relatedFocus
                icon: "close"
                iconSize: view.theme.px(14)
                tip: "Back to the chapters"
                command: "manga.relatedClose"
              }
            }

            ListView {
              id: relatedList
              width: parent.width
              height: view.theme.px(182)
              visible: view.relatedShown
              orientation: ListView.Horizontal
              spacing: view.theme.px(12)
              clip: true
              model: view.related.items

              delegate: Item {
                id: suggestion
                required property var modelData
                required property int index
                readonly property bool current: view.relatedFocus && index === view.relatedCursor
                width: view.theme.px(100)
                height: relatedList.height

                Cover {
                  id: suggested
                  x: view.theme.px(4)
                  y: view.theme.px(4)
                  width: parent.width - view.theme.px(8)
                  height: width * 1.5
                  theme: view.theme
                  config: view.config
                  source: suggestion.modelData.cover
                  title: suggestion.modelData.title
                  current: suggestion.current
                }

                Text {
                  textFormat: Text.PlainText
                  anchors.top: suggested.bottom
                  anchors.topMargin: view.theme.px(8)
                  x: suggested.x
                  width: suggested.width
                  elide: Text.ElideRight
                  text: suggestion.modelData.title
                  color: suggestion.current ? view.accent : suggestion.modelData.inLibrary ? view.theme.textMuted : view.theme.textPrimary
                  font.family: view.theme.fontFamily
                  font.pixelSize: view.theme.px(12)
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: view.focusRelated(suggestion.index)
                  onDoubleClicked: {
                    view.focusRelated(suggestion.index)
                    view.key(Commands.enter())
                  }
                }
              }
            }
          }
        }
      }

      // The hero fades out where more of it lies below, and a bar shows how much.
      Rectangle {
        x: hero.x
        width: hero.width
        height: view.theme.px(body.low ? 10 : 32)
        y: hero.y + hero.height - height
        visible: hero.interactive && !hero.atYEnd
        gradient: Gradient {
          GradientStop { position: 0; color: Qt.alpha(view.theme.canvas, 0) }
          GradientStop { position: 1; color: Qt.alpha(view.theme.canvas, 0.8) }
        }
      }

      Rectangle {
        x: hero.x + hero.width - width
        y: hero.y + hero.visibleArea.yPosition * hero.height
        width: view.theme.px(4)
        height: Math.max(view.theme.px(20), hero.visibleArea.heightRatio * hero.height)
        radius: width / 2
        visible: hero.interactive
        color: Qt.alpha(view.theme.textMuted, 0.5)
      }

      ChapterBar {
        id: chapterBar
        x: body.beside ? hero.x + hero.width + body.pad : body.pad
        y: body.beside ? body.heroTop - view.theme.px(8) : hero.y + hero.height + body.listGap
        // An armed confirm is over what blocks the page.
        z: armed !== "" ? 2 : 0
        width: parent.width - x - body.pad
        height: body.barHeight
        theme: view.theme
        accent: view.accent
        narrow: body.narrow
        counts: view.counts
        selecting: view.selecting
        selected: view.selectedCount
        armed: view.deleting ? "delete" : view.removing ? "remove" : ""
        doomed: view.deleting ? view.deleting.length : 0
        offered: view.offered
        scope: view.keyScope
        tipLayer: view.tipLayer
        onKey: function(event) { view.key(event) }
        onRun: function(id) { view.command(id) }
      }

      Rectangle {
        anchors.top: chapterBar.bottom
        x: chapterBar.x
        width: chapterBar.width
        height: 1
        color: view.theme.borderSubtle
      }

      ListView {
        id: chapters
        anchors.top: chapterBar.bottom
        anchors.topMargin: view.theme.px(4)
        anchors.bottom: parent.bottom
        x: chapterBar.x
        width: chapterBar.width
        clip: true
        model: view.shown

        delegate: ChapterRow {
          id: row
          required property var modelData
          required property int index
          readonly property bool inRange: {
            if (!view.selecting) return false
            if (!view.picked) return index >= Math.min(view.cursor, view.anchor) && index <= Math.max(view.cursor, view.anchor)
            return view.pickedIds[modelData.id] === true
          }
          width: chapters.width
          theme: view.theme
          accent: view.accent
          narrow: view.pane
          name: Chapters.label(modelData.name, modelData.number, view.prefs.chapterDisplay)
          scanlator: modelData.scanlator
          date: modelData.date
          read: modelData.read
          bookmarked: modelData.bookmarked
          marker: Downloads.marker(modelData, view.queue)
          offered: view.offered
          current: index === view.cursor
          cursorColor: view.pane && !view.focused ? view.theme.cursorIdle : view.accent
          chosen: inRange
          selecting: view.selecting
          scope: view.keyScope
          tipLayer: view.tipLayer
          onPointed: view.point(index)
          onOpened: {
            view.point(index)
            view.key(Commands.enter())
          }
          onChecked: view.check(index)
          // A right click ends a chapter selection, so the menu's actions take
          // this chapter alone.
          onMenu: function(x, y) {
            view.endSelect()
            view.point(index)
            view.menuRequested(x, y)
          }
          onKey: function(event) { view.key(event) }
          onRun: function(id) { view.command(id) }
        }
      }

      // Under an open panel: a click outside it never reaches a chapter.
      MouseArea {
        anchors.fill: parent
        z: 1
        visible: view.panel !== "" || view.removing || view.deleting !== null
        hoverEnabled: true
        // Every button, so a right click opens no menu under it.
        acceptedButtons: Qt.AllButtons
        onClicked: view.disarm()
        onWheel: function(wheel) { wheel.accepted = true }
      }

      Loader {
        id: panelLoader
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: body.panelMargin
        z: 3
        sourceComponent: ({ notes: notesPanel, cover: coverPanel, interval: intervalPanel, duplicates: dupesPanel, categories: categoriesPanel, options: optionsPanel, downloads: downloadsPanel })[view.panel] || null
      }
      readonly property real panelMargin: view.theme.px(view.pane ? 10 : 24)
      // What a panel may take, and what is left of that under its header.
      function panelWidth(n) { return Math.min(view.theme.px(n), width - panelMargin * 2) }
      readonly property real panelRoom: height - panelMargin * 2 - view.theme.px(48 + 16)

      component Frame: Panel {
        theme: view.theme
        scope: view.keyScope
        tipLayer: view.tipLayer
        onKey: function(event) { view.key(event) }
        onRun: function(id) { view.command(id) }
      }

      // A panel with a field: its close button, as Cancel, sends Esc.
      component FieldFrame: Frame {
        id: frame
        // What the field takes, until note says how the save went.
        property string help: ""
        property string note: ""
        default property alias fields: slot.data
        onClosed: view.key(Commands.escape())

        Column {
          width: parent.width
          spacing: view.theme.px(12)

          Item {
            id: slot
            width: parent.width
            height: childrenRect.height
          }

          Line {
            width: parent.width
            color: frame.note !== "" ? view.theme.accentText : view.theme.textSecondary
            text: frame.note || frame.help
          }

          Row {
            spacing: view.theme.px(8)
            Button { theme: view.theme; text: "Save"; onClicked: view.key(Commands.enter()) }
            Button { theme: view.theme; text: "Cancel"; onClicked: view.key(Commands.escape()) }
          }
        }
      }

      component Input: TextInput {
        anchors.fill: parent
        verticalAlignment: TextInput.AlignVCenter
        color: view.theme.textPrimary
        selectionColor: view.theme.accentWash
        selectedTextColor: view.theme.textPrimary
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(13)
        Keys.onPressed: function(event) { view.key(event) }
        onTextChanged: view.fieldText = text
      }

      // The cover path field (e): an image file's path, as Settings takes a folder's.
      Component {
        id: coverPanel
        FieldFrame {
          width: body.panelWidth(520)
          title: "Set the cover"
          note: view.coverNote

          Field {
            theme: view.theme
            width: parent.width
            input: coverField
            placeholder: "Path of an image file"
            Input {
              id: coverField
              Component.onCompleted: { view.fieldText = ""; forceActiveFocus() }
            }
          }
        }
      }

      // The interval field (i, #440): days between library updates, 0 for automatic.
      Component {
        id: intervalPanel
        FieldFrame {
          width: body.panelWidth(400)
          title: "Update interval"
          help: "Days between updates, 0 for automatic"
          note: view.intervalNote

          Field {
            theme: view.theme
            width: parent.width
            input: intervalField
            Input {
              id: intervalField
              Component.onCompleted: {
                text = view.manga && view.manga.fetchInterval < 0 ? String(-view.manga.fetchInterval) : "0"
                selectAll()
                forceActiveFocus()
              }
            }
          }
        }
      }

      // The notes editor: Markdown as typed, shown rendered on the manga.
      Component {
        id: notesPanel
        FieldFrame {
          width: body.panelWidth(520)
          title: "Notes"
          help: "Shift+Enter starts a new line"
          note: view.notesNote

          Rectangle {
            width: parent.width
            height: Math.max(view.theme.px(60), Math.min(view.theme.px(200), body.panelRoom - view.theme.px(80)))
            radius: view.theme.px(6)
            color: view.theme.surface
            border.width: 2
            border.color: view.theme.accent

            Flickable {
              id: notesScroll
              anchors.fill: parent
              anchors.margins: view.theme.px(10)
              clip: true
              contentHeight: notesField.contentHeight

              TextEdit {
                id: notesField
                textFormat: TextEdit.PlainText
                width: notesScroll.width
                height: Math.max(notesScroll.height, contentHeight)
                wrapMode: TextEdit.Wrap
                color: view.theme.textPrimary
                selectionColor: view.theme.accentWash
                selectedTextColor: view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(13)
                onTextChanged: view.fieldText = text
                Component.onCompleted: {
                  text = view.manga.notes
                  view.fieldText = text
                  cursorPosition = length
                  forceActiveFocus()
                }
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
        }
      }

      // Mihon's download menu.
      Component {
        id: downloadsPanel
        DownloadMenu {
          width: body.panelWidth(360)
          theme: view.theme
          cursor: view.downloadsCursor
          counting: view.counting
          note: view.downloadsNote
          room: body.panelRoom
          scope: view.keyScope
          tipLayer: view.tipLayer
          onMoved: function(index) { view.downloadsCursor = index }
          onCounted: function(text) { view.fieldText = text }
          onClosed: view.endEdit()
          onKey: function(event) { view.key(event) }
          onRun: function(id) { view.command(id) }
        }
      }

      // The chapter filter and sort. A manga with many scanlators scrolls the
      // rows rather than run off.
      Component {
        id: optionsPanel
        Frame {
          width: body.panelWidth(360)
          title: "Filter & sort"
          closeCommand: "manga.optionsClose"

          Column {
            x: -view.theme.px(8)
            width: parent.width + view.theme.px(16)

            ListView {
              id: options
              width: parent.width
              height: Math.min(contentHeight, body.panelRoom - optionsNoteText.height)
              clip: true
              model: view.optionRows
              currentIndex: view.optionsCursor
              onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

              delegate: Column {
                id: option
                required property var modelData
                required property int index
                readonly property string kind: modelData.kind
                width: options.width

                Line {
                  visible: option.index === 0 || !view.optionRows[option.index - 1] || option.kind !== view.optionRows[option.index - 1].kind
                  x: view.theme.px(8)
                  topPadding: option.index === 0 ? 0 : view.theme.px(10)
                  bottomPadding: view.theme.px(4)
                  color: view.theme.textMuted
                  font.weight: Font.DemiBold
                  text: ({ filter: "Filter", scanlator: "Hide scanlators", sort: "Sort", display: "Chapter label", "default": "Default", reset: "Reset" })[option.kind]
                }

                OptionRow {
                  width: parent.width
                  theme: view.theme
                  mark: option.kind === "filter" || option.kind === "scanlator" ? "check" : option.kind === "sort" || option.kind === "display" ? "radio" : ""
                  value: ({ include: "on", exclude: "exclude", asc: "on", desc: "on", on: "on" })[option.modelData.state] || "off"
                  text: option.modelData.label
                  detail: ({ asc: "Ascending", desc: "Descending" })[option.modelData.state] || ""
                  current: option.index === view.optionsCursor
                  command: "manga.optionsChoose"
                  scope: view.keyScope
                  onClicked: view.optionsCursor = option.index
                  onKey: function(event) { view.key(event) }
                  onRun: function(id) { view.command(id) }
                }
              }
            }

            Line {
              id: optionsNoteText
              x: view.theme.px(8)
              width: parent.width - view.theme.px(16)
              height: visible ? implicitHeight : 0
              topPadding: view.theme.px(10)
              color: view.theme.accentText
              text: view.optionsNote
            }
          }
        }
      }

      Component {
        id: categoriesPanel
        Frame {
          width: body.panelWidth(320)
          title: "Categories"
          closeCommand: "manga.categoriesClose"

          Column {
            x: -view.theme.px(8)
            width: parent.width + view.theme.px(16)

            Line {
              id: pickNote
              x: view.theme.px(8)
              width: parent.width - view.theme.px(16)
              height: visible ? implicitHeight : 0
              bottomPadding: view.theme.px(8)
              text: view.manga && !view.manga.inLibrary ? "Add the manga to the library first" : view.categories.length ? "" : "No categories yet. Make one in the Library, under Edit categories."
            }

            ListView {
              id: pickList
              width: parent.width
              height: Math.min(contentHeight, body.panelRoom - pickNote.height)
              clip: true
              model: view.categories
              currentIndex: view.pickCursor
              onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

              delegate: OptionRow {
                required property var modelData
                required property int index
                width: pickList.width
                theme: view.theme
                mark: "check"
                value: view.manga !== null && view.manga.categories.indexOf(modelData.id) !== -1 ? "on" : "off"
                text: modelData.name
                current: index === view.pickCursor
                command: "manga.categoryToggle"
                scope: view.keyScope
                onClicked: view.pickCursor = index
                onKey: function(event) { view.key(event) }
                onRun: function(id) { view.command(id) }
              }
            }
          }
        }
      }

      // Mihon's DuplicateMangaDialog: open the library manga, migrate it to
      // this one, or add this one anyway.
      Component {
        id: dupesPanel
        Frame {
          width: body.panelWidth(480)
          title: "Possible duplicates"
          closeCommand: "manga.duplicatesClose"

          Column {
            width: parent.width
            spacing: view.theme.px(10)

            Line {
              id: dupesHead
              width: parent.width
              text: "You have manga in your library with a similar name."
            }

            ListView {
              id: dupeList
              width: parent.width
              height: Math.min(contentHeight, Math.max(view.theme.px(44), body.panelRoom - dupesHead.height - dupeActs.height - parent.spacing * 2))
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
                height: view.theme.px(44)
                radius: view.theme.px(6)
                color: current || dupeArea.containsMouse ? view.theme.activeFill : "transparent"
                border.width: current ? 2 : 0
                border.color: view.theme.accent

                MouseArea {
                  id: dupeArea
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: view.dupesCursor = dupe.index
                  onDoubleClicked: {
                    view.dupesCursor = dupe.index
                    view.key(Commands.enter())
                  }
                }

                Column {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.margins: view.theme.px(10)
                  anchors.verticalCenter: parent.verticalCenter

                  Line {
                    width: parent.width
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: dupe.modelData.title
                    color: view.theme.textPrimary
                    font.pixelSize: view.theme.px(13)
                  }

                  Line {
                    width: parent.width
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: [dupe.modelData.source, dupe.modelData.author, dupe.modelData.total + (dupe.modelData.total === 1 ? " chapter" : " chapters")].filter(function(t) { return t !== "" }).join(" · ")
                  }
                }
              }
            }

            Flow {
              id: dupeActs
              width: parent.width
              spacing: view.theme.px(8)

              Act { text: "Open"; command: "manga.duplicateOpen" }
              Act { text: "Migrate to this"; command: "manga.duplicateMigrate" }
              Act { text: "Add anyway"; command: "manga.addAnyway" }
              Act { text: "Cancel"; command: "manga.duplicatesClose" }
            }
          }
        }
      }
    }
  }
}
