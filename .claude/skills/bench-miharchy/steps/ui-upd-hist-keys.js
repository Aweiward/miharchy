  // ui-upd-hist-keys: measures updates `o` (read chapter directly) and history `Space` (resume chapter directly)
  // and checks the pane hint wording on Library, Updates, and History.
  return [[0, function() {
    B.hook()
    var out = { updatesO: {}, historySpace: {}, paneHints: {} }
    function pane() { return B.all(keyRoot, function(i) { return i.pane === true && i.detail !== undefined })[0] || null }
    function wait(test, cb) { B.until(test, 8000, function(at) { cb(at !== null) }) }
    B.settle(function() {
      B.series([
        // Check pane hint on Library
        function(n) {
          wait(function() { var p = pane(); return !!(p && p.open) }, function() {
            out.paneHints.library = pane() ? pane().hint.slice(-24) : ""
            n()
          })
        },
        // Switch to Updates, check pane hint, press `o`, verify reader opens directly on that chapter
        function(n) {
          root.run("view.updates")
          wait(function() { return updatesView.updates.state === "ok" && updatesView.rows.length > 0 }, function() {
            B.later(400, function() {
              out.paneHints.updates = pane() ? pane().hint.slice(-24) : ""
              var row = updatesView.rows[updatesView.cursor]
              var t0 = B.now()
              key("o")
              wait(function() { return reader.open && reader.reader && reader.reader.mangaId === row.mangaId }, function(ok) {
                out.updatesO = { ok: ok, inputs: 1, ms: ok ? Math.round((B.now() - t0) * 10) / 10 : -1, mangaId: row.mangaId, chapterId: row.id }
                if (reader.open) key("Esc")
                B.later(300, n)
              })
            })
          })
        },
        // Switch to History, check pane hint, press Space, verify reader opens directly on that entry
        function(n) {
          root.run("view.history")
          wait(function() { return historyView.history.state === "ok" && historyView.entries.length > 0 }, function() {
            B.later(400, function() {
              out.paneHints.history = pane() ? pane().hint.slice(-24) : ""
              var entry = historyView.entries[historyView.cursor]
              var t0 = B.now()
              key(" ")
              wait(function() { return reader.open && reader.reader && reader.reader.mangaId === entry.mangaId }, function(ok) {
                out.historySpace = { ok: ok, inputs: 1, ms: ok ? Math.round((B.now() - t0) * 10) / 10 : -1, mangaId: entry.mangaId, chapterId: entry.chapterId }
                if (reader.open) key("Esc")
                B.later(300, n)
              })
            })
          })
        }
      ], function() {
        B.result("updHistKeys", out)
        B.later(200, done)
      })
    })
  }]]
