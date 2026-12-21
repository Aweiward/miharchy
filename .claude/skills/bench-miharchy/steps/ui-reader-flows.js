  // ui-reader-flows: measures reader input counts (keyboard & mouse), control visibility duration,
  // and page coverage on both baseline (no HUD) and HUD trees. Runs on lib-2000h (has B.ids.next: 3 chapters, 20 pages each).
  return [[0, function() {
    B.hook()
    var res = { hasHud: false, keyboard: {}, mouse: {}, visibility: {}, coverage: {} }
    function visibleTexts(parent) {
      return B.all(parent, function(i) {
        return i.visible && i.opacity > 0 && typeof i.text === "string" && i.text.length > 0 && i.width > 0 && i.height > 0
      })
    }
    function rectUnionArea(rects) {
      // Exact pixel area of union of axis-aligned rectangles via coordinate compression
      if (!rects.length) return 0
      var xs = [], ys = []
      rects.forEach(function(r) { xs.push(r.x, r.x + r.w); ys.push(r.y, r.y + r.h) })
      xs.sort(function(a, b) { return a - b }); ys.sort(function(a, b) { return a - b })
      var area = 0
      for (var i = 0; i < xs.length - 1; i++) {
        var dx = xs[i + 1] - xs[i]
        if (dx <= 0) continue
        var mx = xs[i] + dx / 2
        for (var j = 0; j < ys.length - 1; j++) {
          var dy = ys[j + 1] - ys[j]
          if (dy <= 0) continue
          var my = ys[j] + dy / 2
          for (var k = 0; k < rects.length; k++) {
            var r = rects[k]
            if (mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h) { area += dx * dy; break }
          }
        }
      }
      return Math.round(area)
    }
    function measureCoverage() {
      var rw = reader.width, rh = reader.height
      var rects = []
      // On HUD builds, measure visible HUD bars (objectName "readerTopBar", "readerBottomBar")
      var bars = B.all(reader, function(i) {
        return (i.objectName === "readerTopBar" || i.objectName === "readerBottomBar") && i.visible && i.opacity > 0.01 && i.width > 0 && i.height > 0
      })
      if (bars.length) {
        bars.forEach(function(b) {
          var p = b.mapToItem(reader, 0, 0)
          rects.push({ name: b.objectName, x: p.x, y: p.y, w: b.width, h: b.height })
        })
      } else {
        // Baseline: permanent bottom status text items directly under reader (exclude transition/panel/loading)
        var kids = reader.children || []
        for (var i = 0; i < kids.length; i++) {
          var k = kids[i]
          if (k.visible && k.opacity > 0.01 && typeof k.text === "string" && k.text.length > 0 && k.y > rh * 0.7 && k.width > 0 && k.height > 0) {
            rects.push({ name: "text:" + k.text.slice(0, 24), x: k.x, y: k.y, w: k.width, h: k.height })
          }
        }
      }
      var px = rectUnionArea(rects)
      return { viewport: rw + "x" + rh, rects: rects, areaPx: px, pct: Math.round(px * 10000 / (rw * rh)) / 100 }
    }
    function hudBtn(name) {
      return find(reader, function(i) { return i.objectName === name && i.visible && i.width > 0 && i.height > 0 })
    }
    B.settle(function() {
      var target = B.ids.next
      root.openOn({ mangaId: target.manga, chapterId: target.chapters[0] }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
        var hasHud = reader.hudShown !== undefined
        res.hasHud = hasHud
        B.series([
          // 1. Measure coverage & idle hide
          function(next) {
            if (!hasHud) {
              res.coverage.shown = measureCoverage()
              B.later(4500, function() {
                res.coverage.afterIdle = measureCoverage()
                res.visibility = { hides: false, stayMs: -1, note: "permanent bottom text; no auto-hide" }
                next()
              })
            } else {
              // Trigger HUD via deliberate pause at top edge (past 250ms dwell) and measure coverage + hide duration
              hover(reader, reader.width / 2, 10)
              B.later(320, function() {
                res.coverage.shown = measureCoverage()
                var t0 = B.now()
                // Move pointer away from edge to center so idle timer starts
                hover(reader, reader.width / 2, reader.height / 2)
                B.until(function() { return !reader.hudShown }, 10000, function(at) {
                  res.visibility = { hides: at !== null, stayMs: at === null ? -1 : Math.round(at - t0) }
                  B.later(250, function() {
                    res.coverage.hidden = measureCoverage()
                    next()
                  })
                })
              })
            }
          },
          // 2. Keyboard: bookmark (b)
          function(next) {
            var before = reader.reader.chapters[reader.reader.index].bookmarked
            key("b")
            B.until(function() { return reader.reader.chapters[reader.reader.index].bookmarked !== before }, 4000, function(at) {
              res.keyboard.bookmark = { inputs: 1, ok: at !== null }
              // restore
              key("b")
              B.until(function() { return reader.reader.chapters[reader.reader.index].bookmarked === before }, 4000, function() { next() })
            })
          },
          // 3. Keyboard: settings (s)
          function(next) {
            key("s")
            B.later(150, function() {
              res.keyboard.settings = { inputs: 1, ok: reader.panelOpen === true }
              key("Esc")
              B.later(150, next)
            })
          },
          // 4. Keyboard: chapter list
          function(next) {
            if (reader.chaptersOpen !== undefined) {
              key("t")
              B.later(150, function() {
                res.keyboard.chapterList = { inputs: 1, ok: reader.chaptersOpen === true }
                key("Esc")
                B.later(150, next)
              })
            } else {
              // Baseline: no in-reader chapter list; must exit reader (1) + open manga detail (1 if from library/updates)
              res.keyboard.chapterList = { inputs: null, ok: false, note: "no in-reader chapter list; Esc leaves reader (1 from detail, 2 from library)" }
              next()
            }
          },
          // 5. Keyboard: next chapter (])
          function(next) {
            var idx0 = reader.reader.index
            key("]")
            B.until(function() { return reader.reader && reader.reader.index === idx0 + 1 && reader.reader.state === "ok" }, 8000, function(at) {
              res.keyboard.nextChapter = { inputs: 1, ok: at !== null }
              key("[")
              B.until(function() { return reader.reader && reader.reader.index === idx0 && reader.reader.state === "ok" }, 8000, function() { next() })
            })
          },
          // 6. Keyboard: jump to page 10 (g + "10" + Enter = 4 keys)
          function(next) {
            key("g")
            B.later(100, function() {
              var ed = reader.editing
              reader.pageField.text = "10"
              key("Enter")
              B.until(function() { return reader.reader && reader.reader.page === 9 }, 4000, function(at) {
                res.keyboard.jumpToPage = { inputs: 4, commandKeys: 2, ok: ed && at !== null, note: "g + '1' + '0' + Enter" }
                key("Home")
                B.later(150, next)
              })
            })
          },
          // 7. Mouse controls
          function(next) {
            if (!hasHud) {
              res.mouse = {
                chapterList: { inputs: null, ok: false, note: "no clickable control in reader" },
                bookmark: { inputs: null, ok: false, note: "no clickable control in reader" },
                settings: { inputs: null, ok: false, note: "no clickable control in reader" },
                nextChapter: { inputs: null, ok: false, note: "no clickable control in reader" },
                jumpToPage: { inputs: null, ok: false, note: "no clickable scrubber in reader" }
              }
              next()
              return
            }
            B.series([
              // Reveal HUD by pausing pointer at top edge (past 250ms dwell)
              function(n) { hover(reader, reader.width / 2, 8); B.later(320, n) },
              // Mouse: chapter list button
              function(n) {
                var btn = hudBtn("hudChaptersBtn")
                if (!btn) { res.mouse.chapterList = { inputs: null, ok: false }; return n() }
                click(btn)
                B.later(150, function() {
                  res.mouse.chapterList = { inputs: 1, ok: reader.chaptersOpen === true }
                  key("Esc")
                  B.later(150, n)
                })
              },
              // Mouse: bookmark button
              function(n) {
                hover(reader, reader.width / 2, 8)
                B.later(320, function() {
                  var btn = hudBtn("hudBookmarkBtn")
                  if (!btn) { res.mouse.bookmark = { inputs: null, ok: false }; return n() }
                  var before = reader.reader.chapters[reader.reader.index].bookmarked
                  click(btn)
                  B.until(function() { return reader.reader.chapters[reader.reader.index].bookmarked !== before }, 4000, function(at) {
                    res.mouse.bookmark = { inputs: 1, ok: at !== null }
                    click(btn)
                    B.until(function() { return reader.reader.chapters[reader.reader.index].bookmarked === before }, 4000, function() { n() })
                  })
                })
              },
              // Mouse: settings button
              function(n) {
                hover(reader, reader.width / 2, 8)
                B.later(320, function() {
                  var btn = hudBtn("hudSettingsBtn")
                  if (!btn) { res.mouse.settings = { inputs: null, ok: false }; return n() }
                  click(btn)
                  B.later(150, function() {
                    res.mouse.settings = { inputs: 1, ok: reader.panelOpen === true }
                    key("Esc")
                    B.later(150, n)
                  })
                })
              },
              // Mouse: next chapter button
              function(n) {
                hover(reader, reader.width / 2, reader.height - 8)
                B.later(320, function() {
                  var btn = hudBtn("hudNextChapterBtn")
                  if (!btn) { res.mouse.nextChapter = { inputs: null, ok: false }; return n() }
                  var idx0 = reader.reader.index
                  click(btn)
                  B.until(function() { return reader.reader && reader.reader.index === idx0 + 1 && reader.reader.state === "ok" }, 8000, function(at) {
                    res.mouse.nextChapter = { inputs: 1, ok: at !== null }
                    key("[")
                    B.until(function() { return reader.reader && reader.reader.index === idx0 && reader.reader.state === "ok" }, 8000, function() { n() })
                  })
                })
              },
              // Mouse: jump to page via scrubber click
              function(n) {
                hover(reader, reader.width / 2, reader.height - 8)
                B.later(320, function() {
                  var sc = hudBtn("hudScrubber")
                  if (!sc) { res.mouse.jumpToPage = { inputs: null, ok: false }; return n() }
                  click(sc, Math.round(sc.width * 0.5), Math.round(sc.height / 2))
                  B.until(function() { return reader.reader && reader.reader.page >= 8 && reader.reader.page <= 11 }, 4000, function(at) {
                    res.mouse.jumpToPage = { inputs: 1, ok: at !== null, landedPage: reader.reader ? reader.reader.page + 1 : -1 }
                    n()
                  })
                })
              }
            ], next)
          }
        ], function() {
          B.result("readerFlows", res)
          B.later(200, done)
        })
      })
    })
  }]]
