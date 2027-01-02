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
  more: "M4.5 12a.75.75 0 1 0 1.5 0 .75.75 0 1 0-1.5 0M11.25 12a.75.75 0 1 0 1.5 0 .75.75 0 1 0-1.5 0M18 12a.75.75 0 1 0 1.5 0 .75.75 0 1 0-1.5 0",
  close: "M6 6l12 12M18 6L6 18",
  back: "M11 5l-7 7l7 7M4 12h16",
  play: "M7 5l12 7l-12 7z",
  check: "M5 12.5l4.5 4.5L19 7",
  search: "M10.5 4a6.5 6.5 0 1 1 0 13a6.5 6.5 0 0 1 0-13zM15.5 15.5L20 20",
  filter: "M4 6h16M7 12h10M10 18h4",
  sort: "M8 5v14M4 15l4 4l4-4M16 19V5M12 9l4-4l4 4",
  grid: "M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z",
  minus: "M6 12h12",
  plus: "M6 12h12M12 6v12",
  unread: "M12 5a7 7 0 1 1 0 14a7 7 0 0 1 0-14z",
  tag: "M4 4h8l8 8l-8 8l-8-8zM8 8h.5",
  migrate: "M4 12h15M13 6l6 6l-6 6",
  trash: "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5",
  selectAll: "M4 4h16v16H4zM8 12l3 3l5-6",
  invert: "M4 4h10v10H4zM18 10h2v10H10v-2",
  heart: "M12 20l-7.2-7.1a4.6 4.6 0 0 1 6.5-6.5l.7.7l.7-.7a4.6 4.6 0 0 1 6.5 6.5z",
  bookmark: "M12 4l2.5 5.1l5.5.8l-4 3.9l1 5.5l-5-2.6l-5 2.6l1-5.5l-4-3.9l5.5-.8z",
  external: "M13 4h7v7M20 4l-9 9M17 14v6H4V7h6",
  link: "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1",
  notes: "M4 20h4L19 9l-4-4L4 16zM13 7l4 4",
  tracking: "M3 12h4l3-8l4 16l3-8h4",
  warning: "M12 3L2.5 20h19L12 3zM12 9v5M12 17.2h.01",
  shield: "M12 3l7 3v5c0 4.8-3 8.5-7 10c-4-1.5-7-5.2-7-10V6l7-3zM12 8.5v4M12 15.5h.01",
  drag: "M9 6h.01M9 12h.01M9 18h.01M15 6h.01M15 12h.01M15 18h.01",
  chevronRight: "M9 6l6 6l-6 6",
  arrowUp: "M12 19V5M6 11l6-6l6 6",
  arrowDown: "M12 5v14M6 13l6 6l6-6",
  copy: "M8 8h11v12H8zM5 16H4V4h11v1",
  eye: "M2.5 12s3.5-6 9.5-6s9.5 6 9.5 6s-3.5 6-9.5 6s-9.5-6-9.5-6zM12 9.5a2.5 2.5 0 1 0 0 5a2.5 2.5 0 1 0 0-5z",
  onDisk: "M12 3a9 9 0 1 1 0 18a9 9 0 0 1 0-18zM8 12.5l2.8 2.8L16 9.5"
}

// The logo (icons/miharchy-symbolic.svg) in a 48 x 48 box: the slash, and the M.
var LOGO_SLASH = "M47.00 14.58L24.52 39.00L9.41 43.50Z"
var LOGO_M = "M1.00 1.69L22.75 18.42L44.50 1.69L44.50 12.85L22.75 29.58L10.51 20.16L10.51 39.00L1.00 46.31ZM44.50 21.58L44.50 39.00L34.99 46.31L34.99 31.90Z"

if (typeof module !== "undefined") module.exports = { PATHS: PATHS, LOGO_SLASH: LOGO_SLASH, LOGO_M: LOGO_M }
