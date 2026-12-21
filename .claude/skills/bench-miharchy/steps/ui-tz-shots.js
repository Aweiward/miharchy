  // ui-tz-shots: captures reader-hidden, reader-shown, and reader-settings at the current sway output width.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var target = B.ids.next
      root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
        B.result("size", keyRoot.width + "x" + keyRoot.height)
        B.series([
          function(n) {
            hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
            if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
            B.later(250, function() { grab("reader-hidden"); B.later(300, n) })
          },
          function(n) {
            key("i")
            B.later(250, function() { grab("reader-shown"); B.later(300, n) })
          },
          function(n) {
            key("s")
            B.later(250, function() { grab("reader-settings"); B.later(300, n) })
          }
        ], function() { key("Esc"); B.later(200, done) })
      })
    })
  }]]
