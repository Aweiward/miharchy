  // ui-hints: the clickable parts of the hint bar on the Library and on the full page.
  return [[0, function() {
    B.hook()
    B.settle(function() { B.later(1500, function() {
      function parts() { return B.all(hintBar, function(t) { return typeof t.text === "string" && t.width > 0 && t.visible }).map(function(t) { return t.text }) }
      B.result("library", parts())
      libraryView.reduce({ type: "point", index: 4 })
      key("Enter")
      B.later(1500, function() { B.result("fullPage", parts()); key("Esc"); B.later(300, done) })
    }) })
  }]]
