// Drive steps for the two-pane Browse capture at 1440x900:
//   s7-browse.png   Sources / Extensions / Feed segment, 276px left source list with icons,
//                   pinned source + PT-BR + Local source, Open Comics Archive 5-col grid
//                   with active filter badge and "In library" chips.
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
  var listed = function() {
    return browseView.screen === "source" && browseView.listing !== null && browseView.listing.state !== "loading" && browseView.gridItems.length > 0
  }
  var goFilter = function(label) {
    for (var i = 0; i < 100 && browseView.panelRows[browseView.panel.cursor].label !== label; i++) key("j")
  }

  var rows = [
    [null, function() {
      hover(keyRoot, 1, 1)
      root.run("view.browse")
    }, function() { return root.view === "browse" && browseView.src.state === "ok" && browseView.sourceRows.length > 0 }],
    [null, function() {
      var idx = browseView.sourceRows.findIndex(function(s) { return s.name && s.name.indexOf("Open Comics Archive") === 0 })
      if (idx < 0) throw new Error("Open Comics Archive not in sourceRows")
      browseView.sourceCursor = idx
      root.run("sources.open")
    }, listed],
    [null, function() {
      root.run("source.filters")
    }, function() { return browseView.panel !== null && browseView.panelRows.length > 0 }],
    ["s7-browse", function() {
      // Pick Format -> Series so the active filter badge shows and all 14 series (in-library + discoverable) fill the 5-col grid
      goFilter("Format")
      key("Enter")
      goFilter("Series")
      key("Enter")
      key("a")
      log("browse-apply", { sources: browseView.sourceRows.map(function(s) { return s.name || s.header }) })
    }, function() { return browseView.panel === null && listed() }]
  ]

  function run(n) {
    if (n >= rows.length) return after(300, function() {
      log("browse", { count: browseView.gridItems.length, titles: browseView.gridItems.map(function(m) { return m.title + (m.inLibrary ? " [inLib]" : "") }) })
      log("finished", "browse")
      done()
    })
    var row = rows[n], name = row[0], act = row[1], until = row[2], maxMs = row[3] || 12000
    var started = Date.now(), quiet = 0
    var next = function() { run(n + 1) }
    try { act() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]) }
    var wait = function() {
      var ready = false
      try { ready = (!until || until()) && steady() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]); return next() }
      quiet = ready ? quiet + 1 : 0
      if (quiet < 8 && Date.now() - started < maxMs) return after(80, wait)
      if (quiet < 8) log("step-error", [name || ("step-" + n), "never ready", browseView.screen])
      if (!name) return next()
      after(150, function() {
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
