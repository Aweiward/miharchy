# readState lane, condensed by the parent from the lane's hand-back

The lane could not write its file. Its full text is in the session transcript (agent a523cd0396cea5da2). Its data is here: `reps-ltr-2000w.tsv` (118 ltr reps), `tab.py`, `gen.py`, `rss_join.py`, `raw.py`, `ab34.txt`. Marks: [M] measured, [I] inferred, [G] guess. Not parent-verified yet.

## Verdict: needs a trace

- Slow rep = `pagesListed` over 25 ms. Opentrace ltr 2000w, native, 118 reps in 30 labels: 14 slow (3 of 54 on `32c7d9f`, 11 of 49 on `1168dcd`, 0 of 15 on `fc94ee2`). [M]
- In 8 of 14 slow reps `readerOpen` is already late (over 14.7 ms; 0 of 104 normal reps). `readerOpen` comes before the `chapter.pages` request, so `readState` cannot cause that part. Webtoon 2000w: 8 of 12 slow reps late at `readerOpen`, 0 of 60 normal. [M]
- The narrow form of the lead is killed: no core fsync, commit or checkpoint between `t0` and the page list in any of 118 reps (every rep has exactly 2 core fsync rows, both after the page list). [M, with an inferred open time of t0 + 1860 ms]
- The loss is real wall time: the save's first fsync moves 1.25 ms per 1 ms of `pagesListed`. `shown - pagesListed` is the same in slow and normal reps (34.2 against 35.3 ms). [M]
- Slow reps occur on base-v2 and the QML view too (first-start webtoon: 4 of 100 base-v2, 7 of 100 tip QML, 10 of 100 tip native). load1 is higher in slow reps (2.27 against 1.86, p 0.02). [M, weak]
- `p3-base-on-r01` ltr: 3 of 5 slow (reps 3, 4, 5), run while the lanes were reading. [M]

## Route

```
openOn (Main.qml:254) -> XHR manga.get -> Api.kt:113 -> Browse.kt:210 detail -> db.run [WRITER] (W1)
  reply -> reader.start (ReaderView.qml:332)                     == readerOpen
  loadPages (:349, send :392) -> XHR chapter.pages -> Browse.kt:347 chapterPages
      archive() :356 readPage [PAGE READER] -> cbzPages [IO pool] -> readState :363 db.run [WRITER] (W2)
  XHR meta.get (:351) -> Library.kt:249 getMetas db.run [WRITER] (W3)
  reply -> Reader.reduce "pages" (Reader.js:401)                 == pagesListed
  pagesIn -> save() at once (ReaderView.qml:397) -> chapter.update -> Library.kt:139 updateChapters [WRITER], 2 commits
```

`readState` is on the writer by decisions row 67: a chapter reopened during a slow save must resume at the page that save writes. `PageReadTest.kt:92` asserts it.

## Suspects, ranked

1. A JVM stop-the-world pause or safepoint in core (SerialGC, fresh JVM each rep). Confirm with `-Xlog:gc,safepoint`.
2. A GUI-thread stall in the window (JS GC, reader view creation). Confirm with frame ticks.
3. CPU contention. Confirm with writer-thread schedstat and the noise sidecar.
4. Cold code in the fresh JVM (first `chapter.pages`).
5. A read on the writer ahead of `readState` (`meta.get`, cover row lookups, `detail`).
6. The idle shrinker's directory scan (`Browse.kt:502-512`): core's quiet wait and the bench's settle both end 1000 ms after the last request, so the two edges meet by construction.

## Trace (scratch worktree, never committed)

- Core: stamp queue, start, end in `Database.run` (`Database.kt:48`) and `readPage` (`:57`) with the lambda class name; route entry and exit (`Api.kt:113-115`); four stamps in `chapterPages` (`Browse.kt:347-352`); shrinker start and end. Collect in memory, print in a shutdown hook.
- JVM, no code: `BENCH_CORE_ENV='MIHARCHY_CORE_OPTS=-Xlog:gc,safepoint:stdout:tn'`.
- Window: `[route, tSend, tDone]` per call in `Session.js`; frame ticks in a scratch `steps/opentrace.js`.
- Command: 4 labels of 50 reps, `BENCH_NATIVE=1 ... bench.sh run p3-rs-<l> . opentrace 2000w 50 ltr`, about 70 minutes. Stop at 15 slow reps or 400 reps.
- Zero-code first step: 2 labels of 50 with only the GC flag (`p3-rs-gc`), about 35 minutes.

Rule fixed in advance. `E` = `pagesListed` minus 21.0 ms. `H` = readState wait + run. `B95` = 95th percentile of `H` over normal reps. A slow rep is readState-explained when `H >= max(5 ms, B95 + 2 ms, 0.5 x E)` and a named writer job overlaps its wait.
- Proven: at least 12 of the first 15 slow reps are readState-explained, and `H < 2 ms` in at least 95% of normal reps.
- Killed: at most 2 of 15 are readState-explained, and in at least 13 of 15 the core time from route entry to exit exceeds the normal median by under 3 ms. Then name the hop, pause or tick gap that covers half of `E` in at least 10 of 15.
- Otherwise partial: report the shares. No fix on `readState` alone.

## Fix options if the lead holds

- A. `readState` on the page reader: a reopen during a save reads the older page and saves it at once, so progress is lost. Rejected by decisions rows 64 and 67.
- B. An in-flight-save mark per chapter: `updateChapters` sets it before queueing and clears it after the commit; `readState` uses the page reader only when no mark is set. A leaked mark only restores today's behavior. No write is added, so `kill -9` is unaffected.
- E. Nothing, if the trace shows no writer wait.
