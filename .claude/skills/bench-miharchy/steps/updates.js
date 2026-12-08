  // The Updates view on the bench library: from the key to its rows, or to its failure (ms), and to the time its list model
  // first holds every row (full), taken from the view's signals: the rest of a list built below the screen may draw no frame.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var t = B.now()
      var full = -1
      var lv = null
      function whole() {
        var u = updatesView.updates
        if (!lv) lv = B.all(updatesView, function(x) { return x.count !== undefined && x.contentY !== undefined })[0]
        return u.state === "ok" && !u.held && u.rows.length > 0 && lv && lv.count === u.rows.length
      }
      function check() { if (full < 0 && whole()) full = B.now() - t }
      updatesView.updatesChanged.connect(check)
      root.run("view.updates")
      B.until(function() { return updatesView.updates.state !== "loading" }, 120000, function(at) {
        var first = { ms: at === null ? -1 : at - t, state: updatesView.updates.state, rows: updatesView.updates.rows.length, message: String(updatesView.updates.message || "").slice(0, 120) }
        if (lv) lv.countChanged.connect(check)
        check()
        B.until(function() { return first.state !== "ok" || full >= 0 }, 10000, function() {
          first.full = full
          B.result("updates", first)
          B.later(300, done)
        })
      })
    })
  }]]
