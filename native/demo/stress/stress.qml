import QtQuick
import MiharchyNative

// Scene-graph loss under turns: open/close 100 times, hide/show, reparent, release the window's resources, destroy and
// recreate the surface. After each loss the current page must come back (pageShown within 3 s), else STUCK.
Item {
  id: root
  property var surface: null
  property int stuck: 0
  property bool turning: true
  property int hideDecodes: 0
  readonly property int chapter: Number(env.SG_CHAPTER)
  readonly property int pages: Number(env.SG_PAGES)
  readonly property int wchapter: Number(env.SG_WCHAPTER || 0)
  readonly property int wpages: Number(env.SG_WPAGES || 0)
  function log(s) { console.log("STRESS " + s) }

  Item { id: holderA; anchors.fill: parent }
  Item { id: holderB; anchors.fill: parent; anchors.margins: 40 }
  Component { id: surfaceC; PageSurface { anchors.fill: parent; stripWidth: Math.round(width * 0.6) } }

  function make(webtoon) {
    surface = surfaceC.createObject(holderA)
    surface.setCore(env.SG_URL, env.SG_SECRET)
    openSome(webtoon)
  }
  function openSome(webtoon) {
    if (webtoon && wchapter) surface.open(wchapter, wpages, true, 0)
    else surface.open(chapter, pages, false, Math.floor(Math.random() * 50))
  }

  // turns all along
  Timer {
    interval: 25; repeat: true; running: surface !== null && turning
    onTriggered: if (surface && surface.pageCount > 0) { if (surface.page >= surface.pageCount - 2) surface.goTo(0); else surface.next(); surface.scrollBy(300) }
  }

  property var steps: []
  function later(ms, fn) { var t = Qt.createQmlObject("import QtQuick; Timer {}", root); t.interval = ms; t.triggered.connect(function() { t.destroy(); fn() }); t.start() }
  function run() { if (steps.length === 0) { finish(); return } var s = steps.shift(); s[1](); later(s[0], run) }
  // After a loss: the current page must show again.
  function expectBack(what, d0) {
    steps.unshift([1200, function() {
      turning = false
      var t0 = Date.now()
      var poll = Qt.createQmlObject("import QtQuick; Timer { interval: 20; repeat: true }", root)
      poll.triggered.connect(function() {
        if (surface && (surface.pageShown(surface.page) || surface.pageError(surface.page) !== "")) {
          if (d0 !== undefined) log("BACK after " + what + " in " + (Date.now() - t0) + " ms, decodes +" + (surface.stats().decodes - d0))
          turning = true; poll.stop(); poll.destroy()
        }
        else if (Date.now() - t0 > 3000) { stuck++; log("STUCK after " + what + " page " + (surface ? surface.page : -1) + " " + JSON.stringify(surface ? surface.stats() : {})); turning = true; poll.stop(); poll.destroy() }
      })
      poll.start()
    }])
  }

  function finish() {
    log("DONE stuck=" + stuck + " stats=" + JSON.stringify(surface.stats()))
    Qt.quit()
  }

  Component.onCompleted: {
    make(false)
    var w = function() { return root.Window.window }
    steps.push([1500, function() { log("phase open/close") }])
    for (var i = 0; i < 100; i++) (function(i) { steps.push([60, function() { surface.close(); openSome(i % 10 === 9) }]) })(i)
    steps.push([1500, function() { openSome(false); log("phase hide/show") }])
    for (var k = 0; k < 10; k++) {
      // no turns across the hide: a re-decode then comes only from the lost textures
      steps.push([400, function() { turning = false }])
      steps.push([250, function() { hideDecodes = surface.stats().decodes; w().visible = false }])
      steps.push([10, function() { w().visible = true; expectBack("show", hideDecodes) }])
    }
    steps.push([300, function() { log("phase reparent") }])
    for (var r = 0; r < 10; r++) {
      steps.push([150, function() { surface.parent = holderB }])
      steps.push([150, function() { surface.parent = null }])
      steps.push([600, function() { surface.parent = holderA; expectBack("reparent") }])
    }
    steps.push([300, function() { log("phase releaseResources") }])
    for (var q = 0; q < 10; q++) steps.push([600, function() { w().releaseResources(); expectBack("releaseResources") }])
    steps.push([300, function() { log("phase destroy") }])
    for (var d = 0; d < 20; d++) (function(d) { steps.push([150, function() { var old = surface; surface = null; old.destroy(); make(d % 5 === 4) }]) })(d)
    steps.push([1500, function() { expectBack("destroy") }])
    steps.push([3500, function() {}])
    steps.push([3500, function() { log("end") }])
    run()
  }
}
