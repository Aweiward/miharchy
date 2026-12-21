# Report: Mihon Tap Zones & Edge HUD Passthrough (`ui/reader-tapzones`)

## Worktree & Starting State

```
/home/ethos/Projects/miharchy                   bae86ec [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work 6137b53 [ui/reader-tapzones]
```

- **Worktree used:** `/home/ethos/.cache/miharchy-bench/trees/ui-work` (main checkout `/home/ethos/Projects/miharchy` and installed plugin `~/.config/omarchy/plugins/miharchy` untouched).
- **Branch:** `ui/reader-tapzones`, created from clean `6137b53` (`ui/reader-hud-panes`).
- **Final measured code commit:** `f52994a` (clean tree, zero `+dirty` runs in final verification).
- **Test & lint counts:**
  - `npm --prefix window test`: **1103/1103 -> 1107/1107 pass** (`+4` tests covering dwell-aim HUD passthrough, dwell cancel/glides, all 6 Mihon layouts + 4 inversions on edges, and 1-click settings options).
  - `npm --prefix window run lint:qml`: **136 -> 136 warnings** (`+0` new warnings).

---

## 1. Proof of Grok's Finding & Before vs. After Edge-Tap Counts

Grok's review of `6137b53` was **100% confirmed** on both the QML view (`surface=0`) and the native `PageSurface` (`surface=1`) using `.claude/skills/bench-miharchy/steps/ui-tapzones-edge.js` (`1440x900`, `topY = 14`, `botY = 886`, left `0.16w`, middle `0.50w`, right `0.84w`).

- **Baseline (`6137b53`, `tzb-edge-qml` & `tzb-edge-nat`, 20 cases across `default` & `l` + webtoon):**
  - **15/20 stolen** reported directly (`8` swallowed silently by empty-bar `MouseArea { acceptedButtons: Qt.AllButtons }` on `topBar`/`bottomBar`, `7` hit unintended HUD controls `hudChaptersBtn` and `hudScrubber`), plus `1` webtoon bottom-middle `move_then_click` that jumped `dy=1210` via the scrubber instead of scrolling half-view (`~450 px`), for **16/20 actual stolen taps**. Identical on QML and native.
- **After (`f52994a`, `tzf-all-qml` & `tzf-all-nat`, 54 cases across ALL 6 layouts + inversions + `resting_in_band` + `click_before_hud` + `hud_shown_empty_bar` + webtoon):**
  - **54/54 correct, 0 stolen taps, 0 wrong-direction turns, 0 unintended HUD control hits** on **both** QML and native `PageSurface`.

### Tap Counts Before vs. After by Surface & Layout

| Surface | Mode / Layout | Before (`6137b53`): Correct / Total | Before: Stolen | Before: Wrong Dir | After (`f52994a`): Correct / Total | After: Stolen | After: Wrong Dir |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| QML (`surface=0`) | Paged `default` (`move_then_click`, `resting`, `before_hud`, `hud_shown`, `horizontal`) | 2 / 9 | 7 | 0 | **11 / 11** | **0** | **0** |
| QML (`surface=0`) | Paged `l` (`move_then_click`, `resting`, `before_hud`, `hud_shown`, `vertical`, `both`) | 1 / 8 | 7 | 0 | **11 / 11** | **0** | **0** |
| QML (`surface=0`) | Paged `kindle` (6 edge thirds + `both` invert) | — | — | — | **7 / 7** | **0** | **0** |
| QML (`surface=0`) | Paged `edge` (6 edge thirds + `vertical` invert) | — | — | — | **7 / 7** | **0** | **0** |
| QML (`surface=0`) | Paged `rightLeft` (6 edge thirds) | — | — | — | **6 / 6** | **0** | **0** |
| QML (`surface=0`) | Paged `disabled` (6 edge thirds: 0 turns) | — | — | — | **6 / 6** | **0** | **0** |
| QML (`surface=0`) | Webtoon `default` (`move_then_click`, `resting`, `before_hud`, `vertical`) | 1 / 3 | 2* | 0 | **5 / 5** | **0** | **0** |
| QML (`surface=0`) | Webtoon `disabled` (0 scroll) | — | — | — | **1 / 1** | **0** | **0** |
| **QML Total** | **All layouts + inversions + webtoon** | **4 / 20** (5 raw) | **16*** (15 raw) | **0** | **54 / 54** | **0** | **0** |
| Native (`surface=1`) | Paged `default` | 2 / 9 | 7 | 0 | **11 / 11** | **0** | **0** |
| Native (`surface=1`) | Paged `l` | 1 / 8 | 7 | 0 | **11 / 11** | **0** | **0** |
| Native (`surface=1`) | Paged `kindle` | — | — | — | **7 / 7** | **0** | **0** |
| Native (`surface=1`) | Paged `edge` | — | — | — | **7 / 7** | **0** | **0** |
| Native (`surface=1`) | Paged `rightLeft` | — | — | — | **6 / 6** | **0** | **0** |
| Native (`surface=1`) | Paged `disabled` | — | — | — | **6 / 6** | **0** | **0** |
| Native (`surface=1`) | Webtoon `default` | 1 / 3 | 2* | 0 | **5 / 5** | **0** | **0** |
| Native (`surface=1`) | Webtoon `disabled` | — | — | — | **1 / 1** | **0** | **0** |
| **Native Total** | **All layouts + inversions + webtoon** | **4 / 20** (5 raw) | **16*** (15 raw) | **0** | **54 / 54** | **0** | **0** |

\*Includes webtoon bottom `move_then_click` hitting the scrubber (`dy=1210`) instead of a half-view scroll (`450 px`). On `f52994a`, every webtoon scroll tap moved **exactly `±450 px`** (and `disabled` moved `0 px`).

---

## 2. HUD Tap-Passthrough Rule Experiment (`tze-rule-qml`)

Prototyped all three requested rules plus the `dwell-aim` refinement in the real window (`.claude/skills/bench-miharchy/steps/ui-tap-rule-exp.js`, `1440x900`, 17 paged edge taps across `move_then_click`, `resting_in_band`, `click_before_hud`, plus 6 center-reading clicks and 3 HUD control click paths):

| Candidate | Behavior | Correct / 17 | Stolen | HUD Control Hits | Wrong Dir | Accidental Shows (Reading / Quick Edge Tap) | Controls 1-Click (`Settings` / `Chapters` / `Scrubber`) | 1st-Try Click (Edge → Aim → Click) | 1st-Try Click (Blind Park) | 1st-Try Click (After `i`) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- | --- | --- | --- |
| Baseline (`6137b53`) | Immediate show + full-bar blocker | 3 / 17 | **14** | 7 | 0 | 0 / 12 | yes (1) | yes | yes | yes |
| **a** (`passthrough`) | Immediate show + empty-bar passthrough | 10 / 17 | **7** | 7 | 0 | 0 / 12 | yes (1) | yes | yes | yes |
| **b** (`dwell`) | 250 ms edge pause + empty-bar passthrough | 16 / 17 | **1** | 1 (`l/resting/bot/mid` scrubber) | 0 | **0 / 0** | yes (1) | yes | yes | yes |
| **b-aim** (`dwell-aim`, **shipped**) | 250 ms edge pause + empty-bar passthrough + controls arm on `>= 4 px` aim after dwell reveal (or at once on `i`/right-click) | **17 / 17** | **0** | **0** | **0** | **0 / 0** | **yes (1)** | **yes** | no (unhighlighted until 4 px aim) | **yes** |
| **c** (`stop-on-control`) | Immediate show + empty-bar passthrough + 250 ms stop on control | 16 / 17 | **1** | 1 (`l/resting/bot/mid` scrubber) | 0 | 0 / 12 | **no** (`Settings`, `Chapters` missed at 80 ms) | **no** | no | yes |

### Why `dwell-aim` (`b-aim`) Won
- **`a` (`passthrough`)** still steals 7/17 edge taps (`Chapters` + `Scrubber`) and flashes the HUD 12 times on quick edge taps.
- **`c` (`stop-on-control`)** still steals 1/17 (`resting_in_band` over scrubber, because resting 500 ms > 250 ms arms it), flashes 12 times, AND **breaks natural first-try HUD clicks** (`Settings` and `Chapters` failed when clicked 80 ms after moving onto them).
- **`b-aim` (`dwell-aim`)** is the **only rule with 0 stolen taps, 0 accidental shows, 1-input reach to every HUD control, and 1st-try clicks for both edge-then-aim and key/right-click reveals**.
- **How it works (`window/ReaderHud.js` + `window/ReaderView.qml`):**
  1. Empty bar space on `topBar`/`bottomBar` has no blocking `MouseArea`, so clicks in empty bar space always reach `pageMouse` even while the HUD is shown (`hud_shown_empty_bar`: 2/2 correct).
  2. Moving into the top/bottom 48 px band starts a 250 ms dwell timer (anchored at `pendingPos` and restarted on `>= 4 px` glide; cancelled on window exit, drag press, go-to-page, or tap), so quick edge taps never trigger the HUD.
  3. When dwell reveals the bars underneath a stationary pointer, `hudArmed` starts `false` (no button hover highlight, normal arrow cursor). Clicking without aiming forwards `mouse.accepted = false` to `pageMouse` (tap wins, and the tap dismisses the HUD). Moving `>= 4 px` to aim at any button or scrubber arms it immediately, so clicking works on the first try (1 input). Explicit reveal (`i`, right-click, `b`, `s`, `t`) arms controls immediately.

---

## 3. Mihon `v0.21.3` Tap-Zone Parity & 1-Input Reader Settings

Checked directly against Mihon `v0.21.3` (`/home/ethos/.cache/miharchy-bench/ref/mihon`: `ViewerNavigation.kt`, `LNavigation.kt`, `KindlishNavigation.kt`, `EdgeNavigation.kt`, `RightAndLeftNavigation.kt`, `DisabledNavigation.kt`, `RectFExtensions.kt`, `PagerConfig.kt`, `WebtoonConfig.kt`, `PagerViewer.kt`, `WebtoonViewer.kt`):

- **Engine parity (`window/Reader.js`, `window/Settings.js`):** All 6 layouts (`default`, `l`, `kindle`, `edge`, `rightLeft`, `disabled`) and all 4 inversions (`none`, `horizontal`, `vertical`, `both`) for pager and webtoon already matched Mihon `v0.21.3` coordinates and action dispatch.
- **1-input settings panel (`window/ReaderView.qml`, `window/Reader.js`):**
  - Added direct 1-click option chips on `tapZonesPaged`, `tapInvertPaged`, `tapZonesWebtoon`, and `tapInvertWebtoon` inside the `s` settings panel, saving directly through `chooseValue()` -> `setting(row, value)`.
  - Verified in `tzf-all-qml` and `tzf-all-nat`: selecting each of `l`, `kindle`, `edge`, `rightLeft`, `disabled`, `default` from the open settings panel takes **1 click (`ok: true, inputs: 1`)**.
  - Added a live monospace **3×3 tap-zone legend** (`Reader.tapZoneGrid()`) under the active mode's tap-zone controls (`N next`, `P previous`, `· no turn`), computed directly from `Reader.tapZone()` so it always matches actual clicks.
  - Wrapped the settings panel in a `Flickable` with cursor-following scroll, pinned `HintBar` at the bottom, and full click/wheel blocking so shorter windows never clip rows or leak scrolls to the page behind.

---

## 4. Review Leftovers Closed

| Leftover from `6137b53` | Before (`tzb-uhk`) | After (`tzf-uhk`, `f52994a`) |
| --- | --- | --- |
| Updates `o` (read chapter directly) | `ok: true`, `inputs: 1`, `66.5 ms` | `ok: true`, `inputs: 1`, `61.3 ms` |
| History `Space` (resume chapter directly) | `ok: true`, `inputs: 1`, `9.4 ms` | `ok: true`, `inputs: 1`, `7.9 ms` |
| Pane hint on Library / Updates / History (`MangaDetail.qml:190`) | `esc grid` / **`esc grid`** / **`esc grid`** | `esc grid` / **`esc updates`** / **`esc history`** |
| Stale test titles (`window/tests/commands.test.js:402, 439, 805`) | Named old Enter/Library-only behavior | Updated titles + added `Space`, `o`, `updates`, `history` assertions |
| Stale lines (`docs/agents/window.md:20, 26, 29, 30`) | Library-only pane, bottom-left line, `ContextMenu` under reader, `TapHandler`/`HoverHandler` per cover | Updated to match current shared pane, HUD top bar, `ContextMenu` over reader, single cover `MouseArea`, and `ReaderHud.js` dwell-aim |

---

## 5. Baseline vs. After Performance & Regression Gate (Clean `f52994a`)

### Native Gate (`BENCH_NATIVE=1 gate.sh`, 5 reps) & QML Comparison

| Metric | Baseline (`6137b53`, `tzb-ng` / `fin-g`) | After (`f52994a`, `tzf-ng` / `tzf-qml-p`) | Delta | What limits it |
| --- | ---: | ---: | ---: | --- |
| Native gate exit / hard failures / `GATE CLOSE` lines | `exit 1` / `0` / **17** | `exit 1` / `0` / **10** | **-7 close lines** | All 6 reader-open close lines eliminated by lazy `hudLoader` |
| `opentrace-ltr-2000w` `readerOpen` / `shown` (native) | 12.89 / 63.65 ms | **8.01 / 50.18 ms** | **-4.88 / -13.47 ms** | Now well under 60 ms gate bound; limited by page list fetch + first decode |
| `opentrace-webtoon-2000w` `readerOpen` / `shown` (native) | 13.03 / 70.13 ms | **8.01 / 50.26 ms** | **-5.02 / -19.87 ms** | Now well under 65 ms gate bound; limited by strip fetch + first decode |
| `paged-ltr-2000w` open (native) | 51.56 ms | **43.23 ms** | **-8.33 ms** | Lazy `hudLoader` (`active: view.open && view.hudLoaded`) |
| `paged-ltr-2000` open (native) | 63.11 ms | **49.88 ms** | **-13.23 ms** | Cleared 60 ms gate bound |
| `paged-ltr-2000w` open (QML) | 68.29 ms | **58.94 ms** | **-9.35 ms** | Lazy `hudLoader` |
| `strip-2000` open (native) | 74.08 ms | **59.86 ms** | **-14.22 ms** | Cleared 60 ms gate bound; RSS 419.6 → **376.8 MB**, VRAM 196.0 → **176.4 MB** |
| `paged-ltr-2000w` paced turn p99 / max (native) | 1.83 / 1.83 ms | **1.77 / 1.77 ms** | -0.06 ms | Headless sway 165 Hz frame pacing + core page read |
| `paged-ltr-2000w` burst / sweep p99 (native) | 0.78 / 0.95 ms | **0.73 / 0.80 ms** | -0.05 / -0.15 ms | Within/better than baseline |
| `paged-ltr-2000w` paced turn p99 / max (QML) | 1.84 / 1.84 ms | **1.79 / 1.79 ms** | -0.05 ms | Within/better than baseline |
| `updates-226` open | 39.17 ms | **37.99 ms** | -1.18 ms | Under 39 ms target |
| `coldstart-2000w` first frame | 277.46 ms | **281.95 ms** | +4.49 ms | Run-to-run noise (`hudLoader` inactive at cold start; 0 new cold-start items) |
| `coldstart-2000w` rows / covers | 611.67 / 887.53 ms | **621.72 / 896.67 ms** | +10.05 / +9.14 ms | Run-to-run noise after extended bench load (`covers` passed gate rerun) |
| `coldstart-2000w` RSS / peak VRAM | 281.3 / 182.4 MB | **279.7 / 180.4 MB** | -1.6 / -2.0 MB | Improved |
| `paged-ltr-2000w` RSS / peak VRAM (native) | 345.4 / 233.1 MB | **342.7 / 231.1 MB** | -2.7 / -2.0 MB | Improved |

### HUD Flows & Clean HUD Experiment (`tzf-flows`, `tzf-hud-exp`, rev `f52994a`)

- **Control inputs:** every control (`chapterList`, `bookmark`, `settings`, `nextChapter`, `jumpToPage` scrubber) = **1 input** by mouse (`ok: true`); `t`, `b`, `s`, `]` = **1 input** by keyboard (`g` + digits + Enter = 4 keys).
- **Accidental HUD shows:** `edges` = **0** (0 paged + 0 webtoon); `anywhere` = **12** (7 paged + 5 webtoon).
- **Idle hide time:** `1500 → 1501 ms` (`1503 ms` in `tzf-flows`), `2500 → 2503 ms`, `3500 → 3502 ms`; stayed open during 450 ms top-to-bottom crossing.
- **Page coverage:** hidden = **`0 px²` (`0%`)**; shown at `1440x900` = `107,136 px²` (`8.27%`).

---

## 6. Screenshots (Before vs. After at 4 Widths)

All 24 screenshots (`1440x900`, `1100x900`, `820x900`, `560x900`, scale 1) live in `.claude/ui/reader-tapzones/screenshots/`:
- Baseline (`6137b53`): `base-{1440,1100,820,560}-{reader-hidden,reader-shown,reader-settings}.png`
- After (`f52994a`): `after-{1440,1100,820,560}-{reader-hidden,reader-shown,reader-settings}.png`

Visually verified: all 6 layout chips fit on one single row, all 4 inversion chips fit on one single row, the 3×3 tap-zone legend sits cleanly below the active mode's controls, and `HintBar` stays pinned at the bottom of the panel with zero clipping across all four widths.

---

## 7. Review Findings (Independent Adversarial Diff & Screenshot Review)

*(External Grok/Claude tmux panes were not attached in this CLI session; an independent read-only `research` subagent audited `git diff 6137b53..1efe744` and the screenshots.)*

### Fixed in `f52994a`
1. **[HIGH] Settings panel leaked wheel, right-click, and margin clicks to `pageMouse`:** Added `acceptedButtons: Qt.AllButtons` + `onWheel` accept on the backdrop `MouseArea` (closing on left-click only) and a full-box blocker `MouseArea` inside `panelBox` before `panelFlick`.
2. **[HIGH] Pending edge dwell was not cancelled on pointer exit, drag press, or `g` go-to-page, and `edgeHit` accepted out-of-bounds `y`:** Added `"cancelDwell"` in `ReaderHud.js` (clears `dwellPending` without hiding an already-shown HUD), wired it to `pageMouse.onExited`, `pageMouse.onPressed`, and `openEdit()`, and guarded `y < 0 || y > height` in `edgeHit`.
3. **[MEDIUM] Reopening scrolled settings panel reset `contentY = 0` while `panelCursor` stayed off-screen; `HintBar` scrolled out of view; `panelBox.height` unclamped:** Pinned `HintBar` (`panelHint`) to `panelBox.bottom` outside `panelFlick`, scrolled to `panelCursor` via `Qt.callLater(panelFlick.followCursor)` on open, and clamped `maxHeight` with `Math.max(fontSize * 6, ...)`.
4. **[MEDIUM] Smooth high-Hz mouse glides across the edge band failed to restart `hudDwellTimer` and churned `hudState`; mode change left `dwellPending`:** Anchored `pendingPos` until cumulative travel `>= ARM_PX` (zero state churn below threshold, timer restarts reliably on smooth glides) and cleared `dwellPending` on `"mode"`.
5. **[LOW] `commands.test.js:807` renamed without Updates/History assertions; `docs/agents/window.md` lacked `ReaderHud.js` summary:** Added Updates/History assertions and documented `ReaderHud.js` dwell-aim + tap-zone panel in `docs/agents/window.md`.

### Rejected / Deferred
- **[LOW] `panelRep` rebuilds its 28 rows when `values` changes (`ReaderView.qml:51`):** Deferred — `panelRows` is only active while `panelOpen === true`, has zero impact on reading turns or startup, and changing `Reader.panelRows()` to static keys would churn its API and existing tests for negligible gain.
- **[LOW] `Commands.js:121` palette title for `manga.paneBack` still says `"Back to the grid"`:** Deferred — low-priority string polish outside `MangaDetail.qml:190` hint scope; safe to generalize later if desired.

---

## 8. Taste Calls Left to Kevin

1. **HUD idle timeout:** currently `1500 ms` (verified `1501–1503 ms` actual; `2500 ms` and `3500 ms` measured identically cleanly during 450 ms crossing).
2. **Dwell-aim blind-park behavior:** `dwell-aim` keeps `0/54` stolen taps by requiring `>= 4 px` pointer movement after edge-dwell reveal before arming a control (`i` and right-click arm immediately). If blind motionless clicks directly on a memorized button pixel matter more than `0` stolen taps on a pointer resting over the scrubber, plain `dwell` (`1/17` stolen) is the alternative.
3. **Pane delay (`150 ms` vs `50 ms`), hover on the library pane, and whether the full manga page goes away** (carried over from `ui/detail-pane`).
4. **Merging `ui/reader-hud-panes` and `ui/reader-tapzones`** into `main` (nothing pushed or merged).
