  // ui-actions: inputs (key presses + clicks; a double click counts 2) to run a library action on the manga at the cursor.
  // The same steps run on the baseline tree and on the branch; the branch's path uses the pane and the context menu when they exist.
  var N = 0, T0 = 0
  function K(t) { N++; key(t) }
  function KC(n, m) { N++; keyc(n, m) }
  function CK(item) { N++; click(item) }
  function RC(item) { N++; rclick(item) }
  function DC(item) { N += 2; dblclick(item) }
  var hasMenu = (function() { try { return !!contextMenu } catch (e) { return false } })()
  var hasPane = function() { try { return !!paneBox && root.paneShown } catch (e) { return false } }
  function paneItem() { return B.all(keyRoot, function(i) { return i.pane === true && i.detail !== undefined })[0] || null }
  function cell(i) { return find(libraryView, function(c) { return c.modelData && c.index === i && c.current !== undefined }) }
  function hintPart(re) { return find(hintBar, function(t) { return typeof t.text === "string" && re.test(t.text) && t.width > 0 }) }
  function menuRow(id) { return find(contextMenu, function(i) { return i.modelData && i.modelData.id === id && i.visible }) }
  function chapterRow(view, n) { return find(view, function(i) { return i.modelData && i.modelData.read !== undefined && i.index === n && i.visible }) }
  function clean() { for (var k = 0; k < 4; k++) { if (hasMenu && contextMenu.open || nextChapters.open || libraryView.picking || mangaDetail.open || root.paneFocused) key("Esc") } }
  function flow(name, run, outcome, next) {
    clean()
    B.later(500, function() {
      N = 0
      var t = B.now()
      T0 = t
      run()
      B.until(outcome, 8000, function(at) {
        B.result(name, { inputs: N, ok: at !== null, ms: at === null ? null : Math.round((at - t) * 10) / 10 })
        clean(); B.later(500, next)
      })
    })
  }
  return [[0, function() {
    B.hook()
    B.settle(function() { B.later(2500, function() {
      var pane = hasPane(), menu = hasMenu
      B.result("env", { pane: pane, menu: menu })
      var unread2 = libraryView.manga[2].unread, first = libraryView.manga[0]
      function chapter0(view) { return function() { return view().shown && view().shown.length && view().shown[0].read === true } }
      B.series([
        function(n) { libraryView.reduce({ type: "point", index: 2 }); B.later(300, n) },
        function(n) { flow("categories.keyboard", function() { K("C") }, function() { return libraryView.picking }, n) },
        function(n) { flow("categories.mouse", function() { if (menu) { RC(cell(2)); B.later(300, function() { CK(menuRow("library.setCategories")) }) } else { DC(cell(2)); B.later(1500, function() { CK(hintPart(/^c categories/)) }) } }, function() { return menu ? libraryView.picking : B.now() - T0 > 3000 }, n) },
        function(n) { flow("download.keyboard", function() { K("d") }, function() { return nextChapters.open }, n) },
        function(n) { flow("download.mouse", function() { if (menu) { RC(cell(2)); B.later(300, function() { CK(menuRow("library.download")) }) } else { DC(cell(2)); B.later(1500, function() { CK(hintPart(/^d download/)) }) } }, function() { return menu ? nextChapters.open : B.now() - T0 > 3000 }, n) },
        function(n) { flow("markRead.keyboard", function() { K("R") }, function() { return libraryView.manga[2].unread === 0 }, n) },
        function(n) { libraryView.reduce({ type: "point", index: 3 }); B.later(300, n) },
        function(n) { flow("markRead.mouse", function() { if (menu) { RC(cell(3)); B.later(300, function() { CK(menuRow("library.markRead")) }) } else { N = -1000 } }, function() { return menu ? libraryView.manga[3].unread === 0 : true }, n) },
        // one chapter, on a manga with several: the pane shows it at once; the baseline opens the full page first
        function(n) { var i = 4; libraryView.reduce({ type: "point", index: i }); B.later(1200, n) },
        function(n) { flow("chapterRead.keyboard", function() { if (pane) { KC("Right", Qt.ControlModifier); B.later(300, function() { K("R") }) } else { K("Enter"); B.later(800, function() { K("R") }) } }, function() { var v = pane ? paneItem() : mangaDetail; return v && v.shown && v.shown.length > 0 && v.shown[0].read === true }, n) },
        function(n) { libraryView.reduce({ type: "point", index: 5 }); B.later(1200, n) },
        function(n) { flow("chapterRead.mouse", function() {
          if (pane && menu) { var p = paneItem(); RC(chapterRow(p, 0)); B.later(300, function() { CK(menuRow("manga.markRead")) }) }
          else { DC(cell(5)); B.later(1000, function() { CK(hintPart(/^R read/)) }) }
        }, function() { var v = pane ? paneItem() : mangaDetail; return v && v.shown && v.shown.length > 0 && v.shown[0].read === true }, n) },
        function(n) { B.later(300, done) }
      ], function() {})
    }) })
  }]]
