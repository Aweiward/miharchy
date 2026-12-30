// Every screen and overlay of the redesign's spec, as one table: drive.sh runs the group that $SHOT_GROUP names, and
// the DRIVER lines it logs make the manifest. A row is [name, act, until, volatile]: act() opens the state, until()
// says it is there, and the shot follows once every image has loaded. A null name only acts. volatile gives the
// reason a shot can differ between two runs of the same code.
(function() {
  var ids = JSON.parse(Quickshell.env("SHOT_IDS") || "{}")
  var cmd = function() { var list = [].slice.call(arguments); return function() { list.forEach(function(id) { root.run(id) }) } }
  var times = function(id, n) { return function() { for (var i = 0; i < n; i++) root.run(id) } }
  var all = function(from, test, out) {
    var kids = from.children || []
    for (var i = 0; i < kids.length; i++) {
      if (!kids[i].visible) continue
      if (test(kids[i])) out.push(kids[i])
      all(kids[i], test, out)
    }
    return out
  }
  var type = function(text) { return function() {
    var field = all(keyRoot, function(i) { return i.cursorVisible !== undefined && i.activeFocus }, [])[0]
    if (!field) throw new Error("no text field has the focus")
    field.text = text
  } }
  var steady = function() { return all(keyRoot, function(i) { return i.status === Image.Loading && i.source !== undefined }, []).length === 0 }
  var after = function(ms, fn) {
    var t = Qt.createQmlObject("import QtQuick; Timer {}", root)
    t.interval = ms
    t.triggered.connect(function() { t.destroy(); fn() })
    t.start()
  }
  var away = function() { hover(keyRoot, 1, 1) }
  var overlayIs = function(scope) { return function() { return root.overlay.scope === scope } }
  var paneSettled = function() { return !root.paneShown || (root.paneDetail !== null && root.paneDetail.open && root.paneDetail.manga !== null) }
  var libraryUp = function() { return root.connection.state === "ok" && root.view === "library" && libraryView.manga.length > 0 && root.paneReady && paneSettled() }
  var updatesUp = function() { return updatesView.updates.state === "ok" && updatesView.rows.length > 0 && paneSettled() }
  var historyUp = function() { return historyView.history.state === "ok" && historyView.entries.length > 0 && paneSettled() }
  var settingsUp = function() { return root.settingsState.state === "ok" && settingsView.storage !== null && !settingsView.measuring && checkView.check.state === "ok" }
  var openManga = function(which) { return function() { root.closeOverlays(); mangaDetail.openManga(ids[which], false) } }
  var mangaUp = function() { return mangaDetail.open && mangaDetail.manga !== null && mangaDetail.related.state !== "loading" }
  var sourceAt = function(name) { return function() {
    browseView.sourceCursor = browseView.sourceRows.findIndex(function(s) { return s.name.indexOf(name) === 0 })
    root.run("sources.open")
  } }
  var listed = function() { return browseView.screen === "source" && browseView.listing !== null && browseView.listing.state !== "loading" }
  var searched = function() { return browseView.global !== null && browseView.global.groups.every(function(g) { return ["idle", "loading"].indexOf(g.state) === -1 }) }
  var read = function(which, n) { return function() {
    root.closeOverlays()
    // Off the top edge, where the pointer keeps the controls shown.
    hover(keyRoot, keyRoot.width / 2, keyRoot.height / 2)
    Session.send(root.config, { route: "chapter.list", body: { mangaIds: [ids[which]] } }, function(reply) {
      var on = reply.data.chapters.filter(function(c) { return c.isDownloaded })
      on.sort(function(a, b) { return a.chapterNumber - b.chapterNumber })
      root.openOn({ mangaId: ids[which], chapterId: on[n].id }, false)
    })
  } }
  var pageUp = function() { return reader.open && reader.reader.state === "ok" }
  var hudAway = function() { return pageUp() && !reader.hudShown }
  var hud = function() { hover(reader, reader.width / 2, 10) }
  var settingsAt = function(section) { return function() { root.settingsCursor = Settings.MAIN.findIndex(function(r) { return r.section === section }) } }

  var library = [
    ["library", away, libraryUp],
    ["library-hover", function() { var c = find(libraryView, function(i) { return i.modelData !== undefined && i.index === 3 && i.current !== undefined }); hover(c, c.width / 2, c.height / 2) }],
    ["library-selection", function() { away(); root.run("library.select"); root.run("library.right"); root.run("library.right"); root.run("library.select") }, paneSettled],
    ["library-set-categories", cmd("library.setCategories")],
    ["library-remove-armed", cmd("library.pickClose", "library.remove")],
    ["library-next-chapters", function() { key("Esc"); root.run("library.download") }, function() { return nextChapters.open }],
    ["library-menu", cmd("nextChapters.close", "library.menu"), function() { return contextMenu.open }],
    ["library-options", cmd("menu.close", "library.options")],
    ["library-search", cmd("library.optionsClose", "library.search")],
    ["library-search-results", type("lantern"), paneSettled],
    ["library-no-results", type("nothing has this title")],
    ["library-pane-toggle", cmd("library.cancel", "library.paneToggle"), libraryUp],
    // Under 1000 px of content the pane is a drawer that the row before opened.
    ["library-pane-focus", function() { if (!root.paneShown) root.run("library.paneToggle"); root.run("library.paneFocus") }, libraryUp],
    [null, function() { root.run("manga.paneBack"); if (Pane.mode(root.contentWidth) === "drawer") root.run("library.paneDrawer") }],
    ["library-grouped", cmd("library.group"), libraryUp],
    ["library-list", cmd("library.group", "library.group", "library.display"), libraryUp],
    ["library-modes", cmd("library.display", "mode.incognito", "mode.downloadedOnly"), function() { return root.downloadedOnly && root.settingsState.values.incognito && libraryUp() }],
    ["library-tracker-question", function() { root.run("mode.incognito"); root.run("mode.downloadedOnly"); root.trackAsk = { mangaIds: [ids.notes], chapter: 12 } }, function() { return !root.downloadedOnly && libraryUp() }],
    ["library-new-version", function() { root.run("trackAsk.no"); root.code = Object.assign({}, root.code, { changed: true }) }],
    ["palette", function() { root.code = Object.assign({}, root.code, { changed: false }); root.run("palette.open") }],
    ["palette-search", type("down")],
    ["categories", cmd("palette.close", "library.categories")],
    ["categories-rename", cmd("categories.down", "categories.rename")],
    ["categories-remove-armed", cmd("categories.cancel", "categories.remove")]
  ]
  var manga = [
    [null, function() {}, libraryUp],
    ["manga", openManga("notes"), mangaUp],
    ["manga-menu", cmd("manga.down", "manga.menu"), function() { return contextMenu.open }],
    ["manga-selection", cmd("menu.close", "manga.select", "manga.down", "manga.down")],
    ["manga-remove-armed", cmd("manga.selectEnd", "manga.library")],
    ["manga-categories", cmd("manga.disarm", "manga.categories")],
    ["manga-options", cmd("manga.categoriesClose", "manga.options")],
    ["manga-downloads", cmd("manga.optionsClose", "manga.downloads")],
    ["manga-notes", cmd("manga.downloadsClose", "manga.notes")],
    ["manga-set-cover", cmd("manga.cancel", "manga.setCover")],
    ["manga-interval", cmd("manga.cancel", "manga.interval")],
    ["manga-related", cmd("manga.cancel", "manga.related")],
    ["tracking", cmd("manga.relatedClose", "manga.track"), function() { return trackPanel.open && trackPanel.panel.state !== "loading" }],
    ["tracking-status", cmd("track.down", "track.status")],
    ["tracking-chapters", cmd("track.back", "track.chapters")],
    ["manga-scrolled", function() { root.run("track.cancel"); root.run("track.close"); times("manga.down", 14)() }],
    ["manga-no-chapters", openManga("empty"), mangaUp],
    ["manga-source-missing", openManga("gone"), mangaUp],
    ["manga-on-disk", openManga("paged"), mangaUp],
    ["migrate-search", cmd("manga.migrate"), function() { return migrateView.step === "search" && migrateView.search.groups.every(function(g) { return ["idle", "loading"].indexOf(g.state) === -1 }) }]
  ]
  var browse = [
    ["browse", cmd("view.browse"), function() { return browseView.src.state === "ok" }],
    ["browse-languages", cmd("sources.languages")],
    ["source", function() { root.run("sources.languagesClose"); sourceAt("Paper Lantern")() }, listed],
    ["source-filters", cmd("source.filters"), function() { return browseView.panel !== null && browseView.panelRows.length > 0 }],
    ["source-settings", cmd("panel.closeFilters", "source.settings"), function() { return browseView.panel !== null && browseView.panel.kind !== "filters" && browseView.panelRows.length > 0 }],
    ["source-saved", cmd("panel.closeSettings", "source.saved")],
    ["source-saved-remove", cmd("source.savedDelete")],
    ["source-search", cmd("source.savedNo", "source.savedClose", "source.search")],
    ["source-search-results", function() { type("harbor")(); root.run("source.commit") }, listed],
    ["source-no-results", function() { root.run("source.search"); type("nothing has this title")(); root.run("source.commit") }, listed],
    ["source-failed", function() { root.run("browse.back"); sourceAt("Fog Archive")() }, listed],
    ["source-local", function() { root.run("browse.back"); sourceAt("Local source")() }, listed],
    [null, function() { root.run("browse.back"); sourceAt("Ember Scans")() }, listed],
    ["manga-from-source", function() { browseView.gridCursor = browseView.gridItems.findIndex(function(m) { return !m.inLibrary }); root.run("source.open") }, mangaUp],
    ["manga-duplicates", function() { mangaDetail.dupes = libraryView.manga.slice(3, 5) }],
    ["global-search", function() { mangaDetail.close(); root.run("browse.back"); browseView.searchEverywhere("lantern") }, searched],
    ["feed", cmd("feed.open"), function() { return browseView.screen === "feed" && searched() }],
    ["feed-remove", cmd("feed.remove")],
    ["extensions", cmd("feed.removeNo", "browse.back", "browse.tab"), function() { return browseView.screen === "extensions" && extensionsView.ext.state === "ok" }],
    ["extensions-add-repo", cmd("extensions.addRepo")],
    ["extension-details", cmd("extensions.cancel", "extensions.down", "extensions.activate"), function() { return extensionsView.details !== null }]
  ]
  var phone = Quickshell.env("HOME") + "/Phone/phone_2026-12-28_09-00.tachibk"
  var restoreIs = function(step) { return function() { return restoreView.restore.step === step } }
  var lists = [
    [null, function() {}, libraryUp],
    ["updates", cmd("view.updates"), updatesUp],
    ["updates-menu", cmd("updates.down", "updates.menu"), function() { return contextMenu.open && paneSettled() }],
    ["updates-filter", cmd("menu.close", "updates.filter")],
    ["updates-selection", cmd("updates.filterClose", "updates.select", "updates.down", "updates.select"), paneSettled],
    ["updates-delete-armed", function() {
      root.run("updates.clearSelection")
      times("updates.down", updatesView.rows.findIndex(function(r) { return r.downloaded }) - updatesView.cursor)()
      root.run("updates.deleteDownload")
    }, function() { return updatesView.armed && paneSettled() }],
    ["upcoming", cmd("view.upcoming"), function() { return upcomingView.visible }],
    ["history", cmd("view.history"), historyUp],
    ["history-menu", cmd("history.down", "history.menu"), function() { return contextMenu.open && paneSettled() }],
    ["history-clear-armed", cmd("menu.close", "history.clear")],
    ["history-search", function() { root.run("history.up"); root.run("history.search"); type("lantern")() }, paneSettled],
    ["reading-card", cmd("history.cancel", "readingCard.open"), function() { return readingCard.open && readingCard.phase !== "loading" }],
    ["statistics", cmd("readingCard.close", "stats.open"), function() { return stats.open && stats.phase !== "loading" }],
    ["downloads", cmd("stats.close", "downloads.open"), function() { return downloadsView.open && downloadsView.queue.items.length > 0 }],
    ["downloads-clear-armed", cmd("downloads.down", "downloads.clear")],
    ["restore", cmd("downloads.up", "downloads.close", "restore.open")],
    ["restore-confirm", function() { type(phone)(); root.run("restore.commit") }, restoreIs("confirm")],
    ["sync-health", cmd("restore.close", "sync.health"), function() { return syncView.health.state === "ready" }],
    ["sync", cmd("sync.close", "sync.now"), function() { return syncView.sync.state === "done" }, "names the file it wrote, with the second"],
    [null, function() { Quickshell.execDetached(["cp", Quickshell.env("HOME") + "/phone_2026-12-29_09-00.tachibk", Quickshell.env("HOME") + "/Phone/"]) }],
    ["sync-held", cmd("sync.close", "sync.now"), function() { return syncView.sync.state === "held" }],
    ["restore-failed", function() { root.run("sync.close"); root.run("restore.open"); type("/nothing-here.tachibk")(); root.run("restore.commit") }, restoreIs("failed")],
    [null, function() { root.run("restore.close"); root.run("restore.open"); type(phone)(); root.run("restore.commit") }, restoreIs("confirm")],
    ["restore-done", cmd("restore.confirm"), restoreIs("done")]
  ]
  var migrateFrom = function(name) { return function() {
    migrateView.cursor = migrateView.froms.findIndex(function(s) { return s.name.indexOf(name) === 0 })
    root.run("migrate.open")
  } }
  var settings = [
    ["settings", cmd("view.settings"), settingsUp]
  ].concat(Settings.SECTIONS.slice(1).map(function(s) { return ["settings-" + s.title.toLowerCase().replace(/[^a-z]+/g, "-"), settingsAt(s.title)] })).concat([
    ["settings-storage", function() { root.settingsCursor = Settings.MAIN.length }],
    ["settings-trackers", function() { root.settingsCursor = settingsView.trackerStart + settingsView.trackers.list.length - 1 }],
    ["settings-login", function() { root.settingsCursor = settingsView.trackerStart + settingsView.trackers.list.findIndex(function(t) { return !t.loggedIn && !t.authUrl && !t.enhanced }); root.run("settings.activate") }],
    ["settings-folder", function() { root.run("login.cancel"); root.settingsCursor = Settings.MAIN.findIndex(function(r) { return r.type === "folder" }); root.run("settings.activate") }],
    ["check", cmd("settings.cancel", "view.check"), function() { return checkView.check.state === "ok" }],
    ["check-selection", cmd("check.select", "check.down", "check.select")],
    ["check-merge", function() { root.run("check.select"); checkView.cursor = checkView.rows.findIndex(function(r) { return r.type === "problem" && r.kind === "duplicate" }); root.run("check.activate") }, function() { return checkView.merging }],
    ["setup", cmd("check.mergeClose", "view.setup"), function() { return setupView.checked && !setupView.setup.job }],
    ["setup-confirm", function() { setupView.cursor = setupView.steps.findIndex(function(s) { return s.id === "launcher" }); root.run("setup.activate") }],
    // The phone step past every step before it, with Syncthing's ID as a QR code.
    ["setup-phone", function() {
      root.run("setup.cancel")
      var s = setupView.setup
      setupView.setup = Object.assign({}, s, {
        probe: Object.assign({}, s.probe, { coreInstalled: s.probe.coreSource, coreUnitEnabled: true, coreUnitActive: true, coreUnitCurrent: true, coreConfig: true }),
        server: { syncFolder: "/home/reader/Phone" }, phones: { count: 0 },
        syncthing: { installed: true, answering: true, myId: "SHOTS-ID", shared: false, knowsPhone: false, pendingDevices: [], pendingFolders: [], qr: Quickshell.env("MIHARCHY_SHOTS") + "/qr.png" }
      })
      setupView.cursor = setupView.steps.findIndex(function(s) { return s.id === "phoneBackups" })
    }, function() { return !!setupView.currentStatus.qr }],
    ["migrate-from", cmd("migrate.batch"), function() { return migrateView.step === "from" }],
    ["migrate-to", migrateFrom("Paper"), function() { return migrateView.step === "to" }],
    ["migrate-match", function() { root.run("migrate.back"); migrateFrom("Ember")() }, function() { return migrateView.step === "match" && migrateView.batch.search.groups.every(function(g) { return ["idle", "loading"].indexOf(g.state) === -1 }) }],
    ["migrate-confirm", cmd("migrate.open"), function() { return migrateView.step === "confirm" }],
    ["migrate-done", cmd("migrate.open"), function() { return migrateView.step === "done" }]
  ])
  var readerShots = [
    [null, function() {}, libraryUp],
    ["reader", read("paged", 1), hudAway],
    ["reader-controls", hud, function() { return reader.hudShown }],
    ["reader-page-menu", function() { reader.openPageMenu(reader.width / 2, reader.height / 2) }, function() { return contextMenu.open }],
    ["reader-goto", cmd("menu.close", "reader.goto")],
    ["reader-chapters", cmd("reader.cancel", "reader.chapters")]
  ].concat([0, 1, 2].map(function(tab) { return ["reader-settings-" + (tab + 1), function() {
    if (tab === 0) { root.run("reader.chaptersClose"); root.run("reader.settings") }
    reader.setPanelTab(tab)
  }] })).concat([
    ["reader-chapter-end", cmd("reader.settingsClose", "reader.last", "reader.next"), function() { return reader.reader.transition !== null }],
    ["reader-webtoon", read("webtoon", 0), hudAway],
    ["reader-webtoon-controls", hud, function() { return reader.hudShown }]
  ])
  var failed = function() { return reader.open && reader.reader.state !== "loading" }
  readerShots.push(["reader-failed", function() {
    root.closeOverlays()
    Session.send(root.config, { route: "chapter.list", body: { mangaIds: [ids.gone] } }, function(reply) { root.openOn({ mangaId: ids.gone, chapterId: reply.data.chapters[0].id }, false) })
  }, failed])
  var themed = [
    ["themed-library", away, libraryUp],
    // The options' cursor is only a color, which the default palette does not have.
    ["themed-options", function() { root.run("library.options"); times("library.optionsDown", 60)() }],
    ["themed-menu", cmd("library.optionsClose", "library.menu"), function() { return contextMenu.open }],
    ["themed-palette", cmd("menu.close", "palette.open")],
    ["themed-manga", function() { root.run("palette.close"); openManga("notes")() }, mangaUp],
    ["themed-settings", cmd("view.settings"), settingsUp],
    ["themed-updates", cmd("view.updates"), updatesUp]
  ]
  // A core with no library, then no core at all.
  var empty = [
    ["empty-library", function() {}, function() { return root.connection.state === "ok" }],
    ["empty-updates", cmd("view.updates"), function() { return updatesView.updates.state === "ok" }],
    ["empty-history", cmd("view.history"), function() { return historyView.history.state === "ok" }],
    ["empty-browse", cmd("view.browse"), function() { return browseView.src.state === "ok" }],
    ["empty-extensions", cmd("browse.tab"), function() { return ["idle", "loading"].indexOf(extensionsView.ext.state) === -1 }],
    ["empty-upcoming", cmd("view.upcoming")],
    ["empty-check", cmd("view.check"), function() { return checkView.check.state === "ok" }],
    ["empty-downloads", cmd("view.library", "downloads.open")]
  ]
  var down = [
    ["down-library", function() {}, function() { return root.connection.state === "down" }],
    ["down-updates", cmd("view.updates"), function() { return updatesView.updates.state === "down" }],
    ["down-browse", cmd("view.browse"), function() { return browseView.src.state === "down" }],
    ["down-settings", cmd("view.settings"), function() { return root.settingsState.state === "down" }]
  ]
  var groups = { library: library, manga: manga, browse: browse, lists: lists, settings: settings, reader: readerShots, themed: themed, empty: empty, down: down }

  function take(rows, n) {
    if (n >= rows.length) return after(200, function() { log("finished", rows.length); done() })
    var row = rows[n], started = Date.now(), quiet = 0
    var next = function() { take(rows, n + 1) }
    try { row[1]() } catch (e) { log("step-error", [row[0], String(e)]) }
    var wait = function() {
      var ready = false
      try { ready = (!row[2] || row[2]()) && steady() } catch (e) { log("step-error", [row[0], String(e)]); return next() }
      quiet = ready ? quiet + 1 : 0
      if (quiet < 8 && Date.now() - started < 6000) return after(60, wait)
      if (quiet < 8) log("step-error", [row[0], "never ready", root.overlay.scope])
      if (!row[0]) return next()
      // A blinking cursor would make two shots of one state differ.
      all(keyRoot, function(i) { return i.cursorVisible === true }, []).forEach(function(i) { i.cursorVisible = false })
      after(60, function() {
        keyRoot.grabToImage(function(r) {
          r.saveToFile(Quickshell.env("SHOT_EVIDENCE") + "/" + row[0] + ".png")
          log("shot", { name: row[0], group: Quickshell.env("SHOT_GROUP"), scope: root.overlay.scope, volatile: row[3] || "" })
          next()
        })
      })
    }
    after(60, wait)
  }
  return [[0, function() { log("graphics", { api: keyRoot.GraphicsInfo.api, software: GraphicsInfo.Software, size: [window.width, window.height] }); take(groups[Quickshell.env("SHOT_GROUP")], 0) }]]
})()
