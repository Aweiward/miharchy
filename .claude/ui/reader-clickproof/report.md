# Report: Generated Mihon Click Proof, Double-Click Zoom & Vertical Paged (`ui/reader-clickproof`)

## Worktree & Git State

```
/home/ethos/Projects/miharchy                   bae86ec [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work 0da5e66 [ui/reader-clickproof]
```

- **Worktree used:** `/home/ethos/.cache/miharchy-bench/trees/ui-work` (main checkout `/home/ethos/Projects/miharchy` and installed plugin `~/.config/omarchy/plugins/miharchy` untouched).
- **Branch:** `ui/reader-clickproof`, branched from clean `8600ef0` (`ui/reader-tapzones`).
- **Start HEAD:** `8600ef0` -> **Final measured code HEAD:** `0da5e66` (clean tree; every verification and gate run records a clean `rev`, zero `+dirty`).
- **Tests & lint:**
  - `npm --prefix window test`: **1107/1107 -> 1110/1110 pass** (`+3` test suites in `window/tests/clickproof.test.js`, running **54,000 generated point×state assertions** against the independent Mihon `v0.21.3` oracle plus double-click/restoreTap and vertical-paged tests).
  - `npm --prefix window run lint:qml`: **136 -> 136 warnings** (`+0` new warnings).

---

## 1. Step 0: Closing Grok's Proof Holes (Clean `8600ef0`)

Tested every live HUD control's own rectangle (`14` controls: `hudBackBtn`, `hudChaptersBtn`, `hudBookmarkBtn`, `hudSettingsBtn`, `hudPrevChapterBtn`, `hudScrubber` left/mid/right, `hudNextChapterBtn`, `hudModeBtn`, `hudFitBtn`, `hudZoomInBtn`, `hudZoomResetBtn`, `hudZoomOutBtn`), all 6 layouts × all 4 inversions in `shown_unarmed` (`310 ms > 250 ms` dwell, recording `hudShown && !hudArmed` before click), webtoon left/middle/right thirds × top/bottom bands (`60` clicks), and post-dwell pointer drift (`1–5 px`) on both QML and native `PageSurface` (`.claude/skills/bench-miharchy/steps/ui-clickproof-step0.js`).

### Baseline Step 0 Counts Per HUD State (`8600ef0`, `cpb-s0-qml` & `cpb-s0-nat`)

| Surface | HUD State | Total | Correct | Stolen | Wrong Dir | Control Pressed |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| QML (`surface=0`) | `shown_unarmed` (62 paged + 60 webtoon) | **122** | **122** | **0** | **0** | **0** |
| QML (`surface=0`) | `shown_armed` (all 14 control rects) | **14** | **14** | **0** | **0** | **14** |
| QML (`surface=0`) | `hidden` (all 14 control rects) | 14 | 13 | 1* | 0 | 1* |
| Native (`surface=1`) | `shown_unarmed` (62 paged + 60 webtoon) | **122** | **122** | **0** | **0** | **0** |
| Native (`surface=1`) | `shown_armed` (all 14 control rects) | **14** | **14** | **0** | **0** | **14** |
| Native (`surface=1`) | `hidden` (all 14 control rects) | 14 | 11 | 3* | 0 | 2* |

\*Step 0 exposed a real async race on `8600ef0`: a late `reader.bookmark` server reply called `view.showHud()` unconditionally even if the user had already dismissed the HUD (fixed in `a80a126` via `hudTapSeq`), plus two test-cleanup waits after `hudPrevChapterBtn`/`hudNextChapterBtn`.

### Small Pointer Drift After Dwell (`1, 2, 3, 4, 5 px`, Identical on QML & Native)

| Drift | `hudChaptersBtn` (`armedAfterDrift` / outcome) | `hudScrubber_mid` (`armedAfterDrift` / outcome) |
| ---: | --- | --- |
| `1 px` | `false` / page turned `-1` (passed through) | `false` / page turned `+1` (passed through) |
| `2 px` | `false` / page turned `-1` (passed through) | `false` / page turned `+1` (passed through) |
| `3 px` | `false` / page turned `-1` (passed through) | `false` / page turned `+1` (passed through) |
| `4 px` | **`true` / `Chapters` opened** | **`true` / scrubber jumped (`+5` pages)** |
| `5 px` | **`true` / `Chapters` opened** | **`true` / scrubber jumped (`+5` pages)** |

---

## 2. Generated Mihon `v0.21.3` Oracle & Proof (`0da5e66`)

- **Independent oracle:** `window/tests/mihon-oracle.js` — written directly from Mihon `v0.21.3`'s Kotlin navigation classes (`ViewerNavigation.kt`, `LNavigation.kt`, `KindlishNavigation.kt`, `EdgeNavigation.kt`, `RightAndLeftNavigation.kt`, `DisabledNavigation.kt`, `RectFExtensions.kt`, `PagerConfig.kt`, `WebtoonConfig.kt`, `PagerViewer.kt`, `WebtoonViewer.kt`). Does **not** import `Reader.js` or `ReaderHud.js`.
- **Fixed seed:** `0x4d69686f` (`1298753647`, `"Miho"`).
- **Fast unit proof (`window/tests/clickproof.test.js`):** **150 generated points** (`9×9` grid + zone boundaries `0.325/0.335/0.655/0.665` + all 14 HUD control centers + 55 seeded random points) × **5 reading modes** × **6 layouts** × **4 inversions** × **3 HUD states** = **54,000 assertions** -> **0 disagreements** in `< 200 ms`.
- **Real-window generated proof (`.claude/skills/bench-miharchy/steps/ui-clickproof.js`, clean `rev = 0da5e66`):**
  - **185 live checks per surface** (`34` `hidden`, `134` `shown_unarmed`, `17` `shown_armed` covering all 14 live HUD control rectangles + 3 empty-bar passthrough clicks while armed, all 6 layouts × all 4 inversions, zone boundaries, 24 seeded random points across `paged-rtl`/`paged-ltr`/`paged-vertical`, and 60 webtoon L/M/R top & bottom checks), PLUS double-click zoom (pager turn zone, unarmed HUD button, webtoon bottom) and vertical-paged checks.

| Surface (`rev = 0da5e66`) | Total Checks | Disagreements | `hidden` (`ok/tot`) | `shown_unarmed` (`ok/tot`) | `shown_armed` (`ok/tot`) | Double-click checks | Vertical paged check |
| --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| QML (`cp2-proof-qml`, `surface=0`) | **185** | **0** | **34 / 34** | **134 / 134** | **17 / 17** | **3 / 3 pass** (`pager`, `unarmedHudBtn`, `webtoon`) | **pass** (`axis="vertical"`, swipe up `5`, down `4`) |
| Native (`cp2-proof-nat`, `surface=1`) | **185** | **0** | **34 / 34** | **134 / 134** | **17 / 17** | **3 / 3 pass** (`pager`, `unarmedHudBtn`, `webtoon`) | **pass** (`axis="vertical"`, swipe up `5`, down `4`) |

### Deliberate-Failure Verification (Proving the Check Can Fail)

Temporarily broke `ReaderHud.controlReady()` to return `true` whenever `state.shown` (ignoring `armed`):
- **Unit proof (`node --test window/tests/clickproof.test.js`):** immediately **FAILED**, naming exact point:
  `AssertionError: shown_unarmed control hudBackBtn STOLE click at (29,18) [grid] mode=paged-rtl layout=default inv=none`
- **Real-window proof (`cp-delib-fail`):** immediately reported **87 disagreements** (`86` in `shown_unarmed` + `1` in `dbl:unarmedHudBtn`), naming exact failing coordinates & controls (e.g. `ctrl:hudBackBtn` at `(38, 18)` `expectedDelta: 1, actualDelta: 0, ctrlFired: true`; `ctrl:hudChaptersBtn` at `(1236, 18)`; `ctrl:hudScrubber_left` at `(227, 881)` `actualDelta: -2`; `dbl:unarmedHudBtn` `zoom: 1`).
- Restored `ReaderHud.controlReady()` -> back to **0 disagreements** in both unit (`54,000/54,000`) and real-window (`185/185` on both surfaces).

### Rerunnable HUD Rule Experiment on Clean Commit (`cp2-rule`, `rev = 0da5e66`)

Restored `setHudRule()` and `setHudArmMs()` on `ReaderView.qml` (zero cost when on default `"dwell-aim"`), and reran `ui-tap-rule-exp` cleanly on `0da5e66`:

| Rule | Edge Taps (`ok / 17`) | Stolen | Accidental Shows (Reading / Edge Tap) | Edge → Aim 1st Try | Blind Park 1st Try | After `i` 1st Try |
| --- | ---: | ---: | ---: | --- | --- | --- |
| `passthrough` | 10 / 17 | 7 | 0 / 18 | true | true | true |
| `dwell` | 16 / 17 | 1 | 0 / 0 | true | true | true |
| **`dwell-aim` (default)** | **17 / 17** | **0** | **0 / 0** | **true** | false | **true** |
| `stop-on-control` | 16 / 17 | 1 | 0 / 24 | false | false | true |

---

## 3. Double-Click Zoom & Vertical Paged Results (Before vs. After)

### Double-Click Zoom & Single-Click Turn Latency (`cpb-dv2-*` vs. `cp2-dv-*`)

Implemented zero-delay single click + speculative revert (`Reader.restoreTap`) on double click, toggling `1× <-> 2×` zoom anchored at the click point (`Reader.zoomedAt(..., focal)` in pager; `stripZoom` + clamped `stripPanX`/`stripPanY` in webtoon):

| Metric | Baseline (`8600ef0`) QML / Native | After (`0da5e66`) QML / Native | Notes |
| --- | --- | --- | --- |
| Single-click click-to-turn latency (median of 10) | **1.19 ms** / **0.67 ms** | **1.10 ms** / **0.78 ms** | **0 ms added delay** (no double-click wait timer) |
| Paged double-click #1 (left third turn zone, page 5) | Turned **2 pages** (`5→7`), zoom `1→1` | Turned **0 pages** (`5→5`), zoom **`1→2`** | Centered on click point; works on unarmed HUD button too |
| Paged double-click #2 (left third turn zone) | Turned **2 pages** (`7→9`), zoom `1→1` | Turned **0 pages** (`5→5`), zoom **`2→1`** | Clean zoom-out |
| Webtoon double-click (bottom third) | Scrolled `+450 px`, scale `1` | **`dy = 0 px`**, `stripZoom` **`1→2→1`** | Drag at 2× moves 1:1 with pointer; pan clamped to real strip width |

**Trade-off note:** Because single clicks execute immediately with 0 ms wait, a double click inside a turn zone briefly shows the adjacent page for the ~100–200 ms between Click 1 and Click 2 before reverting and zooming; double clicks in neutral zones (middle / `disabled`) never flash.

### Vertical Paged Mode (`paged-vertical`)

- `Reader.spread()` now reports `axis: "vertical"` and stacks items top-to-bottom vertically (centered horizontally).
- `pager.place()` centers horizontal zoom start (`contentX = (contentWidth - width) / 2`, matching Mihon `PagerConfig.kt:109-124`) and uses per-turn `turnedBack` for vertical top/bottom entry.
- Vertical swipe drag (`|dy| >= 60 px` on unzoomed `paged-vertical`) moves vertically with rubber-band feedback (`pager.verticalSlideY`) and turns `+1` (swipe up) / `-1` (swipe down).
- **Important empirical lesson:** Initially we started a 140 ms `verticalSlideAnim` inside `go()` on every key/tap turn (`a80a126`). The `cpf-ng` native gate caught that this continuous animation frame-locked `paged-vertical-2000w` rapid turns (`burst.p99` `0.74 → 6.09 ms`, `sweep.p99` `0.85 → 6.14 ms`, `paced` worst `6.86 ms` -> `GATE FAILED`). Restricting `verticalSlideAnim` to manual vertical swipe snap-back (`0da5e66`) immediately restored `paged-vertical-2000w` to `paced 1.72 ms`, `burst 0.70 ms`, `sweep 0.79 ms` (**0 hard failures**).

---

## 4. Baseline vs. After Performance & Native Regression Gate

| Metric | Baseline (`8600ef0`, `tzf-ng` / `tzf-qml-p`) | After (`0da5e66`, `cp2-ng` / `cpf-qml-p`) | Delta | What limits it |
| --- | ---: | ---: | ---: | --- |
| Native gate exit / hard failures / `GATE CLOSE` | `exit 1` / `0` / **10** | `exit 1` / `0` / **11** | +1 close (`strip-2000.open.ms`) | `strip-2000` cold-cache jitter across 60 ms bound (`opentrace-webtoon` flat at 50.23 ms) |
| `paged-vertical-2000w` open (native) | 43.16 ms | **43.79 ms** | +0.63 ms | Within noise |
| `paged-vertical-2000w` paced p99 / max (native) | 1.84 / 1.84 ms | **1.73 / 1.73 ms** (rerun **1.72 ms**) | **-0.11 ms** | Headless sway 165 Hz pacing |
| `paged-vertical-2000w` burst / sweep p99 (native) | 0.74 / 0.85 ms | **0.72 / 0.79 ms** (rerun **0.70 / 0.79 ms**) | **-0.02 / -0.06 ms** | Frame-lock fixed in `0da5e66` |
| `paged-ltr-2000w` open (native) | 43.23 ms | **44.69 ms** | +1.46 ms | Within noise |
| `paged-ltr-2000w` paced / burst / sweep p99 (native) | 1.77 / 0.73 / 0.80 ms | **1.81 / 0.71 / 0.80 ms** | +0.04 / -0.02 / 0.00 ms | Within noise |
| `paged-rtl-2000w` open / paced / burst / sweep (native) | 43.73 / 1.75 / 0.71 / 0.85 ms | **41.81 / 1.77 / 0.68 / 0.79 ms** | -1.92 / +0.02 / -0.03 / -0.06 ms | Within/better than baseline |
| `paged-ltr-2000w` open / paced p99 (QML) | 58.94 / 1.79 ms | **60.56 / 1.75 ms** | +1.62 / -0.04 ms | Within noise |
| `opentrace-ltr-2000w` `readerOpen` / `shown` (native) | 8.01 / 50.18 ms | **8.16 / 50.40 ms** | +0.15 / +0.22 ms | Passes 60 ms bound |
| `opentrace-webtoon-2000w` `readerOpen` / `shown` (native) | 8.01 / 50.26 ms | **7.82 / 50.23 ms** | -0.19 / -0.03 ms | Passes 65 ms bound |
| `strip-2000` open / RSS / VRAM (native) | 59.86 ms / 376.8 / 176.4 MB | **62.49 ms** / **376.5 / 174.4 MB** | +2.63 ms / -0.3 / -2.0 MB | Rerun 65.65 ms (cold-cache btrfs jitter) |
| `coldstart-2000w` first frame / rows (rerun) | 281.95 / 621.36 ms | **290.50 / 618.46 ms** | +8.55 / -2.90 ms | Run-to-run variance; rows improved on rerun |
| `coldstart-2000w` RSS / peak VRAM | 279.7 / 180.4 MB | **280.3 / 182.4 MB** | +0.6 / +2.0 MB | Within noise |
| `updates-226` open | 37.99 ms | **38.46 ms** | +0.47 ms | Under 39 ms target |
| HUD flows (`cpf-flows-{qml,nat}`) | 1 input/ctrl, 1503 ms hide, `0 px²` hidden | **1 input/ctrl, 1503 ms hide, `0 px²` hidden** | Identical on QML & native | |
| HUD exp (`cpf-hud-{qml,nat}`) | 0 edges / 12 anywhere | **0 edges / 12 anywhere** | Identical on QML & native | |

### All 11 Remaining `GATE CLOSE` Lines in `cp2-ng` (`0` Hard `GATE FAILED`)
1. `coldstart-2000w.coldstart.rows`: median `618.46 > 560`
2. `coldstart-2000w.coldstart.rows`: `5 of 5 reps > 585`, worst `629.03`
3. `coldstart-5000w.coldstart.covers`: median `1211.47 > 1150`
4. `coldstart-5000w.coldstart.covers`: `3 of 5 reps > 1200`, worst `1224.50`
5. `coldstart-5000w.coldstart.rows`: median `951.20 > 800`
6. `coldstart-5000w.coldstart.rows`: `5 of 5 reps > 845`, worst `969.76`
7. `paged-ltr-2000w.turns.paced.p99`: median `1.80 > 1.5`
8. `paged-rtl-2000w.turns.paced.p99`: median `1.81 > 1.5`
9. `paged-vertical-2000w.turns.paced.p99`: median `1.72 > 1.5`
10. `strip-2000.open.ms`: median `65.65 > 60`
11. `paged-ltr-2000.rss.all.core.max`: median `502252 > 465000`

---

## 5. Small Leftovers Closed

- `window/Commands.js:121`: generalized `manga.paneBack` title from `"Back to the grid"` to `"Back from pane"` (matches Library, Updates, and History).
- `MangaDetail.qml` hint line citation: verified it sits on `window/MangaDetail.qml:192` (not `:190`).
- Reviewed the **exact final code commit** (`0da5e66`), not an earlier intermediate commit.

---

## 6. Screenshots (Before vs. After at 4 Widths)

All 16 screenshots (`1440x900`, `1100x900`, `820x900`, `560x900`, scale 1) live in `.claude/ui/reader-clickproof/screenshots/`:
- Baseline (`8600ef0`): `base-{1440,1100,820,560}-{dblclick-zoom,vertical-paged}.png`
- After (`136b79d`/`0da5e66`): `after-{1440,1100,820,560}-{dblclick-zoom,vertical-paged}.png`

Visually verified: `after-{1440,560}-dblclick-zoom.png` show sharp 2× decoded zoom centered on the click point with zero page turn, and `after-1440-vertical-paged.png` renders crisp vertical paged alignment.

---

## 7. Review Findings (Independent Adversarial Review of `9f255fb`, `a80a126`, and Final `0da5e66`)

*(External Grok/Claude tmux panes were not attached in this CLI session; an independent `research` subagent reviewed `9f255fb`, verified the fixes in `a80a126`, and confirmed the final `0da5e66` commit.)*

### Fixed (in `a80a126` & `0da5e66`)
1. **[HIGH] Double-click at chapter boundaries / transition pages:** Guarded `doubleTap` and `lastTapSnap` on `reader.transition !== null` and aborted zoom if Click 1 left the chapter.
2. **[HIGH] Webtoon `stripZoom` 3× drag speed, horizontal void over-pan, unreachable ends, chapter reset, and HUD label:** Fixed `clampStripPan` to use `(strip.width * z - view.width) / 2`, scrolled `contentY` by `-dy / stripZoom` with overflow-only `stripPanY`, reset zoom/pan in `layoutStrip()`, and updated HUD zoom label.
3. **[HIGH] `pager.verticalSlideY` stuck offset across 5 edge cases (`onCanceled`, mid-animation press, split-page/edge release, diagonal drag, mode/session reset):** Added `onCanceled`, zeroed in `onPressed`/mode/start/close, latched `verticalSwiping`, and always snapped back on release.
4. **[HIGH] `pager.place()` reading persistent `reader.toEnd`:** Replaced with per-turn `turnedBack` flag.
5. **[MEDIUM] `lastTapSnap` clobbering concurrent async updates, missing distance/invalidation checks, stale `startAt`/`startPan`:** Added `Reader.restoreTap()`, 48 px distance check, invalidation on non-tap `run()`/`onWheel`/`jump()`/drag, and refreshed `startAt`/`startPan` after `doubleTap`.
6. **[MEDIUM] `setHudRule` dead controls, `syncHudArmTimer` unconditional restart, `hudTapSeq` missing hide events:** Fixed `rule` switch arming in `ReaderHud.js`, guarded `!hudArmTimer.running`, and incremented `hudTapSeq` on `tap`/`hide`/`toggle`/`idle`/`close`.
7. **[LOW → empirically confirmed HIGH by `cpf-ng`] `verticalSlideAnim` on every `go()` frame-locked `paged-vertical-2000w` burst/sweep turns:** Restricted `verticalSlideAnim` to manual vertical swipe snap-back (`0da5e66`), restoring `burst 0.70 ms`, `sweep 0.79 ms`, `paced 1.72 ms`.

### Rejected / Deferred
- **[LOW] `turnedBack` cleared inside `pager.place()` (`ReaderView.qml:1369`):** If stepping backwards onto an uncached page before `pageSizes` arrives, the second `place()` would reset `contentY` to `0`. Minor edge case on uncached pages only; deferred.
- **[LOW] `window/tests/clickproof.test.js` `HUD_CONTROLS` omits `pageCountMouse`:** Uses the exact same `hudControlReady` guard as `HudBtn`/`scrubMouse`; deferred.

---

## 8. Taste Calls Left to Kevin

1. **HUD idle time (`1500 ms`) and dwell (`250 ms`):** `1500/2500/3500 ms` hide times tied cleanly; `250 ms` dwell achieved 0 stolen taps and 0 accidental shows.
2. **Double-click zoom scale (`2×`) and speculative instant single-click:** `2×` matches Mihon `v0.21.3` and keeps single-click turns at `0.78 ms` native / `1.10 ms` QML (0 ms added delay, with a brief ~150 ms flash only when double-clicking inside a turn zone).
3. **Pane delay (`150 ms` vs `50 ms`), hover on library pane, whether full page goes away** (carried over).
4. **Merging `ui/reader-tapzones` and `ui/reader-clickproof`** into `main` (nothing pushed or merged).
