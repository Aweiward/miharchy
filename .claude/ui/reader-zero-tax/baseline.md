# Baseline, 20e2c71

Product code is 20e2c71 in every row. The runs name 20e2c71, 96752e2 or its working tree with one bench step changed: those commits touch only `.claude/` (`git diff 20e2c71 96752e2 -- window core native shell` is empty). The window is 2752x1152 in headless sway. Reps leave out rep 0, a warm-up, unless a row says otherwise.

## Blank frames while a page decodes again

`rzt-b2-re-ng`, `rzt-b2-re-qml`: 32 changes, 6 runs each, warm-up included. A blank frame is one grabbed frame where more than 2% of the rows of a page's place are black from side to side.

| surface | blank frames | of | where |
| --- | --- | --- | --- |
| native | 497 | 14847 | strip: 3 to 8 frames for each width, split, turn, crop and levels change; paged: 1 frame for crop, levels on, levels off |
| QML | 751 | 14685 | strip: 1 to 10 frames for each width, split, turn and crop change; paged: 59 frames for crop |

What limits it on native: the strip drops its tiles when the decode starts, and a tile draws only after a worker cuts it and a frame uploads it. On QML the strip image drops its texture as soon as `sourceSize` changes, and a crop empties `source` until the scan is in.

A first run at strip width 60% (`rzt-b-re-*`) is thrown out: the strip was wider than the page's own 1380 px, so native decoded nothing.

## Source requests

`rzt-b-net-ng`, `rzt-b-net-qml`, 5 reps, the real core route against a mock source's site that answers in 150 ms. One 40-page chapter: open, 10 pages forward, 10 back, close, reopen.

| | native | QML |
| --- | --- | --- |
| requests again, forward | 2 | 0 |
| requests again, 10 back | 10 | 8 |
| requests again, reopen | 5 | 4 |
| back turn p50, ms | 172.4 (171.9 to 172.6) | 1.1 (1 to 1.1) |
| back turn max, ms | 189.9 (189.2 to 191.7) | 5.9 (5.7 to 6.3) |
| reopen, ms | 189.9 (183.7 to 201.3) | 195.6 (195.3 to 198) |
| open, ms | 428.5 (423.2 to 432.5) | 441.8 (439.4 to 445.2) |

So the audit's B01 and B03 still hold at 20e2c71. Core keeps no page image on disk; only the page list is in memory, for 50 chapters. The window looks 3 pages ahead and QML holds 2 behind, which hides its refetches from the turn time. The site's 150 ms limits the native back turn.

## Filters

`rzt-b-f-*`, off, on, on, off, 6 reps an arm. Peak VRAM in MiB.

| | off | on |
| --- | --- | --- |
| QML paged-ltr | 198.4 (196.4 to 217.1) | 248.6 (246.5 to 264.5) |
| QML strip | 408.1 (406.1 to 426.3) | 453.2 (452.2 to 454.2) |
| native paged-ltr | 227.0 (224.9 to 236.6) | 230.9 (224.9 to 238.7) |
| native strip | 178.1 (178.1 to 198.4) | 178.2 (178.1 to 178.2) |

| | off | on |
| --- | --- | --- |
| QML paced p99, ms | 1.74 (1.71 to 1.88) | 1.75 (1.70 to 6.43) |
| QML worst turn of the sweep, ms | 4.44 (4.23 to 4.67) | 6.43 (4.50 to 9.31) |
| native paced p99, ms | 1.76 (1.73 to 1.79) | 1.74 (1.72 to 1.78) |
| QML window RSS, paged | 349.7 | 355.9 |
| native window RSS, paged | 334.8 | 331.9 |

The jump is `pagesLayer.layer`: one RGBA texture the size of the view, plus what the driver keeps for its render target.

## Open, cold start, gate, tests

- QML cold start at 2000 titles: rows 611 ms (608 to 617), covers 890 ms (881 to 893).
- QML reader open: 62 ms to a page shown (62 to 64), paged-ltr.
- Native gate `rzt-base-ng`, 5 reps: 0 hard failures, 10 close lines: coldstart-2000w rows median 615.7 and 5 of 5 reps; coldstart-5000w covers median 1205.0 and 4 of 5 reps; coldstart-5000w rows median 942.1 and 5 of 5 reps; paged-ltr, paged-rtl and paged-vertical 2000w paced p99 1.74, 1.77, 1.80; paged-ltr-2000 core RSS median 504676 kB.
- `npm --prefix window test` 1121 of 1121. `lint:qml` 136 warnings.
- Clickproof with the new matrix on native: 2972 of 2972.
