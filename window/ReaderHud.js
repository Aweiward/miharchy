.pragma library

// The reader HUD (top bar, bottom bar, page scrubber, auto-hide). Pure, so
// tests/reader-hud.test.js pins its show/hide rules, edge detection, and
// scrubber math; ReaderView.qml wires it to the UI.

var EDGE_PX = 48
var MOVE_PX = 8
var IDLE_MS = 1500
var MODES = ["edges", "anywhere"]

// Commands that surface a brief HUD confirmation (bookmark, mode/fit/zoom
// changes, page actions, toggle). Page turns and scroll keys stay silent so
// nothing covers the page while reading.
var SHOW_COMMANDS = {
  "reader.bookmark": true,
  "reader.mode": true,
  "reader.fit": true,
  "reader.zoomIn": true,
  "reader.zoomOut": true,
  "reader.zoomReset": true,
  "reader.original": true,
  "reader.savePage": true,
  "reader.copyPage": true,
  "reader.setAsCover": true,
  "reader.openWeb": true,
  "reader.copyLink": true,
  "reader.shiftPairs": true,
  "reader.autoScroll": true
}

function initial(opts) {
  var o = opts || {}
  return {
    shown: false,
    mode: MODES.indexOf(o.mode) !== -1 ? o.mode : "edges",
    idleMs: typeof o.idleMs === "number" && o.idleMs > 0 ? o.idleMs : IDLE_MS
  }
}

function copy(state, changes) {
  var out = {}
  for (var k in state) out[k] = state[k]
  for (var j in changes) out[j] = changes[j]
  return out
}

// Which edge band y falls in ("top" | "bottom" | null).
function edgeHit(y, height, edgePx) {
  if (!(height > 0)) return null
  var band = Math.min(edgePx > 0 ? edgePx : EDGE_PX, height / 4)
  if (y <= band) return "top"
  if (y >= height - band) return "bottom"
  return null
}

// Whether any active interaction pins the HUD open (idle timer must not hide).
function isPinned(hold) {
  if (!hold) return false
  return !!(hold.barHovered || hold.scrubbing || hold.panelOpen || hold.chaptersOpen || hold.editing || hold.menuOpen)
}

// Pointer x along a scrubber track of width -> 0-based page index in [0, count - 1].
function scrubberPage(x, width, count) {
  if (!(count > 1) || !(width > 0)) return 0
  var t = Math.max(0, Math.min(1, x / width))
  return Math.round(t * (count - 1))
}

// 0-based page index -> 0..1 position along the scrubber track.
function scrubberRatio(page, count) {
  if (!(count > 1)) return 0
  return Math.max(0, Math.min(1, page / (count - 1)))
}

// event.type:
//   "open"     reader opened: starts hidden so the page is uncovered
//   "close"    reader closed: hidden
//   "show"     explicit reveal (right-click, note, feedback command)
//   "hide"     explicit hide (unless pinned)
//   "toggle"   i key: flips shown
//   "idle"     idle timer fired: hides unless event.pinned
//   "pointer"  { y, height, movedPx, edgePx? }: pointer moved while not dragging
//   "mode"     { mode }: "edges" | "anywhere"
//   "idleMs"   { ms }: idle timeout in ms
function reduce(state, event) {
  switch (event.type) {
    case "open":
    case "close":
      return state.shown ? copy(state, { shown: false }) : state
    case "show":
      return state.shown ? state : copy(state, { shown: true })
    case "hide":
      return event.pinned || !state.shown ? state : copy(state, { shown: false })
    case "toggle":
      return copy(state, { shown: !state.shown })
    case "idle":
      return event.pinned || !state.shown ? state : copy(state, { shown: false })
    case "pointer":
      if (state.mode === "anywhere") {
        if ((event.movedPx || 0) >= MOVE_PX) return state.shown ? state : copy(state, { shown: true })
        return state
      }
      if (edgeHit(event.y, event.height, event.edgePx) !== null) {
        return state.shown ? state : copy(state, { shown: true })
      }
      return state
    case "mode":
      return MODES.indexOf(event.mode) !== -1 && event.mode !== state.mode ? copy(state, { mode: event.mode }) : state
    case "idleMs":
      return typeof event.ms === "number" && event.ms > 0 && event.ms !== state.idleMs ? copy(state, { idleMs: event.ms }) : state
  }
  return state
}

function showsOnCommand(id) {
  return SHOW_COMMANDS[id] === true
}

function modeShort(readingMode, compact) {
  var map = compact
    ? { "paged-rtl": "RTL", "paged-ltr": "LTR", "paged-vertical": "Vert", "webtoon": "Web", "continuous-vertical": "Cont" }
    : { "paged-rtl": "RTL", "paged-ltr": "LTR", "paged-vertical": "Vertical", "webtoon": "Webtoon", "continuous-vertical": "Continuous" }
  return map[readingMode] || readingMode || ""
}

function fitShort(pageFit, compact) {
  var map = compact
    ? { screen: "Screen", width: "Width", height: "Height", original: "Orig" }
    : { screen: "Fit screen", width: "Fit width", height: "Fit height", original: "Original" }
  return map[pageFit] || pageFit || ""
}

// Chapters for the in-reader chapter list: newest first (matching MangaDetail),
// each entry carrying its index in reader.chapters so choosing it jumps directly.
function chapterEntries(chapters, currentIndex) {
  if (!chapters || !chapters.length) return []
  var out = []
  for (var i = chapters.length - 1; i >= 0; i--) {
    var c = chapters[i]
    out.push({
      id: c.id,
      name: c.name,
      number: c.number,
      read: c.read === true,
      bookmarked: c.bookmarked === true,
      downloaded: c.downloaded === true,
      scanlator: c.scanlator || "",
      readerIndex: i,
      current: i === currentIndex
    })
  }
  return out
}

function currentEntryIndex(entries) {
  for (var i = 0; i < entries.length; i++) if (entries[i].current) return i
  return 0
}

if (typeof module !== "undefined") {
  module.exports = {
    EDGE_PX: EDGE_PX,
    MOVE_PX: MOVE_PX,
    IDLE_MS: IDLE_MS,
    MODES: MODES,
    SHOW_COMMANDS: SHOW_COMMANDS,
    initial: initial,
    edgeHit: edgeHit,
    isPinned: isPinned,
    scrubberPage: scrubberPage,
    scrubberRatio: scrubberRatio,
    reduce: reduce,
    showsOnCommand: showsOnCommand,
    modeShort: modeShort,
    fitShort: fitShort,
    chapterEntries: chapterEntries,
    currentEntryIndex: currentEntryIndex
  }
}
