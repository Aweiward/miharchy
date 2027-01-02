# Migrate

Two flows over the view that opened them, as in Mihon: one manga, or a source migration of many. `migrateView.step` is the screen or the panel (scope `migrate-<step>`); `docs/agents/library.md` has the design.

## Sub-features
- One manga: `M` on a manga's detail. Steps `targets` (the target sources, two columns), `search` (one strip per source), `options` (a panel), then the target's detail opens. `M` on a row of the duplicates panel (`manga.md`) and Enter on a library check's merge start at `options`.
- Many: Browse's "Migrate a source" (`migrate.batch`: `from`, `select`, every manga selected), or `M` on a Library selection or the library check (from `targets`). Then `bulk` (the options), `match` (the review), `confirm`, `busy`, `done`.
- Target sources: global meta `miharchy.migrationSources`, a JSON list in search order, written by Enter on `targets`. `space` adds or removes, `J`/`K` and a drag reorder, `p`/`e`/`a`/`n` are the presets, `tab` changes the column. For manga of a source that is not installed, an installed one with its name starts first (`migrateView.suggestion`) and is saved there only once the list is reordered or a preset is picked.
- Options: `1` to `5` in `options`, `space` in `bulk`. Both write `miharchy.migrationFlags`. Tracks have no flag: they always go along, but a Komga or Kavita one only to its own source.
- Search: `i` inspects, `b` opens that source in Browse (`migrateView.browser`), `f` hides the sources without results, `/` searches another title.
- Review: `m` chooses a match by hand, `x` skips a row in place and takes it back, a click on either cover inspects that manga (`i` the match, else the old one), `M` and `c` migrate or copy one row at once, `tab` filters, `C` copies all, Enter migrates all once every search is over. `esc` asks before it stops.
- Human check: the review's searches are background ones, so a source that wants one answers `verification` at once and no window opens; the row is `blocked`. `v` or **Verify & retry** searches that source once in the open (`migrateView.verifyingId`), where core may open the verification window. The background search under way stops, and none runs until the check is over. Once it passes, every row that source blocked searches it again. In `search` the strip of such a source has the same button.
- Core writes each manga with one `manga.migrate` (`core/README.md`): whole or not at all.

## How to get to it (user POV)
Library, Enter on a manga, `M`, Enter, pick a result with `hjkl`, Enter, Enter. Or Browse, **Migrate a source**, Enter on the source, Enter, Enter, Enter, then Enter twice when the searches are over.

## Driving it with drive.sh
The seeded manga have no twin on another source. Use Eleceed: MangaDex and Weeb Central both carry it with chapters (MangaDex's "Solo Leveling" has none, and the pick then stops with the source's error). On the scratch core: `core.sh api extension.install '{"pkgName":"eu.kanade.tachiyomi.extension.en.weebcentral"}'`, then `source.search '{"source":"<id>","page":1,"query":"Eleceed"}'` on MangaDex (EN) (`2499283573021220255`) and Weeb Central (`2131019126180322627`), and `manga.refresh` both. Put the MangaDex one in the library and in a category (`manga.update '{"ids":[<id>],"inLibrary":true,"addToCategories":[<cat>]}'`), mark chapters 1 to 3 read and bookmark 2 (`chapter.update`), and set its `miharchy.readingMode` and `miharchy.notes` (`meta.set`, scope `manga`). A scratch core has no tracker login: write a track record for the old manga straight into `$RUN/core/data/core.db` (SKILL.md, miharchy-core).
```js
[
  [5000, function() { mangaDetail.openManga(<Eleceed's id>, false) }],
  [6000, function() { key("M") }],
  [1500, function() { log("targets", migrateView.targets.map(function(s) { return s.name })); grab("targets") }],
  [500, function() { key("Enter") }],
  [15000, function() { log("search", migrateView.search.groups.map(function(g) { return [g.source.name, g.state, g.items.length] })); grab("search") }],
  [500, function() { key("Enter") }],
  [12000, function() { log("options", [migrateView.step, migrateView.job && migrateView.job.target.id, migrateView.note]); grab("options") }],
  [500, function() { key("Enter") }],
  [6000, function() { log("after", [migrateView.step, mangaDetail.open]); done() }]
]
```
Read back: `core.sh api library.list '{}' | jq -c '[.mangas[] | {id, sourceId, categories, meta}]'` lists the target with the category, the reading mode and the notes, and no longer the old manga; `chapter.list` on the target has chapters 1 to 3 read and 2 bookmarked; `track.list '{"mangaIds":[<old>,<target>]}'` has the old record on both (the old manga keeps its own, as in Mihon).

Many: `root.run("migrate.batch")`, `key("Enter")` on the source in `migrateView.froms`, Enter on `select`, `targets` and `bulk`, then wait until `migrateView.settled` and log `migrateView.rows.map(function(r) { return [r.old.title, r.state, r.match && r.match.source.name] })`. Enter opens `confirm`, Enter migrates, and `done` has each row's `result`.

## After a move from Suwayomi
The crossed-id check: core's ids differ from the Suwayomi ids the move read. Move a seeded scratch Suwayomi into the scratch core (SKILL.md, Move from Suwayomi), then the steps above. Dump both servers before and after (every manga, chapter state, meta, track and category; `gql.sh` for the Suwayomi side) and `diff` the whole dumps: the Suwayomi must not change.

## Gotchas
- A click beside an open field keeps the field and runs (`MigrateView.leaveField`); a title in the `search` field starts no search without its Enter.
- `settle` blocks the panel's buttons for one double-click interval after it opens. Keys are not blocked.
- A view key or a launcher path while core migrates leaves Migrate open on `busy` (`MigrateView.close` refuses while `running`).
- A target that cannot be read keeps the step, with the reason in `migrateView.note`; log it.
- A single migration that succeeds closes the view and opens the target's detail. Read the target id from the options step (`migrateView.job.target.id`).
- Too narrow for the labels, a review row's buttons show an icon alone: find them by `command`, not by `text`.
- `grab()` runs after the step; a key in the same step shows in the capture.
