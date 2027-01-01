// The reader's Filters tab, its color filter changed with the mouse over a live page.
// core meta.set {"metas":[{"scope":"global","owner":0,"key":"miharchy.tintAlpha","value":"40"}]}
when(library, function() {
  put(window.width * 0.9, window.height * 0.62)
  read("Pepper&Carrot", 12, 0)
  when(function() { return pages() && reader.reader.page === 0 && !reader.hudShown }, function() {
    root.run("reader.settings"); reader.setPanelTab(2)
    when(function() { return root.overlay.scope === "reader-settings" }, function() {
      roll(6, true)
      ;["#ff9800", "#2962ff", "#00c853", "#704214"].forEach(function(color, b) {
        glide(b + 0.15, 0.6, function() { return spot(find(reader, function(i) { return i.modelData && i.modelData.value === color })) })
        clickAt(b + 0.9)
      })
    })
  })
})
