<a href="https://aweiward.github.io/miharchy/">
  <img src="https://aweiward.github.io/miharchy/banner.png" alt="Miharchy — Mihon for Desktop. Read with your Keiyoushi extensions, sync your library with Mihon on your phone, and use the mouse or the keyboard. No cloud, no account." width="900">
</a>

# Miharchy

[![Release](https://img.shields.io/github/v/release/Aweiward/miharchy)](https://github.com/Aweiward/miharchy/releases/latest)
[![Omarchy Plugin Marketplace](https://img.shields.io/badge/Omarchy_marketplace-listed-blue)](https://omarchyplugins.com/plugin.html?id=miharchy)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**Mihon for Desktop.** Read with your Keiyoushi extensions, sync your library with [Mihon](https://github.com/mihonapp/mihon) on your phone, and use the mouse or the keyboard. No cloud, no account. Currently built and packaged for [Omarchy](https://omarchy.org) (Arch + Hyprland).

<a href="https://aweiward.github.io/miharchy/#trailer">
  <img src="https://aweiward.github.io/miharchy/img/trailer-readme.webp" alt="Watch the Miharchy trailer: 50 seconds of the real app, set to music" width="900">
</a>

See all 10 screenshots on [aweiward.github.io/miharchy](https://aweiward.github.io/miharchy/).

<table>
  <tr>
    <td><a href="https://aweiward.github.io/miharchy/#window"><img src="https://aweiward.github.io/miharchy/img/library.webp" alt="Miharchy Library with labeled nav rail, Up next row, 5-column cover grid, hovered Resume banner, and docked detail pane"></a></td>
    <td><a href="https://aweiward.github.io/miharchy/#window"><img src="https://aweiward.github.io/miharchy/img/reader-paged.webp" alt="Miharchy paged reader with auto-hiding top bar and bottom page scrubber"></a></td>
    <td><a href="https://aweiward.github.io/miharchy/#window"><img src="https://aweiward.github.io/miharchy/img/browse.webp" alt="Miharchy two-pane Browse with source icons, filters, and In library badges"></a></td>
  </tr>
</table>

## Highlights

- **Mouse or keyboard.** Click everything, or use vim keys and the `:` palette. You can rebind any key.
- **Peek.** Press `SUPER + M` from any Hyprland workspace. The reader slides in over your work on your next chapter in **Up next**. Press it again to hide it.
- **Mihon sync.** Three-way `.tachibk` merge of library, read state, categories, and tracks with stock Mihon, TachiyomiSY, or Komikku over Syncthing — then restore one file in Mihon.
- **Clean pages.** Five reading modes, border crop, auto levels, sharpening and Mihon's color filters.
- **Brand look, or your Omarchy theme.** Ships its own dark palette and Inter font by default; flip one switch in Settings to follow your active Omarchy theme's colors live.
- **Offline reading.** Download several sources and pages at once, auto-download new chapters, download ahead, or press `d` on the Library before a trip.
- **Also included.** Docked side pane, Up next row, two-pane Browse with WebView login (`W`), local archives, 9 trackers (incl. Komga & Kavita), Upcoming & smart updates, bulk migration, Statistics, Reading card, and Library check.

## Install

Miharchy is currently built and packaged for [Omarchy](https://omarchy.org) (Arch + Hyprland + Omarchy shell); the window ships its own Brand look and Inter font. Setup installs JDK 21+ and Qt WebSockets and builds `miharchy-core`, which takes a few minutes the first time.

```sh
omarchy plugin add https://github.com/Aweiward/miharchy --enable
```

The command clones the plugin into `~/.config/omarchy/plugins/miharchy` and adds the mark to the bar. Middle-click it to open [Setup](docs/guide/setup.md) (12 steps, some optional; nothing runs `sudo` out of sight). Setup builds `miharchy-core` into `~/.local/share/miharchy` and runs it on `127.0.0.1` only.

To update:

```sh
omarchy plugin update miharchy
omarchy-restart-shell
```

Run `omarchy-restart-shell` after updating so the bar runs the new code. An open window shows a **New version** chip in the rail within half a minute (click it or press `Q`).

## Controls for day one

| Key | What it does |
| --- | --- |
| `SUPER + M` / `SUPER + CTRL + M` | Show/hide the peek / next manga in Up next |
| `1` to `5` | Library, Updates, History, Browse, Settings |
| `j` `k` `h` `l` | Move |
| `Enter` / `Space` | Open / read the next unread chapter |
| `i` / `Ctrl+Right` | Toggle detail pane (or Reader HUD) / focus pane |
| `/` / `:` | Search / Command palette |
| `F` / `D` / `s` | Sort & filter / Download queue / Sync with Mihon |
| `t` / `s` in the reader | Chapter list / Reader settings panel |
| `q` or `Esc` | Close, then quit |

Almost every action above also has a direct mouse surface (rail, toolbar, Resume banner, menus, Reader HUD). Rebind keys in `~/.config/miharchy/keys.json`.

## Star it, report it

If Miharchy saves you a trip to your phone, a star on GitHub helps other desktop manga and Omarchy users find it. [Open an issue](https://github.com/Aweiward/miharchy/issues) · [Omarchy Plugin Marketplace](https://omarchyplugins.com/plugin.html?id=miharchy).

## Disclaimer

Miharchy is not affiliated with Mihon, Suwayomi, or Omarchy. It provides no extensions or extension repos and hosts no content: extension repos are third-party, so add only ones you trust.

## Docs

- [Setup](docs/guide/setup.md): the twelve steps, and what each installs.
- [Peek](docs/guide/peek.md): Up next, keys, and catch-up.
- [Library](docs/guide/library.md): Up next, docked pane, pointer controls, full search grammar, grouping, bulk migration, two-pane Browse, local archives, Feed, Related, Library check.
- [Reader](docs/guide/reader.md): HUD, side panels, crop borders, auto levels, color filters, vibrance, sharpen, smart background, wide-page modes.
- [Offline reading](docs/guide/offline.md): downloading several sources and pages at once, and trip packs.
- [Reading card](docs/guide/reading-card.md): your week of reading as a 2400×1350 image.
- [Sync with Mihon](docs/guide/sync.md): steps, and what does and does not transfer.
- [Moving from Suwayomi](docs/guide/suwayomi.md): for Miharchy 1.1 and older.
- [Uninstall](docs/guide/uninstall.md) · Contributors: `GLOSSARY.md`, `docs/adr/`, `docs/agents/`.

## Develop

Run from a checkout with `window/miharchy`. Setup builds `miharchy-core` from that checkout's `core/` and `sync/`. Tests: `cd window && npm test`, `cd sync && ./gradlew test`, `cd core && ./gradlew installDist test`. Releases install from `stable`; this README follows `main`.

## License

MIT (`LICENSE`). Backup schema (`sync/.../models/`) and tracker clients (`core/.../track/`) from [Mihon](https://github.com/mihonapp/mihon) (Apache 2.0); extension host (`core/host/`) from [NanoYomi](https://github.com/SELECT-stupidity-FROM-discord/NanoYomi) (MPL 2.0). Showcase screenshots use verified public domain, CC0, CC BY, and CC BY-SA comics; full credits and license links are in the [site footer](https://aweiward.github.io/miharchy/#credits).
