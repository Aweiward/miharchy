  // ui-check: drives the library's pane, context menu, selection, docked filter and the old keys in the real window,
  // and logs each check as pass or fail. Not a gate: a proof that the interactions work at the window's size.
  return [[0, function() {
    B.hook()
    var R = []
    function ok(name, cond, detail) { R.push({ name: name, pass: !!cond, detail: detail === undefined ? "" : detail }) }
    function pane() { return B.all(keyRoot, function(i) { return i.pane === true && i.detail !== undefined })[0] || null }
    function cell(i) { return find(libraryView, function(c) { return c.modelData && c.index === i && c.current !== undefined }) }
    function idAt(i) { return libraryView.manga[i].id }
    function loaded(id) { var p = pane(); return !!(p && p.detail && p.detail.mangaId === id && p.detail.state === "ok") }
    function wait(test, cb) { B.until(test, 4000, function(at) { cb(at !== null) }) }
    var CTRL = Qt.ControlModifier, SHIFT = Qt.ShiftModifier
    var W = root.windowWidth, mode = W >= 1000 ? "docked" : W >= 700 ? "drawer" : "none"
    var many = -1, drawerWas = false
    var steps = [
      function(n) { B.later(300, n) },
      function(n) { ok("mode " + mode + " at " + W + " px: pane " + (mode === "docked" ? "shown" : "hidden"), root.paneShown === (mode === "docked")); n() },
      // find a manga with 3 or more chapters for the chapter cursor checks
      function(n) {
        var i = 0
        function probe() {
          if (i >= 14) { n(); return }
          var id = idAt(i)
          if (mode === "none") { n(); return }
          if (mode === "drawer" && !root.paneShown) { key("p") }
          wait(function() { return loaded(id) }, function() {
            var p = pane()
            if (p && p.shown.length >= 3) { many = i; n(); return }
            i++; key("l"); B.later(250, probe)
          })
        }
        probe()
      },
      function(n) { ok("a manga with 3+ chapters found", many >= 0 || mode === "none", many); n() }
    ]
    if (mode !== "none") steps = steps.concat([
      function(n) { ok("pane focus starts on the grid", !root.paneFocused); keyc("Right", CTRL); B.later(200, n) },
      function(n) { ok("Ctrl+Right focuses the pane", root.paneFocused); key("j"); B.later(150, n) },
      function(n) { ok("j in the pane moves the chapter cursor", pane().cursor === 1, pane().cursor); key("k"); B.later(150, n) },
      function(n) { ok("k in the pane moves it back", pane().cursor === 0); key("j"); B.later(150, n) },
      function(n) { grab("pane-focus"); B.later(300, n) },
      function(n) { keyc("Left", CTRL); B.later(200, n) },
      function(n) { ok("Ctrl+Left returns focus to the grid", !root.paneFocused); key("Enter"); B.later(400, n) },
      function(n) { ok("Enter on the grid opens the full page", mangaDetail.open); key("Esc"); B.later(300, n) },
      function(n) { ok("Esc from the full page returns to the grid", !mangaDetail.open && !root.paneFocused); ok("the pane kept its chapter cursor", pane() && pane().cursor === 1, pane() && pane().cursor); n() },
      function(n) { keyc("Right", CTRL); B.later(150, n) },
      function(n) { key("Enter"); wait(function() { return reader.open }, function(o) { ok("Enter in the pane opens the reader", o); n() }) },
      function(n) { key("Esc"); wait(function() { return !reader.open }, function(c) { ok("Esc closes the reader", c); B.later(500, n) }) },
      function(n) { ok("the pane is still shown after the reader", root.paneShown); key("Esc"); B.later(200, n) },
      function(n) { ok("Esc in the pane returns focus to the grid", !root.paneFocused); n() },
      function(n) { key("i"); B.later(300, n) },
      function(n) { ok("i toggles the pane (" + (mode === "docked" ? "off" : "drawer closed") + ")", !root.paneShown); key("i"); B.later(300, n) },
      function(n) { ok("i again brings it back", root.paneShown); n() }
    ])
    if (mode === "docked") steps = steps.concat([
      function(n) {
        var s = find(keyRoot, function(i) { return i.cursorShape === Qt.SplitHCursor })
        ok("the splitter exists", !!s)
        if (!s) { n(); return }
        var before = paneBox.width
        drag(s, 3, 100, -97, 100)
        B.later(300, function() { ok("dragging the left edge 100 px left widens the pane", paneBox.width > before + 80, before + " -> " + paneBox.width); n() })
      }
    ])
    steps = steps.concat([
      // right-click and keyboard menu on a cover
      function(n) { rclick(cell(3)); B.later(250, n) },
      function(n) { ok("right click on a cover opens the context menu", contextMenu.open); grab("menu-cover"); B.later(500, function() { key("Esc"); B.later(200, n) }) },
      function(n) { ok("Esc closes the menu", !contextMenu.open); keyc("F10", SHIFT); B.later(250, n) },
      function(n) { ok("Shift+F10 opens the menu", contextMenu.open); for (var k = 0; k < 14 && contextMenu.rows[contextMenu.cursor].id !== "library.select"; k++) key("j"); key("Enter"); B.later(300, n) },
      function(n) { ok("menu row Select selects the manga", libraryView.selected.length === 1 && !contextMenu.open, libraryView.selected.length + " rows=" + JSON.stringify(contextMenu.rows.map(function(r) { return r.id || "-" })) + " cursor=" + contextMenu.cursor); n() },
      function(n) { var c = cell(5); ok("cells 4 and 5 exist", !!c && !!cell(4), !!c + "," + !!cell(4)); clickWith(c, undefined, undefined, Qt.LeftButton, CTRL); B.later(200, n) },
      function(n) { ok("Ctrl+click adds a manga to the selection", libraryView.selected.length === 2, libraryView.selected.length); clickWith(cell(4), undefined, undefined, Qt.LeftButton, SHIFT); B.later(200, n) },
      function(n) { ok("Shift+click selects the range", libraryView.selected.length >= 3, libraryView.selected.length + " cursor=" + libraryView.cursor + " sel=" + JSON.stringify(libraryView.selected)); grab("selection-bar"); B.later(500, function() { key("Esc"); B.later(200, n) }) },
      function(n) { ok("Esc clears the selection", libraryView.selected.length === 0); n() },
      function(n) { hover(cell(2)); B.later(400, n) },
      function(n) {
        var c = find(libraryView, function(t) { return typeof t.text === "string" && t.text.indexOf("Continue") === 0 && t.visible })
        ok("hover reveals Continue on a cover with unread chapters", !!c || libraryView.manga[2].unread === 0, !!c)
        hover(cell(2), -50, -50); B.later(200, n)
      },
      // F: docked panel
      function(n) { key("F"); B.later(400, n) },
      function(n) { ok("F opens the sort and filter panel", libraryView.optionsOpen); ok("panel is " + (mode === "docked" ? "docked" : "a popup"), root.optionsDocked === (mode === "docked" && root.paneShown), root.optionsDocked); grab("filter-" + mode); B.later(500, function() { key("Esc"); B.later(300, n) }) },
      function(n) { ok("Esc closes the panel and the pane is back", !libraryView.optionsOpen && (mode !== "docked" || root.paneShown)); n() },
      // the old keys
      function(n) { key("v"); ok("v selects", libraryView.selected.length === 1); key("A"); ok("A selects all", libraryView.selected.length === libraryView.manga.length); key("I"); ok("I inverts", libraryView.selected.length === 0); key("v"); key("Esc"); ok("Esc clears", libraryView.selected.length === 0); n() },
      function(n) { key("/"); ok("/ starts the search", libraryView.editing); key("Esc"); ok("Esc ends it", !libraryView.editing); n() },
      function(n) { key("L"); ok("L shows the list", libraryView.listed); key("L"); ok("L shows the grid again", !libraryView.listed); n() },
      function(n) { var c0 = libraryView.cursor; key("l"); ok("l moves right", libraryView.cursor === c0 + 1); key("h"); ok("h moves left", libraryView.cursor === c0); n() },
      function(n) { key("Enter"); B.later(300, function() { ok("Enter opens the full page (old behavior)", mangaDetail.open); key("Esc"); B.later(200, n) }) }
    ])
    if (mode === "drawer") steps = steps.concat([
      function(n) { drawerWas = root.paneShown; key("p"); B.later(400, n) },
      function(n) { ok("p toggles the drawer", root.paneShown === !drawerWas, drawerWas + " -> " + root.paneShown); if (!root.paneShown) key("p"); B.later(500, n) },
      function(n) { ok("the drawer shows the pane", root.paneShown); grab("drawer"); B.later(500, n) }
    ])
    if (mode === "none") steps = steps.concat([
      function(n) { key("i"); key("p"); B.later(200, n) },
      function(n) { ok("i and p do nothing below 700 px", !root.paneShown); n() }
    ])
    B.series(steps, function() {
      var bad = R.filter(function(r) { return !r.pass })
      B.result("check", { size: W + "x" + keyRoot.height, mode: mode, total: R.length, failed: bad.length, failures: bad, all: R })
      B.later(300, done)
    })
  }]]
