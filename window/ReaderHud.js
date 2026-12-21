.pragma library

// The reader HUD (top bar, bottom bar, page scrubber, auto-hide). Pure, so
// tests/reader-hud.test.js pins its show/hide rules, edge detection, dwell-aim
// tap passthrough, and scrubber math; ReaderView.qml wires it to the UI.
//
// Taps win over the HUD (default "dwell-aim" rule):
//   - Moving into the top/bottom EDGE_PX band starts a DWELL_MS pause before
//     the bars appear, so quick edge taps never meet a shown bar.
//   - Empty bar space has no blocking MouseArea and always passes clicks to
//     the page tap zone.
//   - When the bars appear from an edge pause (not an explicit key or
//     right-click), controls stay unarmed until the pointer moves >= ARM_PX
//     to aim at a control, so a stationary cursor resting in a band never has
//     a pop-up control steal its tap.
//   - Any page tap cancels pending dwell and dismisses the HUD immediately.
// Alternate rules ("passthrough", "dwell", "stop-on-control") stay selectable
// via setHudRule() so the HUD rule benchmark remains rerunnable on clean trees.

var EDGE_PX = 48
var MOVE_PX = 8
var ARM_PX = 4
var IDLE_MS = 1500
var DWELL_MS = 250
var ARM_MS = 250
var MODES = ["edges", "anywhere"]
var RULES = ["passthrough", "dwell", "dwell-aim", "stop-on-control"]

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
    armed: false,
    showPos: null,
    dwellPending: false,
    pendingPos: null,
    mode: MODES.indexOf(o.mode) !== -1 ? o.mode : "edges",
    rule: RULES.indexOf(o.rule) !== -1 ? o.rule : "dwell-aim",
    idleMs: typeof o.idleMs === "number" && o.idleMs > 0 ? o.idleMs : IDLE_MS,
    dwellMs: typeof o.dwellMs === "number" && o.dwellMs > 0 ? o.dwellMs : DWELL_MS,
    armMs: typeof o.armMs === "number" && o.armMs > 0 ? o.armMs : ARM_MS
  }
}

function copy(state, changes) {
  var out = {}
  for (var k in state) out[k] = state[k]
  for (var j in changes) out[j] = changes[j]
  return out
}

function dist(a, b) {
  if (!a || !b) return Infinity
  var dx = a.x - b.x
  var dy = a.y - b.y
  return Math.sqrt(dx * dx + dy * dy)
}

function hiddenChanges() {
  return { shown: false, armed: false, showPos: null, dwellPending: false, pendingPos: null }
}

// Which edge band y falls in ("top" | "bottom" | null).
function edgeHit(y, height, edgePx) {
  if (!(height > 0) || y < 0 || y > height) return null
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

// Whether a click at (x, y) in reader coordinates should activate a HUD control
// or pass through to the underlying page tap zone.
function controlReady(state, x, y) {
  if (!state || !state.shown) return false
  if (state.armed) return true
  if (state.rule === "dwell-aim" && state.showPos && typeof x === "number" && typeof y === "number") {
    return dist({ x: x, y: y }, state.showPos) >= ARM_PX
  }
  return false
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
//   "open"        reader opened: starts hidden so the page is uncovered
//   "close"       reader closed: hidden
//   "show"        explicit reveal (right-click, note, feedback command): armed at once
//   "hide"        explicit hide (unless pinned)
//   "toggle"      i key: flips shown (armed at once when shown)
//   "idle"        idle timer fired: hides unless event.pinned
//   "tap"         page tap landed: cancels pending dwell and dismisses the HUD
//   "cancelDwell" pointer exited window, pressed, or go-to opened: cancels pending dwell only
//   "pointer"     { x, y, height, movedPx, edgePx? }: pointer moved while not dragging
//   "dwell"       edge dwell timer fired: reveals HUD (armed in "dwell", unarmed in "dwell-aim")
//   "arm"         marks controls armed once the user aimed/stopped onto a control
//   "disarm"      pointer left a control in "stop-on-control"
//   "mode"        { mode }: "edges" | "anywhere"
//   "rule"        { rule }: "passthrough" | "dwell" | "dwell-aim" | "stop-on-control"
//   "idleMs"      { ms }: idle timeout in ms
//   "dwellMs"     { ms }: edge dwell timeout in ms
//   "armMs"       { ms }: stop-on-control arm timeout in ms
function reduce(state, event) {
  var pos
  switch (event.type) {
    case "open":
    case "close":
    case "tap":
      return state.shown || state.dwellPending || state.armed ? copy(state, hiddenChanges()) : state
    case "cancelDwell":
      return state.dwellPending ? copy(state, { dwellPending: false, pendingPos: null }) : state
    case "show":
      if (state.shown && state.armed && !state.dwellPending && state.showPos === null) return state
      return copy(state, { shown: true, armed: true, showPos: null, dwellPending: false, pendingPos: null })
    case "hide":
    case "idle":
      return event.pinned || !state.shown ? state : copy(state, hiddenChanges())
    case "toggle":
      return state.shown
        ? copy(state, hiddenChanges())
        : copy(state, { shown: true, armed: true, showPos: null, dwellPending: false, pendingPos: null })
    case "dwell":
      if (!state.dwellPending || state.shown) return state
      return copy(state, {
        shown: true,
        armed: state.rule === "dwell",
        showPos: state.pendingPos,
        dwellPending: false,
        pendingPos: null
      })
    case "arm":
      return !state.shown || state.armed ? state : copy(state, { armed: true })
    case "disarm":
      if (!state.shown || !state.armed || state.rule !== "stop-on-control" || state.showPos === null) return state
      return copy(state, { armed: false })
    case "pointer":
      pos = typeof event.x === "number" && typeof event.y === "number" ? { x: event.x, y: event.y } : null
      if (state.shown) {
        if (!state.armed && state.rule === "dwell-aim" && state.showPos && pos && dist(pos, state.showPos) >= ARM_PX) {
          return copy(state, { armed: true })
        }
        if (state.armed && state.rule === "stop-on-control" && state.showPos !== null && (event.movedPx || 0) >= ARM_PX) {
          return copy(state, { armed: false })
        }
        return state
      }
      if (state.mode === "anywhere") {
        if ((event.movedPx || 0) >= MOVE_PX) {
          return copy(state, {
            shown: true,
            armed: state.rule !== "stop-on-control",
            showPos: pos,
            dwellPending: false,
            pendingPos: null
          })
        }
        return state
      }
      if (edgeHit(event.y, event.height, event.edgePx) !== null) {
        if (state.rule === "passthrough" || state.rule === "stop-on-control") {
          return copy(state, {
            shown: true,
            armed: state.rule === "passthrough",
            showPos: pos,
            dwellPending: false,
            pendingPos: null
          })
        }
        if (state.dwellPending && state.pendingPos && pos && dist(pos, state.pendingPos) < ARM_PX) {
          return state
        }
        return copy(state, { dwellPending: true, pendingPos: pos })
      }
      return state.dwellPending ? copy(state, { dwellPending: false, pendingPos: null }) : state
    case "mode":
      return MODES.indexOf(event.mode) !== -1 && event.mode !== state.mode ? copy(state, { mode: event.mode, dwellPending: false, pendingPos: null }) : state
    case "rule":
      if (RULES.indexOf(event.rule) === -1 || event.rule === state.rule) return state
      return copy(state, {
        rule: event.rule,
        armed: state.shown && (event.rule === "passthrough" || event.rule === "dwell") ? true : state.armed,
        dwellPending: false,
        pendingPos: null
      })
    case "idleMs":
      return typeof event.ms === "number" && event.ms > 0 && event.ms !== state.idleMs ? copy(state, { idleMs: event.ms }) : state
    case "dwellMs":
      return typeof event.ms === "number" && event.ms > 0 && event.ms !== state.dwellMs ? copy(state, { dwellMs: event.ms }) : state
    case "armMs":
      return typeof event.ms === "number" && event.ms > 0 && event.ms !== state.armMs ? copy(state, { armMs: event.ms }) : state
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
    ARM_PX: ARM_PX,
    IDLE_MS: IDLE_MS,
    DWELL_MS: DWELL_MS,
    ARM_MS: ARM_MS,
    MODES: MODES,
    RULES: RULES,
    SHOW_COMMANDS: SHOW_COMMANDS,
    initial: initial,
    edgeHit: edgeHit,
    isPinned: isPinned,
    controlReady: controlReady,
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
