# Native pipeline lane (section 2), condensed by the parent from the lane's hand-back

The lane could not write its file. Its full text is in the session transcript (agent a0aaf8a14bb3bbf8a). Line numbers are `native/src/pagesurface.cpp` at `1df9de0`. Marks: [M] measured, [I] inferred, [G] guess. Not parent-verified yet.

## The bug

Page 2 starts as urgent at webtoon open, is dropped about 30 ms later, and its decode runs on because nothing inside the decode checks whether the page is still wanted. On `fc94ee2`, 19 of 30 strip reps finish this wasted decode (`stripScroll.native.decodes` = 3) [M].

## Flow

```
GUI: plan() (planPaged :665, planStrip :712) -> startSlot(i, urgent) :747  (cancel :789: live=false, epoch++)
IO thread m_io: check live :761 -> QNAM get, setPriority :337 -> reply :339, check live :763 -> sized(i,ep) :769 and pool->start :770
m_pool (2 threads, :385): check live :771 (the only one) -> decode() :206 [crop scan :182-190, tj3Decompress8 :195, png_read_image :79, QImageReader :227, scaled :233, bake :213]
GUI: decoded() :831: ++m_decodes :832, then the epoch check :833 -> take() :849 -> paged: tile handed, m_create :861 | strip: buildTiles :871
cut: pool = inView(i) ? m_cut : m_pool :873 -> check live :882 -> tileBuilt :897 (epoch check :900) -> m_create :903
render: updatePaintNode :972 -> node per m_create :986 -> beforeRendering :353, all uploads in one batch :364-369
evict: dropSlot :795 -> dropTiles :780 + cancel :789
```

## Webtoon open, step by step [I unless marked]

1. Unknown page height is 1.4 x width, about 2,311 px, so tops are 0, 2,311, 4,622 and the ListView (cacheBuffer 4H, `ReaderView.qml:990`) creates delegates 0, 1, 2.
2. Each delegate calls `placeStrip(session, index, y, height)` from `Component.onCompleted` (`ReaderView.qml:1006-1009`), and `placeStrip` calls `plan()` synchronously (:468). The lane believes `y` is still 0 then, so pages 0, 1, 2 all read "in view" and `startSlot(k, urgent=true)` runs for each (:731-732). Experiment E0 confirms or refutes this.
3. `onYChanged` gives the real y, but pages 1 and 2 are Fetching and `plan()` changes nothing (:730).
4. Bytes land: the IO thread posts `sized()` (:769) and queues the decode at once (:770).
5. `sized(1)` emits `pageSized` (:822). Page 1 is 690x16000, so delegate 1 becomes about 38,300 px and page 2 moves to about 40,600. `dropSlot(2)` runs (:725-726). The 30 ms is page 1's fetch time.
6. Page 2's decode was already running; `live` is checked only at :771. It runs the scan (about 40 ms) and the full decode (about 170 ms), then is counted (:832) and discarded (:833).
7. Page 1 stays in the zone, so its epoch never changes: its first decode is the wanted long job.
8. The margin is 14 px: at its real y of 4,622 page 2 is just outside the need zone (4H = 4,608).

## fc94ee2 is a special case

It covers the strip slab cut only, and decides the class once, at enqueue (:873). In-view work can still wait behind off-screen work in 7 places:
1. Decode behind decode: `m_pool` is FIFO and `urgent` reaches only QNAM's `setPriority` (:337).
2. Cut behind decode: a page Ready while off-screen queues its tiles on `m_pool` (:735-743); if it scrolls into view they stay there.
3. Cut behind cut on the one `m_cut` thread (tiles above the view first).
4. The crop scan is inside the decode job.
5. Fetch: one IO thread, FIFO, no reply is ever aborted.
6. GUI thread: off-screen `sized`, `decoded`, `tileBuilt` run FIFO with in-view ones; each `placeStrip` runs a full `plan()`.
7. Render thread: every pending upload goes in one batch, no cap (:364-369).

## Data shape

```cpp
enum class Lane : quint8 { View, Near, Ahead };   // in view; keep set or strip zone; next chapter's preload
struct Ticket {                                    // one per slot start and per preload; every job of that start holds it
    std::atomic<bool> live{true};                  // only cancel() writes it, never back to true
    std::atomic<Lane> lane;                        // every plan() rewrites it; the scheduler reads it
    int page, epoch;
};
using TicketP = std::shared_ptr<Ticket>;           // replaces Slot::live and Ahead::live
enum class Kind : quint8 { Decode, Cut };
enum class Outcome : quint8 { Done, Aborted };     // Aborted posts nothing, so it can never reach fail()
struct Job { TicketP t; Kind kind; qint64 queuedNs; std::function<Outcome(const Ticket &)> run; };
```

## Designs

- A. Two lanes, claim once: `m_view` (1 thread) and `m_pool`; a View job is started on both and claimed by the first. 80 to 120 lines. The lane lives in two places; a missed resubmit is possible.
- B. One queue, one rule (lane's pick): a Qt-free `sched.h` with `push`, `pop`, `finished` under one mutex. `pop()` drops dead tickets, takes the lowest lane, FIFO inside a lane, and returns a Near or Ahead job only while fewer than 2 running jobs have a ticket whose current lane is not View. `m_pool` grows to 3 threads; `m_cut` goes away; each push and each finish starts one drain runnable. About 70 lines for `sched.h`, 60 changed in `pagesurface.cpp`, 80 for the test.
- C. Checkpoints and coalesced placement only: no thread guarantee, so it fails the general rule.

Mid-decode abort per decoder:
- After the crop scan pre-pass (:182-190): free, saves about 130 of 170 ms when crop or levels is on.
- turbojpeg `tj3Decompress8` (:195): no abort point. A libjpeg scanline loop (`jpeg_read_scanlines` in 64-row batches, `jpeg_abort_decompress`) from the same libjpeg-turbo would give one: about 70 lines plus a pixel-identity test.
- libpng: `png_set_read_status_fn` per row, `png_error` into the existing `setjmp` (:59). About 6 lines.
- `QImageReader::read` (:227): none; check before and after.

## Build order

1. Step 1 (50 to 60 lines): `placeStrip` (:463) stores the spot and posts one coalesced queued `plan()` per event-loop pass (not `setLayout` or `goTo`; not `polish()`); checkpoints after the scan, in the libpng callback, before `scaled`, `bake` and the post; counters; `opentrace.js` reads `stats()`.
2. Step 2: design B.
3. Step 3, only if `decodesStale` or `wastedMs` stays above zero: the libjpeg scanline loop.

## Counters

Today: `m_fetches` counts starts (:751); `m_decodes` is incremented before the epoch check (:832), so it already counts wasted decodes; `stats()` (:938) returns decodes, fetches, bytes, textures, preloaded. The bench reads it in `paged.js:48`, `strip.js:32` and `:39-46`, `transition.js:29`; `opentrace.js` never does.

Add (atomics in a shared `Counters`): `decodesStale` (epoch mismatch at :833; target 0), `decodesCancelled` (:771, :526, checkpoints), `fetchesDropped` (:763), `cutsStale` (:900), `cutsCancelled` (:882), `uploads` (:366), `uploadsUnshown` (report only), `wastedMs`, `viewWaitMax` (the old stall would read 168 to 178 ms). New keys go into `summarize.py` `SHOWN` as report keys only.

## Tests

`native/tests` holds `scan_parity.cpp`, `scan-parity.js`, `scan-parity.sh` (plain `c++`, run by hand, not in `npm test` or `suite.sh`). Add `sched_test.cpp` the same way, no threads: View preempts queue order; never more than 2 off-screen running; dead tickets skipped and counted; a promoted ticket comes out first; FIFO inside a lane; a demoted running View job counts as off-screen. Decode abort: an `alive` callback that returns false at the N-th call; outcome Aborted, never a failure; ASan; libjpeg loop pixel-identical to tj3.

## Rail

No progress save depends on a decode (`saveTimer` `ReaderView.qml:881-885`, `save()` :445; `reader.page` comes from `go` :515-523 and `track()` :548-556). A wasted decode's scan and size are already discarded at :833. Abort only on a dead ticket, never on a demoted one.

## Today against the targets [M]

- Wasted decodes: 19 of 30 strip reps on `fc94ee2`.
- Webtoon first page: 20 of 30 reps over 60 ms. 6 lose time before `pagesListed`; 14 read 62 to 64 ms with listed-to-shown one frame over (41 to 44 ms against 36 to 37).

## Experiments

Arms: a = `1df9de0`, b = step 1, b2 = step 2. Alternate the first arm each round.
- E0 (before step 1): scratch copy with `qDebug` in `placeStrip`, `startSlot`, `dropSlot`, decode start and end; `opentrace 2000 10 webtoon`. Confirmed if in 8 of 10 reps `placeStrip(2, y=0)` precedes `startSlot(2, urgent=1)` and a drop of page 2 precedes its decode end.
- E1: 10 rounds x 5 reps, `opentrace {2000,2000w} webtoon`, a against b. Rules: b reads decodes = 2 in 100 of 100 (no power if a shows 3 in under 10%); no b rep on 2000 with scanned-to-shown over 150 ms; b worst <= a worst + 6.1 ms and b median <= a median + 1 ms.
- E2: 5 rounds x 5 reps, `strip {2000,2000w}`. Rules: decodes = 2 in every b rep; blankFrames <= a; open.ms worst <= a + 6.1; pagesInView equal.
- E3: 3 rounds x 5 reps, `paged 2000w {ltr,rtl,vertical}`, a, b, b2. Rules: decodes median <= a; paced, burst, sweep p99 medians <= a + 0.5 ms; failed = 0.
- E4: 5 rounds x 5 reps, `opentrace {2000w,2000} {ltr,rtl,vertical}`. Target met only if all 25 reps per mode are under 60 ms.
- E5: b against b2 on `strip 2000s slices-41500` and `paged 2000w ltr`. Rules: `viewWaitMax` under 20 ms in every rep; blanks <= b; `decodesStale` = 0.
- E6 only if E4 misses: log uploads per frame.
