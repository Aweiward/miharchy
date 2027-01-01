// Drive steps for History and the native 2400x1350 Brand-look Reading Card export:
//   Saves $RUN/home/Pictures/Miharchy/reading-card-*.png via S, which images.sh copies to reading-card.png.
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
  var historyUp = function() {
    return root.view === "history" && historyView.history.state === "ok" && historyView.entries.length > 0
  }

  var rows = [
    [null, function() {
      hover(keyRoot, 1, 1)
      root.run("view.history")
    }, historyUp],
    [null, function() {
      root.run("readingCard.open")
    }, function() { return readingCard.open && readingCard.phase === "ok" && !readingCard.pending }, 15000],
    ["c2-card", function() {
      log("card", { phase: readingCard.phase, card: readingCard.card, pending: readingCard.pending })
    }, function() { return readingCard.open && readingCard.phase === "ok" && !readingCard.pending }],
    [null, function() {
      key("S")
    }, function() { return !!readingCard.note && readingCard.note.indexOf("Saved") !== -1 }, 15000]
  ]

  function run(n) {
    if (n >= rows.length) return after(400, function() {
      log("saved", { note: readingCard.note })
      log("finished", "card")
      root.run("window.quit")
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
      if (quiet < 8) log("step-error", [name || ("step-" + n), "never ready", readingCard.phase, readingCard.note])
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
