# Review: ui/reader-zero-tax

Tree `/home/ethos/.cache/miharchy-bench/trees/ui-work`. HEAD `0e31432`. Last code commit `fd0e745`. Base `20e2c71`. The handoff still names HEAD `304b612`. This review is of the tree as it stands. Read only, apart from this file. No bench run.

Most severe first. Each finding has a file, a line, and a failing sequence.

## 1. Native strip: a re-decode stops slab rebuild, and a scroll shows a hole

`native/src/pagesurface.cpp:831`, `838`, `844-847`, `1184-1185`

`startSlot` sets the slot to `Fetching` and keeps the current tiles. `planStrip` then returns at line 831 while the state is not `Ready`. A slab that was dropped because it left the keep range stays `handed = false`. Paint draws only tiles that are up.

Failing sequence:

1. Open a native webtoon page taller than about six view heights. Slabs are 1024 rows (`pagesurface.cpp:26`).
2. Scroll until a slab of that page is more than 2.5 view heights above the view, or 5 view heights below it. Line 838 drops that slab.
3. Change the strip width, or split, or levels. `startSlot` cancels the old work and leaves the remaining tiles.
4. Before the new decode lands, scroll back so the dropped slab is in the view.
5. `planStrip` does not cut that slab again, because the slot is not `Ready`.
6. Paint skips the slab. That band of the page is blank until the new decode lands and the new slabs upload.

`redecode.js` does not scroll during a change. The synthetic pages in `rzt-z-re-ng` are shorter than the 1152 px view (`strip-wider` places: heights 271 and 881). Every slab of a page in view stays inside the keep range. The run reports 0 blank frames and does not hit this sequence.

## 2. Core: `whole()` keeps a truncated GIF, AVIF, or JXL

`core/server/src/main/kotlin/miharchy/core/PageCache.kt:111`
`core/README.md:117`

`whole()` checks JPEG, PNG, and WebP. GIF, AVIF, and JXL fall through to `else -> true`. The README says a page that is cut short is served and never kept.

Failing sequence:

1. A source returns a GIF whose body ends before the trailer `0x3B`. The host writes the bytes it received (`core/host/src/main/kotlin/yomi/host/Main.kt:216-217`). OkHttp throws when a declared `Content-Length` is short. A response with no length, or a chunked body that ends cleanly, can still deliver a short file.
2. `sniff` names `image/gif` from the first bytes (`Browse.kt:691`).
3. `pageCache.page` serves the bytes and `put`s them, because `whole()` is true (`PageCache.kt:94`).
4. The reader shows a broken page.
5. The next read of that page is a cache hit (`PageCache.kt:88-89`). Core does not ask the source again.
6. The page stays broken until eviction or `cache.clear`.

`PageCacheTest.aFailedOrCutPageIsNotKept` cuts a PNG and uses HTML. It does not cut a GIF.

## 3. Core: an incognito read still writes the page cache

`core/server/src/main/kotlin/miharchy/core/Browse.kt:521`
`docs/agents/window.md:14`

Incognito is window meta `miharchy.incognito`. The page route does not receive it. `fetchPage(..., keep = true)` stores every source page the reader or the fill asks for.

Failing sequence:

1. Turn incognito on. Open a chapter and read a page.
2. Core writes the page under `<core data>/pages`. The folder is owner-only. The file stays.
3. Leave incognito. Open the same chapter. The page is a cache hit. The source is not asked.
4. The bytes of the incognito read remain on disk until eviction or `cache.clear`.

`docs/agents/window.md:14` says an incognito read leaves no read state, no history, and no tracker push. It does not name the page cache. The file still remains. `report.md:88` records the same limit.

## 4. Proof: `redecode-report.py` exits 0 when a label matches nothing

` .claude/skills/bench-miharchy/scripts/redecode-report.py:47-48`, `89`

The script sets `bad = False`, then loops over matching result dirs. A label with no match prints nothing. The process exits 0.

Failing sequence:

1. Run `redecode-report.py no-such-label`.
2. The glob is empty. No frame is read.
3. The exit status is 0.

The same exit happens when `MIHARCHY_BENCH_DIR` points at the default bench dir while the re-decode results sit under `look-bench`. A missing run then looks like a pass.

## 5. Proof: the re-decode grab records the place before the PNG exists

` .claude/skills/bench-miharchy/steps/redecode.js:44-46`
` .claude/skills/bench-miharchy/scripts/redecode-report.py:36-43`, `71-73`

`places()` runs when the grab is requested. The PNG is written later, in the `grabToImage` callback. The report judges the PNG against the places stored at request time. The grab is 1/8 of the reader.

Failing sequence:

1. A layout change blanks one frame.
2. The next frame already shows the settled picture.
3. The callback writes the later picture into the file named for the blank frame.
4. `blank_rows` sees no black row. `off_layout` compares that picture with the last frame. Both checks pass.
5. A blank band thinner than the 2% row rule, or lost in the 1/8 scale, also leaves pixel-blank at 0.

`rzt-z-re-ng` and `rzt-z-re-qml` report 0 pixel-blank frames, 0 missing frames, and no frame off its settled layout. Those counts do not close this hole.

## 6. Core: `get()` reads the file outside the cache lock

`core/server/src/main/kotlin/miharchy/core/PageCache.kt:47-51`, `69-76`

`get` checks `sizes` under the lock, then reads the file with no lock. `trim` deletes the file under the lock.

Failing sequence:

1. The cache is at the cap. Page A is the least recently used.
2. A reader calls `get("A")`. The key is present. The lock is released.
3. Another `put` calls `trim`. `trim` deletes `A` and drops it from `sizes`.
4. `get` reads the path. The read fails. `get` returns null.
5. `page()` treats that as a miss and fetches A from the source again (`PageCache.kt:88-94`).

The reader still gets the page. The source sees one request the cache was meant to save. This needs the cache to be at the cap.

## 7. Report: the real-page re-decode run decoded nothing on more than three changes

` .claude/ui/reader-zero-tax/report.md:23`

The report says three real-page changes decoded nothing: strip wider, strip narrower, and strip levels. `rzt-z-real-ng` records 0 decodes on those three, and also on strip back, uncrop, nolevels, look-wider, look-back, burst, and on several paged changes. The surface counts 0 blank frames in 14559. The run saves no pictures.

`redecode-report.py rzt-z-real-ng` exits 1 and prints `NO DECODE` for the three named changes. The proof script does not treat that run as a pass. The report sentence still undercounts the changes that decoded nothing.

## What this review did not find

- Chapter switch: `close()` calls `dropSlot` on every slot (`pagesurface.cpp:490-494`). `dropSlot` frees `old` and current tiles (`887-890`, `906-911`). The next `open` starts empty slots. I did not find a texture from the previous chapter that paint still draws.
- `retireOld` frees `old` in the same sync that draws the new tiles (`895-898`, `1136-1146`). I did not find a frame that drops a texture while that texture is still in `show`.
- `Root::give` keeps at most two spare textures and deletes the rest (`pagesurface.cpp:342-346`). The root destructor deletes nodes and spares (`350-358`).
- `rzt-z-looks` at `fd0e745`: `PageLook` count equals live page count at all 9 scroll stops. The earlier leak claim does not show in that run.
- Clickproof `rzt-z-cp-ng` and `rzt-z-cp-qml`: 3008 of 3008, rev `fd0e745`. Zoomed MENU: 36 records a surface, all ok, HUD hid on all 36. The broken runs fail all 36, and the HUD stays up. Webtoon armed: 336 of 336. Webtoon hidden: 36 of 36. The matrix counts match the report.
- Refetch `rzt-z-net-ng` and `rzt-z-net-qml`: back refetches 0, reopen requests 0, 40 of 40 pages asked once. The back phase still has 13 or 14 first requests from the fill.
- QML filter VRAM, warmup dropped: paged off median 208.4 MiB, on 196.4; strip off 407.1, on 408.1. `look-check.py` on the saved shots: 0 failures. Worst oracle sample is 1 of 255.
- Every `rzt-z-*` result JSON checked here records rev `fd0e745`. None records `+dirty`.
- `quadsOf` split remapping: I did not find a sequence that swaps the halves.
- Fill: a page that is served and not kept is refused for the rest of that chapter (`PageCache.kt:155-156`). The earlier repeat-fetch of a refused page is closed. `PageCacheTest` covers that case.
