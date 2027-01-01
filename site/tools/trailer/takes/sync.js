// Sync in the rail, against the phone backup in the sync folder.
// core meta.set {"metas":[{"scope":"global","owner":0,"key":"miharchy.syncFolder","value":"@RUN@/folder"}]}
when(library, function() {
  put(window.width * 0.45, window.height * 0.7)
  roll(8.5, true)
  glide(0.2, 1.3, function() { return spot(button(navRail, "sync.now")) })
  clickAt(1.9)
  at(2.6, function() { glides = []; })
  glide(3, 1.2, function() { return { x: window.width * 0.8, y: window.height * 0.86 } })
})
