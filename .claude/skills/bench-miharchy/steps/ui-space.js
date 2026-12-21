  // ui-space: does Space on a given manga open the reader? Same step on the baseline and on the branch.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var out = []
      function one(i, n) {
        libraryView.reduce({ type: "point", index: i })
        B.later(200, function() {
          var m = libraryView.manga[i]
          key("Space")
          B.until(function() { return reader.open }, 6000, function(at) {
            var o = at !== null
            out.push({ i: i, id: m.id, unread: m.unread, opened: o })
            if (o) { key("Esc"); B.until(function() { return !reader.open }, 4000, function() { B.later(600, n) }) } else B.later(300, n)
          })
        })
      }
      var idx = [0, 1, 2, 5, 3], k = 0
      function next() { if (k >= idx.length) { B.result("space", out); B.later(300, done); return } one(idx[k++], next) }
      next()
    })
  }]]
