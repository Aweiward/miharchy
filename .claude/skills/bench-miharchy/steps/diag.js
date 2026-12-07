  // Untimed by the gate: 30 turns 400 ms apart, as paged's paced phase (BENCH_MODE ltr, rtl, vertical), each split into
  // key -> handled (key() returned: the QML key path and what the turn runs inside it), handled -> the next
  // afterAnimating, and key -> shown.
  var mode = Quickshell.env("BENCH_MODE") || "ltr"
  return [[0, function() {
    B.hook()
    B.settle(function() {
      B.open(mode, function(ms) {
        var handled = [], frame = [], shown = []
        var turn = function(n) { return function(next) {
          var t = B.now(), first = -1
          key(" ")
          var h = B.now()
          B.until(function() { var now = B.now(); if (first < 0) first = now; keyRoot.Window.window.update(); return B.pageShown(n) }, 15000, function(at) {
            handled.push(h - t); frame.push(first - h); shown.push(at === null ? -1 : at - t)
            B.later(400, next)
          })
        } }
        var steps = [function(next) { B.later(1500, next) }]
        for (var p = 1; p <= 30; p++) steps.push(turn(p))
        B.series(steps, function() {
          B.result("diag", { mode: mode, open: ms, surface: B.surface() ? 1 : 0, handled: B.stats(handled), frame: B.stats(frame), shown: B.stats(shown), raw: { handled: handled, frame: frame, shown: shown } })
          B.later(300, done)
        })
      })
    })
  }]]
