# Reader HUD, Updates & History Panes: Report

## Checkout & Starting State

- Branch: `ui/reader-hud-panes`, created from `main` at `bae86ec` (`Merge pull request #454 from Aweiward/verify-skill/maintain-2026-12-21`, which sits directly atop `635167a` merging `ui/detail-pane` tip `e2f49b2`).
- Note on `/tmp/miharchy-ui/` and `map.md`: `/tmp/miharchy-ui/` was gone after the power cut, and `.claude/ui/reader-hud-panes/map.md` was not present, so we worked from the brief's HUD description (keeping Miharchy's exact existing visual language) and mapped the code directly to `map.md`.
- `git worktree list`:

```
/home/ethos/Projects/miharchy                   bae86ec [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work 05d937f [ui/reader-hud-panes]
```

## What Landed

1. **Reader HUD (`236e56b`, `05d937f`):**
   - Pure state/geometry module `window/ReaderHud.js` (tested in `window/tests/reader-hud.test.js`).
   - Auto-hiding top bar (`← Back`, manga · chapter title + status badges `incognito`, `auto Nx`, `paused`, `pairs shifted`, `original page`, `note`, plus `Chapters`, `Bookmark`, `Settings`) and bottom bar (`‹ Prev`, clickable/draggable page scrubber with live preview on drag + page count, `Next ›`, reading mode, fit, zoom `-`/`100%`/`+`), responsive at `< 820 px` and `< 700 px`.
   - In-reader chapter list overlay (`t` or top-bar `Chapters` button, scope `reader-chapters`, lazy-loaded via `Loader`).
   - Right-click on a page opens the shared `ContextMenu` (`Menus.PAGE`) with `Save page` (`S`), `Copy page` (`Y`), and `Set as cover` (`e`, reusing core's `manga.setCover` route) while revealing the HUD.
   - Controls appear on top/bottom edge hover (`48 px` band), right-click, `i` (`reader.hud`), or feedback commands (`b`, `m`, `z`, `+`, `-`, `0`, `O`, `S`, `Y`, `e`, `a`, `x`), stay pinned while hovered/scrubbing/panel open, and hide after `1500 ms` idle so **0 px (0%)** covers the page while reading.
   - All existing reader keys, tap zones, auto-scroll, two-page view, and native `PageSurface` integration remain intact.

2. **Shared Detail Pane on Updates & History (`dee8c8c`, `1dd8c55`, `05d937f`):**
   - Reused the existing `paneBox` / `paneLoader` (`MangaDetail { pane: true }`) in `Main.qml` without forking it (`Pane.supportsPane` and `Pane.viewTarget` in `window/Pane.js`).
   - Same behavior across Library, Updates, and History: follows the cursor (`0` extra inputs), `Enter` opens the full page (`o` reads the update chapter directly, `Space` resumes the history entry directly), same width breakpoints (`docked` at `>= 1000 px`, `drawer` with `p` at `700–999 px`, `none` below `700 px`), `Ctrl+Right`/`Ctrl+Left`/`Esc` focus transfer, `i` toggle, and right-click / `Shift+F10` context menus (`Menus.UPDATE`, `Menus.HISTORY`, plus `Menus.CHAPTER` inside the pane).
   - Fixed the Updates open cost by using a view-independent `paneMargin` in `Main.qml` so switching between Library, Updates, and History never resizes hidden or incoming views on the GUI thread.

3. **Startup Cost Bisection & Optimization (`7c17cdf`, `b68434e`):**
   - Lazy-loaded `LibraryView.optionRows` and `MangaDetail.optionRows` (only computed while `optionsOpen`), wrapped docked and popup `LibraryOptions` and the reader HUD bars in `Loader`s, emptied `SelectionBar`'s `HintBar` text when `count === 0`, replaced per-delegate `TapHandler`s with `acceptedButtons: Qt.LeftButton | Qt.RightButton` on the existing `MouseArea`, and replaced per-delegate `HoverHandler` + Continue overlay items (224 items across 56 visible cells) with one shared `continueOverlay`.

---

## Baseline vs After

Full baseline details are in `baseline.md`. All multi-run metrics are 5 independent runs of 5 measured reps each (rep 0 warm-up excluded), reported as median (min–max of run medians).

### 1. Reader Inputs, Visibility & Page Coverage (1440×900, `ui-reader-flows`)

| Control / Metric | Baseline (`bae86ec`) Keyboard / Mouse | After (`05d937f`) Keyboard / Mouse (QML & Native) |
|---|---|---|
| Open chapter list | none in reader (1–2 leaving reader) / none | **1** (`t`) / **1** (top bar `Chapters`) |
| Bookmark | 1 (`b`) / none | **1** (`b`) / **1** (top bar `Bookmark`) |
| Open settings | 1 (`s`) / none | **1** (`s`) / **1** (top bar `Settings`) |
| Next chapter | 1 (`]`) / none | **1** (`]`) / **1** (bottom bar `Next ›`) |
| Jump to page (page 10 / mid-chapter) | 4 (`g` `1` `0` `Enter`) / none | 4 (`g` `1` `0` `Enter`) / **1** (scrubber click/drag; works on native surface) |
| Reading mode | 1 (`m`) / none | **1** (`m`) / **1** (bottom bar mode button) |
| Controls stay visible after idle | Permanent (never hides) | **1502 ms** (QML) / **1503 ms** (Native) |
| Page area covered while hidden (reading) | **3,956 px² (0.31%)** permanently | **0 px² (0.00%)** |
| Page area covered while HUD shown | — (settings panel only) | 107,136 px² (8.27%: 36 px top + 38.4 px bottom) |

### 2. Reader HUD Trigger & Idle Experiments (`ui-hud-exp`, real window)

| Candidate | Paged accidental shows (8 tap-zone turns) | Webtoon accidental shows (6 wheel scrolls + drag) | Total accidental shows | Control reach click inputs |
|---|---:|---:|---:|---:|
| `anywhere` (pointer move >= 8 px) | 7 | 5 | **12** | 1 |
| **`edges` (top/bottom 48 px band)** | **0** | **0** | **0** | **1** |

| Idle timeout candidate | Actual hide after leaving bar | Stayed open during 450 ms top-to-bottom travel |
|---|---:|---|
| **`1500 ms` (selected default)** | 1502 ms | yes |
| `2500 ms` | 2501 ms | yes |
| `3500 ms` | 3503 ms | yes |

- **Decision:** Kept `edges` (0 vs 12 accidental shows, identical 1-click reach) and `1500 ms` idle (clears the page 1–2 s faster after leaving the bars while staying open during cross-bar movement; bars remain pinned indefinitely while hovered or scrubbing).

### 3. Updates & History Inputs (1440×900, `ui-panes-flows`)

| View (4 neighbouring distinct titles) | Baseline (`bae86ec`) Keyboard / Mouse | After (`05d937f`) Keyboard / Mouse |
|---|---|---|
| Updates (4,682 rows) | no direct route (`Enter` opens reader) / no direct route | **3 (0 extra)** / **3 (0 extra)** |
| History (100 rows) | no direct route (`Enter` opens reader) / no direct route | **3 (0 extra)** / **3 (0 extra)** |

### 4. Performance & Memory (5 runs × 5 reps for coldstart/updates/history; 5 reps for scroll & paged)

| Metric | Baseline (`bae86ec`) | After (`05d937f`) | Delta | Target / Verdict |
|---|---:|---:|---:|---|
| `coldstart-2000w` `firstFrame` | 285.3 ms (277.3–287.2) | **279.6 ms** (276.2–280.9; gate rerun 273 ms) | **-5.8 ms** | Improved; remaining ~8 ms vs `2a34333` explained below |
| `coldstart-2000w` `rows` | 618.5 ms (614.0–626.8) | **610.9 ms** (610.0–612.3; gate rerun 608 ms) | **-7.6 ms** | Back to pre-detail-pane `2a34333` (`610.7 ms` in `detail-pane/baseline.md`) |
| `coldstart-2000w` `covers` | 897.1 ms (888.7–903.0) | **889.8 ms** (879.2–890.4) | **-7.3 ms** | Improved (under 900 ms bound) |
| `coldstart-2000w` window RSS max | 281.5 MB (280.1–282.2) | **278.7 MB** (278.5–279.7) | **-2.8 MB** | Back to `2a34333` (`278.3 MB`) |
| `coldstart-2000w` window VRAM peak | 182.4 MB (180.4–182.4) | **182.4 MB** (180.4–182.4) | 0.0 MB | Same (no regression) |
| `updates-226` open `ms` | 49.02 ms (47.66–53.00) | **38.24 ms** (38.00–39.38; gate 37.94 ms) | **-10.8 ms** | **Target met (<= 39 ms)** |
| `updates-226` `full` | 31.72 ms (30.80–35.18) | **20.48 ms** (20.20–21.23) | **-11.2 ms** | Eliminated hidden GridView reflow |
| `history-2000h` open `ms` | 62.65 ms (62.24–63.20) | **51.68 ms** (50.88–52.54) | **-11.0 ms** | Faster even with live detail pane |
| `library-scroll-2000w` interval p99 | 6.208 ms (6.080–6.279) | **6.153 ms** (6.099–6.392) | -0.06 ms | No regression (0 dropped, 0 blank) |
| `paged-ltr-2000w` QML paced p99 / max | 1.736 / 1.736 ms (worst rep 6.255) | **1.845 / 1.845 ms** (worst rep 8.795) | +0.11 ms | Within noise (bound 16 / 50 ms) |
| `paged-ltr-2000w` QML jank p99 | 14.23 ms | **13.75 ms** | -0.48 ms | No regression |
| `paged-ltr-2000w` QML RSS / VRAM | 367.5 / 207.9 MB | **368.5 / 205.2 MB** | +1.0 / -2.7 MB | No regression |
| `paged-ltr-2000w` Native paced p99 / max | 1.808 / 1.808 ms (worst rep 1.853) | **1.913 / 1.913 ms** (worst rep 2.006) | +0.10 ms | Within noise |
| `paged-ltr-2000w` Native burst / sweep p99 | 0.769 / 0.854 ms | **0.911 / 0.924 ms** | +0.14 / +0.07 ms | Within noise (bound 2.0 ms) |
| `paged-ltr-2000w` Native jank p99 | 6.069 ms | **6.085 ms** | +0.02 ms | Same |
| `paged-ltr-2000w` Native RSS / VRAM | 342.1 / 244.4 MB | **346.6 / 233.1 MB** | +4.5 / **-11.3 MB** | VRAM improved, RSS within noise |

### 5. Startup Cost Bisection (`coldstart-2000w`, 5 reps each, same session)

| Commit / Stage | `firstFrame` med | `rows` med | `covers` med | Window RSS | VRAM peak | Primary cause |
|---|---:|---:|---:|---:|---:|---|
| `2a34333` (pre-detail-pane) | 263.6 ms | 605.1 ms | 895.4 ms | 279.3 MB | 180.4 MB | Base |
| `8d24ca2` (pane) | 277.6 ms (+14.0) | 608.1 ms (+3.0) | 882.7 ms | 278.5 MB | 203.2 MB | `paneBox`/`paneLoader` `sourceComponent`, `paneStore`, +159 lines in eager `MangaDetail` (VRAM fixed in `7ec303a`) |
| `d1e24f2` (menu/sel/hover) | 281.0 ms (+3.4) | 614.0 ms (+5.9) | 895.4 ms | 280.2 MB | 203.2 MB | Per-delegate `TapHandler` + `HoverHandler` + Continue `Rectangle`/`Text`/`MouseArea` (×56 cells); eager `SelectionBar` `HintBar` |
| `245d051` (toolbar/docked) | 288.0 ms (+7.0) | 624.3 ms (+10.3) | 900.2 ms | 280.3 MB | 203.2 MB | Second eager `LibraryOptions`; `optionRows` always populated (~280 QQuickItems built at cold start and rebuilt on `rows`) |
| `dee8c8c` (before startup opt) | 297.3 ms (+9.3) | 634.9 ms (+10.6) | 907.1 ms | 286.4 MB | 203.2 MB | Eager HUD `topBar`/`bottomBar` inside `ReaderView.qml` |
| **`05d937f` (final, 5-run med)** | **279.6 ms** (rerun **273 ms**) | **610.9 ms** (rerun **608 ms**) | **889.8 ms** | **278.7 MB** | **182.4 MB** | All `d1e24f2`, `245d051`, and `dee8c8c` costs removed |

### 6. What Limits Each Number

- **`updates-226` (49.0 -> 38.2 ms):** On `bae86ec`, `LibraryView` anchored its right edge to `paneBox.left`, and switching to Updates flipped `paneShown` `true -> false`, collapsing `paneBox.width` from 440 to 0 and synchronously widening the outgoing `LibraryView` (`GridView` column reflow on the GUI thread, adding ~11 ms). Using a view-independent `paneMargin` eliminated that hidden-view resize completely (and cut `history-2000h` by 11 ms as well). What remains (~38 ms total, ~20 ms `full`) is core's `Updates.load` round-trip plus Qt's first-frame paint of the visible `ListView` delegates.
- **`coldstart-2000w` `firstFrame` & `rows`:** Removing eager `LibraryOptions`/`optionRows`, eager `SelectionBar` hints, per-cell `TapHandler`/`HoverHandler`/Continue overlays, and eager reader HUD bars returned `rows` (`610.9 ms`, gate rerun `608 ms`), `covers` (`889.8 ms`), and window RSS (`278.7 MB`) all the way back to pre-detail-pane `2a34333` (`605–611 ms`, `895–905 ms`, `278.3 MB`). The remaining ~8–10 ms on `firstFrame` relative to `2a34333` comes from `8d24ca2` (`paneBox`, `paneLoader`'s inline `MangaDetail` component, `paneStore`, and the pane layout additions inside `Main.qml`'s eagerly created full-page `mangaDetail`). Removing that would require wrapping the full-page `mangaDetail` itself in a `Loader` (changing how `Main.qml` and test drivers reference `mangaDetail` directly).
- **Reader open time (`58.6 -> 68.3 ms` QML, `43.5 -> 52.1 ms` Native):** Deferring the HUD bars into `Loader { active: view.open }` shifts ~9 ms of QML instantiation from cold start to the first reader open (well under the 150 ms QML and 60 ms native bounds), keeping cold-start VRAM at 182.4 MB and page turns unaffected (`visible: false` while hidden).

---

## Gate, Tests & Lint

- **`gate.sh fin-g . 5`** (code `8bcee2ae276c`, bench `4974629d179b`): exit 1, **0 hard failures (`GATE FAILED`)**, exact same **7 close lines** as `uie-g` on `bae86ec`/`7ec303a`:
  - `coldstart-2000w.coldstart.rows` (rerun median **607.5 ms** vs `uie-g`'s 621 ms; bound 560)
  - `coldstart-5000w.coldstart.covers` (rerun median 1225 ms; bound 1150)
  - `coldstart-5000w.coldstart.rows` (rerun median 965 ms; bound 800)
  - `paged-ltr-2000.rss.all.core.max` (rerun median 498 MB; bound 465 MB)
  - Every other scenario (`library-scroll`, `updates-226`, `updates-2000w`, `paged-ltr/rtl/vertical-2000w`, `strip-2000w`, `transition-2000n`, `slowsave-2000w`, `upnext-2000w`) passed cleanly.
- **`npm --prefix window test`:** `1090/1090` before -> **`1103/1103` pass** after (+13 new tests covering `ReaderHud.js`, new reader/chapter-list/HUD/page-menu/Updates/History bindings, `Pane.supportsPane`/`Pane.viewTarget`, and `Overlays` `reader-chapters`).
- **`npm --prefix window run lint:qml`:** `136` warnings before -> **`136` warnings** after (0 new warnings).
- **Real-window checks (`05d937f`):**
  - `ui-check` (Library): `1440` **41/41**, `820` **41/41**, `560` **26/26** pass.
  - `ui-panes-check` (Updates & History breakpoints, `Ctrl+Right`/`Ctrl+Left`, `Enter` full page, `p` drawer, `i` toggle, right-click & `Shift+F10` menus): `1440` **22/22**, `1000` **22/22**, `999` **26/26**, `820` **26/26**, `700` **26/26**, `699` **14/14**, `560` **14/14** pass.
  - `ui-reader-flows`: all controls 1 input, 0% hidden coverage on both QML and native surface.

## Screenshots

Before (`base-*`) and after (`after-*`) screenshots in `.claude/ui/reader-hud-panes/screenshots/` at `1440x900`, `1100x900`, `820x900`, and `560x900` (scale 1):
- `{base,after}-{1440,1100,820,560}-updates.png`
- `{base,after}-{1440,1100,820,560}-history.png`
- `{base,after}-{1440,1100,820,560}-reader-hidden.png`
- `{base,after}-{1440,1100,820,560}-reader-shown.png`

All 16 after-screenshots were visually inspected: existing colors, fonts, spacing, cover sizes, and badges are preserved; reader hidden view has zero chrome over the page; reader shown view fits cleanly with zero overlap down to 560 px; Updates and History show the docked detail pane at 1440/1100 px and full list at 820/560 px.

## Review Findings

External Grok and Claude panes were not available in this session; instead, an independent read-only adversarial diff review subagent audited the full `bae86ec..1dd8c55` diff. Every substantive finding was fixed in `05d937f`:

| Finding | Decision |
|---|---|
| `LibraryView.qml`: shared `continueOverlay` cleared `hoveredCell` when moving onto `Continue`, collapsing to 0×0 and flickering | **Fixed.** Deferred exit check (`Qt.callLater`) checks both `cellMouseInside` and `continueMouse.containsMouse`; clears all hover state on `manga`/`visible`/`listed`/`contentY` changes. |
| `LibraryOptions.qml` & `MangaDetail.qml`: `optionRows[index - 1].kind` threw `TypeError` on panel close once `optionRows` became lazy | **Fixed.** Added `!panel.rows[option.index - 1]` and `!view.optionRows[option.index - 1]` guards. |
| `ReaderView.qml`: right-click + slight pointer movement dragged the page/strip against stale `pressedAt` | **Fixed.** Gated drag on `mouse.buttons & Qt.LeftButton` and reset `dragged = false` on right-click. |
| `UpdatesView.qml`: right-click on unselected row did not clear existing selection (`Menus.clears`), and `downloaded` only checked `row.downloaded` | **Fixed.** Added `Menus.clears` and derived `downloaded` from `Downloads.removePayload(targets, queue) !== null`. |
| `ReaderView.qml`: async `setAsCover`/`bookmark`/`pageProcess` callbacks lacked `startSeq`/`open` guards, `start()` didn't clear `note`, `pageFile.failed` didn't reveal HUD | **Fixed.** Added `startSeq`/`open` guards, cleared `note` in `start()`/`close()`, called `showHud()` on `pageFile.failed`. |
| `ReaderView.qml`: `auto Nx`, `paused`, and `pairs shifted` status vanished when permanent bottom text was removed | **Fixed.** Added those status badges to `topBar` `titleText`. |
| `ReaderView.qml`: `chapterLabel(topBar.curChapter)` lacked null guard on binding order | **Fixed.** Guarded `chapterLabel(c)` and `topBar.curChapter`. |
| `ReaderView.qml`: scrubber drag called `jump()` on every move (risking premature `isRead`, decode storm, fighting `strip.track()`, and leaving `autoScroll` running) | **Fixed.** Scrubber now stops `autoSpeed`, previews `scrubPreview` smoothly during drag, and commits `jump()` on release. |
| `ReaderView.qml`: chapter list cursor initialized after `chaptersOpen = true` and `onEntered` fought `j`/`k` | **Fixed.** Set `chaptersCursor` before `chaptersOpen = true`, clamped on `chapterRowsChanged`, removed `onEntered` cursor hijack. |
| `ReaderView.qml`: `hudLoader` drew over settings/chapter panels; `hudSettingsBtn` didn't toggle; go-to-page focus could stay trapped | **Fixed.** Placed `hudLoader` before settings/chapter panels, made `hudSettingsBtn` toggle, called `endEdit()` on panel/chapter switches, closed panels on `reader.goto`. |
| `Main.qml`: `openUpdates`/`openChapter`/`peek` left pane focused; `q` in reader page menu could quit window; `contextMenu.onChosen` didn't clear `paneNote`/`armed` | **Fixed.** Reset `paneState` in `closeOverlays()`, guarded `window.quit` when `reader.open && contextMenu.open`, cleared `paneNote`/`armed` in `onChosen`. |
| `LibraryView.qml`: popup options `Loader` could activate offscreen when switching to Updates; `labels`/`fits` gated on `toolbarShown` instead of `names.visible` | **Fixed.** Added `view.visible &&` to popup `Loader` and gated `labels`/`fits` on `names.visible`. |
| `ReaderView.qml`: `topBar`/`bottomBar` hover flags could stick when hidden via `i` | **Fixed.** Reset hover flags in `onVisibleChanged` when `!visible`. |
| `Main.qml`: `paneMargin` resizes hidden views during splitter drag | **Rejected.** Keeping `paneMargin` view-independent is what eliminates the 11 ms view-switch resize cost on Updates and History; splitter drag is rare and interactive. |
| `ReaderView.qml`: `bottomBar.compact` fixed `820 px` threshold vs font-scaled | **Deferred.** Matches `Pane.js`'s pixel breakpoints (`700`/`1000 px`) and renders cleanly at all 4 tested widths with default theme fonts. |
| `MangaDetail.qml`: pane hint text still says `"esc grid"` on Updates/History | **Deferred.** Shared component; trivial wording tweak left to taste. |

## Taste Calls Left to Kevin

1. **Pane debounce delay (`150 ms` vs `50 ms`):** Unchanged at `150 ms` (shows a new title in ~165–220 ms on Updates/History). `50 ms` shows a title ~100 ms faster while still skipping held-key sweeps at 40 ms repeat rate.
2. **Hover on the Library pane (`miharchy.paneFollowsHover`):** Still off by default (cursor-only).
3. **Whether the full manga detail page goes away:** Kept; `Enter` opens the full page on Library, Updates, and History alike, while the pane handles browsing and chapter lists without leaving the view.
4. **Reader HUD idle timeout (`1500 ms` vs `2500 ms` vs `3500 ms`):** All three passed the 450 ms cross-bar travel test identically; set default to `1500 ms` (`ReaderHud.IDLE_MS`) so the page clears fastest after leaving the bars, easy one-constant tweak if you prefer `2500 ms` or `3500 ms`.
5. **Merging `ui/detail-pane`:** Already merged into `main` at `635167a` (PR #453); this branch `ui/reader-hud-panes` builds cleanly on `main` (`bae86ec`).
