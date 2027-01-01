# Mouse

The keyboard stays primary; the mouse reaches the same commands and never changes what a key does.

## Sub-features
- Lists and grids (Library covers, Updates, History, Browse sources, a source's covers, global search covers, Extensions, an extension's sources, a manga's chapters, Settings, Setup, Categories, Migrate, the library check, Upcoming, the tracking panel, the download queue): a click puts the view's cursor on the item, the state j/k/h/l set. A double click puts it there and sends Enter (`Commands.enter()`) through the view's `key` signal to `root.handleKey`, so it runs what Enter runs on that screen. A Ctrl or Shift click on a Library cover selects it (toggle or range) and never opens the manga (checked on 2026-12-21: a Ctrl click gave `selected` `[2]` and no detail). The download queue has no Enter: a click only moves. Browse's sources are the exception: one click opens the source. While a text field types, a click moves nothing, as the movement keys do.
- Panels of options (the Library and chapter sort and filter panels, the Updates filter panel, the categories panels, the Sources languages panel, a source's filters and settings, the palette): one click does what Enter does on that row. The Updates, languages and source panels (`WidgetPanel.qml`) drop the second press of a double click; the Library's and the chapter panel (`OptionRow.qml`) take both, so a double click steps twice. Reach a row with `find(updatesView, function(i) { return i.text === "Downloaded" && i.clicked !== undefined })`. In the reader's settings panel a click on a row with chips only moves, and a chip sets its value.
- A right click on a Library cover, an update, a History entry or a chapter opens its context menu (`rclick`, `contextMenu.visible`).
- Library category names: a click shows that category (the state Tab sets). The rail (`navRail`): a click presses the item's key, or runs it with none; `find(navRail, function(i) { return i.command === "view.updates" && i.tipText !== undefined })`.
- Hints: the hint bar, the download queue, the restore and sync panels, a manga's `a add to library` and its duplicates hint, the reader's caught-up hint and settings panel, and the reading card draw their hint with `HintBar.qml`. A part whose first word is a key (`x remove`, `enter open`, `esc back`, `F sort & filter`, `: commands`) presses that key on a click (`Commands.hintParts`); movement parts (`j k move`, `hjkl move`) and counts (`3 selected`) are plain text. The bottom hint bar (`hintBar`, in `hintArea`) wraps past its width and grows up. Measure each part with `p.mapToItem(hintArea, 0, 0)` over `hintBar.children` that have a `modelData`. Give `drive.sh` a size (`1000x700`) to see a narrow window; at 1000 the rail shows icons only. A source's `p popular   n latest   / search   F filter` labels press their key too.
- Panels and overlays take the clicks over them: a click outside an open panel never reaches the item under it, where a double click's Enter would act on the panel. A click outside the palette closes it (Esc).
- Reader (Mihon's default navigation, `Reader.tapZone`): right to left and left to right, the left third runs `reader.left` and the right third `reader.right`, so the turn follows the reading direction as h and l do; the middle does nothing (Mihon's menu; Miharchy has none). Vertical and the strip (Mihon's L layout): the top third and the left of the middle run `reader.halfUp`, the bottom third and the right of the middle `reader.halfDown`. "Tap zones (paged)" and "Tap zones (webtoon)" (#442, in Settings and the reader's `s` panel) pick Mihon's other layouts (`Reader.TAP_LAYOUTS`): L as above; Kindle, under the top third the left third reads back and the rest reads on, and the top third does nothing; Edge, the left and right thirds read on and the bottom middle reads back; Right and left, the right to left default; Disabled, no click turns. Reading on runs `reader.halfDown` and back `reader.halfUp`; in the strip left and right scroll as those do. The invert rows mirror the zones: Horizontal swaps left and right, Vertical top and bottom, Both each. Check each layout: pick it in the `s` panel, then click each zone's middle and either side of a third's edge (329 and 330 px of 1000). A real double click (`dblclick`) is Mihon's double-tap zoom: it takes back the first click's turn and toggles 2x zoom. Two `click()` calls send no double click, so each turns. On the chapter transition page the same zones turn: the reading-on zone opens that chapter, the other returns to the page. The wheel runs `reader.down`/`reader.up` per notch in paged mode (`Reader.wheel` adds touchpad deltas up), so a tall page scrolls before it turns; in the strip it scrolls the strip, and the page under the middle of the view is saved as for any scroll. Ctrl+wheel zooms (`reader.zoomIn`/`zoomOut` per notch); in the strip those step the saved "Webtoon width" setting instead. In paged vertical, the bottom third runs `reader.halfDown`, which scrolls a zoomed or tall page before it turns. A press that moves 10 px or more drags the page or the strip and runs no click (see reader.md, zoom).
- The wheel scrolls every ListView and GridView (Qt's own flicking). A source's grid appends a page to its ListModel (`Browse.gridChanges`), so the wheel keeps its place past the first page and the next page loads as the wheel or the cursor nears the end, or at once when the covers do not fill the view.

## How to get to it (user POV)
Any view; the reader opens on a chapter's double click.

## Driving it with drive.sh
Click a cover, double click it, then a chapter, then the reader's zones in both directions, then the wheel:
```js
[
  [6000, function() { click(find(libraryView, function(i) { return i.modelData && i.index === 2 && i.current !== undefined })) }],
  [300, function() { log("cover click", libraryView.cursor); dblclick(find(libraryView, function(i) { return i.modelData && i.index === 2 && i.current !== undefined })) }],
  [6000, function() { log("detail", mangaDetail.open); dblclick(find(mangaDetail, function(i) { return i.modelData && i.index === 0 && i.inRange !== undefined })) }],
  [8000, function() { log("reader", [reader.open, reader.reader.mode, reader.reader.page]); click(reader, reader.width * 0.1, reader.height / 2) }],
  [1000, function() { log("left third", reader.reader.page); key("m") }],
  [500, function() { log("mode", reader.reader.mode); click(reader, reader.width * 0.9, reader.height / 2) }],
  [1000, function() { log("right third", reader.reader.page); wheel(reader, -120) }],
  [1000, function() { log("wheel down", reader.reader.page); key("m"); key("m") }],
  [4000, function() { root.v.strip = find(reader, function(i) { return i.pinToEnd !== undefined }); log("webtoon", root.v.strip.contentY); wheel(root.v.strip, -600) }],
  [1500, function() { log("strip after wheel", [root.v.strip.contentY, reader.reader.page]); root.run("window.quit") }]
]
```
In `paged-rtl` the left third reads on (page + 1); in `paged-ltr` the right third does. Read back the chapter's `lastPageRead` after the quit (`core.sh api chapter.list '{"ids":[<id>]}' | jq -c '.chapters[] | {id, lastPageRead}'`): it equals the last logged page. A list's wheel: `find` the ListView (`i.orientation !== undefined && i.count > 20`), `wheel(list, -600)`, log `contentY` 1.5 s later.

## Gotchas
- A seeded MangaDex manga can be long strip and open in webtoon. The click recipe assumes `paged-rtl`: set manga meta `miharchy.readingMode` first.
- `grab()` captures after the step returns: end the step with it.
- A seeded manga's chapter count depends on what the source lists (the core seed's Berserk manga had 101 on 2026-11-22, another had none); for a long list, scroll Extensions (`Tab` on Browse, hundreds of rows), a source's grid, or Updates after the updates seed in `updates.md`.
- Webtoon wheel scrolling is Qt's: about 40 px a notch.
- A vertical wheel over global search's horizontal cover strips falls through to the list of sources (Qt 6.11, checked in a standalone ListView-in-ListView). With one source installed the list does not overflow, so install more before you prove that scroll in the window.
