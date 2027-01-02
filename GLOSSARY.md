# Miharchy

Miharchy is a manga reader for Omarchy. It reads Keiyoushi extensions and shares a library with Mihon on a phone.

## Language

### Content

**Source**:
One website that serves manga, as exposed by an extension.
_Avoid_: site, provider

**Local source**:
The built-in source (id 0) that reads manga from a folder on disk: a folder per manga, a folder of images or a `.cbz` per chapter. Its manga are **local manga**.
_Avoid_: local library, offline source

**Extension**:
A Mihon-compatible package from an extension repo that provides one or more sources.
_Avoid_: plugin, addon, Mihon's extensions

**Extension repo**:
A third-party published index of extensions that the user adds by URL. Miharchy provides none, as Mihon provides none.
_Avoid_: store, registry

**Manga**:
One title from a source, with its metadata and chapters.
_Avoid_: entry, series, comic, title

**Chapter**:
One readable unit of a manga, made of pages.
_Avoid_: episode, issue

### Library

**Library**:
The set of manga the user follows.
_Avoid_: favorites, collection, shelf

**Category**:
A user-made group in the library. A manga can belong to several categories.
_Avoid_: folder, tag, shelf

**Read state**:
Whether a chapter is read, whether it is bookmarked, and the last page read in it.
_Avoid_: progress (alone), history

**History**:
The time-ordered log of chapters the user opened.
_Avoid_: recent, read state

**Update**:
A new chapter found for a manga in the library.
_Avoid_: notification, release

**Migrate**:
To move a library manga to another source: the new manga joins the library with the old one's categories, read state, tracks, custom cover and notes, matched by chapter number, and the old one leaves it. A target already in the library **merges**: it keeps its own state and gains what it lacks. **Copy** does the same but keeps the old one.
_Avoid_: move, transfer, switch source

**Target source**:
A source that Migrate searches for the new manga. The user chooses them and their order, and Miharchy remembers both.
_Avoid_: destination, new source

**Tracker**:
An outside list service, such as AniList or MyAnimeList, that keeps the user's reading status, chapters read and score per manga. The server holds the login.
_Avoid_: service, site, list

**Track**:
The link between a manga and its entry on one tracker, with that entry's status, chapters read and score.
_Avoid_: sync (the API names, bind and track record, stay in code)

**Library check**:
The screen that lists the problems in the library and leads to their fix. It is not one of the views.
_Avoid_: doctor, health, audit

**Problem**:
One thing the library check found about a library manga: its source is missing, its update failed, it has no chapters, its extension has an update, it duplicates another library manga, or it stalled. A dismissed problem stays hidden until it changes.
_Avoid_: issue, error, warning

**Stalled**:
A manga whose publication status is ongoing that got no new chapter for months.
_Avoid_: dead, abandoned, hiatus

**Download**:
A chapter stored on disk for offline reading.
_Avoid_: cache, offline copy

### Sync

**Backup**:
A Mihon-format `.tachibk` file that holds a library snapshot.
_Avoid_: export, dump

**Sync folder**:
A folder that both Mihon and Miharchy can reach, used to exchange backups.
_Avoid_: shared drive, cloud

**Phone backup**:
A backup that Mihon wrote into the sync folder.
_Avoid_: Mihon backup, auto backup

**Desktop backup**:
A backup that a sync writes into the sync folder for the phone to restore.
_Avoid_: export, miharchy backup

**Baseline**:
The last backup seen from one side: for the phone, the last phone backup ingested; for the desktop, the last backup exported. Each side has its own.
_Avoid_: sync base, snapshot, last backup

**Sync**:
An exchange of backups through the sync folder, which merges in both directions. It is started by the user, or by a new phone backup when the Settings row is on.
_Avoid_: restore, import (these mean one-way overwrite)

**Held**:
A sync that stopped before it changed anything, because the phone backup would remove much. The window applies it on request; the popup never does.
_Avoid_: paused, blocked

**Behind**:
The state of the phone when a desktop change that a restore would bring is still missing after three newer phone backups.
_Avoid_: stale, out of sync

**Sync health**:
What Miharchy knows about the phone's side of the sync: the age of the last phone backup, the last desktop backup the phone restored, the changes a restore would bring, and the changes the user must repeat by hand.
_Avoid_: sync status

**Restore**:
A one-way load of one backup file into the desktop library, as Mihon's restore does. It moves no baseline, so the next sync counts what it changed as desktop changes.
_Avoid_: import, sync

**Downloaded only**:
A mode in which the Library, a manga's chapter list, the reader and Updates show only what is on disk, for reading offline.
_Avoid_: offline mode

**Incognito mode**:
A mode in which reading leaves no trace: no read state, no history entry, no tracker progress.
_Avoid_: private mode

**Backup folder**:
The folder that holds the backups made by hand and core's automatic backups. It never is the sync folder.
_Avoid_: export folder

### Surfaces

**Reading card**:
A small image of the user's recent reading, in the theme's colors, made to save and share: chapters read in the last 7 days, manga in progress, the streak, and a few covers.
_Avoid_: stats, dashboard, wrapped, summary

**Streak**:
The number of days in a row, by local date, on which the user read at least one chapter, ending today or yesterday.
_Avoid_: run, chain

**Mark**:
Miharchy's item in the Omarchy bar, showing the unread update count and server status.
_Avoid_: icon, widget

**Popup**:
The small view under the mark, with recent updates and the sync button.
_Avoid_: panel, dropdown

**Window**:
The full Miharchy window, with the views and the reader.
_Avoid_: panel, client, app

**Peek**:
The window while it sits on Miharchy's own Hyprland special workspace, shown over the current workspace. The peek key shows and hides it. A new peek opens on the next chapter of the first manga in Up next; the next key moves it to the next manga there.
_Avoid_: scratchpad, overlay, quick read

**Up next**:
The ordered list of library manga that a peek offers, each with its next chapter. Miharchy works it out from read state, History and updates each time; the user never edits it.
_Avoid_: queue, reading list, series

**Catch-up**:
A limit on how many chapters of one manga a peek reads in a row. After that many, the reader stops at the transition page and offers the next manga in Up next.
_Avoid_: binge limit, session limit

**View**:
One screen of the window: Library, Updates, History, Browse or Settings. Exactly one view shows at a time.
_Avoid_: tab, page, mode

**Overlay**:
A screen that shows over a view and takes the keys until it closes: the manga detail, the reader, the download queue, the reading card and the rest. When several are open, only the top one takes the keys. A panel, such as the **reader settings panel**, is one kind of overlay.
_Avoid_: modal, dialog, sheet

**Pane**:
The strip beside the Library's cover grid that shows the manga under the cursor: its cover, details, a Resume button and its chapter list. It is a second manga detail, laid out narrow, and it takes the keys only after Ctrl+Right. It is not an **overlay**: the grid stays in view.
_Avoid_: sidebar, preview, split view

**Context menu**:
The small list that opens at the pointer on a right click, or from the keyboard with Shift+F10 or the Menu key, on a Library cover or a chapter row. It lists commands the window already has, each with its key, and runs one as that key would. It adds no action. It is an **overlay** while open.
_Avoid_: popup, dropdown, long-press menu

**Toolbar**:
The Library's top row: the category chips on the left, and on the right the search, Filter, Sort, Random, Reload, display and pane controls and a "…" menu. Each control runs the command its tooltip names, as its key does. Chips that do not fit are under "More". While manga are selected the **selection bar** takes its place.
_Avoid_: header, action bar

**Selection bar**:
The row that takes the **toolbar**'s place while manga are selected. It shows how many are selected and the bulk commands; a click runs the command's key. While a remove or a downloads delete waits for its confirm, it asks for that instead.
_Avoid_: action bar

**Docked panel**:
The sort and filter panel (`F`) shown in the **pane**'s column, over the pane, when the pane shows beside the grid at 1000 px or more. The pane keeps its state under it and returns when the panel closes. Under 1000 px, or with the pane off, the panel is the popup over the grid.
_Avoid_: sidebar, drawer

**Setup**:
The window screen that checks and prepares what Miharchy needs, one confirmed step at a time. It is not one of the views.
_Avoid_: onboarding, wizard, installer

**Reader**:
The surface that shows a chapter's pages over the window.
_Avoid_: viewer

**Reading mode**:
How the reader lays out pages: paged left-to-right, paged right-to-left, or webtoon (one vertical strip).
_Avoid_: layout, direction

**Crop borders**:
A reader setting that hides the plain margins around a page, on all four sides in paged mode and on the left and right in webtoon. The page file stays as it is.
_Avoid_: trim, whitespace removal

**Page cache**:
The page images miharchy-core has read from sources and keeps on disk, so a page read again needs no network. The pages used longest ago go first. It is not a **Download**: nothing in it is promised to stay.
_Avoid_: offline copy, preload

**Color filter**:
A color laid over the pages in one of Mihon's blend modes. Grayscale, inverted colors and brightness are separate reader settings. None of them change the page file.
_Avoid_: tint mode, overlay

**Auto levels**:
A reader setting that stretches a washed-out page so its darkest part shows black and its lightest part white. The page file stays as it is.
_Avoid_: contrast, enhance, filter

**Reader settings panel**:
The panel `s` opens over the reader: the manga's reading mode, then the reader's settings. It shows the same settings as the Settings view.
_Avoid_: reader menu, reader options

**Original pages**:
The reader showing each page as its file has it, with **Crop borders** and **Auto levels** off, until the user turns them back on or the reader closes. Nothing is saved.
_Avoid_: raw mode, uncropped view

**Transition page**:
The page the reader shows between two chapters: the finished chapter and the next one, with a warning when chapters are missing or cannot load.
_Avoid_: interstitial, chapter break

**Brand look**:
Miharchy's own colors and the Inter font. The **window** shows it by default, whatever the OS provides (ADR 0011).
_Avoid_: dark theme, default theme

**Omarchy theme**:
The active color theme of Omarchy. The **window** takes its colors, never its font, only when "Follow the Omarchy theme" is on.
_Avoid_: system theme, OS theme

**Any-OS rule**:
The **window** looks the same on any OS: it ships its colors and its font, and depends on the OS for neither (ADR 0011).
_Avoid_: portable mode

## Relationships

- An **extension** provides one or more **sources**. A **source** serves many **manga**.
- A **manga** in the **library** belongs to zero or more **categories**.
- Each **chapter** has one **read state**. Opening a chapter adds a **history** entry.
- **Sync** finds each side's changes against that side's **baseline**, merges them into the desktop library, then writes a new **backup** to the **sync folder**. Both **baselines** then move forward.

- Exactly one **view** shows at a time. Zero or more **overlays** stack over it, and the top **overlay** takes the keys.
- The **mark** opens the **popup**. The **popup** and the **mark** can open the **window**.
- Each **manga** has one **reading mode**, which defaults from its source.
- A **manga** has at most one **track** per **tracker**. Reading a **chapter** raises the chapters read on each of its **tracks**, never lowers it.

## Flagged ambiguities

- Mihon calls a manga an "entry" in places. Resolved: Miharchy says **manga**.
- "Sync" can mean live sync, as in SyncYomi. Resolved: in v1 **sync** means the backup exchange only, started by the user or by a new phone backup.
- "Page" means one image of a chapter. Resolved: a screen of the window is a **view**, never a page.
- "Default" is a category in core (id 0) and in Mihon's UI. Resolved: Default means a manga is in no **category**; it is never a user category, and the Library shows it only once user categories exist.
- "Base" first meant one backup shared by both sides. Resolved: each side has its own **baseline**, because the phone may never restore what the desktop wrote.
- "Stale" was proposed for a phone that ignores desktop backups. Resolved: the phone is **behind**; nothing on it is out of date by its own rules.
- "Health" was proposed for the library check. Resolved: **sync health** keeps "health"; the screen is the **library check**, and what it finds are **problems**.
- "Trip pack" was proposed for downloading the next chapters of many manga at once. Resolved: it is a **download** of the next chapters of a set of manga; no new term.
- "Queue" was proposed for the manga a peek offers. Resolved: it is **Up next**; "queue" stays with downloads.
- "Library" names both the set of manga the user follows and the view that shows it. Resolved: the **library** is the set; the Library **view** is the screen, written with a capital L.
- "Overlay" can mean the window over the current workspace. Resolved: that is the **peek**; an **overlay** is a screen inside the window, over a view.
- "Export" names the backup a sync writes. Resolved: it is a **desktop backup**, as "export" already means a one-way dump.
