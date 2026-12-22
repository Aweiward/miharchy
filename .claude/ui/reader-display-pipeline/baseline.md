# Baseline: clean 24a453e

Code rev for every run: `24a453e`, no `+dirty`. Sway headless, 2752x1152 and the bench sizes. Times are ms.
Median of 5 reps (rep 0 is warm-up), range in brackets.

## Turns (request to page shown)

| run | paced p99 native | paced p99 QML | sweep p99 native | sweep p99 QML |
|---|---|---|---|---|
| paged-ltr 2000w | 1.79 (1.72-1.95) | 1.71 (1.67-1.73) | 0.77 (0.75-0.86) | 4.36 (3.35-4.84) |
| paged-rtl 2000w | 1.74 (1.72-1.84) | 1.73 (1.70-1.84) | 0.81 (0.75-1.08) | 4.20 (4.05-4.38) |
| paged-vertical 2000w | 1.80 (1.77-1.96) | 1.78 (1.68-2.11) | 0.94 (0.78-1.26) | 4.05 (1.95-4.47) |

`paced.p99` over 30 samples is the worst paced turn. Longest frame interval at paced p99: native 6.11, QML 19-20.

## Webtoon (steady scroll, no discrete turns: frame intervals)

| run | interval p99 native | interval p99 QML | dropped native / QML |
|---|---|---|---|
| strip 2000w | 6.08 (6.07-6.09) | 6.11 (6.07-6.16) | 0 / 2 |

## Open

| run | native | QML |
|---|---|---|
| paged ltr/rtl/vertical open.ms | 42-43 | 60-61 |
| strip open.ms | 49 (48-55) | 73 (71-74) |
| opentrace-ltr shown | 52 (50-69) | 64 (63-68) |
| opentrace-webtoon shown | 50 (50-63) | 76 (74-80) |

## Single click to turn (`ui-dblclick-vert-base 2000h`, 10 clicks a rep)

Native about 0.8, QML about 1.1. Per-rep medians are in `rdp-base-click-{ng,qml}-h`.

## Memory (KiB, sweep or scroll phase max)

| run | RSS native | RSS QML | VRAM native | VRAM QML |
|---|---|---|---|---|
| paged-ltr 2000w | 341872 | 363712 | 231060 | 212332 |
| paged-rtl 2000w | 341232 | 359516 | 231288 | 203140 |
| paged-vertical 2000w | 341372 | 360316 | 231032 | 204620 |
| strip 2000w | 336236 | 565460 | 176412 | 415824 |

## Native gate (`rdp-base-ng`, rerun `rdp-base-ng-rerun`)

0 hard failures. 11 close lines:

1. coldstart-2000w coldstart.rows median 619 > 560
2. coldstart-2000w coldstart.rows 5 of 5 reps > 585
3. coldstart-5000w coldstart.covers median 1212 > 1150
4. coldstart-5000w coldstart.covers 5 of 5 reps > 1200
5. coldstart-5000w coldstart.rows median 949 > 800
6. coldstart-5000w coldstart.rows 5 of 5 reps > 845
7. paged-ltr-2000w turns.paced.p99 median 1.79 > 1.5
8. paged-rtl-2000w turns.paced.p99 median 1.74 > 1.5
9. paged-vertical-2000w turns.paced.p99 median 1.80 > 1.5
10. paged-ltr-2000 rss core.max median 506436 > 465000
11. paged-ltr-2000 rss core.max 2 of 5 reps > 515000

## Parity items at 24a453e

See the table in `design.md`: A43, A44, A45, A46, A77 missing. A48 has a HUD count and no setting. A50 dims only.
A51 has 5 tints with one blend mode. A52 and A53 exist through `MultiEffect` (one view-sized FBO).

## Tests

On clean `24a453e`, before the first code change:

- `npm --prefix window test`: 1110 of 1110 pass.
- `lint:qml`: 136 warnings.
- Native `window.log` in a click run has 3 `ReaderView.qml[195]` `Cannot read property 'mode' of null` warnings. Step 0 fixes them.
- Native `window.log` also has `Images.js[132] TypeError: Property 'write' of object ... is not a function`. It predates this branch. The clickproof later showed that it leaves a page blank for good; `318fc0a` fixes it.
