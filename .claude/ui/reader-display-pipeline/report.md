# Reader display pipeline: report

The color filters and the wide-page modes work on QML and on the native page surface. With all filters on, I measured no added turn time on either surface and no added dropped frames. One target is missed: **QML uses 45 to 50 MiB more VRAM while a filter needs the shader.** Native does not.

## Commits and worktree

- Start: `24a453e` (branch `ui/reader-clickproof`).
- Final product code: `5a0c41b`. Later commits change only bench scripts and docs.
- Branch: `ui/reader-display-pipeline`. Nothing is pushed.

`git worktree list`, taken before the commit that holds this report:

```
/home/ethos/Projects/miharchy                   24a453e [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work 1de73b3 [ui/reader-display-pipeline]
```

- Final HEAD: the commit that adds this report, one commit after `1de73b3`.

## What was built

| Item | QML | Native |
|---|---|---|
| Brightness -75% to +100%, tint with 6 blend modes, grayscale, invert | yes | yes |
| Reading mode "Default" (A77) | yes | yes |
| Split wide pages in webtoon, invert split order (A43 to A45) | yes | yes |
| Rotate wide pages, with invert direction (A46) | yes | yes |
| Hide the page counter (A48) | yes | yes |

All controls are in the `s` panel, as one scrolling list with the pinned hint bar.

One shader, `window/look.frag`, serves both surfaces. Dim and the default tint stay two plain rectangles, so they cost nothing. With every filter off, the shader and its layer do not exist.

## Audit gaps from the review of 24a453e: 5 of 5 closed

1. Every click writes a record to `clicks.jsonl`.
2. All 15 HUD controls run across the layout and inversion matrix, and the webtoon check reads the same state as the paged one.
3. The unit test counts `shown_unarmed` only where the HUD really showed.
4. Vertical-paged shots of real pages showed them stacked. Those shots are not committed.
5. The `Cannot read property 'mode' of null` warning is gone: 0 in 418 native and QML window logs.

## Proofs

Product code `5a0c41b`. The clickproof rows ran at `1de73b3`, which changes only the clickproof. The other rows ran at `5a0c41b`.

| Proof | QML | Native |
|---|---|---|
| Clickproof | 860 of 860 | 860 of 860 |
| Break 1: unarmed controls take the press | 417 fail, all unarmed | 412 fail, all unarmed |
| Break 2: center taps are swallowed | 119 fail, all unarmed center taps | not run |
| Drift, 10 cases | 1 to 3 px turns the page, 4 to 5 px presses the control | same |
| Tap rule in use (`dwell-aim`) | 17 of 17 | 17 of 17 |
| HUD flows | all pass | all pass |
| Pixel check at 1440, 1100, 820, 560 px | 12 looks within 1 of 255 of the Mihon math | same, and QML against native passes |

Tests: 1121 of 1121 pass (1110 before). `lint:qml`: 136 warnings (136 before).

Raw click records are in `~/.cache/miharchy-bench/runs/LABEL/ui-clickproof-2000h-0/clicks.jsonl`. The labels are:

- Clean: `xrestored-clickproof-qml`, `xrestored-clickproof-ng`.
- Broken: `xbrk-clickproof-qml`, `xbrk-clickproof-ng`, `xswallow-clickproof-qml`.

Both breaks were temporary edits to `ReaderView.qml`. The restored tree passes 860 of 860 on both surfaces.

Limits of the clickproof:

- The 720 matrix records use `paged-rtl` only.
- Webtoon records test unarmed and hidden taps. No webtoon record presses a control.
- A center tap turns nothing. Its only proof of reaching the page is that the HUD hides.

## Filter cost: off against all on

"All on" is grayscale, invert, brightness gain 1.2 and an overlay tint. 8 runs per side, order off, on, on, off. Times in ms, memory in MiB, medians.

| Measure | Native off | Native on | QML off | QML on |
|---|---|---|---|---|
| paged-ltr turn p99 (worst of 30) | 1.76 | 1.72 | 1.76 | 1.76 |
| paged-rtl turn p99 | 1.74 | 1.79 | 1.76 | 1.74 |
| paged-vertical turn p99 | 1.78 | 1.86 | 1.80 | 1.75 |
| paged-ltr worst sweep turn | 0.98 | 0.88 | 6.40 | 4.78 |
| paged-rtl worst sweep turn | 1.28 | 0.82 | 7.88 | 4.71 |
| paged-vertical worst sweep turn | 0.91 | 1.12 | 6.18 | 6.42 |
| webtoon frame interval p99 | 6.07 | 6.06 | 6.06 | 6.08 |
| webtoon longest frame | 6.22 | 6.43 | 43.41 | 41.76 |
| paged VRAM, range over 3 modes | 226 to 228 | 227 | 199 to 203 | 248 to 249 |
| webtoon VRAM | 178 | 178 | 408 | 454 |
| paged RSS, range over 3 modes | 333 to 334 | 336 to 345 | 353 to 355 | 354 to 356 |

No turn p99 differs: the smallest rank-sum p over the six paged cells is 0.29.

What limits the number. A paced turn is timed on the GUI thread, from the request to the frame that shows the prefetched page. The filter is a fragment shader that runs later, on the GPU. So the turn time cannot see it. The frame intervals can, and during webtoon scroll they stay at the 165 Hz refresh (6.06 ms) with filters on or off. GPU time itself was not measured. A slower GPU could behave differently.

Other points:

- Burst-turn p99 is bimodal on QML (about 1.2 or 4 ms) on both sides. It moves in both directions between off and on.
- Native RSS read up to 11 MiB higher with filters on in this run, and -2 to +3 MiB in the run before. I did not find the cause.
- QML VRAM rises because the filter draws the page view through one view-sized layer. A shader per page image might avoid the layer. I did not try it.

A CPU pixel pass was the other native option. It cost 6.4 ms per paged page and 20.6 ms per webtoon page on the decode thread, so I dropped it. The native surface is Qt's scene graph (QRhi), not SDL3.

## Baseline against after, filters off

`24a453e` against `5a0c41b`. 5 runs each, medians.

| Measure | Native before | Native after | QML before | QML after |
|---|---|---|---|---|
| paged-ltr turn p99 | 1.73 | 1.76 | 1.71 | 1.73 |
| paged-rtl turn p99 | 1.76 | 1.85 | 1.73 | 1.76 |
| paged-vertical turn p99 | 1.72 | 1.77 | 1.78 | 1.71 |
| paged-ltr sweep p99 | 0.78 | 0.85 | 4.36 | 4.21 |
| paged-rtl sweep p99 | 0.81 | 0.85 | 4.20 | 4.15 |
| paged-vertical sweep p99 | 0.78 | 0.80 | 4.05 | 4.40 |
| webtoon frame interval p99 | 6.08 | 6.06 | 6.11 | 6.06 |
| paged open | 42 to 43 | 43 to 44 | 60 to 61 | 58 to 59 |
| webtoon open | 49 | 53 | 73 | 71 |
| opentrace ltr shown | 52 | 51 | 64 | 63 |
| opentrace webtoon shown | 50 | 50 | 76 | 76 |
| single click to turn | 0.81 | 0.79 | 1.12 | 1.11 |
| paged RSS (MiB) | 334 to 336 | 331 to 337 | 351 to 355 | 352 to 354 |
| paged VRAM (MiB) | 224 to 226 | 226 | 198 to 207 | 198 |
| webtoon RSS (MiB) | 328 | 329 | 552 | 553 |
| webtoon VRAM (MiB) | 172 | 182 | 406 | 408 |

Where a time got worse, the before and after ranges overlap. Native webtoon open read 49 ms at `f020387`, which already had every feature. Native webtoon VRAM is a peak of single 200 ms samples. Its steady value is 169 MiB at `24a453e`, `f020387` and `5a0c41b`.

## Native gate: not worse than 24a453e

0 hard failures. 10 close lines, against 11 before.

1. `coldstart-2000w` rows median 617 > 560
2. `coldstart-2000w` rows 5 of 5 reps > 585
3. `coldstart-5000w` covers median 1221 > 1150
4. `coldstart-5000w` covers 5 of 5 reps > 1200
5. `coldstart-5000w` rows median 962 > 800
6. `coldstart-5000w` rows 5 of 5 reps > 845
7. `paged-ltr-2000w` paced p99 1.84 > 1.5
8. `paged-rtl-2000w` paced p99 1.74 > 1.5
9. `paged-vertical-2000w` paced p99 1.86 > 1.5
10. `paged-ltr-2000` core RSS median 502744 > 465000

The line missing from the baseline list is `paged-ltr-2000` core RSS "2 of 5 reps > 515000". The first pass of this run had it, and the rerun did not. The first pass also read `coldstart-2000w` covers at 902 > 900 once.

## Screenshots

In `screenshots/`.

- `look-allon-1440.png` and `widths-{1100,820,560}.png`: QML beside native with every filter on.
- `paged-wide-split-1440.png`, `paged-wide-rotate-1440.png`, `strip-wide-split-1440.png`: the wide-page modes.
- `panel-top-1440.png`, `panel-bottom-1440.png`, `panel-top-560.png`: the `s` panel.

The synthetic drag shot proves stacking only at 560 px. At the other widths the pages fill the view and carry the same bars, so no seam shows. That is why the stacking proof used real pages. Its picture is not committed.

## Review findings

Grok reviewed `b50806b`, then the changes after it.

Fixed:

- Native paged split drew a blank frame after a redecode (`6fa1215`). The bug predates this branch.
- The pixel check passed with differing frames. It now fails on them.
- Five weak clickproof checks (`eaf7249`).
- 12 center-tap records that could not fail (`1de73b3`). An unarmed tap must now hide the HUD.

Not changed:

- QML uses more VRAM with a filter on. Recorded above as a missed target.
- The wide and blend math exists in JS and in C++. Native reshapes pixels at decode, and the pixel check covers both.
- A pooled native node keeps a material pointer. The pointer is set only when the node has a texture, and the pool keeps the same texture.
- The native webtoon strip blanks a page while it decodes again, for example after you change a wide-page setting. `24a453e` does the same for zoom and width changes.

## Also found and fixed

- A dead image holder could leave a page blank for good (`318fc0a`).
- The `s` panel could open scrolled past its first rows (`b50806b`).
- With filters on, native allocated a view-sized layer while a chapter loaded, a 27 MiB peak (`5a0c41b`).

One behavior changed: a vertical drag in the pager now shows the next page while you drag.

## Calls left for you

1. **Presets and steps.** Brightness steps run -75% to +100%. Brighten is a gain on the page, so black ink stays black. Mihon raises the phone backlight instead.
2. **Names.** Mihon has no color dodge or burn. "Dodge / Lighten" is Lighten, "Burn / Darken" is Darken, and "Multiply" is Modulate. This matches Mihon.
3. **Panel.** One scrolling list now. Mihon uses tabs.
4. **QML VRAM.** Accept 45 to 50 MiB, or ask for the per-image shader.
5. **Merge.** The `ui/reader-*` stack is unmerged.
