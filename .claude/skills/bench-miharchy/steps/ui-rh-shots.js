  // ui-rh-shots: captures screenshots of Updates, History, and Reader (controls shown and hidden)
  // at whatever output width headless sway is set to.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var size = keyRoot.width + "x" + keyRoot.height
      B.result("size", size)
      B.series([
        // 1. Updates
        function(next) {
          root.run("view.updates")
          B.until(function() { return updatesView.updates.state === "ok" && updatesView.rows.length > 0 }, 15000, function() {
            B.later(1200, function() { grab("updates"); B.later(500, next) })
          })
        },
        // 2. History
        function(next) {
          root.run("view.history")
          B.until(function() { return historyView.history.state === "ok" && historyView.entries.length > 0 }, 15000, function() {
            B.later(1200, function() { grab("history"); B.later(500, next) })
          })
        },
        // 3. Reader (hidden + shown)
        function(next) {
          var target = B.ids.next
          root.openOn({ mangaId: target.manga, chapterId: target.chapters[0] }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
            if (reader.hudShown !== undefined) {
              // Wait for HUD to hide cleanly (or hide it), capture hidden, then hover top edge and capture shown
              hover(reader, reader.width / 2, reader.height / 2)
              B.until(function() { return !reader.hudShown }, 8000, function() {
                B.later(300, function() {
                  grab("reader-hidden")
                  B.later(400, function() {
                    hover(reader, reader.width / 2, 10)
                    B.later(300, function() {
                      grab("reader-shown")
                      B.later(500, next)
                    })
                  })
                })
              })
            } else {
              // Baseline: no auto-hide HUD; capture default reader (reader-hidden) and with settings panel open (reader-shown)
              B.later(400, function() {
                grab("reader-hidden")
                B.later(400, function() {
                  key("s")
                  B.later(300, function() {
                    grab("reader-shown")
                    B.later(400, function() { key("Esc"); B.later(300, next) })
                  })
                })
              })
            }
          })
        }
      ], function() {
        B.later(200, done)
      })
    })
  }]]
