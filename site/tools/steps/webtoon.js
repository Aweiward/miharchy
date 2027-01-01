// Drive steps for the Webtoon (long-strip vertical scroll) capture at 1440x900:
//   s5-reader-webtoon.png   Wuffle Ch. 5 (The Carrot Hunt, CC0 re-paneled vertical strip),
//                           scrolled cleanly mid-chapter with HUD hidden.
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
  var strip = function() {
    return all(reader, function(c) { return c.cacheBuffer !== undefined && c.contentY !== undefined && c.contentHeight > 0 }, [])[0]
  }
  var libraryUp = function() {
    return root.connection.state === "ok" && root.view === "library" && libraryView.manga.length > 0
  }
  var pageUp = function() {
    return reader.open && reader.reader.state === "ok"
  }

  var rows = [
    [null, function() {
      hover(keyRoot, keyRoot.width / 2, keyRoot.height / 2)
    }, libraryUp],
    [null, function() {
      var m = libraryView.manga.find(function(x) { return x.title === "Wuffle" })
      if (!m) throw new Error("Wuffle not in library")
      root.v.wuffleId = m.id
      Session.send(root.config, { route: "chapter.list", body: { mangaIds: [m.id] } }, function(reply) {
        var chs = reply.data.chapters || []
        var ch5 = chs.find(function(c) { return Math.round(c.chapterNumber) === 5 }) || chs[0]
        log("wuffle-open", { mangaId: m.id, chapterId: ch5.id, name: ch5.name })
        root.openOn({ mangaId: m.id, chapterId: ch5.id }, false)
      })
    }, function() { return pageUp() && !reader.hudShown && !!strip() }, 15000],
    [null, function() {
      var s = strip()
      s.contentY = 480
      wheel(s, -120)
    }, function() { return pageUp() && !reader.hudShown }],
    ["s5-reader-webtoon", function() {
      var s = strip()
      s.contentY = 590
      log("webtoon", { mode: reader.reader.mode, page: reader.reader.page, contentY: s.contentY, contentHeight: s.contentHeight, hud: reader.hudShown })
    }, function() { return pageUp() && !reader.hudShown }]
  ]

  function run(n) {
    if (n >= rows.length) return after(300, function() { log("finished", "webtoon"); root.run("window.quit") })
    var row = rows[n], name = row[0], act = row[1], until = row[2], maxMs = row[3] || 12000
    var started = Date.now(), quiet = 0
    var next = function() { run(n + 1) }
    try { act() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]) }
    var wait = function() {
      var ready = false
      try { ready = (!until || until()) && steady() } catch (e) { log("step-error", [name || ("step-" + n), String(e)]); return next() }
      quiet = ready ? quiet + 1 : 0
      if (quiet < 8 && Date.now() - started < maxMs) return after(80, wait)
      if (quiet < 8) log("step-error", [name || ("step-" + n), "never ready", root.overlay.scope])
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
