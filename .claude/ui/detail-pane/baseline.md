# Detail pane: baseline

Measured on the untouched `2a34333` (the parent of `ui/detail-pane`), in a detached worktree. Nothing here ran on the branch.

## Setup

- Library: fixture `lib-2000w`, 2000 titles (the brief asked for at least 50). The scenarios open the real window against a scratch miharchy-core that serves it.
- Window: the real Quickshell window on headless sway. Scroll and cold-start numbers use the harness default output (3440x1440 at 165 Hz, scale 1.25, a window of 2752x1152). Input counts and screenshots use a 1440x900 output at scale 1.
- Harness: `.claude/skills/bench-miharchy` (`gate.sh`, `bench.sh`). The aggregation script is `agg.py` in this folder.
- Noise: 5 independent runs of 5 reps each (`uib-g`, `uib-n2` to `uib-n5`). Rep 0 of each run is the warm-up and is left out. The last column is the min and max of the 5 run medians. A change smaller than that spread is not a finding.

## Library open time (cold start, 2000 titles)

`rows` is the time until the library's rows are on screen. `covers` is the time until the first screen of covers is ready.

| metric | uib-g | uib-n2 | uib-n3 | uib-n4 | uib-n5 | spread across runs (min-max of medians) |
|---|---|---|---|---|---|---|
| firstFrame ms | 270.8 | 271.5 | 271.7 | 272.5 | 267.2 | 267.2 - 272.5 |
| rows ms | 610.7 | 610.2 | 609.6 | 612 | 609.9 | 609.6 - 612 |
| covers ms | 905.5 | 899.7 | 896.8 | 902.6 | 899.1 | 896.8 - 905.5 |
| window RSS max kB | 2.789e+05 | 2.783e+05 | 2.793e+05 | 2.781e+05 | 2.783e+05 | 2.781e+05 - 2.793e+05 |
| window VRAM max kB | 1.824e+05 | 1.824e+05 | 1.804e+05 | 1.824e+05 | 1.824e+05 | 1.804e+05 - 1.824e+05 |
| core RSS max kB | 2.394e+05 | 2.385e+05 | 2.47e+05 | 2.4e+05 | 2.464e+05 | 2.385e+05 - 2.47e+05 |

## Library scroll (2000 titles)

| metric | uib-g | uib-n2 | uib-n3 | uib-n4 | uib-n5 | spread across runs (min-max of medians) |
|---|---|---|---|---|---|---|
| interval p99 ms | 6.313 | 6.683 | 6.578 | 6.548 | 6.582 | 6.313 - 6.683 |
| dropped frames | 1 | 2 | 2 | 1 | 3 | 1 - 3 |
| blank samples | 0 | 0 | 0 | 0 | 0 | 0 - 0 |
| window RSS max kB | 3.09e+05 | 3.074e+05 | 3.073e+05 | 3.076e+05 | 3.081e+05 | 3.073e+05 - 3.09e+05 |
| window VRAM max kB | 1.824e+05 | 1.824e+05 | 1.824e+05 | 1.824e+05 | 1.824e+05 | 1.824e+05 - 1.824e+05 |
| core RSS max kB | 2.516e+05 | 2.436e+05 | 2.437e+05 | 2.515e+05 | 2.495e+05 | 2.436e+05 - 2.516e+05 |

RSS and VRAM are the maximum over the run, sampled every 200 ms (`rss.tsv`): the window's RSS, the window's VRAM, and core's RSS. With the library shown, the cold-start run peaks at about 278 MB window RSS, 182 MB VRAM and 240 MB core RSS.

## Gate verdict on the baseline

`gate.sh uib-g ui-base 5` exits 1 on the untouched baseline. These lines are what it printed. The branch must fail the same way or better.

    GATE FAILED library-scroll-2000w.libraryScroll.blankSamples: worst 5 > 0 by more than 1.5x
    GATE FAILED library-scroll-5000w.libraryScroll.blankSamples: worst 1 > 0 by more than 1.5x
    GATE CLOSE coldstart-2000w.coldstart.covers: median 905.4748689997941 > 900
    GATE CLOSE coldstart-2000w.coldstart.rows: median 610.698156000115 > 560
    GATE CLOSE coldstart-2000w.coldstart.rows: 5 of 5 reps > 585, worst 616.2161459997296
    GATE CLOSE coldstart-5000w.coldstart.covers: median 1225.1321570002474 > 1150
    GATE CLOSE coldstart-5000w.coldstart.covers: 5 of 5 reps > 1200, worst 1236.7875729999505
    GATE CLOSE coldstart-5000w.coldstart.rows: median 940.9479809999466 > 800
    GATE CLOSE coldstart-5000w.coldstart.rows: 5 of 5 reps > 845, worst 957.8330619996414

Two things are already failing before any change. The cold-start `rows` and `covers` medians sit above their bounds (611 ms against 560, 905 ms against 900). The scroll `blankSamples` rule fails in one rep out of five (worst 5, bound 0). In the 5 noise runs the blank samples stayed at 0 in every median, so that rule fails on a rare rep, not on the median.

## Inputs on the baseline

An input is one key press or one click. A double click counts as 2. Measured by `ui-flows.js` and `ui-actions.js`, which drive the real window. `ui-hints.js` only lists the hint bar's clickable parts. The counts for the 4 titles come from one run, `uib-flows3`. The two runs before it (`uib-flows`, `uib-flows2`) returned no result because of a bug in my scenario file, which I fixed.

| Task | Keyboard | Mouse |
|---|---|---|
| See the chapter lists of 4 neighbouring titles | 10 (Enter, then Esc, `l`, Enter for each next title) | 11 (double click, then "esc back" click and a double click for each next title) |
| Mark one chapter read, from the grid | 2 (Enter, R) | 3 (double click, then the "R read" hint on the full page) |
| Mark a whole manga read, from the grid | 1 (R) | none: the grid's hint bar has no R and there is no pointer route |
| Download from the grid | 1 (d), then the menu | 3 (double click, then the "d download" hint on the full page) |
| Change categories from the grid | 1 (C) | 3 (double click, then the "c categories" hint on the full page) |

The window was read back for the keyboard rows, for mark one chapter read, and for the 4-title task. The mouse routes for download and categories were counted from the full page's hint bar (listed by `ui-hints.js`). `ui-actions.js` ran the clicks, and its end check was a 3 second timer, not a read-back. The counts do not include the Esc or "esc back" that returns to the grid.

Right click: the baseline code has no right-button handler in `window/` or `plugin/` (a grep for `RightButton` and `acceptedButtons`, not a driven test). `hoverEnabled` appears once in `window/`, in `HintBar.qml`, and once in `plugin/Mark.qml`.

## Screenshots

In `screenshots/`, named `base-<width>-library.png` and `base-<width>-detail.png` for widths 1440, 1100, 820 and 560 (all 900 high, scale 1). `library` is the grid. `detail` is the full page after Enter.
