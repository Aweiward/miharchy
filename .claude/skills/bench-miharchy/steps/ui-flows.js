  // ui-flows: inputs (key presses + clicks, a double click counts 2) to finish a library task, and the time from the
  // last input to the result. The same steps run on the baseline tree (full-page detail only) and on a tree with the pane.
  var N = 0
  function K(t) { N++; key(t) }
  function CK(item) { N++; click(item) }
  function DC(item) { N += 2; dblclick(item) }
  function paneItem() { return B.all(keyRoot, function(i) { return i.pane === true && i.detail !== undefined })[0] || null }
  function showing(id) {
    var a = [mangaDetail], p = paneItem()
    if (p) a.push(p)
    return a.some(function(d) { return d.visible && d.detail && d.detail.mangaId === id && d.detail.state === "ok" && d.detail.chapters.length > 0 })
  }
  function idAt(i) { return libraryView.manga[i].id }
  function cell(i) { return find(libraryView, function(c) { return c.modelData && c.index === i && c.current !== undefined }) }
  function hintPart(re) { return find(hintBar, function(t) { return typeof t.text === "string" && re.test(t.text) && t.width > 0 }) }
  function reset() { while (mangaDetail.open) key("Esc"); for (var n = libraryView.cursor; n > 0; n--) key("h"); N = 0 }
  function see4(label, steps, done) {
    var res = [], i = 0
    N = 0
    function visit() {
      var id = idAt(i), t = B.now()
      steps(i)
      B.until(function() { return showing(id) }, 15000, function(at) {
        res.push({ i: i, id: id, inputs: N, ms: at === null ? null : Math.round((at - t) * 10) / 10 })
        i++
        if (i < 4) B.later(300, visit)
        else { B.result(label, { pane: !!(paneItem() && paneItem().visible), titles: res, inputs: N }); reset(); B.later(300, done) }
      })
    }
    visit()
  }
  return [[0, function() {
    B.hook()
  B.settle(function() {
    // The pane loads after the first rows; give it a moment so the flow starts from a settled window.
    B.later(2500, function() {
      var pane = !!(paneItem() && paneItem().visible)
      B.result("hasPane", pane)
      B.series([
        function(next) {
          see4("keyboard4", function(i) {
            if (pane) { if (i > 0) K("l") }
            else if (i === 0) K("Enter")
            else { K("Esc"); K("l"); K("Enter") }
          }, next)
        },
        function(next) {
          see4("mouse4", function(i) {
            if (pane) { if (i > 0) CK(cell(i)) }
            else if (i === 0) DC(cell(0))
            else { CK(hintPart(/esc back/)); DC(cell(i)) }
          }, next)
        },
        function(next) { B.later(200, done) }
      ], function() {})
    })
  })
  }]]
