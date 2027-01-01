# Trailer storyboard

Two cuts of one film: `index.html` (16:9, 49.8 s, for the site) and `vertical.html` (9:16, 33 s, for Shorts, Reels and TikTok).
Each shot of the UI is the running app, filmed at 60 fps by `record.sh`.
HyperFrames adds only the type, the framing, the zooms and the cuts.

## Arc

1. **Hook, 2.4 s.** Full-bleed comic pages in the reader, cut faster each beat. Three words land on three beats: MIHON, FOR, DESKTOP.
2. **Name.** The kick starts. The mark builds, and its slash strikes on the beat.
3. **Find and read.** Library, search, Resume, the paged reader.
4. **Breakdown.** The kick leaves. The webtoon strip floats.
5. **Drop.** The Omarchy theme changes once a beat.
6. **Depth.** Keys, filters, Mihon sync, the bar.
7. **Ask.** One command, then the site URL on the last hit of the track, then the credits.

## Beat map

Music: "Machine" by Zambolino, 102.0 BPM. One beat is 0.588 s, one bar is 2.353 s.
Each scene starts on a bar. The end card starts on the outro hit, an eighth before its bar.
A take is timed in the same beats, so a click or a key press in the app falls on a beat of the film.
A take stops filming while a theme, a manga page or a chapter loads in the themes and keys scenes, so each change is one cut on its beat.

### Master, 1920x1080

| Time | Bar | Beats | Scene | Footage | On-screen copy |
| --- | --- | --- | --- | --- | --- |
| 0.00 | 0 | 0-4 | Hook: 8 pages, cuts at beats 0, 1, 2, 2.5, 3, 3.25, 3.5, 3.75 | `hook` | MIHON / FOR / DESKTOP |
| 2.35 | 1 | 4-8 | The mark | none | Miharchy. A manga reader for Omarchy (Arch + Hyprland) |
| 4.70 | 2-3 | 8-16 | Library: hover a cover, the Resume banner rises, the docked pane follows a click | `library` | Your library. One click to resume. |
| 9.42 | 4 | 16-20 | Search: type in the field, results from every source | `search` | One search. Every source. |
| 11.77 | 5 | 20-24 | Manga page: click Resume, the reader opens | `manga` | Right where you left off. |
| 14.12 | 6-7 | 24-32 | Paged reader: a turn on each beat, the HUD wakes, the scrubber drags | `paged` | Two-page spreads. Controls when you want them. |
| 18.82 | 8-9 | 32-40 | Breakdown: the webtoon strip in 3D | `webtoon` | Webtoons? Just scroll. |
| 23.53 | 10-11 | 40-48 | Drop: 8 Omarchy themes, one a beat | `themes` | Your Omarchy theme. Live. (and the name of each theme) |
| 28.23 | 12-13 | 48-56 | Keys: one press a beat, a keycap for each | `keys` | Mouse optional. |
| 32.93 | 14 | 56-60 | Reader filters: amber, blue, green | `filters` | Tint the page. |
| 35.30 | 15 | 60-64 | Sync: one click, and the phone backup merges | `sync` | Syncs with Mihon on your phone. No cloud. No account. |
| 37.65 | 16 | 64-68 | The bar mark and its popup | `popup` | New chapters, right in your bar. |
| 40.00 | 17-18 | 68-75.5 | Install | none | One command. `omarchy plugin add https://github.com/Aweiward/miharchy --enable` Then Setup. Built for Omarchy (Arch + Hyprland). |
| 44.42 | hit | 75.5-79.5 | End card | none | Miharchy. Mihon for Desktop. aweiward.github.io/miharchy |
| 46.77 | | 79.5-end | Credits | none | The 12 comics in frame, and the music |

### Vertical, 1080x1920

Filmed again in tall windows (600x860, 704x996 and 560x996), so the app lays itself out for the frame.
Words stay clear of the buttons of Shorts, Reels and TikTok.

| Time | Bar | Beats | Scene | Footage | On-screen copy |
| --- | --- | --- | --- | --- | --- |
| 0.00 | 0 | 0-4 | Hook | `hook-v` | MIHON / FOR / DESKTOP |
| 2.35 | 1 | 4-8 | The mark | none | Miharchy. A manga reader for Omarchy |
| 4.70 | 2 | 8-12 | Library | `library-v` | Your library. One click to resume. |
| 7.07 | 3 | 12-16 | Search | `search-v` | One search. Every source. |
| 9.42 | 4 | 16-20 | Paged reader | `paged-v` | Turn pages. |
| 11.77 | 5 | 20-24 | Breakdown: webtoon, full bleed | `webtoon-v` | Or just scroll. |
| 14.12 | 6-7 | 24-32 | Drop: 8 Omarchy themes | `themes-v` | Your Omarchy theme. Live. |
| 18.82 | 8 | 32-36 | Keys | `keys-v` | Mouse optional. |
| 21.18 | 9 | 36-40 | Sync | `sync-v` | Syncs with Mihon on your phone. |
| 23.53 | 10 | 40-44 | The bar mark and its popup | `popup` | New chapters, right in your bar. |
| 25.88 | 11 | 44-47.5 | Install | none | One command. (the same command on three lines) Then Setup. Built for Omarchy. |
| 27.93 | hit | 47.5-51.25 | End card | none | Miharchy. Mihon for Desktop. aweiward.github.io/miharchy |
| 30.15 | | 51.25-end | Credits | none | The 10 comics in frame, and the music |

## Look

- Obsidian `#111216`, off-white `#F4F4F6`, vermilion `#E53935`. Inter for type, JetBrains Mono for code and keys.
- Words sit on plates with the slanted edge of the app's Resume banner.
- The hard cut is a slab at the angle of the slash in the mark. It covers the frame on the beat.
- The theme scene is the one place with other colors: the frame takes the accent of the theme on screen.

## Rules

- Only comics in `../credits.json` may be in a frame. The credits card and the site's credits line name the ones shown.
- The film never says that Miharchy runs on an OS other than Omarchy.
- Three things in the footage are not the app. `record.sh` draws the pointer where the mouse events go, because the offscreen platform has none. The bar around the mark is the stand-in of `../mark.sh`. The phone backup comes from `../seed.py phone`.
