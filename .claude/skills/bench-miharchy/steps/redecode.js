  // Every change that decodes the pages in view again (width, zoom, fit, split, rotate, crop, levels), in the strip and paged:
  // each frame of the real window for a while after it is saved small, with where the pages sit, and the surface's own
  // blank count. redecode-report.py reads the pixels: a blank frame is one where part of a page's place shows no page.
  // Fixture: look-fixture.py's chapter (no black rows in a page). BENCH_MODE=real: real pages on a magenta background,
  // which no page has, and every change also resizes the pages' box (a strip change takes another width, a paged one
  // another height, as a window resize does), so each of them decodes the pages in view again.
  return [[0, function() {
    B.hook()
    var REAL = Quickshell.env("BENCH_MODE") === "real", WATCH = REAL ? 1200 : 450
    // A page is never decoded above its own size: the synthetic wide page is 1380 px, so on a 2752 px reader only a strip
    // under 50% decodes it again for a new width.
    var BASE = REAL ? "18" : "30"
    var W = function(real, narrow) { return REAL ? real : narrow }
    var off = { grayscale: false, invertColors: false, readerDim: "0", tintColor: "off", readerTheme: "black", smartBackground: false, dualPageSplit: false, dualPageInvert: false, rotateWide: false, rotateWideInvert: false,
      dualPageSplitWebtoon: false, dualPageInvertWebtoon: false, rotateWideWebtoon: false, rotateWideInvertWebtoon: false, cropBordersPaged: false, cropBordersWebtoon: false, autoLevels: false, pageFit: "screen", webtoonWidth: BASE }
    function set(values) { var st = root.settingsState; root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, values) }) }
    // Where the pages in view sit, [page, x, y, width, height] in the reader, cut to it.
    function places() {
      var out = []
      var add = function(n, x, y, w, h) {
        var l = Math.max(0, x), t = Math.max(0, y), r = Math.min(reader.width, x + w), b = Math.min(reader.height, y + h)
        if (r - l > 1 && b - t > 1) out.push([n, Math.round(l), Math.round(t), Math.round(r - l), Math.round(b - t)])
      }
      if (reader.inStrip) {
        var st = B.strip()
        for (var n = 0; n < reader.reader.pages.length; n++) {
          var d = st.itemAtIndex(n)
          if (!d) continue
          var p = d.mapToItem(reader, 0, 0), q = d.mapToItem(reader, d.width, d.height)
          add(n, p.x, p.y, q.x - p.x, q.y - p.y)
        }
      } else if (reader.shown) {
        var f = reader.flick()
        reader.shown.items.forEach(function(it) { add(it.page, it.x - f.contentX, it.y - f.contentY, it.width, it.height) })
      }
      return out
    }
    var all = []
    function watch(name, change) { return function(next) {
      var frames = 0, blanks = 0, soft = 0, s = B.surface(), before = s ? s.stats() : null, end = 0, saved = 0, over = false
      var onFrame = function() {
        if (over) return
        frames++
        if (B.blankPages() > 0) blanks++
        if (s && s.stats().soft > 0) soft++
        var k = frames, at = places()
        reader.grabToImage(function(r) { r.saveToFile("@DIR@/frames/" + (Quickshell.env("BENCH_REP") || 0) + "-" + name + "-" + k + ".png"); saved++ }, Qt.size(Math.round(reader.width / 8), Math.round(reader.height / 8)))
        B.result("frame", { change: name, k: k, w: reader.width, places: at })
        if (B.now() > end) { over = true; keyRoot.Window.window.afterAnimating.disconnect(onFrame); B.later(250, function() {
          all.push({ change: name, frames: frames, saved: saved, blankFrames: blanks, softFrames: soft, decodes: s ? s.stats().decodes - before.decodes : null, viewDecodes: s ? s.stats().viewDecodes - before.viewDecodes : null, settledBlank: B.blankPages() })
          next()
        }) }
      }
      end = B.now() + WATCH
      keyRoot.Window.window.afterAnimating.connect(onFrame)
      change()
      keyRoot.Window.window.update()
    } }
    B.settle(function() {
      set(off)
      var steps = []
      // Real pages: a strip change that names no width takes the other of two, and a paged change takes the other of two
      // page box heights.
      var width = BASE, small = false
      var resized = function(v) {
        if (!REAL) return v
        var out = Object.assign({}, v)
        width = out.webtoonWidth !== undefined && out.webtoonWidth !== width ? out.webtoonWidth : width === "14" ? "18" : "14"
        out.webtoonWidth = width
        return out
      }
      var box = function() { if (REAL) { small = !small; reader.anchors.bottomMargin = small ? Math.round(reader.parent.height * 0.65) : 0 } }
      var strip = function(name, v) { steps.push(watch("strip-" + name, function() { set(resized(v)) })) }
      var paged = function(name, v) { steps.push(watch("paged-" + name, function() { box(); if (typeof v === "function") v(); else set(v) })) }
      steps.push(function(next) {
        root.openOn({ mangaId: B.ids.webtoon.manga, chapterId: B.ids.webtoon.chapter }, false)
        B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip && B.pageShown(0) }, 30000, function() {
          B.later(REAL ? 1500 : 400, function() {
            var st = B.strip()
            if (REAL) reader.color = "#ff00ff"
            if (REAL) st.contentY = Math.round(st.height * 2); else reader.jump(1)
            B.later(REAL ? 1500 : 700, next)
          })
        })
      })
      strip("wider", { webtoonWidth: W("16", "40") }); strip("narrower", { webtoonWidth: W("12", "25") }); strip("back", { webtoonWidth: BASE })
      if (!REAL) {
        strip("split", { dualPageSplitWebtoon: true }); strip("splitinv", { dualPageInvertWebtoon: true }); strip("split-width", { webtoonWidth: "35" })
        strip("unsplit", { dualPageSplitWebtoon: false, dualPageInvertWebtoon: false }); strip("rotate", { rotateWideWebtoon: true }); strip("rotateinv", { rotateWideInvertWebtoon: true })
        strip("rotate-to-split", { rotateWideWebtoon: false, rotateWideInvertWebtoon: false, dualPageSplitWebtoon: true }); strip("whole", { dualPageSplitWebtoon: false, webtoonWidth: BASE })
      }
      strip("crop", { cropBordersWebtoon: true }); strip("uncrop", { cropBordersWebtoon: false }); strip("levels", { autoLevels: true }); strip("nolevels", { autoLevels: false })
      strip("look-wider", { webtoonWidth: W("16", "40"), grayscale: true, tintColor: "#ff9800", tintMode: "overlay" }); strip("look-back", { webtoonWidth: BASE, grayscale: false, tintColor: "off" })
      // Three widths in one go, faster than a decode.
      steps.push(watch("strip-burst", function() { set({ webtoonWidth: W("12", "33") }); B.later(12, function() { set({ webtoonWidth: W("14", "36") }); B.later(12, function() { set({ webtoonWidth: W("16", "40") }) }) }) }))
      // The end of a tall page, then its top in one jump, whose slabs were dropped: alone, and with a change that decodes
      // the page again. The jump alone waits for a cut and an upload; the re-decode must add nothing to that.
      {
        var TALL = REAL ? 5 : 10, tallTop = function() { var st = B.strip(), d = st.itemAtIndex(TALL); if (d) st.contentY = d.y + 40 }
        var away = function(next) {
          set({ webtoonWidth: BASE, autoLevels: false }); reader.jump(TALL)
          B.later(900, function() { tallTop(); B.later(300, function() { B.strip().contentY += 7 * reader.height; B.later(900, next) }) })
        }
        steps.push(away, watch("strip-jump", tallTop))
        steps.push(away, watch("strip-jump-levels", function() { set({ autoLevels: true }); tallTop() }))
        steps.push(away, watch("strip-jump-wider", function() { set({ webtoonWidth: W("14", "40") }); B.strip().forceLayout(); tallTop() }))
        steps.push(function(next) { set({ autoLevels: false }); next() })
      }
      steps.push(function(next) {
        set({ webtoonWidth: BASE })
        root.openOn({ mangaId: B.ids.ltr.manga, chapterId: B.ids.ltr.chapter }, false)
        B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && !reader.inStrip && B.pageShown(reader.reader.page) }, 30000, function() {
          reader.jump(2)
          B.until(function() { return B.pageShown(2) }, 10000, function() { B.later(700, next) })
        })
      })
      var run = function(id) { return function() { reader.run(id) } }
      paged("zoomin", run("reader.zoomIn")); paged("zoomin2", run("reader.zoomIn")); paged("zoomreset", run("reader.zoomReset"))
      paged("fitwidth", { pageFit: "width" }); paged("fitscreen", { pageFit: "screen" })
      paged("rotate", { rotateWide: true }); paged("rotateinv", { rotateWideInvert: true }); paged("unrotate", { rotateWide: false, rotateWideInvert: false })
      paged("split", { dualPageSplit: true }); paged("unsplit", { dualPageSplit: false })
      paged("crop", { cropBordersPaged: true }); paged("uncrop", { cropBordersPaged: false }); paged("levels", { autoLevels: true }); paged("nolevels", { autoLevels: false })
      B.series(steps, function() {
        B.result("redecode", { surface: B.surface() ? 1 : 0, size: reader.width + "x" + reader.height, changes: all })
        B.later(300, done)
      })
    })
  }]]
