# Mihon parity gaps (audit at 61a02ae, Mihon v0.21.3)

Generated from the slice tables beside this file. Each row is a behavior Mihon has that Miharchy lacks in part or whole.

| id | status | behavior |
|---|---|---|
| A03 | partial | Vertical paged mode stacks pages top to bottom and turns with a vertical move. |
| A07 | partial | The m key cycles the reading modes, starting with left to right as Mihon lists them. |
| A08 | partial | The reader settings sheet shows the manga's reading mode and the reader's settings. |
| A11 | partial | A tap in vertical mode turns the page. |
| A12 | partial | A tap in webtoon moves the strip 3/4 of the screen height. |
| A13 | missing | The navigation layout can be chosen for pager and webtoon (default, L, Kindle, Edge, right and left, disabled). |
| A14 | missing | Kindle layout: the right two thirds and bottom two thirds turn forward. |
| A15 | missing | Edge layout: the left and right edges turn forward; the bottom middle goes back. |
| A16 | missing | Disabled layout: taps never turn a page. |
| A17 | missing | Tap zones can be inverted (horizontal, vertical, both) for pager and webtoon. |
| A19 | missing | Volume keys turn pages (down forward, up back), with an inverted option. |
| A21 | missing | Ctrl+Left and Ctrl+Right turn a page without panning a zoomed page. |
| A22 | partial | Mouse wheel in pager turns one page per notch. |
| A24 | missing | Page turns slide when page transitions are on (on by default). |
| A25 | missing | Double tap zooms the page in the pager (to twice the fit scale). |
| A26 | partial | A double click turns the page twice. |
| A28 | missing | Pinch zooms a page. |
| A29 | partial | Webtoon zoom changes the strip's width, not the image. |
| A30 | missing | Webtoon zoom out can be turned off. |
| A31 | partial | Zoom starts at automatic, left, right, or center. |
| A32 | missing | Landscape pages zoom to fit height about 0.5 s after they show, and pan to the start side. |
| A33 | partial | h and l pan a zoomed page one screen width before they turn it. |
| A36 | missing | Page fit offers Stretch. |
| A37 | missing | Page fit offers Smart fit. |
| A39 | partial | Webtoon side padding: 0 to 25 % of the width on each side; default 0. |
| A43 | missing | Split wide pages in webtoon. |
| A44 | missing | Invert the split order in paged mode. |
| A45 | missing | Invert the split order in webtoon. |
| A46 | missing | Rotate wide pages to fit: a wide page turns 90 degrees (invert flips the direction). |
| A48 | partial | A page counter (page / total) shows while reading. |
| A50 | missing | A custom brightness overlay dims or brightens pages. |
| A51 | missing | A color filter tints pages with a chosen color and blend mode. |
| A52 | missing | Grayscale shows pages in gray. |
| A53 | missing | Inverted colors show pages with colors inverted. |
| A56 | partial | Full screen while reading (hides system bars). |
| A61 | missing | A zone legend shows over the page on start or for new users. |
| A70 | partial | Download ahead: the next unread chapters queue while reading. |
| A72 | missing | A long tap on a page opens actions: set as cover, copy, share, save. |
| A73 | partial | Save the page image in a folder for the manga. |
| A76 | missing | Set the page as the manga's cover. |
| A77 | missing | The per-manga reading mode can return to the default. |
| B01 | partial | Pages loaded ahead of the page shown. Mihon loads every chapter page, current first. Miharchy loads two pages back and three ahead. |
| B03 | missing | Going back reuses a page image with no network request while it stays in the disk cache. Miharchy refetches a page more than two pages back, and every page of a reopened chapter. |
| B17 | partial | Progress saves after a pause on each page change. The last page saves at once. |
| B20 | missing | A page that fails to load does not save progress for that page. |
| B22 | missing | History records how long a chapter was read. |
| B24 | missing | Incognito can be on per extension as well as globally. |
| B26 | partial | Delete after reading (off, last read, or N read chapters back) removes the download when the read finishes. |
| B28 | missing | Marking a chapter read also marks its same-number duplicates read, when that setting is on. |
| B29 | partial | Download ahead while reading queues unread chapters after the open one. Settings values: off (0), 2, 3, 5, 10. |
| B31 | missing | With Always show off, the transition still shows while the next chapter has not loaded. |
| B37 | missing | A page that fails to load shows an error on the page, with a Retry control and Open in WebView. |
| B38 | partial | A failed page tries again when the reader needs it again. |
| B39 | partial | A spinner shows on a page while it queues, loads or downloads. A percent shows while it downloads. |
| C01 | partial | Compact grid (Mihon default): covers, title overlaid on a bottom gradient, badges on the cover. |
| C03 | missing | Cover-only grid: covers with no title. |
| C05 | partial | The display panel offers all four modes: grid, comfortable, cover-only, list. |
| C09 | missing | The user sets a fixed column count from 1 to 10 (0 means auto). |
| C12 | missing | The unread badge can be turned off. |
| C15 | missing | Local manga show a folder icon in the language badge; the local badge is on by default. |
| C17 | partial | A continue button on each manga with unread chapters, off by default. |
| C21 | partial | The Default tab shows only while some manga is in no category. |
| C25 | missing | The category tabs can be hidden in the display panel; a search shows them anyway. |
| C29 | missing | Each category keeps its own sort when categorized display is on. |
| C31 | missing | The last category shown is remembered between sessions. |
| C35 | partial | Sort by last manga update (the manga's own chapter-list update time). |
| C38 | missing | Sort by chapter fetch date (when the chapter list was last fetched). |
| C40 | missing | Sort by tracker score, shown only when a tracker is logged in. |
| C41 | missing | Random sort: a shuffled order with a seed that changes each time the sort is picked. |
| C42 | missing | Open a random manga from the shown category. |
| C50 | partial | Downloaded filter: include keeps manga with downloads or that are local; exclude keeps the rest. |
| C55 | missing | Custom interval filter: include keeps manga outside the release period. Mihon hides this row in release builds. |
| C56 | partial | Tracked filter: include keeps manga with a track on any tracker. |
| C57 | missing | Tracked filter per tracker: one tri-state row for each logged-in tracker. |
| C58 | partial | Downloaded-only mode forces the Downloaded filter on, and its row cannot be turned off. |
| C62 | missing | Search also matches description, notes and source name; "local" matches local manga. |
| C63 | missing | Search operators: OR, AND, NOT with a leading minus, parentheses and quoted phrases. |
| C64 | missing | Field prefixes (title, author, artist, genre or tag, source, notes, description) and comparisons (unread, read, total, id, added). |
| C70 | missing | A search that matches nothing offers a search of every source for the query. |
| C72 | partial | While selecting, a click on a cover toggles it. |
| C73 | missing | Range select: long press selects every manga between the last one picked and this one, in the same category. |
| C74 | partial | A selects every manga in the shown category, added to any selection already held. |
| C75 | partial | I inverts the selection in the shown category, keeping selections outside it. |
| C77 | partial | A selection survives a category switch for manga in other categories. |
| C82 | missing | Download is not offered for a selection that holds a local manga. |
| C88 | missing | Category changes apply when OK is pressed; Cancel discards them. Miharchy applies each Enter at once and has no discard. |
| C89 | partial | A category mixed across the chosen manga stays as it is unless the user clicks it. Miharchy's Enter adds it to all. |
| C93 | missing | Migrate the selection to another source from the library. |
| C106 | partial | On a window resize the columns reflow and the cursor stays in view. |
| D02 | partial | The day heading reads "N days ago" for 2 to 6 days, "Yesterday" for 1 day, and a date after that. |
| D05 | partial | A read update dims, and an unread update shows an unread dot. |
| D07 | missing | A partly read update shows "Page N" on its row. |
| D09 | missing | Clicking an update's cover opens its manga. |
| D12 | missing | A long press or a shift click selects every update from the last selected one to the clicked one. |
| D17 | partial | Updates of a manga whose source is not installed are not queued. |
| D20 | missing | Start, cancel, or delete a row's download from a click on its download icon. |
| D29 | partial | Starting a check while one runs shows "An update is already running". |
| D36 | missing | The Updates view links to a calendar of upcoming chapters. |
| H02 | partial | History lists every manga the user has read, with no cap. |
| H04 | partial | The day heading reads "N days ago" for 2 to 6 days. |
| H05 | partial | Clicking a history row resumes reading: the next chapter when the entry's chapter is finished, otherwise the same chapter. |
| H06 | missing | Pressing the History tab again resumes reading. |
| H07 | partial | Removing one history entry removes the read date of its latest chapter, so the manga's earlier read chapter shows again. |
| H11 | missing | Clicking a history row's cover opens its manga. |
| H12 | missing | Adding a manga that is not in the library, from its history row. |
| Q02 | missing | The queue groups its rows by source, and moves act inside a source group. |
| Q07 | missing | Move every download of one manga to the top or the bottom. |
| Q08 | missing | Cancel every download of one manga. |
| Q14 | missing | A failed download sends a desktop notification. |
| Q16 | partial | The queue sends a notification when it pauses or finishes. |
| Q17 | missing | A large bulk queue warns the user. |
| Q18 | missing | Download chapters of several sources at once, with a count setting. |
| Q19 | missing | Download the pages of one chapter in parallel, with a count setting. |
| Q20 | partial | Start one chapter now, ahead of the queue ("Start downloading now"). |
| Q25 | partial | Auto-download skips a new chapter whose number matches a read chapter ("Skip downloading duplicate read chapters"). |
| E12 | missing | Tapping a genre in a manga starts a catalog search for that genre. |
| E13 | missing | The catalog hides manga that are already in the library. |
| E15 | partial | Global search opens with pinned sources only. |
| E18 | partial | Global search includes the local source. |
| E19 | partial | Global search orders sources with results first, then pinned, then name, and re-sorts as results arrive. |
| E23 | missing | Enter on a source header in global search opens that source's catalog with the query. |
| E24 | missing | A global search result can open the migrate dialog. |
| E26 | missing | An Updates count shows on the Browse tab when extensions have updates. |
| E30 | missing | A running install or update can be cancelled. |
| E32 | missing | The user can trust an extension whose signature the app does not trust. |
| E33 | partial | Extension search matches comma-separated terms against name, source name, base URL, and source ID. |
| E34 | partial | The user turns each extension language on or off. |
| E35 | partial | NSFW extensions appear in the list by default. |
| E36 | partial | Available extensions split into one row per source. |
| E38 | missing | The user can copy a repo URL, open its website, or open its Discord. |
| E39 | partial | The extension details page lists its sources and offers update and uninstall. |
| E41 | missing | The migrate list sorts by manga count, and the user can flip the direction. |
| E42 | missing | Each migrate source shows how many library manga it holds. |
| E43 | missing | A migrate source that is not installed shows "not installed". |
| E45 | partial | The user selects manga in the migrate list, then migrates the selection. |
| E48 | partial | Migration searches the sources in the user's configured migration order. |
| E49 | missing | The migration source list has select all, select none, enabled, and pinned, and the user can drag to reorder. |
| E50 | missing | A deep search switch changes how each source is searched during a migration. |
| E51 | missing | Prioritize by chapters: among matches, take the one with the most recent chapter. |
| E52 | missing | Manga with no match are hidden once a migration ends. |
| E53 | missing | Manga with no new updates are hidden. |
| E56 | missing | Migrate copies the date each chapter was fetched. |
| E57 | partial | Migrate copies categories, and the user can choose to skip them. |
| E59 | missing | Migrate copies the custom cover. |
| E60 | missing | Migrate copies notes. |
| E61 | partial | Migrate copies chapter flags and the reader mode. |
| E67 | missing | Clicking the description expands it. |
| E70 | missing | Removing a manga from the library asks for confirmation first. |
| E73 | missing | The user can set a fetch interval for one manga. |
| E76 | partial | Unregistering a tracker removes the local link, and can also delete the entry on the service. |
| E83 | missing | Tapping the cover shows it full size, and a custom cover can be edited or deleted. |
| E88 | missing | Chapters sort alphabetically by name. |
| E90 | missing | Chapter rows show names or numbers. |
| E91 | missing | Reset chapter filters and sort to the defaults. |
| E93 | partial | The user selects chapters one by one, or a contiguous range with v. |
| E94 | missing | Select every chapter at once. |
| E95 | missing | Invert the chapter selection. |
| E103 | partial | "Next N" counts only chapters that are not on disk. |
| E107 | missing | A source's website opens from the catalog. |
| E110 | missing | The source display mode switches between comfortable grid, compact grid, and list. |
| E111 | partial | The catalog columns follow the window width. |
| E112 | partial | Long press on a catalog manga removes it from the library, asks about a duplicate, or adds it. |
| E113 | missing | The manga detail's source name searches that source. |


## Closed on perf/instant-reader

| id | closed by | behavior |
|---|---|---|
| A20 | 5f0773d (commands.test.js: Page Up and Page Down) | Page Up and Page Down turn pages in the pager and scroll the strip. |
| B04 | 9ab69bd (BrowseTest: one getPageList call for two chapter.pages; an expired page URL refetches the list once) | Reopening a chapter uses a cached page list, so no list request goes to the source. |
| B05 | ca3eeed (reader.test.js: Reader.preload rule; bench transition: ready 5/5, ahead 5/5) | The next chapter's pages start loading before the user reaches its transition: in the last five pages of the current chapter, and when the transition shows. |
