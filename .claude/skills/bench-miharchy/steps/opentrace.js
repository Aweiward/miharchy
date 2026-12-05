  // Where a chapter open spends its time: the first frame each stage holds, from openOn.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      // BENCH_MODE ltr | rtl | vertical, with -plain for the control: Crop borders and Auto levels off, so nothing scans.
      var mode = Quickshell.env("BENCH_MODE") || "ltr", plain = /-plain$/.test(mode)
      if (plain) {
        var st = root.settingsState
        root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { cropBordersPaged: false, autoLevels: false }) })
      }
      var target = B.ids[mode.replace(/-plain$/, "")], t = Date.now(), seen = {}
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
        stages.forEach(function(s) { if (!(s[0] in seen) && s[1]()) seen[s[0]] = Date.now() - t })
        // A stage with no visual change schedules no frame: ask for every frame while tracing.
        keyRoot.Window.window.update()
        return "shown" in seen
      }, 30000, function() { B.result("opentrace", Object.assign({ mode: mode, scanning: reader.scanning }, seen)); B.later(500, done) })
    })
  }]]
