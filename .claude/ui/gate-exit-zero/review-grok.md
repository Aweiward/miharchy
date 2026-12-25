# Review: ui/gate-exit-zero, round 1

Tree `/home/ethos/.cache/miharchy-bench/trees/ui-work`. Branch `perf/gate-exit-zero`. HEAD `af6138e`. Diff `dd37913..HEAD`. Read only, apart from this file. No build, test, or bench.

Most severe first. Each finding has a file, a line, a failing sequence, and a confidence.

## 1. Incognito: the chapter fill still writes `pages/`

`core/server/src/main/kotlin/miharchy/core/Browse.kt:412-417`, `479-481`
`core/server/src/main/kotlin/miharchy/core/PageCache.kt:192-196`, `200-203`

A private page request calls `fill.stop()`. `chapter.pages` with `private` does not. `stop()` marks the spot stale and lets the page already in flight finish. That fetch still uses `keep = true`, so `PageCache.page` writes the bytes to `pages/`.

Failing sequence:

1. Open a chapter in a normal read. The page route starts `PageFill` (`Browse.kt:485-492`).
2. Close the reader and open the same chapter in incognito within the fill's 30 s idle.
3. `chapter.pages` with `private: true` returns the list and does not stop the fill.
4. The fill writes the next missing page to `pages/`.
5. The first `/private` page request then calls `fill.stop()`. The page the fill is already fetching still lands on disk.

The incognito fetch itself uses `pageCache.unkept` and does not write. The fill started by the earlier normal read still writes page bytes while the incognito reader is open. A fresh bench data folder never starts that fill, so `disk-report.py` can pass.

Confidence: high.

## 2. Incognito: the window writes page bytes to a temp file

`window/ServerImage.qml:120-121`
`window/Images.js:132-138`
`window/ReaderView.qml:745`, `1295-1296`, `1337-1342`, `1459`, `1543`
`window/Runtime.js:4-8`, `12-13`

`Reader.js` adds `/private` to each page URL. Core then keeps that page out of `pages/`. The window still fetches the URL through `ServerImage`. `Images.arrive` writes the bytes to `$XDG_RUNTIME_DIR/miharchy/images/<pid>-<seq>`.

Failing sequence:

1. Turn on incognito. Open a chapter with the QML page view (`MIHARCHY_NATIVE_PAGES=0`, or no native module).
2. A pager slot or a strip delegate sets `ServerImage.url` to the `/private` page URL.
3. `Session.image` receives the page bytes.
4. `holders[0].write` stores those bytes in the runtime image file.

The same write happens on the native path when Smart background is on: `edgeProbe` loads the shown page URL (`ReaderView.qml:745`). It also happens when S or Y asks `pageFile` for the shown page (`ReaderView.qml:1295-1296`). Smart background defaults to off (`Settings.js:184`). The QML path does not.

`$XDG_RUNTIME_DIR` is often tmpfs. The file is still a temp file of page bytes. `disk-report.py` watches only core's data folder, so this write does not fail the incognito disk check.

Confidence: high.

## 3. Incognito: `getImageUrl` uses the source client, and the no-store flag lives on one interceptor

`core/host/src/main/kotlin/yomi/host/Main.kt:219`, `224-226`
`core/host/src/main/kotlin/eu/kanade/tachiyomi/network/Network.kt:58-67`, `76-79`
`core/host/src/main/kotlin/eu/kanade/tachiyomi/source/online/HttpSource.kt:32`

The image GET for an incognito page uses `src.client.newBuilder().cache(null)`, so that response does not enter an OkHttp cache. `getPageList` and `getImageUrl` still use `src.client`. They stay off disk only while `NetworkHelper.unkept` is non-zero and the request passes the interceptor on `NetworkHelper.client`.

`HttpSource.client` defaults to `network.client`. `newBuilder()` keeps that interceptor. A source that overrides `client` with a new `OkHttpClient` and its own cache does not.

Failing sequence:

1. Install a source whose `client` is not built from `NetworkHelper.client`.
2. Open one of its chapters in incognito.
3. Core calls `getPageList`, then `getImageUrl`, with `memory: true`.
4. The host increments `unkept`, but the source client's requests never see the interceptor at `Network.kt:67`.
5. A cacheable page-list or image-URL response is written to that client's cache.

The bench source uses the default client, so the bench does not take this path.

The global counter has a second gap. The interceptor reads `unkept` when the request starts. A normal request that passed that read before the increment can still write its own cache entry. An incognito call on `NetworkHelper.client` increments before the call, so its own requests see the counter. While the counter is non-zero, a normal request beside it is also `noStore`. That request loses a cache entry. It does not write the incognito bytes.

Confidence: medium. The miss needs a source client without that interceptor. I did not survey installed extensions.

## 4. Real-page redecode forces a resize, so a setting that decoded nothing still counts as a decode

`.claude/skills/bench-miharchy/steps/redecode.js:64-74`
`.claude/skills/bench-miharchy/scripts/redecode-report.py:106-110`

In `BENCH_MODE=real`, every strip change also switches `webtoonWidth` between 14 and 18. Every paged change also toggles the reader height. The report then requires `viewDecodes` for every change except the plain jump.

Failing sequence:

1. A real-page change, for example `strip-crop`, does not decode the pages in view again.
2. `resized` still changes the strip width, or `box` still changes the reader height.
3. The surface decodes the pages in view for the new size. `viewDecodes` is greater than 0.
4. `redecode-report.py` counts the change as decoded and does not exit 1 for a missing decode.

The pixel blank check still runs. The decode proof no longer shows that the named setting caused the decode.

Confidence: high.

## 5. `disk-report.py` can pass an incognito run that wrote page bytes outside three folders

`.claude/skills/bench-miharchy/scripts/disk-report.py:8`, `22-23`, `51-55`
`.claude/skills/bench-miharchy/scripts/writeshim.c:24-31`

An incognito run fails only when the write log has bytes under `pages/`, `host/cache/downloads/`, or `host/cache/network/`, or when the leftover walk finds an image. The walk skips `covers` and `downloads`. A write under `downloads/` is printed as `other` and does not fail the run. Window image files sit outside `WRITES_ROOT`, so the shim never logs them.

Failing sequence:

1. An incognito read writes a page image under the downloads folder, or the window writes the page to `$XDG_RUNTIME_DIR/miharchy/images/`.
2. `disk-report.py` sums the write log and walks core's data folder.
3. Neither check names that file.
4. The report prints `ok`.

`Reader.ahead` returns `[]` in incognito (`Reader.js:684-686`), so the window does not enqueue a download on that path. The report still would not fail if a download wrote a chapter file.

Confidence: high for the report gap. The product download path is closed in `Reader.ahead`.

## 6. G1 can raise core RSS above the gate line

`core/server/build.gradle.kts:52-55`
`.claude/perf/gates.json:641-643`

The install flags replace `-XX:+UseSerialGC` with G1, `-Xms32m`, and heap free-ratio limits. The comment says that with covers already made, this peaks about 40 MB above Serial. The gate fails `paged-ltr-2000` when core RSS passes 465000 kB.

Failing sequence:

1. Run the gate on a library whose covers are already made.
2. Core uses the new G1 flags.
3. Core RSS lands more than 40 MB above the Serial peak and above 465000 kB.
4. The gate exits 1 on `paged-ltr-2000.rss.all.core.max`.

This review did not measure RSS. The gate line and the comment are the evidence.

Confidence: low.

## Claims with no failing sequence

Native soft picture, `native/src/pagesurface.cpp`. `buildSoft` copies `s.src` and posts `softBuilt` with the slot epoch and `src.cacheKey()` (`1073-1101`). `softBuilt` drops a result whose epoch, cache key, or building tile no longer matches. `dropSlot` and `dropTiles` release `soft` and `softWas` (`900-905`, `924-928`). `texturesLost` drops a handed soft texture that is not still in `m_create` (`1186`). A soft texture is not returned to the slab pool (`1210`, `343-347`). `blankInView` treats a slot with a soft picture up as not blank (`1151`). Paint draws that picture under missing slabs (`1252-1254`). `quadsOf` maps the small picture across the page slot (`693-700`). I found no use-after-free or unbounded slot leak in this diff. `dropSlot` clears the soft picture when the page leaves the keep range (`824-826`). A jump that drops the whole page waits for a new decode. The look-fixture tall page is 16000 rows (`look-fixture.py:40`). I did not measure whether the bench jump drops that page.

Library tab bar and title cache. The repeater model is the tab count (`LibraryView.qml:600`). Each tab reads `view.switcher[index]` (`606`). `Library.apply` already sorts by `prefs` (`Library.js:571-579`). `tabPrefs` returns the same `prefs` object when the tab has no sort of its own (`592-596`). `tabbed === prefs` then skips a second sort (`LibraryView.qml:89`). `Model.fromResponse` builds new manga objects on each library load (`Model.js:181-186`). `byTitle` stores `lower` on that object (`Library.js:547`). I found no path that changes `title` on the same object and leaves `lower` stale.

Other writes during an incognito read, outside the page-byte claim: `pageList` can `UPDATE chapter SET page_count` (`Browse.kt:465-467`). A page-list response can persist cookies through `cookies.txt.tmp` (`Network.kt:285-291`).
