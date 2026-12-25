---
name: bench-miharchy
description: Measure Miharchy's speed and memory on real pages and covers - cold start, library grid scroll, chapter open, page turns (paged ltr, rtl, vertical), webtoon strip scroll, Updates load - with the real window on a headless sway output shaped like the user's monitor, against a scratch miharchy-core. Use before and after any change that could move a number, and to back every perf claim with raw runs. Never touches the user's core, desktop or home.
---

# bench-miharchy

The real window (`window/`, patched with verify-miharchy's driver) runs on a headless sway (`WLR_BACKENDS=headless`, gles2 on the GPU) at 3440x1440 @ 165 Hz, scale 1.25, so frames are paced like the user's monitor. Each rep gets a fresh scratch core on a random port, loaded from a fixture snapshot. Nothing reaches the user's core (4590, 4591), `~/.config/miharchy` or the live Hyprland session.

## Run

```sh
s=.claude/skills/bench-miharchy/scripts
$s/bench.sh fixture 2000                            # once per size: builds ~/.cache/miharchy-bench/fixtures/lib-2000
$s/bench.sh run after . paged 2000 5 ltr            # 1 warm-up + 5 reps of a scenario, label "after"
BENCH_TIMEOUT=2400 $s/bench.sh run proof . ui-clickproof 2000h 1   # a rep is cut off at 300 s unless BENCH_TIMEOUT says
$s/suite.sh base .claude/worktrees/base 5           # every scenario for one tree
python3 $s/summarize.py base after                  # medians (min-max) side by side; rep 0 left out
$s/gate.sh after .claude/worktrees/perf 5          # runs what .claude/perf/gates.json names; exits 1 on a broken gate
```

The reader's color filters have two checks of their own:

```sh
$s/filters.sh f 4 paged:ltr paged:rtl paged:vertical strip:   # filters off vs all on, both surfaces, off,on,on,off
python3 $s/filters-table.py f                                  # medians, ranges and a rank-sum p per metric
python3 $s/look-check.py <qml results> <native results>         # ui-look-shots pixels; look-fixture.py builds its chapter
```

`BENCH_LOOK=1` turns every filter on in `paged` and `strip`. Only `look-check.py` sees a shader that fails to load: a timing run passes without it.

The reader's proofs, each with a report that exits 1 when it does not hold:

```sh
$s/clickproof.sh <label> . [shards]          # every HUD control and tap zone, 4 modes x 6 layouts x 4 inversions, in parallel windows
python3 $s/clickproof-report.py <dir> [<dir of a run with BENCH_PATCH=$s/swallow.patch>]
MIHARCHY_BENCH_DIR=<look-fixture dir> $s/bench.sh run <label> . redecode 40 5    # then redecode-report.py <label>: blank frames, from pixels; the fixture needs look-fixture.py's tall page
$s/bench.sh run <label> . refetch 2000net 5  # then refetch-report.py <label>: what a source's site is asked, phase by phase
```

`fixture-net.py` builds `lib-2000net`: a mock source, installed as a signed extension in the scratch core, whose site (`mocksite.py`) logs each request. `BENCH_PATCH=<file>` applies a deliberate break to a run's copy of the window; the tree stays clean.

The gate reads each rule in three classes (P3, `.claude/perf/05-phase3.md`). Hard fails at once: a rep past 1.5 times a bound, an `"of": "any"` rule broken by any rep, errors, missing data. Close runs the scenario once more as `<label>-rerun`, and the gate passes only if the rerun is clean: a median over its bound, 2 or more reps over a worst bound, a slow core fsync in the window. One rep over a worst bound, inside 1.5 times, is a note. A rule's `"reps"` raises its scenario's reps: the first-start webtoon stall probe (`opentrace-webtoon-2000`, native only) takes 55.

`BENCH_NATIVE=1` before `bench.sh run` or `gate.sh` draws the pages with the native page surface (`native/`, built from the tree under test into `$TMPDIR/miharchy-bench/native-<source hash>`), with exactly what the launcher sets for it (the tree's `window/native.sh`: the module on `QML_IMPORT_PATH`, `QV4_GC_TIMELIMIT=1`). Without it the window runs with `MIHARCHY_NATIVE_PAGES=0`: the QML page view, which the window draws only where the module is missing or that flag asks for it. A label holds runs of one flag only; the gate row's code hash covers `native/` and the flag. A native paged, strip or open run the surface did not draw fails the gate, and so does a run without the flag that the surface drew.

Every bench folder shares one headless screen, so `bench.sh` takes one lock, `~/.cache/miharchy-bench/.lock`, whatever `MIHARCHY_BENCH_DIR` says. Two windows at once tile to half width.

`BENCH_WRITES=1` records every byte core and its host write under the run's data folder (`core/writes.tsv`); `disk-report.py <label>` sums them by folder.

Raw runs stay in `~/.cache/miharchy-bench/runs/<label>/<scenario>-<size>-<rep>/`: `window.log` (every `DRIVER BENCH` line), `rss.tsv` (every 200 ms: ms, window Rss kB, Pss kB, VRAM kB, image-folder bytes, core RSS kB) and `core/core.log`. `results/<label>/` holds one JSON per rep.

## Scenarios (`steps/`)

| scenario | measures |
|---|---|
| coldstart | launch to the first frame, to the first frame with library rows, and to every cover in view Ready; frames watched from the first event-loop turn after the window is built |
| library-scroll | grid scrolled 3000 px/s for 10 s: frame intervals, dropped frames (10 ms or more), blank covers at 10 Hz |
| paged (mode ltr, rtl, vertical) | open to page 0; key to page shown for 30 paced, 20 burst and 149 sweep turns; each turn's longest frame interval |
| strip (mode `slices` on fixture `<size>s`) | webtoon open; strip scrolled 2500 px/s for 10 s; blank samples at 10 Hz and the pages in view. The webtoon chapter's second page is 16,000 rows, so its scroll never fetches a page; `slices` (`bench.sh slices <size>`) crosses about six 690x1600 slices |
| diag (mode ltr, rtl, vertical) | not gated: 30 paced turns, each split into key -> handled (the QML key path), handled -> next frame, key -> shown |
| ui-look-shots (fixture of `look-fixture.py`) | screenshots: each color look, each wide-page mode, the s panel; not a timing |
| opentrace (mode, `-plain` for no scan) | the first frame of each open stage |
| updates | the Updates view's load, to rows or failure |
| source (fixture `src`) | a MangaDex chapter through core: network-bound |

Timing is `Date.now()` at `afterAnimating` on the GUI thread (1 ms). Presentation adds up to one refresh (6.1 ms).

## Fixtures

`fixtures.py` writes the library into a stopped core's `core.db`, shaped by `shape.json` (chapters, read and categories per manga, counts only, from a real library), with real covers in core's cover cache and two downloaded `.cbz` chapters of real pages. It needs, under `~/.cache/miharchy-bench/fixtures/`:
- `raw/<chapter>/`: real pages. Three manga chapters (1440x2048 JPEG) and two webtoon chapters (690 px wide PNG strips, folder names starting `Zero_Scans`), downloaded through a scratch core with the Keiyoushi MangaDex extension.
- `covers/`: 40 real MangaDex covers.
- `shape.json`: a list of `{chapters, read, cats}`.

The fixture clock is its build time, so Updates has recent chapters. Rebuild a fixture older than a few weeks.
