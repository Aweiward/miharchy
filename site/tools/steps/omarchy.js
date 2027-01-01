// Drive steps for the Omarchy-themed Library capture at 1440x900:
//   s8-library-omarchy.png  Library with "Follow the Omarchy theme" ON (Tokyo Night colors, Inter font).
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
      && libraryView.upNextCards.length > 0 && root.paneReady && paneSettled() && theme.themed
  }

  var rows = [
    [null, function() { hover(keyRoot, 1, 1) }, libraryUp],
    ["s8-library-omarchy", function() {
      var idx = libraryView.manga.findIndex(function(m) { return m.title === "Pepper&Carrot" })
      if (idx >= 0) libraryView.library = Object.assign({}, libraryView.library, { cursor: idx, upNext: -1 })
      log("omarchy", { themed: theme.themed, canvas: String(theme.canvas), accent: String(theme.accent), count: libraryView.manga.length })
    }, function() { return libraryUp() && root.paneDetail && root.paneDetail.manga && root.paneDetail.manga.title === "Pepper&Carrot" }]
  ]

  function run(n) {
    if (n >= rows.length) return after(300, function() { log("finished", "omarchy"); root.run("window.quit") })
    var row = rows[n], name = row[0], act = row[1], until = row[2], maxMs = row[3] || 12000
    var started = Date.now(), quiet = 0
    var next = function() { run(n + 1) }
    try { act() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]) }
    var wait = function() {
      var ready = false
      try { ready = (!until || until()) && steady() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]); return next() }
      quiet = ready ? quiet + 1 : 0
      if (quiet < 8 && Date.now() - started < maxMs) return after(80, wait)
      if (quiet < 8) log("step-error", [name || ("step-" + n), "never ready", theme.themed])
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
