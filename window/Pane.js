.pragma library

// The Library's pane (GLOSSARY.md): the manga under the Library cursor,
// shown beside the grid. These are its rules, pure so tests/pane.test.js
// pins them; Main.qml holds the state and wires it to the layout.

var DOCKED_FROM = 1000
var DRAWER_FROM = 700
var MIN_WIDTH = 320
var MAX_WIDTH = 640
var DEFAULT_WIDTH = 440
// Below this window width the default pane is narrower, so the grid keeps
// room for columns.
var NARROW_FROM = 1200
var NARROW_WIDTH = 380

// Global meta, as Prefs.js tables hold them. paneWidth "" means the user
// never dragged the splitter. paneFollowsHover is an experiment's switch
// (not in Settings).
var PREFS = [
  { key: "paneOn", default: "on", options: ["on", "off"] },
  { key: "paneWidth", default: "" },
  { key: "paneFollowsHover", default: "off", options: ["on", "off"] }
]

// "docked": the grid sits beside the pane; "drawer": the same while the
// user has it open; "none": no pane.
function mode(width) {
  if (width >= DOCKED_FROM) return "docked"
  if (width >= DRAWER_FROM) return "drawer"
  return "none"
}

// Where the sort and filter panel opens: "docked" in the pane's column
// while the pane shows there (paneShown, true unless told otherwise),
// else "popup" over the grid.
function panelMode(width, paneShown) {
  return mode(width) === "docked" && paneShown !== false ? "docked" : "popup"
}

function clampWidth(px) {
  var n = Math.round(Number(px))
  if (!isFinite(n)) return DEFAULT_WIDTH
  return Math.max(MIN_WIDTH, Math.min(MAX_WIDTH, n))
}

// A stored paneWidth ("" or text) as a number, or null for none.
function storedWidth(text) {
  var n = parseInt(text, 10)
  return isFinite(n) ? clampWidth(n) : null
}

// The grid keeps at least two columns: cell is Library.cellWidth, fontSize
// the theme's (the grid's margins are two font sizes a side).
function gridMin(cell, fontSize) {
  return cell * 2 + fontSize * 4
}

// The width the pane takes in a window windowWidth wide: the stored one,
// or the default, never leaving the grid less than gridMin (the pane's own
// minimum wins when the window is that small).
function width(stored, windowWidth, min) {
  var want = stored === null || stored === undefined ? (windowWidth < NARROW_FROM ? NARROW_WIDTH : DEFAULT_WIDTH) : clampWidth(stored)
  return Math.max(MIN_WIDTH, Math.min(want, windowWidth - min))
}

function initial() {
  return { on: true, drawerOpen: false, focus: "grid", width: 0 }
}

// Whether the pane shows. windowWidth defaults to the state's own.
function visible(state, windowWidth) {
  var m = mode(windowWidth === undefined ? state.width : windowWidth)
  return m === "docked" ? state.on : m === "drawer" ? state.drawerOpen : false
}

function copy(state, changes) {
  return Object.assign({}, state, changes)
}

// A pane that is not showing cannot hold the focus.
function settle(state) {
  return state.focus === "pane" && !visible(state) ? copy(state, { focus: "grid" }) : state
}

// event.type:
//   "toggle"    i: docked, the pane on or off; drawer, it opens or closes
//   "drawer"    p: the drawer opens or closes (nothing while docked)
//   "on"        { on }: the stored choice arrived
//   "focusPane" Ctrl+Right: refused while the pane is not showing
//   "focusGrid" Esc or Ctrl+Left in the pane
//   "width"     { width }: the window's width changed
// The same state comes back when nothing changes.
function reduce(state, event) {
  var m = mode(state.width)
  switch (event.type) {
    case "toggle":
      if (m === "docked") return settle(copy(state, { on: !state.on }))
      if (m === "drawer") return settle(copy(state, { drawerOpen: !state.drawerOpen }))
      return state
    case "drawer":
      return m === "drawer" ? settle(copy(state, { drawerOpen: !state.drawerOpen })) : state
    case "on":
      return event.on === state.on ? state : settle(copy(state, { on: event.on }))
    case "focusPane":
      return visible(state) && state.focus !== "pane" ? copy(state, { focus: "pane" }) : state
    case "focusGrid":
      return state.focus === "grid" ? state : copy(state, { focus: "grid" })
    case "width":
      return event.width === state.width ? state : settle(copy(state, { width: event.width }))
  }
  return state
}

// The note a refused i or p gives, or "".
function refusal(state, id) {
  var m = mode(state.width)
  if (m === "none") return "The window is too narrow for the pane. It shows from " + DRAWER_FROM + " px."
  if (id === "drawer" && m === "docked") return "The pane is docked. i hides it."
  return ""
}

// The manga the pane shows: the cursor's, or with followsHover the one
// under a resting pointer (hoverId, -1 for none); null for none. manga:
// the shown tab's list.
function target(manga, cursor, hoverId, followsHover) {
  if (followsHover && manga.some(function(m) { return m.id === hoverId })) return hoverId
  return manga[cursor] ? manga[cursor].id : null
}

// The views that host the detail pane: Library (grid screen), Updates, History.
function supportsPane(view, libraryScreen) {
  return view === "updates" || view === "history" || (view === "library" && libraryScreen === "grid")
}

// The manga the pane shows across the views that host it, or null.
function viewTarget(view, libTarget, updatesRows, updatesCursor, historyEntries, historyCursor) {
  if (view === "library") return libTarget
  if (view === "updates") return updatesRows && updatesRows[updatesCursor] ? updatesRows[updatesCursor].mangaId : null
  if (view === "history") return historyEntries && historyEntries[historyCursor] ? historyEntries[historyCursor].mangaId : null
  return null
}

if (typeof module !== "undefined") {
  module.exports = {
    PREFS: PREFS,
    DEFAULT_WIDTH: DEFAULT_WIDTH,
    MIN_WIDTH: MIN_WIDTH,
    MAX_WIDTH: MAX_WIDTH,
    mode: mode,
    panelMode: panelMode,
    clampWidth: clampWidth,
    storedWidth: storedWidth,
    gridMin: gridMin,
    width: width,
    initial: initial,
    visible: visible,
    reduce: reduce,
    refusal: refusal,
    target: target,
    supportsPane: supportsPane,
    viewTarget: viewTarget
  }
}
