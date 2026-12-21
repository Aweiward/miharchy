# Code Map: Reader HUD, Updates & History Panes

Mapped directly on `bae86ec` in `/home/ethos/.cache/miharchy-bench/trees/ui-work`.

## Reader

| Surface / Responsibility | Files | Key Symbols / Details |
|---|---|---|
| Reader state & pure logic | `window/Reader.js` | `open`, `reduce`, `action`, `tapZone`, `wheel`, `spread`, `place`, `panelRows`, `PANEL_KEYS`, `bookmarkPayload`, `modePayload`, `savePayload`, `pageTarget`, `saveCommand`, `copyCommand`, `indicator`, `nativeChapter` |
| Reader UI, QML view & native host | `window/ReaderView.qml` | `pagesLayer` (`pager` Flickable with 6 `slots` `ServerImage`s; `strip` ListView with `ServerImage` delegates), `pageSurface` (dynamically loaded `MiharchyNative.PageSurface`), `MouseArea` (tap zones, drag pan/scroll, wheel), settings panel `Rectangle` (`panelOpen`, `panelCursor`), bottom status text lines (`incognitoMark`, chapter/bookmark/note text at bottom-left, `Reader.indicator` at bottom-right), go-to-page `Rectangle` (`editing`, `pageField`) |
| Native page surface | `native/src/pagesurface.h`, `native/src/pagesurface.cpp` | `PageSurface`: `open()`, `setLayout()` (paged), `placeStrip()` + `follow()` (strip), `retry()`, `preload()`, `pageShown()`, `blankInView()`. `ReaderView.jump(page)` updates `reader.page` -> `shown` -> `nativeShow()` -> `setLayout()` (paged) or `strip.positionViewAtIndex()` -> `placeStrip()` (strip). |
| Top bar / bottom bar / HUD | None today (`ReaderView.qml` only draws static bottom-left chapter/bookmark/note text and bottom-right `Reader.indicator` text permanently over the bottom edge; no top bar, no bottom bar, no scrubber, no chapter list inside reader, no auto-hide) | |
| Settings panel (`s`) | `window/ReaderView.qml` (lines 1365-1452), `window/Reader.js` (`PANEL_KEYS`, `panelRows`), `window/Overlays.js` (`reader.panelOpen ? "reader-settings" : "reader"`) | Overlay scope `reader-settings`, keys `j`/`k`/`Up`/`Down`, `Enter`/`Space`, `Esc`/`Backspace`/`s`/`q` |
| Chapter list from reader | Not reachable inside reader today. User must press `Esc`/`q` (`reader.close`) to return to `MangaDetail` (or Updates/History) to see chapters. | |
| Bookmarks in reader | `window/ReaderView.qml` (`run("reader.bookmark")`), `window/Reader.js` (`bookmarkPayload`), `window/Commands.js` (`reader.bookmark` = `b`) | Keyboard only (`b`), no clickable button |
| Tap zones & pointer | `window/ReaderView.qml` (lines 1295-1348), `window/Reader.js` (`TAP_LAYOUTS`, `tapZone`, `wheel`) | `MouseArea` covers `parent`, handles click/doubleClick -> `tap(x, y)`, drag -> pan/scroll, wheel -> scroll/turn/Ctrl+zoom. No right-click handler (`acceptedButtons` defaults to LeftButton). |
| Save / copy / set as cover | `window/ReaderView.qml` (`pageAction`, `shownImage`, `pageFile`, `pageProcess`), `window/Reader.js` (`pageTarget`, `saveCommand`, `copyCommand`), `window/MangaDetail.qml` (`setCover`, `sendCover`), `window/Browse.js` (`setCoverPayload` -> `{ route: "manga.setCover", body: { id, path } }`) | `S` saves page, `Y` copies page; set-as-cover exists on `MangaDetail` (`manga.setCover`) via core route `manga.setCover`, not yet wired in reader |
| Key bindings & overlay stack | `window/Commands.js`, `window/Overlays.js`, `window/Main.qml` (`handleKey`, `handleRelease`, `run`) | Context menu (`ContextMenu.qml`) currently sits under `ReaderView` in `Main.qml` (line 1456 vs 1469). |

### Every existing reader key binding (`window/Commands.js`)

Scope `reader`:
- `Esc`, `q` -> `reader.close` (Close the reader)
- `r` -> `reader.retry` (Load again)
- `o` -> `reader.openWeb` (Open the chapter in the browser)
- `y` -> `reader.copyLink` (Copy the chapter's link)
- `b` -> `reader.bookmark` (Bookmark or unbookmark the chapter)
- `S` -> `reader.savePage` (Save the page to Pictures)
- `Y` -> `reader.copyPage` (Copy the page image)
- `h`, `Left` -> `reader.left` (Page to the left)
- `l`, `Right` -> `reader.right` (Page to the right)
- `Space` -> `reader.next` (Next page)
- `j`, `Down` -> `reader.down` (Scroll down)
- `k`, `Up` -> `reader.up` (Scroll up)
- `PageDown` -> `reader.pageDown` (Next page)
- `PageUp` -> `reader.pageUp` (Previous page)
- `d` -> `reader.halfDown` (Half a view down)
- `u` -> `reader.halfUp` (Half a view up)
- `m` -> `reader.mode` (Next reading mode)
- `]` -> `reader.nextChapter` (Next chapter)
- `[` -> `reader.previousChapter` (Previous chapter)
- `Home` -> `reader.first` (First page)
- `End` -> `reader.last` (Last page)
- `g` -> `reader.goto` (Go to page)
- `z` -> `reader.fit` (Next page fit)
- `+`, `=` -> `reader.zoomIn` (Zoom in / wider strip / faster auto-scroll)
- `-` -> `reader.zoomOut` (Zoom out / narrower strip / slower auto-scroll)
- `0` -> `reader.zoomReset` (Reset zoom / default strip width)
- `s` -> `reader.settings` (Reader settings)
- `x` -> `reader.shiftPairs` (Shift two-page pairs by one page)
- `p` -> `reader.pause` (Hold to pause auto-scroll; release handled in `Main.qml` `handleRelease`)
- `a` -> `reader.autoScroll` (Auto-scroll on or off)
- `O` -> `reader.original` (Original pages on or off)
- `c` -> `reader.catchUpContinue` (Continue this manga on Catch-up stop)
- `n` -> `reader.catchUpNext` (Next manga in Up next on Catch-up stop)
- Global keys active in reader: `1`-`5` (`view.*`), `f` (`window.fullscreen`), `:` (`palette.open`), `Q` (`window.restart`)
- Editing prefix `reader` (go-to-page field): `Enter` -> `reader.commit`, `Esc` -> `reader.cancel`

Scope `reader-settings`:
- `Esc`, `Backspace`, `s`, `q` -> `reader.settingsClose`
- `k`, `Up` -> `reader.settingsUp`
- `j`, `Down` -> `reader.settingsDown`
- `Enter`, `Space` -> `reader.settingsChoose`

## Updates, History & Detail Pane

| Area | Files | How it works today |
|---|---|---|
| Updates view | `window/UpdatesView.qml`, `window/Updates.js`, `window/Main.qml` | `UpdatesView` fills the whole content area (`anchors.fill: parent`). Rows are grouped by day (`updates.rows`: `{ id, mangaId, title, chapter, cover, date, read, bookmarked, downloaded, failed, header }`). `Enter` (`updates.open`) or double-click calls `Updates.enter(rows[cursor])`: opens `mangaDetail` (`openManga(mangaId)`) ONLY on failed rows, and opens the **reader directly** (`openChapter(mangaId, chapterId)`) on normal update rows! There is no way to open the manga's chapter list directly from a normal update row (no `openManga` binding, no pane, no right-click menu). |
| History view | `window/HistoryView.qml`, `window/History.js`, `window/Main.qml` | `HistoryView` fills the whole content area (`anchors.fill: parent`). Rows are `entries` (`{ mangaId, chapterId, title, chapter, cover, at, page, pages, read }`). `Enter` (`history.open`) or double-click calls `open(entry)` which fetches `Browse.detail` and emits `resume` -> opens the **reader directly**! There is no manga detail pane, no full-page open, and no right-click menu. |
| Library detail pane | `window/Pane.js`, `window/Main.qml` (`paneBox`, `paneLoader`, `paneDetail`, `paneState`, `paneShown`, `paneTarget`, `paneDebounce`), `window/MangaDetail.qml` (`pane: true`), `window/Overlays.js`, `window/ContextMenu.qml`, `window/Menus.js` | `paneShown` is currently gated on `view === "library" && libraryView.screen === "grid"`. `paneTarget` reads only `libraryView.manga` / `libraryView.cursor`. `libraryView.anchors.right` is `paneBox.left`, while `updatesView` and `historyView` use `anchors.fill: parent`. When switching from Library to Updates, `paneShown` flips false -> `paneBox.width` collapses from 440 to 0 -> `libraryView.width` widens synchronously even as it hides! |
