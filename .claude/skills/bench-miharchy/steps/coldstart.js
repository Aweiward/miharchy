  // The driver's first step runs at its first 100 ms timer tick, which work on the GUI thread delays: rows already
  // on screen then would be timed at the tick. So the frames are watched from the first event-loop turn after the
  // window is built. rowsAtDriver is the old measure (the first frame after the tick), kept to compare runs.
  var early = { hookAt: null, firstFrame: null, rows: null, whole: null }
  var rowsShown = function() { return root.view === "library" && libraryView.manga && libraryView.manga.length > 0 }
  // A window may show its first rows before the whole library is in; a key waits until then.
  var wholeShown = function() { return rowsShown() && root.connection.state === "ok" }
  var watch = function() {
    if (!keyRoot.Window.window) return Qt.callLater(watch)
    B.hook()
    early.hookAt = B.now() - B.t0m
    B.until(function() { return true }, 30000, function(t) { early.firstFrame = t === null ? null : t - B.t0m })
    B.until(rowsShown, 30000, function(t) { early.rows = t === null ? null : t - B.t0m })
    B.until(wholeShown, 30000, function(t) { early.whole = t === null ? null : t - B.t0m })
  }
  Qt.callLater(watch)
  return [[0, function() {
    B.hook()
    var driverStart = Date.now() - B.t0
    B.until(function() { return rowsShown() && early.rows !== null && early.whole !== null }, 30000, function(rowsAt) {
      var grid = B.libraryGrid()
      var ready = function() { var c = B.coverImages(grid); return c.length > 0 && c.every(function(i) { return i.status === Image.Ready }) }
      B.until(ready, 60000, function(coversAt) {
        B.result("coldstart", { driverStart: driverStart, hookAt: early.hookAt, firstFrame: early.firstFrame, rows: early.rows, whole: early.whole,
          rowsAtDriver: rowsAt === null ? null : rowsAt - B.t0m, covers: coversAt === null ? null : coversAt - B.t0m,
          coversInView: B.coverImages(grid).length, manga: libraryView.manga.length })
        done()
      })
    })
  }]]
