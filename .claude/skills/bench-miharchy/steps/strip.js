  // A strip chapter: open, settle, then a steady scroll. BENCH_MODE names the chapter in ids.json: webtoon (default;
  // its second page is 16,000 rows, so the scroll stays in it) or slices (lib-<size>s: a fetch and decode per ~3,800 px).
  var SPEED = 2500, SECONDS = 10, WHICH = Quickshell.env("BENCH_MODE") || "webtoon"
  return [[0, function() {
    B.hook()
    B.settle(function() {
      B.open(WHICH, function(openMs) {
        B.result("open", { mode: WHICH, ms: openMs, surface: B.surface() ? 1 : 0 })
        B.later(1500, function() {
          var strip = B.strip()
          var to = Math.min(strip.contentHeight - strip.height, strip.contentY + SPEED * SECONDS)
          var anim = Qt.createQmlObject("import QtQuick; NumberAnimation { property: 'contentY' }", root)
          anim.target = strip; anim.from = strip.contentY; anim.to = to; anim.duration = (to - strip.contentY) / SPEED * 1000
          var samples = [], sampler = Qt.createQmlObject("import QtQuick; Timer { interval: 100; repeat: true }", root)
          var seen = []
          // The native surface (BENCH_NATIVE) counts its own blank tiles in view; its strip pages hold no Image.
          sampler.triggered.connect(function() {
            if (B.surface()) {
              samples.push(B.blankPages())
              seen.push(reader.reader.page)
              return
            }
            var shown = B.pageImages()
            samples.push(shown.filter(function(i) { return i.status !== Image.Ready }).length)
            shown.forEach(function(i) { seen.push(B.pageOf(i)) })
          })
          B.result("phase", { name: "scroll", at: Date.now() })
          anim.finished.connect(function() {
            B.recording = false; sampler.stop()
            var d = B.intervals(B.frames)
            B.result("stripScroll", { px: to - anim.from, ms: anim.duration, contentHeight: strip.contentHeight, frames: B.frames.length, interval: B.stats(d), dropped: d.filter(function(x) { return x >= 10 }).length,
              blankSamples: samples.filter(function(x) { return x > 0 }).length, samples: samples.length,
              pagesInView: seen.length ? [Math.min.apply(null, seen), Math.max.apply(null, seen)] : null,
              surface: B.surface() ? 1 : 0, native: B.surface() ? B.surface().stats() : null })
            B.result("phase", { name: "end", at: Date.now() })
            B.later(200, done)
          })
          B.frames = []; B.recording = true; sampler.start(); anim.start()
        })
      })
    })
  }]]
