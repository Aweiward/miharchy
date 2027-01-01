// The Wuffle strip, scrolled at a reading pace that builds.
// core-v meta.set {"metas":[{"scope":"global","owner":0,"key":"miharchy.webtoonWidth","value":"100"}]}
when(library, function() {
  put(window.width / 2, window.height / 2)
  read("Wuffle", 5)
  when(function() { return pages() && !!strip() && !reader.hudShown }, function() {
    roll(8.5, false)
    for (let f = 0; f < 8.5 * BEAT * 60; f++) at(f / 60 / BEAT, function() { strip().contentY += Math.min(11, 2 + f / 18) })
  })
})
