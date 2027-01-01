// The Library: the pointer finds a cover, its Resume banner slides up, a click moves the docked pane to it.
when(library, function() {
  start("Pepper&Carrot")
  put(window.width * 0.62, window.height + 30)
  when(library, function() {
    roll(8.5, true)
    glide(0.4, 1.5, function() { return spot(cover("Wuffle"), 0.5, 0.45) })
    glide(2.4, 1.1, function() { return spot(cover("First Woman"), 0.5, 0.45) })
    clickAt(3.9)
    glide(5, 1.1, function() { return spot(cover(tall ? "Wuffle" : "Adventures Into the Unknown"), 0.5, 0.45) })
    clickAt(6.4)
  })
})
