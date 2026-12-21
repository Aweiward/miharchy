# Settings

The Settings view (key `5`) lists the rows of `window/Settings.js` `ROWS`. Each row is stored one of three ways: a `meta` row as global meta `miharchy.<key>`, a `server` row as one of core's settings through `settings.set` (some send more keys: `whenOn` when turned on), an `action` row runs a command (Library check, sync health, Create a backup), and a `category` row (Default category) cycles. Core keeps its settings as global meta `miharchy.<key>` too, and names in `settings.get`'s `unapplied` the ones it stores but does not act on yet. None is unapplied now. A new Download folder moves the downloads in the background (`download.queue` carries `move`), and the row shows the progress. Enter flips a bool, steps a choice, or opens a text field; a folder row, and a non-empty text row with `notSameAs` (`backupPath`), saves only once `test -d` finds the folder. Under the rows, it shows a Storage line with the disk space downloads use and a "Clear the cache" row with the cache's size. Enter on that row deletes core's cached covers of manga outside the library, then shows "Freed <size>". Downloads keep their size. The Data rows (#450) and then the tracker rows follow it.

## Sub-features
- Sizes come from core's `storage.get` (`window/Storage.js`): `downloads`, the bytes under `$RUN/core/data/downloads`, and `cache`, the covers `cache.clear` would delete. The window asks each time Settings shows and after a clear.
- The clear sends `cache.clear`; library covers and downloads stay. Core keeps no page cache: pages come from the source or a download.
- Catch-up (meta `miharchy.catchUp`, "0" Off, "1", "2", "3", "5" or "10", default "3"; any other value reads back as "3"): what a peek's reader reads per turn (`peek.md`). A drive sets it before the window starts with `core.sh api meta.set '{"metas":[{"scope":"global","owner":0,"key":"miharchy.catchUp","value":"2"}]}'` and logs `root.settingsState.values.catchUp`.

- Data rows (#450, `Storage.ACTIONS`, at cursor `Settings.MAIN.length + 1 + i`, i.e. `settingsView.trackerStart - 5 + i` (`ROWS` also holds the tracker rows, so `ROWS.length` overshoots)): "Clear the database" (first Enter arms it, `settingsView.armedAction` is its index; the second sends `database.clear`, which deletes manga outside the library with no read, bookmark, partial read, download, queue entry, track or custom cover, with their chapters and metas: "Deleted N manga"), "Reset per-manga reader settings" (arms, then `readingModes.reset` deletes every manga-scope `miharchy.readingMode`: "Reset N manga"), "Refresh library covers" (no arm, `covers.refresh` fetches library covers again; a failed fetch keeps the old file: "Refreshed N covers[, M failed]"). Any cursor move disarms. The outcome is `settingsView.actionNotes[i]`.
- Newer rows: `refreshTracksOnUpdate` (`trackers.md`), `excludeOutsideReleasePeriod` (`updates.md`), the notification rows `notifyNewChapters`, `notifyExtensionUpdates`, `notifyBackupFailed`, `notifyUpdateFailures`, `hideNotificationContent` (README, the mark), and the reader's split, dim, tint, grayscale, invert and tap zone rows (`reader.md`, `mouse.md`).

## How to get to it (user POV)
Press `5`. The "Clear the cache" row comes after the last setting row ("Create a backup"), at cursor `Settings.MAIN.length`; the three Data rows follow, then the trackers at `settingsView.trackerStart + i`.

## Seeding varied state
Core's cache is `$RUN/core/data/covers`, one file per cover the window fetched (`<manga id>-<hash>`). Fill it with a drive that shows covers of manga outside the library: Browse (`4`), Enter on MangaDex (EN), wait for the grid. Then `core.sh api storage.get '{}'` reads a `cache` above 0. Each cover is a `GET /api/cover/<manga id>` with the bearer secret; `core.sh` only POSTs. Recipe that ran on 2026-11-22: one such GET for a manga outside the library gave `{"downloads":0,"cache":1887651}`, and `cache.clear` answered `{"freed":1887651}`. Core never touches the user's cache, so a clear here is safe.

## Driving it with drive.sh
```js
[
  [5000, function() { key("5") }],
  [3000, function() { log("before", settingsView.storage); for (var i = 0; i < Settings.MAIN.length; i++) key("j"); grab("before") }],
  [300, function() { key("Enter") }],
  [4000, function() { log("after", settingsView.storage); log("note", settingsView.storageNote); grab("after"); done() }]
]
```
To change a row, find its index by key (`Settings.ROWS.map(function(r) { return r.key }).indexOf("updateMangas")`), press `j` that many times from the top and Enter; for a text or folder row, set the focused field's text (`find(settingsView, function(i) { return i.cursorPosition !== undefined && i.activeFocus })`) and Enter. Read back `core.sh api settings.get '{}' | jq -c '.settings | {updateMangas, localSourcePath}'`, or `meta.get` for a meta row. Count `Settings.ROWS.length` at run time rather than hard-coding it: rows keep being added.

Data rows, run on 2026-12-12 on a core with 4 library manga, one local manga listed but not added (`source.popular` on source `"0"`) and a manga-scope `miharchy.readingMode`: from a fresh window, `key("5")`, `j` until `root.settingsCursor` is `settingsView.trackerStart - 5`, Enter (log `armedAction` 0), Enter, then `j` Enter Enter, then `j` Enter. It logged "Deleted 1 manga", "Reset 1 manga", "Refreshed 4 covers"; `sqlite3 <RUN>/core/data/core.db "SELECT count(*) FROM manga"` went 5 → 4, `library.list` kept the 4, and the `readingMode` metas went 1 → 0. Clear the database is destructive: run it only on a scratch core. Settings scrolls, so the cursor's row is always on screen. Read back the clear: `core.sh api storage.get '{}'` before and after (`cache` drops to 0, `downloads` stays), and `du -s -B1 <RUN>/core/data/covers <RUN>/core/data/downloads`. The covers of library manga stay in the folder.
