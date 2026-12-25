  // bench-miharchy prelude: in-window timing on the GUI thread. A frame is one afterAnimating,
  // which Qt emits on the GUI thread before it syncs that frame to the render thread, so a frame
  // whose test passes carries the change. Presentation adds up to one refresh on top.
  var B = { frames: [], waiters: [], ids: JSON.parse(Quickshell.env("BENCH_IDS") || "{}"), t0: Number(Quickshell.env("BENCH_T0") || 0), hooked: false }
  // Durations read CLOCK_MONOTONIC with microsecond digits (clock/, a C++ module), the same clock for every reader path.
  // Phase marks stay on Date.now(): collect.py lines them up with rss.tsv. t0m is the launch on the monotonic clock.
  B.now = function() { return Clock.now() }
  B.t0m = B.now() - (Date.now() - B.t0)
  B.hook = function() {
    if (B.hooked) return
    B.hooked = true
    keyRoot.Window.window.afterAnimating.connect(function() {
      var t = B.now()
      if (B.recording) B.frames.push(t)
      var w = B.waiters
      B.waiters = []
      w.forEach(function(x) {
        if (x.test()) x.cb(t)
        else if (t > x.deadline) x.cb(null)
        else B.waiters.push(x)
      })
    })
  }
  // Waiters run at frames; a still window draws none, so the deadline asks for a frame of its own.
  B.until = function(test, ms, cb) {
    B.waiters.push({ test: test, deadline: B.now() + ms, cb: cb })
    keyRoot.Window.window.update()
    B.later(ms + 1, function() { keyRoot.Window.window.update() })
  }
  B.later = function(ms, fn) {
    var t = Qt.createQmlObject("import QtQuick; Timer {}", root)
    t.interval = Math.max(1, ms)
    t.triggered.connect(function() { t.destroy(); fn() })
    t.start()
  }
  B.series = function(list, done) {
    var i = 0
    var next = function() { if (i >= list.length) return done(); var f = list[i++]; f(next) }
    next()
  }
  B.all = function(from, test, out) {
    out = out || []
    var kids = from.children || []
    for (var i = 0; i < kids.length; i++) {
      if (!kids[i].visible) continue
      if (test(kids[i])) out.push(kids[i])
      B.all(kids[i], test, out)
    }
    return out
  }
  B.inView = function(item, view) {
    var p = item.mapToItem(view, 0, 0)
    return p.x < view.width && p.x + item.width > 0 && p.y < view.height && p.y + item.height > 0 && item.width > 0 && item.height > 0
  }
  // An incognito read's page address ends in /private.
  B.pageOf = function(item) { var m = /\/api\/page\/(\d+)\/(\d+)(\/private)?$/.exec(String(item.url || "")); return m ? Number(m[2]) : -1 }
  B.pageImages = function() { return B.all(reader, function(i) { return i.url !== undefined && i.status !== undefined && B.pageOf(i) >= 0 && B.inView(i, reader) }) }
  // The native page surface (ReaderView.pageSurface) while it draws: it answers for its pages, asked at the same
  // afterAnimating; else the page Images.
  B.surface = function() { return B.all(reader, function(i) { return i.objectName === "pageSurface" })[0] || null }
  B.pageShown = function(n) { var s = B.surface(); return s ? s.pageShown(n) : B.pageImages().some(function(i) { return B.pageOf(i) === n && i.status === Image.Ready && (i.opacity > 0 || i.shaded === true) }) }
  B.blankPages = function() { var s = B.surface(); return s ? s.blankInView() : B.pageImages().filter(function(i) { return i.status !== Image.Ready }).length }
  B.coverImages = function(grid) { return B.all(grid, function(i) { return i.url !== undefined && i.status !== undefined && B.inView(i, grid) }) }
  B.libraryGrid = function() { return B.all(libraryView, function(i) { return i.cellWidth !== undefined && i.contentY !== undefined })[0] }
  B.strip = function() { return B.all(reader, function(i) { return i.cacheBuffer !== undefined && i.contentY !== undefined })[0] }
  B.stats = function(xs) {
    var s = xs.slice().sort(function(a, b) { return a - b })
    var q = function(p) { return s.length ? s[Math.min(s.length - 1, Math.floor(p * s.length))] : null }
    return { n: s.length, p50: q(0.5), p90: q(0.9), p99: q(0.99), max: s.length ? s[s.length - 1] : null }
  }
  B.intervals = function(frames) { var d = []; for (var i = 1; i < frames.length; i++) d.push(frames[i] - frames[i - 1]); return d }
  B.result = function(name, value) { log("BENCH " + name, value) }
  // BENCH_LOOK=1: every color filter on (grayscale, invert, brighten, an overlay-blend tint), so the run draws through
  // the look's pixel pass; the "look" result says it did.
  B.applyLook = function() {
    if (Quickshell.env("BENCH_LOOK") !== "1") return
    var st = root.settingsState
    root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { grayscale: true, invertColors: true, readerDim: "-20", tintColor: "#ff9800", tintAlpha: "30", tintMode: "overlay" }) })
    B.result("look", { shader: reader.look.shader === true, mode: reader.look.mode, gain: reader.look.gain })
  }
  B.open = function(which, cb) {
    var target = B.ids[which]
    var t = B.now()
    root.openOn({ mangaId: target.manga, chapterId: target.chapter }, false)
    B.until(function() { return reader.open && B.pageShown(0) }, 30000, function(at) { cb(at === null ? null : at - t) })
  }
  // The library shown with every cover in view, then a second idle: what a user sees before opening a chapter.
  B.settle = function(cb) {
    B.until(function() { return !!root.config && root.view === "library" && libraryView.manga && libraryView.manga.length > 0 }, 30000, function() {
      var grid = B.libraryGrid()
      B.until(function() { var c = B.coverImages(grid); return c.length > 0 && c.every(function(i) { return i.status === Image.Ready }) }, 60000, function() { B.later(1000 + Number(Quickshell.env("BENCH_SETTLE_MS") || 0), cb) })
    })
  }
