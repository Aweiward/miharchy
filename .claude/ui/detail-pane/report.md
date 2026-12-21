# Detail pane: report

Branch `ui/detail-pane`, from `2a34333`. Nothing is pushed. The baseline is in `baseline.md`. The scenario files are in `.claude/skills/bench-miharchy/steps/ui-*.js`, and `agg.py` here builds the noise tables.

## What landed

- **#1 Pane.** A right-hand pane shows the manga under the Library cursor: cover, title, author, status, source, genres, description (click to expand), Resume, chapters. Enter opens the full page, and Esc returns with the pane as it was. Ctrl+Right and Ctrl+Left move focus, `j`/`k` walk the chapters, `i` toggles the pane, and the left edge drags and keeps its width. Docked from 1000 px, a drawer on `p` from 700 to 999 px, grid only below 700 px.
- **#2 Pointer.** Right click or Shift+F10 on a cover or a chapter row opens a menu of the existing commands. A hover on a cover shows Continue. Ctrl+click and Shift+click select, and a selection bar lists the existing bulk keys.
- **#3 Toolbar and docked filter.** The category row now holds `/ search`, `Filter` and `Sort`. `F` opens the same sort and filter rows docked in the pane's column from 1000 px, and as the old popup below that.

## Inputs (real window, 1440x900)

A double click counts 2. "Before" is `2a34333`. Counts come from `ui-flows.js` and `ui-actions.js`; each ran once per tree.

| Task | Keyboard before / after | Mouse before / after |
|---|---|---|
| Chapter lists of 4 neighbouring titles | 10 / 3 | 11 / 3 |
| Mark one chapter read | 2 / 2 | 3 / 2 |
| Mark a whole manga read, from the grid | 1 / 1 | no route / 2 |
| Download from the grid | 1 / 1 | 3 / 2 |
| Change categories from the grid | 1 / 1 | 3 / 2 |

- **Target met for the cursor's manga.** The pane already shows it: 0 inputs, 0.3 ms to read back. Moving to the next title costs the one input that moves the cursor (3 for 4 titles). The goal "0 extra inputs" holds. The inputs that remain are the cursor moves themselves.
- **What limits the 3.** A new title shows 162 to 167 ms after the move. The pane waits 150 ms before it asks core, so `j` held down does not send one request per cover. The full page showed a title in 15 to 20 ms in the baseline, because it opened from a warm cache. So the pane takes fewer inputs and more time per title.
- **Mouse download and categories, before.** 3 comes from the full page's hint bar, with the clicks run and the end state not read back (see `baseline.md`).
- **Same-count rows.** The keyboard rows for download, categories and whole-manga read were already one key. They stay at one.
- **Mark one chapter read.** After: 627 ms by keyboard and 626 ms by mouse. Before: 1199 ms and 1321 ms. One run each, so read the gap as a direction.
- **Stays on the grid.** The "after" paths do not leave the grid. The "before" paths end on the full page, and a return to the grid costs one more input that these counts leave out.

## Hover or click: the experiment

`ui-hover.js` drives a pointer over the grid at 1440x900 and counts changes of the pane's target (`paneTarget`). Both modes ran in one window (flag `miharchy.paneFollowsHover`).

| Scripted pointer | Cursor only: changes | Follow hover: changes |
|---|---|---|
| Crosses 8 covers, 70 ms each, to reach the pane | 0 | 0 |
| Rests 450 ms on each of 4 covers (browsing) | 0 (needs 4 clicks) | 4, 0 clicks |
| Rests on a cover while the wheel scrolls 5 notches | 0 | 1 accidental (pane switched to another manga) |
| Pointer rests, then keyboard moves the cursor 2 | 2 | 2 (final pane = cursor manga) |

- **Result.** A fast crossing never changes the pane in either mode, because the pane waits 250 ms of rest. Follow-hover wins on inputs (0 clicks to browse). It loses on one accidental change per wheel scroll with a still pointer.
- **Decision for now.** The default is cursor only, with the flag off. Both prototypes cost the same code. The call is yours (see the end).
- **A fix is available.** Ignore hover until the pointer moves after a scroll. That should remove the one accidental change. I did not build it.

## Cost

Five independent runs of 5 reps each on each tree (the first rep of each run left out). The last column is the spread of the run medians.

| Metric (2000 titles) | Before | After | Verdict |
|---|---|---|---|
| Cold start, first frame | 271 ms (267 to 273) | 284 ms (280 to 286) | +13 ms, outside the noise |
| Library open (`rows`) | 611 ms (610 to 612) | 621 ms (618 to 627) | +10 ms (+1.8%), outside the noise |
| First screen of covers (`covers`) | 903 ms (897 to 906) | 900 ms (891 to 904) | same |
| Library scroll p99 | 6.3 to 6.7 ms | 6.1 to 6.2 ms | no worse |
| Scroll dropped frames, blank samples | 1 to 3, 0 | 1 to 2, 0 | no worse |
| Window RSS, cold start | 278 MB (278 to 279) | 281 MB (281 to 282) | +3 MB |
| Window VRAM peak | 182 MB | 201 to 203 MB (one run 180) | +20 MB, fixed in `7ec303a` (see Follow-up) |
| Core RSS | 236 to 247 MB | 235 to 250 MB | same |

Two more rows moved on other scenarios. `updates-226` (the time to open Updates) went from 39 ms (38 to 73) to 57 ms (53 to 59). Core RSS in `paged-ltr-2000` went from a median of 442 MB (reps 429 to 510) to 492 MB (reps 488 to 495).

### What limits these numbers

- **VRAM +20 MB.** Found and fixed in `7ec303a`: see Follow-up. The paragraph that stood here said the cause was open.
- **Cold start +10 ms on `rows`.** By commit: pane +2 ms, menu and selection +4 ms, toolbar +8 ms. The first-frame +13 ms comes with the pane commit. These steps are near the noise of one 5-rep run. The 5-run table above is the reason I call the total real.
- **`updates-226` +18 ms.** The pane causes it. With the pane forced hidden the time is 39 ms again, the same as before. The pane's second detail view builds just as the scenario opens Updates. It is a one-time cost after the first Library paint. I did not time it apart from that.
- **Core RSS in `paged-ltr-2000`.** Core code did not change. The baseline reps themselves range from 429 to 510 MB, so the median move sits inside the baseline's own spread. I did not find a cause.

## Follow-up: the hidden-pane cost (`db0d00f`, `7ec303a`)

**The hunk.** It is the `width` of the chapter filter and sort panel in `window/MangaDetail.qml`, in the first pane commit (`8d24ca2`). It changed from `fontSize * 30` to `Math.min(fontSize * 30, view.width - fontSize * 4)`, so the panel does not run off a narrow pane. Bound all the time, it raised the window's peak VRAM at start-up by 20 MB. This happens with the pane never shown, because the full page's `MangaDetail` is made at start-up. I did not find why a bound `width` on a hidden panel costs VRAM.

How I found it, on `coldstart` at 2000 titles, one run of 5 reps each (VRAM peak of the run median):

| Tree | VRAM |
|---|---|
| `657efc2`, parent of the pane commit | 180 MB |
| `8d24ca2`, the pane commit | 203 MB |
| parent + the pane commit's `MangaDetail.qml` only | 201 MB |
| parent + the pane commit's `LibraryView.qml` only | 182 MB |
| `MangaDetail.qml` hunks 0 to 10 / hunks 0 and 11 to 17 | 182 / 203 MB |
| hunks 0 and 11 (pane block, chapter list anchors) / hunks 0 and 12 to 17 | 182 / 203 MB |
| hunks 0, 12, 13 (rows) / hunks 0, 14 to 17 (panel widths) | 180 / 203 MB |
| hunk 0 with 14 / 15 / 16 / 17 alone | 180 / 201 / 182 / 182 MB |

Hunk 15 is the options panel. `Math.min` on the downloads, picker and duplicates panels costs nothing.

**The change.** `7ec303a` binds the clamp only while the panel is open: `width: view.optionsOpen ? Math.min(...) : fontSize * 30`. The open panel is the same as before. `db0d00f` tried the clamp in the pane only. It fixed the full page but not the pane's own `MangaDetail`, so VRAM stayed 201 to 203 MB in 2 of 5 runs. `7ec303a` supersedes it.

**Before and after.** `coldstart`, 2000 titles, 5 runs of 5 reps each, interleaved in one session. Median of the 5 run medians, with min to max:

| Tree | first frame ms | `rows` ms | VRAM peak |
|---|---|---|---|
| `2a34333` base | 271 (263 to 273) | 604 (600 to 609) | 180 to 182 MB |
| `323409f` before the fix | 283 (282 to 287) | 619 (612 to 622) | 201 to 203 MB |
| `7ec303a` after the fix | 283 (280 to 285) | 614 (612 to 624) | 180 to 182 MB (all 5 runs) |
| `7ec303a`, pane forced hidden (`paneShown` false) | 278 (276 to 280) | 622 (620 to 630) | 182 MB |

- **VRAM is back at the base.** All 5 runs read 180 to 182 MB.
- **First frame and `rows` are not.** They stay about 12 ms and 10 ms above the base, and the pane forced hidden does not remove them. So the pane is not their cause. On the pane commit alone, with the VRAM fix, the first frame was 273 to 278 ms against 270 for the parent, inside the noise. The rest comes from the later commits (the menu, the selection bar, the toolbar: `rows` +4 ms and +8 ms by commit, from the table above). I did not ablate those hunks, so I leave the +10 ms as it is.

## The pane's delay

A new title shows after the pane's debounce plus the load. Measured with a scratch scenario (not committed) in the real window: `l` once, then the time until the pane shows the new title with its chapters. Then a sweep of 10 `l` presses 40 ms apart (a held key), counting the titles the pane switched to. The debounce is `paneDebounce` in `Main.qml`; I changed it only in a scratch copy. 5 single moves and 3 sweeps per rep, 3 reps.

| Debounce | One move: key to title shown | Sweep of 10 titles at 40 ms: titles loaded | Sweep: last key to title shown |
|---|---|---|---|
| 150 ms (default) | 163 to 170 ms | 2 (first and last) | 121 to 138 ms |
| 100 ms | 113 to 120 ms | 2 | 71 to 80 ms |
| 50 ms | 62 to 71 ms | 2 | 20 to 37 ms |
| 0 ms | 12 to 22 ms | 11 (every title) | under 1 ms |

- **The load takes about 12 to 20 ms.** The rest of the time is the debounce.
- **0 ms loads every title the cursor passes.** The sweep of 10 loaded 11 titles, so 10 extra requests to core. I counted titles the pane switched to (sampled every 3 ms), not requests in core's log, because core does not log them.
- **The smallest delay that still skips a pass-over is the key repeat gap.** At 40 ms gaps, 50 ms already loads only the first and last title. A slower sweep (gaps over 50 ms) would load every title at 50 ms. I did not test other gaps, and I did not change the default.

## Gates

`gate.sh` exits 1 on both trees.

- **Before** (`uib-g`, 2 failed): `library-scroll-2000w` and `5000w` `blankSamples` (one rep in five had blank samples), plus 7 "close" lines on cold start rows and covers.
- **After** (`uia-g` at `073acfd`, 8 failed): no `blankSamples` failure. The 8 are "close" lines that stayed over their bound after the rerun: cold start `rows` and `covers` at 2000 and 5000 titles, `updates-2000w` (127.6 ms against 127) and `paged-ltr-2000` core RSS (492 MB against 465 MB).
- **Final tip** (`uie-g` at `7ec303a`, exit 1, 7 failed): no `GATE FAILED` line. The 7 are "close" lines that stayed over after the rerun: cold start `rows` at 2000 titles (621 ms against 560), `rows` and `covers` at 5000 titles (956 ms against 800, 1208 ms against 1150), and `paged-ltr-2000` core RSS (493 MB against 465 MB). `updates-2000w` is clean now. `coldstart-2000w.covers` is clean. The gate on `323409f` (`uic-g2`) printed the same 7 lines.
- **Read this carefully.** The two runs do not fail the same way. The baseline's hard failure did not repeat on the branch. The branch adds two close lines that the baseline did not print. The gate measured `073acfd`. The last commit (`f08dd82`) adds one call in `closeOverlays`, off the start-up path, and I did not rerun the gate for it.

## Window tests

`ui-check.js` drives the real window and checks 41 things per width (26 below 700 px). It passes at 1440, 1000, 999, 820, 700, 699 and 560 px on `f08dd82`. It covers: the mode at each width, Ctrl+Right and Ctrl+Left, `j`/`k` in the pane, Enter and Esc (full page and reader) with the pane's cursor kept, `i`, `p` (toggle asserted), splitter drag (440 to 640 px), right click, Shift+F10, Esc on the menu, the Select row, Ctrl+click, Shift+click, Esc on the selection, hover Continue, `F` docked and as a popup, and the old keys `v`, `A`, `I`, `/`, `L`, `h`, `l`, Enter. `npm test`: 1090 pass. `lint:qml`: 136 warnings before and after. Rerun on `7ec303a`: the 41 checks pass at 1440, 1000, 999, 820 and 700 px, the 26 pass at 699 and 560 px, `npm test` passes 1090, and `lint:qml` prints 136 warnings.

The check does not test Space (continue). In the bench fixture Space opens no reader on either tree (`ui-space.js`, run on both), so there is no change to show.

## Screenshots

`screenshots/`: `base-<w>-library.png` and `base-<w>-detail.png` against `after-<w>-library.png` and `after-<w>-detail.png` at 1440, 1100, 820 and 560 px. The `after-<w>-menu-cover`, `selection-bar`, `filter-docked` (1000 and 1440), `filter-drawer` (820), `filter-none` (560), `pane-focus` and `drawer` shots come from the window check. The look is unchanged: same colors, fonts, spacing, cover size and badges. At 820 px the grid is 4 columns in both trees.

## Grok's review

Grok ran headless with narrow read-only git permissions (a flag that skips all permission prompts was refused earlier, and I did not retry it). It reviewed `2a34333..073acfd`. The raw output was lost in a power cut, so this is my record of it.

| Finding | Decision |
|---|---|
| `Ctrl+Right` on the Library focuses the pane instead of moving right. | Kept. You asked for this binding. `Right` and `l` still move. With the pane off or too narrow, Ctrl+Right moves right as before. |
| `Ctrl+Left` on the full page is a no-op that Main now captures. | Kept. It does nothing and it was unbound. |
| The full page also gets the chapter right-click menu and Shift+F10. | Kept. The pane and the full page share the chapter rows. A menu on both is what "every action one right-click away" asks for. |
| `closeOverlays` left the context menu open. | Fixed in `f08dd82`. |
| Full-page panels clamp to the view width. | Kept. No change at the widths shot, and it helps the narrow pane. |
| Toolbar repeats `/` and `F` from the hint bar. | Kept. You asked for a toolbar. It is a taste call. |
| `i pane` added to the hint. | Kept. It teaches the one new key. |
| The pane repeats "In library", "a remove from library", "Default" from the full page. | Open. This is existing text from the shared view. A quieter pane would drop it. Taste call. |
| With pane focus the hint is the full manga hint and it wraps. | Open. Each pane key stays discoverable. Taste call. |
| Tabs shrink under a tight toolbar or a selection (`All` only at 1000 px). | Open. Only while a selection shows or the drawer is open. Tabs stay clickable. |
| The 820 drawer shot did not show the drawer. | Fixed. The check now asserts the toggle, and the shot shows the drawer. |
| Five sentences in `baseline.md` claimed more than was measured. | Fixed in `baseline.md`. |
| The Resume button is a filled block. | Rejected. It is the full page's own Resume control, shared code. |

## What I could not do

- `agy` could not map the code. Headless it was denied the shell permission it needed, and I did not retry with a flag that skips permissions. I mapped the code myself.
- The power cut cleared `/tmp`, including `/tmp/miharchy-ui/` (the three mock-ups, `claude.html` and `claude.md`) and my scratch files. Commits, worktrees and all benchmark results were kept. The noise runs that the cut interrupted were rerun under new labels, and `uia-n4s` replaces the cut scroll run.
- The VRAM peak is fixed (see Follow-up), but I did not find why that bound `width` costs VRAM. The first-frame cost comes from the later commits and the Core RSS move has no found cause.
- The bench lock hangs a gate when no headless sway runs. `bench.sh` starts sway inside the locked section, sway keeps the lock's file descriptor, and the next scenario waits on it forever. I started sway with `bench.sh sway` before the gate. I did not change the script.
- I did not test touch input, a Space-continue on real chapters, or a library under 50 titles.

## Taste calls for you

1. **Does the pane follow hover?** Follow-hover saves 4 clicks per 4 titles and costs one wrong pane per wheel scroll with a still pointer. Cursor only costs the clicks and no wrong panes. Both cost the same code. I left it off.
2. **Does the full page eventually go?** I kept it. The pane covers reading the list, and the full page stays one Enter away. I did not compare which panels each view holds.
3. **Quieter pane and hints.** The repeated status lines in the pane, the long hint with pane focus, and the toolbar keys the hint bar already shows are the clutter against `grok.html`. Each is one small edit.
4. **Is +10 ms on library open acceptable?** The VRAM peak is fixed. The +10 ms is not the pane's (see Follow-up). Removing it means ablating the menu, selection bar and toolbar commits.
5. **Is a 150 ms debounce right?** 50 ms gives the same sweep result at a held key's rate and shows a title in about 65 ms.
