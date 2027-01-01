# Miharchy window redesign: build spec

The base is concept A (`a/`). The resume banner comes from concept C. The key-hint bar comes from concept B. Where this spec and a mockup differ, this spec wins.

All sizes are px at a base font size of 12. `theme.px(n)` scales them: `Math.round(n * fontSize / 12)`. The Omarchy text size setting therefore still scales the whole window.

```
┌────────┬──────────────────────────────────┬───────────┐
│ rail   │ toolbar, or the selection bar     │ pane      │
│ 222/64 ├──────────────────────────────────┤ (Library, │
│        │ view                              │ Updates,  │
│        │                                   │ History)  │
│ status ├──────────────────────────────────┴───────────┤
│        │ hint bar                                      │
└────────┴───────────────────────────────────────────────┘
```

## 1. Design tokens

### Colors

| Role | Property | Brand | From the Omarchy theme |
|---|---|---|---|
| bg.canvas | `canvas` | `#111216` | `background` |
| bg.rail | `rail` | `#0C0D11` | `Qt.darker(background, 1.18)` |
| bg.surface | `surface` | `#171920` | `background` + 4% `foreground` |
| bg.elevated | `elevated` | `#20232C` | `menu.background`, else + 8% `foreground` |
| bg.active | `activeFill` | `#292D38` | `background` + 12% `foreground` |
| bg.scrim | `scrim` | `#0C0D11` at 72% | `menu.scrim` |
| border.subtle | `borderSubtle` | `#F4F4F6` at 8% | `foreground` at 8% |
| border.strong | `borderStrong` | `#F4F4F6` at 18% | `menu.border`, else `foreground` at 18% |
| text.primary | `textPrimary` | `#F4F4F6` | `foreground` |
| text.secondary | `textSecondary` | `#A4A8B6` | `foreground` + 35% `background` |
| text.muted | `textMuted` | `#868B9E` | `muted`, lifted to 4.5:1 on `elevated` |
| accent.primary | `accent` | `#E53935` | `accent` |
| accent.fill | `accentFill` | `#D32F2F` | `accent` |
| accent.fillHover | `accentFillHover` | `#DA3532` | `Qt.lighter(accent, 1.12)` |
| accent.fillPressed | `accentFillPressed` | `#B32626` | `Qt.darker(accent, 1.15)` |
| accent.wash | `accentWash` | `#E53935` at 16% | `accent` at 16% |
| accent.text | `accentText` | `#FF6B66` | `accent`, lifted to 4.5:1 on `elevated` |
| accent.on | `accentOn` | `#FFFFFF` | black or white, whichever has more contrast on `accent` |
| semantic.download | `download` | `#2FB380` | `color2`, else brand |
| semantic.bookmark | `bookmark` | `#F0B44C` | `color3`, else brand |
| semantic.urgent | `urgent` | `#FF6B66` | `red` / `color1`, lifted to 4.5:1 on `elevated` |

What this settles that A left open (contrast ratios are computed):

| Problem in A | Decision |
|---|---|
| White text on `#E53935` is 4.23:1. | White text sits on `accentFill` `#D32F2F` (4.98:1). `#E53935` stays for rings, bars, dots and the logo. |
| `#E53935` as text is 4.15:1 on surface and 3.71:1 on elevated. | Red text uses `accentText` `#FF6B66` (6.31 and 5.64). |
| Muted `#6E7385` is 3.97:1 on canvas and 3.33:1 on elevated. | Muted is `#868B9E` (5.53 and 4.63). Text on `activeFill` uses `textSecondary` or brighter. |
| Primary and destructive actions are both red. | Primary is a filled button. Destructive is an outline button with an icon and a verb, never filled. |
| Download badges have white text on green. | Badge text on `download` and `bookmark` is `#0C0D11` (7.29:1 on green). |

### Type

| Role | Size / line | Weight | Use |
|---|---|---|---|
| hero | 28 / 34 | 700 | Manga page title |
| heading | 20 / 26 | 600 | View and pane titles |
| section | 15 / 22 | 600 | Group headings, dialogs |
| body | 13 / 20 | 400 | Rows, descriptions, menus |
| card | 13 / 17 | 500 | Cover titles |
| meta | 12 / 16 | 500 | Dates, chips, badges |
| micro | 11 / 14 | 600 | Keycaps, group labels |

- **Font:** Inter, on every OS. The window ships it in `window/fonts/`: Regular 400, Medium 500, SemiBold 600 and Bold 700, plus the SIL Open Font License file.
- `Theme.qml` loads the four files with `FontLoader`, which is plain Qt Quick. `theme.fontFamily` is the loaded family.
- Keycaps and the notes editor use Inter too. A system `monospace` differs on each OS.
- Both themes use the same fonts. The Omarchy option changes colors only. The Omarchy text size applies in both.
- Capital group labels use `font.capitalization`, so the text itself stays as tests find it.

### Space, shape, elevation, motion

| Token | Value |
|---|---|
| Space | 4, 8, 12, 16, 20, 24, 32 |
| Page padding | 24; 16 when the content is under 1000 wide |
| Radius | 6 chips, inputs, keycaps; 8 covers, rows, buttons; 12 panels, menus, hero cover; pill for badges and segments |
| Control heights | 32 selection bar; 34 toolbar; 36 menu row; 40 rail item and primary button |
| Elevation 0 | canvas |
| Elevation 1 | `surface` + 1 px `borderSubtle`. No shadow. |
| Elevation 2 | `elevated` + 1 px `borderStrong` + one shadow (0 16 40, black 62%). Only menus, dialogs, panels, palette. |
| Motion | 110 ms hover and press; 160 ms banner, tooltip, menu; 220 ms panel and backdrop. `OutCubic`. |
| No motion on | cursor moves, scrolling, view changes, theme changes |

A's card shadows and hover lift are dropped. They cost a layer or an animation per cover.

## 2. Theme architecture

### Rules

1. `Theme.qml` owns every color. A view names a role, never a hex value or `Qt.lighter(...)` of its own.
2. `Theme.js` builds the roles in one pure function: `roles(source) -> { canvas, rail, ... }`. `source` is the brand table, or the parsed Omarchy palette and shell values.
3. `parseColors` keeps its exact result, because `theme.test.js` pins it. A new `parseAnsi` reads `color2` and `color3`.
4. A pure `lift(color, on, ratio)` moves a color toward `foreground` until it reaches the ratio.
5. The old names stay as aliases until stage 11.

| Old name | Alias of |
|---|---|
| `background`, `foreground`, `muted` | `canvas`, `textPrimary`, `textMuted` |
| `panel`, `panelBorder` | `elevated`, `borderStrong` |
| `selected`, `selectedText` | `activeFill`, `textPrimary` |
| `fontSmall`, `fontHeading`, `fontDisplay` | unchanged |

During stage 1 the aliases keep today's exact formulas. Stage 2 points them at the roles.

`MangaDetail` reads `theme.palette.background` for the cover accent. `palette` must therefore hold the palette in use, brand or Omarchy. The "Cover accent" setting (`coverAccent`) still replaces the accent on the manga page only.

### The setting

| Item | Value |
|---|---|
| Row | `{ key: "followOmarchyTheme", label: "Follow the Omarchy theme", type: "bool", default: false, store: "meta" }` in `Settings.js`, section General |
| Storage | core's global meta, `miharchy.followOmarchyTheme` |
| Wiring | `Main.qml` sets `theme.followOmarchy` from `settingsState.values` |
| Switch | All roles change in one frame. No restart. |
| Off | The theme's `colors.toml` and `shell.toml` are not read. The user's `shell.toml` is still read for the text size. |
| On, but no Omarchy theme file | The brand table applies. |
| At start | The window opens in brand colors. It switches when the settings reply arrives. A short flash is accepted. No local file and no delayed first frame. |

### Quickshell

No file gets a new Quickshell import. New components import only `QtQuick`, `QtQuick.Shapes` and `QtQuick.Effects`.

| File the redesign touches | Quickshell use today | In this work |
|---|---|---|
| `Main.qml` | `FloatingWindow`, `Scope`, `IpcHandler`, `IdleInhibitor`, `FileView`, `Process` | Unchanged |
| `Theme.qml` | `env`, four `FileView`s | Same imports. Only `path` becomes conditional. |
| `ServerImage.qml` | `FileView` | Unchanged. All covers still go through it. |
| `MangaDetail`, `ReaderView`, `TrackPanel` | `Process`, `execDetached` with `xdg-open` and `wl-copy` | Unchanged |
| `BrowseView`, `SettingsView`, `SetupView`, `DownloadsView`, `RestoreView`, `ReadingCard` | `Process`, `env`, `execDetached` | Unchanged |

## 3. Shared components

New QML and JS files stay flat in `window/`. `lint:qml`, `qml.test.js` and the restart fingerprint only see `window/*.qml`.

### States

| State | Look | Source |
|---|---|---|
| Rest | role fill | |
| Hover | one fill step lighter, or `borderStrong` on a cover | pointer |
| Pressed | `activeFill`, or `accentFillPressed` | pointer |
| Selected | `accentWash` + a check mark or a filled segment | data |
| Cursor (keyboard focus) | 2 px `accent` ring, 2 px outside the item | the view's `cursor` |
| Disabled | 40% opacity, no hover, no pointer hand; the tooltip gives the reason | data |

- Hover never uses red and never moves the cursor. The context menu keeps its exception: hover moves its cursor.
- The four flags are independent. One item can be hovered, selected and at the cursor at once.
- The cursor ring always shows. A hides it in mouse mode, but the pane and every command act on the cursor.
- When the pane has the keys, the grid's ring drops to `borderStrong`. The pane's row shows the red ring.
- Buttons never take `activeFocus`. `Tab` already means "next category". Text fields show focus with a 2 px `accent` border.

### Clicks

A control never has its own code path. It uses one of the two paths that exist today:

1. **The command has a key in the current scope:** the control sends that key through `root.handleKey`, as the hint bar does. A new pure `Commands.press(id, scope)` builds the event from the live key, so `keys.json` still applies. It returns an event only when `dispatch` gives the same id back in that scope. (`r` in History is `history.reload`, not `library.reload`.)
2. **`press` returns nothing:** the control calls a new `root.runFromPointer(id)`. It does nothing while a field edits, Setup asks y/n, or the palette is open. During an armed manga remove it only cancels the remove. Else it does the same clean-up as `handleKey` (`libraryView.keyed`, the pane notes, the armed flags), then `run(id)`.

`handleKey` itself must not change, not even to call the new function. `keyrepeat.test.js` runs its source text.

A click on a row moves the cursor. A double click on a row still sends Enter. A click on a switch, choice, stepper or button inside a row acts at once. One click also runs a palette row. Today these need a double click.

### List

| File | What it is | Notes |
|---|---|---|
| `Icon.qml` | One `Shape` path by name | Paths live in `Icons.js`. No image files, no icon font. |
| `Button.qml` | Primary, secondary, danger | Optional icon and keycap. Shows `text`, so tests can find it. |
| `IconButton.qml` | 34 x 34 icon | Tooltip after 420 ms: label + keycap from `Menus.keyOf(id)`. `Main.qml` passes the overlay item that holds it, so no view clips it. |
| `Chip.qml` | Category, filter, toggle, segment | On: `textPrimary` fill with `canvas` text (category), or `accentWash` (filter). Optional count. |
| `Switch.qml` | On / off | Settings, rail modes |
| `Field.qml` | Text field frame, icon, clear button | Wraps each view's own `TextInput`. Key handling stays in the view. |
| `NavRail.qml` | The rail | See below |
| `Cover.qml` (changed) | Cover, badges, check | See below |
| `ResumeBanner.qml` | The red banner | See below |
| `Panel.qml` | Frame for the side panel, menus and dialogs | Header, close button, elevation 2. It blocks clicks beneath, as today. |
| `HintBar.qml` (changed) | The key-hint bar | See below |

**Nav rail.** Labeled at 222 px when the window is 1280 px or wider. Icons only, 64 px, below that. A uses 1180, but then a window of 1200 to 1221 px would lose its docked pane.

| Group | Items |
|---|---|
| Top | Logo (the two paths in `ReadingCard.qml`), Library, Updates, History, Browse |
| Library tools | Downloads with the queue count; Sync with a dot for `syncView.sync.state`: running, held or failed |
| Modes | Downloaded only, Incognito, as switches. In the icon rail, a mode that is on has `accentWash`. |
| Foot | Commands, Settings, "New version" when `root.code.changed`, connection dot + state |

The active item has `accentWash` and a 3 px `accent` bar on its left. The rail is never in the keyboard cursor's path. Keys 1 to 5 stay. A rail click does nothing while a text field is open, which protects unsaved text.

**Cover.** Radius 8. Unread pill top left, download pill beside it, language or "local" after that. The checkbox and "…" show top right on hover. The checkbox stays while the manga is selected. In the grids, rounded corners come from a canvas-colored `Rectangle` border over the image, not a mask (see risk 4). That works only on flat canvas, so the selected wash is drawn over the cover, not behind it. The manga page and the pane have one cover each on another background. Those two may use a real mask.

**Resume banner.** The angled band from C, over the cover's lower edge.

| Property | Value |
|---|---|
| Size | 38 high, 12 above the cover's bottom edge, starts at the left edge, runs 8 past the right edge (inside the 12 px grid gap) |
| Shape | A `Rectangle` + one `Shape` triangle, 16 wide, at the right end. The cut runs from top right to bottom left, like the logo's slash. |
| Colors | `accentFill`, `accentFillHover`, `accentFillPressed`, `accentOn` |
| Where | On the cursor's cover, and on the hovered cover. Two instances for the whole grid, both children of `grid.contentItem`. |
| Not shown | No unread chapter, no server, list display, menu open, or a selection exists |
| Text | "Resume chapter N" when `paneDetail` holds that manga. Else "Resume", with no extra request to core. If the text does not fit: "Resume ch. N", then the icon alone. |
| Click | Cursor to that manga, then `continueReading`, as today's "Continue" |
| Tooltip | "Read the next unread chapter" + Space |
| Double click | Hover shows the banner before any press, so it never appears under a second click. It also ignores a press within the double-click interval of a cursor move. |

The banner replaces today's "Continue" overlay.

**Hint bar.** It fills the bottom of the content area, 32 px or taller, on `rail` color.

| Topic | Rule |
|---|---|
| Text | Still `overlay.hint` through `Commands.hintText` and `Commands.hintParts`. `overlays.test.js` pins those strings. |
| Look | Each part is a keycap + a label. A part that takes a click gets a hover fill. |
| Notes and errors | They have no key. They show first, in `textPrimary`. |
| Too long | At most two lines. The rest folds behind a "More" chip, which expands the bar. Every folded action has another surface (section 4). |
| Overlays | Overlays with their own hint line (reader, sync, restore, statistics, reading card, downloads) keep it and use the same component. |

The connection state and the modes move from today's status line to the rail.

## 4. Mouse parity

"Yes" means that a click, wheel or right click runs the command today, or does exactly what it does. A cursor key counts as "yes" when a click on the item moves the cursor there. "Partial" means that the surface is missing in one place. "Hint bar" is a surface today, but after the redesign no command depends on it alone.

| | Actions | Yes | Partial | None |
|---|---|---|---|---|
| Commands in `Commands.js` | 384 | 367 | 3 | 14 |
| Keys handled outside the table | 39 | 35 | 0 | 4 |
| **Total** | **423** | **402** | **3** | **18** |

Of the 18, 17 get a surface. The last one is Shift+Enter in the notes editor, which is typing.

The cover and chapter menus keep their exact rows, because `menus.test.js` pins them. New menus are new tables in `Menus.js`: downloads row, reader "…", manga page "…", Library overflow.

**Everywhere**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `view.library` (1), `view.updates` (2), `view.history` (3), `view.browse` (4), `view.settings` (5) | yes | tab row | Rail item |
| `view.setup` (no key), `view.check` (!), `view.upcoming` (c), `restore.open` (no key), `backup.create` (no key), `migrate.batch` (M), `sync.undo` (no key), `sync.health` (no key), `nextChapters.upNext` (no key), `readingCard.open` (c), `stats.open` (s) | yes | palette | Palette, plus: Settings buttons (setup, check, restore, backup, undo, health); Updates button (upcoming); Browse button (migrate a source); History buttons (card, statistics) |
| `downloads.open` (D), `sync.now` (s) | yes | palette, hint bar | Rail item |
| `mode.incognito` (no key), `mode.downloadedOnly` (no key) | yes | palette, Settings row | Rail toggle, Settings row |
| `library.random` (z), `library.reload` (r), `window.quit` (q Esc), `window.restart` (Q), `window.fullscreen` (f) | yes | palette, hint bar; Random in toolbar | Toolbar icon buttons (random, reload); palette (window commands); "New version" chip in the rail foot (restart) |
| `palette.open` (:) | yes | hint bar | Rail item "Commands" |
| `menu.up` (k Up), `menu.down` (j Down), `menu.run` (Enter Space), `menu.close` (Esc) | yes | hover, click, click outside | Same |
| `trackAsk.yes` (y), `trackAsk.no` (n Esc) | yes | hint bar | Yes and No buttons in the snackbar |

**Library**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `library.left` (h Left), `library.right` (l Right), `library.up` (k Up), `library.down` (j Down), `library.open` (Enter) | yes | click, double click | Same |
| `library.select` (v), `library.rangeSelect` (V) | yes | Ctrl+click, Shift+click, menu | Same, plus the checkbox on a hovered cover |
| `library.continue` (Space) | yes | hover "Continue", menu | Resume banner, menu |
| `library.nextCategory` (Tab), `library.previousCategory` (Backtab) | yes | category tabs | Category chips |
| `library.search` (/), `library.clearSearch` (Esc), `library.options` (F), `library.optionsClose` (Esc Backspace F) | yes | toolbar, hint bar | Search field with a clear button; Filter button (toggles) |
| `library.optionsUp` (k Up), `library.optionsDown` (j Down), `library.optionsChoose` (Enter Space) | yes | click, double click | One click on the control changes it |
| `library.optionsMore` (l Right) | yes | double click on the Columns row (it wraps) | "+" of the Columns stepper |
| `library.optionsLess` (h Left) | yes | "−" of the Columns stepper | "−" of the Columns stepper |
| `library.selectAll` (A), `library.invert` (I), `library.markRead` (R), `library.markUnread` (U), `library.download` (d), `library.deleteDownloads` (X), `library.setCategories` (C), `library.migrate` (M), `library.remove` (x) | yes | selection bar or hint bar, menu for most | Selection bar button, menu |
| `library.disarm` (Esc), `library.removeWithDownloads` (d) | yes | hint bar | Confirm strip buttons: Remove, Remove and delete downloads, Keep |
| `library.pickUp` (k Up), `library.pickDown` (j Down), `library.pickToggle` (Space Enter), `library.pickClose` (Esc Backspace C) | yes | click, double click, hint bar | Checkbox rows, close button |
| `library.categories` (c), `library.update` (u), `library.group` (g), `library.showHidden` (H), `library.display` (L), `feed.open` (e) | yes | hint bar | Toolbar: display button; overflow menu for the rest |
| `library.menu` (Shift+F10 Menu) | yes | right click | Right click, "…" on a hovered cover |
| `library.paneFocus` (Ctrl+Right), `library.paneToggle` (i), `library.paneDrawer` (p) | yes | click in the pane; hint bar | Click in the pane; pane button in the toolbar |
| `nextChapters.up` (k Up), `nextChapters.down` (j Down), `nextChapters.choose` (Enter Space), `nextChapters.close` (Esc Backspace d) | yes | click, double click, hint bar | One click on a row, close button |

**Manga page and pane**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `manga.resume` (Space) | **partial** | pane button only; plain text on the full page | Primary button on both |
| `manga.back` (Esc Backspace), `manga.paneBack` (Ctrl+Left) | yes | hint bar, click in the grid | Back button (page), close button (pane), click in the grid |
| `manga.up` (k Up), `manga.down` (j Down), `manga.read` (Enter) | yes | click, double click | Same |
| `manga.menu` (Shift+F10 Menu) | yes | right click | Right click, "…" on a hovered row |
| `manga.library` (a), `manga.disarm` (Esc Backspace), `manga.removeWithDownloads` (d) | yes | hint bar, menu | In library button, confirm strip buttons |
| `manga.categories` (c), `manga.track` (t), `manga.downloads` (U), `manga.notes` (n) | yes | hint bar | Labeled buttons under the title |
| `manga.refresh` (r), `manga.openWeb` (o), `manga.copyLink` (y) | yes | hint bar | Icon buttons, top right |
| `manga.migrate` (M), `manga.related` (s), `manga.searchTitle` (/), `manga.interval` (i), `manga.copyTitle` (Y), `manga.setCover` (e), `manga.resetCover` (E), `manga.saveCover` (S), `manga.copyCover` (C) | yes | hint bar | "…" menu, top right; the interval label also opens its field |
| `manga.options` (F) | yes | hint bar | Filter & sort button |
| `manga.select` (v), `manga.selectAll` (A), `manga.invert` (I), `manga.selectEnd` (Esc v) | yes | hint bar | Select button, checkbox per row, selection bar |
| `manga.markRead` (R), `manga.markUnread` (u), `manga.markPrevious` (P), `manga.bookmark` (b), `manga.download` (d), `manga.deleteDownload` (x) | yes | hint bar, menu for most | Selection bar, menu, row icons (bookmark, download) |
| `manga.categoriesClose` (Esc Backspace c), `manga.categoryUp` (k Up), `manga.categoryDown` (j Down), `manga.categoryToggle` (Space Enter), `manga.optionsClose` (Esc Backspace F), `manga.optionsUp` (k Up), `manga.optionsDown` (j Down), `manga.optionsChoose` (Enter Space), `manga.downloadsClose` (Esc Backspace U), `manga.downloadsUp` (k Up), `manga.downloadsDown` (j Down), `manga.downloadsChoose` (Enter Space) | yes | click, double click, hint bar | One click on a row, close button |
| `manga.relatedClose` (Esc Backspace s), `manga.relatedLeft` (h Left), `manga.relatedRight` (l Right), `manga.relatedOpen` (Enter) | yes | click, double click, hint bar | Same, plus a close button |
| `manga.duplicatesClose` (Esc Backspace), `manga.duplicatesUp` (k Up), `manga.duplicatesDown` (j Down), `manga.duplicateOpen` (Enter), `manga.duplicateMigrate` (M), `manga.addAnyway` (a) | yes | click, double click, hint bar | Dialog buttons: Open, Migrate to this, Add anyway, Cancel |

**Tracking panel**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `track.up` (k Up), `track.down` (j Down) | yes | click | Same |
| `track.search` (Enter), `track.status` (s), `track.chapters` (c), `track.score` (S), `track.start` (d), `track.finish` (D), `track.private` (p) | yes | double click or hint bar | Click on the field in the tracker card |
| `track.openWeb` (o), `track.copyLink` (y), `track.unbind` (x) | yes | hint bar | Icon buttons on the tracker card |
| `track.choose` (Enter), `track.back` (Esc Backspace), `track.close` (Esc Backspace t) | yes | double click, hint bar | Row click, back button, close button |

**Browse**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `browse.tab` (Tab), `browse.back` (Esc Backspace) | yes | hint bar | Sources / Extensions / Feed segment; back button |
| `sources.up` (k Up), `sources.down` (j Down), `sources.open` (Enter), `sources.refresh` (r), `sources.pin` (p), `sources.languages` (l) | yes | click, double click, hint bar | Row click, double click; refresh and language buttons; pin icon on the row |
| `sources.languagesClose` (Esc Backspace l), `sources.languagesUp` (k Up), `sources.languagesDown` (j Down), `sources.languagesChoose` (Enter Space) | yes | click, double click, hint bar | Toggle rows, close button |
| `source.left` (h), `source.right` (l), `source.up` (k Up), `source.down` (j Down), `source.open` (Enter) | yes | click, double click | Same |
| `source.popular` (p), `source.latest` (n), `source.search` (/), `source.filters` (F) | yes | text buttons | Segment, search field, Filters button |
| `source.save` (s), `source.saved` (b), `source.settings` (S), `source.webview` (W), `source.retry` (r), `feed.add` (a) | yes | hint bar | Icon buttons in the source header; Try again in the notice |
| `source.savedUp` (k Up), `source.savedDown` (j Down), `source.savedRun` (Enter), `source.savedDelete` (x), `source.savedClose` (Esc Backspace b), `source.savedYes` (y), `source.savedNo` (n Esc Backspace), `feed.addSaved` (a) | yes | click, double click, hint bar | Row click, row icons (add to feed, delete), Yes and No buttons |
| `panel.up` (k Up), `panel.down` (j Down), `panel.choose` (Enter Space), `panel.apply` (a), `panel.reset` (x), `panel.closeFilters` (Esc Backspace F), `panel.closeSettings` (Esc Backspace S) | yes | click, double click, hint bar | One click on the control; Apply, Reset and close buttons |
| `global.search` (/), `global.pinnedOnly` (p), `global.onlyResults` (F), `global.retry` (r) | yes | hint bar | Search field, two filter chips, Try again |
| `global.left` (h), `global.right` (l), `global.up` (k Up), `global.down` (j Down), `global.open` (Enter), `feed.left` (h), `feed.right` (l), `feed.up` (k Up), `feed.down` (j Down), `feed.manga` (Enter) | yes | click, double click | Same |
| `feed.reload` (r), `feed.remove` (x), `feed.removeYes` (y), `feed.removeNo` (n Esc Backspace) | yes | hint bar | Reload button, remove icon on the row, Yes and No buttons |
| `extensions.refresh` (r), `extensions.up` (k Up), `extensions.down` (j Down), `extensions.activate` (Enter), `extensions.update` (u), `extensions.updateAll` (U), `extensions.remove` (x), `extensions.addRepo` (a), `extensions.filter` (/), `extensions.languages` (l) | yes | click, double click, hint bar | Install or Update button on the row; toolbar buttons for the rest |
| `extension.back` (Esc Backspace), `extension.up` (k Up), `extension.down` (j Down), `extension.settings` (Enter S), `extension.update` (u), `extension.uninstall` (x) | yes | click, double click, hint bar | Back button, settings icon per source, Update and Uninstall buttons |

**Updates, Upcoming, History**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `updates.up` (k Up), `updates.down` (j Down), `updates.open` (Enter) | yes | click, double click | Same |
| `updates.menu` (Shift+F10 Menu), `history.menu` (Shift+F10 Menu) | yes | right click | Right click, "…" on a hovered row |
| `updates.read` (o), `updates.select` (Space), `updates.selectAll` (A), `updates.invert` (I), `updates.markRead` (R), `updates.markUnread` (U), `updates.bookmark` (b), `updates.download` (d), `updates.deleteDownload` (x), `updates.clearSelection` (Esc) | yes | hint bar, menu for most | Play icon and checkbox on the row, selection bar, menu |
| `updates.check` (u), `updates.stop` (C), `updates.filter` (F), `updates.filterUp` (k Up), `updates.filterDown` (j Down), `updates.filterChoose` (Enter Space), `updates.filterClose` (Esc Backspace F) | yes | hint bar, click, double click | Toolbar buttons Check / Stop and Filter; one click in the panel |
| `updates.paneFocus` (Ctrl+Right), `updates.paneToggle` (i), `updates.paneDrawer` (p), `history.paneFocus` (Ctrl+Right), `history.paneToggle` (i), `history.paneDrawer` (p) | yes | click in the pane, hint bar | Click in the pane; pane button in the toolbar |
| `upcoming.up` (k Up), `upcoming.down` (j Down), `upcoming.open` (Enter), `upcoming.back` (Esc Backspace) | yes | click, double click, hint bar | Same, plus a back button |
| `history.up` (k Up), `history.down` (j Down), `history.open` (Enter), `history.resume` (Space), `history.remove` (x) | yes | click, double click, menu | Same, plus play and remove icons on the row |
| `history.clear` (X), `history.search` (/), `history.clearSearch` (Esc), `history.reload` (r) | yes | hint bar | Toolbar: search field, Clear history, reload |

**Downloads**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `downloads.up` (k Up), `downloads.down` (j Down) | yes | click | Same |
| `downloads.moveUp` (K), `downloads.moveDown` (J) | yes | Up and down icons on the row | Up and down icons on the row |
| `downloads.mangaTop` (T), `downloads.mangaBottom` (B) | yes | Row "…" menu | Row "…" menu |
| `downloads.top` (t), `downloads.bottom` (b), `downloads.startNow` (s), `downloads.dequeue` (x), `downloads.dequeueManga` (C) | yes | hint bar | Remove icon on the row, row "…" menu |
| `downloads.toggle` (Space), `downloads.sortNumber` (n), `downloads.sortDate` (u), `downloads.retry` (r), `downloads.clear` (X), `downloads.close` (Esc D) | yes | hint bar | Header: Start / Pause, Sort menu, Retry failed, Cancel all, close |

**Categories**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `categories.up` (k Up), `categories.down` (j Down), `categories.add` (a), `categories.rename` (Enter), `categories.remove` (x) | yes | click, double click, hint bar | Add button; rename and delete icons on the row |
| `categories.moveUp` (K), `categories.moveDown` (J) | yes | Up and down icons on the row | Up and down icons on the row |
| `categories.autoDownload` (d), `categories.update` (u), `categories.keepDownloads` (p), `categories.hide` (h), `categories.back` (Esc Backspace) | yes | hint bar | Four toggle chips on the row; back button |

**Settings, Setup, Library check**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `settings.up` (k Up), `settings.down` (j Down), `settings.activate` (Enter Space) | yes | click, double click, hint bar | One click on the switch, choice or button |
| `setup.up` (k Up), `setup.down` (j Down), `setup.activate` (Enter Space) | yes | click, double click, hint bar | Run button on the step |
| `check.up` (k Up), `check.down` (j Down), `check.select` (Space), `check.dismiss` (x), `check.dismissed` (X), `check.activate` (Enter), `check.migrate` (M) | yes | click, double click, hint bar | Checkbox and action button on the row; Dismissed chip; Migrate button |
| `check.mergeUp` (k Up), `check.mergeDown` (j Down), `check.mergeKeep` (Enter), `check.mergeClose` (Esc Backspace) | yes | click, double click, hint bar | Row click, Keep this one, Cancel |

**Migrate, Restore, Sync, Statistics, Reading card**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `migrate.up` (k Up), `migrate.down` (j Down), `migrate.open` (Enter), `migrate.back` (Esc Backspace) | yes | click, double click, hint bar | Same, plus Continue / Migrate and Back buttons |
| `migrate.left` (h Left), `migrate.right` (l Right) | **partial** | click on a cover in the search step; none in the match step | Same; previous and next arrows on the match row |
| `migrate.search` (/), `migrate.retry` (r), `migrate.copy` (c), `migrate.downloads` (d), `migrate.tracks` (t) | yes | hint bar | Search field, Try again, Copy button, two checkboxes |
| `restore.confirm` (Enter), `restore.close` (Esc q) | yes | hint bar | Restore and Cancel buttons |
| `sync.apply` (y), `sync.close` (Esc q Enter) | yes | hint bar | Apply and Keep / Close buttons |
| `stats.reload` (r), `stats.close` (Esc Backspace q s), `readingCard.save` (S), `readingCard.copy` (Y), `readingCard.covers` (h), `readingCard.close` (Esc Backspace q c) | yes | hint bar | Buttons in the overlay's header |

**Reader**

| Actions and keys | Today | Surface today | Surface after |
|---|---|---|---|
| `reader.left` (h Left), `reader.right` (l Right), `reader.next` (Space), `reader.pageDown` (PageDown), `reader.pageUp` (PageUp), `reader.halfDown` (d), `reader.halfUp` (u) | yes | tap zones | Same |
| `reader.up` (k Up), `reader.down` (j Down) | yes | wheel | Same |
| `reader.first` (Home), `reader.last` (End) | yes | scrubber ends | Same |
| `reader.goto` (g), `reader.mode` (m), `reader.fit` (z), `reader.zoomIn` (+ =), `reader.zoomOut` (-), `reader.zoomReset` (0), `reader.settings` (s), `reader.chapters` (t), `reader.bookmark` (b), `reader.nextChapter` (]), `reader.previousChapter` ([), `reader.close` (Esc q) | yes | controls | Same places, new style |
| `reader.hud` (i) | yes | tap in the centre zone, pointer at an edge | Same |
| `reader.savePage` (S), `reader.copyPage` (Y), `reader.setAsCover` (e) | yes | right click | Same |
| `reader.catchUpContinue` (c), `reader.catchUpNext` (n) | yes | hint bar | Two buttons on the Catch-up page |
| `reader.settingsClose` (Esc Backspace s q), `reader.settingsUp` (k Up), `reader.settingsDown` (j Down), `reader.settingsPrevTab` (h Left), `reader.settingsNextTab` (l Right), `reader.settingsChoose` (Enter Space), `reader.chaptersClose` (Esc Backspace t q), `reader.chaptersUp` (k Up), `reader.chaptersDown` (j Down), `reader.chaptersChoose` (Enter Space) | yes | click, double click, click outside | One click, click outside |
| `reader.openWeb` (o), `reader.copyLink` (y), `reader.shiftPairs` (x), `reader.autoScroll` (a), `reader.original` (O) | yes | "…" menu in the top bar | "…" menu in the top bar |
| `reader.pause` (p) | yes | Press and hold the auto-scroll chip, shown while auto-scroll runs | Press and hold the auto-scroll chip, shown while auto-scroll runs |
| `reader.retry` (r) | yes | Try again button under the message | Try again button under the message |

**Keys outside the command table**

| Actions | Keys | Today | Surface today | Surface after |
|---|---|---|---|---|
| `nextChapters.commit`, `nextChapters.cancel`, `restore.commit`, `restore.cancel`, `settings.commit`, `settings.cancel`, `library.commit`, `library.cancel`, `history.commit`, `history.cancel`, `login.commit`, `login.cancel`, `track.commit`, `track.cancel`, `manga.commit`, `manga.cancel`, `migrate.commit`, `migrate.cancel`, `extensions.commit`, `extensions.cancel`, `setup.commit`, `setup.cancel`, `categories.commit`, `categories.cancel`, `source.commit`, `source.cancel`, `global.commit`, `global.cancel`, `panel.commit`, `panel.cancel` | Enter / Esc | yes | hint bar | Save and Cancel buttons; a search field has a clear button |
| `reader.commit`, `reader.cancel` | Enter / Esc | yes | Go and Cancel buttons beside the page field | Go and Cancel buttons beside the page field |
| `setup.confirm` | y (n and Esc run `setup.cancel`, listed above) | yes | hint bar | Run and Cancel buttons |
| `palette.run`, `palette.close`, `palette.up`, `palette.down` | Enter / Esc / Up, Ctrl+P / Down, Ctrl+N | yes | double click, click outside, click | One click runs |
| `notes: new line` | Shift+Enter | **none** | none | None: it is typing |
| `login note: copy` | Ctrl+C | yes | Copy icon beside the note | Copy icon beside the note |

Mouse actions with no key stay: drag the splitter, drag the scrubber, Ctrl+wheel zoom, double-click zoom, and click the description to expand it.

## 5. Screens

### Library (mockup: `library.html`)

| Part | Design |
|---|---|
| Toolbar | Category chips with counts (when "Number of items" is on), search field, Filter (with the active count), sort label, random, display, overflow "…", pane button |
| Under 1000 px of content | Search folds to an icon. Chips scroll sideways. |
| Selection | The selection bar replaces the toolbar: count, Read, Unread, Download, Categories, Migrate, Remove, then All, Invert, Clear. Delete downloads is in "…". |
| Armed remove | The bar turns into a confirm strip with three buttons. The two-press key rule stays. |
| Grid | `Library.cellWidth` and `cellHeight` stay, because tests pin them. The gap is 12 px, not A's 18. At the default cover size, 1440x900 shows 5 columns beside the 320 pane, as in the mockup. 1000x700 also shows 5. |
| Under a cover | Title, two lines at most. With a one-line title, "source · chapters" fills the second line. |
| List display | 48 px rows: small cover, title, source, badges, play icon on hover |
| Group headers, `summary`, notices | Same text, `section` and `meta` type |
| Sort and filter panel | `Panel` with checkboxes, radio rows, and a stepper for Columns. Docked over the pane as today. |
| Background | Plain canvas. A's blurred backdrop is on the manga page only. |

The pane is 320 wide by default (`Pane.MIN_WIDTH`), at every window size. The user can drag it wider, and a stored width wins.

`Pane.js` stays as it is, because `pane.test.js` pins its own defaults (440 and 380). `Main.qml` passes `Pane.MIN_WIDTH` when no width is stored. It also passes the content width (window minus rail), not the window width.

| Window | Rail | Content | Pane |
|---|---|---|---|
| 1440x900 | 222 | 1218 | docked, 320 |
| 1280x800 | 222 | 1058 | docked, 320 |
| 1000x700 | 64 | 936 | drawer, closed at start; `p` or the pane button opens it |
| 700 wide | 64 | 636 | none |

### Manga page and pane (mockup: `manga.html`)

| Part | Design |
|---|---|
| Backdrop | The blurred cover, top 420 px, fading into canvas. Full page only. |
| Hero | Cover 212x318 (172x258 under 1000 px of content), status and source chips, release label, title, author, category line |
| Buttons | Resume chapter N, In library / Add, Categories, Tracking, Download, Notes. They wrap. |
| Top right | Refresh, browser, copy link, "…" |
| Text | Genres as plain chips (no click). Description, 6 lines, click to expand. Notes in a `bookmark`-tinted box, still Markdown. |
| Chapters | Header: count, Select, Filter & sort. Rows of 48: checkbox, unread dot, name, scanlator, date, bookmark, download state. Read chapters use `textMuted`. |
| Related | Cover row under the hero, as today |
| Pane | Cover 82x122, title, Resume, "Open full page", description, the same chapter rows at 40. No backdrop. |
| Duplicates, categories, options, download menu | `Panel` |

### Browse (mockup: `browse.html`)

| Part | Design |
|---|---|
| Header | Segment Sources / Extensions / Feed. Extensions shows its update count once its list is loaded. Global search field. |
| Two panes | Sources on the left (276 px; 236 under 1000 px of content), the open source on the right. Under 700 px of content, one at a time. |
| Keys | `BrowseView.screen` still decides the scope. The side that has the keys shows the red ring. `p` still pins on the left and means Popular on the right. |
| Nothing open | The right side says "Choose a source". |
| Source row | Real source icon, name, language, pin. Groups: last used, pinned, languages. |
| Source header | Icon, name, Feed, WebView, settings; Popular / Latest; search; Filters; Saved; display; "hide in library" switch |
| Grid | `SourceGrid` with the new cover. "In library" dims the cover and adds a chip. No resume banner. |
| Global search, Feed | One cover row per source, `section` headings, filter chips |
| Extensions | 48 px rows: icon, name, language, version, one button (Install, Update, or Details) |

### Other screens and overlays

| Screen | How the system applies |
|---|---|
| Updates | Day headings. 56 px rows: cover, manga, chapter, state icons, play. Selection bar. Failed rows use `urgent` + an icon. Pane as today. |
| Upcoming | Day headings, cover rows, back button. |
| History | Day headings, rows with play and remove on hover, search, Clear history (two presses). Pane as today. |
| Downloads | `Panel` over the window. Header buttons, source groups, rows with a progress bar and move icons. |
| Categories | A list with inline rename, move icons, and four toggle chips per row. |
| Settings | Section headings, rows at most 720 wide, switch or choice at the right. Folder and login fields use `Field`. Storage, Data and Trackers blocks keep their places. |
| Library check | Groups with a count chip, a checkbox and one action per row. The merge prompt is a `Panel`. |
| Setup | A step list with a state icon and Run. The QR code stays black on white. y/n becomes two buttons. |
| Migrate | A step title, the same lists, and a two-column compare card. Continue and Back at the bottom. |
| Restore, Sync, Sync health | `Panel`, 560 wide: title, report lines, buttons. |
| Statistics | `Panel` with number tiles. The numbers stay as they are. |
| Reading card | The exported 1200x675 layout does not change. The export uses the window's theme, so its colors and font change once, in stage 2. After that, only the buttons around it change. |
| Tracking | Side `Panel`, one card per tracker. |
| Reader | Pages, zones and HUD timing do not change. HUD bars use `elevated` at 92%, icon buttons and tooltips. `ReaderHud` control rectangles follow the new buttons. |
| Reader settings, chapter list | Side `Panel` with segments, switches and choice chips. |
| Context menu | 36 px rows, icon, label, keycap. Same rows. Remove rows use `urgent`. |
| Command palette | Centered `Panel`, 560 wide, search field, 36 px rows with keycaps. One click runs. |
| Confirms | Two-press confirms stay for keys. Each also shows its buttons in place. The tracker question is a snackbar with two buttons. |
| Empty, loading, error | Same text from `Model.problem`, centered, with a button when a key can fix it. |

## 6. Build stages

There are no PRs. Each stage leaves the app working.

1. The builder cuts a local branch for the stage from the latest `main`.
2. The builder never pushes the branch.
3. Kevin live-tests the branch.
4. Kevin's prompter squash-merges it into `main`. Then the next stage starts.

**Checks for every stage**

| Check | Pass |
|---|---|
| C1 Tests | `npm test` in `window/`: 0 failures, 0 skipped |
| C2 Lint | `npm run lint:qml` gives no warning that `main` lacks. Run it in a detached worktree of `main` for the baseline. Compare by file and message, without line numbers. |
| C3 Keyboard tests | `git diff main` is empty for `keys`, `commands`, `overlays`, `keyrepeat`, `menus`, `pane`, `reader-hud` and `clickproof` (`.test.js`) |
| C4 Imports | `git diff main` adds no line that matches `import Quickshell` |
| C5 Shots | Headless captures at 1440x900 and 1000x700, set beside the mockup. The stage's own list below passes. |

A builder may add test files. A stage may change how a `tst_*.qml` test finds a control in a view that the stage restyles. It may not change what the test asserts, except where the table says so.

| Stage | Files | Its own pass / fail check |
|---|---|---|
| **0. Harness** | `verify-miharchy` scripts | The driver takes a window size and `QT_QUICK_BACKEND=rhi`. A seed adds 245 manga with generated covers, no real ones. Baseline shots of every screen exist at both sizes. A `MultiEffect` test item shows in a capture. |
| **1. Roles** | `Theme.js`, `Theme.qml`, `theme.test.js` (new cases) | No visual change: every shot equals its baseline, pixel for pixel. Tests cover `roles`, `lift` and `parseAnsi`. |
| **2. Brand look and setting** | `window/fonts/` (four Inter files and the license), `Theme.qml`, `Settings.js`, `Main.qml`; `settings.test.js` (`ADDED` gets the key); one ADR and the `GLOSSARY.md` terms for the brand default and the "any OS" rule | Canvas samples as `#111216`. The setting on gives the theme's `background` with no restart, and off returns. All four `FontLoader`s are `Ready`, and text renders in Inter on a machine without Inter installed. The license file is in `window/fonts/`. No text overlaps on any screen after the font change. |
| **3. Components** | New files of section 3, `Commands.js` (`press`), `HintBar.qml`, a new `tst_components.qml` + runner | The test sends hover, press and click to each component, and checks its fill and the command it runs. For every command and scope, `press` returns either nothing or an event that `dispatch` turns back into the same id. |
| **4. Frame** | `Main.qml`, `NavRail.qml`, `HintBar.qml` | The rail is 222 at 1440 and 1280, and 64 at 1279 and 1000. The pane states match the table in section 5. Every rail item opens its target. A rail click does nothing while a field edits, and disarms an armed remove. |
| **5. Library** | `LibraryView`, `LibraryOptions`, `SelectionBar`, `Cover`, `ResumeBanner`, `RowModel` if needed, `NextChaptersMenu`, `Menus.js` | Banner on the cursor cover and the hovered cover only. A double click on a cover opens the page. A click on the banner opens the reader. 5 columns at 1440x900 and 5 at 1000x700. The `library-scroll` gates in `.claude/perf/gates.json` pass. |
| **6. Manga page and pane** | `MangaDetail`, `DownloadMenu`, `TrackPanel`, `Menus.js`; `tst_manga_detail.qml` only if a lookup breaks | "Resume chapter N" works by click on both. The backdrop shows, and changes with the manga. Memory check of risk 1 passes. |
| **7. Browse** | `BrowseView`, `SourceGrid`, `GlobalSearchView`, `ExtensionsView`, `WidgetPanel`; `tst_source_display.qml` | Both panes show at both sizes. The test's label lookups ("F filter", "[ ] hide in library") and its column counts change, because the sidebar takes width. Its paging checks stay. |
| **8. Lists** | `UpdatesView`, `UpcomingView`, `HistoryView`, `DownloadsView`, `CategoriesView`, `Menus.js` | The six "none" commands of Downloads and Categories in section 4 now run by click, read back through core's routes. |
| **9. Settings and overlays** | `SettingsView`, `SetupView`, `LibraryCheckView`, `MigrateView`, `RestoreView`, `SyncView`, `StatsView`, `ReadingCard`, `CommandPalette`, `ContextMenu` | An exported reading card equals the one from stage 2, pixel for pixel. The Migrate match arrows work. |
| **10. Reader** | `ReaderView`, `ReaderHud.js` if needed, `Menus.js` | The nine "none" actions of the reader in section 4 now run by click. The reader gates in `.claude/perf/gates.json` pass. |
| **11. Cleanup** | `Theme.qml`, `docs/agents/window.md` | No old alias is left. `grep` finds no `[x]` or `[ ]` glyph in `window/*.qml`. Section 4 has no "none" row left, except the notes editor's new line. |

Numbers to compare in the shots (C5): rail width, pane width, toolbar height, cover width, role colors at fixed points, and one red ring per focused area.

## 7. Risks

None of these is measured yet. Each has a first test.

| # | Risk | Why it is hard | De-risk early |
|---|---|---|---|
| 1 | Blurred cover backdrop | `docs/agents/window.md` bans live layers: a view-sized texture is 45 to 50 MiB at 3440x1440. Effects also draw nothing with the software renderer. | Stage 0 spike, two versions. (a) Decode the cover at about 32x48 and scale it up smooth: no shader. (b) `MultiEffect` on a 160x240 image, baked once into a `ShaderEffectSource` with `live: false`. Take (a) if it looks right. Pass: under 5 MiB of extra VRAM at 3440x1440. |
| 2 | The banner's angled edge | `Shape` edges can look rough. A seam can show between the rectangle and the triangle. | Stage 3: overlap the two by 1 px. Capture at scale 1, 1.25 and 2. If the edge is rough, use a rotated `Rectangle` with `antialiasing: true`. |
| 3 | Rail and pane at 1000 px | The content width depends on the rail, and the pane depends on the content width. A loop or a jump is possible. | Stage 4: the rail width reads only the window width. Resize from 560 to 1600 in 1 px steps. Pass: no "Binding loop" line, and each state changes once. |
| 4 | 245+ covers | Every item in the delegate counts 245 times. Masks and layers per cover break the scroll. | Stage 5: one shared hover overlay and two banners in total. Corners by a border `Rectangle`. Run the `library-scroll` gates before and after. If it fails, use square corners first. |
| 5 | The font change | Many layouts measure `monospace` text or align columns with spaces. The font files can also load after the first frame. Inter has no Japanese, Korean or Chinese glyphs, so those titles use a system font. | Stage 2 captures every screen at both sizes. Fix the overlaps there, not in later stages. Check that the first frame already uses Inter, and that a Japanese and a Korean title show. Compare `coldstart` with the gates in `.claude/perf/gates.json`. |
| 6 | Theme flash at start | The setting is in core's meta, so it arrives after the first frame. | Stage 2: record the frames of a cold start with the setting on. A short flash is accepted. Pass: no brand frame after the frame that follows the settings reply. |
| 7 | Browse with two panes | One `screen` value drives both the layout and the keys today. | Stage 7 starts with the layout split only. The keyboard tests must pass before any restyle. |

## Not in scope

These are in a mockup or in the product direction, but the code lacks them. This work does not add them.

- The "Up next" shelf in the Library. The data exists (`upNext.list`), but the window has no such view.
- The unread count on the Updates rail item. The window has no such number.
- The "+" chip that adds a category from the Library toolbar.
- A score on the Tracking button.
- Genre chips that filter.
- A reduced-motion setting.
- C's spine shelf and light paper panel.
- The port to macOS and Windows: the window host, `xdg-open`, `wl-copy`, and Setup.
- The bar mark and the popup in `plugin/`. They keep the shell's theme.

## Decisions

Kevin settled these. No question is open.

| # | Topic | Decision |
|---|---|---|
| 1 | Red under white text | Filled buttons and the banner use `#D32F2F`. `#E53935` stays for rings, bars, dots and the logo. |
| 2 | Font | Miharchy ships Inter and uses it on every OS. |
| 3 | Theme flash at start | A short flash of brand colors is fine when the Omarchy theme is on. |
| 4 | Banner text | "Resume chapter N" while the pane shows that manga, else "Resume". No extra requests to core. |
| 5 | Pane width | 320 px by default, so 1440x900 shows 5 cover columns. A stored width wins. |
| 6 | Pane at 1000 px | It starts closed. `p` or the pane button opens it. |
| 7 | Reading card | The export uses the window's theme, so it gets the brand colors and Inter. |
| 8 | Rail click while a text field is open | It does nothing. |
| 9 | One click | It runs a palette row, and it changes a switch or option. A click on a list row still only moves the cursor. |
