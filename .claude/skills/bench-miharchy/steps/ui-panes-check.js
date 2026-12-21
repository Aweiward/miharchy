  // ui-panes-check: verifies the shared detail pane, breakpoints, Enter full page, and right-click menus
  // on Updates and History in the real window.
  return [[0, function() {
    B.hook()
    var R = []
    function ok(name, cond, detail) { R.push({ name: name, pass: !!cond, detail: detail === undefined ? "" : detail }) }
    function pane() { return B.all(keyRoot, function(i) { return i.pane === true && i.detail !== undefined })[0] || null }
    function rowDel(viewItem, idx) { return find(viewItem, function(c) { return c.modelData && c.index === idx && c.current !== undefined }) }
    function wait(test, cb) { B.until(test, 5000, function(at) { cb(at !== null) }) }
    var CTRL = Qt.ControlModifier, SHIFT = Qt.ShiftModifier
    var W = root.windowWidth, mode = W >= 1000 ? "docked" : W >= 700 ? "drawer" : "none"

    function checkView(label, viewCmd, viewObj, readyFn, idFn, next) {
      var steps = [
        function(n) { root.run(viewCmd); wait(readyFn, function(r) { ok(label + ": loaded", r); B.later(300, n) }) },
        function(n) { ok(label + ": mode " + mode + " pane " + (mode === "docked" ? "shown" : "hidden"), root.paneShown === (mode === "docked"), root.paneShown); n() }
      ]
      if (mode === "drawer") steps = steps.concat([
        function(n) { key("p"); B.later(350, n) },
        function(n) { ok(label + ": p opens drawer", root.paneShown); n() }
      ])
      if (mode !== "none") steps = steps.concat([
        function(n) {
          var id0 = idFn(0)
          wait(function() { var p = pane(); return !!(p && p.detail && p.detail.mangaId === id0 && p.detail.state === "ok") }, function(r) {
            ok(label + ": pane shows cursor manga 0", r, id0)
            n()
          })
        },
        function(n) {
          key("j")
          var id1 = idFn(1)
          wait(function() { var p = pane(); return !!(p && p.detail && p.detail.mangaId === id1 && p.detail.state === "ok") }, function(r) {
            ok(label + ": pane follows cursor move j", r, id1)
            n()
          })
        },
        function(n) { keyc("Right", CTRL); B.later(200, n) },
        function(n) { ok(label + ": Ctrl+Right focuses pane", root.paneFocused); keyc("Left", CTRL); B.later(200, n) },
        function(n) { ok(label + ": Ctrl+Left returns focus", !root.paneFocused); key("Enter"); B.later(400, n) },
        function(n) { ok(label + ": Enter opens full page", mangaDetail.open && mangaDetail.detail.mangaId === idFn(1)); key("Esc"); B.later(300, n) },
        function(n) { ok(label + ": Esc closes full page", !mangaDetail.open); n() }
      ])
      if (mode === "drawer") steps = steps.concat([
        function(n) { key("p"); B.later(300, n) },
        function(n) { ok(label + ": p closes drawer", !root.paneShown); n() }
      ])
      if (mode === "none") steps = steps.concat([
        function(n) { key("i"); key("p"); B.later(200, n) },
        function(n) { ok(label + ": i and p keep pane hidden below 700 px", !root.paneShown); key("Enter"); B.later(400, n) },
        function(n) { ok(label + ": Enter still opens full page below 700 px", mangaDetail.open); key("Esc"); B.later(250, n) }
      ])
      steps = steps.concat([
        function(n) {
          var d = rowDel(viewObj, 0)
          ok(label + ": row 0 exists", !!d)
          if (!d) return n()
          rclick(d)
          B.later(250, function() {
            ok(label + ": right-click opens context menu", contextMenu.open, contextMenu.kind)
            key("Esc")
            B.later(200, n)
          })
        },
        function(n) {
          keyc("F10", SHIFT)
          B.later(250, function() {
            ok(label + ": Shift+F10 opens context menu", contextMenu.open, contextMenu.kind)
            key("Esc")
            B.later(200, n)
          })
        }
      ])
      B.series(steps, next)
    }

    B.settle(function() {
      B.series([
        function(n) {
          checkView("updates", "view.updates", updatesView,
            function() { return updatesView.updates.state === "ok" && updatesView.rows.length >= 2 },
            function(i) { return updatesView.rows[i] ? updatesView.rows[i].mangaId : -1 }, n)
        },
        function(n) {
          checkView("history", "view.history", historyView,
            function() { return historyView.history.state === "ok" && historyView.entries.length >= 2 },
            function(i) { return historyView.entries[i] ? historyView.entries[i].mangaId : -1 }, n)
        }
      ], function() {
        var bad = R.filter(function(r) { return !r.pass })
        B.result("panesCheck", { size: W + "x" + keyRoot.height, mode: mode, total: R.length, failed: bad.length, failures: bad })
        B.later(200, done)
      })
    })
  }]]
