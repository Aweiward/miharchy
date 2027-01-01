// Shared by every take (record.sh puts this in front of it). A take is real input to the real app, in beats of the
// music: at(beat, fn) runs fn, glide(beat, beats, target) moves the pointer, and the recorder steps the app's clock.
var BEAT = 60 / 102
var rec = Qt.createQmlObject("import MiharchyRecorder; Recorder {}", root)
// A pointer to see: the offscreen platform has none. It stays where the mouse events go.
var pointer = Qt.createQmlObject('import QtQuick; import QtQuick.Shapes; Item { z: 9999; visible: false; Shape { scale: 1.15; transformOrigin: Item.TopLeft; preferredRendererType: Shape.CurveRenderer; ShapePath { strokeWidth: 1.4; strokeColor: "#111216"; fillColor: "#ffffff"; joinStyle: ShapePath.RoundJoin; PathSvg { path: "M1 1 L1 17.5 L5.2 13.6 L8 20 L10.9 18.7 L8.2 12.6 L13.8 12.3 Z" } } } }', keyRoot)
var cues = [], glides = [], pos = { x: 0, y: 0 }

function at(beat, fn) { cues.push({ t: beat * BEAT, fn: fn }) }
// The middle of an item (or its point at fractions fx, fy) in window coordinates.
function spot(item, fx, fy) { return item.mapToItem(keyRoot, item.width * (fx === undefined ? 0.5 : fx), item.height * (fy === undefined ? 0.5 : fy)) }
var held = false
function put(x, y) { pos = { x: x, y: y }; pointer.x = x; pointer.y = y; if (held) vMouse.mouseMove(keyRoot, x, y, -1, Qt.LeftButton, Qt.NoModifier); else hover(keyRoot, x, y) }
function hold(on) { held = on; if (on) vMouse.mousePress(keyRoot, pos.x, pos.y, Qt.LeftButton, Qt.NoModifier, -1); else vMouse.mouseRelease(keyRoot, pos.x, pos.y, Qt.LeftButton, Qt.NoModifier, -1) }
// target: a function that gives the point, asked when the glide starts.
function glide(beat, beats, target) { at(beat, function() { glides = [{ t0: rec.frame / 60, d: beats * BEAT, from: pos, to: target() }] }) }
function clickAt(beat) { at(beat, function() { pointer.scale = 0.82; click(keyRoot, pos.x, pos.y) }); at(beat + 0.25, function() { pointer.scale = 1 }) }
function type(beat, beats, text) { for (let i = 0; i < text.length; i++) at(beat + beats * i / text.length, function() { vMouse.keyClickChar(text[i], Qt.NoModifier, -1) }) }

function tick() {
  if (!root.v.rolling || rec.paused) return
  var t = rec.frame / 60
  cues = cues.filter(function(c) {
    if (c.t > t + 0.001) return true
    try { c.fn() } catch (e) { log("step-error", [c.t / BEAT, String(e)]) }
    return false
  })
  glides = glides.filter(function(g) {
    var k = Math.min(1, (t - g.t0) / g.d), e = k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2
    put(g.from.x + (g.to.x - g.from.x) * e, g.from.y + (g.to.y - g.from.y) * e)
    return k < 1
  })
  if (t >= root.v.beats * BEAT) { root.v.rolling = false; rec.stop(); log("take", [rec.frame, t]); Qt.quit() }
}
rec.stepped.connect(tick)

// The tall window of the vertical cut: the app's own narrow layout, as a tiled window gets.
var tall = window.width < 700

// Every item under `from` that passes the test, drawn or not yet in view.
function all(from, test, out) {
  out = out || []
  var kids = from.children || []
  for (var i = 0; i < kids.length; i++) if (kids[i].visible) { if (test(kids[i])) out.push(kids[i]); all(kids[i], test, out) }
  return out
}
function steady() { return all(keyRoot, function(i) { return i.status === Image.Loading && i.source !== undefined }).length === 0 }
// Runs fn once ready() has held for half a second with every image loaded.
function when(ready, fn) {
  var quiet = 0, t0 = Date.now(), timer = Qt.createQmlObject("import QtQuick; Timer { interval: 80; repeat: true; running: true }", root)
  timer.triggered.connect(function() {
    var ok = false
    try { ok = ready() && steady() } catch (e) { log("step-error", ["when", String(e)]) }
    quiet = ok ? quiet + 1 : 0
    if (quiet < 6 && Date.now() - t0 < 20000) return
    if (quiet < 6) log("step-error", ["never ready", root.view, root.overlay.scope])
    timer.destroy()
    try { fn() } catch (e) { log("step-error", ["when", String(e)]) }
  })
}
function roll(beats, showPointer) { root.v.beats = beats; pointer.visible = !!showPointer; rec.start(Quickshell.env("TAKE_OUT")); root.v.rolling = true }

function pane() { return !root.paneShown || (root.paneDetail !== null && root.paneDetail.open && root.paneDetail.manga !== null) }
function library() { return root.connection.state === "ok" && root.view === "library" && libraryView.manga.length >= 16 && libraryView.upNextCards.length > 0 && root.paneReady && pane() }
function manga(title) { return libraryView.manga.find(function(m) { return m.title === title }) }
function cover(title) { return find(libraryView, function(i) { return i.modelData && i.modelData.title === title && i.current !== undefined }) }
function read(title, number, page) {
  Session.send(root.config, { route: "chapter.list", body: { mangaIds: [manga(title).id] } }, function(reply) {
    var c = reply.data.chapters.find(function(c) { return Math.round(c.chapterNumber) === number })
    root.openOn({ mangaId: manga(title).id, chapterId: c.id }, false)
    if (page) when(pages, function() { reader.go({ type: "goto", page: page }) })
  })
}
function pages() { return reader.open && reader.reader.state === "ok" }
// Puts the grid's cursor on a cover, so every take starts from the same one.
function start(title) { libraryView.library = Object.assign({}, libraryView.library, { cursor: libraryView.manga.findIndex(function(m) { return m.title === title }), upNext: -1 }) }
function button(from, command) { return find(from, function(i) { return i.command === command && i.width > 0 }) }
function strip() { return all(reader, function(c) { return c.cacheBuffer !== undefined && c.contentY !== undefined && c.contentHeight > 0 })[0] }
