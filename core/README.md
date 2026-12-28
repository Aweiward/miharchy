# miharchy-core

The service that replaced Suwayomi-Server (ADR 0009). ADR 0010 fixes its API, its database and its build. `docs/agents/server.md` says how it runs.

- `host/` is NanoYomi's extension host, as a library (see `host/README.md`).
- `server/` is the service: Ktor on `127.0.0.1:4591`, SQLite in `~/.local/share/miharchy/core/core.db`, and the host in the same JVM. Every request sends `Authorization: Bearer <secret>`, with the secret from `~/.config/miharchy/core.json`, which core creates with mode 600 on its first start. Its `url` is the one source of the port: `MIHARCHY_CORE_PORT` sets the port of a new file, and core stops if it differs from an existing one.

Build and test with JDK 21 or newer:

```sh
./gradlew installDist test
```

Run it without touching the real folders:

```sh
MIHARCHY_CORE_DATA=/tmp/core/data MIHARCHY_CORE_CONFIG=/tmp/core/core.json MIHARCHY_CORE_PORT=4599 \
  server/build/install/miharchy-core/bin/miharchy-core
```

miharchy-core is the only server since #373, and `stable` ships `core/` and `sync/`. `server/miharchy-core.service` is the user unit. Setup builds a copy of `core/` and `sync/` into `~/.local/share/miharchy/core-app` (its fingerprint covers both, build output pruned), installs the unit, waits for `core.json`, and offers the move (#385). After the move, or with nothing to move, it offers to stop and disable Suwayomi's `miharchy-server` unit; the package and the data stay. Setup on core installs no Suwayomi-Server. A rebuild restarts a running core.

## Extension repos (#364)

- A repo is its `index.json`, which lists each extension's `jarUrl`, `iconUrl` and the repo's `signingKey`. Keiyoushi's `index.min.json` is now a stub that lists only "Outdated App" entries, so core reduces any address the user pastes (the folder, `index.min.json`, `repo.json`, `index.pb`, `index.json`) to the folder and reads `index.json`.
- The signing key is pinned when the repo is added, and copied into each installed extension's `extensions/<pkg>.json`. A repo whose key changes is refused, and each jar loads only with the key it was installed with.
- An update writes `<pkg>-<versionCode>.jar`, a new name, loads it, unloads the source ids it dropped, and only then deletes the old jar.

## Browse (#365)

- A listing writes each manga into Mihon's `manga` table, so every manga has a core id before the user opens it. A listing never overwrites details a refresh loaded.
- `manga.refresh` matches chapters by URL, so read state survives. A source that returns no chapters is an error and changes nothing.
- `manga.setCover { id, path }` copies an image file (an absolute path, up to 32 MB) to `covers/custom/<id>`, as Mihon keeps a custom cover, and answers `{ manga }`; a file that is no image is `invalid`. `manga.resetCover { id }` drops it, so the source's cover shows again (#437). A custom cover names its grid file and its cover URL (`?v=`) by its time, so no image cache shows an old one; a refresh, a library update and `cache.clear` keep it.
- A source that opens a WebView fails with the kind `webview`, because `Protocol.out` is never set in core. A Cloudflare challenge fails with `cloudflare`, unless FlareSolverr passes it.
- `source.setCookies { source, url, userAgent, cookies: [{ name, value, domain, path, expires, secure, httpOnly }] }` takes a WebView login (#98, `native/webview/`) and answers `{ stored }`. It keeps the cookies of `url`'s registrable domain (`www.site.com` takes `site.com` and `auth.site.com`), each set on its own domain through the host's `setCookies`, so a login that went through a subdomain keeps its host-only cookies there. A cookie with `expires` (ms) goes to `cookies.txt` and survives a restart; one without lives for this core run. `userAgent` becomes the override for the registrable domain (`setUserAgent`, `useragents.txt`), since a `cf_clearance` works only with the user agent that earned it.
- FlareSolverr (#361, `FlareSolverr` in the host's `Network.kt`): with `flareSolverrEnabled` on, a challenged GET goes to the solver at `flareSolverrUrl` (`request.get`, 60 s). Core reads the three keys on each challenge, so a change works at once.
  - The solver's cookies go into the host's cookie jar and its user agent becomes the site's override, both kept on disk. Core then sends the request again. On a site that accepts them, the reply is the site's own, with its status and content type, and later requests skip the solver.
  - When the site still challenges, the solver's page stands in, if `flareSolverrAsResponseFallback` is on: its status, and its content type or `text/html` (FlareSolverr 3.5.2 sends no headers). Manganato is such a site: Cloudflare there also checks the TLS fingerprint, so every challenged request costs a solve, about 12 s.
  - One solve runs at a time. A request that waited first tries the stored cookie. GET only; another method, a solver that fails or one that is off reports `cloudflare`, and the reason goes to core's log.

## Local source (#374)

- Source `0`, "Local source", language `other` (Mihon's), is first in `source.list`. `Local.kt` answers it for `Browse`, which sends every op of source 0 there and the rest to the host. The host is not changed.
- The folder is the `localSourcePath` setting, read on each call; blank means `<core data>/local`, which core creates at start. Core never creates a folder the user set, and a missing one lists nothing. Core never writes into it.
- A manga is a folder directly in it (its `url` is the folder name). A chapter is a sub-folder of images or a `.cbz`/`.zip` in it (its `url` is `<folder>/<file>`), so backups and the phone sync match Mihon's. RAR, 7z and EPUB are not read.
- Popular sorts by folder name, Latest puts the newest folder first, Search matches the folder name; one page, no filters. Details come from `ComicInfo.xml` (`Series`, `Writer`, `Penciller`, `Summary`, `Genre`, `PublishingStatusTachiyomi`), then `details.json`, then the folder name; a file that is broken counts as missing. A `.cbz`'s own `ComicInfo.xml` can name a chapter (`Title`) and number it (`Number`); other numbers come from `ChapterRecognition`. Chapters list newest first: the number descending, then the name in natural order descending. The date is the file's modification time.
- Pages are the images of a chapter in natural order (`2.jpg` before `10.jpg`). The cover is `cover.*` in the manga folder, else the first page of the oldest chapter. Its stored `thumbnailUrl` ends in `?<mtime>`, so a changed cover fetches again.
- Images are read as bytes by `Local`, never through the host's `download`, which deletes the file it returns. The user's files are never touched; covers cache in core's covers folder as for other sources.
- Every manga and chapter `url` is untrusted (backups, the sync): a path is resolved with `inside()` and one that leaves the local folder is `invalid`. `ComicInfo.xml` is parsed with DOCTYPEs refused, so no entity is read.
- A manga whose folder is missing fails its refresh with `notFound` before anything is written, so its chapters and read state stay. The library update skips it (counted as skipped, not failed). Auto-download queues nothing for source 0, and `download.enqueue` drops its chapters with no error.
- `Move` sets `localSourcePath` to Suwayomi's `<root>/local` when core's setting is blank and that folder holds a sub-folder.

## Library (#366)

- The library is the manga with `user_favorite_at` set. Listings also store manga outside it, and History keeps those too.
- A `lastPageRead` write stamps History (`history.read_at`). A plain mark-read does not, and neither does mark-unread's reset to page 0.
- Category 0 is Default: it is never renamed, moved or deleted, and a manga in no category is in it. Category ids are never reused.
- Id lists go to SQLite as one JSON parameter (`json_each`), so a whole library fits in one call.
- `library.texts` gives what only the window's library search reads: each library manga's `description`, `notes`, `nextUpdate` (ms, null when unknown) and `fetchInterval`. The window asks when a search opens, so `library.list`, which start-up waits for, stays as it was.
- `meta.get` takes one query `{ scope, owners?, keys? }` or several as `{ queries: [...] }`, answered in order. The window loads a manga's own choices with the global ones this way (#378).

## Downloads (#367)

- Chapters go to `<data>/downloads/<source>/<manga>/<chapter>.cbz` with Mihon's names (`DownloadProvider`, `DiskUtil.buildValidFilename`): FAT's forbidden characters become `_`, and a name fits 240 bytes. A second chapter with the same name gets Mihon's `_<md5(url) 6>` suffix. The folder is the `downloadsPath` setting, or `<data>/downloads` when it is blank (below).
- A change of `downloadsPath` moves the downloads (#429). `Downloads.moveTo` runs in `settings.set`, and `settings.set` answers at once. It refuses (`invalid`, none of the request's keys stored) a folder that exists and is not empty, a folder inside the current one or around it, and a move while one runs. A value that resolves to the current folder is a plain store. The other keys of the request are stored as always, and `settings.get` answers the old text until the move ends.
  - The queue stops, and a download on its way is cancelled as `download.stop` does it. While the move runs, no download starts: `download.start` and auto-download only queue, and `download.delete` is refused. Core copies each downloaded chapter by its stored path (any other file in the folder is the user's and stays) to the same relative path under the new folder, then stores the setting, swaps the folder and deletes the originals, the empty sub-folders of the old folder and the old folder when it is empty (never the default `<data>/downloads` itself, and never a file it did not copy). The queue then runs again if it ran before. A copy, not a rename, so another disk works and a failure can be undone.
  - A failure (a full disk, a file that cannot be read) deletes the copies and the folders the move made, keeps the old folder and the old setting, and runs the queue again.
  - The status has `move`: `null` until a move runs, then `{ state: "moving" | "done" | "failed", done, total, from, to, error, startedAt }`, counting files; `error` is null unless `failed`, and `startedAt` (ms) tells a client this move from the last one. It stays until the next move or a restart. A crash in the middle of a move leaves the copies in the new folder and the old setting, so the next try at that folder is refused as not empty.
  - Migration `0007-downloads-path.sql` clears a `downloadsPath` stored before #429. Until then core stored it but always used `<data>/downloads` (the move from Suwayomi also copied Suwayomi's value), so blank is what core really used.
  - The start-up sweep deletes `*.cbz.part` only, because the folder may be the user's own. A Move from Suwayomi (`move.start`) ignores Suwayomi's `downloadsPath` setting, which is where its files are read from, and copies into core's current folder.
- `chapter.download_path` holds the file's path, set once the `.cbz` is complete, so `isDownloaded` and `downloadCount` are SQL. A file deleted outside core still counts as downloaded; the reader then reads from the source.
- Several sources download at once, up to `parallelSourceLimit` (default 5, 1 to 10), one chapter of each at a time. A chapter fetches up to `parallelPageLimit` pages at once (default 5, 1 to 15) and writes them in page order into a `.part` file that is moved into place; a page waits in a temporary file, not in memory. A changed limit counts from the next chapter that starts. A restart drops `.part` files and finds the queue stopped.
- Every route answers with the status `{ state: "STARTED" | "STOPPED", queue }`, each item with Suwayomi's `state`, `progress`, `tries`, `chapter` and `manga` plus core's `error { kind, message }`, which keeps why a download failed. `download.reorder` moves one item (`{ chapterId, to }`) or sets the whole order (`{ order }`): ids that left the queue are skipped, and queued ids the order leaves out follow it in their order. `download.startNow` (`{ chapterId }`) queues the chapter if needed, puts it first and starts the queue; the chapter its source is on goes back in line, and so does the last one downloading when every place is taken. `download.delete` adds `chapters: [{ id, isDownloaded }]` to the status. The `downloads` topic sends the whole status on each change.
- An enqueue starts the downloader, which stops when nothing is left to try. A failed chapter stays in the queue as `ERROR` and does not hold up the next one. Enqueue it again to retry; it keeps its place and its tries.
- `chapter.pages` and `GET /api/page/...` read a downloaded chapter from its `.cbz`, with no network.
- `extension.list { cached: true }` answers from the repo indexes core already holds and fetches only one it has none of, so the library check, which loads each time Settings shows, does not reach the network each time (#394).
- `chapter.list` also takes chapter `ids`, for the window's delete-after-read rules (`Downloads.autoDeleteQuery`). `unread: true` keeps unread chapters only, and `since` (upload time in ms) the ones uploaded after it: the bar mark's poll reads only those each minute (#386).

## Update runs (#368)

- `update.start { categories? }` fetches new chapters for the library, through the same refresh as `manga.refresh`. With category ids it takes every manga in them (Default is `0`, the manga with no category); with none or `[]` it takes Mihon's rule: the INCLUDE categories, or the UNSET ones when none is, and never a manga in an EXCLUDE one. Both forms then skip what Suwayomi's skip filters skip: `ONLY_FETCH_ONCE`, unread chapters, not started (initialized, no read time and no read chapter), completed.
- The skip filters and the schedule are the window's global metas, `miharchy.excludeUnreadChapters`, `miharchy.excludeNotStarted`, `miharchy.excludeCompleted` (`"true"` or `"false"`, default on) and `miharchy.globalUpdateInterval` (hours, default 12, `0` off), which the Settings rows write (#385). Core runs the whole library when the interval has passed since the last run, or since its start when there was none, so runs happen while the window is closed.
- Every route answers with the status `{ isRunning, stopped, finishedJobs, totalJobs, skippedMangasCount, lastUpdateTimestamp, failed: [{ mangaId, title, source, kind, message }] }`, with `lastUpdateTimestamp` in ms, kept in the global meta `miharchy.lastUpdateTimestamp`. `source` is the source's display name, or its id when it is not installed. `failed` is kept in the global meta `miharchy.lastUpdateFailed`, so it survives a restart; the next `update.start` clears it. A manga the skip filters leave out never runs, so it never fails. `update.start` adds `started`, false when a run was already going. A stop keeps the run's counts and reasons until the next start, with `stopped` true. A failed manga counts as finished and does not stop the run. The `updates` topic sends the whole status on each change.
- Up to 5 sources update at once, one manga at a time per source. A run fetches chapters only, and details too (`Browse.refresh(id, details)`, sent to the host as `needsDetails`) when `updateMangas` is on, or for a manga that is not initialized or has no cover (Mihon's `LibraryUpdateJob`). With `details` false the source's reply never overwrites the stored details, and the cover stays. `manga.refresh` always fetches them, and so does the local source (it reads the disk anyway).
- Auto-download (#424, `AutoDownload.kt`): when a refresh (an update run or `manga.refresh`) adds chapters to a library manga and `autoDownloadNewChapters` is on, core queues them, oldest first, and starts the downloader. The rules are Suwayomi v2.4.2366's `Chapter.downloadNewChapters`:
  - A manga's first fetch queues nothing. A phone sync, a restore or the move never queues anything.
  - The category rule is the update rule over `includeInDownload`: INCLUDE categories, or UNSET ones when none is INCLUDE; EXCLUDE wins; no category is Default (0).
  - `excludeEntryWithUnreadChapters` (on by default) skips a manga with an unread chapter that is not new.
  - `autoDownloadIgnoreReUploads` drops a new chapter numbered below the newest chapter before the refresh, and an unnumbered one.
  - Of new chapters with the same number, one is queued: the first new chapter's scanlator, else the first. Unnumbered chapters stay apart.
  - There is no limit setting (Suwayomi's `autoDownloadNewChaptersLimit`). A failed queue write is logged and never fails the refresh.

## Trackers (#371)

- The clients are Mihon's, ported under `server/src/main/kotlin/eu/kanade/tachiyomi/data/track/` (Apache-2.0, each file names its Mihon source): MyAnimeList 1, AniList 2, Kitsu 3, Shikimori 4, Bangumi 5, MangaUpdates 7, MangaBaka 11. MyAnimeList, AniList, Shikimori and MangaBaka use Miharchy's registered apps, and their OAuth login ends on `https://aweiward.github.io/miharchy/oauth-callback.html`. The others use Suwayomi's registered apps and end on `https://suwayomi.org/tracker-oauth`, which forwards nowhere without Suwayomi's `state`. On both pages the address is the callback the user pastes back.
- `tracker.list` gives `{ trackers: [{ id, name, isLoggedIn, authUrl, scores, statuses: [{ value, name }], supportsReadingDates, supportsPrivateTracking }] }`. `authUrl` is null once logged in, and for the username and password trackers (Kitsu, MangaUpdates). A PKCE tracker keeps one `authUrl` until its login ends.
- `tracker.login { trackerId, callbackUrl }` or `{ trackerId, username, password }` gives `{ tracker }`. A refused login is `invalid`; `unauthorized` stays core's own secret. `tracker.logout { trackerId }`.
- `track.search { trackerId, query }` gives `{ results: [{ remoteId, title, totalChapters, trackingUrl, coverUrl, summary, publishingStatus, publishingType, startDate, score }] }`. Core keeps the last 500 results in memory, and `track.bind { mangaId, trackerId, remoteId, private? }` takes the title and chapter count from them.
- `track.bind { mangaId, recordId }` copies an existing track onto another manga, as Suwayomi's `bindTrackRecord` does for Migrate: every field but its id and manga, replacing that manga's own track on the same tracker. It calls no tracker, so it needs no login.
- A track is `{ id, mangaId, trackerId, remoteId, libraryId, title, status, score, displayScore, lastChapterRead, totalChapters, remoteUrl, startDate, finishDate, private }`, dates in ms, 0 for none. `track.bind`, `track.update { recordId, status?, lastChapterRead?, scoreString?, startDate?, finishDate?, private? }` give `{ track }`; `track.unbind { recordId }` drops core's record and keeps the entry on the tracker. `track.list { mangaIds }` gives `{ tracks }`.
- Bind, update and progress follow Suwayomi's `Track.kt`: a bind takes the tracker's own entry, then moves it to the highest read chapter and to the first read time. `track.progress { mangaIds }` reads each track fresh and pushes the highest read chapter when it is above the tracker's, giving `{ tracks, failed: [{ recordId, kind, message }] }`. `track.refresh { mangaIds }` (#438) copies each logged-in tracker's status, score, chapters read and dates into its track, and never changes a chapter's read state; it gives the same reply. With the `refreshTracksOnUpdate` setting on, a library update runs it for each manga whose chapters it fetched.
- Logins and tokens live in `tracker_pref` in core.db, in core's owner-only data folder. No reply, topic or error carries a token, a code or a password; a tracker's unreadable reply is reported as "an unexpected reply", because a decode error quotes it. Each tracker runs one call at a time, so a token refresh never races another.
- ponytail: no rate limiters; a big `track.progress` can meet a tracker's limit, and each refused track shows in `failed`.

## Sync and backups (#369)

- `server/` uses `sync/`'s merge and Mihon backup classes through a Gradle composite build (`includeBuild("../sync")` in `settings.gradle.kts`, ADR 0010). `sync/` is a library only; its Suwayomi helper is gone (#373). `sync/`'s newer `kotlin-stdlib` stays out of core, so core runs on the host's. A build of `core/` needs `sync/` beside it.
- `Sync` holds no extension host and no tracker client, so a sync or an import never contacts a source or a tracker. Merge rules: ADR 0002. Applying them: ADR 0004's "On miharchy-core".
- `sync.run { folder?, dryRun?, apply? }` runs the sync, and the reply is `sync/`'s `Summary`. Without `folder`, it reads global meta `miharchy.syncFolder`. The merge, its apply and the export for the phone run in one transaction. The baselines, `pre-sync.tachibk` and `pending-since` move only after it commits. They live in `sync/` in core's data folder. A hold or a dry run writes nothing.
- `backup.export { folder, categories?, chapters?, tracking?, history? }` writes `miharchy-backup-<UTC>.tachibk` and gives `{ file }`. Each part is on unless it is `false`. The sync folder is refused with the message Settings shows (`backupRefusal`).
- `backup.import { file }` restores a Mihon or Suwayomi backup as Mihon's restore does and gives `{ manga }`, the number of manga in the file. An unknown manga comes in whole. A known manga keeps its own data and gains read and bookmarked chapters (OR), higher last pages, newer history and the backup's tracks (chapters read never lower). A non-empty category list replaces the manga's categories, by name. Notes come in only on a manga core did not have. Source names merge into meta `miharchy.sourceNames`. Tracks on trackers core lacks stay out.
- Notes are manga meta `miharchy.notes`, as the window writes them. `manga.user_notes` stays unused.
- One run of the three routes at a time; another answers `invalid` "A sync is already running."
- `sync.health { folder? }` gives `sync/`'s `Health` (every field, nulls too). `backup.check { file }` or `{ preSync: true }` gives `{ file, missingSources, missingTrackers }`, as Mihon's `BackupFileValidator`: the backup's sources core has not installed, and the trackers core has but is not logged in to. `preSync` names `pre-sync.tachibk` in core's state folder, the library before the last sync, so the window's Undo restores it with `backup.import` (#384). Both read only and take no lock.

## The page cache

- `PageCache.kt` keeps the page images core reads from a source in `<core data>/pages`, as Mihon's `ChapterCache` does: at most `PAGE_CACHE_BYTES` (512 MiB), the page used longest ago deleted first. A page's name is a hash of its source and its page-list entry, so a new image URL is a new page. Two requests for one page share one fetch. A page that is no image, or a JPEG, PNG or WebP that is cut short, is served and never kept, so a retry fetches it again. A cut GIF, AVIF or JXL is caught only when the source sends its length. Local manga and downloaded chapters never enter it.
- The page list itself is in memory only (50 chapters). After core restarts, opening a chapter asks the source for its list again; a source that signs its image URLs anew then gets its pages fetched again too.
- After each page the reader asks for, `PageFill` fetches the rest of that chapter into the cache, outward from that page: one page at a time, none while the reader waits for one. It stops at half the cache for one chapter, 30 s after the last page asked for, or on a failure. The window holds no more pages for it.
- The downloader reads the page cache and never writes to it: a long queue would push out the chapters being read.
- A reader in incognito mode asks for `GET /api/page/<chapter>/<index>/private`, and `ReaderView` gets no pages ahead. Core serves a page it already holds; one it has to fetch stays in memory only (at most `PRIVATE_PAGE_BYTES`, 32 MiB), and the host fetches it with no HTTP cache. `chapter.pages { id, private: true }`, and a private page's page list and image URL, mark every source request `no-store` while they run, so a source's HTTP cache holds none of them. `page.forget` drops those pages when the reader closes, and 10 minutes without a page drops them too.

## Settings and automatic backups (#375)

- The server settings are `window/Settings.js`'s server rows. Core keeps each one as global meta `miharchy.<key>`, a string such as `"true"` or `"12"`, beside the window's own Settings rows. `Settings.kt`'s `SETTINGS` table lists each key with its default, its rule and whether core acts on it. A missing value, or one the rule refuses (`meta.set` writes anything), reads as the default.
- `settings.get` gives `{ settings: { key: value }, unapplied: [key], localFolder }`, values typed as `Settings.js` holds them; `localFolder` is the absolute folder the local source reads. `settings.set { settings: { key: value } }` checks every key and value first, stores none on a refusal (`invalid`), and gives the same reply. A backup folder must exist and must not be the sync folder.
- `unapplied` names the keys core stores but does not act on yet: none now. There is no `downloadAsCbz`: core always writes `.cbz`.
- `cache.clear` deletes the cached covers of manga outside the library and every page in the page cache, and gives `{ freed }` in bytes. Library covers stay, as Suwayomi keeps its downloaded thumbnails, and so does a cover being written.
- `storage.get` gives `{ downloads, cache }` for Settings' storage rows: bytes of the files under the downloads folder and of the covers and pages `cache.clear` would delete. The window cannot know core's data folder, so core measures it.
- Automatic backups (`Backups.kt`) run in core, so they run while the window is closed. They follow `backupInterval` (days, 0 off) at `backupTime`, local time, as Suwayomi's schedule. A slot missed while core was off runs on the next minute's tick and counts as that slot. The time the timer first saw backups on is kept in meta `miharchy.autoBackupSince`, so a machine that is off at every slot still gets its first backup. The last run is meta `miharchy.lastAutoBackup`, written only once the file exists.
- They go to `backupPath`, or `<core data>/backups` when it is blank, as `miharchy-auto-<UTC>.tachibk`, with the parts the `autoBackupInclude*` rows choose. After each, core deletes `miharchy-auto-*` files older than `backupTTL` days (0 keeps all), by file time. It never touches another file. A run that a sync holds up waits for the next tick. A refusal (the sync folder, a missing folder) logs once until it changes.
- `backup.export` without `folder` uses the same folder, and without parts the same include rows.

## Move from Suwayomi (#372)

- `move.start { serverConfig, serverRoot, helperSync? }` moves a v1.1.1 install into core as a job, and `move.status` follows it: `{ state: "idle" | "running" | "done" | "failed", step, report, error }`. `serverConfig` is the path of Suwayomi's `server.json`, `serverRoot` Suwayomi's root folder (`~/.local/share/miharchy/suwayomi`), and `helperSync` the sync helper's state (`~/.local/share/miharchy/sync`). The paths have no defaults, so a test or a scratch core never reads the real install. Setup's move step sends it with the real paths and follows `move.status` (#385). A finished move's report is kept in meta `miharchy.moveReport`, so `move.status` still answers `done` after a restart; Setup then offers no second move, which would write Suwayomi's values over core's.
- The move only reads Suwayomi. In order: the extension repos and installed extensions; the library from a Suwayomi backup with every part on and no server settings (`backup.import`); the categories' update and download choices and each manga's last chapter fetch (`chaptersLastFetchedAt`, for the library check), which a backup does not carry; every global, manga and category meta; the server settings; the downloads; the helper's baselines.
- Ids become core's: a manga by source and URL, a category by name (Default is 0 on both). The global meta `miharchy.defaultCategory` holds a category id, so it is mapped too. Core's own metas (`miharchy.lastAutoBackup`, `miharchy.autoBackupSince`, `miharchy.lastUpdateTimestamp`) are never overwritten.
- Each setting goes through `settings.set` on its own, so a value core refuses skips that row only. `downloadsPath` is not copied: it is where Suwayomi keeps its files, and a copy would move core's downloads there. Suwayomi's `globalUpdateInterval` is a float of hours; core takes it as whole hours.
- A downloaded chapter is found at Suwayomi's path (`DirName.kt` at v2.4.2366): `<downloadsPath or root/downloads>/mangas/<source>/<manga>/<scanlator>_<chapter>`, a `.cbz` or a folder of pages, with Mihon's filename rules. A `.cbz` is hard-linked into core's downloads folder (copied across disks); a folder is zipped, into the downloads folder as it is when the move runs. Pages are image entries only, so Suwayomi's `ComicInfo.xml` is no page.
- The helper's `phone-baseline.tachibk`, `desktop-baseline.tachibk` and `pending-since` are copied only where core has none, so the first core sync is not a first sync.
- What cannot move (a repo that fails, a refused setting, an unreadable download, metas of manga outside the library, a category id core cannot map, which makes `miharchy.defaultCategory` "ask") goes into `report.skipped`, and the rest goes on.
- A run again is safe. The library merges as `backup.import` does and never loses read state. Metas, settings and category choices take Suwayomi's values again, and chapters core already has downloaded stay. With Suwayomi unchanged, a second run gives the same database.
- A sync running at the same time makes `backup.import` refuse, and the move fails with that message; start it again after the sync.
- A Suwayomi backup holds the library only: History of manga outside the library does not move.

## Known limits

- On JDK 26 and later, Keiyoushi's library sets a `final` field by reflection, and the JVM warns that a future release blocks it unless `--enable-final-field-mutation=ALL-UNNAMED` is set. JDK 21 refuses that flag, so the launcher cannot pass it to every JDK yet.

A new table or column is a new file in `server/src/main/resources/db/`, added to `Database.MIGRATIONS`. Never edit a migration that has shipped.
