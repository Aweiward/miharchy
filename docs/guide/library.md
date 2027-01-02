# Library

Controls for the Library view. The view is the first one in the window: click **Library** in the left nav rail or press `1` to reach it. Click **Commands** or press `:` for the command palette.

## Up next

When you have chapters in progress or fresh updates, the Library shows an **Up next** card row above the cover grid (up to 3 cards, matching the order [Peek](peek.md) and the bar popup use). Click a card's play button to jump straight into its next unread chapter, or press `k` from the top row of covers to move the keyboard cursor into the row (`h`/`l` move across cards, `j` returns to the grid).

## The pane

When the content area (`windowWidth - navRail.width`) is 1000 px wide or more (window width ≥ 1064 px with the 64 px icon rail, or ≥ 1280 px with the 222 px labeled rail), **Library**, **Updates**, and **History** show a docked detail **pane** beside the main list with the manga under the cursor: its details, a Resume button, action buttons, and its chapter list. Moving the cursor is enough to see any manga's chapters. Enter or **Open full page** opens the full manga page.

- `i` or the toolbar pane button hides or shows the pane. Miharchy remembers the choice. Drag the pane's left edge to resize it, from 320 to 640 px.
- `Ctrl+Right` moves the keys into the pane: `j` and `k` pick a chapter, Enter reads it, Space resumes, and the chapter keys of the full page work as there. Esc or `Ctrl+Left` moves them back to the grid.
- From 700 to 999 px content width (764–1063 px window width) the pane is a drawer: `p` or the toolbar pane button opens and closes it. Below 700 px content width (764 px window width) there is no pane.

## Pointer & toolbar

- Right-click a cover or a chapter row, click a cover's `…` button, or press `Shift+F10` or the Menu key, for a context menu of what the keys do on it: Resume, Mark read, Download, Categories, Migrate, Remove and the rest. Each row shows its key. `j`, `k` and the arrows move in the menu, Enter or Space runs a row, and Esc closes it.
- Both the cursor cover and a hovered cover show the angled red **Resume banner** (`Resume chapter N` / `Resume`) along with a selection checkbox and `…` button on hover. Click the banner to read the next unread chapter.
- `Ctrl`+click (or clicking a cover's checkbox) selects or deselects a manga, like `v`. `Shift`+click selects from the last selected manga, or from the cursor, to the one you click, like `V`. While manga are selected, the **selection bar** replaces the entire **toolbar** (including the category chips) with clickable action buttons (**Read**, **Unread**, **Download**, **Categories**, **Migrate**, **Remove**, **All**, **Invert**, **Clear**, and `…`). When a remove or downloads delete waits for confirmation, the selection bar becomes a 3-button confirm strip.
- The **toolbar** above the grid holds the category chips on the left (overflowing chips sit under **More**) and search (`/`), **Filter** (`F`), **Sort**, **Random**, **Reload**, **Display**, `…` overflow, and the **Pane** toggle on the right. Filter shows how many filters are on; Sort shows the active sort and direction. When content width is 1000 px or more (window ≥ 1064 px) and the pane is showing, `F` or clicking Filter/Sort opens the sort and filter panel docked in the pane's column instead of over the grid. Esc or `F` closes it and the pane returns as it was.

## Search

Press `/` or click the search field on the Library to search. A plain word matches a part of the title, author, artist or genre. All words must match unless joined with `||` / `OR`. Miharchy supports Mihon v0.21.3's full search grammar:

- Text prefixes: `title:`, `author:`, `artist:`, `genre:`, `description:` / `desc:`, `tag:`, `source:` / `src:`, `notes:` / `note:`, `language:` / `lang:`, and `source_id:`. `genre:` matches a whole tag.
- Numeric comparisons (`=`, `>`, `>=`, `<`, `<=`): `unread:>3`, `read:`, `total:`, `added:`, `id:`, `fetchinterval:` / `fi:`, and `nextupdate:` / `nu:`.
- Exclusions and phrases: `-word` or `-genre:romance` leaves out matching manga; `"a phrase"` or `'a phrase'` matches text as written, including after a prefix (`author:"first last"`).
- Boolean logic: `||` or `OR`, `&&` or `AND`, and parentheses `(...)` for grouping.

An open quote, an unknown prefix or a bare `-` makes that part plain text. Press Esc to clear the search.

## Group and hide categories

Press `g` to change how the tabs group the library: by category (the default, as in Mihon), by source or by status. Miharchy keeps the grouping in its own preferences, never in the database or in a backup.

Press `c` to open the categories. Press `h` on a category to hide it from the Library. A manga that sits only in hidden categories leaves the Library with them. Press `H` on the Library to show the hidden categories until the window closes. The hidden tabs read "(hidden)". The category list never leaves your desktop: a Mihon backup does not carry it.

## Migrate

Migrate moves a manga to another source with its read chapters, bookmarks, categories, tracks, custom cover, notes and reading mode. Every step works by mouse and by the keys in the bar at the bottom.

**One manga.** Press `M` on a manga.

1. Choose the target sources. Miharchy searches them in the order you give them, and remembers the list. Add or remove one with `space`, and move one with `J` and `K` or by dragging it. When the old source is not installed, an installed one with the same name starts at the top. Press Enter to continue.
2. Choose the new manga from the results. Press `i` to look at its chapters first, `b` to browse that source with its filters, `/` to search another title, and `f` to hide the sources without results.
3. Choose what to take along with `1` to `5`. Miharchy remembers the choice. Tracks always go along, except a Komga or Kavita track, which belongs to the old copy. Press Enter to migrate, or `c` to copy, which keeps the old manga too.

**Many manga.** Press `M` on Browse's Sources (or click **Migrate a source**) and open a source. Every manga of it starts selected; take out the exceptions with `space`. You can also select manga on the Library with `v` and `V` and press `M` there, or migrate from the Library check. Then:

1. Choose the target sources and the options. The options can hide manga without a match or without newer chapters, search with fewer words, or take the source that is furthest ahead.
2. Miharchy looks for each manga, one at a time, and lists what it found beside the old manga. Click a cover to inspect that manga. Press `m` to choose a match yourself, `x` to skip a manga (and `x` again to take it back), and `M` or `c` to migrate or copy one at once.
   Some sources ask for a human check. Miharchy never opens the verification window by itself during this search. The row says so; click **Verify & retry** (or press `v`) to open it, and every manga that waits for that source is searched again after you pass.
3. Press Enter to migrate every match, or `C` to copy them all. The summary lists what happened to each manga. Press `r` there to try the failed ones again.

A manga that is already in your library on the target source merges: it keeps its own categories, notes, cover, reading mode and tracks, and gains what it lacks.

## Browse: two-pane layout, saved searches, Feed and Related

- **Two-pane Browse:** Browse groups **Sources**, **Extensions**, and **Feed** in one top segment bar with global search. On wide windows the source list stays docked on the left while the open source's catalog renders on the right, with one-click source opening, display mode buttons (`comfortable`, `compact`, `list`), a **Hide in library** toggle, and WebView login (`W`) for sources that need cookies or a Cloudflare check. Local manga reads folders of images and `.cbz`, `.zip`, `.cbr`, `.rar`, `.cb7`, `.7z`, and `.epub` archives.
- Press `s` in a source to save the search on screen, with its filters. Press `b` (or click **Saved**) to list the saved searches of the source. Enter runs one, and `x` deletes it, after `y`.
- Press `e` on the Library (or pick **Feed** in Browse) to open the Feed. The Feed shows one strip per row: a source's Latest or a saved search. Press `a` on a source, or on a saved search, to add it to the Feed. Move with `h` and `l` along a strip and `j` and `k` between strips. Enter opens a manga, `r` loads every row again and `x` removes a row, after `y`. The Feed lives in Miharchy's preferences, not in the database.
- Press `s` on a manga to see the titles its source suggests as related. Move with `h` and `l`, press Enter to open one and Esc to go back to the chapters. A source that offers no related titles shows none.

## Manga detail: Cover accent

The Settings row "Cover accent" (in General, off by default) takes the accent color of a manga's detail view from its cover. The color is read once for each cover, and a theme change reads it again.

## Library check

Press `!` on the Library, or open Settings → Library check, to list the problems in your library. The row shows how many there are. The check reads only what the server knows, so it contacts no source. It groups the problems by kind, then by source:

1. Source missing: the manga's extension is not installed.
2. Update failed: library updates ran, but the manga got no chapter fetch for 14 days. A manga that the update skips on purpose (the skip settings, or fetch once) never counts.
3. No chapters.
4. Extension update: the extension that serves the manga has an update. Press Enter on the row to update it.
5. Duplicate: two library manga with the same title, or nearly the same, from any sources. Press Enter on the row to merge the pair. A prompt shows both copies with their source, chapters read, categories and tracks. Move with `j` and `k`, and press Enter on the copy that stays. The other copy migrates into it through Migrate's options. The kept copy keeps its own read chapters, categories, reading mode and tracks. It gains the other copy's read chapters, bookmarks and categories, its reading mode when it has none, and its tracks on trackers it does not track yet. A copy whose source is missing cannot stay.
6. Stalled: an ongoing manga with no new chapter for 6 months.

Press `space` to select a problem, or a whole group on its header. Press `x` to dismiss the selected problems, or the one under the cursor. Press `X` to see the dismissed problems, and `x` there to bring one back. A dismissed stalled problem comes back when a new chapter arrives.

Press `M` to migrate the selected manga, or the group or row under the cursor (see Migrate above). A stalled manga takes a match only when it has a higher chapter number.
