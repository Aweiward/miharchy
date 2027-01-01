# Showcase capture tools

These scripts make the pictures on the showcase page: `site/img/*.webp`, `site/banner.png` and the page previews.
The Pages workflow leaves this folder out of the published site.

Run them from a dev checkout only.
They write into `site/` and `site/tools/render/node_modules/`.
Never run them inside an installed clone (`~/.config/omarchy/plugins/miharchy`): the shell reloads the plugin on any write there.

## Rules for the captures

- **Real window only:** Every window capture is the real window, driven offscreen by the verify skill's `drive.sh` at `1440×900` (`QT_QUICK_BACKEND=rhi`). Do not paint, edit or fake a capture. Only the *Wuffle* CC0 vertical strip itself is a prepared comic input (`fetch-assets.py`), and its page data is what the reader loads.
- **Copyright-safe content only:** Every title in `catalog.json` must be verified **Public Domain**, **CC0 1.0**, **CC BY 4.0**, or **CC BY-SA 3.0/4.0** — no NC, no ND, no "free to read", no unauthorized translations, and no MangaDex or live third-party catalogs. Pin every title to its exact verified URL/version; keep *Pepper&Carrot* (`ep01`–`ep39`) and *MiniFantasyTheater* (`001`–`040`) strictly to items published before `2026-10-08`. Keep `credits.json` and the site footer attributions in sync with `catalog.json`.
- **No binaries in git:** Downloaded comics, PDFs, CBZs, extracted pages, and source icons live exclusively outside git under `$MIHARCHY_VERIFY_DIR/assets/`. Never commit downloaded comic assets.
- **Zero external network during capture:** `ShowcaseSources.java` serves every cover and page from `$MIHARCHY_SHOWCASE_ASSETS` inside its OkHttp interceptor and blocks any non-`showcase.invalid` host. `start-at` also configures core's JVM proxy to `127.0.0.1:9` (or a local logging proxy via `MIHARCHY_SHOWCASE_PROXY_PORT`) so zero requests leave `127.0.0.1`.
- **Real shifted-clock dates:** Updates day groups and multi-day History/Reading Card streaks come from real miharchy-core API calls on shifted clocks (`start-at`). Never edit dates in `core.db`.
- **Scratch core only:** Always run against a throwaway core in `$MIHARCHY_VERIFY_DIR` (core's data and `core.json` live in `$MIHARCHY_VERIFY_DIR/core`). Never use port 4591, `~/.config/miharchy`, a personal library, or `~/.config/omarchy/plugins/miharchy`.
- **Bar mark capture:** The bar picture is the real `plugin/Mark.qml` and its popup against the same copyright-safe scratch core. The bar around it (workspaces, clock, tray) is a stand-in, and the page caption says so.

## The scripts

| File | What it does |
| --- | --- |
| `catalog.json` | Pinned manifest of the 21 verified CC/PD showcase titles (16 in Library incl. 2 Local-source titles, 5 Browse-only), their verified URLs, licenses, categories, and staged chapters. |
| `credits.json` | Structured attribution data (title, author, license, links, pinned version, and adaptation note for the *Wuffle* vertical strip) rendered by the site in Stage 3. |
| `fetch-assets.py` | Downloads every pinned comic file into `$MIHARCHY_VERIFY_DIR/assets/raw/`, enforces the pre-`2026-10-08` pin, extracts covers and chapter pages, re-panels *Wuffle* Ch. 5 (*The Carrot Hunt*, CC0) into a single-column vertical strip, prepares the 2 Local-source folders, draws source icons, and writes `manifest.json`, `catalog.tsv`, `chapters.tsv`, and `checksums.json`. |
| `ShowcaseSources.java` | Offline `SourceFactory` extension exposing 4 open-catalog sources (*Open Comics Archive*, *Free Culture Press*, *Public Domain Vault*, *Quadrinhos Livres*) with working filters and staged releases, serving files strictly from `$MIHARCHY_SHOWCASE_ASSETS` with zero outbound network. |
| `start-at <offset>` | Starts the run's scratch miharchy-core with its JVM wall clock shifted (`-5d`, `-4d`, `-3d`, `-2d`, `-1d`, or `0` for real clock) via `clock.so` (or `FAKETIME_LIB` if set), with outbound HTTP/HTTPS blocked. |
| `halt` | Stops the scratch core and keeps its database (`core.sh stop`). `core.sh wipe` deletes it. |
| `seed.py <install\|A\|read-4d\|B\|read-2d\|C\|D\|finish\|phone>` | Compiles & signs `ShowcaseSources.java` into the scratch core, copies the 2 Local-source titles, seeds the 16-title showcase library across shifted days for 4 Updates day groups and a 6-day Reading Card streak, and sets bookmarks, Markdown notes, and real downloads. `phone` reads on from a copy and exports the phone's backup for the trailer. |
| `steps/gallery.js` | Drive steps (`1440×900`, Brand look): Library (with hovered Resume banner), *Pepper&Carrot* Manga page, Paged reader with HUD revealed, Reader settings side panel, and Updates after a real `u` library update. |
| `steps/webtoon.js` | Drive steps (`1440×900`, Brand look): Webtoon long-strip reader on *Wuffle* Ch. 5 (*The Carrot Hunt* vertical strip), scrolled mid-chapter with HUD hidden. |
| `steps/browse.js` | Drive steps (`1440×900`, Brand look): Two-pane Browse on *Open Comics Archive* with `Format: Series` filter applied. |
| `steps/omarchy.js` | Drive steps (`1440×900`, Omarchy theme): Library with "Follow the Omarchy theme" enabled under Tokyo Night. |
| `steps/card.js` | Drive steps (`1440×900`, Brand look): History, Reading card (`c`), and native `2400×1350` export (`S`) into the run home. |
| `mark.sh` | Renders the real bar mark (`plugin/Mark.qml`) and its popup offscreen in a stand-in Tokyo Night bar (`mark/harness.qml`, `mark/KeyboardPanel.qml`). |
| `images.sh` | Converts all 10 captures to `site/img/*.webp` with ImageMagick and copies `icons/miharchy.svg` to `site/`. |
| `trailer/build.sh <track.mp3>` | Films the real window at 60 fps and builds both trailer cuts and their posters (`trailer/STORYBOARD.md`). It seeds its own scratch core. |
| `render/render.js` | Renders full-page previews of `site/index.html` (desktop, phone) and writes `site/banner.png` from the hero. |

| Capture in `$MIHARCHY_VERIFY_DIR/evidence/` | Made by | Becomes | Size |
| --- | --- | --- | --- |
| `s1-library.png` | `steps/gallery.js` | `site/img/library.webp` | `1440×900` |
| `s2-manga.png` | `steps/gallery.js` | `site/img/manga.webp` | `1440×900` |
| `s3-reader-paged.png` | `steps/gallery.js` | `site/img/reader-paged.webp` | `1440×900` |
| `s4-reader-settings.png` | `steps/gallery.js` | `site/img/reader-settings.webp` | `1440×900` |
| `s5-reader-webtoon.png` | `steps/webtoon.js` | `site/img/reader-webtoon.webp` | `1440×900` |
| `s6-updates.png` | `steps/gallery.js` | `site/img/updates.webp` | `1440×900` |
| `s7-browse.png` | `steps/browse.js` | `site/img/browse.webp` | `1440×900` |
| `s8-library-omarchy.png` | `steps/omarchy.js` | `site/img/library-omarchy.webp` | `1440×900` |
| `reading-card.png` (from `home/Pictures/Miharchy/reading-card-*.png`) | `steps/card.js` | `site/img/reading-card.webp` | `2400×1350` |
| `mark-popup.png` | `mark.sh` | `site/img/bar-popup.webp` | `1520×1600` |

## What you need

- JDK 21+ (`javac`, `jar`, `jarsigner`, `keytool`) and a C compiler (`cc`, to compile `clock.so`).
- `jq`, `curl`, `openssl`, `python3` (with `Pillow`), `pdftoppm`, `ddjvu`, `bsdtar`, `quickshell`, `imagemagick`, `chromium`, `nodejs`, and `npm`.
- An Omarchy install (`$OMARCHY_PATH/shell` and `themes/tokyo-night`, default `~/.local/share/omarchy`) for `mark.sh` and `steps/omarchy.js`.

## Clock shifting

`start-at` compiles `.claude/skills/verify-miharchy/shots/clock.c` into `$MIHARCHY_VERIFY_DIR/clock.so` on first use and preloads it into core's JVM only (`CLOCK_REALTIME` shifted by `SHOT_CLOCK_OFFSET`, `CLOCK_MONOTONIC` left real). No external `libfaketime` install is required; if `FAKETIME_LIB` is set and exists, `start-at` uses it instead.

## The recipe

Run every command from the repo root of a dev checkout.

```
 1 fetch-assets ──► 2 install ext + seed on shifted clocks ──► 3 finish (real clock)
                                                                     │
 6 render previews ◄── 5 webp (images.sh) ◄── 4 drive window (1440×900) + bar mark
```

1. Source `env.sh` once per shell and fetch the pinned copyright-safe comic cache into `$MIHARCHY_VERIFY_DIR/assets/` (cached across runs; re-runs are offline).

   ```sh
   . site/tools/env.sh
   python3 $T/fetch-assets.py
   ```

2. Prepare the theme home (Tokyo Night, used only for `library-omarchy.webp` and `bar-popup.webp`), compile & install `ShowcaseSources.java` + Local manga into a fresh scratch core, and seed across shifted days.

   ```sh
   mkdir -p "$MIHARCHY_VERIFY_DIR/home/.local/state/omarchy/current"
   cp -r "${OMARCHY_PATH:-$HOME/.local/share/omarchy}/themes/tokyo-night" "$MIHARCHY_VERIFY_DIR/home/.local/state/omarchy/current/theme"

   $S/core.sh wipe
   python3 $T/seed.py install
   bash $T/start-at -5d && python3 $T/seed.py A       && bash $T/halt
   bash $T/start-at -4d && python3 $T/seed.py read-4d && bash $T/halt
   bash $T/start-at -3d && python3 $T/seed.py B       && bash $T/halt
   bash $T/start-at -2d && python3 $T/seed.py read-2d && bash $T/halt
   bash $T/start-at -1d && python3 $T/seed.py C       && bash $T/halt
   bash $T/start-at 0   && python3 $T/seed.py D       && python3 $T/seed.py finish
   ```

3. Drive the real window offscreen at `1440×900` (Brand look by default), toggle Omarchy theme on for `library-omarchy.webp` then back off, and render the bar mark.

   ```sh
   $S/drive.sh $T/steps/gallery.js 180 1440x900
   $S/drive.sh $T/steps/webtoon.js 120 1440x900
   $S/drive.sh $T/steps/browse.js  90  1440x900
   $S/drive.sh $T/steps/card.js    90  1440x900

   $S/core.sh api meta.set '{"metas":[{"scope":"global","owner":0,"key":"miharchy.followOmarchyTheme","value":"true"}]}' > /dev/null
   $S/drive.sh $T/steps/omarchy.js 90  1440x900
   $S/core.sh api meta.set '{"metas":[{"scope":"global","owner":0,"key":"miharchy.followOmarchyTheme","value":"false"}]}' > /dev/null

   bash $T/mark.sh
   ```

   Inspect every PNG in `$MIHARCHY_VERIFY_DIR/evidence/` and check `drive.log` / `window.log` for zero `step-error`, `miharchy: refused`, or QML errors, and `$MIHARCHY_VERIFY_DIR/evidence/interceptor.log` for zero requests outside `127.0.0.1`.

4. Convert the 10 captures to `site/img/*.webp`.

   ```sh
   bash $T/images.sh
   ```

5. Stop the scratch core (`core.sh wipe` also deletes the run's database).

   ```sh
   bash $T/halt
   ```
