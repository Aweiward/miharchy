// Keys alone: through the grid, into a manga, and on into its pages. The tall window has one bar, so it starts a cover
// from the end.
var KEYS = tall ? [[0.5, "h"], [1, "Enter"], [2, "j"], [3, " "]] : [[1, "h"], [2, "h"], [3, "h"], [4, "Enter"], [5, "j"], [6, " "], [7, "l"]]
when(library, function() {
  start(tall ? "Wuffle" : "Adventures Into the Unknown")
  put(window.width + 40, 0)
  when(library, function() {
    roll(8.5, false)
    KEYS.forEach(function(k) { at(k[0] - 0.05, function() {
      key(k[1])
      // The manga page and the chapter load off camera.
      var ready = { "Enter": function() { return mangaDetail.open && mangaDetail.manga !== null && mangaDetail.related.state !== "loading" }, " ": pages }[k[1]]
      if (ready) { rec.paused = true; when(ready, function() { rec.paused = false }) }
    }) })
  })
})
