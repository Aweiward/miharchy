# Tracked images with real manga art (dd37913, checked 2026-12-25 on contact sheets)

| path | files | shows |
|---|---|---|
| `.claude/ui/detail-pane/screenshots` | 32 | real covers |
| `.claude/ui/reader-hud-panes/screenshots` | 32 | real pages and covers |
| `.claude/ui/reader-tapzones/screenshots` | 24 | a real page (a suggestive one) |
| `.claude/ui/reader-clickproof/screenshots` | 16 | a real page |
| `site/img` | 8 of the 10 | real covers and pages (bar-popup is text; trailer-poster is the logo) |
| `site/img/trailer.mp4` | 1 | real covers and pages in some shots |

Synthetic or logo only: `.claude/ui/reader-display-pipeline` (11), `.claude/ui/reader-zero-tax/redecode-native.png`,
`preview.png`, `site/banner.png`, `core/server/src/test/resources`.

All of the real art is on `origin/main` (local ref, not fetched). `origin/stable` holds only `preview.png` and
`site/banner.png`. Nothing was removed: removing published files needs a history rewrite and a force push.
