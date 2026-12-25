# Review: ui/gate-exit-zero, round 2

Tree `/home/ethos/.cache/miharchy-bench/trees/ui-work`. Branch `perf/gate-exit-zero`. HEAD `168b8d0`. Read only, apart from this file. No build, test, or bench.

Most severe first. Each finding has a file, a line, a failing sequence, and a confidence.

## 1. The finished gate, jump, real-page, clickproof and filter runs are `f141009`. HEAD is `168b8d0`.

`.claude/ui/gate-exit-zero/report.md:12`
`.claude/perf/gate-runs.tsv:66-67`
`/tmp/claude-1000/s/023484206084/scratchpad/final.out:1`, `121`
`core/host/src/main/kotlin/yomi/host/Main.kt:127-128`

`final.out` starts and ends at `HEAD f141009`. Both gate rows name `f141009`. Every `g0-final`, `g0-final-b`, jump and real-page JSON names `rev` `f141009` with no `+dirty`. `168b8d0` changes `Main.kt`, so the host builds `NetworkHelper` at start. That is a code change after the gate.

Failing sequence:

1. Fill `report.md:12` with `168b8d0`.
2. Keep the gate, jump, real-page, clickproof and filter numbers from the `f141009` run.
3. The sentence "Every final number below is a run of this commit" is then false.

The incognito disk proof on `168b8d0` does not cover those other runs. `StartHostTest.kt:21` checks that the journal file exists after `startHost`. It does not re-run the gate.

Confidence: high.

## 2. The first final gate pass still has 2 close lines.

`/tmp/claude-1000/s/023484206084/scratchpad/g0-final.log:435-436`
`.claude/perf/gate-runs.tsv:66`
`.claude/skills/bench-miharchy/scripts/gate.sh:37-46`
`.claude/ui/gate-exit-zero/baseline.md:4`

The branch goal is a native gate exit of 0 with 0 close lines. `g0-final.log` prints two `GATE CLOSE` lines on `transition-2000n.transition.ms`: median 16.76 > 13, and 2 of 5 reps > 17, worst 19.76. `gate.sh` then reruns that scenario. `gate-runs.tsv` records `pass` and `reran transition-2000n`. `final.out:24` prints `GATE g0-final exit 0` after that rerun.

`g0-final-b.log` has no `GATE CLOSE` line. Its transition median is 11 (7.44–15) at line 412. `final.out:28` prints `GATE g0-final-b exit 0`. The second pass meets 0 close lines. The first pass does not.

Failing sequence:

1. Run the gate once on the final code, as `g0-final`.
2. The first table closes on `transition-2000n`.
3. A claim of 0 close lines on that first pass is false. Exit 0 comes from the rerun rule.

Confidence: high.

## 3. The `168b8d0` incognito run leaves the HTTP cache journal on disk. The named log does not print the disk report.

`.claude/skills/bench-miharchy/scripts/disk-report.py:3`, `12`, `50`
`/tmp/claude-1000/s/023484206084/scratchpad/g1-disk-incognito.log:1-6`
`~/.cache/miharchy-bench/runs/g1-disk-incognito/refetch-incognito-2000net-0/core/writes.tsv:4168`
`~/.cache/miharchy-bench/runs/g1-disk-incognito/refetch-incognito-2000net-0/window.log:9`
`~/.cache/miharchy-bench/data/g1-disk-incognito/refetch-incognito-2000net-0/host/cache/network/journal`
`.claude/ui/gate-exit-zero/report.md:101`
`.claude/ui/gate-exit-zero/review-handoff.md:11`

`g1-disk-incognito.log` holds only the six refetch JSON lines. It has no `disk-report.py` output.

The write logs still answer the count. On all 6 reps, every `writes.tsv` line is before the `open` mark. Rep 0: `open` is `1798213801260`. The 36 B write to `host/cache/network/journal.tmp` is `1798213798234`. After `open`, the log has 0 lines. The leftover walk finds 0 page images. `pages/` is empty. `net.tsv` shows the incognito read did fetch `/list`, `/url` and `/page`. Result JSON names `168b8d0` with no `+dirty`.

`disk-report.py` counts writes with `at >= open`. A journal write before `open` does not fail the run. The leftover file `host/cache/network/journal` is 36 B and starts with `libcore.io.DiskLruCache`. The leftover walk keeps a file only when the first bytes are an image, so the journal does not fail the run either.

On `f141009`, `g0-disk-incognito` wrote that same 36 B after `open`, and the report failed. `168b8d0` moves the write to host start. The bytes still land in the data folder.

The round-1 goal says an incognito read writes 0 bytes to any disk cache. `report.md:101` says an incognito read writes no page byte to disk. Those two sentences are not the same claim. The g1 logs support "no write after open, and no page image left". They do not support "0 bytes on disk" or "0 bytes to any disk cache".

Failing sequence:

1. Start core on `168b8d0`. Host start writes the 36 B journal header.
2. Open the chapter in incognito. The write log after `open` stays empty.
3. `disk-report.py` prints `nothing written` and `page images left: 0`, then `ok`.
4. The data folder still holds `host/cache/network/journal`.

Confidence: high.

## 4. Round-1 finding 1 is only partly fixed. The page already in flight can still write `pages/`.

`core/server/src/main/kotlin/miharchy/core/Browse.kt:412-415`
`core/server/src/main/kotlin/miharchy/core/PageCache.kt:200-201`
`core/server/src/test/kotlin/miharchy/core/PageReadTest.kt:211-217`
`.claude/ui/gate-exit-zero/report.md:75`, `120`

`chapter.pages` with `private` now calls `fill.stop()`. `stop()` marks the spot stale. The comment on `stop()` says the fill ends after the page it is on. That page still uses `keep = true`, so it can write `pages/`.

`PageReadTest` holds `/page1.png`, opens the chapter with `chapter.pages` and `private: true`, then checks that `/page2.png` was not asked. It does not check that page 1 stayed off disk.

The g1 disk run uses a fresh data folder. It never starts a normal fill, so it does not take this path. `report.md:75` already states the leftover. `report.md:120` still says finding 1 is Fixed.

Failing sequence:

1. Open a chapter in a normal read. The fill starts fetching page 1 and holds that request.
2. Close the reader. Open the same chapter with `chapter.pages` and `private: true`. `fill.stop()` runs.
3. Release page 1. The fill writes that page to `pages/`.
4. The test still passes, because it only checks that page 2 was not asked.

Confidence: high.

## 5. `disk-report.py` still misses some leftover page files, and it still ignores writes before `open`.

`.claude/skills/bench-miharchy/scripts/disk-report.py:12`, `16-18`, `25`, `50`
`.claude/skills/bench-miharchy/scripts/writeshim.c:22`
`window/ServerImage.qml:120-121`
`.claude/ui/gate-exit-zero/report.md:124`

Finding 5 in round 1 said the report checked only three folders. `aa6f222` now fails any after-open write outside `INCOGNITO_MAY`. Three gaps remain.

1. Writes count from `open` (`disk-report.py:3`, `50`). Finding 3 is this gap on the journal.
2. The leftover walk skips `covers` and `downloads` (`disk-report.py:25`). A page image left under `downloads/` does not fail the leftover check. A write under `downloads/` after `open` now fails, because that folder is not in `INCOGNITO_MAY`. A file that was already there, or a write the shim missed, can stay.
3. `writeshim.c:22` logs only paths under `WRITES_ROOT`. `ServerImage.qml:121` writes page bytes under `$XDG_RUNTIME_DIR/miharchy/images/`. That write never enters `writes.tsv`.

`folder()` uses `rel.startswith("core.db")` (`disk-report.py:18`). `core.db-wal` and `core.db-shm` then count as `core.db`, which the allow list permits. On the g1 runs those writes are before `open`, so this prefix did not hide an after-open write.

Failing sequence:

1. An incognito read writes a page image under `downloads/`, or the QML page view writes the page to the runtime image folder.
2. `disk-report.py` sums the write log from `open` and walks core's data folder.
3. The leftover walk skips `downloads/`. The runtime file is outside `WRITES_ROOT`.
4. The report can still print `ok`.

`Reader.ahead` returns no download in incognito. The QML path still writes the runtime file. `report.md:76` already says that folder is RAM.

Confidence: high for the report gaps. The g1 write logs show no after-open write on this bench path.

## 6. The rejection of round-1 finding 6 cites 369 MB. The final gate JSON does not.

`.claude/ui/gate-exit-zero/report.md:125`, `165`
`.claude/ui/gate-exit-zero/decisions.tsv:36`, `38`
`.claude/perf/gates.json:641-643`
`~/.cache/miharchy-bench/results/g0-final/paged-ltr-2000/*.json`
`~/.cache/miharchy-bench/results/g0-final-b/paged-ltr-2000/*.json`
`~/.cache/miharchy-bench/results/m3-g1small-a/paged-ltr-2000/*.json`
`~/.cache/miharchy-bench/results/m3-g1small-b/paged-ltr-2000/*.json`

`report.md:125` rejects the G1 RSS finding because "the gate's covers case measured 369 MB against 465 MB". The gate key is `paged-ltr-2000.rss.all.core.max`, max 465000.

On `f141009`, `rss.all.core.max` for `paged-ltr-2000` is:

- `g0-final`: 428848, 411648, 432000, 435784, 445744, 431808. Median 431904. Max 445744.
- `g0-final-b`: 409116, 414360, 431176, 424432, 409416, 428360. Median 419396. Max 431176.

All 12 values are under 465000. The gate line held on those two runs.

The 369 MB figure is not in those JSON files. `m3-g1small-a` and `m3-g1small-b` name `rev` `dd37913`. Their `paged-ltr-2000` medians are 393626 and 372344. Maxima are 428128 and 417044. `g0-final` `coldstart-5000w` core max goes up to 378664. None of those medians is 369000.

Failing sequence:

1. Read `report.md:125` as the measurement that rejects finding 6.
2. Open the final gate JSON for `paged-ltr-2000`.
3. The measured peak is about 432 MB median and 446 MB max on `g0-final`, not 369 MB.
4. The gate still passes. The cited number does not match the final runs.

`168b8d0` has no gate run, so these RSS values also do not cover HEAD. See finding 1.

Confidence: high that 369 MB is not the final gate measurement. The final `f141009` runs stayed under 465000.

## 7. The jump table says 7 final runs. The raw report counts 8.

`.claude/ui/gate-exit-zero/report.md:35`
`/tmp/claude-1000/s/023484206084/scratchpad/g0-jump-final.report:1`
`.claude/skills/bench-miharchy/scripts/redecode-report.py:90`
`~/.cache/miharchy-bench/tall-bench/results/g0-jump-final/redecode-40/{0..7}.json`

`report.md:35` labels the final jump column `Final (7 runs)`. `g0-jump-final.report` says `8 runs (first one a warm-up)`. `redecode-report.py:90` prints that note and still puts all 8 runs in the blank arrays. The 8 JSON files all name `f141009`. `blankFrames` is 0 on `strip-jump`, `strip-jump-levels` and `strip-jump-wider` in every file, including rep 0.

Failing sequence:

1. Fill the jump table from `g0-jump-final.report`.
2. Drop the warm-up and write `7 runs`.
3. The raw arrays in the report still have 8 values. A reader cannot match the table header to the log.

The blank-frame result is 0 in all 8 runs, so the 0-blank claim can still hold. The run count in the draft does not match the log.

Confidence: high.

## Claims the named logs support, with the limits above

- `gates.json` is unchanged on `dd37913..168b8d0`. The core RSS line is still 465000, worst 515000.
- Jump pixel-blank frames are 0 in all 8 `g0-jump-final` runs, alone, with a levels change, and with a width change. Soft frames are 4, 4–5, and 5.
- Real-page report: 24 of 24, pixel-blank 0, on `f141009`. `redecode.js:65-74` still changes the page size with each setting. `report.md:51` already states that caveat.
- Normal refetch on `f141009`: 0 refetches, reopen requests 0. Incognito refetch: reopen requests 10 and reopen refetches 10.
- Clickproof: QML and native both 3008/3008. Look report failures 0.
- QML strip filter VRAM in `g0-filters.report:61`: off 408.08 MiB, on 407.08 MiB. The on-minus-off change is about 0. The absolute VRAM is about 408 MiB.
- `lint-final.txt` and `lint-base.txt` each have 136 `Warning:` lines. The named handoff logs do not contain `npm test`. `decisions.tsv:45` says window 1123/1123 and lint 136 on `f141009`. That note is not a test log.
- `git diff dd37913..168b8d0` adds no `.png`, `.jpg`, `.webp` or `.mp4`.
- `g0-final` and `g0-final-b` result JSON have no `+dirty`. `final.out:122-123` shows the worktree dirty: `M .claude/perf/gate-runs.tsv` and `?? .claude/ui/gate-exit-zero/`. `gate.sh:29-32` checks only `window`, `core`, `native` and `shell`. A "clean tree" claim is stronger than that status. The code paths the gate checks were clean.
- `Library.js:547-549` stores `lower` as a non-enumerable property. `library.test.js:661-666` checks that a title sort leaves `JSON.stringify` unchanged.

## Report lines stronger than the evidence

- `report.md:12`: every final number is a run of this commit with a clean tree. The finished gate run is `f141009`. HEAD is `168b8d0`. The worktree was dirty during the `f141009` run.
- `report.md:35`: `Final (7 runs)`. The jump report counts 8 runs.
- `report.md:101`: an incognito read writes no page byte to disk. The g1 logs support no after-open write and no leftover page image on this bench path. The journal file remains. The fill can still finish one kept page. The window can still write a runtime image file.
- `report.md:120`: finding 1 Fixed. Later fill requests stop. The page in flight can still write.
- `report.md:124`: finding 5 Fixed, every write outside an allow list now fails. The count starts at `open`. The leftover walk skips `downloads`. Window image files are outside the shim.
- `report.md:125`: finding 6 rejected on 369 MB. The final gate JSON peaks at 445744 kB on `g0-final`.
