  // DRAFT for .claude/skills/bench-miharchy/steps/libreturn.js (not run; this lane builds and runs nothing).
  // BENCH_MODE: ltr | rtl | vertical. The library scrolled and its cursor moved, the 200-page chapter opened from it,
  // every page turned, then Esc: the time from the close key to the library's rows and to every cover in view Ready,
  // as coldstart times them from launch, and whether the library came back as it was left.
  var mode = Quickshell.env("BENCH_MODE") || "ltr"
  var phase = function(name) { return function(next) { B.result("phase", { name: name, at: Date.now() }); next() } }
  var snap = function() {
    var g = B.libraryGrid()
    return { cursor: libraryView.cursor, category: libraryView.category, query: libraryView.query, selected: libraryView.selected.length,
      screen: libraryView.screen, prefs: JSON.stringify(libraryView.prefs), contentY: g ? Math.round(g.contentY) : null }
  }
  // A cell is a delegate with its manga: the grid's rows are on screen.
  var cells = function(g) { return B.all(g, function(i) { return i.modelData !== undefined && i.index !== undefined && B.inView(i, g) }) }
  var turn = function(n) {
    return function(next) {
      key(" ")
      B.until(function() { return B.pageShown(n) }, 15000, function() { B.later(50, next) })
    }
  }
  return [[0, function() {
    B.hook()
    B.settle(function() {
      // Move off the top so a lost scroll position shows: 30 rows down, 3 right.
      for (var i = 0; i < 30; i++) key("j")
      for (i = 0; i < 3; i++) key("l")
      B.later(1000, function() {
        var before = snap()
        B.open(mode, function(openMs) {
          var steps = [phase("read")]
          for (var p = 1; p < B.ids[mode].pages; p++) steps.push(turn(p))
          steps.push(phase("reading-idle"), function(next) { B.later(12000, next) }, phase("close"))
          B.series(steps, function() {
            var t = B.now(), blankFrames = 0
            key("Esc")
            B.until(function() {
              var g = B.libraryGrid()
              return !reader.open && root.view === "library" && !!g && cells(g).length > 0
            }, 30000, function(rowsAt) {
              var g = B.libraryGrid()
              B.until(function() {
                var c = B.coverImages(g)
                var ready = c.length > 0 && c.every(function(x) { return x.status === Image.Ready })
                if (!ready) blankFrames++
                return ready
              }, 60000, function(coversAt) {
                var after = snap()
                B.result("libreturn", { mode: mode, open: openMs, rows: rowsAt === null ? null : rowsAt - t, covers: coversAt === null ? null : coversAt - t,
                  blankFrames: blankFrames, coversInView: B.coverImages(g).length, same: JSON.stringify(before) === JSON.stringify(after), before: before, after: after })
                B.series([phase("returned"), function(next) { B.later(12000, next) }, phase("end")], function() { B.later(500, done) })
              })
            })
          })
        })
      })
    })
  }]]
