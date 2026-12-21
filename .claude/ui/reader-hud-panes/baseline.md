# Reader HUD, Updates & History Panes: Baseline

Measured on `bae86ec` (current `main`, containing PR #453 `ui/detail-pane` tip `e2f49b2` and PR #454 `verify-miharchy` docs fix) in `/home/ethos/.cache/miharchy-bench/trees/ui-work` on branch `ui/reader-hud-panes` before any code changes.

## Setup

- Fixtures:
  - `lib-2000w` (2000 library titles with grid covers + 200-page reading fixtures) for `coldstart`, `library-scroll`, and `paged`.
  - `lib-226` (226 library titles, 492 update rows) for `updates`.
  - `lib-2000h` (reflinked copy of `lib-2000n` with 100 realistic history entries across ~12.5 days, plus the 3-chapter 20-page `next` reading fixture) for `history`, input flows, and screenshots.
- Window: real Quickshell window on headless sway (`WLR_BACKENDS=headless`, gles2). Performance runs use `3440x1440@165Hz` scale `1.25`; input flows and screenshots use `1440x900`, `1100x900`, `820x900`, and `560x900` at scale `1`.
- Rep 0 of every multi-rep bench run is the warm-up and is left out.

## Cold start, Updates, and History open times (5 runs of 5 reps each)

### `coldstart-2000w` (`rhb-1`..`rhb-5`)

| metric | rhb-1 | rhb-2 | rhb-3 | rhb-4 | rhb-5 | median (min-max of run medians) |
|---|---|---|---|---|---|---|
| firstFrame ms | 277.3 | 279.8 | 287.2 | 285.3 | 285.7 | 285.3 (277.3 - 287.2) |
| rows ms | 618.5 | 617.1 | 614.0 | 626.8 | 624.2 | 618.5 (614.0 - 626.8) |
| covers ms | 897.1 | 892.6 | 888.7 | 903.0 | 897.1 | 897.1 (888.7 - 903.0) |
| window RSS max kB | 281,700 | 282,200 | 280,100 | 281,200 | 281,500 | 281,500 (280,100 - 282,200) |
| window VRAM max kB | 180,400 | 182,400 | 182,400 | 182,400 | 180,400 | 182,400 (180,400 - 182,400) |
| core RSS max kB | 246,700 | 237,600 | 235,900 | 244,500 | 236,700 | 237,600 (235,900 - 246,700) |

### `updates-226` (`rhb-1`..`rhb-5`)

| metric | rhb-1 | rhb-2 | rhb-3 | rhb-4 | rhb-5 | median (min-max of run medians) |
|---|---|---|---|---|---|---|
| updates ms | 48.66 | 53.00 | 52.96 | 49.02 | 47.66 | 49.02 (47.66 - 53.00) |
| updates full ms | 31.38 | 33.73 | 35.18 | 31.72 | 30.80 | 31.72 (30.80 - 35.18) |
| updates rows | 492 | 492 | 492 | 492 | 492 | 492 |
| window RSS max kB | 277,300 | 273,000 | 272,700 | 276,800 | 276,700 | 276,700 (272,700 - 277,300) |
| window VRAM max kB | 184,500 | 184,500 | 182,400 | 184,500 | 184,500 | 184,500 (182,400 - 184,500) |
| core RSS max kB | 418,500 | 410,800 | 410,500 | 402,000 | 426,600 | 410,800 (402,000 - 426,600) |

### `history-2000h` (`rhb-1`..`rhb-5`)

| metric | rhb-1 | rhb-2 | rhb-3 | rhb-4 | rhb-5 | median (min-max of run medians) |
|---|---|---|---|---|---|---|
| history ms | 62.65 | 62.88 | 62.43 | 63.20 | 62.24 | 62.65 (62.24 - 63.20) |
| history full ms | 47.21 | 47.17 | 47.44 | 48.30 | 46.95 | 47.21 (46.95 - 48.30) |
| history rows | 100 | 100 | 100 | 100 | 100 | 100 |
| window RSS max kB | 299,000 | 300,000 | 299,700 | 299,900 | 299,300 | 299,700 (299,000 - 300,000) |
| window VRAM max kB | 180,400 | 182,400 | 182,400 | 182,400 | 180,400 | 182,400 (180,400 - 182,400) |
| core RSS max kB | 250,700 | 240,200 | 244,900 | 243,600 | 244,900 | 244,900 (240,200 - 250,700) |

## Library scroll and Reader turns (5 measured reps + 1 warm-up each)

### `library-scroll-2000w` (`rhb-1`)

| metric | median | min - max across 5 reps |
|---|---|---|
| interval p99 ms | 6.208 | 6.080 - 6.279 |
| dropped frames | 1 | 0 - 2 |
| blank samples | 0 | 0 - 0 |
| window RSS max kB | 305,572 | 305,360 - 306,544 |
| window VRAM max kB | 180,372 | 180,368 - 182,424 |

### `paged-ltr-2000w`: QML view (`rhb-1`) vs Native surface (`rhb-n1`)

| metric | QML view median (min - max) | Native surface median (min - max) |
|---|---|---|
| open ms | 58.58 (56.51 - 60.85) | 43.50 (41.24 - 44.93) |
| paced turn p99 ms | 1.736 (1.709 - 6.255) | 1.808 (1.788 - 1.853) |
| paced worst turn ms | 1.736 (1.709 - 6.255) | 1.808 (1.788 - 1.853) |
| burst turn p99 ms | 1.402 (1.218 - 5.629) | 0.769 (0.728 - 0.877) |
| burst worst turn ms | 1.402 (1.218 - 5.629) | 0.769 (0.728 - 0.877) |
| sweep turn p99 ms | 1.459 (1.406 - 1.982) | 0.854 (0.798 - 1.129) |
| sweep worst turn ms | 1.747 (1.455 - 2.400) | 1.006 (0.805 - 1.558) |
| jank paced p99 ms | 14.23 (13.30 - 15.75) | 6.069 (6.061 - 6.167) |
| failed turns | 0 | 0 |
| window RSS max kB | 367,520 (360,836 - 369,160) | 342,124 (339,172 - 343,508) |
| window VRAM max kB | 207,864 (204,616 - 223,244) | 244,352 (238,532 - 244,356) |

## Reader inputs, visibility, and coverage (1440x900, `ui-reader-flows`)

| Action | Keyboard inputs | Mouse inputs |
|---|---|---|
| Open chapter list | none in reader (`Esc` leaves reader: 1 from detail, 2 from library) | none (no clickable control) |
| Bookmark | 1 (`b`) | none (no clickable control) |
| Open settings | 1 (`s`) | none (no clickable control) |
| Go to next chapter | 1 (`]`) | none (no clickable control) |
| Jump to a page (page 10) | 4 (`g`, `1`, `0`, `Enter`) | none (no clickable scrubber) |

- **Visibility duration:** Permanent (never hides). No top bar, no bottom bar, no auto-hide.
- **Page coverage while reading (at 1440x900):** Bottom-left chapter text (`33x15` px at `x=12, y=873`) + bottom-right indicator (`231x15` px at `x=1197, y=873`) = **3,956 px² (0.31% of 1440x900)** permanently drawn (never hides, and overlaps full-bleed / webtoon pages at the bottom corners).

## Updates and History inputs (1440x900, `ui-panes-flows`)

| View | Keyboard inputs for 4 chapter lists | Mouse inputs for 4 chapter lists |
|---|---|---|
| Updates (`4682` rows) | no direct route (`Enter` opens reader, no pane) | no direct route (double-click opens reader, no pane) |
| History (`100` rows) | no direct route (`Enter` opens reader, no pane) | no direct route (double-click opens reader, no pane) |

## Tests and lint on `bae86ec`

- `npm --prefix window test`: **1090 / 1090 pass**
- `npm --prefix window run lint:qml`: **136 warnings**
- Gate code hash (`40805fbc2b18`, bench `4a7e2aa89298`) matches `uie-g` (`7ec303a`): exit 1, 0 hard failures, 7 close lines (`coldstart-2000w.rows`, `coldstart-5000w.rows`, `coldstart-5000w.covers`, `paged-ltr-2000` core RSS).

## Screenshots

Saved in `.claude/ui/reader-hud-panes/screenshots/`:
- `base-{1440,1100,820,560}-updates.png`
- `base-{1440,1100,820,560}-history.png`
- `base-{1440,1100,820,560}-reader-hidden.png` (default reader; bottom status text is permanent)
- `base-{1440,1100,820,560}-reader-shown.png` (reader with settings panel `s` open)
