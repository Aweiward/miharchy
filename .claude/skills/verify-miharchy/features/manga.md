# Manga chapter actions

The manga detail's chapter list: mark read or unread, bookmark, mark every earlier chapter read, filter and sort the list, resume, download and delete downloads, on the cursor or a `v` selection.

## Sub-features
- `R` marks the chapter under the cursor, or the `v` selection, read. Only unread chapters change; `lastPageRead` stays.
- `u` marks them unread. A chapter with a page read also goes back to `lastPageRead` 0 (Mihon's `SetReadStatus`).
- `b` bookmarks them, or removes the bookmark when every one has it (Mihon's bottom menu). A bookmarked chapter shows a star, and its title takes the star's color unless the chapter is read (`ChapterRow.qml`).
- `P` marks every chapter before the cursor in reading order read, among the chapters shown, without the one under it (Mihon's `markPreviousChapterRead`): below the cursor when the list is descending, above it when ascending. A chapter the filter hides stays as it is.
- `F` opens the filter and sort panel. Filters: unread, downloaded, bookmarked, each off, include or exclude. Sorts: by source, chapter number, upload date, alphabet. The last row, "Reset", puts the manga's choices back to the default. Choosing the current sort flips its direction; a new sort starts ascending (Mihon's `SetMangaChapterFlags`). Descending is newest first; source order breaks ties.
- The `F` panel also lists the manga's scanlators (A to Z, ignoring case) between the filters and the sorts. Enter on one excludes it (a cross) or lets it back (an empty box), saved at once to manga meta `miharchy.excludedScanlators` as a JSON list (Mihon's `ScanlatorFilterDialog`). An excluded scanlator's chapters leave the list, the next-chapter pick, and the reader's chapter list even with skip filtered off; the chapter opened stays. Save as default never touches them. The panel scrolls when the rows run past the window.
- The choices are per manga: manga meta `miharchy.chapterFilterUnread`, `chapterFilterDownloaded`, `chapterFilterBookmarked`, `chapterSort`, `chapterSortDirection`, `chapterDisplay`. The same keys in global meta are the default. "Save as default" writes the current six to global meta; "for every manga in the library" also drops those keys from every library manga (`meta.delete`), so they follow the default.
- Chapter label (#448): the `F` panel's "Chapter label" rows (kind `display`: `title`, "Source title", the source's chapter name, or `number`, "Chapter number", which shows "Chapter N") set manga meta `miharchy.chapterDisplay`. The label follows in the chapter list, Updates, History and the reader; a chapter with no number keeps its title.
- Fetch interval (#440): with Settings' "Skip manga outside their release period" on (core setting `excludeOutsideReleasePeriod`, the default), the detail shows "Next update expected YYYY-MM-DD · every N days" (", set by you" for an override) and `i` opens a field: 0 is automatic, 1–28 your own days. It sends `manga.update` with `fetchInterval`; `manga.get` answers `fetchInterval` (an override reads negative) and `nextUpdate` (ms). Off, the line and `i` go.
- Cover (#437): `e` opens a path field (absolute, `~` allowed) and Enter sets the cover (`manga.setCover`; the file lands in `<RUN>/core/data/covers/custom/<id>` and `thumbnailUrl` gains `?v=`), `E` resets it to the source's (`manga.resetCover`), `S` saves it to the "Save pages to" folder as `<manga>/<manga> - cover.<ext>`, `C` copies the image (`wl-copy --type`; stub it). The note says "Cover set" / "Cover reset to the source's".
- The header shows the chapter count, how many the filter hides, and `Start: space` or `Resume chapter N: space`. Space opens the first unread chapter in reading order among those shown (Mihon's `getNextUnread`); the reader opens it at its `lastPageRead`.
- The reader gets the chapters in the manga's chosen sort, read ascending, like Mihon's `ReaderViewModel` (`getChapterSort(manga, sortDescending = false)`), minus what the skip settings drop (`Chapters.readingOrder`, see `reader.md`). Proof: set `miharchy.chapterSort` to `uploadDate` with `core.sh api meta.set '{"metas":[{"scope":"manga","owner":<id>,"key":"miharchy.chapterSort","value":"uploadDate"}]}'`, open a chapter from the detail, wait 2 s, and log `reader.reader.chapters` ids: they follow upload date, oldest first.
- A mark read sends `track.progress` for the manga after the mark succeeds when the setting "Update trackers when marking chapters read" (`miharchy.trackOnMarkRead`) is "always", the default; "ask" checks first and asks (`y update n keep`), "never" sends nothing. With "Delete downloads marked read" on, the chapters it marks read lose their downloads (`downloads.md`).
- `a` on a manga not in the library first looks for possible duplicates (Mihon's `GetDuplicateLibraryManga`, `Browse.duplicates`): library manga whose title contains this one's, ignoring case, from the library the window already loaded. With any, a panel lists them (scope `manga-duplicates`): Enter or a double click opens one, `M` migrates it to this manga (`migrateView.startWith`, straight to the confirm; Esc there closes), `a` adds anyway, Esc cancels. Its hint line takes clicks. Fixture: put WeebCentral's "One Piece (Color)" in the library, open WeebCentral's "One Piece" with `mangaDetail.openManga(id, true)`, press `a`.
- Every mark and bookmark goes through `Main.qml` `markChapters(chapters, action, mangaIds)` (`window/Chapters.js` builds the payloads), which reloads the detail of a manga in `mangaIds`, Updates and the Library (its unread badge and bookmarked filter).
- `d` downloads the chapter under the cursor or the selection; `x` asks first and the second `x` deletes the downloads (`window/Downloads.js`).
- `v` starts a range, `A` selects every shown chapter and `I` inverts (`mangaDetail.selectedCount`; `picked` holds the ids after `A` or `I`).
- `o` opens the manga's page on the source's site with `xdg-open` (Mihon's WebView); `y` copies the link with `wl-copy -- <url>` (Mihon's Share) and the hint starts with "Link copied". The link is `realUrl` in core's `manga.get`; without one the hint says the server has no link. Stub both commands on `PATH` (see `reader.md`).
- `Y` copies the manga's title with `wl-copy -- <title>` ("Title copied"); `/` opens Browse's global search for the title (Mihon's title long press and tap). `BrowseView.searchEverywhere` loads the sources first when Browse has not shown yet. Esc there goes back to the source list, not to the manga.
- `n` opens the notes editor (Mihon's `MangaNotesScreen`): Enter saves to manga meta `miharchy.notes`, Shift+Enter starts a new line, Esc drops the edit. The manga screen shows the notes under the description, rendered as Markdown. The driver's `key()` cannot send Shift; send real keys to the focused field with `vMouse.keyClick(Qt.Key_Return, Qt.ShiftModifier, -1)` and `vMouse.keyClickChar("x", Qt.NoModifier, -1)`. Sync carries them (`sync.md`).
- `U` opens the download menu (Mihon's `DownloadDropdownMenu`, `Chapters.DOWNLOADS`): next chapter, next 2, 5, 10, 25, next N with a typed number (Enter on that row opens a field; anything but a whole number above 0 shows "Type a whole number above 0"), unread, bookmarked. `Chapters.toDownload`: "next N" tops up, as the Library's `d` menu (`downloads.md`): of the first N unread in reading order by the filters and excluded scanlators (the downloaded filter and Downloaded only are ignored), those not on disk and not in the queue, so a chapter on disk or queued counts toward N (Mihon takes the next N not on disk). Unread and bookmarked follow `MangaViewModel`: chapters not on disk and not in the queue, never an excluded scanlator's, and only those the filters show while skip filtered is on. A row with nothing to queue says "Nothing to download"; otherwise the menu closes. The menu opens on the row chosen last (global meta `miharchy.downloadMenuManga`, e.g. `next2`): log `mangaDetail.downloadsCursor` after a second `U`. Proof: stop the downloader, then log `downloadsView.queue.items` chapter ids after each row; set the field's text (`find(mangaDetail, function(i) { return i.cursorPosition !== undefined && i.width > 0 })`) before Enter.

## How to get to it (user POV)
Library → `Enter` on a manga.

## Driving it with drive.sh
On the core seed, give one chapter a page read first, so `u` has a reset to do:
```sh
.claude/skills/verify-miharchy/scripts/core.sh api chapter.update '{"ids":[<2nd chapter id>],"lastPageRead":3}'
```
```js
[
  [5000, function() { key("Enter") }],
  [4000, function() { log("before", mangaDetail.detail.chapters.slice(0, 4)); log("badge", root.connection.manga.filter(function(m) { return m.id === mangaDetail.detail.mangaId })[0].unread); key("R") }],
  [3000, function() { log("after-R", mangaDetail.detail.chapters[0].read); key("j"); key("j"); key("P") }],
  [3000, function() { log("badge-after-P", root.connection.manga.filter(function(m) { return m.id === mangaDetail.detail.mangaId })[0].unread); key("k"); key("v"); key("k"); key("u") }],
  [3000, function() { log("after-u", mangaDetail.detail.chapters.slice(0, 4)); grab("manga-marked") }],
  [500,  function() { done() }]
]
```
Read back: `.claude/skills/verify-miharchy/scripts/core.sh api chapter.list '{"mangaIds":[<manga id>]}' | jq -c '[.chapters[] | [.id, .isRead, .lastPageRead, .lastReadAt, .sourceOrder]]'`, and `unreadCount` in `library.list`.

Bookmark, filter, sort and resume. The panel rows run unread, downloaded, bookmarked, one row per scanlator (the seeded MangaDex manga have at least one), by source, by number, by upload date, by alphabet, the two chapter label rows, save as default, save as default for every manga, reset, so count the `j` presses from `mangaDetail.optionRows`. Indexes of `mangaDetail.shown` are what the cursor sees; `mangaDetail.optionRows` shows the choices:
```js
[
  [5000, function() { key("Enter") }],
  [4000, function() { log("resume", mangaDetail.resume); key("j"); key("b") }],
  [3000, function() { log("bookmarks", mangaDetail.detail.chapters.map(function(c) { return [c.id, c.bookmarked] })); key("F"); key("Enter") }],
  [1500, function() { log("unread-only", mangaDetail.shown.map(function(c) { return c.id })); grab("filter"); key("Enter"); key("Enter"); for (var n = mangaDetail.optionRows.map(function(r) { return r.id }).indexOf("uploadDate"); n > 0; n--) key("j"); key("Enter") }],
  [1500, function() { log("by-date-asc", mangaDetail.shown.map(function(c) { return c.id })); key("Enter") }],
  [2500, function() { key("Esc"); key(" ") }],
  [5000, function() { log("reader", [reader.reader.chapters[reader.reader.index].id, reader.reader.page]); key("Esc") }],
  [1500, function() { done() }]
]
```
Read back: `.claude/skills/verify-miharchy/scripts/core.sh api manga.get '{"id":<id>}' | jq -c '{meta: .manga.meta, chapters: [.manga.chapters[] | [.id, .isBookmarked, .isRead]]}'` and `core.sh api meta.get '{"scope":"global"}' | jq -c '[.metas[] | select(.key | startswith("miharchy.chapter"))]'`. Run the window a second time to see the choices come back from meta.

Label, interval and cover, run on 2026-12-12 on a local-source manga in the library (the text fields are the child of `mangaDetail` with `activeFocus` and `cursorPosition`):
```js
[
 [5000, function() { mangaDetail.openManga(<id>, false) }],
 [3000, function() { key("F") }],
 [800, function() { var rows = mangaDetail.optionRows.map(function(r) { return r.kind + ":" + r.id }), t = rows.indexOf("display:number"); while (mangaDetail.optionsCursor !== t) key(mangaDetail.optionsCursor < t ? "j" : "k"); key("Enter") }],
 [1200, function() { log("display", mangaDetail.prefs.chapterDisplay); key("Esc") }],
 [1200, function() { key("i") }],
 [800, function() { find(mangaDetail, function(i) { return i.cursorPosition !== undefined && i.activeFocus }).text = "3"; key("Enter") }],
 [2500, function() { log("interval", mangaDetail.note); grab("interval"); key("e") }],
 [800, function() { find(mangaDetail, function(i) { return i.cursorPosition !== undefined && i.activeFocus }).text = "<an image path>"; key("Enter") }],
 [2500, function() { log("cover", mangaDetail.note); key("E") }],
 [2500, function() { log("reset", mangaDetail.note); done() }]
]
```
It logged `display "number"`, "Interval saved", "Cover set", "Cover reset to the source's"; `manga.get` read `fetchInterval` -3 with `nextUpdate` 3 days ahead and `thumbnailUrl` back to `/api/cover/<id>`; the capture showed "Next update expected 2026-12-15" with "every 3 days, set by you" and "Chapter 3" rows.

## Gotchas
- `optionRows` ids repeat across kinds (`sort:number`, `display:number`): match `kind` and `id`.
- `grab()` saves asynchronously; a `done()` in the same step quits before the file is written.
- `chapter.update` stamps `lastReadAt` whenever the body carries `lastPageRead` and no `isRead: false`, which puts the chapter in History. So `u` resets only chapters with a page read; a mark read never sends `lastPageRead`.
- Core does not clamp `lastPageRead` to the page count, so a seed needs no page fetch.
- A scratch core has no tracker logged in, so `track.progress` skips every track and answers them unchanged; prove the push with the logging proxy (SKILL.md, Live updates), not a tracker.
- The date sort needs a manga whose upload dates run out of source order: compare `uploadDate` with `sourceOrder` in `chapter.list` before you pick one.
- A `grab()` followed in the same step by keys that open another manga captures the next screen, not this one.
- The chapter choices load after the detail opens, so a capture right after `Enter` can show the default order for a moment.
