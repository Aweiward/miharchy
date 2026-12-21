  // ui-panes-flows: measures inputs (keyboard & mouse) to see the chapter list of 4 distinct titles
  // in Updates and in History. Works on both baseline (no pane) and pane-enabled trees.
  return [[0, function() {
    B.hook()
    function paneItem() { return B.all(keyRoot, function(i) { return i.pane === true && i.detail !== undefined })[0] || null }
    function showing(id) {
      var a = [mangaDetail], p = paneItem()
      if (p) a.push(p)
      return a.some(function(d) { return d.visible && d.detail && d.detail.mangaId === id && d.detail.state === "ok" && d.detail.chapters.length > 0 })
    }
    function distinctIndices(list, idFn, limit) {
      var seen = {}, out = []
      for (var i = 0; i < list.length && out.length < limit; i++) {
        var id = idFn(list[i])
        if (!seen[id]) { seen[id] = true; out.push({ idx: i, id: id }) }
      }
      return out
    }
    function rowDelegate(viewItem, idx) {
      return find(viewItem, function(c) { return c.modelData && c.index === idx && c.current !== undefined })
    }
    var out = { updates: {}, history: {} }
    function testView(name, viewCmd, readyFn, listFn, idFn, viewObj, doneCb) {
      root.run(viewCmd)
      B.until(readyFn, 15000, function(ok) {
        if (!ok) { out[name] = { error: "did not load" }; return doneCb() }
        B.later(600, function() {
          var pane = !!(paneItem() && paneItem().visible)
          var rows = listFn()
          var picks = distinctIndices(rows, idFn, 4)
          out[name].hasPane = pane
          out[name].rowCount = rows.length
          if (!pane) {
            // Verify what Enter does on row 0 on baseline (opens reader, NOT mangaDetail chapter list)
            key("Enter")
            B.later(1200, function() {
              out[name].baselineEnterOpened = reader.open ? "reader" : mangaDetail.open ? "mangaDetail" : "nothing"
              out[name].keyboard4 = { inputs: null, note: "no pane; Enter opens " + out[name].baselineEnterOpened + ", no direct route to chapter list" }
              out[name].mouse4 = { inputs: null, note: "no pane; double-click opens " + out[name].baselineEnterOpened + ", no direct route to chapter list" }
              if (reader.open) key("Esc")
              if (mangaDetail.open) key("Esc")
              B.later(300, doneCb)
            })
            return
          }
          // With pane: measure keyboard (j moves to each distinct title) and mouse (click each distinct title)
          var kInputs = 0, kRes = [], cur = 0
          function kVisit(step) {
            if (step >= picks.length) {
              out[name].keyboard4 = { pane: true, inputs: kInputs, extraInputs: kInputs - (picks.length - 1), titles: kRes }
              // Reset cursor to 0 before mouse run
              while (cur > 0) { key("k"); cur-- }
              B.later(400, function() { mVisit(0) })
              return
            }
            var target = picks[step], t = B.now()
            while (cur < target.idx) { key("j"); kInputs++; cur++ }
            B.until(function() { return showing(target.id) }, 10000, function(at) {
              kRes.push({ step: step, idx: target.idx, id: target.id, inputs: kInputs, ms: at === null ? null : Math.round((at - t) * 10) / 10 })
              B.later(250, function() { kVisit(step + 1) })
            })
          }
          var mInputs = 0, mRes = []
          function mVisit(step) {
            if (step >= picks.length) {
              out[name].mouse4 = { pane: true, inputs: mInputs, extraInputs: mInputs - (picks.length - 1), titles: mRes }
              doneCb()
              return
            }
            var target = picks[step], t = B.now()
            if (step > 0) {
              var d = rowDelegate(viewObj, target.idx)
              if (d) { click(d); mInputs++ }
            }
            B.until(function() { return showing(target.id) }, 10000, function(at) {
              mRes.push({ step: step, idx: target.idx, id: target.id, inputs: mInputs, ms: at === null ? null : Math.round((at - t) * 10) / 10 })
              B.later(250, function() { mVisit(step + 1) })
            })
          }
          kVisit(0)
        })
      })
    }
    B.settle(function() {
      B.series([
        function(next) {
          testView("updates", "view.updates",
            function() { return updatesView.updates.state === "ok" && updatesView.rows.length >= 4 },
            function() { return updatesView.rows },
            function(r) { return r.mangaId },
            updatesView, next)
        },
        function(next) {
          testView("history", "view.history",
            function() { return historyView.history.state === "ok" && historyView.entries.length >= 4 },
            function() { return historyView.entries },
            function(e) { return e.mangaId },
            historyView, next)
        }
      ], function() {
        B.result("panesFlows", out)
        B.later(200, done)
      })
    })
  }]]
