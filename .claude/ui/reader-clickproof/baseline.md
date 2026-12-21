# Baseline: Generated Click Proof, Double-Click Zoom & Vertical Paged (`8600ef0`)

Measured on branch `ui/reader-clickproof` created from clean `8600ef0` (`ui/reader-tapzones`) inside `/home/ethos/.cache/miharchy-bench/trees/ui-work`. Every recorded run has a clean `rev` (zero `+dirty`).

## Worktree & Environment

```
/home/ethos/Projects/miharchy                   bae86ec [main]
/home/ethos/.cache/miharchy-bench/trees/ui-work 8600ef0 [ui/reader-clickproof]
```

- Start commit: `8600ef0` (`Docs: reader tap-zones report, after screenshots, and native gate row`)
- Code hash (`window/`, `core/`, `native/`, `shell/`): `2a490c98d7d6` (identical to `f52994a`: `git diff f52994a..8600ef0 -- window core native shell` is empty).
- Test & lint baseline on `8600ef0`: `npm --prefix window test` -> **1107/1107 pass**; `npm --prefix window run lint:qml` -> **136 warnings**.

---

## Step 0: Closing Grok's Proof Holes on Clean `8600ef0`

Measured with `.claude/skills/bench-miharchy/steps/ui-clickproof-step0.js` (`cpb-s0-qml`, `surface=0`, rev `8600ef0`; `cpb-s0-nat`, `surface=1`, rev `8600ef0`) at `1440x900` against an independent Mihon `v0.21.3` oracle (does not call `Reader.js`).

Every one of the **14 live HUD control rectangles** was discovered at runtime (`hudBackBtn`, `hudChaptersBtn`, `hudBookmarkBtn`, `hudSettingsBtn`, `hudPrevChapterBtn`, `hudScrubber` at `0.15w`/`0.50w`/`0.85w`, `hudNextChapterBtn`, `hudModeBtn`, `hudFitBtn`, `hudZoomInBtn`, `hudZoomResetBtn`, `hudZoomOutBtn`) and clicked in `hidden`, `shown_unarmed` (after `310 ms > 250 ms` dwell, recording `hudShown === true && hudArmed === false` before click), and `shown_armed` (after edge dwell + move onto control, recording `hudShown === true && hudArmed === true`). All 6 layouts (`default`, `l`, `kindle`, `edge`, `rightLeft`, `disabled`) × all 4 inversions (`none`, `horizontal`, `vertical`, `both`) were tested in `shown_unarmed` on `hudChaptersBtn` (top-right, `(1236, 18)`) and `hudScrubber_mid` (bottom-mid, `(584, 881)`), plus 60 webtoon `shown_unarmed` clicks covering left (`0.16w`), middle (`0.50w`), and right (`0.84w`) thirds in both top (`y=18`) and bottom (`y=882`) bands.

### Counts Per HUD State (QML & Native, `rev = 8600ef0`)

| Surface | HUD State | Total | Correct | Stolen | Wrong Dir | Control Pressed | Notes |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| QML (`cpb-s0-qml`) | `shown_unarmed` (62 paged + 60 webtoon) | **122** | **122** | **0** | **0** | **0** | Every control rect, all 6 layouts × 4 inversions, webtoon L/M/R top & bottom |
| QML (`cpb-s0-qml`) | `shown_armed` (all 14 controls) | **14** | **14** | **0** | **0** | **14** | Every single HUD control activated on 1st try |
| QML (`cpb-s0-qml`) | `hidden` (all 14 control rects) | 14 | 13 | 1* | 0 | 1* | *Harness race: prior `hudBookmarkBtn` async reply arrived late and called `showHud()` |
| Native (`cpb-s0-nat`) | `shown_unarmed` (62 paged + 60 webtoon) | **122** | **122** | **0** | **0** | **0** | Identical to QML: **0** stolen, **0** wrong direction |
| Native (`cpb-s0-nat`) | `shown_armed` (all 14 controls) | **14** | **14** | **0** | **0** | **14** | Identical to QML: **14/14** activated on 1st try |
| Native (`cpb-s0-nat`) | `hidden` (all 14 control rects) | 14 | 11 | 3* | 0 | 2* | *Same async bookmark reply + prior `hudPrevChapterBtn`/`hudNextChapterBtn` chapter-load race before `openPagedAt` settled |

**Result on Grok's proof holes:** `dwell-aim` passthrough holds completely across all 14 control rectangles, all 6 layouts × 4 inversions, and webtoon L/M/R thirds (**122/122 `shown_unarmed` correct, 14/14 `shown_armed` pressed on both QML and native**). However, Step 0 also exposed a real async race to be careful of: a late `reader.bookmark` server reply calls `view.showHud()` unconditionally, which can re-arm the HUD if the user already dismissed it before the reply returned.

### Small Pointer Drift After Dwell (`1, 2, 3, 4, 5 px`, Identical on QML & Native)

Tested on `hudChaptersBtn` (`(1236, 18)`) and `hudScrubber_mid` (`(584, 881)`) in `l` layout after `310 ms` dwell (`hudAtDwell=true`, `armedAtDwell=false`):

| Drift after dwell | `hudChaptersBtn`: `armedAfterDrift` | `hudChaptersBtn`: outcome | `hudScrubber_mid`: `armedAfterDrift` | `hudScrubber_mid`: outcome |
| ---: | --- | --- | --- | --- |
| `1 px` | `false` | Page turned `-1` (passed through) | `false` | Page turned `+1` (passed through) |
| `2 px` | `false` | Page turned `-1` (passed through) | `false` | Page turned `+1` (passed through) |
| `3 px` | `false` | Page turned `-1` (passed through) | `false` | Page turned `+1` (passed through) |
| `4 px` | **`true`** | **`Chapters` opened (control pressed)** | **`true`** | **Scrubber jumped (`+5` pages)** |
| `5 px` | **`true`** | **`Chapters` opened (control pressed)** | **`true`** | **Scrubber jumped (`+5` pages)** |

Exact sharp threshold at `ARM_PX = 4` (`ReaderHud.js:20, 94-99`).

---

## Step 1: Double-Click, Vertical Paged, HUD (QML & Native), and Gate Baseline (`8600ef0`)

### Double-Click & Single-Click Turn Latency (`cpb-dv2-qml`, `cpb-dv2-nat`, rev `8600ef0`)

| Metric | QML (`surface=0`) | Native (`surface=1`) |
| --- | --- | --- |
| Single-click click-to-turn latency (10 clicks, median / range) | **1.19 ms** (`0.82–8.67 ms`) | **0.67 ms** (`0.57–0.89 ms`) |
| Paged double-click #1 (left third, `paged-rtl`, page 5) | Turned **2 pages** (`5 → 7`), zoom stayed `1 → 1` | Turned **2 pages** (`5 → 7`), zoom stayed `1 → 1` |
| Paged double-click #2 (left third, `paged-rtl`, page 7) | Turned **2 pages** (`7 → 9`), zoom stayed `1 → 1` | Turned **2 pages** (`7 → 9`), zoom stayed `1 → 1` |
| Webtoon double-click (center / bottom) | Center `dy=0`, bottom `dy=+450` (scrolled), `scale=1` | Center `dy=0`, bottom `dy=+450` (scrolled), `scale=1` |

Root cause: `ReaderView.qml:1548-1550` calls `view.tap(mouse.x, mouse.y)` on both `onClicked` and `onDoubleClicked`, turning twice and never zooming.

### Vertical Paged Mode Today (`cpb-dv2-qml`, `cpb-dv2-nat`, rev `8600ef0`)

- Mode: `paged-vertical`, `inStrip: false`.
- Layout: renders a single page inside horizontal-style `pager` (`itemCount: 1`, `shownWidth: 1440`, `shownHeight: 900`, `hasVerticalStack: false`). `pager.place()` sets `contentX = 0` (left-aligned, whereas Mihon's `PagerConfig.kt` centers vertical paged automatic zoom start).
- Axis of movement: instant page swap with no vertical stack or vertical slide transition; `tap` on bottom/top turns `+1` / `-1` on a fit-screen page (and scrolls half-view first on a tall/zoomed page).

### HUD Flows & HUD Experiment on Both QML and Native (`rev = 8600ef0`)

| Check | QML (`cpb-flows-qml` / `cpb-hud-qml`) | Native (`cpb-flows-nat` / `cpb-hud-nat`) |
| --- | --- | --- |
| Mouse inputs (`Chapters`, `Bookmark`, `Settings`, `Next ›`, `Scrubber`) | **1** each (`ok: true`) | **1** each (`ok: true`) |
| Keyboard inputs (`t`, `b`, `s`, `]` / `g`+digits+Enter) | **1** each / 4 (`ok: true`) | **1** each / 4 (`ok: true`) |
| Idle hide (`1500 / 2500 / 3500 ms`) | `1502 / 2500 / 3503 ms` (`1503` in flows) | `1503 / 2502 / 3503 ms` (`1503` in flows) |
| Accidental shows (`edges` / `anywhere`) | **0** / **12** | **0** / **12** |
| Hidden / Shown coverage (`1440x900`) | **0 px² (`0%`)** / `107,136 px²` (`8.27%`) | **0 px² (`0%`)** / `107,136 px²` (`8.27%`) |

### Performance & Native Gate Baseline (`tzf-ng`, code hash `2a490c98d7d6` = `8600ef0`, 5 reps)

- `coldstart-2000w`: first frame **281.95 ms**, rows **621.72 ms**, covers **896.67 ms**, RSS **279.7 MB**, peak VRAM **180.4 MB**.
- `paged-ltr-2000w` (native): open **43.23 ms**, paced turn p99/max **1.77 / 1.77 ms**, burst p99 **0.73 ms**, sweep p99 **0.80 ms**, RSS **342.7 MB**, VRAM **231.1 MB**.
- `paged-vertical-2000w` (native): open **43 ms**, paced turn p99/max **1.79 / 1.79 ms**, burst p99 **0.68 ms**, sweep p99 **0.88 ms**, RSS **345.2 MB**, VRAM **229.0 MB**.
- `paged-ltr-2000w` (QML, `tzf-qml-p`, 5 reps): open **58.94 ms**, paced turn p99/max **1.79 / 1.79 ms**, burst p99 **1.25 ms**, RSS **362.9 MB**, VRAM **207.2 MB**.
- `opentrace-ltr-2000w` / `opentrace-webtoon-2000w` (native): **50.18 ms** / **50.26 ms** (both pass gate).
- `strip-2000` (native): open **59.86 ms** (passes gate).
- `updates-226`: **37.99 ms**.

**All 10 `GATE CLOSE` lines from `tzf-ng` (`exit 1`, `0` hard `GATE FAILED`):**
1. `coldstart-2000w.coldstart.rows`: median `621.36 > 560`
2. `coldstart-2000w.coldstart.rows`: `5 of 5 reps > 585`, worst `626.79`
3. `coldstart-5000w.coldstart.covers`: median `1223.22 > 1150`
4. `coldstart-5000w.coldstart.covers`: `5 of 5 reps > 1200`, worst `1238.42`
5. `coldstart-5000w.coldstart.rows`: median `960.35 > 800`
6. `coldstart-5000w.coldstart.rows`: `5 of 5 reps > 845`, worst `973.04`
7. `paged-ltr-2000w.turns.paced.p99`: median `1.76 > 1.5`
8. `paged-rtl-2000w.turns.paced.p99`: median `1.83 > 1.5`
9. `paged-vertical-2000w.turns.paced.p99`: median `1.79 > 1.5`
10. `paged-ltr-2000.rss.all.core.max`: median `497884 > 465000`

### Baseline Screenshots (`8600ef0`)

Saved in `.claude/ui/reader-clickproof/screenshots/`:
- `base-{1440,1100,820,560}-dblclick-zoom.png`
- `base-{1440,1100,820,560}-vertical-paged.png`
