.pragma library

// The window's command table and its pure key dispatcher. Main.qml calls
// dispatch() from its one key handler and runs the returned command id;
// the palette lists the same table, so a command has one definition.

// Qt::Key values as QML's event.key delivers them.
var KEY = {
  Escape: 0x01000000,
  Tab: 0x01000001,
  Backtab: 0x01000002,
  Backspace: 0x01000003,
  Return: 0x01000004,
  Enter: 0x01000005,
  Left: 0x01000012,
  Up: 0x01000013,
  Right: 0x01000014,
  Down: 0x01000015,
  Home: 0x01000010,
  End: 0x01000011,
  PageUp: 0x01000016,
  PageDown: 0x01000017,
  F10: 0x01000039,
  Menu: 0x01000055,
  Space: 0x20,
  N: 0x4e,
  P: 0x50
}

// Every step of Migrate with its own keys (MigrateView.step).
var MIGRATE = ["from", "select", "targets", "search", "inspect", "options", "bulk", "match", "stop", "confirm", "busy", "done"].map(function(step) { return "migrate-" + step })

// keys: printable characters match event.text; "Esc", "Enter", "Space",
// "Tab", "Backtab" (Shift-Tab), "Backspace", "Home", "End" and the arrows
// match the key code, so do "F10" and "Menu". "Ctrl+" before one of those
// (Ctrl+Right) matches it with Ctrl held; the plain label still matches with
// Ctrl held too, so a Ctrl+ row comes before the row it shadows. "Shift+"
// (Shift+F10) matches it with Shift held.
// hidden: reachable by key only, never listed in the palette.
// view: the command works only while that view (or Browse screen:
// sources, extensions, extension (an extension's details), source,
// global, or its panel: source-filters,
// source-settings, sources-languages; or an overlay or screen scope from
// Overlays.js) shows;
// an array allows several.
var commands = [
  // Migrate's steps (MigrateView.step), before the keys of the whole window:
  // 1 to 5, r, f and Esc mean something else here. Every step answers Esc, so
  // it never falls through to quit, even while a migration runs.
  { id: "migrate.back", title: "Back", keys: ["Esc", "Backspace"], view: MIGRATE, hidden: true },
  { id: "migrate.leave", title: "Back", keys: [], view: MIGRATE, hidden: true },
  { id: "migrate.open", title: "Go on", keys: ["Enter"], view: MIGRATE.filter(function(v) { return v !== "migrate-busy" && v !== "migrate-inspect" }), hidden: true },
  { id: "migrate.up", title: "Up", keys: ["k", "Up"], view: ["migrate-from", "migrate-select", "migrate-targets", "migrate-search", "migrate-inspect", "migrate-bulk", "migrate-match", "migrate-done"], hidden: true },
  { id: "migrate.down", title: "Down", keys: ["j", "Down"], view: ["migrate-from", "migrate-select", "migrate-targets", "migrate-search", "migrate-inspect", "migrate-bulk", "migrate-match", "migrate-done"], hidden: true },
  { id: "migrate.left", title: "Left", keys: ["h", "Left"], view: ["migrate-targets", "migrate-search"], hidden: true },
  { id: "migrate.right", title: "Right", keys: ["l", "Right"], view: ["migrate-targets", "migrate-search"], hidden: true },
  { id: "migrate.tab", title: "Next column or filter", keys: ["Tab"], view: ["migrate-targets", "migrate-match"], hidden: true },
  { id: "migrate.search", title: "Type in the field", keys: ["/"], view: ["migrate-from", "migrate-select", "migrate-targets", "migrate-search", "migrate-bulk"], hidden: true },
  { id: "migrate.sort", title: "Sort by name or count", keys: ["s"], view: "migrate-from", hidden: true },
  { id: "migrate.direction", title: "Turn the order around", keys: ["o"], view: "migrate-from", hidden: true },
  { id: "migrate.copyId", title: "Copy the source ID", keys: ["c"], view: "migrate-from", hidden: true },
  { id: "migrate.toggle", title: "Select, add or turn on", keys: ["Space", "v"], view: ["migrate-select", "migrate-targets", "migrate-bulk"], hidden: true },
  { id: "migrate.range", title: "Select a range", keys: ["V"], view: "migrate-select", hidden: true },
  { id: "migrate.all", title: "Select all", keys: ["a"], view: ["migrate-select", "migrate-targets"], hidden: true },
  { id: "migrate.invert", title: "Invert the selection", keys: ["i"], view: "migrate-select", hidden: true },
  { id: "migrate.inspect", title: "Inspect", keys: ["i"], view: ["migrate-search", "migrate-match"], hidden: true },
  { id: "migrate.inspect", title: "Inspect", keys: ["o"], view: "migrate-select", hidden: true },
  { id: "migrate.raise", title: "Search the source earlier", keys: ["K"], view: "migrate-targets", hidden: true },
  { id: "migrate.lower", title: "Search the source later", keys: ["J"], view: "migrate-targets", hidden: true },
  { id: "migrate.pinned", title: "The pinned sources", keys: ["p"], view: "migrate-targets", hidden: true },
  { id: "migrate.enabled", title: "The enabled sources", keys: ["e"], view: "migrate-targets", hidden: true },
  { id: "migrate.none", title: "No source", keys: ["n"], view: "migrate-targets", hidden: true },
  { id: "migrate.onlyResults", title: "Only sources with results", keys: ["f"], view: "migrate-search", hidden: true },
  { id: "migrate.browse", title: "Browse the source with filters", keys: ["b"], view: "migrate-search", hidden: true },
  { id: "migrate.retry", title: "Search failed again", keys: ["r"], view: ["migrate-search", "migrate-match", "migrate-done"], hidden: true },
  { id: "migrate.verify", title: "Verify and search again", keys: ["v"], view: ["migrate-search", "migrate-match"], hidden: true },
  { id: "migrate.show", title: "Show the target", keys: ["o"], view: "migrate-options", hidden: true },
  { id: "migrate.copy", title: "Copy", keys: ["c"], view: ["migrate-options", "migrate-match"], hidden: true },
  { id: "migrate.option1", title: "Chapters on or off", keys: ["1"], view: "migrate-options", hidden: true },
  { id: "migrate.option2", title: "Categories on or off", keys: ["2"], view: "migrate-options", hidden: true },
  { id: "migrate.option3", title: "Custom cover on or off", keys: ["3"], view: "migrate-options", hidden: true },
  { id: "migrate.option4", title: "Notes on or off", keys: ["4"], view: "migrate-options", hidden: true },
  { id: "migrate.option5", title: "Delete downloads on or off", keys: ["5"], view: "migrate-options", hidden: true },
  { id: "migrate.manual", title: "Search for the match by hand", keys: ["m"], view: "migrate-match", hidden: true },
  { id: "migrate.now", title: "Migrate the row now", keys: ["M"], view: "migrate-match", hidden: true },
  { id: "migrate.skip", title: "Skip or take back the row", keys: ["x"], view: "migrate-match", hidden: true },
  { id: "migrate.copyAll", title: "Copy all", keys: ["C"], view: "migrate-match", hidden: true },
  { id: "migrate.hidden", title: "Show or hide the hidden rows", keys: ["H"], view: "migrate-match", hidden: true },
  { id: "view.library", title: "Library", keys: ["1"] },
  { id: "view.updates", title: "Updates", keys: ["2"] },
  { id: "view.history", title: "History", keys: ["3"] },
  { id: "view.browse", title: "Browse", keys: ["4"] },
  { id: "view.settings", title: "Settings", keys: ["5"] },
  { id: "view.setup", title: "Setup", keys: [] },
  { id: "view.check", title: "Library check", keys: [] },
  { id: "view.upcoming", title: "Upcoming", keys: [] },
  { id: "downloads.open", title: "Download queue", keys: [] },
  { id: "sync.now", title: "Sync now", keys: [] },
  { id: "sync.undo", title: "Undo the last sync", keys: [] },
  { id: "sync.health", title: "Show what the phone lacks", keys: [] },
  { id: "restore.open", title: "Restore a backup", keys: [] },
  { id: "backup.create", title: "Create a backup", keys: [] },
  { id: "mode.incognito", title: "Incognito mode on or off", keys: [] },
  { id: "mode.downloadedOnly", title: "Downloaded only on or off", keys: [] },
  { id: "migrate.batch", title: "Migrate a source", keys: [] },
  { id: "nextChapters.upNext", title: "Download next chapters of Up next", keys: [] },
  { id: "readingCard.open", title: "Reading card", keys: [] },
  { id: "stats.open", title: "Statistics", keys: [] },
  // Mihon's random entry: a manga from the Library's shown tab, as filtered.
  { id: "library.random", title: "Open a random manga", keys: [] },
  // Before library.reload and window.quit: on these screens r and Esc mean
  // something else.
  { id: "extensions.refresh", title: "Refresh extensions", keys: ["r"], view: "extensions", hidden: true },
  { id: "sources.refresh", title: "Refresh sources", keys: ["r"], view: "sources", hidden: true },
  { id: "source.retry", title: "Load again", keys: ["r"], view: "source", hidden: true },
  // The saved searches list and its delete confirm take Esc before window.quit.
  { id: "source.savedUp", title: "Previous saved search", keys: ["k", "Up"], view: "source-saved", hidden: true },
  { id: "source.savedDown", title: "Next saved search", keys: ["j", "Down"], view: "source-saved", hidden: true },
  { id: "source.savedRun", title: "Run the saved search", keys: ["Enter"], view: "source-saved", hidden: true },
  { id: "source.savedDelete", title: "Delete the saved search", keys: ["x"], view: "source-saved", hidden: true },
  { id: "source.savedClose", title: "Close the saved searches", keys: ["Esc", "Backspace", "b"], view: "source-saved", hidden: true },
  { id: "source.savedYes", title: "Delete it", keys: ["y"], view: "source-saved-confirm", hidden: true },
  { id: "source.savedNo", title: "Keep it", keys: ["n", "Esc", "Backspace"], view: "source-saved-confirm", hidden: true },
  { id: "manga.refresh", title: "Refresh from the source", keys: ["r"], view: "manga", hidden: true },
  { id: "global.retry", title: "Search failed sources again", keys: ["r"], view: "global", hidden: true },
  // The library check's merge prompt, as the duplicates prompt on a manga.
  { id: "check.mergeClose", title: "Cancel the merge", keys: ["Esc", "Backspace"], view: "check-merge", hidden: true },
  { id: "check.mergeUp", title: "Previous copy", keys: ["k", "Up"], view: "check-merge", hidden: true },
  { id: "check.mergeDown", title: "Next copy", keys: ["j", "Down"], view: "check-merge", hidden: true },
  { id: "check.mergeKeep", title: "Keep this copy and merge the other into it", keys: ["Enter"], view: "check-merge", hidden: true },
  // Asked after a mark read, as Mihon's snackbar; only y, n and Esc answer.
  { id: "trackAsk.yes", title: "Update the trackers", keys: ["y"], view: "track-ask", hidden: true },
  { id: "trackAsk.no", title: "Keep the trackers as they are", keys: ["n", "Esc"], view: "track-ask", hidden: true },
  { id: "browse.back", title: "Back", keys: ["Esc", "Backspace"], view: ["source", "global", "feed"], hidden: true },
  // The Feed: a delete waits for y, as a saved search does. Before
  // window.quit, as the confirm takes Esc.
  { id: "feed.left", title: "Previous result", keys: ["h"], view: "feed", hidden: true },
  { id: "feed.right", title: "Next result", keys: ["l"], view: "feed", hidden: true },
  { id: "feed.up", title: "Previous row", keys: ["k", "Up"], view: "feed", hidden: true },
  { id: "feed.down", title: "Next row", keys: ["j", "Down"], view: "feed", hidden: true },
  { id: "feed.manga", title: "Open manga", keys: ["Enter"], view: "feed", hidden: true },
  { id: "feed.reload", title: "Reload every row", keys: ["r"], view: "feed", hidden: true },
  { id: "feed.remove", title: "Remove the row", keys: ["x"], view: "feed", hidden: true },
  { id: "feed.removeYes", title: "Remove it", keys: ["y"], view: "feed-confirm", hidden: true },
  { id: "feed.removeNo", title: "Keep it", keys: ["n", "Esc", "Backspace"], view: "feed-confirm", hidden: true },
  // a adds the source (Latest) or the selected saved search to the Feed.
  { id: "feed.add", title: "Add the source to the Feed", keys: ["a"], view: ["sources", "source"], hidden: true },
  { id: "feed.addSaved", title: "Add the saved search to the Feed", keys: ["a"], view: "source-saved", hidden: true },
  { id: "extension.back", title: "Back", keys: ["Esc", "Backspace"], view: "extension", hidden: true },
  // F and S close the panel they open, as F does on the Library.
  { id: "panel.closeFilters", title: "Close filters", keys: ["Esc", "Backspace", "F"], view: "source-filters", hidden: true },
  { id: "sources.languagesClose", title: "Close languages", keys: ["Esc", "Backspace", "l"], view: "sources-languages", hidden: true },
  { id: "sources.languagesUp", title: "Previous row", keys: ["k", "Up"], view: "sources-languages", hidden: true },
  { id: "sources.languagesDown", title: "Next row", keys: ["j", "Down"], view: "sources-languages", hidden: true },
  { id: "sources.languagesChoose", title: "Show or hide", keys: ["Enter", "Space"], view: "sources-languages", hidden: true },
  { id: "panel.closeSettings", title: "Close source settings", keys: ["Esc", "Backspace", "S"], view: "source-settings", hidden: true },
  // The context menu's own keys come before the global ones they shadow (Esc quits).
  { id: "menu.up", title: "Previous entry", keys: ["k", "Up"], view: "menu", hidden: true },
  { id: "menu.down", title: "Next entry", keys: ["j", "Down"], view: "menu", hidden: true },
  { id: "menu.run", title: "Run the entry", keys: ["Enter", "Space"], view: "menu", hidden: true },
  { id: "menu.close", title: "Close the menu", keys: ["Esc"], view: "menu", hidden: true },
  { id: "manga.paneBack", title: "Back from pane", keys: ["Ctrl+Left"], view: "manga", hidden: true },
  { id: "manga.back", title: "Back", keys: ["Esc", "Backspace"], view: "manga", hidden: true },
  { id: "manga.categoriesClose", title: "Close categories", keys: ["Esc", "Backspace", "c"], view: "manga-categories", hidden: true },
  { id: "track.close", title: "Close tracking", keys: ["Esc", "Backspace", "t"], view: "manga-track", hidden: true },
  { id: "track.back", title: "Back", keys: ["Esc", "Backspace"], view: "manga-track-pick", hidden: true },
  { id: "categories.back", title: "Back", keys: ["Esc", "Backspace"], view: "categories", hidden: true },
  // Upcoming sits under Updates, as in Mihon: Esc goes back there.
  { id: "upcoming.back", title: "Back to Updates", keys: ["Esc", "Backspace"], view: "upcoming", hidden: true },
  // Clears a search the field kept; with none, it quits like Esc elsewhere.
  { id: "library.clearSearch", title: "Clear the selection or the search", keys: ["Esc"], view: "library", hidden: true },
  // Ends a selection; with none, it quits like Esc elsewhere.
  { id: "updates.clearSelection", title: "Clear the selection", keys: ["Esc"], view: "updates", hidden: true },
  { id: "library.pickClose", title: "Close categories", keys: ["Esc", "Backspace", "C"], view: "library-categories", hidden: true },
  // Mihon's remove dialog asks whether the downloads go too; any other key
  // keeps the manga.
  { id: "library.disarm", title: "Keep the manga", keys: ["Esc"], view: "library-remove", hidden: true },
  { id: "library.removeWithDownloads", title: "Remove from library and delete downloads", keys: ["d"], view: "library-remove", hidden: true },
  // The same confirm on a manga; dispatch() turns every other key into disarm.
  { id: "manga.disarm", title: "Keep the manga", keys: ["Esc", "Backspace"], view: "manga-remove", hidden: true },
  { id: "manga.removeWithDownloads", title: "Remove from library and delete downloads", keys: ["d"], view: "manga-remove", hidden: true },
  { id: "library.optionsClose", title: "Close sort and filter", keys: ["Esc", "Backspace", "F"], view: "library-options", hidden: true },
  { id: "updates.filterClose", title: "Close the filters", keys: ["Esc", "Backspace", "F"], view: "updates-filter", hidden: true },
  { id: "updates.filterUp", title: "Previous row", keys: ["k", "Up"], view: "updates-filter", hidden: true },
  { id: "updates.filterDown", title: "Next row", keys: ["j", "Down"], view: "updates-filter", hidden: true },
  { id: "updates.filterChoose", title: "Change the filter", keys: ["Enter", "Space"], view: "updates-filter", hidden: true },
  { id: "manga.selectEnd", title: "End the selection", keys: ["Esc", "v"], view: "manga-select", hidden: true },
  { id: "manga.optionsClose", title: "Close chapter filter and sort", keys: ["Esc", "Backspace", "F"], view: "manga-options", hidden: true },
  { id: "manga.downloadsClose", title: "Close the download menu", keys: ["Esc", "Backspace", "U"], view: "manga-download", hidden: true },
  // The same menu for a set of manga (NextChaptersMenu.qml).
  { id: "nextChapters.close", title: "Close the download menu", keys: ["Esc", "Backspace", "d"], view: "next-chapters", hidden: true },
  { id: "nextChapters.up", title: "Previous row", keys: ["k", "Up"], view: "next-chapters", hidden: true },
  { id: "nextChapters.down", title: "Next row", keys: ["j", "Down"], view: "next-chapters", hidden: true },
  { id: "nextChapters.choose", title: "Download these chapters", keys: ["Enter", "Space"], view: "next-chapters", hidden: true },
  { id: "manga.duplicatesClose", title: "Cancel adding", keys: ["Esc", "Backspace"], view: "manga-duplicates", hidden: true },
  { id: "manga.duplicatesUp", title: "Previous manga", keys: ["k", "Up"], view: "manga-duplicates", hidden: true },
  { id: "manga.duplicatesDown", title: "Next manga", keys: ["j", "Down"], view: "manga-duplicates", hidden: true },
  { id: "manga.duplicateOpen", title: "Open the manga in the library", keys: ["Enter"], view: "manga-duplicates", hidden: true },
  { id: "manga.duplicateMigrate", title: "Migrate the manga in the library to this one", keys: ["M"], view: "manga-duplicates", hidden: true },
  { id: "manga.addAnyway", title: "Add anyway", keys: ["a"], view: "manga-duplicates", hidden: true },
  // The Related row: s moves the cursor onto it, as F opens the filter panel.
  { id: "manga.related", title: "Related titles", keys: ["s"], view: "manga", hidden: true },
  { id: "manga.relatedClose", title: "Back to the chapters", keys: ["Esc", "Backspace", "s"], view: "manga-related", hidden: true },
  { id: "manga.relatedLeft", title: "Previous title", keys: ["h", "Left"], view: "manga-related", hidden: true },
  { id: "manga.relatedRight", title: "Next title", keys: ["l", "Right"], view: "manga-related", hidden: true },
  { id: "manga.relatedOpen", title: "Open the title", keys: ["Enter"], view: "manga-related", hidden: true },
  { id: "downloads.close", title: "Close the download queue", keys: ["Esc", "D"], view: "downloads", hidden: true },
  { id: "downloads.retry", title: "Download the failed chapters again", keys: ["r"], view: "downloads", hidden: true },
  { id: "reader.close", title: "Close the reader", keys: ["Esc", "q"], view: "reader", hidden: true },
  { id: "sync.close", title: "Close the sync result", keys: ["Esc", "q", "Enter"], view: ["sync", "sync-held"], hidden: true },
  { id: "sync.apply", title: "Apply the held sync", keys: ["y"], view: "sync-held", hidden: true },
  { id: "restore.confirm", title: "Restore", keys: ["Enter"], view: "restore-confirm", hidden: true },
  { id: "restore.close", title: "Close", keys: ["Esc", "q"], view: ["restore-confirm", "restore-checking", "restore-running", "restore-done", "restore-failed"], hidden: true },
  { id: "reader.retry", title: "Load again", keys: ["r"], view: "reader", hidden: true },
  // q too: in the reader, q never quits the window.
  { id: "reader.settingsClose", title: "Close reader settings", keys: ["Esc", "Backspace", "s", "q"], view: "reader-settings", hidden: true },
  { id: "reader.chaptersClose", title: "Close chapter list", keys: ["Esc", "Backspace", "t", "q"], view: "reader-chapters", hidden: true },
  { id: "history.reload", title: "Reload history", keys: ["r"], view: "history", hidden: true },
  // With no search, Main.qml quits, as Esc does elsewhere.
  { id: "history.clearSearch", title: "Clear the search", keys: ["Esc"], view: "history", hidden: true },
  // c as in card; c closes it again, as F closes the Library's options.
  { id: "readingCard.open", title: "Reading card", keys: ["c"], view: "history", hidden: true },
  { id: "readingCard.close", title: "Close the reading card", keys: ["Esc", "Backspace", "q", "c"], view: "reading-card", hidden: true },
  { id: "readingCard.save", title: "Save the reading card", keys: ["S"], view: "reading-card", hidden: true },
  { id: "readingCard.copy", title: "Copy the reading card", keys: ["Y"], view: "reading-card", hidden: true },
  { id: "readingCard.covers", title: "Hide or show the covers", keys: ["h"], view: "reading-card", hidden: true },
  { id: "stats.open", title: "Statistics", keys: ["s"], view: "history", hidden: true },
  { id: "stats.close", title: "Close the statistics", keys: ["Esc", "Backspace", "q", "s"], view: "stats", hidden: true },
  { id: "stats.reload", title: "Count again", keys: ["r"], view: "stats", hidden: true },
  { id: "library.reload", title: "Reload library", keys: ["r"] },
  { id: "window.quit", title: "Quit", keys: ["q", "Esc"] },
  // Q, as q quits: quits, then starts a window on the code now on disk.
  { id: "window.restart", title: "Restart the window", keys: ["Q"] },
  { id: "window.fullscreen", title: "Fullscreen", keys: ["f"] },  { id: "palette.open", title: "Command palette", keys: [":"], hidden: true },
  { id: "settings.up", title: "Previous setting", keys: ["k", "Up"], view: "settings", hidden: true },
  { id: "settings.down", title: "Next setting", keys: ["j", "Down"], view: "settings", hidden: true },
  { id: "settings.activate", title: "Change setting", keys: ["Enter", "Space"], view: "settings", hidden: true },
  { id: "extensions.up", title: "Previous row", keys: ["k", "Up"], view: "extensions", hidden: true },
  { id: "extensions.down", title: "Next row", keys: ["j", "Down"], view: "extensions", hidden: true },
  { id: "extensions.activate", title: "Install extension or show its details", keys: ["Enter"], view: "extensions", hidden: true },
  { id: "extensions.update", title: "Update extension", keys: ["u"], view: "extensions", hidden: true },
  { id: "extensions.updateAll", title: "Update all extensions", keys: ["U"], view: "extensions", hidden: true },
  { id: "extensions.remove", title: "Uninstall extension or remove repo", keys: ["x"], view: "extensions", hidden: true },
  { id: "extension.up", title: "Previous source", keys: ["k", "Up"], view: "extension", hidden: true },
  { id: "extension.down", title: "Next source", keys: ["j", "Down"], view: "extension", hidden: true },
  { id: "extension.settings", title: "Source settings", keys: ["Enter", "S"], view: "extension", hidden: true },
  { id: "extension.update", title: "Update extension", keys: ["u"], view: "extension", hidden: true },
  { id: "extension.uninstall", title: "Uninstall extension", keys: ["x"], view: "extension", hidden: true },
  { id: "extensions.addRepo", title: "Add extension repo", keys: ["a"], view: "extensions", hidden: true },
  { id: "extensions.filter", title: "Filter extensions", keys: ["/"], view: "extensions", hidden: true },
  { id: "extensions.languages", title: "English or every language", keys: ["l"], view: "extensions", hidden: true },
  { id: "browse.tab", title: "Sources or extensions", keys: ["Tab"], view: ["sources", "extensions"], hidden: true },
  { id: "sources.up", title: "Previous source", keys: ["k", "Up"], view: "sources", hidden: true },
  { id: "sources.down", title: "Next source", keys: ["j", "Down"], view: "sources", hidden: true },
  { id: "sources.pin", title: "Pin or unpin the source", keys: ["p"], view: "sources", hidden: true },
  { id: "sources.languages", title: "Languages and sources", keys: ["l"], view: "sources", hidden: true },
  { id: "sources.open", title: "Open source", keys: ["Enter"], view: "sources", hidden: true },
  { id: "source.left", title: "Previous manga", keys: ["h"], view: "source", hidden: true },
  { id: "source.right", title: "Next manga", keys: ["l"], view: "source", hidden: true },
  { id: "source.up", title: "Row up", keys: ["k", "Up"], view: "source", hidden: true },
  { id: "source.down", title: "Row down", keys: ["j", "Down"], view: "source", hidden: true },
  { id: "source.popular", title: "Popular", keys: ["p"], view: "source", hidden: true },
  { id: "source.latest", title: "Latest", keys: ["n"], view: "source", hidden: true },
  { id: "source.search", title: "Search this source", keys: ["/"], view: "source", hidden: true },
  { id: "source.open", title: "Open manga", keys: ["Enter"], view: "source", hidden: true },
  // F, as on the Library: f is fullscreen everywhere.
  { id: "source.filters", title: "Filter this source", keys: ["F"], view: "source", hidden: true },
  // s saves the search showing; b opens the source's saved searches.
  { id: "source.save", title: "Save this search", keys: ["s"], view: "source", hidden: true },
  { id: "source.saved", title: "Saved searches", keys: ["b"], view: "source", hidden: true },
  { id: "source.settings", title: "Source settings", keys: ["S"], view: ["sources", "source"], hidden: true },
  // Logs in or passes a challenge by hand in miharchy-webview (#98).
  { id: "source.webview", title: "Open in WebView", keys: ["W"], view: ["sources", "source"], hidden: true },
  { id: "panel.up", title: "Previous row", keys: ["k", "Up"], view: ["source-filters", "source-settings"], hidden: true },
  { id: "panel.down", title: "Next row", keys: ["j", "Down"], view: ["source-filters", "source-settings"], hidden: true },
  { id: "panel.choose", title: "Change or open a row", keys: ["Enter", "Space"], view: ["source-filters", "source-settings"], hidden: true },
  // Settings save as they change; filters wait for a, as Mihon's Filter button.
  { id: "panel.apply", title: "Apply the filters", keys: ["a"], view: "source-filters", hidden: true },
  { id: "panel.reset", title: "Reset the filters", keys: ["x"], view: "source-filters", hidden: true },
  // / searches what the screen shows: one source there, every source here.
  { id: "global.search", title: "Search every source", keys: ["/"], view: ["sources", "global"], hidden: true },
  { id: "global.left", title: "Previous result", keys: ["h"], view: "global", hidden: true },
  { id: "global.right", title: "Next result", keys: ["l"], view: "global", hidden: true },
  { id: "global.up", title: "Previous source", keys: ["k", "Up"], view: "global", hidden: true },
  { id: "global.down", title: "Next source", keys: ["j", "Down"], view: "global", hidden: true },
  { id: "global.open", title: "Open manga", keys: ["Enter"], view: "global", hidden: true },
  { id: "global.pinnedOnly", title: "Search pinned sources only, or every source", keys: ["p"], view: "global", hidden: true },
  { id: "global.onlyResults", title: "Show only sources with results, or every source", keys: ["F"], view: "global", hidden: true },
  { id: "manga.menu", title: "Menu for the chapter", keys: ["Shift+F10", "Menu"], view: "manga", hidden: true },
  { id: "manga.up", title: "Previous chapter", keys: ["k", "Up"], view: ["manga", "manga-select"], hidden: true },
  { id: "manga.down", title: "Next chapter", keys: ["j", "Down"], view: ["manga", "manga-select"], hidden: true },
  { id: "manga.library", title: "Add to or remove from library", keys: ["a"], view: ["manga", "manga-remove"], hidden: true },
  { id: "manga.read", title: "Read chapter", keys: ["Enter"], view: "manga", hidden: true },
  { id: "manga.categories", title: "Categories", keys: ["c"], view: "manga", hidden: true },
  { id: "manga.download", title: "Download chapters", keys: ["d"], view: ["manga", "manga-select"], hidden: true },
  { id: "manga.deleteDownload", title: "Delete downloads", keys: ["x"], view: ["manga", "manga-select", "manga-remove"], hidden: true },
  { id: "manga.select", title: "Select chapters", keys: ["v"], view: "manga", hidden: true },
  { id: "manga.selectAll", title: "Select every shown chapter", keys: ["A"], view: ["manga", "manga-select"], hidden: true },
  { id: "manga.invert", title: "Invert the chapter selection", keys: ["I"], view: ["manga", "manga-select"], hidden: true },
  // Mihon's download menu: the next 1, 5, 10, 25 or a typed number of
  // unread chapters, all unread, or the bookmarked ones.
  { id: "manga.downloads", title: "Download next, unread or bookmarked chapters", keys: ["U"], view: "manga", hidden: true },
  { id: "manga.downloadsUp", title: "Previous row", keys: ["k", "Up"], view: "manga-download", hidden: true },
  { id: "manga.downloadsDown", title: "Next row", keys: ["j", "Down"], view: "manga-download", hidden: true },
  { id: "manga.downloadsChoose", title: "Download these chapters", keys: ["Enter", "Space"], view: "manga-download", hidden: true },
  // Shift, as r refreshes: R and P write read state.
  { id: "manga.markRead", title: "Mark read", keys: ["R"], view: ["manga", "manga-select"], hidden: true },
  { id: "manga.markUnread", title: "Mark unread", keys: ["u"], view: ["manga", "manga-select"], hidden: true },
  { id: "manga.markPrevious", title: "Mark every chapter before read", keys: ["P"], view: "manga", hidden: true },
  { id: "manga.bookmark", title: "Bookmark or unbookmark", keys: ["b"], view: ["manga", "manga-select"], hidden: true },
  // Mihon's Start / Resume button; Enter reads the chapter under the cursor.
  { id: "manga.resume", title: "Read the next unread chapter", keys: ["Space"], view: "manga", hidden: true },
  // F, as the Library's sort and filter.
  { id: "manga.options", title: "Filter and sort chapters", keys: ["F"], view: "manga", hidden: true },
  { id: "manga.optionsUp", title: "Previous row", keys: ["k", "Up"], view: "manga-options", hidden: true },
  { id: "manga.optionsDown", title: "Next row", keys: ["j", "Down"], view: "manga-options", hidden: true },
  { id: "manga.optionsChoose", title: "Change filter or sort", keys: ["Enter", "Space"], view: "manga-options", hidden: true },
  { id: "downloads.open", title: "Download queue", keys: ["D"], view: ["library", "manga"], hidden: true },
  // The views a sync changes; the palette runs it from anywhere.
  { id: "sync.now", title: "Sync now", keys: ["s"], view: ["library", "updates"], hidden: true },
  { id: "downloads.up", title: "Previous download", keys: ["k", "Up"], view: "downloads", hidden: true },
  { id: "downloads.down", title: "Next download", keys: ["j", "Down"], view: "downloads", hidden: true },
  { id: "downloads.moveUp", title: "Move the download up", keys: ["K"], view: "downloads", hidden: true },
  { id: "downloads.moveDown", title: "Move the download down", keys: ["J"], view: "downloads", hidden: true },
  { id: "downloads.top", title: "Move the download to the top", keys: ["t"], view: "downloads", hidden: true },
  { id: "downloads.bottom", title: "Move the download to the bottom", keys: ["b"], view: "downloads", hidden: true },
  { id: "downloads.mangaTop", title: "Move the manga's downloads to the top", keys: ["T"], view: "downloads", hidden: true },
  { id: "downloads.mangaBottom", title: "Move the manga's downloads to the bottom", keys: ["B"], view: "downloads", hidden: true },
  { id: "downloads.startNow", title: "Start downloading now", keys: ["s"], view: "downloads", hidden: true },
  { id: "downloads.sortNumber", title: "Sort the queue by chapter number", keys: ["n"], view: "downloads", hidden: true },
  { id: "downloads.sortDate", title: "Sort the queue by upload date", keys: ["u"], view: "downloads", hidden: true },
  { id: "downloads.dequeue", title: "Take out of the queue", keys: ["x"], view: "downloads", hidden: true },
  { id: "downloads.dequeueManga", title: "Take the manga out of the queue", keys: ["C"], view: "downloads", hidden: true },
  { id: "downloads.clear", title: "Cancel all downloads", keys: ["X"], view: "downloads", hidden: true },
  { id: "downloads.toggle", title: "Start or stop downloading", keys: ["Space"], view: "downloads", hidden: true },
  { id: "manga.track", title: "Tracking", keys: ["t"], view: "manga", hidden: true },
  // Mihon's WebView and Share, on a desktop: the browser and the clipboard.
  // y yanks, as in vim. In the reader they act on the chapter.
  { id: "manga.openWeb", title: "Open the manga in the browser", keys: ["o"], view: "manga", hidden: true },
  { id: "manga.copyLink", title: "Copy the manga's link", keys: ["y"], view: "manga", hidden: true },
  { id: "manga.notes", title: "Write notes on the manga", keys: ["n"], view: "manga", hidden: true },
  // Mihon's title: a long press copies it, a tap searches it everywhere.
  { id: "manga.copyTitle", title: "Copy the manga's title", keys: ["Y"], view: "manga", hidden: true },
  { id: "manga.setCover", title: "Set the cover from an image file", keys: ["e"], view: "manga", hidden: true },
  { id: "manga.resetCover", title: "Reset the cover to the source's", keys: ["E"], view: "manga", hidden: true },
  // Mihon's fetch interval (#440): the days between library updates of the manga.
  { id: "manga.interval", title: "Set the manga's update interval", keys: ["i"], view: "manga", hidden: true },
  { id: "manga.saveCover", title: "Save the cover to Pictures", keys: ["S"], view: "manga", hidden: true },
  { id: "manga.copyCover", title: "Copy the cover image", keys: ["C"], view: "manga", hidden: true },
  { id: "manga.searchTitle", title: "Search every source for the title", keys: ["/"], view: "manga", hidden: true },
  { id: "reader.openWeb", title: "Open the chapter in the browser", keys: ["o"], view: "reader", hidden: true },
  { id: "reader.copyLink", title: "Copy the chapter's link", keys: ["y"], view: "reader", hidden: true },
  // b, as on a manga's chapter list.
  { id: "reader.bookmark", title: "Bookmark or unbookmark the chapter", keys: ["b"], view: "reader", hidden: true },
  // Mihon's page actions. Y yanks the page as y yanks the link.
  { id: "reader.savePage", title: "Save the page to Pictures", keys: ["S"], view: "reader", hidden: true },
  { id: "reader.copyPage", title: "Copy the page image", keys: ["Y"], view: "reader", hidden: true },
  { id: "reader.setAsCover", title: "Set the page as the manga cover", keys: ["e"], view: "reader", hidden: true },
  { id: "track.up", title: "Up", keys: ["k", "Up"], view: ["manga-track", "manga-track-pick"], hidden: true },
  { id: "track.down", title: "Down", keys: ["j", "Down"], view: ["manga-track", "manga-track-pick"], hidden: true },
  { id: "track.search", title: "Find the manga on the tracker", keys: ["Enter"], view: "manga-track", hidden: true },
  { id: "track.status", title: "Reading status", keys: ["s"], view: "manga-track", hidden: true },
  { id: "track.chapters", title: "Chapters read", keys: ["c"], view: "manga-track", hidden: true },
  { id: "track.score", title: "Score", keys: ["S"], view: "manga-track", hidden: true },
  { id: "track.unbind", title: "Stop tracking", keys: ["x"], view: "manga-track", hidden: true },
  { id: "track.start", title: "Started reading on", keys: ["d"], view: "manga-track", hidden: true },
  { id: "track.finish", title: "Finished reading on", keys: ["D"], view: "manga-track", hidden: true },
  { id: "track.private", title: "Private or public", keys: ["p"], view: "manga-track", hidden: true },
  { id: "track.openWeb", title: "Open the track in the browser", keys: ["o"], view: "manga-track", hidden: true },
  { id: "track.copyLink", title: "Copy the track's link", keys: ["y"], view: "manga-track", hidden: true },
  { id: "track.choose", title: "Choose", keys: ["Enter"], view: "manga-track-pick", hidden: true },
  { id: "manga.categoryUp", title: "Previous category", keys: ["k", "Up"], view: "manga-categories", hidden: true },
  { id: "manga.categoryDown", title: "Next category", keys: ["j", "Down"], view: "manga-categories", hidden: true },
  { id: "manga.categoryToggle", title: "In or out of category", keys: ["Space", "Enter"], view: "manga-categories", hidden: true },
  { id: "reader.left", title: "Page to the left", keys: ["h", "Left"], view: "reader", hidden: true },
  { id: "reader.right", title: "Page to the right", keys: ["l", "Right"], view: "reader", hidden: true },
  { id: "reader.next", title: "Next page", keys: ["Space"], view: "reader", hidden: true },
  { id: "reader.down", title: "Scroll down", keys: ["j", "Down"], view: "reader", hidden: true },
  { id: "reader.up", title: "Scroll up", keys: ["k", "Up"], view: "reader", hidden: true },
  { id: "reader.pageDown", title: "Next page", keys: ["PageDown"], view: "reader", hidden: true },
  { id: "reader.pageUp", title: "Previous page", keys: ["PageUp"], view: "reader", hidden: true },
  { id: "reader.halfDown", title: "Half a view down", keys: ["d"], view: "reader", hidden: true },
  { id: "reader.halfUp", title: "Half a view up", keys: ["u"], view: "reader", hidden: true },
  { id: "reader.mode", title: "Next reading mode", keys: ["m"], view: "reader", hidden: true },
  { id: "reader.nextChapter", title: "Next chapter", keys: ["]"], view: "reader", hidden: true },
  { id: "reader.previousChapter", title: "Previous chapter", keys: ["["], view: "reader", hidden: true },
  { id: "reader.first", title: "First page", keys: ["Home"], view: "reader", hidden: true },
  { id: "reader.last", title: "Last page", keys: ["End"], view: "reader", hidden: true },
  { id: "reader.goto", title: "Go to page", keys: ["g"], view: "reader", hidden: true },
  { id: "reader.fit", title: "Next page fit", keys: ["z"], view: "reader", hidden: true },
  // Paged modes zoom the page; the strip's zoom is its width.
  { id: "reader.zoomIn", title: "Zoom in, or a wider strip", keys: ["+", "="], view: "reader", hidden: true },
  { id: "reader.zoomOut", title: "Zoom out, or a narrower strip", keys: ["-"], view: "reader", hidden: true },
  { id: "reader.zoomReset", title: "Reset the zoom", keys: ["0"], view: "reader", hidden: true },
  { id: "reader.settings", title: "Reader settings", keys: ["s"], view: "reader", hidden: true },
  { id: "reader.chapters", title: "Chapter list", keys: ["t"], view: "reader", hidden: true },
  { id: "reader.hud", title: "Show or hide reader controls", keys: ["i"], view: "reader", hidden: true },
  // x moves the two-page pairs by one page for the chapter; x again undoes it.
  { id: "reader.shiftPairs", title: "Shift the two-page pairs by one page", keys: ["x"], view: "reader", hidden: true },
  // Held: p pauses auto-scroll, and letting go resumes it (Main.qml reads the release).
  { id: "reader.pause", title: "Hold to pause auto-scroll", keys: ["p"], view: "reader", hidden: true },
  { id: "reader.autoScroll", title: "Auto-scroll on or off", keys: ["a"], view: "reader", hidden: true },
  { id: "reader.original", title: "Original pages on or off", keys: ["O"], view: "reader", hidden: true },
  // Only on the Catch-up stop (Reader.caughtUp); elsewhere they do nothing.
  { id: "reader.catchUpContinue", title: "Continue this manga", keys: ["c"], view: "reader", hidden: true },
  { id: "reader.catchUpNext", title: "Next manga in Up next", keys: ["n"], view: "reader", hidden: true },
  { id: "reader.settingsUp", title: "Previous setting", keys: ["k", "Up"], view: "reader-settings", hidden: true },
  { id: "reader.settingsDown", title: "Next setting", keys: ["j", "Down"], view: "reader-settings", hidden: true },
  { id: "reader.settingsPrevTab", title: "Previous settings tab", keys: ["h", "Left"], view: "reader-settings", hidden: true },
  { id: "reader.settingsNextTab", title: "Next settings tab", keys: ["l", "Right"], view: "reader-settings", hidden: true },
  { id: "reader.settingsChoose", title: "Change setting", keys: ["Enter", "Space"], view: "reader-settings", hidden: true },
  { id: "reader.chaptersUp", title: "Previous chapter", keys: ["k", "Up"], view: "reader-chapters", hidden: true },
  { id: "reader.chaptersDown", title: "Next chapter", keys: ["j", "Down"], view: "reader-chapters", hidden: true },
  { id: "reader.chaptersChoose", title: "Open chapter", keys: ["Enter", "Space"], view: "reader-chapters", hidden: true },
  // The pane (Pane.js). Ctrl+Right before library.right, which takes Right
  // with Ctrl held too; p opens the drawer, i the pane (Main.qml run).
  { id: "library.paneFocus", title: "Move to the pane", keys: ["Ctrl+Right"], view: "library", hidden: true },
  { id: "library.paneToggle", title: "Show or hide the pane", keys: ["i"], view: "library", hidden: true },
  { id: "library.paneDrawer", title: "Open or close the pane drawer", keys: ["p"], view: "library", hidden: true },
  // The context menu (Menus.js): Shift+F10 and the Menu key open it on the
  // cursor's manga or chapter; its own keys (menu.*) are with the panels'.
  { id: "library.menu", title: "Menu for the manga", keys: ["Shift+F10", "Menu"], view: "library", hidden: true },
  { id: "library.left", title: "Previous manga", keys: ["h", "Left"], view: "library", hidden: true },
  { id: "library.right", title: "Next manga", keys: ["l", "Right"], view: "library", hidden: true },
  { id: "library.up", title: "Row up", keys: ["k", "Up"], view: "library", hidden: true },
  { id: "library.down", title: "Row down", keys: ["j", "Down"], view: "library", hidden: true },
  { id: "library.open", title: "Open manga", keys: ["Enter"], view: "library", hidden: true },
  { id: "library.nextCategory", title: "Next category", keys: ["Tab"], view: "library", hidden: true },
  { id: "library.previousCategory", title: "Previous category", keys: ["Backtab"], view: "library", hidden: true },
  { id: "library.categories", title: "Categories", keys: ["c"], view: "library", hidden: true },
  // u, as Check for new chapters on Updates: Mihon's Update category.
  { id: "library.update", title: "Check this category for new chapters", keys: ["u"], view: "library", hidden: true },
  // Act on the selection, or on the manga under the cursor, as on Updates:
  // v as on a manga's chapters, since Space reads on; U, not u, which
  // checks for new chapters.
  { id: "library.remove", title: "Remove from library", keys: ["x"], view: ["library", "library-remove"], hidden: true },
  { id: "library.select", title: "Select or deselect the manga", keys: ["v"], view: "library", hidden: true },
  { id: "library.rangeSelect", title: "Select from the last selected manga to the cursor", keys: ["V"], view: "library", hidden: true },
  { id: "library.migrate", title: "Migrate the selected manga", keys: ["M"], view: "library", hidden: true },
  { id: "library.selectAll", title: "Select every manga in the category", keys: ["A"], view: "library", hidden: true },
  { id: "library.invert", title: "Invert the selection", keys: ["I"], view: "library", hidden: true },
  { id: "library.markRead", title: "Mark every chapter read", keys: ["R"], view: "library", hidden: true },
  { id: "library.markUnread", title: "Mark every chapter unread", keys: ["U"], view: "library", hidden: true },
  { id: "library.download", title: "Download next, unread or bookmarked chapters", keys: ["d"], view: "library", hidden: true },
  { id: "library.deleteDownloads", title: "Delete downloads", keys: ["X"], view: "library", hidden: true },
  { id: "library.setCategories", title: "Change categories", keys: ["C"], view: "library", hidden: true },
  { id: "library.pickUp", title: "Previous category", keys: ["k", "Up"], view: "library-categories", hidden: true },
  { id: "library.pickDown", title: "Next category", keys: ["j", "Down"], view: "library-categories", hidden: true },
  { id: "library.pickToggle", title: "In or out of category", keys: ["Space", "Enter"], view: "library-categories", hidden: true },
  { id: "library.search", title: "Search the library", keys: ["/"], view: "library", hidden: true },
  // F, not f: f is fullscreen everywhere.
  { id: "library.options", title: "Sort and filter", keys: ["F"], view: "library", hidden: true },
  // Space, as a manga's Read the next unread chapter.
  { id: "library.continue", title: "Read the next unread chapter", keys: ["Space"], view: "library", hidden: true },
  // g cycles how the tabs group the library: categories, source, status.
  { id: "library.group", title: "Group the library by category, source or status", keys: ["g"], view: "library", hidden: true },
  { id: "library.showHidden", title: "Show or hide the hidden categories until the window closes", keys: ["H"], view: "library", hidden: true },
  // e opens the Feed (Feed.js): one strip per source and saved search.
  { id: "feed.open", title: "Feed", keys: ["e"], view: "library", hidden: true },
  { id: "library.display", title: "Switch between the cover grid and the list", keys: ["L"], view: "library", hidden: true },
  { id: "library.random", title: "Open a random manga", keys: ["z"], view: "library", hidden: true },
  { id: "library.optionsLess", title: "One column fewer", keys: ["h", "Left"], view: "library-options", hidden: true },
  { id: "library.optionsMore", title: "One column more", keys: ["l", "Right"], view: "library-options", hidden: true },
  { id: "library.optionsUp", title: "Previous row", keys: ["k", "Up"], view: "library-options", hidden: true },
  { id: "library.optionsDown", title: "Next row", keys: ["j", "Down"], view: "library-options", hidden: true },
  { id: "library.optionsChoose", title: "Change filter or sort", keys: ["Enter", "Space"], view: "library-options", hidden: true },
  { id: "categories.up", title: "Previous category", keys: ["k", "Up"], view: "categories", hidden: true },
  { id: "categories.down", title: "Next category", keys: ["j", "Down"], view: "categories", hidden: true },
  { id: "categories.moveUp", title: "Move category up", keys: ["K"], view: "categories", hidden: true },
  { id: "categories.moveDown", title: "Move category down", keys: ["J"], view: "categories", hidden: true },
  { id: "categories.add", title: "Add category", keys: ["a"], view: "categories", hidden: true },
  { id: "categories.rename", title: "Rename category", keys: ["Enter"], view: "categories", hidden: true },
  { id: "categories.remove", title: "Delete category", keys: ["x"], view: "categories", hidden: true },
  { id: "history.paneFocus", title: "Move to the pane", keys: ["Ctrl+Right"], view: "history", hidden: true },
  { id: "history.paneToggle", title: "Show or hide the pane", keys: ["i"], view: "history", hidden: true },
  { id: "history.paneDrawer", title: "Open or close the pane drawer", keys: ["p"], view: "history", hidden: true },
  { id: "history.menu", title: "Menu for the history entry", keys: ["Shift+F10", "Menu"], view: "history", hidden: true },
  { id: "history.up", title: "Previous entry", keys: ["k", "Up"], view: "history", hidden: true },
  { id: "history.down", title: "Next entry", keys: ["j", "Down"], view: "history", hidden: true },
  { id: "history.open", title: "Open manga", keys: ["Enter"], view: "history", hidden: true },
  { id: "history.resume", title: "Resume chapter", keys: ["Space"], view: "history", hidden: true },
  { id: "history.remove", title: "Remove from history", keys: ["x"], view: "history", hidden: true },
  { id: "history.clear", title: "Clear history", keys: ["X"], view: "history", hidden: true },
  { id: "history.search", title: "Search the history", keys: ["/"], view: "history", hidden: true },
  { id: "updates.paneFocus", title: "Move to the pane", keys: ["Ctrl+Right"], view: "updates", hidden: true },
  { id: "updates.paneToggle", title: "Show or hide the pane", keys: ["i"], view: "updates", hidden: true },
  { id: "updates.paneDrawer", title: "Open or close the pane drawer", keys: ["p"], view: "updates", hidden: true },
  { id: "updates.menu", title: "Menu for the update", keys: ["Shift+F10", "Menu"], view: "updates", hidden: true },
  { id: "updates.up", title: "Previous update", keys: ["k", "Up"], view: "updates", hidden: true },
  { id: "updates.down", title: "Next update", keys: ["j", "Down"], view: "updates", hidden: true },
  { id: "updates.open", title: "Open manga", keys: ["Enter"], view: "updates", hidden: true },
  { id: "updates.read", title: "Read chapter", keys: ["o"], view: "updates", hidden: true },
  // Not r: r reloads what a view shows, and a library update asks every
  // source.
  { id: "updates.check", title: "Check for new chapters", keys: ["u"], view: "updates", hidden: true },
  // Act on the selection, or on the update under the cursor. U, not u as on
  // a manga: u checks here.
  { id: "updates.select", title: "Select or deselect the update", keys: ["Space"], view: "updates", hidden: true },
  { id: "updates.selectAll", title: "Select all updates", keys: ["A"], view: "updates", hidden: true },
  { id: "updates.invert", title: "Invert the selection", keys: ["I"], view: "updates", hidden: true },
  { id: "updates.markRead", title: "Mark read", keys: ["R"], view: "updates", hidden: true },
  { id: "updates.markUnread", title: "Mark unread", keys: ["U"], view: "updates", hidden: true },
  { id: "updates.bookmark", title: "Bookmark or unbookmark", keys: ["b"], view: "updates", hidden: true },
  { id: "updates.download", title: "Download chapters", keys: ["d"], view: "updates", hidden: true },
  { id: "updates.deleteDownload", title: "Delete downloads", keys: ["x"], view: "updates", hidden: true },
  { id: "updates.filter", title: "Filter updates", keys: ["F"], view: "updates", hidden: true },
  { id: "updates.stop", title: "Stop the library update", keys: ["C"], view: "updates", hidden: true },
  // c as in calendar, Mihon's Upcoming button on Updates.
  { id: "view.upcoming", title: "Upcoming", keys: ["c"], view: "updates", hidden: true },
  { id: "upcoming.up", title: "Previous manga", keys: ["k", "Up"], view: "upcoming", hidden: true },
  { id: "upcoming.down", title: "Next manga", keys: ["j", "Down"], view: "upcoming", hidden: true },
  { id: "upcoming.open", title: "Open manga", keys: ["Enter"], view: "upcoming", hidden: true },
  { id: "categories.autoDownload", title: "Include in or exclude from auto-download", keys: ["d"], view: "categories", hidden: true },
  { id: "categories.update", title: "Include in or exclude from updates", keys: ["u"], view: "categories", hidden: true },
  { id: "categories.hide", title: "Hide or show the category in the library", keys: ["h"], view: "categories", hidden: true },
  { id: "categories.keepDownloads", title: "Keep or delete read downloads", keys: ["p"], view: "categories", hidden: true },
  { id: "setup.up", title: "Previous step", keys: ["k", "Up"], view: "setup", hidden: true },
  { id: "setup.down", title: "Next step", keys: ["j", "Down"], view: "setup", hidden: true },
  // !, as in "what is wrong": every letter near it means something on the Library.
  { id: "view.check", title: "Library check", keys: ["!"], view: "library", hidden: true },
  { id: "check.up", title: "Previous row", keys: ["k", "Up"], view: "check", hidden: true },
  { id: "check.down", title: "Next row", keys: ["j", "Down"], view: "check", hidden: true },
  // Space and x as on Updates: select, then act on the selection or the row.
  { id: "check.select", title: "Select the problem or its group", keys: ["Space"], view: "check", hidden: true },
  { id: "check.dismiss", title: "Dismiss the problem, or bring a dismissed one back", keys: ["x"], view: "check", hidden: true },
  { id: "check.dismissed", title: "Show the dismissed problems, or the others", keys: ["X"], view: "check", hidden: true },
  { id: "check.activate", title: "Update the extension, or merge the duplicate", keys: ["Enter"], view: "check", hidden: true },
  // M as on a manga and a source.
  { id: "check.migrate", title: "Migrate the selected manga", keys: ["M"], view: "check", hidden: true },
  // M, not m: m is the reader's reading mode, and a migration is a big step.
  { id: "manga.migrate", title: "Migrate to another source", keys: ["M"], view: "manga", hidden: true },
  { id: "migrate.batch", title: "Migrate a source", keys: ["M"], view: "sources", hidden: true },
  { id: "setup.activate", title: "Run step", keys: ["Enter", "Space"], view: "setup", hidden: true }
]

// ev: { key, text, ctrl }. Returns { key, text, ctrl } with defaults so
// callers can pass a QML KeyEvent's fields straight through.
function keyEvent(key, text, modifiers) {
  return { key: key, text: text || "", ctrl: (modifiers & 0x04000000) !== 0, shift: (modifiers & 0x02000000) !== 0 }
}

var KEY_LABELS = { F10: true, Menu: true, Space: true, Tab: true, Backtab: true, Backspace: true, Home: true, End: true, PageUp: true, PageDown: true, Left: true, Up: true, Right: true, Down: true }

function matches(label, ev) {
  if (label.indexOf("Ctrl+") === 0) return ev.ctrl && ev.key === KEY[label.slice(5)]
  if (label.indexOf("Shift+") === 0) return ev.shift && ev.key === KEY[label.slice(6)]
  if (label === "Esc") return ev.key === KEY.Escape
  if (label === "Enter") return ev.key === KEY.Return || ev.key === KEY.Enter
  if (KEY_LABELS[label] === true) return ev.key === KEY[label]
  return !ev.ctrl && ev.text === label
}

// The commands a view can run, in table order, built once per view: a key
// then walks the few that apply, not the whole table.
var inView = {}

// Rebinding (#449): keys.json maps action ids to keys, as
// { "library.search": "s", "window.quit": ["q", "Esc"] }. Main.qml reads it
// at start and calls bind(). Each row keeps its table keys as defaults, so
// bind starts from them and an action the file leaves out keeps its keys.
commands.forEach(function(c) { c.defaults = c.keys })
var rebound = false

function isKey(k) {
  if (typeof k === "string" && k.indexOf("Ctrl+") === 0) return KEY_LABELS[k.slice(5)] === true
  if (typeof k === "string" && k.indexOf("Shift+") === 0) return KEY_LABELS[k.slice(6)] === true
  return typeof k === "string" && (k === "Esc" || k === "Enter" || KEY_LABELS[k] === true || (k.length === 1 && k.trim() !== ""))
}

function overlap(a, b) {
  if (!a.view || !b.view) return true
  var bv = [].concat(b.view)
  return [].concat(a.view).some(function(v) { return bv.indexOf(v) !== -1 })
}

// text: keys.json's text, "" when there is none. Sets every command's keys
// and returns the problems, one line each; a binding with a problem is
// ignored. An action's keys go on its rows that have keys (the palette row
// of a keyed action has none), or on all its rows when none has. A key is
// taken when another action in a shared view already has it; a row's own
// defaults never count, so table order still settles those. Of two of the
// file's bindings that want one key, the earlier one is refused. An empty list is refused,
// so no action, the palette above all, loses its last key.
function bind(text) {
  commands.forEach(function(c) { c.keys = c.defaults })
  inView = {}
  rebound = false
  if (!String(text || "").trim()) return []
  var map
  try { map = JSON.parse(text) } catch (e) { return ["keys.json is not JSON: " + e.message] }
  if (map === null || typeof map !== "object" || Array.isArray(map)) return ["keys.json is not an object of action ids"]
  var problems = []
  var wanted = []
  Object.keys(map).forEach(function(id) {
    var rows = commands.filter(function(c) { return c.id === id })
    if (!rows.length) return problems.push("unknown action " + id)
    var keyed = rows.filter(function(c) { return c.defaults.length > 0 })
    if (keyed.length) rows = keyed
    var keys = [].concat(map[id])
    if (!keys.length) return problems.push(id + ": no key")
    var bad = keys.filter(function(k) { return !isKey(k) })
    if (bad.length) return problems.push(id + ": not a key: " + JSON.stringify(bad[0]))
    wanted.push({ id: id, rows: rows, keys: keys })
  })
  // Every binding goes on at once, so a swap (j for k, k for j) works; a
  // conflicting one comes off, its defaults return, and the rest are checked
  // again, until none conflicts.
  var clash = true
  while (clash) {
    clash = false
    commands.forEach(function(c) { c.keys = c.defaults })
    wanted.forEach(function(w) { w.rows.forEach(function(r) { r.keys = w.keys }) })
    for (var w = 0; w < wanted.length && !clash; w++) {
      var taken = takenBy(wanted[w])
      if (taken) {
        problems.push(wanted[w].id + ": " + taken)
        wanted.splice(w, 1)
        clash = true
      }
    }
  }
  rebound = wanted.length > 0
  return problems
}

// "<key> is taken by <id>" when another action in a view the binding's
// rows share has one of its new keys, or "".
function takenBy(w) {
  for (var i = 0; i < w.rows.length; i++) {
    for (var j = 0; j < commands.length; j++) {
      var c = commands[j]
      if (c.id === w.id || !overlap(w.rows[i], c)) continue
      for (var k = 0; k < w.keys.length; k++) {
        if (w.rows[i].defaults.indexOf(w.keys[k]) === -1 && c.keys.indexOf(w.keys[k]) !== -1) return w.keys[k] + " is taken by " + c.id
      }
    }
  }
  return ""
}

function commandsIn(view) {
  if (!inView[view]) inView[view] = commands.filter(function(c) { return !c.view || [].concat(c.view).indexOf(view) !== -1 })
  return inView[view]
}

// state: { palette: bool, view: view id, editing: "" or the command prefix
// of the open edit field, as "settings", confirming: bool }. Returns a
// command id, or null for no command (in the palette or an edit, null lets
// the field type the key). While a setup step waits for consent, only y, n
// and Esc answer, so a stray key neither runs nor drops it.
function dispatch(state, ev) {
  if (state.editing) {
    if (ev.key === KEY.Escape) return state.editing + ".cancel"
    if (ev.key === KEY.Return || ev.key === KEY.Enter) return state.editing + ".commit"
    return null
  }
  if (state.confirming) {
    if (!ev.ctrl && ev.text === "y") return "setup.confirm"
    if (ev.key === KEY.Escape || (!ev.ctrl && ev.text === "n")) return "setup.cancel"
    return null
  }
  if (state.palette) {
    if (ev.key === KEY.Escape) return "palette.close"
    if (ev.key === KEY.Return || ev.key === KEY.Enter) return "palette.run"
    if (ev.key === KEY.Up || (ev.ctrl && ev.key === KEY.P)) return "palette.up"
    if (ev.key === KEY.Down || (ev.ctrl && ev.key === KEY.N)) return "palette.down"
    return null
  }
  // An armed manga remove or downloads delete takes only the keys of its own
  // rows: no global command runs, and any other key just keeps them.
  var armed = state.view === "manga-remove"
  var here = commandsIn(state.view)
  if (armed) here = here.filter(function(c) { return c.view })
  for (var i = 0; i < here.length; i++) {
    for (var j = 0; j < here[i].keys.length; j++) {
      if (matches(here[i].keys[j], ev)) return here[i].id
    }
  }
  return armed ? "manga.disarm" : null
}

// The event of a key label, as handleKey takes it.
function labelEvent(label) {
  var modifiers = 0
  if (label.indexOf("Ctrl+") === 0) { modifiers = 0x04000000; label = label.slice(5) }
  else if (label.indexOf("Shift+") === 0) { modifiers = 0x02000000; label = label.slice(6) }
  if (label === "Esc") return { key: KEY.Escape, text: "\u001b", modifiers: modifiers }
  if (label === "Enter") return { key: KEY.Return, text: "\r", modifiers: modifiers }
  if (KEY_LABELS[label] === true) return { key: KEY[label], text: label === "Space" ? " " : label === "Tab" ? "\t" : "", modifiers: modifiers }
  return { key: label.toUpperCase().charCodeAt(0), text: label, modifiers: modifiers }
}

// The key press that runs the command in scope, from its keys as bound now,
// so keys.json applies; null when no key gives this id back there. A click
// on a control sends it through handleKey, as the hint bar does.
function press(id, scope) {
  var here = commandsIn(scope)
  for (var i = 0; i < here.length; i++) {
    if (here[i].id !== id) continue
    for (var j = 0; j < here[i].keys.length; j++) {
      var ev = labelEvent(here[i].keys[j])
      if (dispatch({ view: scope }, keyEvent(ev.key, ev.text, ev.modifiers)) === id) return ev
    }
  }
  return null
}

// The Enter key as handleKey takes it. A double click on an item puts the
// cursor there and sends this, so it runs what Enter runs on that screen.
// A new object each time: the key handlers set accepted on it.
function enter() {
  return { key: KEY.Return, text: "\r", modifiers: 0 }
}

// The Esc key, for a Cancel button beside a text field.
function escape() {
  return { key: KEY.Escape, text: "\u001b", modifiers: 0 }
}

var HINT_KEYS = { enter: [KEY.Return, "\r"], esc: [KEY.Escape, "\u001b"], space: [KEY.Space, " "], tab: [KEY.Tab, "\t"] }

// A hint line split into its parts ("x remove", "enter open"), each with
// the key event a click on it sends, or key null. A part whose first word
// is a named key or one character is a key; a run of single keys ("j k
// move", "h l another match") is movement, which a click on the item
// does instead; a digit is a count ("3 selected"), not a key.
function hintParts(hint) {
  return String(hint || "").split("   ").filter(function(p) { return p.trim() !== "" }).map(function(part) {
    var words = part.trim().split(" ")
    var named = HINT_KEYS[words[0]]
    var single = words[0].length === 1 && !/[0-9]/.test(words[0]) && !(words.length > 1 && words[1].length === 1)
    var key = named ? { key: named[0], text: named[1], modifiers: 0 }
      : single ? { key: words[0].toUpperCase().charCodeAt(0), text: words[0], modifiers: 0 } : null
    return { text: part.trim(), key: key }
  })
}

var HINT_LABELS = { enter: "Enter", esc: "Esc", space: "Space", tab: "Tab" }

// A hint line with rebound keys swapped in. The hints name the table's
// default keys; each leading key word of a part ("j k move", "x remove")
// becomes the first key now bound to the command that key ran in scope.
// scope "" (an edit field's hint) keeps the text.
function hintText(hint, scope) {
  if (!rebound || !scope) return String(hint || "")
  var here = commandsIn(scope)
  return String(hint || "").split("   ").map(function(part) {
    var words = part.split(" ")
    for (var i = 0; i < words.length; i++) {
      var label = HINT_LABELS[words[i]] || (words[i].length === 1 && !/[0-9]/.test(words[i]) ? words[i] : null)
      if (!label) break
      var ran = here.filter(function(c) { return c.defaults.indexOf(label) !== -1 })[0]
      if (ran && ran.keys.indexOf(label) === -1) words[i] = ran.keys[0].length === 1 ? ran.keys[0] : ran.keys[0].toLowerCase()
    }
    return words.join(" ")
  }).join("   ")
}

// The palette's rows for a query: listed commands whose title contains it,
// ignoring case, in table order.
function paletteRows(query) {
  var q = String(query || "").toLowerCase()
  return commands.filter(function(c) {
    return !c.hidden && c.title.toLowerCase().indexOf(q) !== -1
  })
}

// The palette cursor after moving by delta over count rows; it wraps.
function moveCursor(cursor, delta, count) {
  if (count <= 0) return 0
  return ((cursor + delta) % count + count) % count
}

if (typeof module !== "undefined") {
  module.exports = {
    KEY: KEY,
    commands: commands,
    keyEvent: keyEvent,
    dispatch: dispatch,
    enter: enter,
    escape: escape,
    press: press,
    hintParts: hintParts,
    hintText: hintText,
    bind: bind,
    paletteRows: paletteRows,
    moveCursor: moveCursor
  }
}
