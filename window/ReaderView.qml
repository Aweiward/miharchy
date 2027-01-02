pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "Chapters.js" as Chapters
import "Commands.js" as Commands
import "Downloads.js" as Downloads
import "Images.js" as Images
import "Menus.js" as Menus
import "Model.js" as Model
import "Session.js" as Session
import "Prefs.js" as Prefs
import "Reader.js" as Reader
import "ReaderHud.js" as ReaderHud
import "Scan.js" as Scan
import "Settings.js" as Settings

// The reader over the whole window. It fetches pages and saves the read
// state itself; Reader.js decides. Main.qml forwards every "reader."
// command to run().
Rectangle {
  id: view

  required property Theme theme
  property var config: null
  property string configPath: ""
  property var reader: null
  property string keyScope: "reader"
  property bool blocked: false
  property Item tipLayer: null
  property bool readerMenuOpen: false
  readonly property bool live: open && !blocked && !editing && keyScope === "reader"
  readonly property bool settingsLive: open && !blocked && panelOpen && keyScope === "reader-settings"
  readonly property bool chaptersLive: open && !blocked && chaptersOpen && keyScope === "reader-chapters"
  readonly property bool editLive: open && !blocked && editing && !panelOpen && !chaptersOpen && keyScope === "reader"
  property var presses: Menus.presses()
  // The Settings values: page fit, webtoon width, skips, delete after read.
  property var values: Settings.initial().values
  readonly property string pageFit: values.pageFit
  readonly property string webtoonWidth: values.webtoonWidth
  // The skips, as Chapters.readingOrder() takes them. A change lists the
  // chapters again at once.
  readonly property var skip: ({ read: values.skipRead, filtered: values.skipFiltered, dupe: values.skipDupe, downloaded: values.downloadedOnly === true })
  readonly property string skipKey: [skip.read, skip.filtered, skip.dupe, skip.downloaded].join()
  readonly property bool deleteBookmarked: values.deleteBookmarked === true
  // Dim pages, Color tint, Grayscale and Invert colors: Reader.look().
  readonly property var look: Reader.look(values)
  // What the chapter list comes from: { chapters, prefs }, the manga's
  // chapters newest first and its chapter choices.
  property var source: null
  // Only the latest start may set the chapter list.
  property int startSeq: 0
  // One reading-mode save at a time; m presses during it send the newest mode after it (#338).
  property bool modeSaving: false
  property var modeAgain: null // the manga id of a save that waits
  // The settings panel (s) and its cursor.
  property bool panelOpen: false
  property int panelCursor: 0
  property int panelTab: 0
  readonly property var panelRows: reader && panelOpen ? Reader.panelRows(reader, values, panelTab) : []
  readonly property var tapLegend: reader && panelOpen ? Reader.tapZoneGrid(reader.mode, values) : null
  // The in-reader chapter list (t) and its cursor.
  property bool chaptersOpen: false
  property int chaptersCursor: 0
  readonly property var chapterRows: reader && chaptersOpen ? ReaderHud.chapterEntries(reader.chapters, reader.index) : []
  onChapterRowsChanged: if (chaptersOpen && chapterRows.length > 0 && chaptersCursor >= chapterRows.length) chaptersCursor = chapterRows.length - 1
  // Auto-hiding HUD controls (ReaderHud.js): hidden while reading so nothing covers the page.
  // hudLoaded flips on the first HUD reveal of a reader session so opening the reader pays 0 ms for HUD widgets.
  property var hudState: ReaderHud.initial()
  property bool hudLoaded: false
  property int hudTapSeq: 0
  readonly property bool hudShown: open && hudState.shown
  readonly property bool hudArmed: hudShown && hudState.armed
  onHudShownChanged: {
    if (hudShown && !hudLoaded) hudLoaded = true
    if (!hudShown) hudControlHoverCount = 0
  }
  readonly property real topBarHeight: hudShown ? theme.px(48) : 0
  readonly property real bottomBarHeight: hudShown && reader && reader.state === "ok" ? (width < 820 ? theme.px(84) : theme.px(48)) : 0
  property bool topBarHovered: false
  property bool bottomBarHovered: false
  property int hudControlHoverCount: 0
  property bool scrubbing: false
  property int scrubPreview: -1
  property bool menuOpen: false
  readonly property bool hudPinned: ReaderHud.isPinned({ barHovered: topBarHovered || bottomBarHovered, scrubbing: scrubbing, panelOpen: panelOpen, chaptersOpen: chaptersOpen, editing: editing, menuOpen: menuOpen })
  onHudPinnedChanged: syncHudTimer()
  onHudControlHoverCountChanged: syncHudArmTimer()
  // No default route, checked as each chapter loads: the transition page
  // then warns of a chapter not downloaded.
  property bool offline: false
  // Whether the go-to-page field is open.
  property bool editing: false
  property TextInput pageField: null
  property real transitionCardBottom: 0
  // Only the latest page fetch may update the reader.
  property int pagesSeq: 0
  // True while core's WebView bridge has opened a verification window for the user.
  property bool webviewPresenting: false
  property var exit: Reader.EXIT
  // What the last o or y did, until the next reader command.
  property string note: ""
  // On a Catch-up stop: the chapters it counted, and what n opens, which
  // Main.qml looks up: { target, title }, null for none, undefined until
  // known.
  readonly property int caughtUp: reader ? Reader.caughtUp(reader) : 0
  property var upNext
  onCaughtUpChanged: if (caughtUp) caughtUpOn(reader.mangaId)

  readonly property bool open: reader !== null
  // Webtoon or continuous vertical: the strip shows, not the pager.
  readonly property bool inStrip: open && Reader.strip(reader.mode)
  // The paged zoom on top of the page fit (Reader.ZOOMS). It holds across
  // pages and chapters, and starts at 1 as the reader opens.
  property real zoom: 1
  // Webtoon double-click zoom (1 or 2) and pan offsets around the click point.
  property real stripZoom: 1
  property real stripPanX: 0
  property real stripPanY: 0
  // Snapshot taken right before a single click so a fast double click reverts
  // the speculative turn/scroll and zooms with 0 ms delay on single clicks.
  property var lastTapSnap: null
  property int placeSeq: 0
  property bool turnedBack: false
  // A vertical drag in paged vertical shows the page it pulls in: 1 the next
  // one below, -1 the one before above, 0 none.
  readonly property int swipePeek: pager.verticalSlideY < 0 ? 1 : pager.verticalSlideY > 0 ? -1 : 0
  // The auto-scroll speed while a runs it, 0 while it is off.
  property real autoSpeed: 0
  // p held: auto-scroll waits at its speed. Off whenever auto-scroll is.
  property bool paused: false
  onAutoSpeedChanged: if (autoSpeed === 0) paused = false
  readonly property var autoPlan: open ? Reader.autoPlan(reader.mode, autoSpeed || 1, height) : null
  // Each page's image size by URL, once its slot decodes it: what spreads
  // and split pages need to know (Reader.spreadAt).
  property var pageSizes: ({})
  // O shows the original pages: no crop, no levels, until O again or the
  // reader opens anew. Every page cleanup checks this one property.
  property bool original: false
  // Crop borders: whether the mode shown crops, and each page's analysis by
  // URL (Scan.analyze() with the page's size, ms: how long it took; or
  // { failed, ms }). A page waits for its analysis while the mode crops.
  // The analyses stay while the original shows, so O again crops at once.
  readonly property bool cropping: open && !original && values[inStrip ? "cropBordersWebtoon" : "cropBordersPaged"] === true
  // Auto levels reads the same analysis, in every mode.
  readonly property bool leveling: open && !original && values.autoLevels === true
  // Smart background reads the same analysis, in every mode.
  readonly property bool smarting: open && values.smartBackground === true
  readonly property bool scanning: cropping || leveling || smarting
  property var scans: ({})
  // Spreads, split pages, crops and levels, as the turn and the pager take
  // them.
  readonly property var layout: ({ dual: open && Reader.dual(reader.mode, values.dualPageView, { width: width, height: height }), shift: open && reader.shifted === true, split: values.dualPageSplit === true, splitTall: values.splitTallImages === true, splitInvert: values.dualPageInvert === true, rotate: Reader.turnOf(values), peek: swipePeek, sizes: pageSizes, crops: cropping ? scans : null, levels: leveling ? scans : null })
  readonly property string stripWide: open ? Reader.stripWide(values) : ""
  // What the pager shows: Reader.spread(), null in the strip or while the
  // pages load.
  readonly property var shown: open && reader.state === "ok" && !inStrip ? Reader.spread(reader, layout, pageFit, { width: width, height: height }, zoom) : null
  // A slot off screen takes its new page only once the shown pages have drawn:
  // the fetch and the garbage its bytes make then land after the turn's frames,
  // not inside them (#433).
  property bool aheadOk: false
  property int aheadSwaps: 0
  function shownDrawn() {
    for (var i = 0; i < slots.count; i++) {
      var s = slots.itemAt(i)
      if (s && s.item !== null && slotImages[i].status !== Image.Ready) return false
    }
    return true
  }
  Connections {
    target: view.Window.window
    enabled: view.shown !== null && !view.nativeChapter && !view.aheadOk
    function onFrameSwapped() {
      if (!view.shownDrawn()) return
      if (++view.aheadSwaps >= 2) view.aheadOk = true
      else view.Window.window.update()
    }
  }
  // A new page or half, its size known, a fit, a window size or spreads
  // turning on start the page over at its start; a zoom keeps the spot
  // (zoomTo).
  readonly property string placeKey: shown ? [reader.index, reader.page, reader.half, reader.pages[reader.page] in pageSizes, pageFit, width, height, layout.dual, layout.split, layout.splitTall, layout.rotate].join() : ""
  onPlaceKeyChanged: if (shown) {
    var seq = ++placeSeq
    Qt.callLater(function() { if (seq === view.placeSeq) pager.place() })
  }

  // The native page surface (the MiharchyNative module, which Setup builds
  // and window/native.sh puts on QML_IMPORT_PATH), or null: the pager's
  // images then draw every page, as MIHARCHY_NATIVE_PAGES=0 asks. Paged, it sits in the pager's content, so the pager scrolls and
  // pans it, and draws what view.shown lays out. In the strip it sits over
  // the strip's pages, which hold no image: each page's delegate places it
  // (placeStrip) and the surface follows the strip's scroll. Where it draws
  // (Reader.nativeChapter), the images hold nothing.
  property var pageSurface: null
  readonly property var nativeChapter: pageSurface ? Reader.nativeChapter(reader, config) : null
  // The chapter the surface has open, whether as the strip, and the layout it was handed last.
  property var nativeOpen: null
  property bool nativeInStrip: false
  property var nativeShown: null
  onNativeChapterChanged: nativeShow()
  onShownChanged: {
    aheadOk = false
    aheadSwaps = 0
    if (pageSurface) nativeShow()
  }
  onInStripChanged: if (pageSurface) nativeShow()
  // At once, inside the key's handler: the surface starts the page this frame.
  function nativeShow() {
    var n = reader ? nativeChapter : null
    var inS = n !== null && Reader.strip(reader.mode)
    if (n !== nativeOpen || inS !== nativeInStrip) {
      var was = nativeOpen
      nativeOpen = n
      nativeInStrip = inS
      nativeShown = null
      nativeFailed = ({})
      if (n) {
        pageSurface.parent = inS ? strip : pager.contentItem
        pageSurface.incognito = n.incognito === true
        pageSurface.open(n.chapter, n.count, inS, reader.page)
      } else if (was) pageSurface.close()
    }
    if (!n || !shown || shown === nativeShown) return
    // A turn onto a page that failed fetches it again, in the surface too.
    if (!nativeShown || nativeShown.items[0].page !== shown.items[0].page) nativeForget(shown.items)
    nativeShown = shown
    pageSurface.setLayout(shown.items, pageFit, width, height, zoom)
  }
  // Pages the surface could not load: why, by page. The problem text names the
  // one shown; r fetches it again.
  property var nativeFailed: ({})
  readonly property string nativeProblem: nativeChapter ? Reader.nativeProblem(nativeFailed, nativeItems()) : ""
  // The pages a failure is told and retried for: those laid out, or in the strip every page that failed (the
  // surface loads only those near the view).
  function nativeItems() {
    if (shown) return shown.items
    if (!nativeInStrip) return []
    return Object.keys(nativeFailed).map(function(p) { return { page: Number(p) } })
  }
  function nativeForget(items) {
    var hit = false
    for (var i = 0; i < items.length; i++) hit = hit || items[i].page in nativeFailed
    if (!hit) return
    var kept = {}
    for (var p in nativeFailed) kept[p] = nativeFailed[p]
    for (i = 0; i < items.length; i++) delete kept[items[i].page]
    nativeFailed = kept
  }
  // The next chapter's first page (preloaded) decodes ahead in the surface too.
  onPreloadedChanged: {
    var m = pageSurface && nativeChapter ? /\/api\/page\/(\d+)\/(\d+)(\/private)?$/.exec(preloaded.page) : null
    if (m && preloaded.page === config.url + "/api/page/" + m[1] + "/" + m[2] + (m[3] || "")) pageSurface.preload(Number(m[1]), Number(m[2]))
  }

  // The module records the Qt it was built against: it records QRhi calls,
  // which have no compatibility promise, so another Qt keeps the images. A
  // missing module throws here, never at startup.
  function loadSurface() {
    try {
      var info = Qt.createQmlObject("import MiharchyNative\nNativeInfo {}", view, "NativeInfo")
      var built = info.builtQt, running = info.runtimeQt
      info.destroy()
      if (built !== running) {
        console.warn("miharchy: native pages off: built for Qt " + built + ", running " + running)
        return
      }
      pageSurface = Qt.createQmlObject("import QtQuick\nimport MiharchyNative\nPageSurface { anchors.fill: parent }", pager.contentItem, "PageSurface")
    } catch (e) {
      console.warn("miharchy: native pages off: " + e)
      return
    }
    pageSurface.visible = Qt.binding(function() { return view.nativeChapter !== null })
    pageSurface.cropping = Qt.binding(function() { return view.cropping })
    pageSurface.leveling = Qt.binding(function() { return view.leveling })
    // The color look runs as the surface's page material, look.frag as here;
    // wide pages turn as it decodes them (the strip) or draws them (paged).
    pageSurface.shaders = [Qt.resolvedUrl("look.vert.qsb"), Qt.resolvedUrl("look.frag.qsb")]
    pageSurface.look = Qt.binding(function() {
      var k = view.look
      return k.shader ? { sat: k.sat, invert: k.invert ? 1 : 0, gain: k.gain, r: k.rgba[0], g: k.rgba[1], b: k.rgba[2], a: k.rgba[3], mode: k.mode } : {}
    })
    pageSurface.turn = Qt.binding(function() { return Reader.turnOf(view.values) })
    pageSurface.wide = Qt.binding(function() { return Reader.stripWide(view.values) })
    pageSurface.pageSized.connect(function(page, w, h) { if (view.nativeOpen && page < view.reader.pages.length) view.sized(view.reader.pages[page], w, h) })
    // Its own scan of each page, made on the decode worker: the layout crops and levels from it as from the Canvas's.
    pageSurface.pageScanned.connect(function(page, scan) { if (view.nativeOpen && page < view.reader.pages.length) view.scanIn(view.reader.pages[page], scan) })
    pageSurface.pageFailed.connect(function(page, why) {
      if (!view.nativeOpen) return
      var f = {}
      for (var p in view.nativeFailed) f[p] = view.nativeFailed[p]
      f[page] = why
      view.nativeFailed = f
    })
    // The next chapter's page, ready before the turn: its size and scan go in now, so the turn lays it out at once.
    pageSurface.preloaded.connect(function(chapter, page, w, h, scan) {
      var url = view.config ? view.config.url + "/api/page/" + chapter + "/" + page + (pageSurface.incognito ? "/private" : "") : ""
      if (url !== view.preloaded.page) return
      view.sized(url, w, h)
      if (scan.width !== undefined) view.scanIn(url, scan)
    })
    if (config) pageSurface.setCore(config.url, config.secret)
    console.log("miharchy: native pages on")
  }

  Component.onCompleted: if (Quickshell.env("MIHARCHY_NATIVE_PAGES") !== "0") loadSurface()

  function sized(url, w, h) {
    var s = pageSizes[url]
    if (!url || w <= 0 || h <= 0 || (s && Math.abs(s.width - w) < 2 && Math.abs(s.height - h) < 2)) return
    var next = {}
    for (var k in pageSizes) next[k] = pageSizes[k]
    next[url] = { width: w, height: h }
    pageSizes = next
  }
  // Crop borders: the scanner Canvas loads each page's file apart from its
  // Image. imageLoaded names no URL, so each load or error sweeps the
  // queue; a page the Canvas never answers for fails after 5 s.
  property var scanQueue: []

  // A retry after a failure holds the page again until its result.
  function scan(url, file) {
    if (!scanning || !Reader.scanDue(scans, url) || scanQueue.some(function(q) { return q.url === url })) return
    if (url in scans) {
      var kept = {}
      for (var u in scans) if (u !== url) kept[u] = scans[u]
      scans = kept
    }
    scanQueue = scanQueue.concat([{ url: url, file: file, at: Date.now() }])
    if (scanner.available) scanner.loadImage(file, Qt.size(256, 256))
  }

  function scanEdge(url, file) {
    var queued = Reader.edgeQueued(scanQueue, edges, url, file)
    if (queued === scanQueue) return
    scanQueue = queued
    if (scanner.available) scanner.loadImage(file, Qt.size(256, 256))
  }

  function scanned() {
    scanQueue = scanQueue.filter(function(q) {
      if (!scanner.isImageLoaded(q.file) && !scanner.isImageError(q.file) && Date.now() - q.at < 5000) return true
      view.read(q)
      return false
    })
  }

  // The page as the scanner loaded it, 256 px on its long side, for
  // Scan.analyze. Its own pixels, not the Canvas's: getImageData reads
  // device pixels, so at a scale above 1 it returned only the page's top
  // left. A page the Canvas cannot read shows whole.
  function read(q) {
    var result = { failed: true }
    try {
      if (scanner.isImageLoaded(q.file)) {
        var small = scanner.getContext("2d").createImageData(q.file)
        result = q.edgeOnly ? { background: Scan.background(small.data, small.width, small.height), sideBackground: Scan.sideBackground(small.data, small.width, small.height) } : Scan.analyze(small.data, small.width, small.height)
      }
    } catch (e) {
      result = { failed: true }
    }
    scanner.unloadImage(q.file)
    if (q.edgeOnly) {
      edgeIn(q.url, { background: result.background || "", sideBackground: result.sideBackground || "" })
      return
    }
    result.ms = Date.now() - q.at
    scanIn(q.url, result)
  }

  function edgeIn(url, picks) {
    var add = {}
    add[url] = picks
    edges = Object.assign({}, edges, add)
  }

  function scanIn(url, result) {
    var next = {}
    for (var u in scans) next[u] = scans[u]
    next[url] = result
    scans = next
  }

  Canvas {
    id: scanner
    // Drawn, or it never becomes available; never seen.
    opacity: 0
    width: 256
    height: 256
    onAvailableChanged: if (available) view.scanQueue.forEach(function(q) { scanner.loadImage(q.file, Qt.size(256, 256)) })
    onImageLoaded: view.scanned()
  }

  Timer {
    running: view.scanQueue.length > 0
    interval: 1000
    repeat: true
    onTriggered: view.scanned()
  }

  readonly property var problem: reader ? Model.again(Model.problem(reader, configPath), reader) : null

  // The chapter the reader showed last, when it closed.
  signal closed(int chapterId)
  // A chapter left the disk, after delete after reading.
  signal deleted()
  signal key(var event)
  signal editEnded()
  // z, + and - change a Settings row; Main.qml saves it.
  signal setting(var row, var value)
  signal caughtUpOn(int mangaId)
  // n on a Catch-up stop: Main.qml runs the next key, peek(true).
  signal nextManga()
  // Right-click on a page: Main.qml opens the page context menu at x, y (window coords).
  signal menuRequested(real x, real y)
  // Top-bar "…" menu: Main.qml opens Menus.READER at x, y (window coords).
  signal toolMenuRequested(string kind, var context, real x, real y)
  // Fallback pointer command path (runFromPointer) when a command has no key in keyScope.
  signal command(string id)
  // Emitted when the active chapter changes so Main.qml closes any reader/page menu.
  signal chapterChanged()
  // Set page as cover succeeded: Main.qml refreshes library and detail covers.
  signal coverSet()

  visible: open
  // Smart background: the shown page's edge color once it is analyzed, else
  // the theme's. The analysis is per page, so nothing runs per frame.
  // The native surface's own scans carry no edge color, so while it draws,
  // edgeProbe reads the shown page's into edges, by URL.
  property var edges: ({})
  // A page's pick is undefined until read. The strip reads only the side
  // columns. pickedBackground keeps the last known pick through that wait, so
  // scrolling to the next page does not flash the theme.
  function pickOf(page) {
    var url = reader.pages[page]
    var image = nativeChapter ? null : shownImage()
    var failed = nativeChapter ? page in nativeFailed : image !== null && image.failed
    return Reader.pickOf(scans[url], edges[url], inStrip ? "sideBackground" : "background", failed)
  }
  readonly property var rawPick: !smarting ? "" : reader && reader.pages ? pickOf(reader.page) : undefined
  property string pickedBackground: ""
  onRawPickChanged: pickedBackground = Reader.holdPick(pickedBackground, rawPick, false)
  // Opening or closing the reader holds nothing from the last one.
  onOpenChanged: pickedBackground = Reader.holdPick("", rawPick, true)
  color: look.shader ? filtered(Reader.background(values.readerTheme, theme.canvas, pickedBackground)) : Reader.background(values.readerTheme, theme.canvas, pickedBackground)

  // A solid color as the look draws it (Reader.lookColor).
  function filtered(c) {
    var k = Qt.color(c)
    var v = Reader.lookColor([k.r, k.g, k.b], look)
    return Qt.rgba(v[0], v[1], v[2], k.a)
  }

  // The chapter ids belong to the old server, so nothing saves.
  onConfigChanged: {
    endEdit()
    panelOpen = false
    panelTab = 0
    panelCursor = 0
    chaptersOpen = false
    chaptersCursor = 0
    pageWanted = ""
    topBarHovered = false
    bottomBarHovered = false
    hudControlHoverCount = 0
    hudLoaded = false
    stripZoom = 1
    stripPanX = 0
    stripPanY = 0
    lastTapSnap = null
    turnedBack = false
    verticalSlideAnim.stop()
    pager.verticalSlideY = 0
    scrubbing = false
    scrubPreview = -1
    hudEvent({ type: "close" })
    panelGuardCarry = false
    panelGuard.stop()
    autoSpeed = 0
    saveTimer.stop()
    readTimer = Reader.TIMER
    pagesSeq++
    reader = null
    layoutStrip()
    if (pageSurface && config) pageSurface.setCore(config.url, config.secret)
  }

  Timer {
    id: hudIdleTimer
    interval: view.hudState.idleMs
    onTriggered: view.hudEvent({ type: "idle", pinned: view.hudPinned })
  }

  Timer {
    id: hudDwellTimer
    interval: view.hudState.dwellMs
    onTriggered: view.hudEvent({ type: "dwell" })
  }

  Timer {
    id: hudArmTimer
    interval: view.hudState.armMs
    onTriggered: view.hudEvent({ type: "arm" })
  }

  function syncHudTimer() {
    if (hudShown && !hudPinned) hudIdleTimer.restart()
    else hudIdleTimer.stop()
    if (!hudState.dwellPending || hudShown) hudDwellTimer.stop()
    else if (!hudDwellTimer.running) hudDwellTimer.restart()
  }

  function syncHudArmTimer() {
    if (hudShown && hudState.rule === "stop-on-control" && !hudState.armed && hudControlHoverCount > 0) {
      if (!hudArmTimer.running) hudArmTimer.restart()
    } else {
      hudArmTimer.stop()
    }
  }

  function hudEvent(ev) {
    var prevPending = hudState.dwellPending
    var prevPos = hudState.pendingPos
    var next = ReaderHud.reduce(hudState, ev)
    if (next !== hudState) hudState = next
    if (ev.type === "tap" || ev.type === "hide" || ev.type === "toggle" || ev.type === "idle" || ev.type === "close") hudTapSeq++
    if (ev.type === "pointer" && next.dwellPending && (!prevPending || next.pendingPos !== prevPos)) {
      hudDwellTimer.restart()
    }
    syncHudTimer()
    syncHudArmTimer()
  }

  function showHud() {
    hudEvent({ type: "show" })
  }

  function setHudMode(mode) {
    hudEvent({ type: "mode", mode: mode })
  }

  function setHudRule(rule) {
    hudEvent({ type: "rule", rule: rule })
  }

  function setHudIdleMs(ms) {
    hudEvent({ type: "idleMs", ms: ms })
  }

  function setHudDwellMs(ms) {
    hudEvent({ type: "dwellMs", ms: ms })
  }

  function setHudArmMs(ms) {
    hudEvent({ type: "armMs", ms: ms })
  }

  function pointerMoved(x, y, movedPx) {
    hudEvent({ type: "pointer", x: x, y: y, height: height, movedPx: movedPx })
  }

  function hudControlReady(item, localX, localY) {
    var p = item.mapToItem(view, localX, localY)
    var ok = ReaderHud.controlReady(hudState, p.x, p.y)
    if (ok && !hudState.armed) hudEvent({ type: "arm" })
    return ok
  }

  function hudControlMotion(item, localX, localY) {
    if (!hudShown || hudState.armed) return
    var p = item.mapToItem(view, localX, localY)
    if (hudState.rule === "dwell-aim") {
      hudEvent({ type: "pointer", x: p.x, y: p.y, height: height, movedPx: ReaderHud.ARM_PX })
    } else if (hudState.rule === "stop-on-control" && hudControlHoverCount > 0) {
      hudArmTimer.restart()
    }
  }

  function openPageMenu(x, y) {
    if (!live) return
    autoSpeed = 0
    showHud()
    const pt = mapToItem(null, x, y)
    menuRequested(pt.x, pt.y)
  }

  function menuContext() {
    return { ready: !!(reader && reader.state === "ok" && reader.transition === null) }
  }

  function readerMenuContext() {
    return {
      open: open,
      ready: !!(reader && reader.state === "ok" && reader.transition === null),
      dual: !!(reader && reader.state === "ok" && layout.dual),
      autoScroll: autoSpeed > 0,
      original: original
    }
  }

  function triggerHud(id, once) {
    if (!live) return false
    if (!Menus.takes(presses, id, undefined, once === true)) return false
    if (id === "reader.catchUpContinue" || id === "reader.catchUpNext" || id === "reader.retry") armPanelGuard(id === "reader.catchUpNext")
    const ev = Commands.press(id, keyScope)
    if (ev) key(ev)
    else command(id)
    return true
  }

  function openReaderMenu(btn) {
    if (!live) return
    if (!Menus.takes(presses, "menu.reader", undefined, true)) return
    const at = btn.mapToItem(null, 0, btn.height + 4)
    toolMenuRequested("reader", readerMenuContext(), at.x, at.y)
  }

  function closeSettings() {
    if (!settingsLive) return
    if (!Menus.takes(presses, "reader.settingsClose", undefined, true)) return
    armPanelGuard()
    const ev = Commands.press("reader.settingsClose", keyScope)
    if (ev) key(ev)
    else command("reader.settingsClose")
  }

  function closeChapters() {
    if (!chaptersLive) return
    if (!Menus.takes(presses, "reader.chaptersClose", undefined, true)) return
    armPanelGuard()
    const ev = Commands.press("reader.chaptersClose", keyScope)
    if (ev) key(ev)
    else command("reader.chaptersClose")
  }

  function selectPanelTab(tab) {
    if (!settingsLive || tab === panelTab) return
    if (!Menus.takes(presses, "reader.settingsTab", tab)) return
    const cmd = tab > panelTab ? "reader.settingsNextTab" : "reader.settingsPrevTab"
    const steps = Math.abs(tab - panelTab)
    for (let i = 0; i < steps; i++) {
      const ev = Commands.press(cmd, keyScope)
      if (ev) key(ev)
      else command(cmd)
    }
  }

  function pointSettingRow(index, twice) {
    if (!settingsLive) return
    const same = Menus.takes(presses, "reader.settingsRow", index)
    panelCursor = index
    if (twice && same) {
      const ev = Commands.press("reader.settingsChoose", keyScope)
      if (ev) key(ev)
      else command("reader.settingsChoose")
    }
  }

  function activateSettingRow(index) {
    if (!settingsLive) return
    if (!Menus.takes(presses, "reader.settingsChoose", index)) return
    panelCursor = index
    const ev = Commands.press("reader.settingsChoose", keyScope)
    if (ev) key(ev)
    else command("reader.settingsChoose")
  }

  function pickSettingOption(index, keyName, value) {
    if (!settingsLive) return
    if (!Menus.takes(presses, "reader.settingsOption:" + keyName, value)) return
    panelCursor = index
    chooseValue(keyName, value)
  }

  function activateChapterRow(index) {
    if (!chaptersLive) return
    if (!Menus.takes(presses, "reader.chaptersChoose", index, true)) return
    chaptersCursor = index
    armPanelGuard()
    const ev = Commands.press("reader.chaptersChoose", keyScope)
    if (ev) key(ev)
    else command("reader.chaptersChoose")
  }

  function commitGoto() {
    if (!editLive) return
    if (!Menus.takes(presses, "reader.commit", undefined, true)) return
    armPanelGuard()
    key(Commands.enter())
  }

  function cancelGoto() {
    if (!editLive) return
    if (!Menus.takes(presses, "reader.cancel", undefined, true)) return
    armPanelGuard()
    key(Commands.escape())
  }

  function pressPause() {
    if (!live || autoSpeed <= 0) return false
    const ev = Commands.press("reader.pause", keyScope)
    if (ev) key(ev)
    else command("reader.pause")
    return true
  }

  function releasePause() {
    if (paused) paused = false
  }

  function openChapters() {
    if (!reader) return
    endEdit()
    panelOpen = false
    chaptersCursor = ReaderHud.currentEntryIndex(ReaderHud.chapterEntries(reader.chapters, reader.index))
    chaptersOpen = true
    showHud()
  }

  function chooseChapter(idx) {
    const entry = chapterRows[idx]
    chaptersOpen = false
    if (!entry || !reader) return
    if (entry.readerIndex !== reader.index) go({ type: "chapter", delta: entry.readerIndex - reader.index })
  }

  function scrubMove(x, w) {
    if (!scrubbing || !reader || reader.state !== "ok" || !reader.pages.length) return
    scrubPreview = ReaderHud.scrubberPage(x, w, reader.pages.length)
  }

  function scrubCommit() {
    const target = scrubPreview
    const was = scrubbing
    scrubbing = false
    scrubPreview = -1
    if (was && target >= 0 && reader && reader.state === "ok" && target !== reader.page) jump(target)
  }

  function send(payload, done) {
    return Session.send(config, payload, done)
  }

  function saveMode() {
    if (modeSaving) {
      modeAgain = reader.mangaId
      return
    }
    modeSaving = true
    send(Reader.modePayload(reader), function() {
      view.modeSaving = false
      var again = view.reader && view.reader.mangaId === view.modeAgain
      view.modeAgain = null
      if (again) view.saveMode()
    })
  }

  // manga: the manga detail's; chapters: newest first, as it lists them;
  // setting: miharchy.defaultReadingMode. The pages load at once with the
  // default chapter choices; the manga's own sort and filters follow.
  // peek: a peek opened it, so Catch-up counts.
  function start(manga, chapters, chapterId, setting, peek) {
    // A late reply can open a chapter over the one open: that one saves first.
    if (open) stopReading()
    endEdit()
    var table = Chapters.PREFS.concat(Chapters.SCANLATOR_PREFS)
    var defaults = Prefs.defaults(table)
    source = { chapters: chapters, prefs: defaults }
    zoom = 1
    stripZoom = 1
    stripPanX = 0
    stripPanY = 0
    lastTapSnap = null
    turnedBack = false
    verticalSlideAnim.stop()
    pager.verticalSlideY = 0
    autoSpeed = 0
    original = false
    note = ""
    panelOpen = false
    panelTab = 0
    panelCursor = 0
    chaptersOpen = false
    chaptersCursor = 0
    pageWanted = ""
    topBarHovered = false
    bottomBarHovered = false
    hudControlHoverCount = 0
    hudLoaded = false
    scrubbing = false
    scrubPreview = -1
    if (!panelGuardCarry) panelGuard.stop()
    panelGuardCarry = false
    hudEvent({ type: "open" })
    upNext = undefined
    var own = Reader.MODES.indexOf(manga.readingMode) !== -1 ? manga.readingMode : ""
    reader = Reader.open(manga.id, Chapters.readingOrder(chapters, defaults, chapterId, skip), chapterId, Reader.mode(manga, setting), values.incognito, manga.title, peek, own, Reader.mode({ longStrip: manga.longStrip }, setting))
    timeReading()
    pageSizes = {}
    scans = {}
    aheadFor = -1
    preloaded = { id: -1, reply: null, config: null, page: "" }
    loadPages()
    var seq = ++startSeq
    send(Prefs.loadPayload(table, manga.id), function(reply) {
      if (seq !== view.startSeq || !view.reader || reply.state !== "ok") return
      view.source = { chapters: chapters, prefs: Prefs.read(table, reply.data, defaults) }
      view.relist()
    })
  }

  // A chapter's name as the manga's display mode (Chapters.label) shows it.
  function chapterLabel(c) {
    if (!c) return ""
    return Chapters.label(c.name, c.number, source ? source.prefs.chapterDisplay : "title")
  }

  // The chapter open now, which a quick ] may have moved, is the one kept.
  function relist() {
    if (reader) reader = Reader.reduce(reader, { type: "chapters", chapters: Chapters.readingOrder(source.chapters, source.prefs, Reader.chapterId(reader), skip) })
  }

  onSkipKeyChanged: relist()

  function close() {
    endEdit()
    panelOpen = false
    panelTab = 0
    panelCursor = 0
    chaptersOpen = false
    chaptersCursor = 0
    pageWanted = ""
    topBarHovered = false
    bottomBarHovered = false
    hudControlHoverCount = 0
    hudLoaded = false
    stripZoom = 1
    stripPanX = 0
    stripPanY = 0
    lastTapSnap = null
    turnedBack = false
    verticalSlideAnim.stop()
    pager.verticalSlideY = 0
    scrubbing = false
    scrubPreview = -1
    note = ""
    if (!panelGuardCarry) panelGuard.stop()
    hudEvent({ type: "close" })
    autoSpeed = 0
    stopReading()
    leave()
    forgetPrivate()
    pagesSeq++
    var id = Reader.chapterId(reader)
    if (pageSurface) pageSurface.preload(-1, -1)
    pageFile.url = ""
    reader = null
    layoutStrip()
    closed(id)
  }

  // The first save after the pages load goes out at once, so the chapter
  // enters the history as it opens.
  function loadPages() {
    var payload = Reader.pagesPayload(reader)
    if (!payload) return
    route.running = true
    var seq = ++pagesSeq
    var cfg = config
    var early = preloaded.reply && preloaded.id === payload.body.id ? preloaded : null
    // Cleared first: pagesIn may preload the chapter after this one. aheadPage keeps its page idle, so the slots find it.
    preloaded = { id: -1, reply: null, config: null, page: "" }
    if (early) return pagesIn(early.reply, early.config)
    send(payload, function(reply) {
      if (seq === view.pagesSeq) view.pagesIn(reply, cfg)
    })
  }

  function pagesIn(reply, cfg) {
    reader = Reader.reduce(reader, { type: "pages", reply: reply, config: cfg, now: Date.now() })
    layoutStrip()
    save()
    timeReading()
    downloadAhead()
  }

  // The next chapter's page list, fetched ahead as Mihon does
  // (Reader.preload), and the page the turn into it opens on, whose file
  // and scan aheadPage holds: the turn shows it without a request. The
  // page is fixed when the list arrives, not bound to the reader.
  property var preloaded: ({ id: -1, reply: null, config: null, page: "" })
  readonly property bool preloadOn: values.preloadNextChapter
  onPreloadOnChanged: {
    if (preloadOn) return preloadNext()
    preloaded = { id: -1, reply: null, config: null, page: "" }
    if (pageSurface) pageSurface.preload(-1, -1)
  }
  onReaderChanged: preloadNext()
  function preloadNext() {
    var id = reader ? Reader.preload(reader, preloadOn) : null
    if (id === null || id === preloaded.id) return
    var cfg = config
    preloaded = { id: id, reply: null, config: null, page: "" }
    send(Reader.listPayload(reader, id, true), function(reply) {
      if (view.preloaded.id !== id || reply.state !== "ok") return
      view.preloaded = { id: id, reply: reply, config: cfg, page: Reader.preloadedPage(view.reader, reply, cfg) }
    })
  }

  // Smart background while the native surface draws: the shown page, once,
  // for the edge color. Nothing loads when the setting is off or the QML
  // images draw (they scan the page themselves).
  ServerImage {
    id: edgeProbe
    visible: false
    config: view.config
    url: view.nativeChapter && view.smarting && view.reader && view.reader.pages ? Reader.edgeLoad(view.edges, view.reader.pages[view.reader.page] || "") : ""
    hold: true
    keepIdle: false
    // ServerImage.load sets loadedUrl, then show() sets fileUrl: the two
    // pair up when fileUrl arrives, whatever the scans before it are doing.
    onFileUrlChanged: if (fileUrl !== "") view.scanEdge(loadedUrl, fileUrl)
    onFailedChanged: if (failed && loadedUrl !== "") view.edgeIn(loadedUrl, { background: "", sideBackground: "" })
  }

  ServerImage {
    id: aheadPage
    visible: false
    config: view.config
    url: view.nativeChapter ? "" : view.preloaded.page
    background: true
    hold: true
    readonly property bool wants: view.scanning && fileUrl !== "" && Reader.scanDue(view.scans, loadedUrl)
    onWantsChanged: if (wants) view.scan(loadedUrl, fileUrl)
    onNaturalChanged: if (natural) view.sized(loadedUrl, natural.width, natural.height)
  }

  // Once per chapter opened: a retry or a page fetch again queues nothing
  // new. The queue shows any failure; the reader says nothing.
  property int aheadFor: -1
  // The Downloads view shows the other server's queue (Main.qml): this
  // chapter's server queues and deletes nothing.
  property bool downloadsOff: false
  function downloadAhead() {
    if (downloadsOff) return
    if (reader.state !== "ok" || Reader.chapterId(reader) === aheadFor) return
    aheadFor = Reader.chapterId(reader)
    var payload = Downloads.enqueuePayload(Reader.ahead(reader, values.downloadAhead))
    if (payload) send(payload, function() {})
  }

  // The reading time (Reader.timer). Mihon's timer runs from onResume to
  // onPause; here a window that loses the focus pauses, the one sign of a
  // hidden peek or a locked screen a window gets. So does an overlay over
  // the reader (covered), and a chapter counts only once its pages are in,
  // unlike Mihon, whose timer covers the load. readClock leaves out the
  // time the computer sleeps.
  property var readTimer: Reader.TIMER
  property bool covered: false
  readonly property bool watched: Window.active && !covered
  onWatchedChanged: {
    if (!open || exit.quitting) return
    if (watched) timeReading()
    else stopReading()
  }
  ElapsedTimer { id: readClock }

  // Counts from now, for the chapter open. Incognito counts nothing.
  function timeReading() {
    readTimer = Reader.timer(readTimer, watched && reader.state === "ok" && !reader.incognito ? { type: "run", now: readClock.elapsedMs() } : { type: "stop" })
  }

  // done() once no save is on its way, so Statistics counts what was just
  // read: core takes requests in no set order.
  property int saves: 0
  property var afterSaves: []
  function settled(done) {
    if (saves === 0) done()
    else afterSaves.push(done)
  }

  function stopReading() {
    save()
    readTimer = Reader.timer(readTimer, { type: "stop" })
  }

  function save() {
    saveTimer.stop()
    var now = readClock.elapsedMs()
    var payload = Reader.savePayload(reader, readTimer, now)
    if (!payload) return
    var id = Reader.chapterId(reader)
    var ms = payload.body.readDurationDelta || 0
    var cfg = config
    var push = values.trackAfterReading ? Reader.trackPayload(reader) : null
    readTimer = Reader.timer(readTimer, { type: "sent", chapterId: id, now: now })
    reader = Reader.reduce(reader, { type: "saving" })
    exitStep("write")
    saves++
    send(payload, function(reply) {
      if (--view.saves === 0) view.afterSaves.splice(0).forEach(function(done) { done() })
      if (reply.kind && cfg === view.config) view.readTimer = Reader.timer(view.readTimer, { type: "refused", chapterId: id, ms: ms })
      if (reply.state !== "ok" && view.reader) view.reader = Reader.reduce(view.reader, { type: "save-failed", chapterId: id, body: payload.body })
      // The push waits for the save: the server reads the chapters it marked.
      if (reply.state === "ok" && push) {
        view.exitStep("write")
        view.send(push, function() { view.exitStep("wrote") })
      }
      view.exitStep("wrote")
    })
  }

  // The chapter left counts as read: its save may still be on the way.
  function leave() {
    if (downloadsOff) return
    var target = Reader.deleteTarget(reader, Downloads.deleteSlots(values.deleteAfterRead))
    if (target === null) return
    var read = [Reader.chapterId(reader)]
    exitStep("write")
    Downloads.autoDeleteLoad(function(payload, done) { view.send(payload, done) }, [target], function(reply) {
      var payload = reply.state === "ok" ? Downloads.autoDeletePayload(reply.data, view.deleteBookmarked, read) : null
      if (!payload) return view.exitStep("wrote")
      view.send(payload, function() {
        view.deleted()
        view.exitStep("wrote")
      })
    })
  }

  // Core holds an incognito session's pages in memory; it lets them go here. The window waits for it as for a save.
  function forgetPrivate() {
    if (!reader || !reader.incognito) return
    exitStep("write")
    send({ route: "page.forget", body: {} }, function() { view.exitStep("wrote") })
  }

  // Every way the window exits lands here: the open chapter saves and
  // leaves first, and the window quits once those replies are in.
  function quit() {
    if (exit.quitting) return
    if (open) {
      stopReading()
      leave()
      forgetPrivate()
    }
    quitTimeout.start()
    exitStep("quit")
  }

  function exitStep(event) {
    exit = Reader.exit(exit, event)
    if (Reader.canQuit(exit)) exitNow()
  }

  // The server images sit in the runtime dir, which is RAM, and no
  // ServerImage is destroyed on the way out: empty their files here.
  function exitNow() {
    Images.drain().forEach(function(path) {
      // FileView skips a write of the text it already holds.
      imageFile.path = path
      imageFile.setText(" ")
      imageFile.setText("")
    })
    Qt.quit()
  }

  FileView {
    id: imageFile
    preload: false
    blockWrites: true
    printErrors: false
  }

  // A page change saves after a pause; leaving the chapter saves it first.
  function go(event) {
    var prev = reader
    var next = Reader.reduce(reader, event)
    verticalSlideAnim.stop()
    pager.verticalSlideY = 0
    if (next.index === reader.index) {
      turnedBack = !!(prev && (next.page < prev.page || (next.page === prev.page && next.half < prev.half)))
      reader = next
      saveTimer.restart()
      return
    }
    turnedBack = next.toEnd === true
    endEdit()
    panelOpen = false
    chaptersOpen = false
    scrubbing = false
    scrubPreview = -1
    autoSpeed = 0
    note = ""
    save()
    leave()
    reader = next
    chapterChanged()
    timeReading()
    layoutStrip()
    loadPages()
  }

  // The strip holds the chapter's pages only while it shows. Set
  // here, not bound: rebinding the model on every read state change would
  // rebuild the strip and lose the scroll position.
  function layoutStrip() {
    scrollAnimation.stop()
    resetStripZoom()
    strip.positioned = false
    strip.model = inStrip && reader.state === "ok" ? reader.pages : []
    strip.pinToEnd = strip.count > 0 && reader.toEnd
    if (!strip.count) return
    if (reader.toEnd) strip.positionViewAtEnd()
    else strip.positionViewAtIndex(reader.page, ListView.Beginning)
    strip.positioned = true
  }

  // Positioning moves the strip before it settles; those moves are not
  // reading.
  function track() {
    if (!strip.positioned || !inStrip || reader.state !== "ok") return
    var page = strip.indexAt(strip.width / 2, strip.contentY + strip.height / 2)
    if (page === -1 && !strip.atYBeginning && !strip.atYEnd) return
    var next = Reader.reduce(reader, { type: "scroll", page: page, start: strip.atYBeginning, end: strip.atYEnd })
    if (next === reader) return
    reader = next
    saveTimer.restart()
  }

  // In the strip it moves there and track() then takes the page at
  // the middle of the view, as for any scroll.
  function jump(page) {
    lastTapSnap = null
    turnedBack = false
    var before = reader
    go({ type: "goto", page: page })
    if (!inStrip || reader === before) return
    scrollAnimation.stop()
    strip.pinToEnd = reader.page === reader.pages.length - 1
    // A page that changed size this tick (a new width) has not moved the
    // pages after it yet: lay them out first, or the jump lands where the
    // page was before.
    strip.forceLayout()
    if (strip.pinToEnd) strip.positionViewAtEnd()
    else strip.positionViewAtIndex(reader.page, ListView.Beginning)
  }

  // The page or the strip, whichever shows.
  function flick() {
    return inStrip ? strip : pager
  }

  // By part of the view: down, or across for a pan.
  function scroll(part, across) {
    var f = flick()
    var anim = across ? panAnimation : scrollAnimation
    var from = anim.running && anim.target === f ? anim.to : across ? f.contentX : f.contentY
    anim.stop()
    strip.pinToEnd = false
    anim.target = f
    anim.to = across ? Reader.within(from + part * f.width, f.originX, f.contentWidth, f.width) : Reader.within(from + part * f.height, f.originY, f.contentHeight, f.height)
    anim.start()
  }

  // Keeps focalX/focalY (default: center of the view) fixed under the pointer.
  function zoomTo(z, focalX, focalY) {
    if (z === zoom) return
    panAnimation.stop()
    scrollAnimation.stop()
    placeSeq++
    var before = shown
    zoom = z
    if (!before || !shown) return
    pager.contentX = Reader.within(Reader.zoomedAt(pager.contentX, pager.width, before.pagesWidth, shown.pagesWidth, focalX), 0, pager.contentWidth, pager.width)
    pager.contentY = Reader.within(Reader.zoomedAt(pager.contentY, pager.height, before.pagesHeight, shown.pagesHeight, focalY), 0, pager.contentHeight, pager.height)
  }

  function clampStripPan(px, py, z) {
    var maxX = Math.max(0, (strip.width * z - view.width) / 2)
    var maxY = Math.max(0, view.height * (z - 1) / 2)
    return {
      x: Math.max(-maxX, Math.min(maxX, px)),
      y: Math.max(-maxY, Math.min(maxY, py))
    }
  }

  function resetStripZoom() {
    stripZoom = 1
    stripPanX = 0
    stripPanY = 0
  }

  function doubleTap(x, y) {
    if (editing || !reader || reader.state !== "ok") return
    hudEvent({ type: "tap" })
    // Never zoom underneath a transition page; if Click 1 left the chapter, do not zoom the new chapter.
    var snap = lastTapSnap
    lastTapSnap = null
    if (snap && (Date.now() - snap.at) <= 600 && Math.hypot(x - snap.x, y - snap.y) <= 48) {
      if (snap.chapterId !== Reader.chapterId(reader)) return
      scrollAnimation.stop()
      panAnimation.stop()
      verticalSlideAnim.stop()
      pager.verticalSlideY = 0
      turnedBack = false
      reader = Reader.restoreTap(reader, snap)
      const f = flick()
      f.contentX = snap.contentX
      f.contentY = snap.contentY
    }
    if (reader.transition !== null) return
    if (inStrip) {
      const nextStrip = Reader.doubleClickZoom(stripZoom)
      if (nextStrip <= 1) {
        resetStripZoom()
      } else {
        const clamped = clampStripPan((width / 2 - x) * (nextStrip - 1), (height / 2 - y) * (nextStrip - 1), nextStrip)
        stripZoom = nextStrip
        stripPanX = clamped.x
        stripPanY = clamped.y
      }
      return
    }
    zoomTo(Reader.doubleClickZoom(zoom), x, y)
  }

  function openEdit() {
    if (!reader || reader.state !== "ok") return
    hudEvent({ type: "cancelDwell" })
    editing = true
    if (pageField) {
      pageField.text = ""
      pageField.forceActiveFocus()
    }
  }

  function endEdit() {
    if (!editing) return
    editing = false
    editEnded()
  }

  function row(key) {
    return Reader.settingRow(key)
  }

  // The manga's reading mode saves to its meta; every other row is a
  // Settings row, which Main.qml saves.
  function choose() {
    var p = panelRows[panelCursor]
    if (p.manga) run("reader.mode")
    else setting(row(p.key), Settings.activate(row(p.key), values[p.key]).save)
  }

  // own: the manga's new choice, "" for Default; left out, the next mode (m).
  function setMode(own) {
    resetStripZoom()
    verticalSlideAnim.stop()
    pager.verticalSlideY = 0
    reader = Reader.reduce(reader, { type: "mode", own: own })
    saveMode()
    layoutStrip()
    showHud()
  }

  function setPanelTab(tab) {
    if (tab === panelTab) return
    panelCursor = 0
    panelTab = tab
  }

  function chooseValue(key, value) {
    if (key === "readingMode") {
      setMode(value)
      return
    }
    var r = row(key)
    if (r) setting(r, value)
  }

  // a starts and stops auto-scroll; while it runs + and - change its speed
  // and any other command stops it.
  function run(id) {
    note = ""
    if (id !== "reader.halfDown" && id !== "reader.halfUp" && id !== "reader.left" && id !== "reader.right") lastTapSnap = null
    if (id === "reader.hud") {
      hudEvent({ type: "toggle" })
      return
    }
    if (id === "reader.autoScroll") {
      autoSpeed = autoSpeed > 0 ? 0 : Number(values.autoScrollSpeed) || 1
      showHud()
      return
    }
    // x does nothing outside two-page view, and leaves auto-scroll running.
    if (id === "reader.shiftPairs") {
      if (layout.dual) {
        go({ type: "shift", layout: layout })
        showHud()
      }
      return
    }
    if (id === "reader.pause") {
      paused = autoSpeed > 0
      return
    }
    if (autoSpeed > 0 && (id === "reader.zoomIn" || id === "reader.zoomOut")) {
      autoSpeed = Reader.autoSpeedStep(autoSpeed, id === "reader.zoomIn" ? 1 : -1)
      speedSave.speed = autoSpeed
      speedSave.restart()
      showHud()
      return
    }
    autoSpeed = 0
    switch (id) {
      case "reader.settings":
        endEdit()
        chaptersOpen = false
        panelOpen = !panelOpen
        if (panelOpen) showHud()
        return
      case "reader.settingsClose":
        panelOpen = false
        return
      case "reader.settingsUp":
      case "reader.settingsDown":
        panelCursor = Math.max(0, Math.min(panelRows.length - 1, panelCursor + (id === "reader.settingsUp" ? -1 : 1)))
        return
      case "reader.settingsPrevTab":
      case "reader.settingsNextTab":
        setPanelTab(Reader.panelTab(panelTab, id === "reader.settingsPrevTab" ? -1 : 1))
        return
      case "reader.settingsChoose":
        choose()
        return
      case "reader.chapters":
        if (chaptersOpen) chaptersOpen = false
        else openChapters()
        return
      case "reader.chaptersClose":
        chaptersOpen = false
        return
      case "reader.chaptersUp":
      case "reader.chaptersDown":
        chaptersCursor = Commands.moveCursor(chaptersCursor, id === "reader.chaptersUp" ? -1 : 1, chapterRows.length)
        return
      case "reader.chaptersChoose":
        chooseChapter(chaptersCursor)
        return
      case "reader.original":
        original = !original
        showHud()
        return
      case "reader.savePage":
      case "reader.copyPage":
      case "reader.setAsCover":
        pageAction(id)
        return
      case "reader.bookmark":
        const bseq = startSeq
        const btseq = hudTapSeq
        var chapter = reader.chapters[reader.index]
        var payload = Reader.bookmarkPayload(reader)
        send(payload, function(reply) {
          if (bseq !== view.startSeq || !view.open) return
          if (reply.state !== "ok") {
            view.note = "Bookmark failed: " + (reply.message || reply.state)
            if (btseq === view.hudTapSeq) view.showHud()
            return
          }
          // The chapter line then says "bookmarked" while it is.
          if (view.reader) view.reader = Reader.reduce(view.reader, { type: "bookmarked", chapterId: chapter.id, bookmarked: payload.body ? payload.body.isBookmarked : payload.variables.bookmarked })
          if (btseq === view.hudTapSeq) view.showHud()
        })
        return
      case "reader.openWeb":
      case "reader.copyLink":
        var url = reader.chapters[reader.index].url
        if (!url) note = "The server has no link for this chapter"
        else if (id === "reader.openWeb") Quickshell.execDetached(["xdg-open", url])
        else {
          Quickshell.execDetached(["wl-copy", "--", url])
          note = "Link copied"
        }
        showHud()
        return
      case "reader.catchUpContinue":
        go({ type: "continue" })
        return
      case "reader.catchUpNext":
        if (caughtUp && upNext) nextManga()
        return
      case "reader.retry":
        if (nativeProblem) {
          var items = nativeItems()
          items.forEach(function(it) { if (it.page in view.nativeFailed) view.pageSurface.retry(it.page) })
          nativeForget(items)
          return
        }
        reader = Reader.reduce(reader, { type: "retry" })
        loadPages()
        return
      case "reader.close":
        close()
        return
      case "reader.mode":
        setMode()
        return
      case "reader.nextChapter":
      case "reader.previousChapter":
        endEdit()
        go({ type: "chapter", delta: id === "reader.nextChapter" ? 1 : -1 })
        if (reader && reader.edge) showHud()
        return
      case "reader.first":
        jump(0)
        return
      case "reader.last":
        jump(Infinity)
        return
      case "reader.goto":
        panelOpen = false
        chaptersOpen = false
        openEdit()
        return
      case "reader.commit":
        const page = Reader.pageNumber(pageField ? pageField.text : "")
        endEdit()
        jump(page)
        return
      case "reader.cancel":
        endEdit()
        return
      case "reader.fit":
        if (!inStrip) {
          setting(row("pageFit"), Settings.activate(row("pageFit"), pageFit).save)
          showHud()
        }
        return
      case "reader.zoomIn":
      case "reader.zoomOut":
        var dir = id === "reader.zoomIn" ? 1 : -1
        if (inStrip) setting(row("webtoonWidth"), Reader.step(row("webtoonWidth").options, webtoonWidth, dir))
        else zoomTo(Reader.zoomStep(zoom, dir))
        showHud()
        return
      case "reader.zoomReset":
        if (inStrip) {
          resetStripZoom()
          setting(row("webtoonWidth"), row("webtoonWidth").default)
        } else zoomTo(1)
        showHud()
        return
    }
    act(id, values.alwaysShowChapterTransition)
  }

  // A command that reads on or back. always: whether a turn out of the
  // chapter shows the transition page.
  function act(id, always) {
    if (inStrip) track()
    var f = flick()
    var a = Reader.action(reader, id, f.atYEnd, f.atYBeginning, { left: !f.atXBeginning, right: !f.atXEnd })
    if (!a) return
    if ("scroll" in a) scroll(a.scroll)
    else if ("pan" in a) scroll(a.pan, true)
    else go({ type: "turn", delta: a.turn, chapter: a.chapter === true, always: always, offline: offline, layout: layout, catchUp: values.catchUp })
  }

  // Paged, auto-scroll turns as Space does, always onto the transition
  // page at the chapter's end, where it stops: it never opens the next
  // chapter by itself.
  function autoTick() {
    if (reader.state !== "ok" || reader.transition !== null || (inStrip && strip.atYEnd)) {
      autoSpeed = 0
      return
    }
    if (!inStrip) {
      act("reader.next", true)
      if (reader.transition !== null) autoSpeed = 0
      return
    }
    strip.pinToEnd = false
    strip.contentY = Reader.within(strip.contentY + autoPlan.scroll, strip.originY, strip.contentHeight, strip.height)
  }

  // One save once the speed settles: a save per press can land out of
  // order, and an older speed would win.
  Timer {
    id: speedSave
    interval: 500
    property real speed: 1
    onTriggered: view.setting(view.row("autoScrollSpeed"), String(speed))
  }

  Timer {
    id: autoTimer
    repeat: true
    running: view.autoSpeed > 0 && !view.paused && view.open && !view.editing && !view.panelOpen
    interval: view.autoPlan ? view.autoPlan.interval : 1000
    onTriggered: view.autoTick()
  }

  function tap(x, y) {
    if (editing) return
    hudEvent({ type: "tap" })
    var id = Reader.tapZone(reader.mode, x, y, width, height, values)
    if (id) run(id)
  }

  // The image of the page shown (the first of a spread), in the pager or
  // the strip, or null while it is not there. The native surface holds no
  // file: pageFile fetches the page's when S or Y asks for it.
  function shownImage() {
    if (!reader || reader.state !== "ok") return null
    if (nativeChapter) return pageFile.loadedUrl === reader.pages[reader.page] && pageFile.filePath ? pageFile : null
    if (inStrip) return strip.itemAtIndex(reader.page)
    return slotImages[Reader.slotOf(reader.page)] || null
  }

  // Each pager slot's image, by slot index, as the slots are made.
  property var slotImages: []

  // S saves the page shown, Y copies it (Mihon's page actions); the note
  // says how it went.
  function pageAction(id) {
    var image = shownImage()
    if (!image && nativeChapter) {
      if (pageWanted) return
      pageWanted = id
      if (pageFile.url === reader.pages[reader.page]) pageFile.load()
      else pageFile.url = reader.pages[reader.page]
      return
    }
    if (!image || !image.filePath) {
      note = "The page has not loaded yet"
      showHud()
      return
    }
    if (id === "reader.setAsCover") {
      const mid = reader.mangaId
      const cseq = startSeq
      send({ route: "manga.setCover", body: { id: mid, path: image.filePath } }, function(reply) {
        if (cseq !== view.startSeq || !view.open) return
        if (reply.state === "ok") {
          view.note = "Cover set"
          view.showHud()
          view.coverSet()
        } else {
          view.note = "Cover failed: " + (reply.message || reply.state)
          view.showHud()
        }
      })
      return
    }
    if (pageProcess.running) return
    pageProcess.seq = startSeq
    if (id === "reader.savePage") {
      var target = Reader.pageTarget(reader, values.pageFolder, Quickshell.env("HOME"), image.contentType)
      pageProcess.done = "Saved to " + target.dir + "/" + target.name
      pageProcess.failed = "Saving failed"
      pageProcess.command = Reader.saveCommand(image.filePath, target)
    } else {
      pageProcess.done = "Page copied"
      pageProcess.failed = "Copying failed"
      pageProcess.command = Reader.copyCommand(image.filePath, image.contentType)
    }
    pageProcess.running = true
  }

  // S or Y waiting for pageFile, while the native surface draws.
  property string pageWanted: ""
  ServerImage {
    id: pageFile
    visible: false
    config: view.config
    hold: true
    keepIdle: false
    onFilePathChanged: if (filePath && view.pageWanted) view.pageFileIn()
    onFailedChanged: if (failed && view.pageWanted) view.pageFileIn()
  }
  function pageFileIn() {
    var id = pageWanted
    pageWanted = ""
    if (!reader || pageFile.loadedUrl !== reader.pages[reader.page]) return
    if (pageFile.failed) {
      note = "The page has not loaded yet"
      showHud()
    } else pageAction(id)
  }

  Process {
    id: pageProcess
    property string done: ""
    property string failed: ""
    property int seq: 0
    stdout: StdioCollector {
      onStreamFinished: {
        if (pageProcess.seq !== view.startSeq || !view.open) return
        view.note = Reader.pageResult(text, pageProcess.done, pageProcess.failed)
        view.showHud()
      }
    }
  }

  // ponytail: a default route stands for online; a network that routes but
  // reaches nothing still reads as online.
  Process {
    id: route
    command: Reader.routeCommand()
    stdout: StdioCollector {
      onStreamFinished: view.offline = text.trim() === ""
    }
  }

  Timer {
    id: saveTimer
    interval: 1000
    onTriggered: view.save()
  }

  // A server that hangs never answers; the window still quits.
  Timer {
    id: quitTimeout
    interval: 2000
    onTriggered: view.exitNow()
  }

  // The pages, paged or the strip. Each page colors itself: the native
  // surface in its page material, the QML page view through PageLook.
  Item {
    id: pagesLayer
    anchors.fill: parent

    // The page shown, sized by the page fit. A page larger than the view
    // scrolls; a new page starts at its top, and on the side the reading
    // starts from (Mihon's automatic zoom start: right for RTL, center for
    // vertical, left for LTR).
    Flickable {
      id: pager
      property real verticalSlideY: 0
      anchors.fill: parent
      visible: view.open && !view.inStrip
      contentWidth: view.shown ? view.shown.width : width
      contentHeight: view.shown ? view.shown.height : height
      boundsBehavior: Flickable.StopAtBounds
      clip: true

      contentItem.transform: Translate { y: pager.verticalSlideY }

      function place() {
        var vertical = view.reader && view.reader.mode === "paged-vertical"
        contentY = vertical && view.turnedBack ? Math.max(0, contentHeight - height) : 0
        view.turnedBack = false
        contentX = view.reader && view.reader.mode === "paged-rtl"
          ? Math.max(0, contentWidth - width)
          : vertical
            ? Math.max(0, (contentWidth - width) / 2)
            : 0
      }

      // Each slot keeps its page while that page stays within the two before
      // and three after the one shown, so a live Image holds it decoded and a
      // turn shows it at once. A slot shows its page where view.shown puts
      // it, only the part its clip names: a split half, a crop.
      Repeater {
        id: slots
        model: Reader.SLOTS

        Item {
          id: slot
          required property int index
          Component.onCompleted: view.slotImages[index] = image
          readonly property var held: view.shown && !view.nativeChapter ? Reader.slots(view.reader)[index] : null
          readonly property var item: held && view.shown ? view.shown.items.filter(function(it) { return it.page === slot.held.page })[0] || null : null
          readonly property string want: held ? held.url : ""
          function sync() {
            if (want === "" || item !== null || view.aheadOk) image.url = want
          }
          onWantChanged: sync()
          onItemChanged: sync()
          Connections {
            target: view
            function onAheadOkChanged() { slot.sync() }
          }
          // A page out of view decodes at the size it would show alone.
          readonly property var size: item || (held ? Reader.alone(view.reader, held.page, view.layout, view.pageFit, { width: pager.width, height: pager.height }, view.zoom) : { width: 0, height: 0, sourceWidth: 0, sourceHeight: 0, clip: null })
          x: item ? item.x : 0
          y: item ? item.y : 0
          width: size.width
          height: size.height
          visible: item !== null
          clip: true

          ServerImage {
            id: image
            readonly property bool wants: view.scanning && fileUrl !== "" && Reader.scanDue(view.scans, loadedUrl)
            onWantsChanged: if (wants) view.scan(loadedUrl, fileUrl)
            // A page out of view has no levels until it shows.
            readonly property var stretch: Scan.effect(slot.item ? slot.item.levels : null)
            shaded: (view.look.shader || stretch !== null) && implicitWidth > 0
            // Turned sideways (rotate wide pages), the image keeps its own
            // shape and turns inside the slot's box.
            anchors.centerIn: parent
            rotation: slot.size.turn || 0
            width: rotation ? slot.size.height : slot.size.width
            height: rotation ? slot.size.width : slot.size.height
            // A clipped or scaled image's implicit size is not the page's natural size.
            onNaturalChanged: if (natural) view.sized(loadedUrl, natural.width, natural.height)
            onImplicitWidthChanged: if (loadedUrl === url && !natural && !slot.size.clip && !(url in view.pageSizes)) view.sized(url, implicitWidth, implicitHeight)
            onImplicitHeightChanged: if (loadedUrl === url && !natural && !slot.size.clip && !(url in view.pageSizes)) view.sized(url, implicitWidth, implicitHeight)
            config: view.config
            keepIdle: false
            hold: view.scanning && !(url in view.scans)
            // Decoded at the size shown, not the scan's: six full-size scans
            // would hold hundreds of megabytes. Stretch, as the size already
            // keeps the aspect. A crop or a split half decodes only its part.
            sourceSize: Qt.size(slot.size.sourceWidth, slot.size.sourceHeight)
            sourceClipRect: slot.size.clip ? Qt.rect(slot.size.clip.x, slot.size.clip.y, slot.size.clip.width, slot.size.clip.height) : Qt.rect(0, 0, 0, 0)
            // A new clip, as a split page turns its half, decodes again: the
            // old picture stays until then.
            retainWhileLoading: true
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
          }

          Loader {
            anchors.fill: image
            rotation: image.rotation
            active: image.shaded
            sourceComponent: PageLook {
              source: image
              look: view.look
              stretch: image.stretch
            }
          }
        }
      }
    }

    // One vertical strip, as wide as the webtoon width setting. A ListView creates
    // only the pages in view plus a view's height either side and destroys
    // the rest, so a long chapter keeps a few pages decoded, each at the
    // strip's width.
    ListView {
      id: strip
      property bool positioned: false
      // Entered backwards: the pages near the end load after the strip
      // moves there and push the end down, so it follows until the reader
      // scrolls.
      property bool pinToEnd: false
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.horizontalCenter: parent.horizontalCenter
      width: Reader.stripWidth(view.webtoonWidth, parent.width)
      visible: view.inStrip
      spacing: view.reader ? Reader.stripGap(view.reader.mode) : 0
      transform: [
        Scale {
          xScale: view.stripZoom
          yScale: view.stripZoom
          origin.x: strip.width / 2
          origin.y: strip.height / 2
        },
        Translate {
          x: view.stripPanX
          y: view.stripPanY
        }
      ]
      // The native surface fetches up to four views ahead: its pages need places that far.
      cacheBuffer: view.nativeInStrip ? height * 4 : height
      boundsBehavior: Flickable.StopAtBounds
      onContentYChanged: view.track()
      onContentHeightChanged: if (pinToEnd) positionViewAtEnd()
      onMovementStarted: pinToEnd = false

      delegate: ServerImage {
        id: stripPage
        required property string modelData
        required property int index
        // The surface's open this page was made in, while the surface draws the strip: the page holds no image then,
        // and tells the surface where it sits.
        property int nativeFor: -1
        function nativePlace() { if (nativeFor >= 0) view.pageSurface.placeStrip(nativeFor, index, y, height) }
        onYChanged: nativePlace()
        onHeightChanged: nativePlace()
        Component.onCompleted: if (view.nativeInStrip) {
          nativeFor = view.pageSurface.session
          nativePlace()
        }
        Component.onDestruction: if (nativeFor >= 0) view.pageSurface.placeStrip(nativeFor, index, 0, -1)
        // Crop borders in the strip: the left and right only.
        readonly property var natSize: view.pageSizes[modelData] || { width: 0, height: 0 }
        // What happens to this page if it is wide (Reader.WIDE_OPS), "" else.
        readonly property string wideOp: natSize.width > natSize.height ? view.stripWide : ""
        readonly property var placed: Reader.place(Reader.stripShape(natSize, wideOp), wideOp === "" && view.cropping && view.scans[modelData] ? view.scans[modelData].strip || null : null, "width", { width: strip.width, height: strip.height }, 1)
        // The surface turns, levels and colors its pages itself. Beside the
        // image, not in it: the image hides.
        shaded: !view.nativeInStrip && (wideOp !== "" || stretch !== null || view.look.shader) && implicitWidth > 0
        Loader {
          parent: stripPage.parent
          x: stripPage.x
          y: stripPage.y
          width: stripPage.width
          height: stripPage.height
          active: stripPage.shaded
          sourceComponent: PageLook {
            source: stripPage
            look: view.look
            stretch: stripPage.stretch
            wideOp: stripPage.wideOp
          }
        }
        readonly property bool wants: view.scanning && fileUrl !== "" && Reader.scanDue(view.scans, loadedUrl)
        onWantsChanged: if (wants) view.scan(loadedUrl, fileUrl)
        onNaturalChanged: if (natural) view.sized(loadedUrl, natural.width, natural.height)
        // With no size from core (a format its reader lacks), the first, whole decode gives it.
        onImplicitWidthChanged: if (implicitWidth > 0 && !natural && !(modelData in view.pageSizes)) view.sized(modelData, implicitWidth, implicitHeight)
        readonly property var stretch: view.nativeInStrip ? null : Scan.effect(view.leveling && view.scans[modelData] && view.scans[modelData].levels ? view.scans[modelData].levels.strip : null)
        width: strip.width
        // A page still loading takes room, so the strip never asks for every
        // page at once. Drawn by the surface: as placed from core's size and the crop.
        height: view.nativeInStrip || wideOp !== "" ? placed.height : implicitWidth > 0 ? width * implicitHeight / implicitWidth : width * 1.4
        config: view.config
        url: view.nativeInStrip ? "" : modelData
        keepIdle: false
        hold: view.scanning && !(modelData in view.scans)
        // A turned page decodes for the height it shows at, a split one for
        // twice the width.
        sourceSize.width: wideOp.indexOf("rotate") === 0 ? 0 : wideOp !== "" ? placed.sourceWidth * 2 : placed.sourceWidth
        sourceSize.height: wideOp.indexOf("rotate") === 0 ? placed.sourceWidth : 0
        sourceClipRect: placed.clip ? Qt.rect(placed.clip.x, placed.clip.y, placed.clip.width, placed.clip.height) : Qt.rect(0, 0, 0, 0)
        fillMode: Image.PreserveAspectFit
        // Decoded again for a new width, turn or crop: the old picture stays until then.
        retainWhileLoading: true
        asynchronous: true
        smooth: true
      }

    }
  }

  // Sharpen draws the pages above through sharpen.frag, only while its
  // strength is above 0: the Loader holds nothing, and the pages draw
  // themselves, until then. The pages stay interactive under it.
  Loader {
    anchors.fill: parent
    active: view.look.sharpen > 0
    sourceComponent: ShaderEffect {
      property var source: ShaderEffectSource { sourceItem: pagesLayer; hideSource: true }
      property size texel: Qt.size(1 / Math.max(1, width * Screen.devicePixelRatio), 1 / Math.max(1, height * Screen.devicePixelRatio))
      property real amount: view.look.sharpen
      fragmentShader: "sharpen.frag.qsb"
    }
  }

  // The transition page, over the page it follows: Mihon's
  // ChapterTransition. Instantiated only while a transition page shows so
  // cold start builds nothing hidden. A turn its way reads on; any click zone
  // or key turns as on a page.
  Loader {
    id: transitionLoader
    anchors.fill: parent
    active: view.open && view.reader !== null && view.reader.transition !== null
    sourceComponent: Rectangle {
      anchors.fill: parent
      color: view.color

      Rectangle {
        id: transitionCard
        anchors.centerIn: parent
        layer.enabled: view.look.shader
        layer.effect: PageLook { look: view.look }
        width: Math.min(parent.width - view.theme.px(48), view.theme.px(440))
        height: lines.implicitHeight + view.theme.px(48)
        radius: view.theme.px(12)
        color: view.theme.elevated
        border.width: 1
        border.color: view.theme.borderStrong

        onYChanged: view.transitionCardBottom = y + height
        onHeightChanged: view.transitionCardBottom = y + height
        Component.onCompleted: view.transitionCardBottom = y + height

        Column {
          id: lines
          x: view.theme.px(24)
          y: view.theme.px(24)
          width: parent.width - view.theme.px(48)
          spacing: view.theme.px(16)

          Repeater {
            model: view.reader && view.reader.transition ? Reader.transitionLines(view.reader.transition, view.upNext ? view.upNext.title : view.upNext) : []

            Column {
              id: line
              required property var modelData
              width: lines.width
              spacing: view.theme.px(4)

              Text {
                textFormat: Text.PlainText
                visible: line.modelData.label !== undefined
                text: line.modelData.label || ""
                color: view.theme.textMuted
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(11)
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 5
                elide: Text.ElideRight
                text: line.modelData.chapter ? view.chapterLabel(line.modelData.chapter) : line.modelData.manga || line.modelData.caughtUp || line.modelData.warning || line.modelData.none
                color: line.modelData.warning ? view.theme.urgent : line.modelData.caughtUp ? view.theme.accentText : line.modelData.none ? view.theme.textMuted : view.theme.textPrimary
                font.family: view.theme.fontFamily
                font.pixelSize: line.modelData.chapter || line.modelData.manga || line.modelData.caughtUp ? view.theme.px(16) : view.theme.px(13)
                font.weight: line.modelData.chapter || line.modelData.manga || line.modelData.caughtUp ? Font.DemiBold : Font.Normal
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                visible: text !== ""
                elide: Text.ElideRight
                text: line.modelData.chapter ? [line.modelData.chapter.scanlator, line.modelData.chapter.downloaded ? "downloaded" : ""].filter(function(s) { return s !== "" }).join(" · ") : ""
                color: view.theme.textMuted
                font.family: view.theme.fontFamily
                font.pixelSize: view.theme.px(12)
              }
            }
          }

          // Reserves room for the clickable Catch-up buttons drawn above the page MouseArea.
          Item {
            visible: view.caughtUp > 0
            width: parent.width
            height: view.theme.px(44)
          }
        }
      }
    }
  }

  // Dim, then the color filter in its default blend (Mihon's order), over the
  // pages and the transition page, below the panel and the lines. A Rectangle
  // takes no input, and an invisible one draws nothing. The pixel pass
  // (look.shader) draws both itself.
  Rectangle {
    anchors.fill: parent
    visible: !view.look.shader && view.look.dim > 0
    color: "black"
    opacity: view.look.dim
  }

  Rectangle {
    anchors.fill: parent
    visible: !view.look.shader && view.look.tint !== ""
    color: view.look.tint || "transparent"
  }

  // The mouse runs the reader's own commands: a click the one its zone
  // stands for (Reader.tapZone), as h, l, d or u would; in paged mode the
  // wheel j and k, so a tall page scrolls before it turns. In the strip the
  // wheel falls through to the strip, which scrolls. Ctrl+wheel zooms, as
  // + and -. A drag moves the page or the strip, and its release is no
  // click. While the go-to field types, as for keys, none acts. It also
  // keeps clicks off the views below the reader.
  MouseArea {
    property real wheelRest: 0
    property point pressedAt
    property point startAt
    property point startPan: Qt.point(0, 0)
    property point lastHover: Qt.point(-1, -1)
    property bool dragged: false
    property bool verticalSwiping: false
    // Qt's default start drag distance.
    readonly property real dragDistance: 10
    anchors.fill: parent
    enabled: view.open
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    // A click, a drag or the wheel stops auto-scroll, as a key does.
    onPressed: function(mouse) {
      if (mouse.button === Qt.RightButton) {
        dragged = false
        view.openPageMenu(mouse.x, mouse.y)
        return
      }
      view.hudEvent({ type: "cancelDwell" })
      view.autoSpeed = 0
      var f = view.flick()
      scrollAnimation.stop()
      panAnimation.stop()
      verticalSlideAnim.stop()
      pager.verticalSlideY = 0
      pressedAt = Qt.point(mouse.x, mouse.y)
      startAt = Qt.point(f.contentX, f.contentY)
      startPan = Qt.point(view.stripPanX, view.stripPanY)
      dragged = false
      verticalSwiping = false
    }
    onPositionChanged: function(mouse) {
      if (!pressed) {
        if (!view.editing) {
          const md = lastHover.x < 0 ? 0 : Math.hypot(mouse.x - lastHover.x, mouse.y - lastHover.y)
          lastHover = Qt.point(mouse.x, mouse.y)
          view.pointerMoved(mouse.x, mouse.y, md)
        }
        return
      }
      if (!(mouse.buttons & Qt.LeftButton)) return
      const dx = mouse.x - pressedAt.x
      const dy = mouse.y - pressedAt.y
      if (view.editing || (!dragged && Math.abs(dx) < dragDistance && Math.abs(dy) < dragDistance)) return
      dragged = true
      view.lastTapSnap = null
      strip.pinToEnd = false
      const f = view.flick()
      if (verticalSwiping || (!view.inStrip && view.reader && view.reader.mode === "paged-vertical" && f.contentHeight <= f.height + 1 && Math.abs(dy) > Math.abs(dx))) {
        verticalSwiping = true
        pager.verticalSlideY = Math.max(-140, Math.min(140, dy * 0.35))
        return
      }
      if (view.inStrip && view.stripZoom > 1) {
        const wantY = startAt.y - dy / view.stripZoom
        const minY = f.originY
        const maxY = f.originY + Math.max(0, f.contentHeight - f.height)
        const clampedY = Math.max(minY, Math.min(maxY, wantY))
        const overflowY = (clampedY - wantY) * view.stripZoom
        const clamped = view.clampStripPan(startPan.x + dx, startPan.y + overflowY, view.stripZoom)
        view.stripPanX = clamped.x
        view.stripPanY = clamped.y
        f.contentY = clampedY
        return
      }
      f.contentX = Reader.within(startAt.x - dx, f.originX, f.contentWidth, f.width)
      f.contentY = Reader.within(startAt.y - dy, f.originY, f.contentHeight, f.height)
    }
    onReleased: function(mouse) {
      if (verticalSwiping) {
        const dy = mouse.y - pressedAt.y
        verticalSwiping = false
        if (Math.abs(dy) >= 60) {
          view.go({ type: "turn", delta: dy < 0 ? 1 : -1, always: view.values.alwaysShowChapterTransition, offline: view.offline, layout: view.layout, catchUp: view.values.catchUp })
        }
        if (!verticalSlideAnim.running && pager.verticalSlideY !== 0) verticalSlideAnim.restart()
      }
    }
    onCanceled: {
      if (verticalSwiping || pager.verticalSlideY !== 0) {
        verticalSwiping = false
        verticalSlideAnim.restart()
      }
    }
    onExited: {
      lastHover = Qt.point(-1, -1)
      view.hudEvent({ type: "cancelDwell" })
    }
    onClicked: function(mouse) {
      if (mouse.button !== Qt.LeftButton || dragged) return
      var f = view.flick()
      view.lastTapSnap = !view.editing && view.reader && view.reader.state === "ok" && view.reader.transition === null ? {
        at: Date.now(),
        x: mouse.x,
        y: mouse.y,
        chapterId: Reader.chapterId(view.reader),
        page: view.reader.page,
        half: view.reader.half,
        read: view.reader.read,
        edge: view.reader.edge,
        transition: view.reader.transition,
        contentX: f.contentX,
        contentY: f.contentY
      } : null
      view.tap(mouse.x, mouse.y)
    }
    // Mihon double-tap zoom: reverts the first click's speculative turn/scroll
    // and toggles 2x zoom at the click point so single clicks pay 0 ms delay.
    onDoubleClicked: function(mouse) {
      if (mouse.button !== Qt.LeftButton || dragged) return
      view.doubleTap(mouse.x, mouse.y)
      const f = view.flick()
      startAt = Qt.point(f.contentX, f.contentY)
      startPan = Qt.point(view.stripPanX, view.stripPanY)
    }
    onWheel: function(wheel) {
      view.lastTapSnap = null
      view.autoSpeed = 0
      if (view.editing) return
      if (wheel.modifiers & Qt.ControlModifier) {
        var z = Reader.wheel(wheelRest, wheel.angleDelta.y)
        wheelRest = z.acc
        for (var n = 0; n < Math.abs(z.steps); n++) view.run(z.steps > 0 ? "reader.zoomOut" : "reader.zoomIn")
        return
      }
      if (view.inStrip) {
        wheel.accepted = false
        return
      }
      var w = Reader.wheel(wheelRest, wheel.angleDelta.y)
      wheelRest = w.acc
      for (var i = 0; i < Math.abs(w.steps); i++) view.run(w.steps > 0 ? "reader.down" : "reader.up")
    }
  }

  NumberAnimation {
    id: scrollAnimation
    property: "contentY"
    duration: 120
    easing.type: Easing.OutQuad
  }

  NumberAnimation {
    id: panAnimation
    property: "contentX"
    duration: 120
    easing.type: Easing.OutQuad
  }

  NumberAnimation {
    id: verticalSlideAnim
    target: pager
    property: "verticalSlideY"
    to: 0
    duration: 140
    easing.type: Easing.OutCubic
  }

  // Sees each press first and leaves it to what is under the pointer.
  // No hoverEnabled so hover events never intercept page or HUD hover handlers.
  MouseArea {
    anchors.fill: parent
    z: 100
    acceptedButtons: Qt.AllButtons
    onPressed: function(mouse) {
      Menus.pressed(view.presses, mouse.x, mouse.y, Date.now(), Application.styleHints.mouseDoubleClickInterval, Application.styleHints.startDragDistance)
      mouse.accepted = false
    }
  }

  property real panelGuardX: 0
  property real panelGuardY: 0
  property bool panelGuardCarry: false

  Timer {
    id: panelGuard
    interval: Application.styleHints.mouseDoubleClickInterval
    onTriggered: view.panelGuardCarry = false
  }

  function armPanelGuard(carry) {
    panelGuardX = presses.x
    panelGuardY = presses.y
    panelGuardCarry = carry === true
    panelGuard.restart()
  }

  // Clickable Catch-up action buttons over the transition card (above the page MouseArea).
  Loader {
    id: catchUpLoader
    anchors.fill: parent
    active: view.open && view.caughtUp > 0
    sourceComponent: Item {
      anchors.fill: parent

      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: view.transitionCardBottom - view.theme.px(24) - height
        spacing: view.theme.px(8)

        Button {
          objectName: "catchUpContinueBtn"
          theme: view.theme
          height: view.theme.px(36)
          variant: "primary"
          text: "Continue this manga"
          showKey: true
          command: "reader.catchUpContinue"
          scope: view.keyScope
          tipLayer: view.tipLayer || view
          onKey: view.triggerHud("reader.catchUpContinue", true)
          onRun: view.triggerHud("reader.catchUpContinue", true)
        }

        Button {
          objectName: "catchUpNextBtn"
          visible: !!view.upNext
          theme: view.theme
          height: view.theme.px(36)
          variant: "secondary"
          text: "Next manga"
          showKey: true
          command: "reader.catchUpNext"
          scope: view.keyScope
          tipLayer: view.tipLayer || view
          onKey: view.triggerHud("reader.catchUpNext", true)
          onRun: view.triggerHud("reader.catchUpNext", true)
        }
      }
    }
  }

  // Keeps only the second press of a double click (within ~10 px and one
  // double-click interval of the closing click) from landing on the page beneath.
  // Clicks elsewhere and wheel events pass straight through.
  MouseArea {
    readonly property real radius: 10
    x: view.panelGuardX - radius
    y: view.panelGuardY - radius
    width: radius * 2 + 1
    height: radius * 2 + 1
    visible: panelGuard.running && !view.panelOpen && !view.chaptersOpen && !view.editing
    acceptedButtons: Qt.AllButtons
    onWheel: function(wheel) { wheel.accepted = false }
  }

  component HudBtn: Item {
    id: btn
    property string icon: ""
    property string label: ""
    property string tip: ""
    property string reason: ""
    property string command: ""
    property bool active: false
    property bool disabled: false
    property bool oneShot: false
    property color activeInk: view.theme.accent
    readonly property bool hot: !disabled && btnMouse.containsMouse && view.hudArmed
    readonly property bool down: !disabled && btnMouse.pressed && view.hudArmed
    readonly property color ink: disabled ? view.theme.textMuted : active ? activeInk : hot || down ? view.theme.textPrimary : view.theme.textSecondary
    readonly property bool iconOnly: icon !== "" && label === ""
    readonly property string tipText: disabled && reason !== "" ? reason : tip
    readonly property string tipKey: disabled || !tipShown || command === "" ? "" : Menus.keyOf(command)
    property bool tipShown: false
    onDisabledChanged: tipShown = false
    signal clicked()

    implicitWidth: iconOnly ? view.theme.px(34) : Math.max(view.theme.px(34), btnRow.implicitWidth + view.theme.px(16))
    implicitHeight: view.theme.px(34)
    opacity: disabled ? 0.4 : 1

    Rectangle {
      anchors.fill: parent
      radius: view.theme.px(8)
      color: btn.down ? view.theme.activeFill : btn.active ? view.theme.accentWash : btn.hot ? view.theme.activeFill : "transparent"
      border.width: 1
      border.color: btn.active ? view.theme.accent : btn.hot ? view.theme.borderStrong : "transparent"
      Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
    }

    Row {
      id: btnRow
      anchors.centerIn: parent
      spacing: view.theme.px(6)

      Icon {
        anchors.verticalCenter: parent.verticalCenter
        visible: btn.icon !== ""
        name: btn.icon
        color: btn.ink
        size: view.theme.px(16)
      }

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        visible: btn.label !== ""
        text: btn.label
        color: btn.ink
        font.family: view.theme.fontFamily
        font.pixelSize: view.theme.px(12)
        font.weight: Font.Medium
      }
    }

    MouseArea {
      id: btnMouse
      anchors.fill: parent
      enabled: !btn.disabled
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton
      cursorShape: view.hudArmed ? Qt.PointingHandCursor : Qt.ArrowCursor
      onContainsMouseChanged: {
        if (containsMouse) view.hudControlHoverCount++
        else {
          btn.tipShown = false
          view.hudControlHoverCount = Math.max(0, view.hudControlHoverCount - 1)
          view.hudEvent({ type: "disarm" })
        }
      }
      onPositionChanged: function(mouse) { view.hudControlMotion(btnMouse, mouse.x, mouse.y) }
      onPressed: function(mouse) {
        btn.tipShown = false
        if (!view.hudControlReady(btnMouse, mouse.x, mouse.y)) {
          mouse.accepted = false
          return
        }
      }
      onClicked: {
        if (btn.command !== "") view.triggerHud(btn.command, btn.oneShot)
        else btn.clicked()
      }
    }

    HoverHandler {
      id: disabledHover
      enabled: btn.disabled && btn.reason !== ""
      onHoveredChanged: if (!hovered) btn.tipShown = false
    }

    Timer {
      interval: 420
      running: ((!btn.disabled && btnMouse.containsMouse && !btnMouse.pressed) || (btn.disabled && disabledHover.hovered)) && view.hudArmed && btn.tipText !== ""
      onTriggered: btn.tipShown = true
    }

    Loader {
      active: btn.tipShown && view.hudShown
      sourceComponent: Tooltip {
        theme: view.theme
        text: btn.tipText
        keycap: btn.tipKey
        parent: view.tipLayer || btn.Window.contentItem
        readonly property point at: parent ? btn.mapToItem(parent, btn.width / 2, 0) : Qt.point(0, 0)
        x: Math.max(4, Math.min(at.x - width / 2, (parent ? parent.width : 0) - width - 4))
        y: parent && at.y + btn.height + height + 8 > parent.height ? at.y - height - 6 : at.y + btn.height + 6
      }
    }
  }

  // Auto-hiding HUD bars: instantiated on first HUD reveal of a reader session
  // so cold start and reader open pay 0 ms for them. Declared before settings
  // and chapters overlays so panels draw cleanly above the HUD bars.
  Loader {
    id: hudLoader
    anchors.fill: parent
    active: view.open && view.hudLoaded
    sourceComponent: Item {
      anchors.fill: parent

      // Auto-hiding HUD top bar: back, manga & chapter title, chapters, bookmark, settings, more.
      // No full-bar MouseArea: empty bar space passes clicks straight through to the page tap zone.
      Rectangle {
        id: topBar
        objectName: "readerTopBar"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: view.theme.px(48)
        visible: view.hudShown
        onVisibleChanged: if (!visible) view.topBarHovered = false
        color: Qt.alpha(view.theme.elevated, 0.92)

        HoverHandler {
          onHoveredChanged: view.topBarHovered = hovered
          onPointChanged: if (hovered) view.hudControlMotion(topBar, point.position.x, point.position.y)
        }

        Rectangle {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: 1
          color: view.theme.borderSubtle
        }

        readonly property var curChapter: view.reader && view.reader.chapters ? view.reader.chapters[view.reader.index] || null : null

        HudBtn {
          id: backBtn
          objectName: "hudBackBtn"
          anchors.left: parent.left
          anchors.leftMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          icon: "back"
          tip: "Back"
          command: "reader.close"
          oneShot: true
        }

        Text {
          id: titleText
          textFormat: Text.PlainText
          anchors.left: backBtn.right
          anchors.leftMargin: view.theme.px(10)
          anchors.right: topRightRow.left
          anchors.rightMargin: view.theme.px(10)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: !view.reader || !topBar.curChapter ? "" : (view.reader.mangaTitle ? view.reader.mangaTitle + " · " : "") + view.chapterLabel(topBar.curChapter) + (view.reader.incognito ? "   incognito" : "") + (view.autoSpeed > 0 ? "   auto " + view.autoSpeed + "x" + (view.paused ? " paused" : "") : "") + (view.reader.shifted && !view.inStrip ? "   pairs shifted" : "") + (view.original ? "   original page" : "") + ({ first: "   no previous chapter", last: "   no next chapter" }[view.reader.edge] || "") + (view.note ? "   " + view.note : "")
          color: view.note ? view.theme.accentText : view.theme.textPrimary
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(13)
          font.weight: Font.Medium
        }

        Row {
          id: topRightRow
          anchors.right: parent.right
          anchors.rightMargin: view.theme.px(12)
          anchors.verticalCenter: parent.verticalCenter
          spacing: view.theme.px(4)

          HudBtn {
            objectName: "hudChaptersBtn"
            icon: "list"
            tip: "Chapters"
            command: "reader.chapters"
            active: view.chaptersOpen
          }

          HudBtn {
            objectName: "hudBookmarkBtn"
            readonly property bool marked: !!(topBar.curChapter && topBar.curChapter.bookmarked)
            icon: "bookmark"
            tip: marked ? "Remove bookmark" : "Bookmark chapter"
            command: "reader.bookmark"
            active: marked
            activeInk: view.theme.bookmark
          }

          HudBtn {
            objectName: "hudSettingsBtn"
            icon: "settings"
            tip: "Reader settings"
            command: "reader.settings"
            active: view.panelOpen
          }

          HudBtn {
            id: moreBtn
            objectName: "hudMoreBtn"
            icon: "more"
            tip: "More"
            active: view.readerMenuOpen
            onClicked: view.openReaderMenu(moreBtn)
          }
        }
      }

      // Auto-hiding HUD bottom bar: prev chapter, page scrubber + count, next chapter, reading mode, fit, zoom.
      // No full-bar MouseArea: empty bar space passes clicks straight through to the page tap zone.
      Rectangle {
        id: bottomBar
        objectName: "readerBottomBar"
        readonly property bool compact: width < 820
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: compact ? view.theme.px(84) : view.theme.px(48)
        visible: view.hudShown && view.reader !== null && view.reader.state === "ok"
        onVisibleChanged: if (!visible) view.bottomBarHovered = false
        color: Qt.alpha(view.theme.elevated, 0.92)

        HoverHandler {
          onHoveredChanged: view.bottomBarHovered = hovered
          onPointChanged: if (hovered) view.hudControlMotion(bottomBar, point.position.x, point.position.y)
        }

        Rectangle {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          height: 1
          color: view.theme.borderSubtle
        }

        Item {
          id: scrubRow
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.leftMargin: view.theme.px(12)
          anchors.rightMargin: view.theme.px(12)
          height: bottomBar.compact ? view.theme.px(42) : parent.height

          HudBtn {
            id: prevChBtn
            objectName: "hudPrevChapterBtn"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            label: bottomBar.compact ? "‹" : "‹ Prev"
            tip: "Previous chapter"
            reason: "No previous chapter"
            command: "reader.previousChapter"
            disabled: !view.reader || view.reader.index <= 0
          }

          Item {
            id: scrubber
            objectName: "hudScrubber"
            anchors.left: prevChBtn.right
            anchors.leftMargin: view.theme.px(10)
            anchors.right: pageCountBtn.visible ? pageCountBtn.left : nextChBtn.left
            anchors.rightMargin: view.theme.px(10)
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            readonly property int shownPage: view.scrubbing && view.scrubPreview >= 0 ? view.scrubPreview : view.reader ? view.reader.page : 0
            readonly property real ratio: view.reader && view.reader.state === "ok" ? ReaderHud.scrubberRatio(shownPage, view.reader.pages.length) : 0

            Rectangle {
              id: scrubTrack
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              height: view.theme.px(4)
              radius: height / 2
              color: view.theme.borderStrong

              Rectangle {
                width: Math.max(0, Math.min(parent.width, parent.width * scrubber.ratio))
                height: parent.height
                radius: height / 2
                color: view.theme.accent
              }
            }

            Rectangle {
              width: view.theme.px(12)
              height: width
              radius: width / 2
              x: Math.max(0, Math.min(parent.width - width, parent.width * scrubber.ratio - width / 2))
              anchors.verticalCenter: parent.verticalCenter
              color: view.theme.accent
            }

            MouseArea {
              id: scrubMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton
              cursorShape: view.hudArmed ? Qt.PointingHandCursor : Qt.ArrowCursor
              onContainsMouseChanged: {
                if (containsMouse) view.hudControlHoverCount++
                else {
                  view.hudControlHoverCount = Math.max(0, view.hudControlHoverCount - 1)
                  view.hudEvent({ type: "disarm" })
                }
              }
              onPressed: function(mouse) {
                if (!view.live) return
                if (!view.hudControlReady(scrubMouse, mouse.x, mouse.y)) {
                  mouse.accepted = false
                  return
                }
                view.autoSpeed = 0
                view.scrubbing = true
                view.scrubMove(mouse.x, width)
              }
              onPositionChanged: function(mouse) {
                if (pressed && view.scrubbing) view.scrubMove(mouse.x, width)
                else if (!pressed) view.hudControlMotion(scrubMouse, mouse.x, mouse.y)
              }
              onReleased: view.scrubCommit()
              onCanceled: {
                view.scrubbing = false
                view.scrubPreview = -1
              }
            }
          }

          HudBtn {
            id: pageCountBtn
            objectName: "hudPageCount"
            visible: view.values.showPageNumber !== false
            anchors.right: nextChBtn.left
            anchors.rightMargin: view.theme.px(6)
            anchors.verticalCenter: parent.verticalCenter
            label: view.reader && view.reader.state === "ok" ? (scrubber.shownPage + 1) + " / " + view.reader.pages.length : ""
            tip: "Go to page"
            command: "reader.goto"
            active: view.scrubbing || view.editing
          }

          HudBtn {
            id: nextChBtn
            objectName: "hudNextChapterBtn"
            anchors.right: bottomBar.compact ? parent.right : modeRowWide.left
            anchors.rightMargin: bottomBar.compact ? 0 : view.theme.px(10)
            anchors.verticalCenter: parent.verticalCenter
            label: bottomBar.compact ? "›" : "Next ›"
            tip: "Next chapter"
            reason: "No next chapter"
            command: "reader.nextChapter"
            disabled: !view.reader || view.reader.index + 1 >= view.reader.chapters.length
          }

          Row {
            id: modeRowWide
            visible: !bottomBar.compact
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.theme.px(4)

            HudBtn {
              objectName: "hudModeBtn"
              label: view.reader ? ReaderHud.modeShort(view.reader.mode, false) : ""
              tip: "Reading mode"
              command: "reader.mode"
            }

            HudBtn {
              objectName: "hudFitBtn"
              visible: !view.inStrip
              label: ReaderHud.fitShort(view.pageFit, false)
              tip: "Page fit"
              command: "reader.fit"
            }

            HudBtn {
              objectName: "hudZoomOutBtn"
              icon: "minus"
              tip: view.inStrip ? "Narrower strip" : "Zoom out"
              command: "reader.zoomOut"
            }

            HudBtn {
              objectName: "hudZoomResetBtn"
              label: view.inStrip ? (view.stripZoom > 1 ? Math.round(view.stripZoom * 100) + "%" : view.webtoonWidth + "%") : Math.round(view.zoom * 100) + "%"
              tip: "Reset zoom"
              command: "reader.zoomReset"
            }

            HudBtn {
              objectName: "hudZoomInBtn"
              icon: "plus"
              tip: view.inStrip ? "Wider strip" : "Zoom in"
              command: "reader.zoomIn"
            }
          }
        }

        Row {
          visible: bottomBar.compact
          anchors.bottom: parent.bottom
          anchors.bottomMargin: view.theme.px(4)
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: view.theme.px(4)

          HudBtn {
            objectName: "hudModeBtnCompact"
            label: view.reader ? ReaderHud.modeShort(view.reader.mode, true) : ""
            tip: "Reading mode"
            command: "reader.mode"
          }

          HudBtn {
            objectName: "hudFitBtnCompact"
            visible: !view.inStrip
            label: ReaderHud.fitShort(view.pageFit, true)
            tip: "Page fit"
            command: "reader.fit"
          }

          HudBtn {
            icon: "minus"
            tip: view.inStrip ? "Narrower strip" : "Zoom out"
            command: "reader.zoomOut"
          }

          HudBtn {
            label: view.inStrip ? (view.stripZoom > 1 ? Math.round(view.stripZoom * 100) + "%" : view.webtoonWidth + "%") : Math.round(view.zoom * 100) + "%"
            tip: "Reset zoom"
            command: "reader.zoomReset"
          }

          HudBtn {
            icon: "plus"
            tip: view.inStrip ? "Wider strip" : "Zoom in"
            command: "reader.zoomIn"
          }
        }
      }
    }
  }

  // Auto-scroll hold-to-pause chip (reader.pause): shown only while auto-scroll runs.
  Loader {
    id: autoScrollLoader
    anchors.fill: parent
    active: view.open && view.autoSpeed > 0
    sourceComponent: Item {
      anchors.fill: parent

      Rectangle {
        id: autoChip
        objectName: "hudAutoScrollChip"
        anchors.top: parent.top
        anchors.topMargin: view.theme.px(58)
        anchors.horizontalCenter: parent.horizontalCenter
        width: autoRow.implicitWidth + view.theme.px(24)
        height: view.theme.px(34)
        radius: height / 2
        color: Qt.alpha(view.theme.elevated, 0.94)
        border.width: 1
        border.color: view.paused ? view.theme.accent : view.theme.borderStrong

        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          radius: parent.radius - 1
          visible: view.paused
          color: view.theme.accentWash
        }

        Row {
          id: autoRow
          anchors.centerIn: parent
          spacing: view.theme.px(8)

          Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: "play"
            color: view.paused ? view.theme.accent : view.theme.textPrimary
            size: view.theme.px(14)
          }

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: view.paused ? "Paused · " + view.autoSpeed + "x" : "Auto " + view.autoSpeed + "x · Hold to pause"
            color: view.paused ? view.theme.accentText : view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(12)
            font.weight: Font.Medium
          }

          Keycap {
            anchors.verticalCenter: parent.verticalCenter
            theme: view.theme
            text: Menus.keyOf("reader.pause")
            textColor: view.theme.textSecondary
            fill: view.theme.canvas
            outline: view.theme.borderStrong
          }
        }

        MouseArea {
          id: autoMouse
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton
          onPressed: view.pressPause()
          onReleased: view.releasePause()
          onCanceled: view.releasePause()
        }
      }
    }
  }

  // The first socket is made on the UI thread and slows a chapter open, so
  // only a load that lasts starts it. Core's topic sends its current state on
  // subscribe, so a window opened before then still shows.
  readonly property bool loadingPages: open && reader !== null && reader.state === "loading" && config !== null
  property bool loadingLong: false
  onLoadingPagesChanged: {
    loadingLong = false
    if (loadingPages) webviewDelay.restart()
    else webviewDelay.stop()
  }

  Timer {
    id: webviewDelay
    interval: 400
    onTriggered: view.loadingLong = true
  }

  LiveSocket {
    objectName: "webviewSocket"
    config: view.config
    topic: "webview"
    running: view.loadingLong
    onRunningChanged: if (!running) view.webviewPresenting = false
    onResult: function(data) { view.webviewPresenting = !!(data && data.presenting) }
  }

  // Loading or error notice, with a "Try again" button (reader.retry) under failures.
  Loader {
    id: noticeLoader
    anchors.fill: parent
    active: view.open && (view.problem !== null || view.nativeProblem !== "" || (view.reader !== null && view.reader.state === "loading"))
    sourceComponent: Item {
      id: noticeRoot
      anchors.fill: parent

      readonly property bool hasError: view.problem !== null || view.nativeProblem !== ""
      readonly property string msg: !view.reader ? "" : view.problem ? view.problem.title + ". " + view.problem.detail : view.nativeProblem ? view.nativeProblem : view.reader.state === "loading" ? (view.webviewPresenting ? "Check the verification window to continue loading " + view.chapterLabel(view.reader.chapters[view.reader.index]) : "Loading " + view.chapterLabel(view.reader.chapters[view.reader.index])) : ""

      Column {
        anchors.centerIn: parent
        width: Math.min(parent.width - view.theme.px(48), view.theme.px(560))
        spacing: view.theme.px(16)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
          visible: text !== ""
          text: noticeRoot.msg
          color: noticeRoot.hasError ? view.theme.urgent : view.theme.textMuted
          font.family: view.theme.fontFamily
          font.pixelSize: view.theme.px(14)
          font.weight: noticeRoot.hasError ? Font.Medium : Font.Normal
        }

        Button {
          objectName: "readerRetryBtn"
          visible: noticeRoot.hasError
          anchors.horizontalCenter: parent.horizontalCenter
          theme: view.theme
          variant: "secondary"
          icon: "reload"
          text: "Try again"
          showKey: true
          command: "reader.retry"
          scope: view.keyScope
          tipLayer: view.tipLayer || view
          onKey: view.triggerHud("reader.retry", true)
          onRun: view.triggerHud("reader.retry", true)
        }
      }
    }
  }

  // Reader settings side panel (s or top bar Settings button): instantiated only while open.
  Loader {
    id: panelLoader
    anchors.fill: parent
    active: view.panelOpen
    sourceComponent: Item {
      anchors.fill: parent

      // Under the open panel: clicks, right-clicks, hover and wheel never leak to the page or HUD.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.closeSettings() }
        onWheel: function(wheel) { wheel.accepted = true }
      }

      Panel {
        id: panelBox
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: view.theme.px(16)
        anchors.topMargin: view.hudShown ? view.topBarHeight + view.theme.px(12) : view.theme.px(16)
        width: Math.min(parent.width - view.theme.px(32), view.theme.px(408))
        readonly property real maxHeight: Math.max(view.theme.px(200), parent.height - anchors.topMargin - view.bottomBarHeight - view.theme.px(16))
        height: Math.min(maxHeight, view.theme.px(48 + 16) + panelTabs.implicitHeight + view.theme.px(12) + panel.implicitHeight + view.theme.px(12) + panelHint.height + view.theme.px(8))
        implicitHeight: 0
        theme: view.theme
        title: "Reader settings"
        closeCommand: "reader.settingsClose"
        scope: view.keyScope
        tipLayer: view.tipLayer || view
        onKey: view.closeSettings()
        onRun: view.closeSettings()

        Row {
          id: panelTabs
          anchors.top: parent.top
          anchors.left: parent.left
          spacing: view.theme.px(6)

          Repeater {
            model: Reader.PANEL_TABS

            Chip {
              required property var modelData
              required property int index
              objectName: "panelTab_" + modelData.label
              theme: view.theme
              kind: "segment"
              height: view.theme.px(30)
              text: modelData.label
              selected: index === view.panelTab
              onClicked: view.selectPanelTab(index)
            }
          }
        }

        Flickable {
          id: panelFlick
          anchors.top: panelTabs.bottom
          anchors.topMargin: view.theme.px(12)
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: panelHint.top
          anchors.bottomMargin: view.theme.px(10)
          clip: true
          contentWidth: width
          contentHeight: panel.implicitHeight
          boundsBehavior: Flickable.StopAtBounds

          function followCursor() {
            const item = panelRep.itemAt(view.panelCursor)
            if (!item) return
            const top = item.y
            const bot = item.y + item.height
            if (top < contentY) contentY = top
            else if (bot > contentY + height) contentY = Math.max(0, Math.min(top, bot - height))
          }

          Component.onCompleted: Qt.callLater(followCursor)

          Connections {
            target: view
            function onPanelCursorChanged() { if (view.panelOpen) panelFlick.followCursor() }
            function onPanelTabChanged() { panelFlick.contentY = 0 }
          }

          Column {
            id: panel
            width: panelFlick.width
            spacing: view.theme.px(2)

            Repeater {
              id: panelRep
              model: view.panelRows

              Column {
                id: panelRow
                required property var modelData
                required property int index
                readonly property bool current: index === view.panelCursor
                readonly property var settingMeta: modelData.manga ? null : Reader.settingRow(modelData.key)
                readonly property bool isBool: !!settingMeta && settingMeta.type === "bool"
                readonly property bool hasChips: modelData.options !== undefined
                readonly property bool showLegend: view.tapLegend !== null && ((modelData.key === "tapInvertPaged" && !view.inStrip) || (modelData.key === "tapInvertWebtoon" && view.inStrip))
                width: panel.width
                spacing: view.theme.px(6)

                Text {
                  textFormat: Text.PlainText
                  visible: panelRow.index === 0 || (panelRow.index === 1 && view.panelRows[0].manga)
                  topPadding: panelRow.index === 0 ? 0 : view.theme.px(10)
                  bottomPadding: view.theme.px(2)
                  leftPadding: view.theme.px(4)
                  text: panelRow.modelData.manga ? "This manga" : "Every manga"
                  color: view.theme.textMuted
                  font.family: view.theme.fontFamily
                  font.pixelSize: view.theme.px(11)
                  font.weight: Font.DemiBold
                  font.capitalization: Font.AllUppercase
                }

                Rectangle {
                  id: rowHeader
                  width: parent.width
                  height: view.theme.px(36)
                  radius: view.theme.px(8)
                  color: panelRow.current ? view.theme.activeFill : rowMouse.containsMouse ? view.theme.surface : "transparent"
                  border.width: panelRow.current ? 2 : 0
                  border.color: view.theme.accent

                  MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (!panelRow.hasChips) view.activateSettingRow(panelRow.index)
                      else view.pointSettingRow(panelRow.index, false)
                    }
                    onDoubleClicked: {
                      if (panelRow.hasChips) view.pointSettingRow(panelRow.index, true)
                    }
                  }

                  Text {
                    id: rowLabel
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: view.theme.px(10)
                    anchors.right: rightControl.left
                    anchors.rightMargin: view.theme.px(8)
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: panelRow.modelData.label
                    color: view.theme.textPrimary
                    font.family: view.theme.fontFamily
                    font.pixelSize: view.theme.px(13)
                    font.weight: Font.Medium
                  }

                  Item {
                    id: rightControl
                    anchors.right: parent.right
                    anchors.rightMargin: view.theme.px(8)
                    anchors.verticalCenter: parent.verticalCenter
                    width: panelRow.isBool ? boolSwitch.implicitWidth : !panelRow.hasChips ? choicePill.implicitWidth : valueText.implicitWidth
                    height: parent.height
                    z: 1

                    Switch {
                      id: boolSwitch
                      objectName: "settingSwitch_" + panelRow.modelData.key
                      visible: panelRow.isBool
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      theme: view.theme
                      selected: panelRow.isBool && view.values[panelRow.modelData.key] === true
                      onClicked: view.activateSettingRow(panelRow.index)
                    }

                    Rectangle {
                      id: choicePill
                      objectName: "settingChoice_" + panelRow.modelData.key
                      visible: !panelRow.isBool && !panelRow.hasChips
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      implicitWidth: Math.min(view.theme.px(160), choiceText.implicitWidth + view.theme.px(16))
                      height: view.theme.px(26)
                      radius: view.theme.px(6)
                      color: choiceMouse.containsMouse ? view.theme.activeFill : view.theme.surface
                      border.width: 1
                      border.color: choiceMouse.containsMouse ? view.theme.borderStrong : view.theme.borderSubtle

                      Text {
                        id: choiceText
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, choicePill.implicitWidth - view.theme.px(12))
                        elide: Text.ElideRight
                        text: panelRow.modelData.text
                        color: view.theme.textPrimary
                        font.family: view.theme.fontFamily
                        font.pixelSize: view.theme.px(12)
                        font.weight: Font.Medium
                      }

                      MouseArea {
                        id: choiceMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.activateSettingRow(panelRow.index)
                      }
                    }

                    Text {
                      id: valueText
                      textFormat: Text.PlainText
                      visible: panelRow.hasChips
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      text: panelRow.modelData.text
                      color: panelRow.current ? view.theme.accentText : view.theme.textSecondary
                      font.family: view.theme.fontFamily
                      font.pixelSize: view.theme.px(12)
                      font.weight: Font.Medium
                    }
                  }
                }

                // Direct 1-click option chips for reading mode, tap zones, and color filters.
                Flow {
                  visible: panelRow.hasChips
                  width: parent.width - view.theme.px(8)
                  x: view.theme.px(4)
                  bottomPadding: view.theme.px(4)
                  spacing: view.theme.px(4)

                  Repeater {
                    model: panelRow.modelData.options || []

                    Rectangle {
                      id: optChip
                      required property var modelData
                      readonly property bool chosen: optChip.modelData.value === panelRow.modelData.value
                      objectName: "tapOpt_" + panelRow.modelData.key + "_" + optChip.modelData.value
                      width: optText.implicitWidth + view.theme.px(14)
                      height: view.theme.px(26)
                      radius: view.theme.px(6)
                      color: chosen ? view.theme.accentWash : optMouse.containsMouse ? view.theme.activeFill : view.theme.surface
                      border.width: 1
                      border.color: chosen ? view.theme.accent : optMouse.containsMouse ? view.theme.borderStrong : view.theme.borderSubtle

                      Text {
                        id: optText
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: optChip.modelData.label
                        color: optChip.chosen ? view.theme.accentText : optMouse.containsMouse ? view.theme.textPrimary : view.theme.textSecondary
                        font.family: view.theme.fontFamily
                        font.pixelSize: view.theme.px(12)
                        font.weight: Font.Medium
                      }

                      MouseArea {
                        id: optMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.pickSettingOption(panelRow.index, panelRow.modelData.key, optChip.modelData.value)
                      }
                    }
                  }
                }

                // Compact 3x3 tap-zone map for the active reading mode.
                Row {
                  visible: panelRow.showLegend
                  objectName: "tapZoneLegend"
                  x: view.theme.px(4)
                  bottomPadding: view.theme.px(6)
                  spacing: view.theme.px(12)

                  Grid {
                    columns: 3
                    spacing: view.theme.px(3)

                    Repeater {
                      model: panelRow.showLegend && view.tapLegend ? view.tapLegend.cells : []

                      Rectangle {
                        id: tzCell
                        required property var modelData
                        width: view.theme.px(26)
                        height: view.theme.px(18)
                        radius: view.theme.px(4)
                        color: tzCell.modelData.kind === "next" ? view.theme.accentWash : tzCell.modelData.kind === "prev" ? view.theme.surface : "transparent"
                        border.width: 1
                        border.color: tzCell.modelData.kind === "next" ? view.theme.accent : tzCell.modelData.kind === "prev" ? view.theme.borderStrong : view.theme.borderSubtle

                        Text {
                          textFormat: Text.PlainText
                          anchors.centerIn: parent
                          text: tzCell.modelData.code
                          color: tzCell.modelData.kind === "next" ? view.theme.accentText : tzCell.modelData.kind === "prev" ? view.theme.textPrimary : view.theme.textMuted
                          font.family: view.theme.fontFamily
                          font.pixelSize: view.theme.px(11)
                          font.weight: Font.DemiBold
                        }
                      }
                    }
                  }

                  Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: view.theme.px(2)

                    Text {
                      textFormat: Text.PlainText
                      text: "N  next"
                      color: view.theme.accentText
                      font.family: view.theme.fontFamily
                      font.pixelSize: view.theme.px(11)
                      font.weight: Font.Medium
                    }
                    Text {
                      textFormat: Text.PlainText
                      text: "P  previous"
                      color: view.theme.textPrimary
                      font.family: view.theme.fontFamily
                      font.pixelSize: view.theme.px(11)
                      font.weight: Font.Medium
                    }
                    Text {
                      textFormat: Text.PlainText
                      text: "·  no turn"
                      color: view.theme.textMuted
                      font.family: view.theme.fontFamily
                      font.pixelSize: view.theme.px(11)
                    }
                  }
                }
              }
            }
          }
        }

        HintBar {
          id: panelHint
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          maxWidth: parent.width
          theme: view.theme
          scope: "reader-settings"
          text: "j k move   h l tab   enter change   esc close"
          commandOf: function(event) { return Commands.dispatch({ palette: false, view: "reader-settings", editing: "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
          onKey: function(event) {
            if (!view.settingsLive) return
            const id = Commands.dispatch({ palette: false, view: "reader-settings", editing: "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
            if (id === "reader.settingsClose") view.closeSettings()
            else view.key(event)
          }
        }
      }
    }
  }

  // In-reader chapter list side panel (t or top bar Chapters button): instantiated only while open.
  Loader {
    id: chaptersLoader
    anchors.fill: parent
    active: view.chaptersOpen
    sourceComponent: Item {
      anchors.fill: parent

      // Under the open panel: clicks, right-clicks, hover and wheel never leak to the page or HUD.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onClicked: function(mouse) { if (mouse.button === Qt.LeftButton) view.closeChapters() }
        onWheel: function(wheel) { wheel.accepted = true }
      }

      Panel {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: view.theme.px(16)
        anchors.topMargin: view.hudShown ? view.topBarHeight + view.theme.px(12) : view.theme.px(16)
        width: Math.min(parent.width - view.theme.px(32), view.theme.px(360))
        readonly property real maxHeight: Math.max(view.theme.px(200), parent.height - anchors.topMargin - view.bottomBarHeight - view.theme.px(16))
        height: Math.min(maxHeight, Math.max(view.theme.px(160), view.chapterRows.length * view.theme.px(40) + view.theme.px(48 + 16 + 10) + chaptersHint.height + view.theme.px(8)))
        implicitHeight: 0
        theme: view.theme
        title: "Chapters (" + view.chapterRows.length + ")"
        closeCommand: "reader.chaptersClose"
        scope: view.keyScope
        tipLayer: view.tipLayer || view
        onKey: view.closeChapters()
        onRun: view.closeChapters()

        ListView {
          id: chaptersList
          anchors.top: parent.top
          anchors.bottom: chaptersHint.top
          anchors.bottomMargin: view.theme.px(10)
          anchors.left: parent.left
          anchors.right: parent.right
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: view.chapterRows
          currentIndex: view.chaptersCursor
          onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
          Component.onCompleted: positionViewAtIndex(view.chaptersCursor, ListView.Center)

          delegate: Rectangle {
            id: chRow
            required property var modelData
            required property int index
            readonly property bool selected: index === view.chaptersCursor
            width: chaptersList.width
            height: view.theme.px(40)
            radius: view.theme.px(8)
            color: chRow.modelData.current ? view.theme.accentWash : chMouse.containsMouse ? view.theme.surface : "transparent"
            border.width: chRow.selected ? 2 : 0
            border.color: view.theme.accent

            Rectangle {
              id: chDot
              width: view.theme.px(6)
              height: width
              radius: width / 2
              anchors.left: parent.left
              anchors.leftMargin: view.theme.px(10)
              anchors.verticalCenter: parent.verticalCenter
              visible: chRow.modelData.current || !chRow.modelData.read
              color: chRow.modelData.current ? view.theme.accent : view.theme.textMuted
            }

            Text {
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.leftMargin: view.theme.px(24)
              anchors.right: chIcons.left
              anchors.rightMargin: view.theme.px(8)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              text: view.chapterLabel(chRow.modelData)
              color: chRow.modelData.current ? view.theme.accentText : chRow.modelData.read ? view.theme.textMuted : view.theme.textPrimary
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              font.weight: chRow.modelData.current ? Font.DemiBold : Font.Medium
            }

            Row {
              id: chIcons
              anchors.right: parent.right
              anchors.rightMargin: view.theme.px(10)
              anchors.verticalCenter: parent.verticalCenter
              spacing: view.theme.px(6)

              Icon {
                visible: chRow.modelData.bookmarked
                name: "bookmark"
                color: view.theme.bookmark
                size: view.theme.px(14)
              }

              Icon {
                visible: chRow.modelData.downloaded
                name: "onDisk"
                color: view.theme.download
                size: view.theme.px(14)
              }
            }

            MouseArea {
              id: chMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: view.activateChapterRow(chRow.index)
            }
          }
        }

        HintBar {
          id: chaptersHint
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          maxWidth: parent.width
          theme: view.theme
          scope: "reader-chapters"
          text: "j k move   enter open   esc close"
          commandOf: function(event) { return Commands.dispatch({ palette: false, view: "reader-chapters", editing: "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
          onKey: function(event) {
            if (!view.chaptersLive) return
            const id = Commands.dispatch({ palette: false, view: "reader-chapters", editing: "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
            if (id === "reader.chaptersClose") view.closeChapters()
            else if (id === "reader.chaptersChoose") view.activateChapterRow(view.chaptersCursor)
            else view.key(event)
          }
        }
      }
    }
  }

  // Go-to-page dialog (g): instantiated only while editing so cold start builds none of its controls.
  Loader {
    id: goToLoader
    anchors.fill: parent
    active: view.open && view.editing
    sourceComponent: Item {
      anchors.fill: parent

      // While the Go-to-page field edits, clicks, right-clicks, hover and wheel stay off the page and HUD.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: function(wheel) { wheel.accepted = true }
      }

      Item {
        id: goToBox
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: view.bottomBarHeight + view.theme.px(16)
        width: goTo.implicitWidth + view.theme.px(28)
        height: goTo.implicitHeight + view.theme.px(20)

        RectangularShadow {
          anchors.fill: goToFrame
          offset.y: 16
          blur: 40
          radius: goToFrame.radius
          color: Qt.rgba(0, 0, 0, 0.62)
        }

        Rectangle {
          id: goToFrame
          anchors.fill: parent
          radius: view.theme.px(12)
          color: view.theme.elevated
          border.width: 1
          border.color: view.theme.borderStrong
        }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.AllButtons
          hoverEnabled: true
          onWheel: function(wheel) { wheel.accepted = true }
        }

        Row {
          id: goTo
          anchors.centerIn: parent
          spacing: view.theme.px(10)

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: "Go to page"
            color: view.theme.textPrimary
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
            font.weight: Font.Medium
          }

          Field {
            anchors.verticalCenter: parent.verticalCenter
            theme: view.theme
            input: field
            width: view.theme.px(72)
            height: view.theme.px(34)

            TextInput {
              id: field
              anchors.fill: parent
              verticalAlignment: Text.AlignVCenter
              clip: true
              color: view.theme.textPrimary
              selectionColor: view.theme.activeFill
              font.family: view.theme.fontFamily
              font.pixelSize: view.theme.px(13)
              validator: IntValidator { bottom: 1 }
              Component.onCompleted: view.pageField = field
              Component.onDestruction: if (view.pageField === field) view.pageField = null
              Keys.onPressed: function(event) { view.key(event) }
            }
          }

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: view.reader && view.reader.state === "ok" ? "of " + view.reader.pages.length : ""
            color: view.theme.textMuted
            font.family: view.theme.fontFamily
            font.pixelSize: view.theme.px(13)
          }

          Button {
            objectName: "readerGotoCommitBtn"
            anchors.verticalCenter: parent.verticalCenter
            theme: view.theme
            height: view.theme.px(34)
            variant: "primary"
            text: "Go"
            tipLayer: view.tipLayer || view
            onClicked: view.commitGoto()
          }

          Button {
            objectName: "readerGotoCancelBtn"
            anchors.verticalCenter: parent.verticalCenter
            theme: view.theme
            height: view.theme.px(34)
            variant: "secondary"
            text: "Cancel"
            tipLayer: view.tipLayer || view
            onClicked: view.cancelGoto()
          }
        }
      }
    }
  }
}
