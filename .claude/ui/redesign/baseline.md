# Redesign baseline (stage 0)

What `main` at `23cf551` looks like and measures, before the redesign in `SPEC.md`. Each later stage compares itself with this. Measured on 2026-12-30 with Qt 6.12.1, Quickshell 0.3.2 and Mesa 26.3.1 on a Radeon RX 9070 XT.

## Shots (C1, C5)

```sh
s=.claude/skills/verify-miharchy/scripts
$s/shots.sh capture ~/.cache/miharchy-redesign/<stage>                                       # about 1 minute, both sizes
$s/shots.sh compare ~/.cache/miharchy-redesign/baseline ~/.cache/miharchy-redesign/<stage>   # exits 1 on a difference
```

The baseline is in `~/.cache/miharchy-redesign/baseline/`: `1440x900/`, `1000x700/` and `manifest.json`. It holds 274 shots: 137 states at each size. To make it again, run `capture` on a checkout of `23cf551` that has this branch's `.claude/skills/verify-miharchy/`.

The seeded library: 245 manga, 7740 chapters (3340 unread, 283 downloaded, 330 bookmarked), 5 categories. Every cover, page and title is made up.

| Group | States | Names |
|---|---|---|
| library | 23 | `library`, `library-hover`, `library-selection`, `library-set-categories`, `library-remove-armed`, `library-next-chapters`, `library-menu`, `library-options`, `library-search`, `library-search-results`, `library-no-results`, `library-pane-toggle`, `library-pane-focus`, `library-grouped`, `library-list`, `library-modes`, `library-tracker-question`, `library-new-version`, `palette`, `palette-search`, `categories`, `categories-rename`, `categories-remove-armed` |
| manga | 19 | `manga`, `manga-menu`, `manga-selection`, `manga-remove-armed`, `manga-categories`, `manga-options`, `manga-downloads`, `manga-notes`, `manga-set-cover`, `manga-interval`, `manga-related`, `tracking`, `tracking-status`, `tracking-chapters`, `manga-scrolled`, `manga-no-chapters`, `manga-source-missing`, `manga-on-disk`, `migrate-search` |
| browse | 20 | `browse`, `browse-languages`, `source`, `source-filters`, `source-settings`, `source-saved`, `source-saved-remove`, `source-search`, `source-search-results`, `source-no-results`, `source-failed`, `source-local`, `manga-from-source`, `manga-duplicates`, `global-search`, `feed`, `feed-remove`, `extensions`, `extensions-add-repo`, `extension-details` |
| lists | 21 | `updates`, `updates-menu`, `updates-filter`, `updates-selection`, `updates-delete-armed`, `upcoming`, `history`, `history-menu`, `history-clear-armed`, `history-search`, `reading-card`, `statistics`, `downloads`, `downloads-clear-armed`, `restore`, `restore-confirm`, `sync-health`, `sync`, `sync-held`, `restore-failed`, `restore-done` |
| settings | 23 | `settings`, `settings-sources`, `settings-reader`, `settings-reader-display`, `settings-library-updates`, `settings-notifications`, `settings-downloads-folders`, `settings-sync-backups`, `settings-storage`, `settings-trackers`, `settings-login`, `settings-folder`, `check`, `check-selection`, `check-merge`, `setup`, `setup-confirm`, `setup-phone`, `migrate-from`, `migrate-to`, `migrate-match`, `migrate-confirm`, `migrate-done` |
| reader | 12 | `reader`, `reader-controls`, `reader-page-menu`, `reader-goto`, `reader-chapters`, `reader-settings-1`, `reader-settings-2`, `reader-settings-3`, `reader-chapter-end`, `reader-webtoon`, `reader-webtoon-controls`, `reader-failed` |
| themed | 7 | `themed-library`, `themed-options`, `themed-menu`, `themed-palette`, `themed-manga`, `themed-settings`, `themed-updates` |
| empty | 8 | `empty-library`, `empty-updates`, `empty-history`, `empty-browse`, `empty-extensions`, `empty-upcoming`, `empty-check`, `empty-downloads` |
| down | 4 | `down-library`, `down-updates`, `down-browse`, `down-settings` |

- **It repeats.** A second capture, and a third from a seed built again from nothing, matched this one. Only the two `sync` shots differed once: they show a file name with the second it was written. The manifest marks them `volatile`, and `compare` does not fail on them.
- **It notices.** `compare` failed on a copy with one changed pixel, one missing file, and one 300x300 patch that was one color level off.
- **Tolerance.** Up to 2000 pixels of a shot may be off by 1 of 255. Text edges move by that much from run to run, on 683 pixels at most. A one-level change to an area smaller than that passes.
- **Not the desktop's text.** The shots force gray antialiasing (`QSG_DISTANCEFIELD_ANTIALIASING=gray`). Qt otherwise picks subpixel or gray by how it batches a frame, so one state came out both ways.
- **Not in the set.** States that last a moment (loading, checking, running), and the native page view: the reader shots use the QML page view.
- **1000 px.** Today the pane is docked at 1000 px. The drawer that `SPEC.md` wants there has no baseline.
- **Staged by hand.** Four shots set a property that the user reaches another way: `library-new-version`, `library-tracker-question`, `manga-duplicates` and `setup-phone`.
- **Tracking.** The panel shows a refresh error, because the seeded AniList login is made up.

## Tests (C2)

`npm test` in `window/`: 1189 tests, 1189 pass, 0 fail, 0 skipped.

`npm run lint:qml` in `window/` (qmllint 6.12.1): exit 0, 136 lines that start with `Warning:`. Grouped by file and message with:

```sh
npm run lint:qml 2>&1 | sed -nE 's/^Warning: (.*\/)?([^:\/]+):[0-9]+:[0-9]+: (.*)$/\2: \3/p' | sort | uniq -c
```

| Count | File | Message |
|---|---|---|
| 19 | BrowseView.qml | var declaration in block scope is hoisted to function scope |
| 1 | CategoriesView.qml | var declaration in block scope is hoisted to function scope |
| 6 | ExtensionsView.qml | var declaration in block scope is hoisted to function scope |
| 1 | HistoryView.qml | var declaration in block scope is hoisted to function scope |
| 2 | LibraryCheckView.qml | var declaration in block scope is hoisted to function scope |
| 3 | LibraryView.qml | var declaration in block scope is hoisted to function scope |
| 1 | Main.qml | Id for object FloatingWindow shadows property "window". Rename one or the other. [id-shadows-member] |
| 22 | Main.qml | Id for object Theme shadows property "theme". Rename one or the other. [id-shadows-member] |
| 23 | Main.qml | Note: Id defined here [id-shadows-member] |
| 8 | Main.qml | var declaration in block scope is hoisted to function scope |
| 5 | MangaDetail.qml | var declaration in block scope is hoisted to function scope |
| 1 | MigrateView.qml | Id for object Text shadows property "left". Rename one or the other. [id-shadows-member] |
| 1 | MigrateView.qml | Note: Id defined here [id-shadows-member] |
| 6 | MigrateView.qml | var declaration in block scope is hoisted to function scope |
| 2 | NextChaptersMenu.qml | var declaration in block scope is hoisted to function scope |
| 1 | PrefStore.qml | var declaration in block scope is hoisted to function scope |
| 1 | ReaderView.qml | Member "builtQt" not found on type "QObject" [missing-property] |
| 1 | ReaderView.qml | Member "item" not found on type "QQuickItem" [missing-property] |
| 1 | ReaderView.qml | Member "runtimeQt" not found on type "QObject" [missing-property] |
| 24 | ReaderView.qml | var declaration in block scope is hoisted to function scope |
| 3 | ReadingCard.qml | var declaration in block scope is hoisted to function scope |
| 1 | ServerImage.qml | var declaration in block scope is hoisted to function scope |
| 2 | SetupView.qml | var declaration in block scope is hoisted to function scope |
| 1 | TrackPanel.qml | var declaration in block scope is hoisted to function scope |

## Speed

`bench.sh run redesign0-base . <scenario> <size> 5` with `BENCH_NATIVE=1`, one warm-up and 5 reps each. `summarize.py --gate .claude/perf/gates.json`, limited by `GATE_ONLY` to these four scenarios, exits 0: every gate passes. The raw runs are under the label `redesign0-base` in `~/.cache/miharchy-bench/`.

| Scenario | Metric | Median (min to max) | Gate: median / worst |
|---|---|---|---|
| coldstart-2000w | first frame, ms | 283 (280 to 290) | 310 / 330 |
| coldstart-2000w | rows, ms | 489 (485 to 500) | 560 / 585 |
| coldstart-2000w | covers, ms | 759 (756 to 769) | 900 / 920 |
| coldstart-5000w | first frame, ms | 270 (266 to 271) | 300 / 320 |
| coldstart-5000w | rows, ms | 623 (617 to 649) | 800 / 845 |
| coldstart-5000w | covers, ms | 883 (874 to 909) | 1150 / 1200 |
| library-scroll-2000w | frame interval p99, ms | 6.29 (6.24 to 6.49) | 10.2 / 11 |
| library-scroll-2000w | blank samples | 0 | - / 0 |
| library-scroll-2000w | peak RSS, kB | 281524 (280300 to 281876) | 472000 / 475000 |
| library-scroll-5000w | frame interval p99, ms | 6.15 (6.12 to 6.29) | 10.5 / 11 |
| library-scroll-5000w | blank samples | 0 | - / 0 |
| library-scroll-5000w | peak RSS, kB | 329540 (327668 to 331884) | 600000 / 615000 |

Dropped frames have no gate: 0 at 2000 manga, 3 (2 to 3) at 5000.

## Backdrop spike (risk 1)

**Take (a): the cover decoded at 32x48 and scaled up smooth.** It adds no video memory that the reading can see, and it needs no shader. (b) adds 12 MiB to a page with no other effect, over the 5 MiB limit.

![a above b, two covers, 2752 px wide at half size](spike/a-and-b.png)

| At 3440x1440 | Settled VRAM, KiB: median (min to max) | Extra | Peak while covers change, KiB: median |
|---|---|---|---|
| No backdrop | 140276 (140276 to 140288) | | 151636 |
| (a) 32x48, scaled up | 140276 (138228 to 140284) | **0 MiB** | 151636 |
| (b) `MultiEffect`, baked at 160x240 | 152560 (150516 to 154612) | **12.0 MiB** | 182612 |
| No backdrop, but a 16x16 `MultiEffect` elsewhere | 150528 (150524 to 150528) | 10.0 MiB | 165980 |
| A live view-sized layer, as a check on the reading | 211728 | 69.8 MiB | 243088 |

`spike/vram.sh 5 <four covers>` made these: 5 reps each (3 for the 16x16 effect), in turn, on bench-miharchy's headless sway at 3440x1440, scale 1.25. Each run shows four covers and keeps the last. The reading is `drm-memory-vram`, as in `bench.sh`.

- **Looks.** (a) is a soft glow in the cover's colors, with no blocks at 1440 or 2752 px. Large shapes stay a little visible, and with the contrast boosted their round edges show faint lumps. (b) is smoother and has more color. The covers were drawn ones with flat shapes, so look at (a) again with real covers in stage 6.
- **Why (b) costs 12 MiB.** About 10 MiB is the price of the first `MultiEffect` in the process, whatever its size: the 16x16 one costs it too. (b) itself adds about 2 MiB. The 10 MiB stays after the effect is unloaded: the number did not move in 20 s. Today only the reader's page looks use a shader, so the manga page would pay it. If a later stage puts another `MultiEffect` in the window, (b) is within the limit.
- **(b) is also fragile.** The effect has not drawn yet in the frame that first bakes it. The first cover came out empty until the spike baked twice.
- **`MultiEffect` in a capture.** It shows. `spike/multieffect.js` blurs a white and a black half: across the edge the pixels read 246, 240, 113, 6, 1. With `QT_QUICK_BACKEND=software` nothing is drawn. `drive.sh` now runs with `rhi`.

All captures are in `~/.cache/miharchy-redesign/spike/`: `c<cover>-<a|b>-<size>.png`, `multieffect-rhi.png` and `multieffect-software.png`. To draw one: `SPIKE=a SPIKE_COVERS=<file> SPIKE_OUT=<png> QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi timeout 5 quickshell -p .claude/ui/redesign/spike`.
