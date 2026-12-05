  // A chapter from the network (MangaDex through core, nothing downloaded): open to the first page, then
  // reading at one turn a second and a burst of quick turns, then closed and opened again on the page reached.
  // Network-bound: every number carries the CDN.
  return [[0, function() {
    B.hook()
    var src = B.ids.src, chapter = src.chapters[Number(Quickshell.env("BENCH_REP") || 0) % src.chapters.length]
    B.settle(function() {
      var t = Date.now()
      root.openOn({ mangaId: src.manga, chapterId: chapter }, false)
      B.until(function() { return reader.open && B.pageShown(0) }, 60000, function(at) {
        var open = at === null ? -1 : at - t, lat = []
        var turn = function(n, gap) { return function(next) {
          var k = Date.now(); key(" ")
          B.until(function() { return B.pageShown(n) }, 30000, function(a) { lat.push(a === null ? -1 : a - k); B.later(gap, next) })
        } }
        var steps = [function(next) { B.later(1000, next) }]
        for (var p = 1; p <= 6; p++) steps.push(turn(p, 1000))
        for (p = 7; p <= 11; p++) steps.push(turn(p, 100))
        B.series(steps, function() {
          var pages = reader.reader ? reader.reader.pages.length : 0
          reader.close()
          B.later(1000, function() {
            var t2 = Date.now()
            root.openOn({ mangaId: src.manga, chapterId: chapter }, false)
            B.until(function() { return reader.open && reader.reader.state === "ok" && B.pageShown(reader.reader.page) }, 60000, function(at2) {
              B.result("source", { chapter: chapter, open: open, reopen: at2 === null ? -1 : at2 - t2, pages: pages, reading: lat.slice(0, 6), burst: lat.slice(6),
                slow: lat.filter(function(x) { return x < 0 || x > 16 }).length })
              done()
            })
          })
        })
      })
    })
  }]]
