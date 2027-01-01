# Miharchy README and Showcase Site Refresh Spec

Spec for refreshing `README.md`, `site/index.html`, `site/img/*.webp`, `site/banner.png`, `site/tools/`, and the linked `docs/guide/*.md` pages after the 11-stage window redesign (`.claude/ui/redesign/SPEC.md`) under the new copyright-safe showcase rule. The trailer (`site/tools/trailer/`, HyperFrames) is redone in a follow-up after this work, reusing the captures produced here.

---

## 1. Drift Audit

Baseline checked against `main` (`641e33c`, post-redesign cleanup). The last README refresh was `2a34333` (2026-12-15); the showcase site captures predate v1.3.x and the entire 11-stage redesign.

### Summary by file

| File | Drift items | False / copyright-blocked | Outdated / missing |
| --- | ---: | ---: | ---: |
| `README.md` | 10 | 1 | 9 |
| `site/index.html` | 15 | 10 | 5 |
| `docs/guide/library.md` | 8 | 4 | 4 |
| `docs/guide/reader.md` | 3 | 1 | 2 |
| `docs/guide/reading-card.md` | 2 | 1 | 1 |
| `docs/guide/setup.md` | 1 | 0 | 1 |
| `docs/guide/peek.md` | 2 | 0 | 2 |
| `docs/guide/offline.md` | 2 | 0 | 2 |
| `docs/guide/sync.md` | 2 | 0 | 2 |
| `docs/guide/suwayomi.md` | 1 | 0 | 1 |
| `docs/guide/uninstall.md` | 0 | 0 | 0 |
| **Total** | **46** | **17** | **29** |

### `README.md`

| Location | What is wrong or missing | Source of truth |
| --- | --- | --- |
| `README.md:2` | Banner image (`site/banner.png`) and `alt` text pitch Miharchy as *"a keyboard-first manga reader for Omarchy"* with pre-redesign JetBrains Mono/VHS banner. Does not reflect the redesigned brand look, mouse parity, or "Mihon for Desktop" framing. | `.claude/ui/redesign/SPEC.md` §1–4; `docs/adr/0011-brand-look-by-default.md` |
| `README.md:11` | Lead pitch says *"A keyboard-first manga reader for Omarchy"*; omits equal mouse support and the redesigned desktop UI / self-contained brand look. | `.claude/ui/redesign/SPEC.md` §1, §4; `docs/adr/0011-brand-look-by-default.md` |
| `README.md:19` | **Keyboard-first** highlight claims keyboard-only strength without mentioning mouse parity (422 of 423 actions clickable across nav rail, toolbar, selection bar, Resume banner, context menus, reader HUD, and 1-click panels). | `.claude/ui/redesign/SPEC.md` §4; `docs/agents/window.md:10` |
| `README.md:21` | **Clean pages** highlight covers crop borders, auto levels, sharpen, vibrance, and smart background, but omits Mihon color filters (brightness −75% to +100%, color tint & 6 blend modes, grayscale, invert), wide-page split/rotate, and split tall images. | `window/Settings.js:101-193`, `window/Reader.js:457-468` |
| `README.md:23` | **Also included** omits major post-`2a34333` & redesign features: the docked detail **pane** across Library/Updates/History, the **Up next** row over the Library grid, two-pane **Browse** (Sources/Extensions/Feed, source display modes, hide in library), auto-hiding **Reader HUD** & side panels, parallel downloads, **Statistics** with chapter read time, **Upcoming**, smart updates, **WebView login (`W`)**, local `.cbr`/`.rar`/`.7z`/`.epub`, and **Brand look** default + opt-in **Omarchy theme**. | `window/NavRail.qml`, `window/LibraryView.qml:19,148-161`, `window/Settings.js:62,273-274`, `core/server/src/main/kotlin/miharchy/core/Local.kt:238-239`, `.claude/ui/redesign/SPEC.md` §5 |
| `README.md:26` | Install requirements accurately state Omarchy (Arch + Hyprland + Omarchy shell), which matches current code, but does not distinguish the window's OS-independent visual design (ADR 0011) from current Linux/Omarchy install support. | `window/Main.qml:7`, `window/miharchy:47-82`, `window/Setup.js:619,635,746`, `docs/adr/0011-brand-look-by-default.md` |
| `README.md:45` | **FALSE:** Claims an open window shows `"new version   Q restart"` within half a minute. After stage 4, the left nav rail footer shows a clickable `"New version"` chip (`Q` still restarts via key). | `window/NavRail.qml:226`, `docs/agents/window.md:6` |
| `README.md:48-57` | **Keys for day one** omits high-value redesign shortcuts (`i` toggle pane / HUD, `Ctrl+Right` focus pane, `t` reader chapter list, `D` download queue) and omits that every row also has a direct mouse surface (rail, toolbar, Resume banner, HUD). | `window/Commands.js:235,244,254-255,335-337`, `.claude/ui/redesign/SPEC.md` §4 |
| `README.md:63` | **Star ask** frames audience narrowly as *"helps other Omarchy users find it"* rather than broader desktop manga / Mihon users while remaining honest about current Omarchy install support. | Redesign positioning brief |
| `README.md:75-76` | **Docs** descriptions for `docs/guide/library.md` and `docs/guide/reader.md` omit the detail pane, Up next row, pointer controls, Mihon search grammar, Reader HUD, color filters, and wide-page modes. | `docs/guide/library.md`, `docs/guide/reader.md`, `.claude/ui/redesign/SPEC.md` §5 |

### `site/index.html`

| Location | What is wrong or missing | Source of truth |
| --- | --- | --- |
| `site/index.html:7,10,353` | Meta description, `og:description`, and hero `.pitch` still say *"A keyboard-first manga reader for Omarchy"* with no mention of mouse parity, the brand look, or "Mihon for Desktop". | `.claude/ui/redesign/SPEC.md` §1–4; `docs/adr/0011-brand-look-by-default.md` |
| `site/index.html:364` | Hero `.box-foot` displays `Omarchy theme`, implying Omarchy theming is the default look rather than the opt-in setting. | `window/Theme.qml:15`, `window/Settings.js:62`, `docs/adr/0011-brand-look-by-default.md` |
| `site/index.html:371-377` | **COPYRIGHT + PRE-REDESIGN:** `#trailer` embeds `img/trailer.mp4` and `img/trailer-poster.webp`, which show pre-redesign UI, old tagline, and copyrighted MangaDex covers/pages. (Redone after this refresh; must either be hidden/flagged or updated immediately after.) | `site/tools/trailer/index.html:167-237`; copyright rule |
| `site/index.html:383` | **FALSE:** *"A Quickshell window that follows your Omarchy theme. Every view below is a real capture of Miharchy on a scratch server, in the Tokyo Night theme."* Brand look (`#111216` + Inter) is now default (`followOmarchyTheme: false`); following the Omarchy theme is optional. | `window/Theme.qml:15,59-64`, `window/Settings.js:62`, `docs/adr/0011-brand-look-by-default.md` |
| `site/index.html:385-388` | **COPYRIGHT + PRE-REDESIGN:** `img/library.webp` shows pre-redesign UI (top tabs, monospace font, no nav rail, no side pane, no Up next row, no Resume banner) and copyrighted MangaDex covers (*Yotsuba&!*, *Chainsaw Man*, *Frieren*, etc.). | `window/NavRail.qml`, `window/LibraryView.qml`, `window/ResumeBanner.qml`, `site/tools/seed.py:16-43` |
| `site/index.html:389-396` | **COPYRIGHT + PRE-REDESIGN:** `img/manga.webp` and `img/reader-paged.webp` show copyrighted *Yotsuba&!* and pre-redesign manga detail (no blurred cover backdrop, no action button bar, no nav rail) and pre-redesign reader (no HUD / side panels). | `window/MangaDetail.qml`, `window/ReaderView.qml`, `.claude/ui/redesign/SPEC.md` §5 |
| `site/index.html:397-400` | **COPYRIGHT + PRE-REDESIGN:** `img/reader-webtoon.webp` shows copyrighted *Eleceed* in the pre-redesign reader. | `site/tools/steps/webtoon.js:8` |
| `site/index.html:401-404` | **COPYRIGHT + PRE-REDESIGN:** `img/updates.webp` shows pre-redesign Updates (no nav rail, no docked detail pane, old rows) and copyrighted MangaDex titles. | `window/UpdatesView.qml`, `window/Pane.js:132-134` |
| `site/index.html:405-408` | **COPYRIGHT + PRE-REDESIGN:** `img/browse.webp` shows pre-redesign single-pane Browse and copyrighted MangaDex catalog (*Solo Leveling*, *Frieren*, *SPY×FAMILY*, *Attack on Titan*, etc.). | `window/BrowseView.qml`, `.claude/ui/redesign/SPEC.md` §5 |
| `site/index.html:409-412` | **COPYRIGHT + PRE-REDESIGN:** `img/reading-card.webp` shows Tokyo Night monospace card with copyrighted covers (*The Saga of Tanya the Evil*, *Iruma-kun*, etc.). Card now renders in Brand look + Inter by default. | `window/ReadingCard.qml:289-390`, `window/Theme.qml:15,59-64` |
| `site/index.html:419-421` | **COPYRIGHT:** `img/bar-popup.webp` lists copyrighted MangaDex series (*Eleceed*, *SSS-Class Revival Hunter*, *Iruma-kun*). | `site/tools/seed.py:16-43`, `site/tools/mark.sh` |
| `site/index.html:476-484` | `#features` grid undersells mouse parity (*"Click, double-click, scroll and tap zones in the reader. Hints are buttons"* — misses full mouse parity, Resume banner, nav rail, toolbar, selection bar, context menus, reader HUD, 1-click panels), omits Komga/Kavita from Trackers, omits parallel downloads & source groups from Downloads, and omits color filters/vibrance/sharpen/smart background/wide-page modes from Scan cleanup. | `.claude/ui/redesign/SPEC.md` §4–5; `window/Settings.js:101-193,273-274`; `core/server/src/main/kotlin/eu/kanade/tachiyomi/data/track/{komga,kavita}/` |
| `site/index.html:491` | **FALSE:** *"Your Omarchy theme: Colors and fonts follow the active theme, live."* After ADR 0011, Brand look + Inter is default; "Follow the Omarchy theme" is opt-in and changes **colors only**, never the font (only Omarchy's text size scales both). | `window/Theme.qml:15,59-66`, `docs/adr/0011-brand-look-by-default.md` |
| `site/index.html:494-510` | **OBSOLETE:** `#next` ("B-side / And more") explicitly states *"No capture on this page shows them: the captures above predate them"* and separates post-v1.2.0 features from the main showcase. Must be merged into `#window` / `#features` once new captures ship. | Redesign completion + new captures |
| `site/index.html:517,542` | Line 517 describes Setup as keyboard-only (`j`/`k`, `Enter`, `y`) without clickable Run/Cancel buttons (`.claude/ui/redesign/SPEC.md` §4–5). Line 542 carries the old copyrighted-covers disclaimer (*"Manga covers and pages in the captures belong to their authors and publishers"*) instead of open-license attributions. | `window/SetupView.qml`, `.claude/ui/redesign/SPEC.md` §4; copyright rule |

### `docs/guide/*.md` (linked from `README.md:73-81`)

| Location | What is wrong or missing | Source of truth |
| --- | --- | --- |
| `docs/guide/library.md:7` | **FALSE:** Says *"On a window 1000 px wide or more, the Library shows a pane beside the grid"*. Since stage 4, the breakpoint checks `contentWidth` (`windowWidth - navRail.width`), not window width: at 1000 px window width the icon rail is 64 px, leaving 936 px (**drawer**, not docked); docked begins at `contentWidth >= 1000` (window ≥ 1064 px). Also misses that the pane is shared across **Updates** and **History**, not only Library. | `window/Main.qml:106-107`, `window/Pane.js:8,29,132-134`, `.claude/ui/redesign/SPEC.md` §5 |
| `docs/guide/library.md:11` | **FALSE:** Says drawer is 700–999 px and none below 700 px *window* width. Those thresholds apply to `contentWidth` (window minus rail: drawer at window 764–1063 px, none below 764 px). | `window/Main.qml:106`, `window/Pane.js:8-9,28-32` |
| `docs/guide/library.md:16` | **FALSE:** Says *"Hover a cover to see Continue on its foot."* Stage 5 replaced the "Continue" foot overlay with the angled red **Resume banner** (`Resume chapter N` / `Resume`) shown on both the cursor cover and the hovered cover. | `window/ResumeBanner.qml:1-25`, `window/LibraryView.qml:1087`, `.claude/ui/redesign/SPEC.md` §3 |
| `docs/guide/library.md:17` | **FALSE / DRIFTED:** Says selection bar replaces *"the search, Filter and Sort controls"* with keys to click. Stage 5's `SelectionBar.qml` replaces the entire **toolbar** (including category chips) with labeled/icon action buttons (Read, Unread, Download, Categories, Migrate, Remove, All, Invert, Clear, `…`) and becomes a 3-button confirm strip when remove/delete is armed. | `window/SelectionBar.qml:9-78`, `GLOSSARY.md:196-199` |
| `docs/guide/library.md:18` | **DRIFTED:** Describes the toolbar as only search, Filter, and Sort, and repeats the window-1000 px docked-panel threshold (actually `contentWidth >= 1000`). The toolbar now holds category chips (`More` overflow) on the left and search, Filter, Sort, Random, Display, `…` overflow, and Pane toggle on the right. | `window/LibraryView.qml:830-950`, `window/Pane.js:36-38`, `GLOSSARY.md:191-194` |
| `docs/guide/library.md:22-28` | **OUTDATED:** Search section lists only `title:`, `author:`, `artist:`, `genre:`, `-word`, and `"phrase"`. Commit `aeb18f8` implemented Mihon v0.21.3's full grammar: `description:`/`desc:`, `tag:`, `source:`/`src:`, `notes:`/`note:`, `language:`/`lang:`, `source_id:`, numeric comparisons (`unread:>3`, `read:`, `total:`, `added:`, `id:`, `fetchinterval:`/`fi:`, `nextupdate:`/`nu:`), `||`/`OR`, `&&`/`AND`, parentheses, and `'...'`. | `window/Search.js:18-42` |
| `docs/guide/library.md:45-48` | **OUTDATED:** Browse notes omit the redesigned two-pane Browse layout (Sources / Extensions / Feed segment, one-click source open), source display modes (`comfortable`/`compact`/`list`), and the `hide in library` toggle (`226649e`). | `window/Browse.js:68-69`, `.claude/ui/redesign/SPEC.md` §5 |
| `docs/guide/library.md` (missing section) | Missing documentation for the **Up next** card row above the Library cover grid (`975acb3`). | `window/LibraryView.qml:19,148-161,1068` |
| `docs/guide/reader.md:7` | **FALSE:** Says *"and the bottom line says 'original page'"*. After stage 10, `"original page"` appears in the **reader HUD top bar**, not a bottom line. | `window/ReaderView.qml:2396`, `docs/agents/window.md:28` |
| `docs/guide/reader.md` (missing sections) | Omits the redesigned **Reader HUD** (auto-hiding top bar, page scrubber, `"…"` menu, `i` toggle), **Chapter list (`t`)** and **tabbed Reader settings (`s`)** side panels (with live 3×3 tap-zone legend), **Mihon color filters** (brightness, tint + 6 blend modes, grayscale, invert), **wide-page modes** (split/invert/rotate for paged and webtoon), **split tall images**, **preload next chapter**, **double-click & Ctrl+wheel zoom**, and the **page right-click context menu**. | `window/ReaderView.qml:63,74-81,153`, `window/Reader.js:457-468,802-835,948-949`, `window/Settings.js:97-213` |
| `docs/guide/reader.md:15` | Lists Smart background as off by default in Reader display (accurate), but should note that when Smart background is off or edges disagree, fallback is `readerTheme` (defaulting to Miharchy's brand canvas unless "Follow the Omarchy theme" is on). | `window/Settings.js:132-140`, `docs/adr/0011-brand-look-by-default.md` |
| `docs/guide/reading-card.md:3` | **DRIFTED:** Says *"in your theme's colors"*. Since stage 2 (ADR 0011), the card renders in Miharchy's **brand colors and Inter font** by default, and uses Omarchy theme colors only when "Follow the Omarchy theme" is on. | `window/ReadingCard.qml:294,327`, `window/Theme.qml:15,59-64` |
| `docs/guide/reading-card.md:11` | Omits the stage-9 header bar buttons above the card (`Hide/Show covers`, `Copy`, `Save`, `Close`). | `window/ReadingCard.qml:210-282` |
| `docs/guide/setup.md:3` | Mentions only keyboard navigation (`:` then Setup, `j`/`k`, `Enter`, `y`/`n`). Setup is now also reachable via a clickable button in Settings (`window/SettingsView.qml:409`) and every step has clickable **Run** / **Cancel** buttons. | `window/SettingsView.qml:409`, `.claude/ui/redesign/SPEC.md` §4–5 |
| `docs/guide/peek.md:21` | Mentions only `c` and `n` on the Catch-up stop; omits the clickable **Continue** and **Next manga** buttons on the transition card. | `.claude/ui/redesign/SPEC.md` §4, `docs/agents/window.md:14` |
| `docs/guide/peek.md` (missing cross-ref) | Describes Up next only in the context of Peek and the bar popup; omits that Up next now also appears as a card row at the top of the **Library** view. | `window/LibraryView.qml:19,148-161` |
| `docs/guide/offline.md:1-14` | Omits **parallel downloads** (`parallelSourceLimit`, `parallelPageLimit` in Settings → Downloads & folders) and **source-grouped rows** with clickable queue controls in the redesigned Downloads panel (`4bda239`, stage 8). | `window/Settings.js:273-274`, `.claude/ui/redesign/SPEC.md` §4–5 |
| `docs/guide/offline.md:1` | Mentions only `d` on Library and `:` palette for Up next; omits the toolbar/selection-bar Download button and Downloads entry (with queue count badge) in the left nav rail. | `window/NavRail.qml:204`, `window/SelectionBar.qml:28` |
| `docs/guide/sync.md:7` | Mentions only `s` in the window or bar popup; omits the **Sync** button (with running/held/failed status dot) in the left nav rail. | `window/NavRail.qml:206-211` |
| `docs/guide/sync.md:10` | Mentions only `Enter` on Settings → Phone sync; omits 1-click Settings action rows and clickable Restore / Apply / Close buttons in the redesigned Sync and Restore panels. | `window/SettingsView.qml:735,743`, `.claude/ui/redesign/SPEC.md` §4–5 |
| `docs/guide/suwayomi.md:3` | Mentions only `:` then Setup; Setup is also a clickable button in Settings. | `window/SettingsView.qml:409` |
| `docs/guide/uninstall.md` | **No drift found.** Verified all unit names, paths, bindings, FlareSolverr container, and packages against `window/Setup.js` and `window/miharchy`. | `window/Setup.js:11-36` |

---

## 2. Copyright-Safe Content Plan

Every candidate below is strictly **Public Domain**, **CC0 1.0**, **CC BY 4.0**, or **CC BY-SA 3.0/4.0** — no NC, no ND, no "free to read" or custom licenses, and no unauthorized fan translations. Every license statement was fetched directly from its source page and quoted verbatim below.

### Loading Strategy (How Miharchy Loads Showcase Content)

Miharchy has two built-in ways to serve local files:

1. **Built-in Local source (`source_id = 0`, `core/server/src/main/kotlin/miharchy/core/Local.kt`):** Reads `<localSourcePath>/<Folder>/` containing `cover.jpg`, `details.json` (or `ComicInfo.xml`), and `.cbz`/`.zip`/`.epub`/image-folder chapters. Limitation: Local manga never show download badges (`Downloads.offered` excludes source 0), have no source filters (`Local.handle` returns `[]` for `"filters"`), and are excluded from Global Search (`docs/agents/sources.md:5`).
2. **Showcase Local-File Extension (`ShowcaseSources.java`):** Modeled directly on `.claude/skills/verify-miharchy/shots/ShotSources.java` and `shots.sh`. A signed local extension jar (`miharchy.showcase.*`) served from a localhost `127.0.0.1` HTTPS index exposes 3–4 open-catalog sources (e.g. *Open Comics Archive*, *Free Culture Press*, *Public Domain Vault*) whose `OkHttpClient` interceptor serves the downloaded, verified CC/PD comic files straight from disk — zero external requests during capture.

Using **ShowcaseSources.java for 18 titles + built-in Local source for 2 titles** gives us:
- Real **download badges**, **Updates** day groups (via shifted-clock `manga.refresh` / `update.start`), **source icons**, **source grouping**, and **working Browse filters** (Genre, Format, License, Sort), plus genuine **`Local` badges** on the 2 local manga.
- Zero reliance on MangaDex or any copyrighted third-party catalog.

### Candidate Catalog (20 Verified Titles — Fills 4 Full Rows of a 5-Column Library)

#### Group A: Modern Open-Culture Webcomics (Worldwide Safe — CC BY, CC BY-SA, CC0)

| # | Title | Author | License & Source Statement | Where the Files Are | Format & Page Count | How Miharchy Loads It | Fits View(s) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | **Pepper&Carrot** *(ep01–ep39, published 2014–2025-11-12)* | David Revoy | **CC BY 4.0** — [peppercarrot.com/en/license](https://www.peppercarrot.com/en/license/index.html) & [davidrevoy.com/article1178](https://www.davidrevoy.com/article1178/license-update-ai-derivation-prohibited-on-all-my-art-lore-stories-and-comics). **Pin to ep01–ep39** (all published on or before `2025-11-12`, predating the `2026-10-08` AI addendum, which Revoy confirmed is non-retroactive). | `https://www.peppercarrot.com/0_sources/ep01_Potion-of-Flight/` … `ep39_The-Tavern/hi-res/` (`episodes-v1.json`) | 39 chapters, 4–18 pages each (~350+ pages total), JPEG `2481×3503` (color, paged) | `ShowcaseSources.java` (paged chapters + real cover + genres) | **Hero Paged Reader**, **Manga Page**, **Library** (cursor + Resume banner), **Updates**, **History**, **Reading Card**, **Bar Popup**, **Browse** |
| 2 | **MiniFantasyTheater** *(strips 001–040, published 2024–2026-02)* | David Revoy | **CC BY-SA 4.0** — [peppercarrot.com/en/license](https://www.peppercarrot.com/en/license/index.html) & [article1178](https://www.davidrevoy.com/article1178/license-update-ai-derivation-prohibited-on-all-my-art-lore-stories-and-comics). Pin to pre-`2026-10-08` strips (`001`–`040+`). | `https://www.peppercarrot.com/0_sources/miniFantasyTheater/hi-res/` (`en_001_miniFantasyTheater.jpg` …) | 40+ strips grouped into chapters, JPEG `3840×3840` (2×2 full-color fantasy panels) | `ShowcaseSources.java` | **Library**, **Updates**, **Browse**, **Reading Card** |
| 3 | **The Magic of Christmas** | David Revoy | **CC BY 4.0** — [misc/2024-12-24_The-Magic-of-Christmas/info.json](https://framagit.org/peppercarrot/webcomics/-/raw/master/misc/2024-12-24_The-Magic-of-Christmas/info.json) (`"published": "2024-12-23"`, `"license": "cc-by"`) | `https://www.peppercarrot.com/0_sources/misc/2024-12-24_The-Magic-of-Christmas/hi-res/` | 1 chapter, 4 pages + cover, JPEG `3600×4750` (color, paged) | `ShowcaseSources.java` | **Library**, **Browse** |
| 4 | **Pepper and SuperFlu** | Gee & David Revoy | **CC BY-SA 4.0** — [peppercarrot.com/en/webcomic-misc/2022-11-09_Pepper-and-Superflu.html](https://www.peppercarrot.com/en/webcomic-misc/2022-11-09_Pepper-and-Superflu.html) (`misc/2022-11-09_Pepper-and-Superflu/info.json`, `"license": "cc-by-sa"`, published 2022-11-09, pre-2026-10-08) | `https://www.peppercarrot.com/0_sources/misc/2022-11-09_Pepper-and-Superflu/hi-res/` | 1 chapter, 10 pages, JPEG `3200×2120` (color) | `ShowcaseSources.java` | **Library**, **Browse** |
| 5 | **Trophy Hunting** | David Revoy | **CC BY 4.0** — [misc/2011-08-01_Trophy-Hunting/info.json](https://framagit.org/peppercarrot/webcomics/-/raw/master/misc/2011-08-01_Trophy-Hunting/info.json) (`"published": "2011-08-01"`, `"license": "cc-by"`) | `https://www.peppercarrot.com/0_sources/misc/2011-08-01_Trophy-Hunting/hi-res/` | 1 chapter, 1 page + cover, JPEG (color) | `ShowcaseSources.java` | **Library**, **Browse** |
| 6 | **Wuffle** *(multi-story episodes: The Carrot Hunt, Farming Foxxo, Foxxo's Bakery, Little Red Riding Hood, Christmas Toy Factory, Foxxo's Fishing Day)* | Piti Yindee | **CC0 1.0 Universal** — [Archived wufflecomics.com/free-license](https://web.archive.org/web/20220502051735/https://www.wufflecomics.com/free-license/) & [Commons Category:Wuffle_episodes](https://commons.wikimedia.org/wiki/Category:Wuffle_episodes) (`{{CC0}}`) | Wikimedia Commons (`Category:The_Carrot_Hunt`, `Category:Farming_Foxxo`, `Category:Foxxo's_Bakery`, `Category:Little_Red_Riding_Hood_(Wuffle)`, `Category:Wuffle's_Christmas_Toy_Factory`) | 6+ multi-page chapters (8–22 pages each, 70+ pages total), JPEG `1000×1429` (color, paged) | `ShowcaseSources.java` | **Library**, **Updates**, **History**, **Reading Card**, **Bar Popup**, **Browse**, optional **Webtoon re-panel** |
| 7 | **Mimi & Eunice** | Nina Paley | **CC BY-SA** — [mimiandeunice.com/about](https://mimiandeunice.com/about/) | `https://mimiandeunice.com/` (high-res 2400px PNGs) & [Commons Category:Mimi & Eunice](https://commons.wikimedia.org/wiki/Category:Mimi_%26_Eunice) | 700+ strips (pack 10–15 strips/chapter across 6+ chapters), PNG `2400px` wide (color) | `ShowcaseSources.java` | **Library**, **Updates**, **Browse** |
| 8 | **Homem-Grilo** | Cadu Simões, Fred Hildebrand et al. | **CC BY-SA 4.0** — [homemgrilo.com/sobre](https://homemgrilo.com/sobre/) (`https://creativecommons.org/licenses/by-sa/4.0/deed.pt-br`) | `https://homemgrilo.com/quadrinhos/` & [Commons Category:Homem-Grilo](https://commons.wikimedia.org/wiki/Category:Homem-Grilo) | Webcomic series in Portuguese; cover verified on Commons | `ShowcaseSources.java` (language `pt-BR` — also demonstrates language badge in Browse!) | **Library**, **Browse** |

#### Group B: Modern Full-Color US Federal Government Graphic Novels (US Public Domain, 17 U.S.C. § 105)

*Note: Works prepared by US federal government employees as part of official duties are not subject to copyright in the US (`17 U.S.C. § 105`). For NASA works, NASA Media Usage Guidelines stipulate that NASA must be acknowledged as source and the NASA insignia/logotype must not imply agency endorsement.*

| # | Title | Author | License & Source Statement | Where the Files Are | Format & Page Count | How Miharchy Loads It | Fits View(s) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 9 | **First Woman: NASA's Promise for Humanity** *(Issues 1 & 2)* | NASA | **Public Domain (`PD-USGov-NASA`)** — [Commons Issue 1](https://commons.wikimedia.org/wiki/File:First_Woman_issue_1_Dream_to_Reality.pdf), [Commons Issue 2](https://commons.wikimedia.org/wiki/File:First_Woman_issue_2_Expanding_Our_Universe.pdf), [NASA Media Guidelines](https://www.nasa.gov/nasa-brand-center/images-and-media/) | Wikimedia Commons PDFs (`First_Woman_issue_1_Dream_to_Reality.pdf`, `First_Woman_issue_2_Expanding_Our_Universe.pdf`) | 2 chapters: 44 pages + 52 pages = 96 pages (`993×1535`, color); rasterize PDF→CBZ in seed step | `ShowcaseSources.java` | **Library**, **Updates**, **History**, **Reading Card**, **Bar Popup**, **Browse** |
| 10 | **Astrobiology: The Story of our Search for Life in the Universe** *(Issues 1–9)* | NASA Astrobiology Program (Aaron Gronstal) | **Public Domain (US Gov NASA work)** — [astrobiology.nasa.gov/resources/graphic-histories](https://astrobiology.nasa.gov/resources/graphic-histories/) & [NASA Media Guidelines](https://www.nasa.gov/nasa-brand-center/images-and-media/) | `https://assets.science.nasa.gov/content/dam/science/psd/astrobiology/graphic-histories/` (PDF & EPUB; 9 issues, including English, Spanish, Japanese, Korean editions) | 9 chapters (PDF & native `.epub` — Issue 9 EPUB 29 MB) | `ShowcaseSources.java` | **Library**, **Updates**, **Browse** |
| 11 | **The Junior Disease Detectives: Operation Outbreak** | CDC / USDA / 4-H | **Public Domain (`PD-USGov`)** — [Commons File:The_Junior_Disease_Detectives_-_Operation_Outbreak.pdf](https://commons.wikimedia.org/wiki/File:The_Junior_Disease_Detectives_-_Operation_Outbreak.pdf) | Wikimedia Commons (`The_Junior_Disease_Detectives_-_Operation_Outbreak.pdf`, 2018) | 1 chapter, 60 pages (`1437×1812`, color); PDF→CBZ | `ShowcaseSources.java` | **Library**, **Browse** |
| 12 | **NRO Story Comic Book** | National Reconnaissance Office | **Public Domain (`PD-USGov-NRO`)** — [Commons File:NRO_Story_Comic_Book_2024.pdf](https://commons.wikimedia.org/wiki/File:NRO_Story_Comic_Book_2024.pdf) | Wikimedia Commons (`NRO_Story_Comic_Book_2024.pdf`, 2024) | 1 chapter, 20 pages (`993×1537`, color); PDF→CBZ | `ShowcaseSources.java` | **Browse** |

*Removed during review (zero copyright risk): **Apollo 12** (Pepper Pike Graphix Inc. / individual copyright owners), **11.25.2027** (`© 2018 Department of the Army`), **The Docs** (contractor RTI International), and **Turok #596** (incomplete Western renewal search).*

#### Group C: Classic Worldwide Public Domain Manga & Strips (Author Died ≤ 1955)

| # | Title | Author | License & Source Statement | Where the Files Are | Format & Page Count | How Miharchy Loads It | Fits View(s) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 16 | **Hokusai Manga (北斎漫画)** | Katsushika Hokusai (1760–1849) | **Public Domain (Worldwide — author died 1849)** — [Commons File:Abe_Seimei_and_Ashiya_Doman_Hokusaimanga.jpg](https://commons.wikimedia.org/wiki/File:Abe_Seimei_and_Ashiya_Doman_Hokusaimanga.jpg) (`{{PD-Japan}}{{PD-1996|country=JP}}`) & [IA hokusaimangathes01kats](https://archive.org/details/hokusaimangathes01kats) (1868) | Internet Archive (`hokusaimangathes01kats.epub`, `.pdf`, `_jp2.zip`; multiple volumes `hokusaimangav2kats`…`v12kats`) | Multi-volume (62 pages in Vol. 1 alone; EPUB / PDF / JP2, Japanese woodblock ink — tests CJK title rendering & RTL mode!) | **Local source** (`.epub` / `.cbz` in `<localSourcePath>`) | **Library** (shows `Local` badge), **Browse** (Local source), **Paged Reader (RTL)** |
| 17 | **Little Nemo in Slumberland (1905–1914)** | Winsor McCay (1869–1934) | **Public Domain (Worldwide — author died 1934) / CC0 1.0** — [IA LittleNemo1905-14FromWinsorMccayAsCbz](https://archive.org/details/LittleNemo1905-14FromWinsorMccayAsCbz) (`http://creativecommons.org/publicdomain/zero/1.0/`) & [Commons File:Little_Nemo_buildings.jpg](https://commons.wikimedia.org/wiki/File:Little_Nemo_buildings.jpg) (`{{PD-old}}`) | Internet Archive (`little-nemo-all-421.cbz`) | 241 Sunday issues / 421 pages in ready-to-load `.cbz` (split into 10 year-chapters, color) | **Local source** (`.cbz` in `<localSourcePath>`) | **Library** (shows `Local` badge), **History**, **Reading Card**, **Browse** |
| 18 | **Dreams of the Rarebit Fiend (1905)** | Winsor McCay (1869–1934) | **Public Domain (Worldwide — author died 1934)** — [Commons File:Dreams_of_the_Rarebit_Fiend_(Stokes_1905)_cover.jpg](https://commons.wikimedia.org/wiki/File:Dreams_of_the_Rarebit_Fiend_(Stokes_1905)_cover.jpg) (`{{PD-US}}`, published 1905) & [IA DreamsOfTheRarebitFiend_201804](https://archive.org/details/DreamsOfTheRarebitFiend_201804) | Internet Archive (`Dreams of the Rarebit Fiend.epub`, `.pdf`) | Full 1905 book edition (EPUB / PDF, B&W) | `ShowcaseSources.java` | **Library**, **Browse** |
| 19 | **Max and Moritz (1865)** | Wilhelm Busch (1832–1908) | **Public Domain (Worldwide — author died 1908)** — [Commons File:Max_und_Moritz_tinted_1.png](https://commons.wikimedia.org/wiki/File:Max_und_Moritz_tinted_1.png) (`{{PD-Art|PD-old-auto-expired|deathyear=1908}}`) & [IA MaxAndMoritzMaxAndMaurice](https://archive.org/details/MaxAndMoritzMaxAndMaurice) | Project Gutenberg #17161 / IA (`pg28847-images.epub`, `.pdf`) & Commons | 7 tricks (chapters), color-tinted woodcuts (EPUB / PDF) | `ShowcaseSources.java` | **Library**, **Browse** |

#### Group D: Golden Age US Public Domain Comic Books (US Non-Renewed / Expired — Optional Expansion Pool for Library & Browse Catalog)

*Note: Verified Public Domain in the United States (`PD-US-no-renewal` / `PD-US-expired` / Internet Archive `Public Domain Mark 1.0`). Because some 1940s–1950s Golden Age creators died after 1955, these may still be under copyright in non-US life+70 jurisdictions (see Section 7, Choice 2).*

| # | Title | Author / Publisher | License & Source Statement | Where the Files Are | Format & Page Count | How Miharchy Loads It | Fits View(s) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 20 | **Adventures Into the Unknown (#1–#112, 1948+)** | Edvard Moritz / American Comics Group | **US Public Domain (`PD-US-no-renewal` / PDM 1.0)** — [Commons Cover #1](https://commons.wikimedia.org/wiki/File:Adventures_Into_the_Unknown_No_1.jpg) & [IA AdventuresIntoTheUnknown1-112](https://archive.org/details/AdventuresIntoTheUnknown1-112) (`http://creativecommons.org/publicdomain/mark/1.0/`) | Internet Archive (`Adventures_Into_The_Unknown_001_1948.cbr` … 112 CBRs; ~52 pp each) | 112 chapters (`.cbr`, color, paged) | `ShowcaseSources.java` | **Library**, **Updates**, **Browse** |
| 21 | **Jumbo Comics (#82, #105, 1946–1947)** | Fiction House Magazines | **US Public Domain (`PD-US-no-renewal` / PDM 1.0)** — [Commons Jumbo_Comics_82.djvu](https://commons.wikimedia.org/wiki/File:Jumbo_Comics_82.djvu) & [IA jumbo-comics-105-november-1947](https://archive.org/details/jumbo-comics-105-november-1947) (`https://creativecommons.org/publicdomain/mark/1.0/`) | Commons DJVU (36 pp) & IA (`Jumbo Comics 105 November 1947.cbr`, `.epub`, `.pdf`) | 2+ chapters, 36+ pp each (color) | `ShowcaseSources.java` | **Library**, **Browse** |
| 22 | **Silver Streak Comics (Daredevil, 1941+)** | Don Rico / Lev Gleason | **US Public Domain (`PD-US-no-renewal` / PDM 1.0)** — [Commons Silverstreak_001.jpg](https://commons.wikimedia.org/wiki/File:Silverstreak_001.jpg) & [IA daredevil-by-lev-gleason-silver-streak-comics](https://archive.org/details/daredevil-by-lev-gleason-silver-streak-comics) (`https://creativecommons.org/publicdomain/mark/1.0/`) | Internet Archive (`.epub`, `.pdf`) & Commons cover | Multi-story compilation (color) | `ShowcaseSources.java` | **Library**, **Browse** |
| 23 | **Buck Rogers (1929 Daily Strips)** | Philip Francis Nowlan & Dick Calkins | **US Public Domain (`PD-US-expired`, 1929)** — [Commons File:BuckRogersDailyNewspaperStrips-1929.pdf](https://commons.wikimedia.org/wiki/File:BuckRogersDailyNewspaperStrips-1929.pdf) | Wikimedia Commons PDF (165 pp, `1275×1650`) | 165 pages of 1929 daily strips (B&W); PDF→CBZ | `ShowcaseSources.java` | **Browse** (extra non-library catalog item) |
| 24 | **Joe Palooka (1930 Dailies)** | Ham Fisher | **US Public Domain (`PD-US-expired`, `PD-old-70`)** — [Commons File:Joe_Palooka_1930.pdf](https://commons.wikimedia.org/wiki/File:Joe_Palooka_1930.pdf) | Wikimedia Commons PDF (22 pp, `3927×7093`) | 22 pages (B&W); PDF→CBZ | `ShowcaseSources.java` | **Browse** (extra non-library catalog item) |

*Additional worldwide CC0/CC-BY/CC-BY-SA cover-only entries verified on Wikimedia Commons (useful only if extra Browse-grid filler is desired, not for reading): **Major Triumph** (Simon Kirby, CC0 — `File:MajorTriumphPaperback002.png`), **Beyond** (Simon Kirby, CC BY-SA 3.0 — `File:Beyond01.jpg`), **Excelsior** (Simon Kirby, CC BY-SA 3.0 — `File:Excelsior1a.jpg`), **Tachyon** (Simon Kirby, CC BY-SA 3.0 — `File:Tachyon1.jpg`). Additional US-PD cover scans verified on Commons (require matching full issue downloads from Digital Comic Museum if read): **Planet Comics #1** (Lou Fine, `File:Planet_Comics_01.jpg`, `PD-US-no-renewal`), **Startling Comics #53** (Alex Schomburg, `File:Startling_Comics_no._53_(cover).jpg`, `PD-US-no notice`), **Wings Comics #1** (`File:WingsComics01.jpg`, `PD-US-not renewed`), **Classics Illustrated #1** (`File:CC_No_01_Three_Musketeers.jpg`, `PD-US-no-renewal`).*

### Verbatim Quoted License Lines (Fetched from Source Pages)

1. **Pepper&Carrot** (`https://www.peppercarrot.com/en/license/index.html`):
   > "Pepper&Carrot webcomics, translations and artworks are licensed under a Creative Commons Attribution 4.0 International license unless otherwise noted (eg. fan-arts)"
   And `https://www.davidrevoy.com/article1178/license-update-ai-derivation-prohibited-on-all-my-art-lore-stories-and-comics` (Update 2026-10-18):
   > "Creative Commons license are irrevocable and it is a good thing that I totally aknowledge. I, of course, can't force everyone reusing, hosting or resharing my work to apply my new 'AI derivation prohibited' rule retroactively on their CC Revoy's artworks (before the 8 October 2026) used/republished/derivated on their content or platform. Be safe. It was still 'vanilla' CC before this date."
2. **MiniFantasyTheater** (`https://www.peppercarrot.com/en/license/index.html`):
   > `The comic strips "MiniFantasyTheater" are licensed under a Creative Commons Attribution Share-Alike 4.0 International license`
3. **David Revoy misc comics (`The Magic of Christmas`, `Trophy Hunting`, `Pepper and SuperFlu`)** (`framagit.org/peppercarrot/webcomics/-/raw/master/misc/.../info.json` & `peppercarrot.com/en/webcomic-misc/2022-11-09_Pepper-and-Superflu.html`):
   > `"license": "cc-by"` (`The Magic of Christmas`, `Trophy Hunting`) and `"license": "cc-by-sa"` / `"Creative Commons Attribution Share-alike 4.0 International"` (`Pepper and SuperFlu`) — all published pre-`2026-10-08`.
4. **Wuffle** (`https://web.archive.org/web/20220502051735/https://www.wufflecomics.com/free-license/`):
   > `Wuffle comics uses “CC0 1.0 Universal (CC0 1.0)” or “NO COPYRIGHT” policy. That simply means that Wuffle comics are in the public domain for everyone’s FREE USE. You can copy, modify, distribute, and perform the work, even for commercial purposes, all without asking permission.`
   Wikimedia Commons file pages (`File:Wuffle_Comics.png`, `File:Piti_Yindee_-_Wuffle_-_Farming_Foxxo_(2013)_-_Front_Cover.jpg`): `{{CC0}}`.
5. **Mimi & Eunice** (`https://mimiandeunice.com/about/`):
   > "For lack of a better option, all Mimi & Eunice cartoons are released under Creative Commons Attribution-Share Alike, also known as copyleft."
6. **Homem-Grilo** (`https://homemgrilo.com/sobre/`):
   > "Os quadrinhos do Homem-Grilo, além de serem publicados gratuitamente aqui no site, estão sob uma licença livre Creative Commons, que permite que qualquer um possa copiar, compartilhar e redistribuir essas obras em qualquer suporte ou formato, assim como transformar, remixar e criar outras obras a partir das nossas, mesmo que para uso comercial, desde que seja dado o crédito apropriado aos autores, que seja indicado a fonte das obras, e que qualquer obra derivada seja distribuída sob a mesma licença" (links to `https://creativecommons.org/licenses/by-sa/4.0/deed.pt-br`).
7. **NASA works (`First Woman`, `Astrobiology`)** (`https://www.nasa.gov/nasa-brand-center/images-and-media/`):
   > "NASA content – images, audio, video, and media files used in the rendition of 3-dimensional models, such as texture maps and polygon data in any format – generally are not subject to copyright in the United States. ... NASA content used in a factual manner that does not imply endorsement may be used without needing explicit permission. NASA should be acknowledged as the source of the material."
   Wikimedia Commons (`File:First_Woman_issue_1_Dream_to_Reality.pdf`, `File:First_Woman_issue_2_Expanding_Our_Universe.pdf`): `{{PD-USGov-NASA}}`.
8. **Other US Federal Government comics**:
   - `File:The_Junior_Disease_Detectives_-_Operation_Outbreak.pdf`: `{{PD-USGov}}`
   - `File:NRO_Story_Comic_Book_2024.pdf`: `{{PD-USGov-NRO}}`
9. **Classic Worldwide Public Domain**:
   - *Hokusai Manga* (`File:Abe_Seimei_and_Ashiya_Doman_Hokusaimanga.jpg`): `{{PD-Japan}}{{PD-1996 |country=JP }}` (author died 1849).
   - *Little Nemo in Slumberland* (`archive.org/metadata/LittleNemo1905-14FromWinsorMccayAsCbz`): `"licenseurl": "http://creativecommons.org/publicdomain/zero/1.0/"`; Commons `File:Little_Nemo_buildings.jpg`: `{{PD-old}}` (author died 1934).
   - *Dreams of the Rarebit Fiend* (`File:Dreams_of_the_Rarebit_Fiend_(Stokes_1905)_cover.jpg`): `{{PD-US}}` (published 1905; author died 1934).
   - *Max and Moritz* (`File:Max_und_Moritz_tinted_1.png`): `{{PD-Art|PD-old-auto-expired|deathyear=1908}}`.
10. **Golden Age US Public Domain**:
    - *Adventures Into the Unknown* (`File:Adventures_Into_the_Unknown_No_1.jpg`): `{{PD-US-no-renewal}}` (*"The copyright has expired."*); IA `AdventuresIntoTheUnknown1-112`: `"licenseurl": "http://creativecommons.org/publicdomain/mark/1.0/"`.
    - *Jumbo Comics* (`File:Jumbo_Comics_82.djvu`): `{{PD-scan}} {{PD-US-no-renewal}}`; IA `jumbo-comics-105-november-1947`: `"licenseurl": "https://creativecommons.org/publicdomain/mark/1.0/"`.
    - *Silver Streak Comics* (`File:Silverstreak_001.jpg`): `{{PD-US-no-renewal}}`; IA `daredevil-by-lev-gleason-silver-streak-comics`: `"licenseurl": "https://creativecommons.org/publicdomain/mark/1.0/"`.
    - *Buck Rogers (1929)* (`File:BuckRogersDailyNewspaperStrips-1929.pdf`): `{{PD-US-expired}}`.
    - *Joe Palooka (1930)* (`File:Joe_Palooka_1930.pdf`): `{{PD-US-expired}}{{PD-old-70}}`.

### Honest Quality & Gap Assessment (and Fallback Proposal)

The real PD/CC pool above is legally clean and rich enough to fill a 5-column Library (20+ covers) and multi-chapter paged reading (*Pepper&Carrot*, *Wuffle*, *First Woman*, *Astrobiology*, *Adventures Into the Unknown*, *Little Nemo*). However, **two real aesthetic gaps exist**:

1. **No native high-res vertical-scroll (webtoon) comic found under CC0 / CC-BY / CC-BY-SA / PD.** Mainstream webtoon platforms (WEBTOON Canvas, Tapas, GlobalComix) default to All Rights Reserved with no CC license filter, and the verified open-licensed webcomics (*Pepper&Carrot* `2481×3503`, *Wuffle* `1000×1429`, *MiniFantasyTheater* `3840×3840`, *Mimi & Eunice* horizontal strips) publish in traditional page or square layouts.
2. **No modern black-and-white Japanese manga under CC0 / CC-BY / CC-BY-SA / worldwide PD.** The only verified Japanese manga in the pool is *Hokusai Manga* (1814–1878 woodblock sketchbooks). A pure PD/CC Library grid looks like a **global comics & graphic novels shelf** (fantasy webcomics + NASA sci-fi graphic novels + vintage pulp covers) rather than a Japanese manga shelf.

**Fallbacks (flagged as Choice 1 in Section 7):**
- **Webtoon shot fallback A (recommended for pure real-content path):** Slice one multi-panel chapter of *Pepper&Carrot* (CC BY 4.0 permits adaptation with attribution + change notice) or *Wuffle* (CC0, zero restriction) into a clean single-column 800 px vertical scroll strip, stacked with 0 px gaps, and tag the manga `Long Strip` so Miharchy auto-selects `webtoon` mode.
- **Full-aesthetic fallback B (hybrid):** Keep *Pepper&Carrot*, *Wuffle*, *First Woman*, *Hokusai Manga*, and *Little Nemo* as real open-culture anchors, and add a small original CC0/MIT showcase pack (original manga-style covers + 1 original vertical-scroll webtoon chapter created specifically for Miharchy's showcase).

### How Every Non-Library View Stays Copyright-Safe

| View / Surface | How it avoids copyrighted content |
| --- | --- |
| **Browse (`browse.webp`)** | Never connects to MangaDex or any live copyrighted Keiyoushi source. Instead, `ShowcaseSources.java` provides 3–4 local-file sources (*Open Comics Archive (EN)*, *Free Culture Press (EN)*, *Public Domain Vault (EN)*) plus built-in **Local source**. Browse opens *Open Comics Archive* in the redesigned two-pane layout with real filters applied (e.g. Format: Series, Sort: Popularity) over the 25-title verified CC/PD catalog — showing "In library" chips on the 18–20 library titles and 5–7 extra PD/CC titles not in the library. |
| **Updates (`updates.webp`)** | Uses `ShowcaseSources.java` + shifted JVM clocks (`start-at -5d`, `-3d`, `-1d`, `0`, or `clock.so`) so `manga.refresh` and real `u` library updates produce 4 genuine day groups (*Today*, *Yesterday*, two earlier dates) of *Pepper&Carrot*, *Wuffle*, *MiniFantasyTheater*, *First Woman*, *Astrobiology*, and *Adventures Into the Unknown* chapters, with real bookmarks and a real core download (`download.enqueue`). |
| **History & Reading Card (`reading-card.webp`)** | Real chapter reads recorded on shifted days during seeding (4–5 consecutive days for a realistic streak) across *Pepper&Carrot*, *Wuffle*, and *First Woman*. The exported `2400×1350` reading card displays only those 3 verified CC/PD covers, rendered in Miharchy's Brand look + Inter font. |
| **Trackers (optional / Settings)** | Two safe options: (a) Show Settings → Trackers with all 7 OAuth/account trackers in their real logged-out state (no fake data, no outbound network), or (b) if capturing `TrackPanel.qml` on *Pepper&Carrot*, seed one offline `tracker_pref` + `manga_track` row pointing to `https://showcase.invalid/track/1` with core's outbound HTTP proxy closed (`-Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=9`, matching `.claude/skills/verify-miharchy/scripts/shots.sh:21`) so no request ever leaves localhost. |
| **Bar Popup (`bar-popup.webp`)** | `mark.sh` runs the real `plugin/Mark.qml` against the exact same copyright-safe scratch core. Its **Up next** rows (3 titles: e.g. *Pepper&Carrot* at p. 4 / 11, *Wuffle* with 2 chapters left, *First Woman* with 1 left) and **Updates** list show exclusively verified CC/PD titles. |

### Exact Attribution Text

**For `site/index.html` footer** *(adjust list if Golden Age Group D or any single title is omitted in Stage 1)*:

> Showcase captures use open-licensed and public domain comics: *Pepper&Carrot* (ep. 1–39), *The Magic of Christmas*, and *Trophy Hunting* by David Revoy, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); *MiniFantasyTheater* and *Pepper and SuperFlu* (with Gee) by David Revoy, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); *Wuffle* by Piti Yindee, [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) (Chapter 5 re-paneled into a vertical webtoon strip); *Mimi & Eunice* by Nina Paley, [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/); *Homem-Grilo* by Cadu Simões, Fred Hildebrand et al., [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); *First Woman* and *Astrobiology Graphic Histories* courtesy of NASA (US public domain; no endorsement implied); *The Junior Disease Detectives* (CDC/USDA) and *NRO Story* (NRO) (US public domain); *Hokusai Manga* (Katsushika Hokusai), *Little Nemo in Slumberland* & *Dreams of the Rarebit Fiend* (Winsor McCay), and *Max and Moritz* (Wilhelm Busch) (public domain); and US public domain Golden Age issues (*Adventures Into the Unknown*, *Jumbo Comics*, *Silver Streak Comics*, *Buck Rogers* 1929 by Philip Francis Nowlan & Dick Calkins, *Joe Palooka* 1930) via Wikimedia Commons and Internet Archive.

**For `README.md`** *(short link/credit under `## License` or `## Disclaimer`)*:

> Showcase screenshots on the site use only public domain, CC0, CC BY, and CC BY-SA comics (including *Pepper&Carrot* by David Revoy under CC BY 4.0, *Wuffle* by Piti Yindee under CC0 1.0, NASA graphic novels, and public domain classics); full credits and license links are in the [site footer](https://aweiward.github.io/miharchy/#credits).

---

## 3. Shot List

Primary window size is **`1440×900`** (exact 16:10 aspect ratio — matches the gallery `aspect-ratio: 16/10` and the trailer's `1040×650` `.shot.std` frame!). At `1440×900`:
- Left nav rail renders **labeled** (`222 px`, threshold `>= 1280`, `window/NavRail.qml:14`).
- Content width is `1218 px`, so the detail **pane** docks cleanly at `320 px` (`window/Main.qml:106,122`) beside a **5-column** cover grid (`.claude/ui/redesign/SPEC.md` §5).

| # | Output File | View / Surface | Exact State & Mouse-First Details | Theme | Size | Trailer Reusable? |
| --- | --- | --- | --- | --- | --- | --- |
| 01 | `site/img/library.webp` | **Library** (wide hero shot) | Labeled 222 px nav rail (Downloads badge, Sync, Downloaded only / Incognito switches), category chips (*All*, *Reading*, *Webtoon*, *Plan to read*) with counts, **Up next** card row above 5-column cover grid (20 verified CC/PD titles with unread, download, and `Local` badges), docked 320 px detail **pane** on the right for *Pepper&Carrot*, and **hover** on a neighboring cover showing the angled red **Resume banner** (`Resume`), checkbox, and `…` button. | **Brand** (`#111216` + Inter) | `1440×900` | **Yes** — Scene S3 (`01 · Library`) |
| 02 | `site/img/manga.webp` | **Manga page** | Full manga page for *Pepper&Carrot* (ep01–ep39): blurred cover backdrop fading into canvas, 212×318 hero cover, status & source chips, primary **Resume chapter N** button + In library / Categories / Tracking / Download / Notes buttons, genre chips, expanded description, Markdown note box, and chapter list with read chapters muted, bookmark star, and download checkmark. | **Brand** | `1440×900` | **Yes** — optional detail beat |
| 03 | `site/img/reader-paged.webp` | **Reader (paged + HUD)** | *Pepper&Carrot* (e.g. ep38 or ep06, clean full-color page) in paged mode with the **auto-hiding Reader HUD** revealed via top-edge hover: translucent elevated top bar (title, chapter, mode, settings/chapters/`…` icon buttons) and bottom page scrubber bar with page count. Demonstrates mouse-first reading controls. | **Brand** | `1440×900` | **Yes** — Scene S5 (`03 · Reader`, paged card) |
| 04 | `site/img/reader-settings.webp` | **Reader (settings side panel)** | Paged reader with the redesigned tabbed **Reader settings panel** (`s`) open on the right (`Display` or `Filters` tab showing 1-click choice chips, switches for Crop borders / Auto levels / Smart background, or live 3×3 tap-zone legend). | **Brand** | `1440×900` | Optional (clean reader-customization beat) |
| 05 | `site/img/reader-webtoon.webp` | **Reader (webtoon)** | Long-strip vertical scroll comic (*Pepper&Carrot* / *Wuffle* CC-BY/CC0 vertical strip, or bespoke CC0 webtoon per Choice 1) scrolled mid-chapter with HUD hidden so the seamless full-color vertical strip fills the center column cleanly. | **Brand** | `1440×900` | **Yes** — Scene S5 (`03 · Reader`, webtoon card) |
| 06 | `site/img/updates.webp` | **Updates** | 4 shifted-clock day groups (*Today*, *Yesterday*, two earlier dates) from real library updates, showing cover thumbnails, bookmark stars, downloaded checkmark, hovered row with play/checkbox controls, and the **docked detail pane** on the right. | **Brand** | `1440×900` | **Yes** — Scene S7 (`04 · Updates`) |
| 07 | `site/img/browse.webp` | **Browse (two-pane + filters)** | Redesigned two-pane Browse: Sources / Extensions / Feed segment + global search bar at top, 276 px left source list (real icons, pinned source, Local source), right 5-column cover grid of *Open Comics Archive* with active filter badge and "In library" chips on already-followed titles. | **Brand** | `1440×900` | **Yes** — Scene S4 (`02 · Browse`) |
| 08 | `site/img/library-omarchy.webp` | **Library (Omarchy theme)** | Same Library view with **"Follow the Omarchy theme"** toggled ON under Tokyo Night (`colors.toml` + `shell.toml`), proving live color theming while keeping Inter typography. Sells the optional Omarchy theme alongside the Brand default. | **Omarchy (Tokyo Night)** | `1440×900` | **Yes** — theme-switch beat in new trailer |
| 09 | `site/img/reading-card.webp` | **Reading card** | Native `2400×1350` export saved by `ReadingCard.qml` (`S`) from real shifted-day History reads: 7-day chapters count, manga in progress, multi-day streak, date range, and 3 verified CC/PD covers (*Pepper&Carrot*, *Wuffle*, *First Woman*). | **Brand** (`#111216` + Inter) | `2400×1350` | **Yes** — Scene S8 (`05 · Stats`) |
| 10 | `site/img/bar-popup.webp` | **Omarchy bar mark + popup** | Real `plugin/Mark.qml` and its popup rendered offscreen at `QT_SCALE_FACTOR=2` (`1520×1600` crop) in Tokyo Night against the same copyright-safe scratch core: unread update count badge, 3 **Up next** rows, and recent updates list. | **Omarchy (Tokyo Night)** | `1520×1600` | **Yes** — Scene S10 (`07 · Bar + Sync`) |

*Note on History / Upcoming / Statistics / Palette:* The trailer's S9 (`06 · Keys`) uses a synthetic keycap/JSON animation, and S10 pairs `bar-popup.webp` with the sync diagram. If the site gallery wants to stay tight (8–9 tapes instead of 10), `reader-settings.webp` can be kept as a secondary/optional capture or paired beside `reader-paged.webp`. Every window capture (`01`–`08`) is `1440×900` (16:10), giving the trailer uniform framing with zero aspect-ratio cropping.

---

## 4. Tooling Changes (`site/tools/`)

Keep the core rule: **every window capture is the real window, driven offscreen by `.claude/skills/verify-miharchy/scripts/drive.sh`, never painted, edited, or faked.**

| File | Current Behavior | Required Change |
| --- | --- | --- |
| `site/tools/pick.py` | Queries `api.mangadex.org` for ongoing copyrighted English manga. | **Retire / replace** with `site/tools/fetch-assets.py` (reads a pinned `site/tools/catalog.json` manifest with title, author, license, source URL, and SHA-256 checksums; downloads verified CC/PD covers/chapters into `$MIHARCHY_VERIFY_DIR/assets/`, converts PDFs to CBZ via `pdftoppm`/`magick` + `zipfile`, and optionally slices the CC-BY/CC0 webtoon strip). Never commits downloaded comic binaries into the repo. |
| `site/tools/ShowcaseSources.java` *(new)* | Does not exist (currently `core.sh seed` installs the live Keiyoushi repo + MangaDex). | Add a small local-file `SourceFactory` jar modeled on `.claude/skills/verify-miharchy/shots/ShotSources.java` (3–4 clean sources with custom SVG/PNG source icons, real `FilterList` widgets, real chapter upload dates per stage, and an `OkHttpClient` serving covers/pages strictly from `$MIHARCHY_SHOWCASE_ASSETS`). Build & sign it into the scratch core's `extensions/` directory with a localhost HTTPS `index.json` (reusing the pattern from `.claude/skills/verify-miharchy/scripts/shots.sh:25-70`) and disable outbound HTTP (`-Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=9`) during capture so captures are 100% deterministic and offline. |
| `site/tools/seed.py` | Hardcodes 26 MangaDex series (`LIBRARY`, `STAGES`, `MANGADEX`), runs live MangaDex searches. | Rewrite to read `site/tools/catalog.json`: (1) place the 2 Local-source titles (*Hokusai Manga*, *Little Nemo*) into `$RUN/core/data/local/` with `cover.jpg`, `details.json`, and `.cbz`/`.epub` chapters; (2) seed the 18 showcase-extension titles across stages A (`-5d`), B (`-3d`), C (`-1d`), D (`0`) using real `source.search` + `manga.update` + `manga.refresh` on shifted clocks (`start-at` or `clock.so`) so Updates day groups are 100% genuine core fetches; (3) in `finish`, record real multi-day `chapter.update` read state (across days `-4d`..`0` so Reading Card has a multi-day streak!), add 2 bookmarks, 1–2 real `download.enqueue` downloads, and Markdown notes on *Pepper&Carrot*. |
| `site/tools/start-at` | Preloads `libfaketime` (`FAKETIME_LIB`) into core's JVM. | Keep `start-at` working, OR optionally allow using the lightweight `clock.so` from `.claude/skills/verify-miharchy/shots/clock.c` (zero external `libfaketime` build needed on Arch, already proven deterministic in `shots.sh`). Document whichever clock shifter is default in `site/tools/README.md`. |
| `site/tools/steps/gallery.js` | Hardcodes `"Yotsuba&!"`, assumes 7-column grid (`Math.floor(i / 7)`), injects manual `bg` rect, uses fixed `15000 ms` sleeps, runs at `1280×800`. | Replace with deterministic readiness helpers (like `.claude/skills/verify-miharchy/shots/shots.js`'s `steady()`, `paneSettled()`, `libraryUp()`, `mangaUp()`, `pageUp()`). Drop manual `bg` rect (`driver.qml.part:53` already injects `vBackground`). Drive at **`1440×900`**. Capture: `s1-library.png` (with `hover()` on a neighboring cover cell so the Resume banner + checkbox/`…` show!), `s2-manga.png` (*Pepper&Carrot* full page), `s3-reader-paged.png` (with `hover(reader, reader.width / 2, 10)` so the HUD reveals), `s4-reader-settings.png` (`s` panel open), and `s6-updates.png` (after real `u` library update, with docked pane + hovered row). |
| `site/tools/steps/webtoon.js` | Hardcodes `"Eleceed"` and fixed scroll offsets (`contentY = 40000`). | Target the verified showcase webtoon title (`catalog.json` `webtoonTitle`), run at `1440×900`, scroll to a clean mid-chapter frame with HUD hidden (`!reader.hudShown`), grab `s5-reader-webtoon.png`. |
| `site/tools/steps/browse.js` | Opens MangaDex and toggles MangaDex-specific filters (`Suggestive`, `Award Winning`, `Doujinshi`). | Open *Open Comics Archive* in the redesigned two-pane Browse at `1440×900`, apply showcase filters via `F` (e.g. Format + Sort), wait for `listed()`, grab `s7-browse.png`. |
| `site/tools/steps/omarchy.js` *(new)* | Does not exist. | Toggle `followOmarchyTheme` on (via `meta.set` before launch or Settings row click, with Tokyo Night in `$RUN/home/.local/state/omarchy/current/theme`), wait for `theme.themed && libraryUp()`, grab `s8-library-omarchy.png` at `1440×900`. |
| `site/tools/steps/card.js` | Grabs History and saves Reading Card via `S`. | Update to wait for `readingCard.phase === "ok"` and covers loaded, run in Brand look (default) so the exported `2400×1350` card uses `#111216` + Inter. |
| `site/tools/mark.sh` | Runs `plugin/Mark.qml` offscreen in Tokyo Night against `$RUN/core/core.json`. | Keep as-is; verify `mark-popup.png` renders cleanly with the copyright-safe scratch core's Up next & Updates entries. |
| `site/tools/images.sh` | Hardcodes old 8 capture filenames (`g1-library`…`reading-card`). | Update file list to the new 9–10 captures (`library`, `manga`, `reader-paged`, `reader-settings`, `reader-webtoon`, `updates`, `browse`, `library-omarchy`, `reading-card`, `bar-popup`), encode to `site/img/*.webp`, and optionally mirror trailer-reusable `.webp` files into `site/tools/trailer/assets/img/` (or symlink-free copy, since `omarchy plugin validate .` forbids symlinks). |
| `site/tools/render/render.js` | Checks `'JetBrains Mono'` and `'Noto Sans JP'` fonts and screenshots `.box` at `1280×400` for `site/banner.png`. | Update font checks to match the refreshed `site/index.html` fonts (e.g. `'Inter'` if adopted per Choice 4), keep zero-horizontal-overflow assertion at `1440×900` and `390×844`, and ensure `site/banner.png` matches the updated hero framing. |
| `site/tools/README.md` | Rules require MangaDex `pick.py`, safe/no-doujinshi rating, and *"The covers and pages belong to their authors and publishers."* | Replace the MangaDex rule with the **Copyright-Safe Content Rule** (only PD, CC0, CC-BY, CC-BY-SA; verified source URLs & checksums in `catalog.json`; offline `ShowcaseSources.java`; mandatory attribution in footer/README), update the script table, capture mapping, and 6-step recipe (`1440×900` sizes + `fetch-assets.py`). |

---

## 5. README and Site Copy Plan (Outline)

This is an architectural copy outline (not final prose), designed to preserve the punchy, direct tone and GitHub-star engagement of the `2a34333` refresh while reflecting the redesigned app and honest platform facts.

### Positioning & Platform Honesty

- **Hero pitch direction:** *"Mihon for Desktop"* — Miharchy brings Keiyoushi extensions, Mihon-compatible backup sync, and a fast, self-contained desktop reader (**Brand look** + Inter by default, optional **Omarchy theme**), built for **both mouse and keyboard** without compromise.
- **Strict platform honesty (no overpromising):** Today the code supports **Linux** — packaged as an **Omarchy** plugin (`omarchy plugin add`, Arch + Hyprland + Quickshell + systemd user service + `wl-copy`/`xdg-open`). While the window itself obeys the **any-OS rule** for visuals (ships its own brand palette and Inter font with zero OS-theme dependency, ADR 0011), **do not claim macOS, Windows, or generic-distro installers exist yet**. State clearly: *"Currently built and packaged for Omarchy (Arch + Hyprland)"* (with `window/miharchy` + `core/` running on Linux/Wayland/Quickshell).

### `README.md` Outline

1. **Banner hero (`site/banner.png`):** Updated hero banner (`1280×400`) with the new pitch line and crisp `alt` text. Badges stay (Release, Omarchy Plugin Marketplace, MIT License).
2. **Two-sentence pitch + live site link:**
   - Lead with the **Mihon for Desktop** value prop: Keiyoushi extensions, local `miharchy-core` server (no Suwayomi, no cloud, no account), bidirectional `.tachibk` sync with Mihon/TachiyomiSY/Komikku, mouse & keyboard parity, and brand look with optional Omarchy theme.
   - Link to `aweiward.github.io/miharchy` for the full screenshot gallery.
3. **Highlights (tight, 6–7 bullets — keep, cut, add):**
   - **Keep & sharpen:** *Peek* (`SUPER + M` over any Hyprland workspace, Up next + Catch-up), *Mihon sync* (three-way `.tachibk` merge via Syncthing, no account), *Offline reading* (parallel downloads, auto-download, download ahead, `d` before a trip).
   - **Rewrite:** *Keyboard-first* → **Mouse and keyboard, equal footing** (labeled nav rail, docked side pane across Library/Updates/History, Up next row, angled Resume banner on hover, right-click menus, auto-hiding Reader HUD, 1-click panels, plus vim keys, `:` palette, and `keys.json` rebinding).
   - **Expand:** *Clean pages & Reader* (5 reading modes, auto-hiding HUD + scrubber, border crop, auto levels, Mihon color filters, vibrance/sharpen, smart background, wide-page split/rotate, split tall images, optional native page view).
   - **Add:** **Brand look, or your Omarchy theme** (ships its own dark palette and Inter font by default; flip one Settings switch to follow your live Omarchy theme colors).
   - **Update:** *Also included* (two-pane Browse with source filters & WebView login `W`, local `.cbz`/`.cbr`/`.7z`/`.epub`, 9 trackers incl. Komga & Kavita, Upcoming & smart updates, bulk migration, Feed & saved searches, Statistics & Reading card, Library check).
4. **Install & Update (fix facts):**
   - State exact requirement honestly: **Omarchy** (Arch Linux + Hyprland + Omarchy shell).
   - Keep `omarchy plugin add https://github.com/Aweiward/miharchy --enable` and Setup summary (12 confirmed steps, no hidden `sudo`).
   - Update instructions: fix `"new version   Q restart"` → *"the rail shows **New version** within half a minute (click it or press `Q` to restart)"*.
5. **Day-one controls (compact table):**
   - Keep the fast-scan key table, add `i` (pane / Reader HUD), `t` (reader chapter list), `Ctrl+Right` (focus pane), and note right-click / rail / toolbar / Resume banner mouse equivalents right below.
6. **Star it, report it (engagement):**
   - Keep the concise, genuine star CTA + Issues link + Omarchy Plugin Marketplace link. Frame for desktop manga readers and Mihon users on Omarchy/Linux.
7. **Disclaimer, Docs, Develop, License + Showcase Credits:**
   - Update `Docs` blurbs to match refreshed `docs/guide/*.md`.
   - Keep `Develop` commands and `License` third-party attribution (Mihon Apache-2.0, NanoYomi MPL-2.0); add the 1-sentence showcase screenshot open-license credit linking to the site footer.

### `site/index.html` Outline

1. **Hero (`#hero`):** Logo mark, title, new **"Mihon for Desktop"** pitch + honest Linux/Omarchy install bar with copy button, tags (`Omarchy / Linux`, `Mouse + Keyboard`, `Keiyoushi extensions`, `Syncs with Mihon`, `MIT`).
2. **Trailer (`#trailer`):** Keep slot ready; note that `trailer.mp4` is rebuilt in the follow-up right after this refresh (or temporarily hide `#trailer` until the copyright-safe trailer is rendered so no copyrighted video remains published — recommended!).
3. **Gallery (`#window`):** Replace lede (*"Brand look by default, or follow your Omarchy theme live — every capture below is the real window at 1440×900 using open-licensed & public domain comics"*). Show the 9 new `site/img/*.webp` captures (`01 Library` wide, `02 Manga page`, `03 Paged reader + HUD`, `04 Reader settings` or `Webtoon`, `05 Updates`, `06 Two-pane Browse` wide, `07 Omarchy theme`, `08 Reading card` wide).
4. **The Bar (`#bar`):** New copyright-safe `bar-popup.webp` + crisp bullets (mark count, Up next, updates, sync indicator, notifications, behind warning).
5. **The Peek (`#peek`):** Keep the 3-node diagram (`Any workspace → Super + M → Special workspace`) and tighten bullets (mention clickable Continue/Next manga buttons on Catch-up).
6. **Sync with Mihon (`#sync`):** Keep the 3-node diagram (`Phone ⇄ Sync folder ⇄ Desktop`) and 3 steps; mention the left nav rail's Sync button + status dot.
7. **Capabilities Grid (`#features`):** **Cut `#next` ("B-side / And more") completely** and merge all post-v1.2.0 and redesign capabilities cleanly into one cohesive grid (Mouse & Keyboard parity, Side Pane & Up Next, Brand Look + Omarchy Theme, Five Reading Modes + HUD, Scan Cleanup & Color Filters, Native Page View, Keiyoushi Extensions & WebView Login, Local Manga, Parallel Downloads & Trip Mode, Upcoming & Smart Updates, 9 Trackers incl. Komga/Kavita, Backups/Restore/Sync, Migrate & Library Check, Statistics & Reading Card, Rebindable Keys, Privacy & Notifications).
8. **Install (`#install`):** Same honest `omarchy plugin add` command + 12 Setup step cards + note that Setup works by mouse or keyboard.
9. **Footer (`#credits`):** Keep MIT + repo link + Mihon/NanoYomi/Omarchy build credit + non-affiliation disclaimer, and replace the old copyright disclaimer with the **exact CC / Public Domain attribution block** from Section 2.

---

## 6. Build Stages

Four self-contained stages, ending cleanly before the HyperFrames trailer redo. Each stage stays on a feature branch (never `main` or `stable`).

| Stage | Scope & Files | Pass / Fail Check |
| --- | --- | --- |
| **1. Copyright-safe catalog & capture tooling** | `site/tools/catalog.json`, `site/tools/fetch-assets.py`, `site/tools/ShowcaseSources.java`, `site/tools/seed.py`, `site/tools/steps/{gallery,webtoon,browse,omarchy,card}.js`, `site/tools/images.sh`, `site/tools/README.md` (retire `site/tools/pick.py`) | `fetch-assets.py` downloads and verifies SHA-256 of every listed PD/CC title (zero NC/ND/copyrighted assets). Scratch core seeds cleanly across shifted days with outbound proxy blocked (`-Dhttps.proxyPort=9`), producing 20 library titles (incl. 2 local manga), 4 Updates day groups, bookmarks, downloads, and a multi-day History streak. `git status` shows zero downloaded binary assets tracked in git. |
| **2. Offscreen captures & WebP pipeline** | `site/img/{library,manga,reader-paged,reader-settings,reader-webtoon,updates,browse,library-omarchy,reading-card,bar-popup}.webp`, `site/miharchy.svg` | All 10 captures succeed via `drive.sh` (`1440×900`, `QT_QUICK_BACKEND=rhi`) and `mark.sh` with zero `step-error`, `miharchy: refused`, or QML errors in `window.log`/`drive.log`. Visual inspection confirms: 5-column Library + 222 px rail + 320 px pane + Up next + hovered Resume banner; clean Reader HUD; Brand look `#111216` + Inter on brand shots and Tokyo Night on `library-omarchy.webp`; zero copyrighted titles or covers in any image. |
| **3. Site, banner & guide docs refresh** | `site/index.html`, `site/banner.png`, `site/tools/render/render.js`, `docs/guide/{library,reader,reading-card,setup,peek,offline,sync,suwayomi}.md` | `node site/tools/render/render.js` reports `0` horizontal overflow px at `1440×900` and `390×844`, all fonts loaded, and writes a crisp `1280×400` `site/banner.png`. Visual inspection of `site-desktop.png`, `site-phone.png`, and `site/banner.png` passes. Every `docs/guide` drift item from Section 1 is resolved and matches code; `#trailer` either hides old copyrighted video or links cleanly to the upcoming trailer stage. |
| **4. README refresh & final validation** | `README.md` | Every Section 1 drift item in `README.md` is resolved; no platform is promised that the code does not support; exact CC/PD attribution links are present; `omarchy plugin validate .` passes (no symlinks, valid `manifest.json`); `cd window && npm test` passes; all `site/img/*.webp` files are verified ready for `site/tools/trailer/` reuse. |

---

## 7. Open Choices for Kevin

1. **Showcase library aesthetic & Webtoon source**
   - **Option A (Recommended):** Use the verified real CC/PD catalog (20 titles: *Pepper&Carrot* as the hero paged manga, *Wuffle*, *MiniFantasyTheater*, *First Woman*, *Astrobiology*, *Hokusai Manga*, *Little Nemo*, etc.) and slice one *Pepper&Carrot* (CC BY 4.0) or *Wuffle* (CC0) chapter into a single-column vertical strip for `reader-webtoon.webp`, noting the adaptation in the footer. Fast, 100% real art, zero original illustration effort.
   - **Option B (Hybrid):** Keep *Pepper&Carrot*, *Wuffle*, *First Woman*, *Hokusai Manga*, and *Little Nemo*, and commission/create an original CC0 showcase pack of modern manga-style covers plus 1 original full-color vertical-scroll webtoon chapter. Best manga/manhwa visual match, but adds an art-creation dependency before Stage 2.
   - **Option C (Unaltered paged-in-webtoon):** Use the verified real CC/PD catalog with zero re-paneling, opening *Pepper&Carrot* or *First Woman* directly in `webtoon` scroll mode. Simplest legally, but `reader-webtoon.webp` looks like stacked comic pages rather than a native vertical-scroll webtoon.
   - **Decided:** Option A — re-panel one *Wuffle* chapter (CC0) into a single-column vertical strip for `reader-webtoon.webp`, and note the adaptation in the credits data.

2. **Public domain jurisdiction bar**
   - **Option A (Recommended):** Keep the showcase strictly **worldwide-safe** (CC0, CC BY 4.0, CC BY-SA 3.0/4.0, authors died ≤ 1955, plus US federal government works) and skip US-only non-renewed 1940s–1950s Golden Age comics (*Adventures Into the Unknown*, *Jumbo Comics*, *Silver Streak*). Avoids any EU/UK/Japan life+70 copyright ambiguity for non-US visitors on GitHub Pages.
   - **Option B:** Include the verified US Public Domain Golden Age titles (`PD-US-no-renewal` / Internet Archive PDM 1.0) to widen cover variety and pad Browse's non-library catalog to 25+ titles.
   - **Decided:** Option B — include the verified US-only public domain Golden Age titles (Group D) as well as the worldwide-safe set.

3. **Site & banner visual identity (`site/index.html` and `site/banner.png`)**
   - **Option A (Recommended):** Align the showcase site and README banner to the redesigned window's **Brand look** — Inter body/display typography (with JetBrains Mono kept only for install commands/keycaps), `#111216` / `#171920` / `#20232C` surface tiers, subtle `borderSubtle` borders, and drop the animated CRT scanline overlay — so the site and the app look like one product.
   - **Option B:** Keep the existing retro VHS/CRT/halftone + all-`JetBrains Mono` site identity (`Side A / Side B / REC`) and only swap in the redesigned screenshots, copy, and credits.
   - **Decided:** Option A — match the app's Brand look (applies to Stage 3).

4. **Handling the old copyrighted trailer before the trailer redo**
   - **Option A (Recommended):** Temporarily remove/comment out the `#trailer` `<section>` (and remove the old copyrighted `site/img/trailer.mp4` / `trailer-poster.webp`) in Stage 3 so the refreshed site publishes with **zero copyrighted material immediately**, then restore `#trailer` in the follow-up trailer refresh PR.
   - **Option B:** Keep the old trailer live on `site/index.html` until the HyperFrames trailer redo lands in the next branch, and ship both changes to GitHub Pages together.
   - **Decided:** Option A — remove the old trailer in Stage 3.
