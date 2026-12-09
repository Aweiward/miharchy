  // BENCH_MODE: ltr | rtl | vertical. Open the 200-page chapter, then turns paced like a fast reader,
  // a burst like a held key, and a sweep to the last page (the RSS phase).
  // -plain: Crop borders and Auto levels off, so nothing scans: the control for the scan's cost.
  var mode = (Quickshell.env("BENCH_MODE") || "ltr").replace(/-plain$/, ""), plain = /-plain$/.test(Quickshell.env("BENCH_MODE") || "")
  // A turn is shown at the first frame its page is Ready and in view. Image.Ready is GUI-thread state: the
  // texture goes up on the render thread after it, so every frame runs (update()) until 3 frames after the
  // page shows, and the turn's longest frame interval goes in jank.
  var turn = function(n, gap, out, jank) {
    return function(next) {
      var t = B.now(), frames = [], shownAt = -1
      console.log("GCTURN start " + n + " " + out.length)
      key(" ")
      B.until(function() {
        var now = B.now()
        frames.push(now)
        keyRoot.Window.window.update()
        if (shownAt < 0 && B.pageShown(n)) shownAt = now
        return shownAt >= 0 && frames.length - frames.indexOf(shownAt) > 3
      }, 15000, function(at) {
        console.log("GCTURN end " + n + " " + out.length)
        out.push(at === null || shownAt < 0 ? -1 : shownAt - t)
        jank.push(Math.max.apply(null, B.intervals(frames).concat([0])))
        B.later(gap, next)
      })
    }
  }
  var phase = function(name) { return function(next) { B.result("phase", { name: name, at: Date.now() }); next() } }
  return [[0, function() {
    B.hook()
    B.settle(function() {
      if (plain) {
        var st = root.settingsState
        root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { cropBordersPaged: false, autoLevels: false }) })
      }
      B.open(mode, function(openMs) {
        B.result("open", { mode: mode, ms: openMs, surface: B.surface() ? 1 : 0 })
        var paced = [], burst = [], sweep = [], jank = { paced: [], burst: [], sweep: [] }, steps = [phase("settle"), function(next) { B.later(1500, next) }, phase("paced")]
        for (var p = 1; p <= 30; p++) steps.push(turn(p, 400, paced, jank.paced))
        steps.push(phase("burst"))
        for (p = 31; p <= 50; p++) steps.push(turn(p, 50, burst, jank.burst))
        steps.push(phase("sweep"))
        for (p = 51; p < B.ids[mode].pages; p++) steps.push(turn(p, 120, sweep, jank.sweep))
        steps.push(phase("end"))
        B.series(steps, function() {
          var slow = function(xs) { return xs.filter(function(x) { return x < 0 || x > 16 }).length }
          var janky = function(xs) { return xs.filter(function(x) { return x >= 10 }).length }
          B.result("turns", { mode: mode, paced: B.stats(paced), pacedSlow: slow(paced), burst: B.stats(burst), burstSlow: slow(burst), sweep: B.stats(sweep), sweepSlow: slow(sweep), failed: paced.concat(burst, sweep).filter(function(x) { return x < 0 }).length,
            jank: { paced: B.stats(jank.paced), pacedJanky: janky(jank.paced), burst: B.stats(jank.burst), burstJanky: janky(jank.burst), sweep: B.stats(jank.sweep), sweepJanky: janky(jank.sweep) }, raw: { paced: paced, burst: burst, jankPaced: jank.paced },
            // The native page surface (BENCH_NATIVE) still drew at the end: its decodes and fetches since open.
            surface: B.surface() ? 1 : 0, native: B.surface() ? B.surface().stats() : null })
          // After the timing: every page's scan decision, to diff one scan path against another.
          var r3 = function(b) { return b ? [b.x, b.y, b.width, b.height].map(function(v) { return Math.round(v * 1000) / 1000 }) : null }
          var boxes = {}
          for (var u in reader.scans) {
            var m = /\/api\/page\/\d+\/(\d+)/.exec(u), sc = reader.scans[u]
            if (m && !sc.failed) boxes[m[1]] = { page: r3(sc.page), levels: sc.levels && sc.levels.page ? [sc.levels.page.black, sc.levels.page.white] : null }
          }
          B.result("scans", boxes)
          B.later(500, done)
        })
      })
    })
  }]]
