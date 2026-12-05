  // The Updates view on the bench library: from the key to its rows, or to its failure.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var t = Date.now()
      root.run("view.updates")
      B.until(function() { return updatesView.updates.state !== "loading" }, 120000, function(at) {
        B.result("updates", { ms: at === null ? -1 : at - t, state: updatesView.updates.state, rows: updatesView.updates.rows.length, message: String(updatesView.updates.message || "").slice(0, 120) })
        B.later(300, done)
      })
    })
  }]]
