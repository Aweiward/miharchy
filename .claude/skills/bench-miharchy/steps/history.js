  // The History view on the bench library: from the key to its rows, or to its failure (ms), and to the time its list model
  // first holds every row (full), modeled on updates.js.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var t = B.now()
      var full = -1
      var lv = null
      function whole() {
        var h = historyView.history
        if (!lv) lv = B.all(historyView, function(x) { return x.count !== undefined && x.contentY !== undefined })[0]
        return h.state === "ok" && historyView.entries.length > 0 && lv && lv.count === historyView.entries.length
      }
      function check() { if (full < 0 && whole()) full = B.now() - t }
      historyView.historyChanged.connect(check)
      root.run("view.history")
      B.until(function() { return historyView.history.state !== "loading" }, 120000, function(at) {
        var first = { ms: at === null ? -1 : at - t, state: historyView.history.state, rows: historyView.entries.length, message: String(historyView.history.message || "").slice(0, 120) }
        if (lv) lv.countChanged.connect(check)
        check()
        B.until(function() { return first.state !== "ok" || full >= 0 }, 10000, function() {
          first.full = full
          B.result("history", first)
          B.later(300, done)
        })
      })
    })
  }]]
