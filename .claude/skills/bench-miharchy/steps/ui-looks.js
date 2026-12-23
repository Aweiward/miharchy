  // ui-looks: PageLook items alive while a long QML strip scrolls to its end and back with a filter on. One per page that
  // exists, never more: a shader left behind by a page that is gone would draw that page twice.
  return [[0, function() {
    B.hook()
    var st0 = root.settingsState
    root.settingsState = Object.assign({}, st0, { values: Object.assign({}, st0.values, { grayscale: true }) })
    var count = function(it, out) {
      if (it.wideOp !== undefined && it.levelGain !== undefined) out.looks++
      if (it.shaded !== undefined && it.nativeFor !== undefined) out.pages++
      for (var i = 0; i < it.children.length; i++) count(it.children[i], out)
      return out
    }
    B.settle(function() {
      root.openOn({ mangaId: B.ids.ltr.manga, chapterId: B.ids.ltr.chapter }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" }, 30000, function() {
        var guard = 0
        while (reader.reader.mode !== "webtoon" && guard++ < 8) reader.run("reader.mode")
        var out = []
        B.later(1200, function() {
          var stops = [0, 20, 40, 80, 120, 199, 120, 60, 0]
          B.series(stops.map(function(p) { return function(next) {
            reader.jump(p)
            B.later(700, function() { var c = count(B.strip().contentItem, { looks: 0, pages: 0 }); out.push([p, c.pages, c.looks, B.strip().contentItem.children.length]); next() })
          } }), function() { B.result("looks", { surface: B.surface() ? 1 : 0, stops: out }); B.later(100, done) })
        })
      })
    })
  }]]
