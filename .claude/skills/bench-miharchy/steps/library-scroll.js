  var SPEED = 3000, SECONDS = 10
  return [[0, function() {
    B.hook()
    B.until(function() { return root.view === "library" && libraryView.manga && libraryView.manga.length > 0 }, 30000, function() {
      var grid = B.libraryGrid()
      B.until(function() { var c = B.coverImages(grid); return c.length > 0 && c.every(function(i) { return i.status === Image.Ready }) }, 60000, function() {
        B.later(1000, function() {
          var to = Math.min(grid.contentHeight - grid.height, SPEED * SECONDS)
          var anim = Qt.createQmlObject("import QtQuick; NumberAnimation { property: 'contentY' }", root)
          anim.target = grid; anim.from = grid.contentY; anim.to = to; anim.duration = to / SPEED * 1000
          var samples = [], sampler = Qt.createQmlObject("import QtQuick; Timer { interval: 100; repeat: true }", root)
          sampler.triggered.connect(function() { samples.push(B.coverImages(grid).filter(function(i) { return i.status !== Image.Ready }).length) })
          anim.finished.connect(function() {
            B.recording = false; sampler.stop()
            var d = B.intervals(B.frames), med = B.stats(d).p50
            // A cover that fails shows its title tile and leaves the count of images in view: ready says how many loaded.
            var ready = B.coverImages(grid).filter(function(i) { return i.status === Image.Ready }).length
            B.result("libraryScroll", { manga: libraryView.manga.length, px: to, ms: anim.duration, frames: B.frames.length, interval: B.stats(d), dropped: d.filter(function(x) { return x >= 10 }).length, readyAtEnd: ready,
              blankSamples: samples.filter(function(x) { return x > 0 }).length, samples: samples.length, blankMax: Math.max.apply(null, samples.concat([0])) })
            B.later(200, done)
          })
          B.frames = []; B.recording = true; sampler.start(); anim.start()
        })
      })
    })
  }]]
