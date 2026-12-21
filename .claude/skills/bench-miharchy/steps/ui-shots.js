  // ui-shots: the library, then the first manga, as the window draws them at the output's size.
  return [[0, function() {
    B.hook()
  B.settle(function() {
    B.later(3000, function() {
      var size = keyRoot.width + "x" + keyRoot.height
      B.result("size", size)
      grab("library")
      B.later(800, function() {
        var pane = B.all(keyRoot, function(i) { return i.pane === true && i.detail !== undefined })[0]
        B.result("pane", !!(pane && pane.visible))
        key("Enter")
        B.later(2500, function() {
          grab("detail")
          B.later(800, function() { key("Esc"); B.later(500, done) })
        })
      })
    })
  })
  }]]
