// Browse: a search of every source, typed in the field at the top. The five titles it finds leave the library first,
// as they would be new to someone who searches for them.
var FOUND = ["Pepper&Carrot", "MiniFantasyTheater", "The Magic of Christmas", "Pepper and SuperFlu", "Trophy Hunting"]
when(library, function() {
  Session.send(root.config, { route: "manga.update", body: { ids: FOUND.map(function(t) { return manga(t).id }), inLibrary: false } }, function() {
    root.run("view.browse")
    when(function() { return browseView.src.state === "ok" }, function() {
      root.run("global.search")
      when(function() { return browseView.editing === "global" }, function() {
        roll(8.5, false)
        type(0.2, 1.5, "revoy")
        at(1.95, function() { vMouse.keyClick(Qt.Key_Return, Qt.NoModifier, -1) })
        at(4, function() { key("l") }); at(5, function() { key("j") }); at(6, function() { key("l") })
      })
    })
  })
})
