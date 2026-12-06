  return [[0, function() {
    B.hook()
    var driverStart = Date.now() - B.t0
    B.until(function() { return root.view === "library" && libraryView.manga && libraryView.manga.length > 0 }, 30000, function(rowsAt) {
      var grid = B.libraryGrid()
      var ready = function() { var c = B.coverImages(grid); return c.length > 0 && c.every(function(i) { return i.status === Image.Ready }) }
      B.until(ready, 60000, function(coversAt) {
        B.result("coldstart", { driverStart: driverStart, rows: rowsAt === null ? null : rowsAt - B.t0m, covers: coversAt === null ? null : coversAt - B.t0m, coversInView: B.coverImages(grid).length, manga: libraryView.manga.length })
        done()
      })
    })
  }]]
