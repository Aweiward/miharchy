  // The webtoon chapter: open, settle, then a steady scroll of the strip.
  var SPEED = 2500, SECONDS = 10
  return [[0, function() {
    B.hook()
    B.settle(function() {
      B.open("webtoon", function(openMs) {
        B.result("open", { mode: "webtoon", ms: openMs })
        B.later(1500, function() {
          var strip = B.strip()
          var to = Math.min(strip.contentHeight - strip.height, strip.contentY + SPEED * SECONDS)
          var anim = Qt.createQmlObject("import QtQuick; NumberAnimation { property: 'contentY' }", root)
          anim.target = strip; anim.from = strip.contentY; anim.to = to; anim.duration = (to - strip.contentY) / SPEED * 1000
          var samples = [], sampler = Qt.createQmlObject("import QtQuick; Timer { interval: 100; repeat: true }", root)
          sampler.triggered.connect(function() { samples.push(B.blankPages()) })
          B.result("phase", { name: "scroll", at: Date.now() })
          anim.finished.connect(function() {
            B.recording = false; sampler.stop()
            var d = B.intervals(B.frames)
            B.result("stripScroll", { px: to - anim.from, ms: anim.duration, contentHeight: strip.contentHeight, frames: B.frames.length, interval: B.stats(d), dropped: d.filter(function(x) { return x >= 10 }).length,
              blankSamples: samples.filter(function(x) { return x > 0 }).length, samples: samples.length })
            B.result("phase", { name: "end", at: Date.now() })
            B.later(200, done)
          })
          B.frames = []; B.recording = true; sampler.start(); anim.start()
        })
      })
    })
  }]]
