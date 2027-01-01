// A manga page, then its Resume button into the reader.
when(library, function() {
  mangaDetail.openManga(manga("Pepper&Carrot").id, false)
  when(function() { return mangaDetail.open && mangaDetail.manga !== null && mangaDetail.related.state !== "loading" }, function() {
    put(window.width * 0.75, window.height * 0.8)
    roll(6, true)
    glide(0.3, 1.8, function() { return spot(button(mangaDetail, "manga.resume") || button(mangaDetail, "manga.continue")) })
    clickAt(2.9)
  })
})
