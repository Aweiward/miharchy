.pragma library

// The window's icons: one SVG path each, drawn as a stroke in a 24 x 24 box
// (Icon.qml). No image files and no icon font.
var PATHS = {
  library: "M4 4h6v7H4zM14 4h6v4h-6zM14 12h6v8h-6zM4 15h6v5H4z",
  updates: "M6 16v-5a6 6 0 0 1 12 0v5l2 2H4zM10 21h4",
  history: "M12 3a9 9 0 1 1 0 18a9 9 0 0 1 0-18zM12 7v5l3 2",
  browse: "M12 3a9 9 0 1 1 0 18a9 9 0 0 1 0-18zM15.5 8.5l-2 5l-5 2l2-5z",
  downloads: "M12 4v11M7 11l5 5l5-5M5 20h14",
  sync: "M4 12a8 8 0 0 1 14-5.3M18 3v4h-4M20 12a8 8 0 0 1-14 5.3M6 21v-4h4",
  downloadedOnly: "M6 3h12v18l-6-4l-6 4zM12 7v6M9.5 10.5l2.5 2.5l2.5-2.5",
  incognito: "M3 11h18M6 11l2-7h8l2 7M4 16.5a3 3 0 1 0 6 0a3 3 0 1 0-6 0M14 16.5a3 3 0 1 0 6 0a3 3 0 1 0-6 0M10 16h4",
  commands: "M4 6l6 6l-6 6M12 19h8",
  settings: "M4 7h9M17 7h3M13 5v4h4V5zM4 17h3M11 17h9M7 15v4h4v-4z",
  restart: "M20 12a8 8 0 1 1-2.6-5.9M18 2v5h-5",
  random: "M3 6h4l10 12h4M3 18h4l3-3.6M14 9.6l3-3.6h4M18 3l3 3l-3 3M18 15l3 3l-3 3",
  reload: "M4 12a8 8 0 1 0 2.6-5.9M6 2v5h5",
  list: "M9 6h11M9 12h11M9 18h11M4 6h1M4 12h1M4 18h1",
  pane: "M4 4h16v16H4zM15 4v16",
  more: "M5 12h.5M12 12h.5M18.5 12h.5",
  close: "M6 6l12 12M18 6L6 18",
  back: "M11 5l-7 7l7 7M4 12h16",
  play: "M7 5l12 7l-12 7z",
  check: "M5 12.5l4.5 4.5L19 7",
  search: "M10.5 4a6.5 6.5 0 1 1 0 13a6.5 6.5 0 0 1 0-13zM15.5 15.5L20 20",
  filter: "M4 6h16M7 12h10M10 18h4"
}

// The logo (icons/miharchy-symbolic.svg) in a 48 x 48 box: the slash, and the M.
var LOGO_SLASH = "M47.00 14.58L24.52 39.00L9.41 43.50Z"
var LOGO_M = "M1.00 1.69L22.75 18.42L44.50 1.69L44.50 12.85L22.75 29.58L10.51 20.16L10.51 39.00L1.00 46.31ZM44.50 21.58L44.50 39.00L34.99 46.31L34.99 31.90Z"

if (typeof module !== "undefined") module.exports = { PATHS: PATHS, LOGO_SLASH: LOGO_SLASH, LOGO_M: LOGO_M }
