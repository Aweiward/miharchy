  // A strip chapter: open, settle, then a steady scroll for 10 s or to the end. BENCH_MODE is <chapter>[-<px/s>]: the
  // chapter in ids.json, webtoon (default; its second page is 16,000 rows, so the scroll stays in it) or slices
  // (lib-<size>s: a fetch and decode per ~3,800 px), and the speed, 2500 px/s by default (slices-20000: a fling).
  var MODE = (Quickshell.env("BENCH_MODE") || "webtoon").split("-"), WHICH = MODE[0], SPEED = Number(MODE[1] || 2500), SECONDS = 10
  return [[0, function() {
    B.hook()
    B.settle(function() {
      B.applyLook()
      B.open(WHICH, function(openMs) {
        B.result("open", { mode: WHICH, ms: openMs, surface: B.surface() ? 1 : 0 })
        B.later(1500, function() {
          var strip = B.strip()
          var to = Math.min(strip.contentHeight - strip.height, strip.contentY + SPEED * SECONDS)
          var anim = Qt.createQmlObject("import QtQuick; NumberAnimation { property: 'contentY' }", root)
          anim.target = strip; anim.from = strip.contentY; anim.to = to; anim.duration = (to - strip.contentY) / SPEED * 1000
          var samples = [], sampler = Qt.createQmlObject("import QtQuick; Timer { interval: 100; repeat: true }", root)
          var seen = [], blankSeen = {}
          // The native surface (BENCH_NATIVE) counts its own blank tiles in view; its strip pages hold no Image.
          sampler.triggered.connect(function() {
            var s = B.surface()
            if (s) {
              samples.push(B.blankPages())
              seen.push(reader.reader.page)
              var top = strip.indexAt(strip.width / 2, strip.contentY), bottom = strip.indexAt(strip.width / 2, strip.contentY + strip.height - 1)
              for (var n = top; n >= 0 && n <= Math.max(top, bottom); n++) if (!s.pageShown(n)) blankSeen[n] = true
              return
            }
            var shown = B.pageImages()
            samples.push(shown.filter(function(i) { return i.status !== Image.Ready }).length)
            shown.forEach(function(i) { seen.push(B.pageOf(i)); if (i.status !== Image.Ready) blankSeen[B.pageOf(i)] = true })
          })
          // Native only: every frame's blank count, not just the 10 Hz samples (the QML count walks the item tree).
          var frameBlanks = 0, surface = B.surface(), before = surface ? surface.stats() : null
          var perFrame = function() { if (B.recording && surface && surface.blankInView() > 0) frameBlanks++ }
          keyRoot.Window.window.afterAnimating.connect(perFrame)
          B.result("phase", { name: "scroll", at: Date.now() })
          anim.finished.connect(function() {
            B.recording = false; sampler.stop()
            keyRoot.Window.window.afterAnimating.disconnect(perFrame)
            var d = B.intervals(B.frames), after = surface ? surface.stats() : null
            B.result("stripScroll", { speed: SPEED, px: to - anim.from, ms: anim.duration, contentHeight: strip.contentHeight, view: strip.height, maxFlick: strip.maximumFlickVelocity,
              overshoot: Math.max(0, to - (strip.contentHeight - strip.height)), frames: B.frames.length, interval: B.stats(d), dropped: d.filter(function(x) { return x >= 10 }).length,
              blankSamples: samples.filter(function(x) { return x > 0 }).length, samples: samples.length, blankPages: Object.keys(blankSeen).length,
              blankFrames: surface ? frameBlanks : null,
              pagesInView: seen.length ? [Math.min.apply(null, seen), Math.max.apply(null, seen)] : null,
              surface: B.surface() ? 1 : 0, native: after,
              scrollFetches: after ? after.fetches - before.fetches : null, scrollDecodes: after ? after.decodes - before.decodes : null })
            B.result("phase", { name: "end", at: Date.now() })
            B.later(200, done)
          })
          B.frames = []; B.recording = true; sampler.start(); anim.start()
        })
      })
    })
  }]]
