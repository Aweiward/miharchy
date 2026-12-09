  // Where a chapter open spends its time: the first frame each stage holds, from openOn.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      // BENCH_MODE ltr | rtl | vertical | webtoon, with -plain for the control: Crop borders and Auto levels off, so nothing scans.
      var mode = Quickshell.env("BENCH_MODE") || "ltr", plain = /-plain$/.test(mode)
      if (plain) {
        var st = root.settingsState
        root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { cropBordersPaged: false, autoLevels: false }) })
      }
      var target = B.ids[mode.replace(/-plain$/, "")], t = B.now(), seen = {}
      var page0 = function() { return B.all(reader, function(i) { return i.url !== undefined && i.status !== undefined && B.pageOf(i) === 0 })[0] }
      var stages = [
        ["readerOpen", function() { return reader.open }],
        ["pagesListed", function() { return reader.reader && reader.reader.state === "ok" && reader.reader.pages.length > 0 }],
        ["fileWritten", function() { var i = page0(); return i && i.fileUrl !== "" }],
        ["scanned", function() { return reader.reader && reader.reader.pages.length > 0 && reader.reader.pages[0] in reader.scans }],
        ["decoded", function() { var i = page0(); return i && i.status === Image.Ready }],
        ["shown", function() { return B.pageShown(0) }]
      ]
      root.openOn({ mangaId: target.manga, chapterId: target.chapter }, false)
      B.until(function() {
        stages.forEach(function(s) { if (!(s[0] in seen) && s[1]()) seen[s[0]] = B.now() - t })
        // A stage with no visual change schedules no frame: ask for every frame while tracing.
        keyRoot.Window.window.update()
        return "shown" in seen
      }, 30000, function() {
        // Each scanned page's own scan time (Canvas load to result), by page index, once the slots around page 0 settle.
        B.later(2000, function() {
          var scans = {}, boxes = {}
          var r3 = function(b) { return b ? [b.x, b.y, b.width, b.height].map(function(v) { return Math.round(v * 1000) / 1000 }) : null }
          for (var u in reader.scans) {
            var m = /\/api\/page\/\d+\/(\d+)/.exec(u), sc = reader.scans[u]
            if (!m) continue
            scans[m[1]] = sc.failed ? -1 : sc.ms
            // What the scan decided, to diff one scan path against another: the paged box, the strip box, the page's levels.
            if (!sc.failed) boxes[m[1]] = { page: r3(sc.page), strip: r3(sc.strip), levels: sc.levels && sc.levels.page ? [sc.levels.page.black, sc.levels.page.white] : null,
              stripLevels: sc.levels && sc.levels.strip ? [sc.levels.strip.black, sc.levels.strip.white] : null }
          }
          B.result("opentrace", Object.assign({ mode: mode, scanning: reader.scanning, scans: scans, boxes: boxes, surface: B.surface() ? 1 : 0, native: B.surface() ? B.surface().stats() : null }, seen))
          B.later(500, done)
        })
      })
    })
  }]]
