# Miharchy instant-reader run: framing

## Ground truth (2026-12-05)
- Repo: the main checkout, main clean at 61a02ae == origin/main.
- Work: worktree .claude/worktrees/perf on branch perf/instant-reader (from origin/main).
- User's real core runs (systemd --user, :4591, ~/.local/share/miharchy/core: 226 manga, 37k chapters, 0 downloads). Never touched; benches use scratch cores (verify skill env).

## Gates
1. `cd window && npm test`  (node --test, 803 tests, 4 s) -> pass
2. `cd window && npm run lint:qml` (qmllint, exit 0, 117 warnings)
3. `cd sync && ./gradlew test`
4. `cd core && ./gradlew installDist test`
5. Run: `window/miharchy` (quickshell -n -p window). Verify: `.claude/skills/verify-miharchy/scripts/drive.sh steps.js N` (offscreen, scratch core).

## Architecture (page pipeline)
window (Quickshell 0.3.2, Qt 6.12.1, QML+JS, one GUI thread)
  -> chapter.pages (POST JSON) -> ["/api/page/<ch>/<n>", ...]
  -> per page ServerImage -> Images.hold -> Session.image: XHR GET arraybuffer + bearer
       core (Kotlin/JVM, Ktor CIO, -Xmx256m SerialGC, ext host in-process):
         downloaded: open .cbz ZipFile per request, read entry
         else: pageList cached in memory map; host `download` op -> OkHttp -> temp file -> readBytes -> delete
         NO page cache in core (covers only). Every page re-fetch hits the source.
  -> JS ArrayBuffer on GUI thread -> FileView.setData (blockWrites: sync write) to $XDG_RUNTIME_DIR/miharchy/images/<pid>-<rand>-<n>
  -> Image.source = file:// (asynchronous: true, sourceSize = shown size, mipmap)
  crop/levels (default ON paged): hidden Canvas loadImage(file) = 2nd decode at full res, drawImage 256px, getImageData,
       Scan.analyze JS histogram on GUI thread; Image source held until analysis lands; MultiEffect layer per leveled page.
  preload: pager 6 slots (page-2..page+3), strip ListView cacheBuffer = 1 viewport.
  pages never idle in Images.js (keepIdle false): going back > 2 pages re-fetches from the source.
library: library.list JSON -> Model.fromResponse -> RowModel(ListModel) -> grid of Cover/ServerImage -> /api/cover (core disk cache) -> same XHR/FileView path.

## Measurement surface (decided 2026-12-05)
- Offscreen QPA has no vsync and no GPU presentation, so frame numbers come from an isolated headless sway
  (`WLR_BACKENDS=headless`, gles2 on /dev/dri/renderD128, RX 9070 XT) at the user's monitor shape: 3440x1440 @ 165 Hz, scale 1.25.
  A test window there renders 333 frames in 2 s (165 Hz pacing). It shares nothing with the user's Hyprland session.
- Frame clock: QQuickWindow::afterAnimating (GUI thread, once per frame, before sync), Date.now() at 1 ms resolution.
  A frame whose test passes carries the change; presentation adds at most one refresh (6.1 ms) on top.
- RSS: /proc/<window>/smaps_rollup Rss and Pss, per-process VRAM from DRM fdinfo, page files in the runtime dir (tmpfs), core VmRSS. Every 200 ms.

## Fixtures
- Real pages from MangaDex through a scratch core, cached in ~/.cache/miharchy-bench/fixtures/raw: 41 manga pages (1440x2048 JPEG, ~600 KB),
  12 webtoon strips (690 x 11,667..22,400 PNG, 5-6 MB). 40 real covers (avg 1.4 MB, up to 2880x4096).
- Library shape sampled from the user's real library (counts only): 225 manga, 159 chapters per manga on average, 5 categories.
- lib-226, lib-2000, lib-5000: synthetic manga with that shape, cached covers, plus 4 reading manga
  (200-page chapter as ltr, rtl, vertical; the webtoon chapter), all downloaded .cbz.

## Findings before the baseline table
1. Updates on 2,000 entries kills core. Updates.load sends library.list, then chapter.list for every library manga and filters in JS.
   On lib-2000 that is 316,034 chapters; core (-Xmx256m) throws OutOfMemoryError after 12 s and stops answering.
   openChapter (launcher, bar mark, Updates rows) switches to Updates first, so every such open pays it.
2. Crop/levels scan: a hidden Canvas loads each page file again at full resolution, `createImageData(file)` copies the full
   1440x2048 RGBA on the GUI thread to read its size, then drawImage at 256 px and getImageData for Scan.analyze (JS).
   Scans take 19-73 ms each. A page whose scan never lands stays held (blank) until a 5 s timeout.
3. Pages behind a stalled core arrive seconds late: during the Updates OOM, pages 4-7 arrived ~7 s after their slot asked.
4. Paged turns to a page already fetched and scanned land on the next frame (1-2 ms to frame start).

## Early baseline facts (61a02ae, headless sway 165 Hz, 5 reps after 1 warm-up)
- coldstart: driver step 0 runs ~465 ms after launch at every size; rows at 604 / 1000 / 1620 ms (226 / 2000 / 5000); covers in view at ~3.1 s / 1.7 s / 2.3 s.
- core library.list on lib-5000: 465 ms warm, 3.0 MB JSON. Core routes on the open path (manga.get, chapter.pages, page, cover): 3-9 ms warm.
- library scroll 3000 px/s: 490-790 frames in 10 s (165 Hz = 1650), frame p99 160-560 ms, blank covers in ~75-90 % of 10 Hz samples.
- paged turns (downloaded 200-page chapter): 1-5 ms from key to the frame carrying the page; 0 slow over 199 turns in paced, burst (50 ms) and sweep (120 ms). Target met for local chapters.
- chapter open (downloaded): 340-455 ms; core's share is under 20 ms. The window serializes fetch -> file write -> Canvas scan (decode 1) -> hold release -> Image decode (decode 2) -> place.

## Defects found by the bench
1. Updates.load asks chapter.list for all library chapters; core OOMs at 2,000 entries (HTTP 500 after 8.6-12 s, 5/5 runs).
   Candidate fix: send `since` (core filters since #386). Not proven yet: the v1 fixture's clock was a year stale, so no
   chapter passed the 3-month cut (rows 0). The v2 fixture has a weekly cadence up to its build time. UpNext.load makes the
   same whole-library chapter.list call: open.
2. Library scroll memory: the window's RSS climbs to 2.2-2.5 GB during a 10 s scroll at 2,000 entries, and the image folder on tmpfs to 364 MB.
   Each cover arrives as a JS ArrayBuffer (avg 1.4 MB, up to 2880x4096, a third PNG), is written to tmpfs, then decoded.
   Reading a 200-page chapter holds 380-480 MB RSS, about what the library held before the open.

## Library prototype matrix (throwaway, ~/.cache/miharchy-bench/proto, all on 61a02ae)
| variant | cover bytes | transport | question |
|---|---|---|---|
| base | original | XHR -> tmpfs file -> Image | baseline |
| nocovers | none | none | delegate floor |
| filecover | original | Image file:// | cost of the XHR/file hop |
| base on lib-2000t | 400 px JPEG | XHR -> tmpfs file -> Image | cost of cover size |
| thumbcover | 400 px JPEG | Image file:// | both |
| httpthumb | 400 px JPEG | Image http:// (pixmap thread) | direct HTTP vs file |

## Core-side scan feasibility (JVM, one core, real pages)
JPEG 1440x2048 page: ImageIO subsampled decode 7-10 ms (outliers to 100 ms in the first pass), Scan.analyze port ~1 ms.
Webtoon PNG 690x16000: 150-330 ms decode (PNG cannot subsample cheaply).

## Baseline v1 caveats (advisor review, 2026-12-05)
- Fixture v1 picked covers by i % 40 and titles by a word from i % 20: a sorted screen at 2,000 or 5,000 drew 6 distinct covers,
  and the 5,000 scroll drew 18 of 40. Fixture v2 picks the cover from a hash of i.
- The harness changed mid-suite (core warm-up added before paged vertical). Baseline v1 is a first look; the v2 base suite runs on a frozen harness.
- strip open.ms measures a 900x1273 first page, not a long strip.
- Turn latency is GUI-thread Ready; v2 also records each turn's longest frame interval with every frame forced.

## Library prototype result so far
- nocovers (no cover images): 1,651 frames in 10 s, p99 7 ms, max 11 ms, 2-4 frames of 10 ms or more. The grid's delegates meet 165 Hz;
  the covers cause all of the jank.

## Page pipeline sketch (to settle with opentrace and the source scenario)
Mihon (HttpPageLoader, ChapterCache): loads every page of the chapter, current first; keeps a 100 MiB page cache on disk;
caches page lists; starts the next chapter in the last 5 pages. Miharchy: six slots (page-2..page+3), no page cache,
page list in memory only, next chapter only on the turn (parity B01, B05, B31, B37, B38).
Core owns fetch, cache, prefetch and (if the trace puts open time there) the crop/levels scan; the window's slots stay
as they are and get their pages from core's cache.

## Library prototype matrix, pass 1 (lib-2000 v1, 5 reps; medians)
| variant | frames /10 s | blank samples | peak window RSS | tmpfs images | covers in view Ready (cold start) |
|---|---|---|---|---|---|
| base2 (XHR, originals) | 598 (515-679) | 38 of ~42 | 2.09 GB | 420 MB | 1,550 ms |
| nocovers | 1651 | (no covers) | 246 MB | 0 | - |
| filecover (file://, originals) | 1651 | 92 of 99 | 371 MB | 0 | 1,440 ms |
| thumbcover (file://, 400 px) | 1651 | 0 | 284 MB | 0 | 940 ms |
| xhrthumb (XHR, 400 px) | crashed the collector (size "2000t"); rerun in pass 2 | | | | 1,017 ms |
| httpthumb | INVALID: the prototype prefixed an absolute URL, every cover failed to its title tile (RSS 251 MB = no images). Fixed, rerun in pass 2. | | | | |
Reading: the XHR/tmpfs hop costs the frames (GUI thread) and the memory; full-size covers cost the blanks.
library-scroll now also reports readyAtEnd, so a run where covers fail cannot pass as smooth.
