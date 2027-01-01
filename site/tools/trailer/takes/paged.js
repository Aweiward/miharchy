// The paged reader with two-page spreads: turns on the beat, then the pointer wakes the HUD and drags the scrubber.
// core meta.set {"metas":[{"scope":"global","owner":0,"key":"miharchy.dualPageView","value":"wide"}]}
function track() { return find(reader, function(i) { return i.ratio !== undefined && i.shownPage !== undefined }) }
when(library, function() {
  put(window.width * 0.5, window.height * 0.45)
  read("Pepper&Carrot", 37, 0)
  when(function() { return pages() && reader.reader.page === 0 && !reader.hudShown }, function() {
    roll(8.5, false)
    for (let b = 1; b < 4; b++) at(b - 0.05, function() { key(" ") })
    at(3.5, function() { pointer.visible = true })
    glide(3.5, 0.7, function() { return { x: window.width * 0.62, y: window.height - 24 } })
    glide(4.7, 0.5, function() { return spot(track(), track().ratio) })
    at(5.3, function() { hold(true) })
    glide(5.4, 2, function() { return spot(track(), 0.04) })
    at(7.6, function() { hold(false) })
  })
})
