  // Fixture "next" (fixture-next.py): Space on the last page of chapter 1, 2 s after reaching it, to chapter 2's
  // first page shown. Mihon has loaded the next chapter by then; a reader that loads on the turn waits for it.
  // ready: chapter 2's list, page and scan were in before the key. ahead: 2 s on chapter 2 (downloaded, so at once
  // in Mihon) found chapter 3 loading ahead. Both 0 for a reader with no preload.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var next = B.ids.next, t = 0
      var on = function(id) { var r = reader.reader; return r && r.state === "ok" && r.chapters[r.index].id === id }
      root.openOn({ mangaId: next.manga, chapterId: next.chapters[0] }, false)
      B.until(function() { return on(next.chapters[0]) && B.pageShown(0) }, 30000, function() {
        reader.go({ type: "goto", page: next.pages - 1 })
        B.until(function() { return B.pageShown(next.pages - 1) }, 10000, function() {
          B.later(2000, function() {
            var frames = [], keys = 1
            var p = reader.preloaded
            var ready = p && p.id === next.chapters[1] && p.page !== "" && reader.scans[p.page] !== undefined ? 1 : 0
            t = B.now()
            key(" ")
            B.until(function() {
              frames.push(B.now())
              keyRoot.Window.window.update()
              // An Always show setting puts the transition page first: one more Space reads on.
              if (reader.reader.transition && keys === 1) { keys = 2; key(" ") }
              return on(next.chapters[1]) && B.pageShown(reader.reader.page)
            }, 15000, function(at) {
              var ms = at === null ? -1 : B.now() - t, longest = Math.max.apply(null, B.intervals(frames).concat([0]))
              // native pages: preloaded 1 when the surface opened chapter 2 on the page it had decoded ahead
              var s = B.surface(), native = s ? s.stats() : null
              B.later(2000, function() {
                var ahead = reader.preloaded && reader.preloaded.id === next.chapters[2] && reader.preloaded.page !== "" ? 1 : 0
                B.result("transition", { ms: ms, keys: keys, longestFrame: longest, ready: ready, ahead: ahead, surface: s ? 1 : 0, native: native })
                done()
              })
            })
          })
        })
      })
    })
  }]]
