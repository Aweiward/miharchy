// The strongest Pepper&Carrot pages in the real reader, a beat and a half of each, cut together in one clip.
// core meta.set {"metas":[{"scope":"global","owner":0,"key":"miharchy.pageFit","value":"width"},{"scope":"global","owner":0,"key":"miharchy.showPageNumber","value":"false"}]}
var PAGES = [[37, 0], [37, 3], [25, 2], [34, 5], [12, 1], [29, 5], [33, 1], [37, 7]]
function shot(n) {
  if (n === PAGES.length) { root.v.beats = 0; rec.paused = false; return }
  rec.paused = true
  if (reader.open) root.closeOverlays()
  read("Pepper&Carrot", PAGES[n][0], PAGES[n][1])
  var want = function() { return pages() && reader.reader.page === PAGES[n][1] && !reader.hudShown }
  when(want, function() {
    if (n === 0) roll(1.5 * PAGES.length + 1, false)
    rec.paused = false
    at(1.5 * (n + 1), function() { shot(n + 1) })
  })
}
when(library, function() { put(window.width / 2, window.height / 2); shot(0) })
