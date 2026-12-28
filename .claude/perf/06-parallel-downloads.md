# Parallel downloads (#456)

Code measured: `b6105c6`. Baseline for the serial path is the same build with both counts at 1.

## Download benchmark

Setup: a scratch core on a random port, on a fresh copy of the `lib-2000` fixture for each run. Five mock sources (`BenchSource.java`, one class per source) with two 40-page chapters each: 400 pages, 237 MB. `mocksite.py` waits 150 ms per page. Serial and default runs alternate. Wall time runs from `download.enqueue` to an empty, stopped queue. Core's `VmRSS` is sampled every 20 ms. After each run every `.cbz` is compared byte for byte, in page order, and no `.part` may be left.

| sources / pages | wall s (3 runs) | peak core RSS MB (kB / 1000) | most chapters at once | most page requests at once |
|---|---|---|---|---|
| 1 / 1 | 80.45, 80.46, 80.38 | 302, 297, 273 | 1 | 1 |
| 5 / 5 (default) | 4.64, 4.61, 4.60 | 277, 350, 301 | 5 | 21 to 23 |
| 10 / 15 (one run) | 4.43 | 270 | 5 (five sources exist) | 19 |
| 5 / 5, a host name per source | 3.67, 3.69, 3.69 | 293, 281, 302 | 5 | 25 |
| 10 / 15, a host name per source (one run) | 4.14 | 303 | 5 | 55 |

- The defaults are about 17 times faster, and about 22 times with a host per source. The bound is 465 MB; the highest peak was 350 MB.
- In the first three rows all five mock sources share 127.0.0.1, so OkHttp's limit of 15 requests per host (`Network.kt`) held them to 15 page waits at once, as the site's log shows. The last two rows give each source its own host (`s0.localhost` and so on), as real sources have, and reach the full 25.
- Serial time is mostly the site's wait. Real sources that limit their request rate will gain less.
- 10 / 15 gains nothing more here. At that rate the one-process mock site and core share the machine; which of them limits it was not measured.
- The scratch data sat on a tmpfs, so the pages in temporary files are not in core's `VmRSS`.
- Pages wait in temporary files, not in the 256 MB heap.

## Native gate

`BENCH_NATIVE=1 .claude/skills/bench-miharchy/scripts/gate.sh night-shift-downloads . 5` exits 0 with 0 hard failures, and `gates.json` is unchanged. `paged-ltr-2000.rss.all.core.max`: median 431112, worst 458100 (bounds 465000 and 515000).
One close finding, `paged-ltr-2000w.rss.phases.sweep.vram.max` (median 244428, bound 240000), ran again as the gate prescribes, and the rerun was clean.

## Rules and keys

- One chapter per source at a time, the first queued one of each source in queue order. Mihon v0.21.3 picks sources the same way (`Downloader.kt:229-239`), but also starts a source's next chapter while the last pages of the one before arrive. Core does not.
- Queue keys: `T` / `B` move the manga to the top or bottom of its source, `C` takes the manga out, `s` starts the download now.
