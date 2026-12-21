  // ui-cp-shots: captures vertical-paged and dblclick-zoom screenshots at the current sway output width.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var target = B.ids.next
      root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
        B.result("size", keyRoot.width + "x" + keyRoot.height)
        B.series([
          // 1. Paged RTL after double click at center-right
          function(n) {
            var guard = 0
            while (reader.reader.mode !== "paged-rtl" && guard++ < 8) reader.run("reader.mode")
            reader.jump(2)
            B.until(function() { return reader.reader.page === 2 && B.pageShown(2) }, 5000, function() {
              hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
              if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
              B.later(150, function() {
                vMouse.mouseDoubleClickSequence(reader, Math.round(reader.width * 0.5), Math.round(reader.height * 0.4), Qt.LeftButton, Qt.NoModifier, -1)
                B.later(400, function() { grab("dblclick-zoom"); B.later(250, n) })
              })
            })
          },
          // 2. Vertical paged mode
          function(n) {
            if (reader.zoom !== 1) reader.run("reader.zoomReset")
            var guard = 0
            while (reader.reader.mode !== "paged-vertical" && guard++ < 8) reader.run("reader.mode")
            reader.jump(2)
            B.until(function() { return reader.reader.page === 2 && B.pageShown(2) }, 5000, function() {
              if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
              B.later(300, function() { grab("vertical-paged"); B.later(250, n) })
            })
          }
        ], function() { B.later(200, done) })
      })
    })
  }]]
