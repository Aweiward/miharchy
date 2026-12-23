# Review: ui/reader-zero-tax

Tree `/home/ethos/.cache/miharchy-bench/trees/ui-work`. HEAD `304b612`. Base `20e2c71`. Diff `20e2c71..HEAD` on `window`, `core`, `native`, `.claude/skills/bench-miharchy`. Read only. The working tree also has an uncommitted edit in `ui-clickproof.js`. This review is of HEAD.

Most severe first. Each finding has a file, a line, and a failing sequence.

## 1. QML strip: a shaded page leaks its PageLook, then draws twice

`window/ReaderView.qml:1556-1568`

The strip delegate is the `ServerImage`. Opacity on that image hides its children. The `PageLook` therefore cannot live inside the image. The Loader sets `parent: stripPage.parent`, which is the ListView content item.

ListView destroys a delegate when the page leaves the cache. Qt destroys the delegate and its children. The Loader is no longer a child of the delegate. The Loader stays on the content item.

Failing sequence:

1. Start the window with `MIHARCHY_NATIVE_PAGES=0`.
2. Open a chapter in webtoon.
3. Turn grayscale on, or open a chapter that has a wide page. `stripPage.shaded` is true (`ReaderView.qml:1555`).
4. Scroll until ListView destroys that delegate.
5. The `ServerImage` dies. The Loader and its `PageLook` stay at the old `x,y` on the content item.
6. Scroll back. ListView makes a new delegate and a new Loader. The old Loader is still there.
7. The page draws twice. The old `PageLook` still names the destroyed image as `source`.

The same leak happens when `shaded` is false. The Loader is inactive, but the item still stays on the content item. A long chapter leaves one Loader per page that entered the cache.

The paged path does not do this. Its Loader is a sibling of the image inside the slot (`ReaderView.qml:1483-1492`).

`redecode.js` does not scroll a chapter away and back. `look-check.py` shoots one settled view. Clickproof does not count PageLook items. The proofs can pass while this leak is in the tree.

## 2. Native strip: `decoded()` keeps only handed tiles in `Slot::old`

`native/src/pagesurface.cpp:951-955`

When a new decode lands, the code copies the current tiles into `old`. Before the copy it drops every tile that is not `handed`.

Failing sequence:

1. Open a tall strip page. The first slabs upload. One slab in view is still `building`.
2. Change the strip width, or split, or rotate, before that slab is handed.
3. The new decode lands. `old.tiles` is empty. The condition at line 951 is true.
4. Line 953 drops the slab that was still building. `old` holds only the slabs that were already handed.
5. Paint draws `old` (`pagesurface.cpp:1183-1188`). The missing slab is a hole in the held picture.
6. The new tiles are not up yet. The hole stays until they upload.

`redecode.js` waits until `pageShown` is true before each change. For the strip, `pageShown` requires `tilesUp` (`pagesurface.cpp:1055-1056`). The proof never starts a change while a slab is still building. A user can.

## 3. Native strip: paint keeps `old` for as long as `old.tiles` is not empty

`native/src/pagesurface.cpp:895-898`, `1183-1188`, `1058-1065`

Paint uses `old` whenever `old.tiles` is not empty. `retireOld` drops `old` only when the page left the view, or when `tilesUp` is true. `tilesUp` is true only when every new tile in view is up.

Failing sequence:

1. A strip page in view starts a redecode. `old` holds the last picture.
2. The new decode is `Ready`. One tile in view never becomes `handed` (the cut worker never returns, or `tileBuilt` returns at line 1041 because `building` is still true after a lost result).
3. `tilesUp` stays false. `retireOld` does not drop `old`.
4. Paint keeps drawing the old tiles, laid out as the page is now (`quadsOf`).
5. The new picture never shows. The page is not black. `blankInView` can stay 0 if the old quads cover the place (`pagesurface.cpp:1075-1084`).

`redecode-report.py` fails only on black rows (`redecode-report.py:54-55`). A stale picture that fills the place is not a blank frame. The report passes.

## 4. Core: `whole()` keeps a truncated GIF, AVIF, or JXL

`core/server/src/main/kotlin/miharchy/core/PageCache.kt:104-112`

`whole()` checks JPEG, PNG, and WebP. GIF, AVIF, and JXL fall through to `else -> true`. A cut file of those types is kept.

Failing sequence:

1. A source returns a GIF (or AVIF, or JXL) whose body is cut short. `sniff` still names the type from the first bytes (`Browse.kt:686-696`).
2. `pageCache.page` serves the bytes and `put`s them because `whole()` is true (`PageCache.kt:94`).
3. The reader shows a broken page.
4. The next read of that page is a cache hit (`PageCache.kt:88-89`). Core does not ask the source again.
5. The page stays broken until eviction or `cache.clear`.

`PageCacheTest.aFailedOrCutPageIsNotKept` cuts a PNG and uses HTML. It does not cut a GIF. `SettingsTest` stores a GIF `"GIF89a"` with no trailer (`SettingsTest.kt` around the new page-cache lines). That stub would be kept.

JPEG uses a search for `FF D9` in the last 1024 bytes (`PageCache.kt:107`). A truncated JPEG whose last 1024 bytes contain that pair in the entropy data is also kept.

## 5. Core: fill asks again for a page it will never keep

`core/server/src/main/kotlin/miharchy/core/PageCache.kt:155-156`, `Browse.kt:472-481`

Fill stops when a fetch returns and the page is still missing. The next page the reader asks for starts fill again (`Browse.kt:481`). Fill walks outward from the new index. The same uncached page is fetched again.

Failing sequence:

1. Page 6 of the chapter is an HTML error body, or a cut PNG. `whole()` is false. The page is served and not kept.
2. The reader opens page 5. Fill fetches page 6, sees it still missing, and stops.
3. The reader turns to page 7. `page()` starts fill from 7.
4. Fill fetches page 6 again. The source is asked again. Fill stops again.
5. Every later turn that still has page 6 in the outward walk repeats that fetch.

This is one extra source request per reader page, not a tight loop. It still hammers a source that already failed.

`fill.first` covers only the reader's own fetch (`Browse.kt:472`). A fill fetch that already started runs beside the next reader fetch. Two source requests can overlap.

## 6. Core: `get()` reads the file outside the cache lock

`core/server/src/main/kotlin/miharchy/core/PageCache.kt:46-52`, `69-76`

`get` checks `sizes` under the lock, then reads the file with no lock. `trim` deletes the file under the lock.

Failing sequence:

1. The cache is at the cap. Page A is the least recently used.
2. A reader calls `get("A")`. The key is present. The lock is released.
3. Another put calls `trim`. `trim` deletes `A` and drops it from `sizes`.
4. `get` reads the path. The read fails. `get` returns null.
5. `page()` treats that as a miss and fetches A from the source again (`PageCache.kt:88-94`).

The reader still gets the page. The source sees a request the cache was meant to save. `refetch-report.py` would count that request. The report does not fail on a count (finding 8).

## 7. Proof: `redecode-report.py` can pass while the picture is wrong

` .claude/skills/bench-miharchy/scripts/redecode-report.py:41-55`, `redecode.js:43-47`

The report marks a frame blank only when more than 2% of the sampled rows are black from side to side. It skips a missing PNG (`redecode-report.py:42-43`). It does not compare `saved` to `frames`. It does not compare the settled frame to the new layout.

Failing sequences that still exit 0:

1. Split shows the wrong half. The half is not black. Pixel-blank stays 0. Decode count is not 0. The report passes.
2. Finding 3: the old picture stays, stretched to the new place. The place is not black. The report passes.
3. `grabToImage` never writes the PNG. The report skips the frame. If every PNG is missing, pixel-blank is 0. The report passes.
4. `BENCH_MODE=real` writes no frames (`redecode.js:40`, `43-47`). The report never opens a PNG. Pixel-blank is 0. The report passes. The surface `blankFrames` is printed and is not a fail condition.

`redecode.js:45` records `places` when the grab is requested. The PNG is written later in the callback. A blank frame can be saved as a later picture, or the reverse.

The grab is 1/8 of the reader (`redecode.js:45`). A thin blank band can vanish in that scale.

## 8. Proof: `refetch-report.py` never exits 1

` .claude/skills/bench-miharchy/scripts/refetch-report.py:1-31`

The script prints medians. It has no `sys.exit`. A run with refetches, failed turns, or a fill that never ran still exits 0.

Failing sequence:

1. Break the page cache so every back turn asks the source again.
2. Run `refetch` and `refetch-report.py`.
3. The printout shows back refetches. The process status is 0.

The scenario turns 10 pages of a 40-page chapter (`refetch.js:59-61`). Pages 11-39 exist only if fill ran. The report does not require a request for those pages. A fill that never starts can still show 0 back refetches if the visited pages stayed in the cache.

`rzt-d3-net-ng` at `67c0170` printed 0 back refetches. That printout is not a gate.

## 9. Proof: clickproof misses webtoon hidden, and armed Zoom can scroll

` .claude/skills/bench-miharchy/steps/ui-clickproof.js:281-282`, `469-483`, `clickproof-report.py:27-33`

HEAD clickproof at `304b612` (`rzt-c1-ng`, 2972 records):

- Webtoon hidden records: 0. The matrix tests webtoon unarmed and armed. `checkWebtoonPoint` is called only with `shown_unarmed` (lines 475, 481-482). A hidden-HUD webtoon tap that does the wrong scroll still passes.
- Armed webtoon Zoom and Mode skip the strip quiet check: `quiet` is true when the id matches `/Scrubber|Zoom|Mode/` (line 281). An armed press on `hudZoomInBtn` that also scrolls half a view still has `hit` true and `quiet` true. The record is ok.
- `clickproof-report.py` prints the webtoon armed counts. It does not fail when a control is missing from that count. It does not fail when webtoon hidden is 0.
- `zoomMenu` is true only for an unarmed click with `zoom > 1` in the MENU region (line 299). On `rzt-c1-ng` that is 36 records, all `kindle` or `disabled` with a vertical invert that puts the bottom bar in MENU. The other unarmed zoom clicks rely on a turn or a pan. The report does not require `zoomMenu` to be non-empty unless a broken dir is given (`clickproof-report.py:40`).

The swallow patch (`swallow.patch:5`) names line 1914. HEAD `ReaderView.qml` has that handler at line 1917. `patch` may still apply from context. If it does not, the broken run never starts.

`rzt-c1-ng` against `rzt-c1-ng-broken` did fail all 36 `zoomMenu` records. That check works for those 36 points. It does not cover webtoon hidden, and it does not cover an armed zoom that also scrolls.

## 10. Native: `stats()` does not count `old` textures

`native/src/pagesurface.cpp:1096-1103`, `pagesurface.h:130-133`

`bytes()` counts `old` tiles. `stats()["textures"]` counts only `s.tiles`. During a redecode the surface holds both sets. A bench that reads `textures` under-counts. This is not a leak by itself. `letGo` still queues the ids on `m_drop` (`pagesurface.cpp:879-884`).

## 11. QML look: levels run after the texture filter; native levels run before

`window/look.frag:28-30`, `native/src/pagesurface.cpp:158-166`, `native/src/looknode.h:41`

QML samples the page, then applies levels, then the color look. Native bakes levels into the pixels, then the look material runs with `levelGain = 1` and `levelBase = 0`. Linear filtering therefore sees different values at an edge. `look-check.py` compares QML to native on settled shots. A small edge difference can stay under its 2% rule.

Wide-page order matches: QML remaps UV in `look.frag:24-27` on the raw page. Native remaps pixels in `reshape` (`pagesurface.cpp:211-220`) and draws with `op = 0`.

## What this review did not find

- `quadsOf` split remapping: `splitRight` puts the right half on top in `reshape` (`pagesurface.cpp:214-218`) and in `piecesOf` (`pagesurface.cpp:677-678`). A tile that sits on the old top maps back to the right half, then to the new place. I did not find a sequence that swaps the halves.
- `retireOld` and the same sync: old ids go to `m_drop` before paint. Paint then uses the new tiles (`pagesurface.cpp:1136-1146`, `1173-1175`, `1183-1188`). I did not find a frame that drops a texture while that texture is still in `show`.
- `texturesLost` drops `old` and rebuilds strip tiles (`pagesurface.cpp:1111-1129`). The page can go blank for a frame. That is a lost context, not a stuck old picture.
- Paged `old` uses the current `part` and `turn` on the previous texture (`pagesurface.cpp:1173-1175`). Paged crop, split, and turn are paint-time. The held picture can match the new layout before the new decode lands.
- Two callers for one cache key share one fetch (`PageCache.kt:90-99`). A failed fetch is not kept (`PageCache.kt:94`). The downloader reads the cache and does not write it (`Browse.kt:520`).
- The working-tree edit in `ui-clickproof.js` holds the strip width before a click. It does not close findings 7-9.
