# Baseline: Reader Tap Zones & Edge HUD (`6137b53`)

Measured on branch `ui/reader-tapzones` created from clean `6137b53` (`ui/reader-hud-panes`) inside `/home/ethos/.cache/miharchy-bench/trees/ui-work`.

## Worktree & Environment

```
/home/ethos/Projects/miharchy                   bae86ec [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work 6137b53 [ui/reader-tapzones]
```

- Start commit: `6137b53` (`Docs: reader HUD and Updates/History panes baseline, report, screenshots, and gate row`)
- Headless sway started beforehand via `bench.sh sway` (worktree harness workaround).
- Test suite on `6137b53`: `npm --prefix window test` -> **1103/1103 pass**; `npm --prefix window run lint:qml` -> **136 warnings**.

---

## Step 0: Proof of Grok's Finding (Edge-Band Stolen Taps)

Real-window scenario: `.claude/skills/bench-miharchy/steps/ui-tapzones-edge.js` (`BENCH_MODE=default,l`, viewport `1440x900`, `topY = 14`, `botY = 886`, left `0.16w`, middle `0.50w`, right `0.84w`).
Measured on clean `6137b53` for both **QML view** (`tzb-edge-qml`, `surface=0`) and **native `PageSurface`** (`tzb-edge-nat`, `surface=1`):

| Surface | Total edge taps | Correct | Stolen (total) | Stolen by empty bar | Stolen by HUD control | Wrong direction |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| QML (`tzb-edge-qml`) | 20 | 5* | **15** (16*) | 8 | 7 (8*) | 0 |
| Native (`tzb-edge-nat`) | 20 | 5* | **15** (16*) | 8 | 7 (8*) | 0 |

\*Note on webtoon bottom `move_then_click`: the automated check classified `scrolled_down(1210)` as `correct` because `dy > 20`, but a real half-view webtoon tap scrolls `~450 px` (as seen in native `click_before_hud`: `scrolled_down(450)`). Clicking `(720, 886)` with the bottom bar visible actually hit the page scrubber and jumped `1210 px` to the middle of the chapter — making the true stolen count **16/20** (`8` empty-bar swallows + `8` unintended HUD controls).

### Case-by-Case Breakdown (Identical on QML and Native except webtoon `click_before_hud` `dy`)

| Surface | Mode | Layout | Kind | Band / Third | HUD shown before click | Expected | Actual outcome | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Both | Paged RTL | `default` | `move_then_click` | top / left | true | +1 | nothing | **stolen (empty bar)** |
| Both | Paged RTL | `default` | `move_then_click` | top / middle | true | 0 | no turn | correct |
| Both | Paged RTL | `default` | `move_then_click` | top / right | true | -1 | `hud:chapters` opened | **stolen (HUD control)** |
| Both | Paged RTL | `default` | `move_then_click` | bottom / left | true | +1 | `hud:scrubber(6->4)` | **stolen (HUD control)** |
| Both | Paged RTL | `default` | `move_then_click` | bottom / middle | true | 0 | `hud:scrubber(6->13)` | **stolen (HUD control)** |
| Both | Paged RTL | `default` | `move_then_click` | bottom / right | true | -1 | nothing | **stolen (empty bar)** |
| Both | Paged RTL | `l` | `move_then_click` | top / left | true | -1 | nothing | **stolen (empty bar)** |
| Both | Paged RTL | `l` | `move_then_click` | top / middle | true | -1 | nothing | **stolen (empty bar)** |
| Both | Paged RTL | `l` | `move_then_click` | top / right | true | -1 | `hud:chapters` opened | **stolen (HUD control)** |
| Both | Paged RTL | `l` | `move_then_click` | bottom / left | true | +1 | `hud:scrubber(6->4)` | **stolen (HUD control)** |
| Both | Paged RTL | `l` | `move_then_click` | bottom / middle | true | +1 | `hud:scrubber(6->13)` | **stolen (HUD control)** |
| Both | Paged RTL | `l` | `move_then_click` | bottom / right | true | +1 | nothing | **stolen (empty bar)** |
| Both | Paged RTL | `default` | `resting_in_band` | top / left | true | +1 | nothing | **stolen (empty bar)** |
| Both | Paged RTL | `default` | `resting_in_band` | bottom / right | true | -1 | nothing | **stolen (empty bar)** |
| Both | Paged RTL | `l` | `resting_in_band` | bottom / middle | true | +1 | `hud:scrubber(6->13)` | **stolen (HUD control)** |
| Both | Paged RTL | `default` | `click_before_hud` | top / left | false | +1 | turned next | correct |
| Both | Paged RTL | `l` | `click_before_hud` | bottom / middle | false | +1 | turned next | correct |
| Both | Webtoon | `default` | `move_then_click` | top / middle | true | scroll up | `nothing (dy=0)` | **stolen (empty bar)** |
| Both | Webtoon | `default` | `move_then_click` | bottom / middle | true | scroll down | `scrubber jump (dy=1210)` | **stolen (HUD control)** |
| Native / QML | Webtoon | `default` | `click_before_hud` | bottom / middle | false | scroll down | `scrolled_down(450)` / `(1210)` | correct |

**Verdict on Grok's finding: 100% PROVEN.** Moving the pointer into the top or bottom 48 px immediately reveals `topBar`/`bottomBar` (`window/ReaderHud.js:99-106`), whose full-bar `MouseArea { acceptedButtons: Qt.AllButtons }` (`window/ReaderView.qml:1601-1604, 1690-1693`) swallows empty-bar clicks (`8/20`) while `hudChaptersBtn` and `hudScrubber` intercept edge taps over those coordinates (`7-8/20`).

---

## Existing Tap-Zone Layouts & Inversion vs. Mihon `v0.21.3`

Inspected Mihon `v0.21.3` (`/home/ethos/.cache/miharchy-bench/ref/mihon`: `ViewerNavigation.kt`, `LNavigation.kt`, `KindlishNavigation.kt`, `EdgeNavigation.kt`, `RightAndLeftNavigation.kt`, `DisabledNavigation.kt`, `RectFExtensions.kt`, `PagerConfig.kt`, `WebtoonConfig.kt`):

- **Engine parity (`window/Reader.js` + `window/Settings.js`):** All 6 layouts (`default`, `l`, `kindle`, `edge`, `rightLeft`, `disabled`) and all 4 inversions (`none`, `horizontal`, `vertical`, `both`) for both paged (`tapZonesPaged` / `tapInvertPaged`) and webtoon (`tapZonesWebtoon` / `tapInvertWebtoon`) already exist with identical `RectF` coordinates and identical `default` resolution (`rightLeft` for LTR/RTL pager, `l` for vertical pager and webtoon/continuous-vertical).
- **UI gap:** In `ReaderView.qml`'s `s` settings panel, `tapZonesPaged`, `tapInvertPaged`, `tapZonesWebtoon`, and `tapInvertWebtoon` are cycling text rows (`1–5` inputs to reach a layout, not **1 input from the open settings panel**), the settings panel is a non-scrollable `Column` that clips on short windows, and there is no tap-zone preview/legend.

---

## Clean HUD Experiment Rerun (`tzb-hud-exp`, rev `6137b53`)

Re-run of `ui-hud-exp` on clean `6137b53` (replacing the earlier `bae86ec+dirty` `rha-hud-exp` run):

| Trigger mode | Paged accidental shows | Webtoon accidental shows | Total accidental shows | Control reach | Click inputs |
| --- | ---: | ---: | ---: | --- | ---: |
| `anywhere` | 7 | 5 | **12** | ok | 1 |
| `edges` (shipped default) | 0 | 0 | **0** | ok | 1 |

- **Idle hide times:** `1500 -> 1502 ms`, `2500 -> 2502 ms`, `3500 -> 3502 ms` (all stayed open during 450 ms top-to-bottom crossing).
- **Coverage:** hidden = `0 px²` (`0%`); shown at `1440x900` = `42 px` top + `44.8 px` bottom (`9.6%` height).

---

## Review Leftovers Baseline (`tzb-uhk`, rev `6137b53`)

| Check | Result on `6137b53` |
| --- | --- |
| Updates `o` (open chapter directly) | `ok: true`, `inputs: 1`, `ms: 66.5` (manga 65, chapter 9957) |
| History `Space` (resume chapter directly) | `ok: true`, `inputs: 1`, `ms: 9.4` (manga 1, chapter 1) |
| Pane hint on Library | `" r refresh   esc grid   "` |
| Pane hint on Updates | `" r refresh   esc grid   "` (bug: says `grid` instead of `updates`) |
| Pane hint on History | `" r refresh   esc grid   "` (bug: says `grid` instead of `history`) |

---

## Performance & Regression Gate Baseline (5 reps each, clean `6137b53`)

Native gate run: `BENCH_NATIVE=1 .claude/skills/bench-miharchy/scripts/gate.sh tzb-ng . 5` (rev `6137b53`, `exit 1`, **0 hard `GATE FAILED`**, **17 `GATE CLOSE`**, appended to `.claude/perf/gate-runs.tsv`). QML comparison from identical code hash `fin-g` (`05d937f`, same `window/` code as `6137b53`).

| Metric | Native (`tzb-ng`, `6137b53`) | QML (`fin-g`, same code) | Note |
| --- | ---: | ---: | --- |
| `coldstart-2000w` first frame | **277.46 ms** | 279.32 ms | 5 reps median |
| `coldstart-2000w` rows | **611.67 ms** | 612.90 ms | |
| `coldstart-2000w` covers | **887.53 ms** | 886.28 ms | |
| `coldstart-2000w` window RSS max | **281.3 MB** | 278.9 MB | |
| `coldstart-2000w` peak VRAM | **182.4 MB** | 182.4 MB | |
| `paged-ltr-2000w` open | **51.56 ms** | 68.29 ms | |
| `paged-ltr-2000w` paced turn p99 / max | **1.83 / 1.83 ms** | 1.84 / 1.84 ms | |
| `paged-ltr-2000w` burst / sweep p99 | **0.78 / 0.95 ms** | 3.05 / 1.39 ms | |
| `paged-ltr-2000w` RSS / VRAM max | **345.4 / 233.1 MB** | 368.5 / 205.2 MB | |
| `opentrace-ltr-2000w` `readerOpen` / `shown` | **12.89 / 63.65 ms** | 12.64 / 76.34 ms | `readerOpen` inflated by eager `hudLoader` |
| `opentrace-webtoon-2000w` `readerOpen` / `shown` | **13.03 / 70.13 ms** | 13.44 / 99.61 ms | `readerOpen` inflated by eager `hudLoader` |
| `strip-2000` open | **74.08 ms** | 81.50 ms | |
| `updates-226` open | **39.17 ms** | 37.94 ms | |

**Key finding on `readerOpen`:** `hudLoader` has `active: view.open`, synchronously constructing `topBar` + `bottomBar` (~15 buttons + scrubber + handlers) on reader open, adding ~12–13 ms to `opentrace.readerOpen` and pushing `opentrace-ltr-2000w` (63.65 > 60), `opentrace-webtoon-2000w` (70.13 > 65), `paged-ltr-2000.open.ms`, and `strip-2000.open.ms` into `GATE CLOSE`. Deferring `hudLoader` until the first HUD reveal (`view.open && view.hudLoaded`) should remove that ~10–12 ms with zero UX change.

## Baseline Screenshots (`6137b53`)

Saved in `.claude/ui/reader-tapzones/screenshots/`:
- `base-{1440,1100,820,560}-reader-hidden.png`
- `base-{1440,1100,820,560}-reader-shown.png`
- `base-{1440,1100,820,560}-reader-settings.png`
