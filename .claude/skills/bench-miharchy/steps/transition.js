  // Fixture "next" (fixture-next.py): Space on the last page of chapter 1, 2 s after reaching it, to chapter 2's
  // first page shown. Mihon has loaded the next chapter by then; a reader that loads on the turn waits for it.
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
            t = Date.now()
            key(" ")
            B.until(function() {
              frames.push(Date.now())
              keyRoot.Window.window.update()
              // An Always show setting puts the transition page first: one more Space reads on.
              if (reader.reader.transition && keys === 1) { keys = 2; key(" ") }
              return on(next.chapters[1]) && B.pageShown(reader.reader.page)
            }, 15000, function(at) {
              B.result("transition", { ms: at === null ? -1 : Date.now() - t, keys: keys, longestFrame: Math.max.apply(null, B.intervals(frames).concat([0])) })
              B.later(500, done)
            })
          })
        })
      })
    })
  }]]
