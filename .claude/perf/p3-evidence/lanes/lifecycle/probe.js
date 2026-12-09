  // DRAFT for .claude/skills/bench-miharchy/steps/memprobe.js (not run). Bench-only: no product code changes.
  // Where the reader-time RSS and VRAM live. The chapter opens from the library and 20 pages turn; then each rung frees
  // one more thing under the reader, runs gc(), and holds 12 s idle (past jemalloc's 10 s dirty decay), each its own
  // phase, so collect.py's rss.phases gives each rung's median and max. The rungs break bindings on purpose: the window
  // is never used again after them. BENCH_PROFILE=1 also writes the window's smaps at the end of each rung.
  var mode = Quickshell.env("BENCH_MODE") || "ltr"
  var prof = Quickshell.env("BENCH_PROFILE") === "1"
  var phase = function(name) { return function(next) { B.result("phase", { name: name, at: Date.now() }); next() } }
  var hold = function(name) {
    return function(next) {
      gc()
      B.later(12000, function() {
        if (prof) Quickshell.execDetached(["sh", "-c", "cat /proc/$1/smaps > \"$2\"", "sh", String(Quickshell.processId), Quickshell.env("BENCH_PROFILE_DIR") + "/smaps-" + name])
        B.later(prof ? 1000 : 0, next)
      })
    }
  }
  var rung = function(name, act) { return [function(next) { act(); next() }, phase(name), hold(name)] }
  var turn = function(n) { return function(next) { key(" "); B.until(function() { return B.pageShown(n) }, 15000, function() { B.later(120, next) }) } }
  return [[0, function() {
    B.hook()
    B.settle(function() {
      // Collected now: B.all skips invisible items, and p2 hides the library.
      var g = B.libraryGrid(), rows = g.model
      var covers = B.all(g, function(i) { return i.url !== undefined && i.status !== undefined })
      B.open(mode, function() {
        var steps = []
        for (var p = 1; p <= 20; p++) steps.push(turn(p))
        steps = steps.concat([phase("p0-reading"), hold("p0-reading")],
          // p1 (design C): every cover image lets go of its pixmap; the delegates stay.
          rung("p1-nocovers", function() { covers.forEach(function(c) { c.url = "" }) }),
          // p2: the library leaves the scene graph; its delegates stay.
          rung("p2-hidden", function() { libraryView.visible = false }),
          // p3: no delegates: every cell, Cover and ServerImage goes.
          rung("p3-nocells", function() { g.model = [] }),
          // p4 (design B, with p1-p3): the RowModel's rows go too, through its own path (RowModel.qml).
          rung("p4-norows", function() { rows.items = [] }),
          // p5: the library data itself, which root.connection holds for every view.
          rung("p5-nodata", function() { root.connection = Model.initial() }),
          // p6: the scene graph's cached resources (glyph caches, unused textures, maybe the atlas): VRAM.
          rung("p6-release", function() { keyRoot.Window.window.releaseResources() }),
          [phase("end")])
        B.series(steps, function() {
          B.result("memprobe", { mode: mode, pageShown: B.pageShown(20), surface: B.surface() ? 1 : 0 })
          B.later(500, done)
        })
      })
    })
  }]]
