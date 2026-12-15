<a href="https://aweiward.github.io/miharchy/">
  <img src="https://aweiward.github.io/miharchy/banner.png" alt="Miharchy: a keyboard-first manga reader for Omarchy. Keiyoushi extensions on the desktop, your library synced with Mihon on your phone." width="900">
</a>

# Miharchy

[![Release](https://img.shields.io/github/v/release/Aweiward/miharchy)](https://github.com/Aweiward/miharchy/releases/latest)
[![Omarchy Plugin Marketplace](https://img.shields.io/badge/Omarchy_marketplace-listed-blue)](https://omarchyplugins.com/plugin.html?id=miharchy)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

A keyboard-first manga reader for [Omarchy](https://omarchy.org): Keiyoushi extensions on the desktop, your library synced with [Mihon](https://github.com/mihonapp/mihon) on your phone. It runs its own local server, so it needs no Suwayomi and no account.

See it in action on [aweiward.github.io/miharchy](https://aweiward.github.io/miharchy/).

## Highlights

- **Peek.** Press `SUPER + M` from any workspace. The reader opens over your work on your next chapter. Press it again to hide it.
- **Mihon sync.** Your library, read state and categories sync with Mihon, TachiyomiSY or Komikku through backup files that Syncthing moves between your phone and desktop. No account and no cloud.
- **Keyboard-first.** Every view, the reader and the palette (`:`) work without a mouse. You can rebind the keys.
- **Clean pages.** The reader crops borders, stretches washed-out pages, and can sharpen, boost vibrance and match the background to the page.
- **Offline reading.** Download new chapters as they come and the next chapters as you read (two Settings rows, off by default), or press `d` on the Library to queue the next chapters of many manga before a trip.
- **Also included.** Bulk migration between sources, saved searches and a Feed, trackers (MyAnimeList, AniList and more), a reading card, and a library check.

## Install

Miharchy needs [Omarchy](https://omarchy.org) (Arch with Hyprland and the Omarchy shell). Setup installs a JDK and Qt WebSockets and builds the server, which takes a few minutes the first time.

```sh
omarchy plugin add https://github.com/Aweiward/miharchy --enable
```

The command clones the plugin into `~/.config/omarchy/plugins/miharchy` and puts the Miharchy mark in the bar. Middle click the mark. The first time, the window opens on [Setup](docs/guide/setup.md). Setup builds Miharchy's own server, miharchy-core, into `~/.local/share/miharchy` and runs it as a user service on `127.0.0.1` only. Each step asks first, and nothing runs `sudo` out of sight.

To update:

```sh
omarchy plugin update miharchy
omarchy-restart-shell
```

Run `omarchy-restart-shell` after every update, so the bar mark runs the new code. A window that is open shows "new version   Q restart" within half a minute.

## Keys for day one

| Key | What it does |
| --- | --- |
| `SUPER + M` | Show or hide the peek (from any workspace) |
| `SUPER + CTRL + M` | Move the peek to the next manga in Up next |
| `1` to `5` | Library, Updates, History, Browse, Settings |
| `j` `k` `h` `l` | Move |
| `Enter` / `Space` | Open / read the next unread chapter |
| `/` | Search (Library, History, a source) |
| `:` | Command palette |
| `s` | Sync with Mihon (Library, Updates) |
| `F` | Sort and filter the Library |
| `s` in the reader | Reader settings |
| `q` or `Esc` | Close, then quit |

The hint bar at the bottom lists the keys of the view. Rebind them in `~/.config/miharchy/keys.json`.

## Star it, report it

If Miharchy saves you a trip to your phone, a star on GitHub helps other Omarchy users find it. Issues are welcome: [open one](https://github.com/Aweiward/miharchy/issues).

Also on the [Omarchy Plugin Marketplace](https://omarchyplugins.com/plugin.html?id=miharchy).

## Disclaimer

Miharchy is not affiliated with Mihon, Suwayomi or Omarchy. It provides no extensions or extension repos and hosts no content: extension repos are third-party, so add only ones you trust.

## Docs

- [Setup](docs/guide/setup.md): the twelve steps, and what each one installs.
- [Peek](docs/guide/peek.md): Up next, the keys, and catch-up.
- [Library](docs/guide/library.md): search, grouping, hidden categories, bulk migration, saved searches, the Feed, Related and the library check.
- [Reader](docs/guide/reader.md): crop borders, auto levels, vibrance, sharpen and smart background.
- [Offline reading](docs/guide/offline.md): download the next chapters of many manga.
- [Reading card](docs/guide/reading-card.md): your week of reading as an image.
- [Sync with Mihon](docs/guide/sync.md): the steps, and what does and does not transfer.
- [Moving from Suwayomi](docs/guide/suwayomi.md): for Miharchy 1.1 and older.
- [Uninstall](docs/guide/uninstall.md)
- For contributors: `GLOSSARY.md`, `docs/adr/` and `docs/agents/`.

## Develop

Run the window from a checkout with `window/miharchy`. Its Setup builds miharchy-core from that checkout's `core/` and `sync/`. Set `MIHARCHY_CORE_CONFIG` and `MIHARCHY_CORE_DATA` to use another core. Tests: `cd window && npm test`, `cd sync && ./gradlew test`, `cd core && ./gradlew installDist test`. `omarchy plugin add` and `omarchy plugin update` install releases only, from the `stable` branch; this README follows `main`.

## License

Miharchy is under the MIT License (`LICENSE`). The backup schema classes in `sync/src/main/kotlin/eu/kanade/tachiyomi/data/backup/models/` are copied from [Mihon](https://github.com/mihonapp/mihon) under the Apache License 2.0 (`LICENSE-Apache-2.0.txt` in that folder); each file names its source commit. The extension host in `core/host/` comes from [NanoYomi](https://github.com/SELECT-stupidity-FROM-discord/NanoYomi) under the Mozilla Public License 2.0 (`core/host/LICENSE-MPL-2.0.txt`). The tracker clients in `core/server/src/main/kotlin/eu/kanade/tachiyomi/data/track/` are ported from Mihon under the Apache License 2.0; each file names its source commit. The packages Setup installs each keep their own license.
