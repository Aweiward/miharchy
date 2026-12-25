  // What the network sees of a chapter from a source (fixture lib-<size>net, mocksite.py): ten pages on, ten back, then
  // closed and opened again. Phase marks line up with the site's log (refetch-report.py counts the requests in each).
  // BENCH_MODE=incognito reads it in incognito mode, whose pages leave core's memory with the reader.
  return [[0, function() {
    B.hook()
    var net = B.ids.net, lat = { forward: [], back: [] }
    var phase = function(name) { return function(next) { B.result("phase", { name: name, at: Date.now() }); next() } }
    var turn = function(k, n, out) { return function(next) {
      var t = B.now(); key(k)
      B.until(function() { return B.pageShown(n) }, 15000, function(at) { out.push(at === null ? -1 : at - t); B.later(300, next) })
    } }
    var open = function(n, cb) {
      var t = B.now()
      root.openOn({ mangaId: net.manga, chapterId: net.chapters[0] }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(n) }, 30000, function(at) { cb(at === null ? -1 : at - t) })
    }
    B.settle(function() {
      if (Quickshell.env("BENCH_MODE") === "incognito") {
        var st = root.settingsState
        root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { incognito: true }) })
      }
      var first = 0, again = 0, steps = [phase("open"), function(next) { open(0, function(ms) { first = ms; B.later(500, next) }) }, phase("forward")]
      for (var p = 1; p <= 10; p++) steps.push(turn(" ", p, lat.forward))
      steps.push(phase("back"))
      for (p = 9; p >= 0; p--) steps.push(turn("h", p, lat.back))
      // Long enough for a fill of the chapter to end: 40 pages at 150 ms and more.
      steps.push(phase("idle"), function(next) { B.later(9000, next) }, phase("closed"), function(next) { reader.close(); B.later(1000, next) },
        phase("reopen"), function(next) { open(0, function(ms) { again = ms; B.later(2500, next) }) }, phase("end"))
      B.series(steps, function() {
        B.result("refetch", { incognito: reader.reader.incognito === true, surface: B.surface() ? 1 : 0, open: first, reopen: again, forward: B.stats(lat.forward), back: B.stats(lat.back), raw: lat,
          failed: lat.forward.concat(lat.back, [first, again]).filter(function(x) { return x < 0 }).length })
        B.later(200, done)
      })
    })
  }]]
