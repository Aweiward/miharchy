  // Up next through each caller in the window: the loader, the next-chapters menu, and peek opening its first entry.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var t = Date.now()
      root.loadUpNext(function(reply) {
        var list = reply.state === "ok" ? reply.data : []
        B.result("upnext", { ms: Date.now() - t, state: reply.state, entries: list.length, keys: list.length ? Object.keys(list[0]).sort().join(",") : "" })
        var m = Date.now()
        nextChapters.openUpNext()
        B.until(function() { return nextChapters.open }, 60000, function(at) {
          B.result("menu", { ms: at === null ? -1 : at - m, manga: nextChapters.open ? nextChapters.set.manga.length : -1 })
          nextChapters.close()
          var p = Date.now()
          root.peek(false)
          B.until(function() { return reader.open || root.view !== "library" }, 60000, function(at2) {
            B.result("peek", { ms: at2 === null ? -1 : at2 - p, open: reader.open, view: root.view, manga: reader.open ? reader.reader.mangaId : -1, wanted: list.length ? list[0].mangaId : -1 })
            B.later(2000, done)
          })
        })
      })
    })
  }]]
