  // ui-look-shots: the color look and the wide-page modes on a synthetic chapter whose colors are known, at the sway
  // output's current width. BENCH result "size"; one PNG per case in the evidence folder.
  return [[0, function() {
    B.hook()
    var base = { grayscale: false, invertColors: false, readerDim: "0", tintColor: "off", tintMode: "default", tintAlpha: "30", dualPageSplit: false, dualPageInvert: false, rotateWide: false, rotateWideInvert: false, dualPageSplitWebtoon: false, dualPageInvertWebtoon: false, rotateWideWebtoon: false, rotateWideInvertWebtoon: false, cropBordersPaged: false, cropBordersWebtoon: false, autoLevels: false, pageFit: "screen" }
    function set(values) {
      var st = root.settingsState
      root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, base, values) })
    }
    var LOOKS = [
      ["plain", {}],
      ["gray", { grayscale: true }],
      ["invert", { invertColors: true }],
      ["tint", { tintColor: "#ff9800", tintAlpha: "50" }],
      ["multiply", { tintColor: "#ff9800", tintAlpha: "80", tintMode: "multiply" }],
      ["screen", { tintColor: "#2962ff", tintAlpha: "50", tintMode: "screen" }],
      ["overlay", { tintColor: "#ff9800", tintAlpha: "80", tintMode: "overlay" }],
      ["lighten", { tintColor: "#704214", tintAlpha: "100", tintMode: "lighten" }],
      ["darken", { tintColor: "#704214", tintAlpha: "100", tintMode: "darken" }],
      ["dim", { readerDim: "50" }],
      ["bright", { readerDim: "-30" }],
      ["allon", { grayscale: true, invertColors: true, readerDim: "-20", tintColor: "#ff9800", tintAlpha: "30", tintMode: "overlay" }]
    ]
    var PAGED = [["whole", {}], ["split", { dualPageSplit: true }], ["splitinv", { dualPageSplit: true, dualPageInvert: true }], ["rotate", { rotateWide: true }], ["rotateinv", { rotateWide: true, rotateWideInvert: true }]]
    var STRIP = [["whole", {}], ["split", { dualPageSplitWebtoon: true }], ["splitinv", { dualPageSplitWebtoon: true, dualPageInvertWebtoon: true }], ["rotate", { rotateWideWebtoon: true }], ["rotateinv", { rotateWideWebtoon: true, rotateWideInvertWebtoon: true }]]
    function mode(want) { var guard = 0; while (reader.reader.mode !== want && guard++ < 8) reader.run("reader.mode") }
    function quiet(then) {
      if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
      reader.note = ""
      B.later(700, then)
    }
    function shot(name, then) { quiet(function() { grab(name); B.later(250, then) }) }
    B.settle(function() {
      var ids = B.ids
      set({})
      root.openOn({ mangaId: ids.ltr.manga, chapterId: ids.ltr.chapter }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
        mode("paged-ltr")
        B.result("size", { size: keyRoot.width + "x" + keyRoot.height, surface: B.surface() ? 1 : 0 })
        var steps = []
        LOOKS.forEach(function(c) {
          steps.push(function(n) { set(c[1]); reader.jump(0); shot("look-" + c[0], n) })
        })
        PAGED.forEach(function(c) {
          steps.push(function(n) {
            set(c[1])
            reader.jump(1)
            B.later(150, function() {
              reader.jump(2)
              B.until(function() { return reader.reader.page === 2 && B.pageShown(2) }, 8000, function() {
                shot("paged-wide-" + c[0], function() {
                  if (c[0].indexOf("split") !== 0) return n()
                  reader.run(reader.reader.mode === "paged-rtl" ? "reader.left" : "reader.right")
                  shot("paged-wide-" + c[0] + "-2", n)
                })
              })
            })
          })
        })
        steps.push(function(n) {
          set({})
          mode("paged-vertical")
          reader.jump(4)
          B.until(function() { return reader.reader.page === 4 && B.pageShown(4) && B.pageShown(5) }, 8000, function() {
            quiet(function() {
              var mx = Math.round(reader.width / 2)
              vMouse.mousePress(reader, mx, Math.round(reader.height * 0.8), Qt.LeftButton, Qt.NoModifier, -1)
              vMouse.mouseMove(reader, mx, Math.round(reader.height * 0.55), -1, Qt.LeftButton, Qt.NoModifier)
              vMouse.mouseMove(reader, mx, Math.round(reader.height * 0.25), -1, Qt.LeftButton, Qt.NoModifier)
              B.later(500, function() {
                grab("vertical-middrag")
                B.result("middrag", reader.shown.items.map(function(it) { return { page: it.page, y: Math.round(it.y), h: Math.round(it.height) } }))
                B.later(250, function() {
                  vMouse.mouseMove(reader, mx, Math.round(reader.height * 0.8), -1, Qt.LeftButton, Qt.NoModifier)
                  vMouse.mouseRelease(reader, mx, Math.round(reader.height * 0.8), Qt.LeftButton, Qt.NoModifier, -1)
                  B.later(300, n)
                })
              })
            })
          })
        })
        steps.push(function(n) {
          set({})
          root.openOn({ mangaId: ids.webtoon.manga, chapterId: ids.webtoon.chapter }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip && B.pageShown(0) }, 15000, n)
        })
        STRIP.forEach(function(c) {
          steps.push(function(n) {
            set(c[1])
            B.later(400, function() {
              reader.jump(0)
              B.later(300, function() {
                reader.jump(1)
                B.later(900, function() { shot("strip-wide-" + c[0], n) })
              })
            })
          })
        })
        steps.push(function(n) { set(LOOKS[LOOKS.length - 1][1]); reader.jump(3); B.later(600, function() { shot("strip-allon", n) }) })
        steps.push(function(n) {
          set({})
          reader.panelOpen = true
          reader.panelCursor = 0
          shot("panel-top", function() {
            reader.panelCursor = reader.panelRows.length - 1
            shot("panel-bottom", function() { reader.panelOpen = false; n() })
          })
        })
        B.series(steps, function() { B.later(200, done) })
      })
    })
  }]]
