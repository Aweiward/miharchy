//@ pragma Env QS_NO_RELOAD_POPUP=1
import QtQuick
import Quickshell
import MiharchyBench

// The reader's page surface in a window, with QML chrome and input around it, and the arena's measurement driver.
// Env: SG_PREFIX (the dir that holds MiharchyNative/), SG_URL, SG_SECRET, SG_CHAPTER, SG_PAGES, SG_MODE (ltr|rtl|vertical|webtoon),
// SG_SCENARIO (paged|strip|show), SG_SETTLE_MS.
FloatingWindow {
  id: win
  title: "Miharchy native"
  color: "#141414"
  visible: true
  implicitWidth: 1280
  implicitHeight: 800

  readonly property string mode: Quickshell.env("SG_MODE") || "ltr"
  readonly property bool webtoon: mode === "webtoon"
  readonly property int pages: Number(Quickshell.env("SG_PAGES") || 200)
  readonly property int chapter: Number(Quickshell.env("SG_CHAPTER") || 0)
  property var surface: null
  property bool chromeShown: true

  function log(label, value) { console.log("SG " + label + " " + JSON.stringify(value)) }

  // Keys stay QML: the same handler a user's key reaches and the driver calls. Space/PageDown next, b/PageUp back; in rtl the
  // arrow toward the left is next; in the strip the keys scroll.
  function handleKey(e) {
    if (!surface) return
    var H = surface.height
    var rtl = mode === "rtl"
    switch (e.key) {
    case Qt.Key_Space: case Qt.Key_PageDown: webtoon ? surface.scrollBy(H * 0.75) : surface.next(); break
    case Qt.Key_PageUp: case Qt.Key_B: webtoon ? surface.scrollBy(-H * 0.75) : surface.prev(); break
    case Qt.Key_Right: case Qt.Key_L: if (!webtoon) (rtl ? surface.prev() : surface.next()); break
    case Qt.Key_Left: case Qt.Key_H: if (!webtoon) (rtl ? surface.next() : surface.prev()); break
    case Qt.Key_Down: case Qt.Key_J: webtoon ? surface.scrollBy(H * 0.25) : surface.next(); break
    case Qt.Key_Up: case Qt.Key_K: webtoon ? surface.scrollBy(-H * 0.25) : surface.prev(); break
    case Qt.Key_Escape: Qt.quit(); break
    }
  }

  Item {
    id: keyRoot
    anchors.fill: parent
    focus: true
    Keys.onPressed: e => { win.handleKey(e); e.accepted = true }

    // The native surface sits at the bottom of the stack; everything below is ordinary QML above it.
    Item { id: holder; anchors.fill: parent }

    // Tap zones, as the reader's: thirds, the middle one toggles the chrome.
    MouseArea {
      anchors.fill: parent
      z: 5
      onClicked: m => {
        if (win.webtoon) { win.chromeShown = !win.chromeShown; return }
        var third = width / 3
        if (m.x < third) win.handleKey({ key: win.mode === "rtl" ? Qt.Key_Space : Qt.Key_B })
        else if (m.x > 2 * third) win.handleKey({ key: win.mode === "rtl" ? Qt.Key_B : Qt.Key_Space })
        else win.chromeShown = !win.chromeShown
      }
      onWheel: w => { if (win.surface) { if (win.webtoon) win.surface.scrollBy(-w.angleDelta.y); else if (w.angleDelta.y < 0) win.surface.next(); else win.surface.prev() } }
    }

    Rectangle {
      id: bar
      z: 10
      visible: win.chromeShown
      anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
      height: 36
      color: "#cc000000"
      Text {
        anchors.verticalCenter: parent.verticalCenter; x: 16
        color: "#f0f0f0"; font.pixelSize: 15
        text: win.surface ? win.mode + "   page " + (win.surface.page + 1) + " / " + win.surface.pageCount : "native module absent"
      }
    }
  }

  // ---- driver ----
  property double openAt: 0
  property var pending: ({})
  property var firstShown: null

  function later(ms, fn) {
    var t = Qt.createQmlObject("import QtQuick; Timer {}", win)
    t.interval = Math.max(1, ms)
    t.triggered.connect(function() { t.destroy(); fn() })
    t.start()
  }
  Timer { interval: 150000; running: true; onTriggered: Qt.quit() }
  function mark(name) { console.log("SG PHASE " + name + " " + Date.now()) }

  function stats(xs) {
    var s = xs.slice().sort(function(a, b) { return a - b })
    var q = function(p) { return s.length ? s[Math.min(s.length - 1, Math.floor(p * s.length))] : null }
    return { n: s.length, p50: q(0.5), p90: q(0.9), p99: q(0.99), max: s.length ? s[s.length - 1] : null }
  }

  // One turn: the key now, then the next after gapMs. A page the key never shows (the key moved on first) counts as skipped.
  function turn(n, gapMs, next) {
    // The next turn's timer exists before the key does: the driver's own work stays out of key -> shown.
    var t = Qt.createQmlObject("import QtQuick; Timer {}", win)
    t.interval = gapMs
    t.triggered.connect(function() { t.destroy(); next() })
    pending[n] = { key: Clock.now() }
    handleKey({ key: Qt.Key_Space, text: " ", modifiers: 0 })
    t.start()
  }

  function runPaged() {
    var rec = { paced: [], burst: [], sweep: [] }
    var steps = []
    var add = function(from, to, gapMs, phase, name) {
      steps.push(function(next) { mark(name); next() })
      for (var p = from; p <= to; p++) (function(p) { steps.push(function(next) { rec[phase].push(p); turn(p, gapMs, next) }) })(p)
    }
    steps.push(function(next) { mark("settle"); later(1500, next) })
    add(1, 30, 400, "paced", "paced")
    add(31, 50, 50, "burst", "burst")
    add(51, pages - 1, 50, "sweep", "sweep")
    steps.push(function(next) { mark("end"); later(600, next) })
    var i = 0
    var go = function() { if (i < steps.length) steps[i++](go); else finish(rec) }
    go()
  }

  function finish(rec) {
    var out = { mode: mode, pages: pages, skipped: {} }
    var times = function(list, field) {
      var xs = []
      for (var k = 0; k < list.length; k++) { var r = pending[list[k]]; if (r && r[field] !== undefined) xs.push(r[field] - r.key) }
      return xs
    }
    for (var ph in rec) { out[ph] = stats(times(rec[ph], "shown")); out[ph + "Presented"] = stats(times(rec[ph], "presented")); out.skipped[ph] = rec[ph].length - out[ph].n }
    out.raw = times(rec.paced, "shown")
    out.stats = surface.stats()
    log("RESULT", out)
    Qt.quit()
  }

  function runStrip() {
    mark("settle")
    later(1500, function() {
      var SPEED = 2500, SECONDS = 10
      var to = Math.min(surface.contentHeight - surface.height, surface.scrollY + SPEED * SECONDS)
      var anim = Qt.createQmlObject("import QtQuick; NumberAnimation { property: 'scrollY' }", win)
      anim.target = surface; anim.from = surface.scrollY; anim.to = to; anim.duration = (to - surface.scrollY) / SPEED * 1000
      var samples = [], blank = 0
      var sampler = Qt.createQmlObject("import QtQuick; Timer { interval: 100; repeat: true }", win)
      sampler.triggered.connect(function() { var b = surface.blank(); samples.push(b); if (b) blank++ })
      anim.finished.connect(function() {
        sampler.stop()
        mark("end")
        log("RESULT", { mode: "webtoon", px: to - anim.from, ms: anim.duration, contentHeight: surface.contentHeight, blankSamples: blank, samples: samples.length, stats: surface.stats(), first: firstShown })
        later(300, Qt.quit)
      })
      mark("scroll")
      sampler.start(); anim.start()
    })
  }

  function begin() {
    log("ENV", { win: [win.width, win.height], dpr: win.screen ? win.screen.devicePixelRatio : null, surface: [surface.width, surface.height] })
    openAt = Clock.now()
    surface.open(chapter, pages, webtoon, 0)
  }

  Component.onCompleted: {
    var prefix = Quickshell.env("SG_PREFIX")
    try {
      surface = Qt.createQmlObject('import QtQuick\nimport "file://' + prefix + '/MiharchyNative"\nPageSurface { id: ps; anchors.fill: parent; stripWidth: Math.round(width * 0.6); budgetMB: ' + Number(Quickshell.env("SG_BUDGET_MB") || 32) + ' }', holder, "native")
    } catch (e) {
      log("NATIVE_ABSENT", String(e))
      return
    }
    surface.setCore(Quickshell.env("SG_URL"), Quickshell.env("SG_SECRET"))
    surface.shown.connect(function(page, t) {
      if (page === 0 && !firstShown) { firstShown = { shown: t - openAt }; log("FIRST_SHOWN", firstShown) }
      if (pending[page]) pending[page].shown = t
    })
    surface.presented.connect(function(page, t) {
      if (page === 0 && firstShown && firstShown.presented === undefined) { firstShown.presented = t - openAt; log("FIRST_PRESENTED", firstShown) }
      if (pending[page]) pending[page].presented = t
    })
    var scenario = Quickshell.env("SG_SCENARIO") || "paged"
    // The open waits for the window's first configure, which moves the DPR from 2 to 1.25, as the bench's settle does.
    later(Number(Quickshell.env("SG_SETTLE_MS") || 2500), function() {
      begin()
      if (scenario === "resize") {
        // the DPR path without touching the shared output: the item shrinks, so the pages' drawn size does, and they decode again
        later(2000, function() { log("RESIZE before", surface.stats()); holder.anchors.margins = 400 })
        later(4000, function() { log("RESIZE small", surface.stats()); holder.anchors.margins = 0 })
        later(6500, function() { log("RESIZE back", surface.stats()); Qt.quit() })
        return
      }
      if (scenario === "show") {
        // two turns, or a scroll over a slab seam, then the screenshot is taken by the runner
        later(2500, function() { if (webtoon) surface.scrollBy(3300); else { handleKey({ key: Qt.Key_Space }); handleKey({ key: Qt.Key_Space }) } })
        later(Number(Quickshell.env("SG_SHOW_MS") || 13000), Qt.quit)
        return
      }
      surface.shown.connect(function first(page) {
        surface.shown.disconnect(first)
        if (scenario === "strip") runStrip(); else runPaged()
      })
    })
  }
}
