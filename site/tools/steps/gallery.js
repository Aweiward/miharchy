// Drive steps for the Brand-look gallery captures at 1440x900:
//   s1-library.png          Library (5-col grid, 222px rail, Up next, docked pane, hovered Resume banner)
//   s2-manga.png            Pepper&Carrot full manga page (blurred backdrop, notes, bookmarks, downloads)
//   s3-reader-paged.png     Pepper&Carrot paged reader with auto-hiding HUD revealed
//   s4-reader-settings.png  Paged reader with tabbed Reader settings side panel open
//   s6-updates.png          Updates with 4 day groups after a real library update (u), docked pane, hovered row
(function() {
  var all = function(from, test, out) {
    var kids = from.children || []
    for (var i = 0; i < kids.length; i++) {
      if (!kids[i].visible) continue
      if (test(kids[i])) out.push(kids[i])
      all(kids[i], test, out)
    }
    return out
  }
  var steady = function() {
    return all(keyRoot, function(i) { return i.status === Image.Loading && i.source !== undefined }, []).length === 0
  }
  var after = function(ms, fn) {
    var t = Qt.createQmlObject("import QtQuick; Timer {}", root)
    t.interval = ms
    t.triggered.connect(function() { t.destroy(); fn() })
    t.start()
  }
  var paneSettled = function() {
    return !root.paneShown || (root.paneDetail !== null && root.paneDetail.open && root.paneDetail.manga !== null)
  }
  var libraryUp = function() {
    return root.connection.state === "ok" && root.view === "library" && libraryView.manga.length >= 16
      && libraryView.upNextCards.length > 0 && root.paneReady && paneSettled()
  }
  var mangaUp = function() {
    return mangaDetail.open && mangaDetail.manga !== null && mangaDetail.related.state !== "loading"
  }
  var pageUp = function() {
    return reader.open && reader.reader.state === "ok"
  }
  var updatesUp = function() {
    return root.view === "updates" && updatesView.updates.state === "ok" && updatesView.rows.length > 0 && paneSettled()
  }

  var rows = [
    // Wait for Library + Up next + docked pane, select Pepper&Carrot in the grid, then hover a neighbor cover
    [null, function() {}, libraryUp],
    ["s1-library", function() {
      var idx = libraryView.manga.findIndex(function(m) { return m.title === "Pepper&Carrot" })
      if (idx < 0) throw new Error("Pepper&Carrot not in library")
      libraryView.library = Object.assign({}, libraryView.library, { cursor: idx, upNext: -1 })
      log("library", { count: libraryView.manga.length, cols: libraryView.gridColumns, upNext: libraryView.upNextCards.length, pcIndex: idx, pane: root.paneShown })
      // Hover a neighboring visible cover so the angled red Resume banner + checkbox + '...' button appear
      var hoverIdx = idx === 0 ? 1 : 0
      var cell = find(libraryView, function(i) { return i.modelData !== undefined && i.index === hoverIdx && i.current !== undefined })
      if (!cell) throw new Error("could not find cover cell " + hoverIdx + " to hover")
      hover(cell, cell.width / 2, cell.height / 2)
    }, function() { return libraryUp() && root.paneDetail && root.paneDetail.manga && root.paneDetail.manga.title === "Pepper&Carrot" }],

    // Open Pepper&Carrot full manga page
    ["s2-manga", function() {
      hover(keyRoot, 1, 1)
      var m = libraryView.manga.find(function(x) { return x.title === "Pepper&Carrot" })
      mangaDetail.openManga(m.id, false)
    }, mangaUp],

    // Open Ep. 38: The Healer in paged mode (real Resume / chapter open path)
    [null, function() {
      hover(keyRoot, keyRoot.width / 2, keyRoot.height / 2)
      key(" ")
    }, function() { return pageUp() && !reader.hudShown }],

    // Reveal the auto-hiding HUD via top-edge hover on Ep. 38 page 2 (clean full-color headroom under HUD)
    ["s3-reader-paged", function() {
      hover(reader, reader.width / 2, 10)
      log("reader-paged", { title: reader.reader.mangaTitle, mode: reader.reader.mode, page: reader.reader.page })
    }, function() { return pageUp() && reader.hudShown }],

    // Open the tabbed Reader settings side panel (s) on Display tab
    ["s4-reader-settings", function() {
      root.run("reader.settings")
      reader.setPanelTab(0)
      log("reader-settings", { scope: root.overlay.scope, open: reader.panelOpen })
    }, function() { return pageUp() && root.overlay.scope === "reader-settings" }],

    // Close reader + manga detail, switch to Updates, and run a real library update (u)
    [null, function() {
      root.run("reader.settingsClose")
      root.closeOverlays()
      root.run("view.updates")
    }, updatesUp],
    [null, function() {
      root.run("updates.check")
      root.v.checkStarted = true
    }, function() {
      var u = updatesView.updates
      return updatesUp() && !u.running && !u.checking && u.checkedAt > 0
    }, 30000],

    // Hover the second update row so row hover controls (play + checkbox) show beside the docked pane
    ["s6-updates", function() {
      var u = updatesView.updates
      log("updates", { running: u.running, checking: u.checking, checkedAt: u.checkedAt, rows: updatesView.rows.length, titles: updatesView.rows.map(function(r) { return r.header + " | " + r.title + " - " + r.chapter }) })
      var target = find(updatesView, function(i) { return i.modelData !== undefined && i.modelData.title && i.index === 1 && i.height > 40 })
      if (target) hover(target, target.width * 0.4, target.height / 2)
    }, updatesUp]
  ]

  function run(n) {
    if (n >= rows.length) return after(300, function() { log("finished", "gallery"); root.run("window.quit") })
    var row = rows[n], name = row[0], act = row[1], until = row[2], maxMs = row[3] || 12000
    var started = Date.now(), quiet = 0
    var next = function() { run(n + 1) }
    try { act() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]) }
    var wait = function() {
      var ready = false
      try { ready = (!until || until()) && steady() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]); return next() }
      quiet = ready ? quiet + 1 : 0
      if (quiet < 8 && Date.now() - started < maxMs) return after(80, wait)
      if (quiet < 8) log("step-error", [name || ("step-" + n), "never ready", root.view, root.overlay.scope])
      if (!name) return next()
      after(120, function() {
        grab(name)
        log("shot", name)
        after(350, next)
      })
    }
    after(120, wait)
  }

  return [[0, function() {
    log("graphics", { api: keyRoot.GraphicsInfo.api, software: GraphicsInfo.Software, size: [window.width, window.height] })
    run(0)
  }]]
})()
