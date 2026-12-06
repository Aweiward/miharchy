//@ pragma Env QS_NO_RELOAD_POPUP=1
import QtQuick
import Quickshell
import MiharchyBench

// The reader's page surface in a window, with QML chrome and input around it, and the arena's measurement driver.
// The driver reads the surface only through the bench contract (pageShown, blankInView, stats) at each afterAnimating.
// Env: SG_PREFIX (the dir that holds MiharchyNative/), SG_URL, SG_SECRET, SG_CHAPTER, SG_PAGES, SG_MODE
// (ltr|rtl|vertical|webtoon|slices), SG_SCENARIO (paged|strip|show|shots|cold|budget|soak|proof|resize), SG_SETTLE_MS,
// SG_SHOT_PAGES (shots: the pages visited), SG_QUIT_MS.
FloatingWindow {
  id: win
  title: "Miharchy native"
  color: "#141414"
  visible: true
  implicitWidth: 1280
  implicitHeight: 800

  readonly property string mode: Quickshell.env("SG_MODE") || "ltr"
  readonly property bool webtoon: mode === "webtoon" || mode === "slices"
  readonly property int pages: Number(Quickshell.env("SG_PAGES") || 200)
  readonly property int chapter: Number(Quickshell.env("SG_CHAPTER") || 0)
  readonly property string scenario: Quickshell.env("SG_SCENARIO") || "paged"
  property var surface: null
  property bool chromeShown: true
  property string absent: ""
  property string pageErr: ""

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
    Keys.onPressed: e => { win.handleKey(e); e.accepted = true; if (win.scenario === "proof") win.log("KEY", { key: e.key, page: win.surface ? win.surface.page : -1, scrollY: win.surface ? win.surface.scrollY : 0 }) }

    // The native surface sits at the bottom of the stack; everything below is ordinary QML above it. The frame clips a
    // holder that the budget check shrinks, narrows or scales up 2x (a zoom's decode size, without a layout API).
    Item {
      id: frame
      anchors.fill: parent
      clip: true
      property real margin: 0
      property real zoom: 1
      property real narrow: 0
      Item {
        id: holder
        x: frame.margin; y: frame.margin
        width: frame.narrow > 0 ? frame.narrow : (frame.width - 2 * frame.margin) * frame.zoom
        height: (frame.height - 2 * frame.margin) * frame.zoom
      }
    }

    // Tap zones, as the reader's: thirds, the middle one toggles the chrome.
    MouseArea {
      anchors.fill: parent
      z: 5
      onClicked: m => {
        if (win.scenario === "proof") win.log("TAP", { x: m.x / width, page: win.surface ? win.surface.page : -1 })
        if (win.webtoon) { if (m.y > 2 * height / 3) win.handleKey({ key: Qt.Key_Space }); else win.chromeShown = !win.chromeShown; return }
        var third = width / 3
        if (m.x < third) win.handleKey({ key: win.mode === "rtl" ? Qt.Key_Space : Qt.Key_B })
        else if (m.x > 2 * third) win.handleKey({ key: win.mode === "rtl" ? Qt.Key_B : Qt.Key_Space })
        else win.chromeShown = !win.chromeShown
      }
      onWheel: w => {
        if (win.scenario === "proof") win.log("WHEEL", { dy: w.angleDelta.y, page: win.surface ? win.surface.page : -1 })
        if (win.surface) { if (win.webtoon) win.surface.scrollBy(-w.angleDelta.y); else if (w.angleDelta.y < 0) win.surface.next(); else win.surface.prev() }
      }
    }

    Text {
      z: 8
      visible: win.pageErr !== ""
      anchors.centerIn: parent
      color: "#ff8080"; font.pixelSize: 22
      text: "page " + (win.surface ? win.surface.page + 1 : 0) + " failed: " + win.pageErr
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
        text: win.surface ? win.mode + "   page " + (win.surface.page + 1) + " / " + win.surface.pageCount : "native surface off: " + win.absent
      }
    }
  }

  // ---- driver ----
  property double openAt: 0
  property var pending: ({})
  property int waitPage: -1          // the turn's page, looked for at each afterAnimating
  property bool firstWait: false
  property var onFirst: null
  property var firstShown: null

  Connections {
    target: win.surface ? holder.Window.window : null
    function onAfterAnimating() { win.frameTick() }
  }
  function frameTick() {
    var t = Clock.now()
    if (firstWait && (webtoon ? surface.blankInView() === 0 : surface.pageShown(surface.page))) {
      firstWait = false
      firstShown = { shown: t - openAt }
      log("FIRST_SHOWN", firstShown)
      if (onFirst) { var f = onFirst; onFirst = null; f() }
    }
    if (waitPage >= 0 && surface.pageShown(waitPage)) { pending[waitPage].shown = t; waitPage = -1 }
  }

  function later(ms, fn) {
    var t = Qt.createQmlObject("import QtQuick; Timer {}", win)
    t.interval = Math.max(1, ms)
    t.triggered.connect(function() { t.destroy(); fn() })
    t.start()
  }
  Timer { interval: Number(Quickshell.env("SG_QUIT_MS") || 150000); running: true; onTriggered: Qt.quit() }
  function mark(name) { console.log("SG PHASE " + name + " " + Date.now()) }

  function stats(xs) {
    var s = xs.slice().sort(function(a, b) { return a - b })
    var q = function(p) { return s.length ? s[Math.min(s.length - 1, Math.floor(p * s.length))] : null }
    return { n: s.length, p50: q(0.5), p90: q(0.9), p99: q(0.99), max: s.length ? s[s.length - 1] : null }
  }

  // One turn: the key now, then the next step after gapMs. A page the key never shows (the key moved on first) counts as
  // skipped. The next turn's timer exists before the key does: the driver's own work stays out of key -> shown.
  // The key is a plain number (32 is Space), as a real key event carries it: the handler's first Qt.Key_* lookup, about
  // 0.8 ms once per process, stays inside key -> shown, where a user's first key pays it.
  function turn(key, page, gapMs, next) {
    var t = Qt.createQmlObject("import QtQuick; Timer {}", win)
    t.interval = gapMs
    t.triggered.connect(function() { t.destroy(); next() })
    pending[page] = { key: Clock.now() }
    waitPage = page
    handleKey({ key: key, text: " ", modifiers: 0 })
    pending[page].back = Clock.now()
    t.start()
  }
  function seq(steps, done) { var i = 0; var go = function() { if (i < steps.length) steps[i++](go); else done() }; go() }
  function times(list, field) {
    var xs = []
    for (var k = 0; k < list.length; k++) { var r = pending[list[k]]; if (r && r[field] !== undefined) xs.push(r[field] - r.key) }
    return xs
  }

  function runPaged() {
    var rec = { paced: [], burst: [], sweep: [] }
    var steps = []
    var add = function(from, to, gapMs, phase) {
      steps.push(function(next) { mark(phase); next() })
      for (var p = from; p <= to; p++) (function(p) { steps.push(function(next) { rec[phase].push(p); turn(32, p, gapMs, next) }) })(p)
    }
    steps.push(function(next) { mark("settle"); later(1500, next) })
    add(1, 30, 400, "paced")
    add(31, 50, 50, "burst")
    add(51, pages - 1, 50, "sweep")
    steps.push(function(next) { mark("end"); later(600, next) })
    seq(steps, function() {
      var out = { mode: mode, pages: pages, skipped: {} }
      for (var ph in rec) { out[ph] = stats(times(rec[ph], "shown")); out.skipped[ph] = rec[ph].length - out[ph].n }
      out.raw = times(rec.paced, "shown")
      out.handled = times(rec.paced, "back")
      out.stats = surface.stats()
      log("RESULT", out)
      Qt.quit()
    })
  }

  // The first turn after idle: turns separated by idle gaps of several lengths, key -> handled and key -> shown each.
  function runCold() {
    var gaps = [1500, 1500, 400, 400, 3000, 400, 1500, 50, 50, 50, 1500, 5000, 400, 1500, 1500]
    var steps = [function(next) { mark("settle"); later(1500, next) }]
    for (var i = 0; i < gaps.length; i++) (function(i) { steps.push(function(next) { turn(32, i + 1, gaps[i], next) }) })(i)
    seq(steps, function() {
      var rows = []
      for (var i = 0; i < gaps.length; i++) { var r = pending[i + 1]; rows.push({ page: i + 1, idleBefore: i ? gaps[i - 1] : 1500, handled: r.back - r.key, shown: r.shown !== undefined ? r.shown - r.key : null }) }
      log("COLD", rows)
      Qt.quit()
    })
  }

  // Decode counts against pages visited and held: idle stays flat; a resize, a narrow item and a 2x item decode once more.
  function runBudget() {
    var visited = {}
    surface.pageChanged.connect(function() { visited[surface.page] = 1 })
    var report = function(label) { var s = surface.stats(); s.visited = Object.keys(visited).length + 1; s.page = surface.page; log("BUDGET " + label, s) }
    var turns = function(n) { var a = []; for (var k = 0; k < n; k++) a.push(function(next) { handleKey({ key: Qt.Key_Space }); later(400, next) }); return a }
    var idle = function(label) { return [function(next) { report(label + " before-idle"); later(10000, next) }, function(next) { report(label + " after-idle"); next() }] }
    var set = function(label, fn) { return [function(next) { fn(); later(3000, next) }, function(next) { report(label + " settled"); next() }] }
    var steps = [function(next) { mark("settle"); later(1500, next) }]
    steps = steps.concat(turns(10), idle("full"))
    steps = steps.concat(set("small", function() { frame.margin = 400 }), idle("small"))
    steps = steps.concat(set("back", function() { frame.margin = 0 }), idle("back"))
    steps = steps.concat(set("narrow", function() { frame.narrow = 360 }), turns(10), idle("narrow"))
    steps = steps.concat(set("zoom2", function() { frame.narrow = 0; frame.zoom = 2 }), turns(10), idle("zoom2"))
    seq(steps, function() { mark("end"); Qt.quit() })
  }

  // 50 open/close cycles, then 1,000 turns back and forth: memory and decodes over time.
  function runSoak() {
    var steps = [function(next) { mark("cycles"); next() }]
    for (var c = 0; c < 50; c++) steps.push(function(next) {
      surface.open(chapter, pages, webtoon, 0)
      later(500, function() { handleKey({ key: Qt.Key_Space }); later(100, function() { handleKey({ key: Qt.Key_Space }); later(100, function() { surface.close(); later(100, next) }) }) })
    })
    steps.push(function(next) { log("SOAK after-cycles", surface.stats()); surface.open(chapter, pages, webtoon, 0); mark("turns"); later(1500, next) })
    var dir = 1
    for (var k = 0; k < 1000; k++) (function(k) { steps.push(function(next) {
      if (surface.page >= pages - 1) dir = -1; else if (surface.page <= 0) dir = 1
      handleKey({ key: dir > 0 ? Qt.Key_Space : Qt.Key_B })
      if (k % 100 === 99) log("SOAK turns " + (k + 1), surface.stats())
      later(50, next)
    }) })(k)
    seq(steps, function() { mark("end"); later(2000, function() { log("SOAK end", surface.stats()); Qt.quit() }) })
  }

  function runStrip() {
    mark("settle")
    later(1500, function() {
      var SPEED = 2500, SECONDS = 10
      var to = Math.min(surface.contentHeight - surface.height, surface.scrollY + SPEED * SECONDS)
      var anim = Qt.createQmlObject("import QtQuick; NumberAnimation { property: 'scrollY' }", win)
      anim.target = surface; anim.from = surface.scrollY; anim.to = to; anim.duration = (to - surface.scrollY) / SPEED * 1000
      var samples = [], blank = 0, page0 = surface.page, s0 = surface.stats()
      var sampler = Qt.createQmlObject("import QtQuick; Timer { interval: 100; repeat: true }", win)
      sampler.triggered.connect(function() { var b = surface.blankInView(); samples.push(b); if (b > 0) blank++ })
      anim.finished.connect(function() {
        sampler.stop()
        mark("end")
        log("RESULT", { mode: mode, px: to - anim.from, ms: anim.duration, contentHeight: surface.contentHeight, blankSamples: blank, samples: samples.length,
                        pagesCrossed: surface.page - page0, fromPage: page0, toPage: surface.page, statsBefore: s0, stats: surface.stats(), first: firstShown })
        later(300, Qt.quit)
      })
      mark("scroll")
      sampler.start(); anim.start()
    })
  }

  // shots: one page per 4 s; at SHOTNOW the runner takes a grim shot. Logs what the contract says of each page.
  function runShots() {
    var list = (Quickshell.env("SG_SHOT_PAGES") || "0,1,2,3").split(",").map(Number)
    var steps = []
    for (var k = 0; k < list.length; k++) (function(p) { steps.push(function(next) {
      surface.goTo(p)
      later(1500, function() { log("SHOT", { page: p, shown: surface.pageShown(p), blank: surface.blankInView(), error: surface.pageError(p), stats: surface.stats() }); console.log("SHOTNOW " + p); later(2500, next) })
    }) })(list[k])
    later(1000, function() { seq(steps, function() { later(500, Qt.quit) }) })
  }

  function begin() {
    log("ENV", { win: [win.width, win.height], dpr: win.screen ? win.screen.devicePixelRatio : null, surface: [surface.width, surface.height] })
    mark("open")
    openAt = Clock.now()
    firstWait = true
    surface.open(chapter, pages, webtoon, 0)
  }

  Component.onCompleted: {
    var prefix = Quickshell.env("SG_PREFIX")
    var mod = 'import QtQuick\nimport "file://' + prefix + '/MiharchyNative"\n'
    // The module records the Qt it was built against; QRhi has no compatibility promise, so another Qt means QML pages.
    try {
      var info = Qt.createQmlObject(mod + 'NativeInfo {}', win, "nativeInfo")
      if (info.builtQt !== info.runtimeQt) { absent = "built for Qt " + info.builtQt + ", running " + info.runtimeQt; log("NATIVE_FALLBACK", absent); return }
      surface = Qt.createQmlObject(mod + 'PageSurface { anchors.fill: parent; stripWidth: Math.round(width * 0.6) }', holder, "native")
    } catch (e) {
      absent = String(e)
      log("NATIVE_ABSENT", absent)
      return
    }
    surface.setCore(Quickshell.env("SG_URL"), Quickshell.env("SG_SECRET"))
    surface.pageFailed.connect(function(page, reason) { log("PAGE_FAILED", { page: page, reason: reason }); if (page === surface.page) pageErr = reason })
    surface.pageChanged.connect(function() { pageErr = surface.pageError(surface.page) })
    // The open waits for the window's first configure, which moves the DPR from 2 to 1.25, as the bench's settle does.
    later(Number(Quickshell.env("SG_SETTLE_MS") || 2500), function() {
      begin()
      if (scenario === "resize") {
        later(2000, function() { log("RESIZE before", surface.stats()); frame.margin = 400 })
        later(4000, function() { log("RESIZE small", surface.stats()); frame.margin = 0 })
        later(6500, function() { log("RESIZE back", surface.stats()); Qt.quit() })
        return
      }
      if (scenario === "show") {
        later(2500, function() { if (webtoon) surface.scrollBy(3300); else { handleKey({ key: Qt.Key_Space }); handleKey({ key: Qt.Key_Space }) } })
        later(Number(Quickshell.env("SG_SHOW_MS") || 13000), Qt.quit)
        return
      }
      if (scenario === "proof") { later(Number(Quickshell.env("SG_SHOW_MS") || 40000), Qt.quit); return }
      if (scenario === "shots") { runShots(); return }
      if (scenario === "soak") { runSoak(); return }
      onFirst = function() {
        if (scenario === "strip") runStrip(); else if (scenario === "cold") runCold(); else if (scenario === "budget") runBudget(); else runPaged()
      }
    })
  }
}
