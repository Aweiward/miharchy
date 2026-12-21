# Library

Keys for the Library view. The view is the first one in the window: press `1` to reach it. Press `:` for the command palette.

## The pane

On a window 1000 px wide or more, the Library shows a pane beside the grid with the manga under the cursor: its details, a Resume button and its chapters. Moving the cursor is enough to see any manga's chapters. Enter still opens the full page.

- `i` hides or shows the pane. Miharchy remembers the choice. Drag the pane's left edge to resize it, from 320 to 640 px.
- `Ctrl+Right` moves the keys into the pane: `j` and `k` pick a chapter, Enter reads it, Space resumes, and the chapter keys of the full page work as there. Esc or `Ctrl+Left` moves them back to the grid.
- From 700 to 999 px the pane is a drawer: `p` opens and closes it. Below 700 px there is no pane.

## Pointer

- Right-click a cover or a chapter row, or press `Shift+F10` or the Menu key, for a menu of what the keys do on it: Resume, Mark read, Download, Categories, Migrate, Remove and the rest. Each row shows its key. `j`, `k` and the arrows move in the menu, Enter or Space runs a row, and Esc closes it.
- Hover a cover to see Continue on its foot. A click on it reads the next unread chapter.
- `Ctrl`+click selects or deselects a manga, like `v`. `Shift`+click selects from the last selected manga, or from the cursor, to the one you click, like `V`. While manga are selected, the bar at the top of the grid shows how many and the keys that act on them, in the place of the search, Filter and Sort controls. Click a key to press it.
- The row above the grid has the search, Filter and Sort controls on the right: click one, or press `/` or `F`. Filter shows how many filters are on. Sort shows the sort and its direction. On a window 1000 px wide or more with the pane showing, `F` opens the sort and filter panel in the pane's column instead of over the grid. Esc or `F` closes it and the pane comes back as it was.

## Search

Press `/` on the Library to search. A plain word matches a part of the title, author, artist or genre. All words must match. A prefix limits a word to one field:

- `title:`, `author:`, `artist:` and `genre:`. `genre:` matches a whole tag.
- `-word` leaves out the manga that match `word`. `-genre:romance` works too.
- `"a phrase"` matches the text as written. It works after a prefix: `author:"first last"`.

An open quote, an unknown prefix or a bare `-` makes that part plain text. Press Esc to clear the search.

## Group and hide categories

Press `g` to change how the tabs group the library: by category (the default, as in Mihon), by source or by status. Miharchy keeps the grouping in its own preferences, never in the database or in a backup.

Press `c` to open the categories. Press `h` on a category to hide it from the Library. A manga that sits only in hidden categories leaves the Library with them. Press `H` on the Library to show the hidden categories until the window closes. The hidden tabs read "(hidden)". The category list never leaves your desktop: a Mihon backup does not carry it.

## Select and migrate in bulk

Press `v` to select a manga and `V` to select from the last selected manga to the cursor. `A` selects every manga in the tab. Press `M` to migrate the selected manga in one batch. Miharchy searches the same sources in the same order as the Library check does (see below), and you review the picks before you confirm.

## Browse: saved searches, Feed and Related

- Press `s` in a source to save the search on screen, with its filters. Press `b` to list the saved searches of the source. Enter runs one, and `x` deletes it, after `y`.
- Press `e` on the Library to open the Feed. The Feed shows one strip per row: a source's Latest or a saved search. Press `a` on a source, or on a saved search, to add it to the Feed. Move with `h` and `l` along a strip and `j` and `k` between strips. Enter opens a manga, `r` loads every row again and `x` removes a row, after `y`. The Feed lives in Miharchy's preferences, not in the database.
- Press `s` on a manga to see the titles its source suggests as related. Move with `h` and `l`, press Enter to open one and Esc to go back to the chapters. A source that offers no related titles shows none.

## Manga detail: Cover accent

The Settings row "Cover accent" (in General, off by default) takes the accent color of a manga's detail view from its cover. The color is read once for each cover, and a theme change reads it again.

## Library check

Press `!` on the Library, or open Settings → Library check, to list the problems in your library. The row shows how many there are. The check reads only what the server knows, so it contacts no source. It groups the problems by kind, then by source:

1. Source missing: the manga's extension is not installed.
2. Update failed: library updates ran, but the manga got no chapter fetch for 14 days. A manga that the update skips on purpose (the skip settings, or fetch once) never counts.
3. No chapters.
4. Extension update: the extension that serves the manga has an update. Press Enter on the row to update it.
5. Duplicate: two library manga with the same title, or nearly the same, from any sources. Press Enter on the row to merge the pair. A prompt shows both copies with their source, chapters read, categories and tracks. Move with `j` and `k`, and press Enter on the copy that stays. The other copy migrates into it through the usual Migrate confirm (`d` downloads, `t` tracks). The kept copy keeps its own read chapters, categories, reading mode and tracks. It gains the other copy's read chapters, bookmarks and categories, its reading mode when it has none, and its tracks on trackers it does not track yet. A copy whose source is missing cannot stay.
6. Stalled: an ongoing manga with no new chapter for 6 months.

Press `space` to select a problem, or a whole group on its header. Press `x` to dismiss the selected problems, or the one under the cursor. Press `X` to see the dismissed problems, and `x` there to bring one back. A dismissed stalled problem comes back when a new chapter arrives.

Press `M` to migrate the selected manga, or the group or row under the cursor, in one batch. For each manga, Miharchy searches a source with the same name as its own first, then your pinned sources in pin order. It searches one source at a time and takes the first close match. A stalled manga takes a match only when it has a higher chapter number; otherwise its row says "No source has more chapters." With nothing pinned and no same-named source, you pick one source for all of them. Then review the picks and confirm, as when you migrate a source from Browse (`M` on Sources), which searches in the same order.
