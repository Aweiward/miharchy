# Browse and add

Browse (key `4`): installed sources, a source's popular/latest/search lists, the manga detail overlay, and adding to the library.

## Sub-features
- Sources screen (`Tab` toggles Extensions; `l` opens the languages panel; `/` global search). The list is `browseView.sourceRows`, grouped as Mihon's `SourcesScreen`: Last used (the source last opened, global meta `miharchy.lastUsedSource`; it also keeps its own place), Pinned, then each language. `p` pins or unpins the source under the cursor (global meta `miharchy.pinnedSources`, a JSON list of ids); the cursor follows it. The cursor indexes `sourceRows`, not `src.sources`.
- Languages panel (`l` on Sources, scope `sources-languages`, Mihon's `SourcesFilterScreen`): every language of the installed sources, enabled ones first; under an enabled language its sources, hidden ones last. `Enter`/`Space` (or one click) turns a language on or off (global meta `miharchy.enabledLanguages`, a JSON list, default `["all","en"]`) or hides or shows one source (`miharchy.disabledSources`); the cursor follows the row as it re-sorts. `Esc`/`l` closes. Sources and global search take only enabled sources (`Browse.enabled`); Sources adds the local source whatever the languages. Extensions keep their own `l` (English or every language).
- Local source (id `"0"`, lang `"other"` in `src.sources`): always in Sources under "Other", never in global search, the languages panel or Migrate. Its folder is the Settings row "Local manga folder" (setting `localSourcePath`); an empty popular or latest listing shows "No local manga" with that folder (`browseView.localFolder`). Core serves it (#374): fixtures go in `$RUN/core/data/local` (a folder per manga, a chapter folder of PNGs or a `.cbz`); a missing manga folder fails the refresh with "The folder X is not in the local manga folder", and the chapters stay; the detail has no `d`, `U` or `x`. The text row is driven as `key("Enter")` on it, `keyRoot.Window.window.activeFocusItem.text = "<path>"`, `key("Enter")`; read back `core.sh api settings.get '{}' | jq -c '.settings.localSourcePath'`. Point it at a folder in your run dir, never a real one. Build fixtures there (a folder per manga with `cover.jpg` and `details.json`, a chapter folder of PNGs, a `.cbz` with `ComicInfo.xml`); opening, adding and reading a local manga is the same path as any source.
- One click on a source opens it, as `Enter` does; the sources stay at the left of its covers.
- Saved searches: `s` on a source saves the search and filters showing under a typed name (with neither it says "Nothing to save"; global meta `miharchy.savedSearches`), `b` lists them (`Enter` runs one, `x` then `y` deletes it). The driver sets the focused field's text, then `key("Enter")`.
- Feed (screen `feed`; `e` on the Library, or the Feed tab): one strip of covers per source or saved search added with `a` (on a source, or on a saved search), in global meta `miharchy.feed`. `hjkl` move, `Enter` opens, `r` reloads, `x` then `y` removes the strip, `Esc` goes to Sources.
- The source toolbar also has "Hide in library" (meta `miharchy.hideInLibrary`) and the display mode (comfortable, compact, list; meta `miharchy.sourceDisplay`), both by click only.
- Source grid: `p` popular, `n` latest, `/` search, `hjkl` move, infinite scroll.
- Global search (`/` on Sources, screen `global`): one row per enabled source, pinned sources first (Mihon's `SearchViewModel`). `p` searches the pinned sources only, or every source again (for the window's life, as Mihon keeps it per screen; Mihon starts on pinned only, Miharchy on every source since no one has pins yet). `F` shows only the sources that finished with results, or every source again (global meta `miharchy.globalSearchHasResults`, as Mihon keeps `globalSearchFilterState`); `hjkl` and Enter walk the rows shown (`browseView.globalShown`). The filters on show at the right of the query line.
- Source filters (`F` on a source, scope `source-filters`): `j`/`k` move, `Enter`/`Space` toggles a checkbox, cycles a tri-state, opens a group, select or sort, picks an option, or opens the text field; `a` applies, `x` resets, `Esc`/`F` closes. Applying always runs `source.search` (core passes filters only there), keeping the query of a search already showing. Panels live in `browseView.filterPanels` per source id until core's config changes.
- Source settings (`S` on the sources screen or a source, only when the source is configurable (`isConfigurable` from core, `configurable` in the window), scope `source-settings`): each change saves at once with `source.setSetting`; closing it over a source after a saved change reloads the listing.
- Detail overlay: `a` add/remove library, `c` categories, `t` tracking, `M` migrate, `Enter` read; `i` fetch interval and `e`/`E`/`S`/`C` cover (`manga.md`).
- Open in WebView (#98, `W` on Sources or a source, command `source.webview`; a source with no `baseUrl` says it has no website to open): runs `$HOME/.local/share/miharchy/native/miharchy-webview <baseUrl>` (built by Setup's "WebView login" step; needs `qt6-webengine` and `cmake`), reads the one JSON line it prints on close (`{url, userAgent, cookies}`; the window needs only `userAgent` and `cookies`) and sends `source.setCookies`; core keeps cookies of the site's registrable domain. `browseView.webviewNote` says the outcome. A verify run's `HOME` is `$RUN/home`, so a stub helper there stands in for the real Qt WebEngine window. Run on 2026-12-12 on MangaDex (EN): without a helper the note read "Open in WebView needs the WebView helper. Build it with the Setup step \"WebView login\"."; with a stub that logs its argument and echoes one `.mangadex.org` cookie it read "Saved 1 cookies for MangaDex (EN)." and the stub got `https://mangadex.org`. Core has no route that lists cookies; `window/tests/webview.test.js` pins the parsing.

## How to get to it (user POV)
Press `4`, pick a source with `j`/`k`, `Enter`.

## Driving it with drive.sh
```js
[
  [3000, function() { key("4") }],
  [3000, function() { browseView.sourceCursor = browseView.sourceRows.findIndex(function(s) { return s.name === "MangaDex (EN)" }); key("Enter") }],
  [9000, function() { log("popular", browseView.listing.items.length); grab("source-grid") }],
  [500, function() { key("Enter") }],
  [9000, function() { log("detail", [mangaDetail.detail.manga.title, mangaDetail.detail.chapters.length]); key("a") }],
  [3000, function() { log("inLibrary", mangaDetail.detail.manga.inLibrary); grab("detail-added") }],
  [300, function() { done() }]
]
```
Read back: `core.sh api library.list '{}' | jq -c '[.mangas[] | {id, title}]'` lists the manga; the logged `inLibrary` is true. Run it on `core.sh seed` alone: a popular manga already in the library would make `a` remove it, so press `l` past those before `Enter`.

Filters and settings. Move to a row by label, not by count; a group or list adds rows when open:
```js
[
  [3000, function() { key("4") }],
  [3000, function() { browseView.sourceCursor = browseView.sourceRows.findIndex(function(s) { return s.name === "Weeb Central (EN)" }); key("Enter") }],
  [10000, function() { key("F") }],
  [4000, function() { key("Enter"); key("j"); key("j"); key("j"); key("j"); key("Enter") }],   // open Sort, pick option 3
  [500, function() { log("rows", browseView.panelRows.map(function(r) { return r.mark + " " + r.label + " " + r.detail })); key("a") }],
  [12000, function() { log("applied", [browseView.listing.filters, browseView.listing.items.map(function(m) { return m.title })]) }],
  [300, function() { grab("filtered") }],
  [300, function() { done() }]
]
```
A text row: `key("Enter")` on it, then `keyRoot.Window.window.activeFocusItem.text = "..."` and `key("Enter")`. Settings: `key("S")` on the sources screen, same rows; read back with `core.sh api source.settings '{"source":"<id>"}' | jq -c '[.settings[] | {key, type, value}]'` (`value` is a list for a `multi` row, a bool for a `switch`). Compare titles with `core.sh api source.search '{"source":"<id>","page":1,"query":"","filters":[...]}' | jq -c '[.mangas[].title]'`, the filters as `browseView.listing.filters` logged them. Weeb Central needs `core.sh api extension.install '{"pkgName":"eu.kanade.tachiyomi.extension.en.weebcentral"}'` first.

## Gotchas
- Setting `sourceCursor` directly is the one allowed setter (picking a row by name); navigation keys are tested elsewhere.
- A Cloudflare source shows "This source sits behind Cloudflare" (press `W`, or turn FlareSolverr on); a login source "This source needs a WebView" (`Model.BLOCKED`).
- A manga opened from a source refreshes from the source once (network).
- `grab()` is asynchronous: a key sent in the same step can land before the capture. Grab in a step of its own.
- A filter change addresses the server's full list by position, headers and separators included; a wrong kind at a position fails with "Expected ... state change at position N".
- MangaDex's "Filter original languages" setting also filters popular and latest, so it is the observable one for settings. Weeb Central has filters but no settings.
- Parallel agents share the session scratchpad: keep helper scripts under your own run's folder, never at a shared name like `scratchpad/g.sh`.
