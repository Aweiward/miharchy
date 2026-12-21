  // ui-hud-exp: empirically compares HUD trigger modes ("edges" vs "anywhere") and idle timeouts (1500, 2500, 3500 ms)
  // in the real window while turning paged pages and scrolling a webtoon strip.
  return [[0, function() {
    B.hook()
    var out = { triggerModes: {}, idleTimes: {} }

    function runModeTest(mode, doneCb) {
      reader.setHudMode(mode)
      reader.setHudIdleMs(600) // short timeout during accidental-show test so separate triggers count cleanly
      var pagedShows = 0, webtoonShows = 0, edgeReachOk = false, edgeInputs = 0
      var wasShown = reader.hudShown
      var conn = function() {
        var nowShown = reader.hudShown
        if (nowShown && !wasShown) {
          if (phase === "paged") pagedShows++
          else if (phase === "webtoon") webtoonShows++
        }
        wasShown = nowShown
      }
      var phase = "init"
      reader.hudShownChanged.connect(conn)

      B.series([
        // Open paged chapter (next)
        function(n) {
          var target = B.ids.next
          root.openOn({ mangaId: target.manga, chapterId: target.chapters[0] }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
            reader.setHudMode(mode)
            reader.setHudIdleMs(600)
            wasShown = reader.hudShown
            n()
          })
        },
        // Phase 1: Turn 8 pages via left/right tap-zone clicks with small natural pointer drift (12 px) between clicks
        function(n) {
          phase = "paged"
          var steps = []
          for (var i = 0; i < 8; i++) {
            (function(k) {
              steps.push(function(nx) {
                var cx = Math.round(reader.width * 0.15) + (k % 2 === 0 ? 0 : 14)
                var cy = Math.round(reader.height * 0.5) + (k % 3 - 1) * 12
                hover(reader, cx, cy)
                B.later(60, function() {
                  click(reader, cx, cy)
                  B.later(700, nx) // let any accidental show settle & hide so next accidental show is counted
                })
              })
            })(i)
          }
          B.series(steps, n)
        },
        // Phase 2: Deliberately pause at top edge and click bookmark -> 1 click input
        function(n) {
          phase = "reach"
          hover(reader, Math.round(reader.width / 2), 10)
          B.later(320, function() {
            var btn = find(reader, function(i) { return i.objectName === "hudBookmarkBtn" && i.visible })
            if (btn) {
              var before = reader.reader.chapters[reader.reader.index].bookmarked
              edgeInputs = 1
              click(btn)
              B.until(function() { return reader.reader.chapters[reader.reader.index].bookmarked !== before }, 3000, function(at) {
                edgeReachOk = at !== null
                // toggle back & move to center
                click(btn)
                hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
                B.later(700, n)
              })
            } else n()
          })
        },
        // Phase 3: Open webtoon strip, scroll with wheel + small mouse drift in middle + drag scroll
        function(n) {
          phase = "init"
          var target = B.ids.webtoon
          root.openOn({ mangaId: target.manga, chapterId: target.chapter }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip }, 15000, function() {
            reader.setHudMode(mode)
            reader.setHudIdleMs(600)
            wasShown = reader.hudShown
            phase = "webtoon"
            var steps = []
            for (var i = 0; i < 6; i++) {
              (function(k) {
                steps.push(function(nx) {
                  var cx = Math.round(reader.width * 0.5) + (k % 2 === 0 ? -15 : 15)
                  var cy = Math.round(reader.height * 0.5) + (k % 2 === 0 ? -10 : 10)
                  hover(reader, cx, cy)
                  wheel(reader, -240, cx, cy, 0)
                  B.later(700, nx)
                })
              })(i)
            }
            // Also 2 drag scrolls in the center
            steps.push(function(nx) {
              drag(reader, Math.round(reader.width * 0.5), Math.round(reader.height * 0.65), Math.round(reader.width * 0.5), Math.round(reader.height * 0.35))
              B.later(700, nx)
            })
            B.series(steps, n)
          })
        }
      ], function() {
        reader.hudShownChanged.disconnect(conn)
        out.triggerModes[mode] = {
          pagedAccidentalShows: pagedShows,
          webtoonAccidentalShows: webtoonShows,
          totalAccidentalShows: pagedShows + webtoonShows,
          controlReachOk: edgeReachOk,
          controlReachClickInputs: edgeInputs
        }
        doneCb()
      })
    }

    function runIdleTest(ms, doneCb) {
      // Measure actual hide latency after leaving top bar, and whether a deliberate user reaching
      // from top edge to bottom scrubber (traveling across center in 450 ms) loses the HUD mid-travel.
      reader.setHudMode("edges")
      reader.setHudIdleMs(ms)
      hover(reader, Math.round(reader.width / 2), 10)
      B.later(320, function() {
        var t0 = B.now()
        // Move pointer to center (leaving the top bar)
        hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
        B.later(450, function() {
          var stillShownDuringCross = reader.hudShown
          B.until(function() { return !reader.hudShown }, ms + 2000, function(at) {
            out.idleTimes[String(ms)] = {
              configuredMs: ms,
              actualHideMs: at === null ? -1 : Math.round(at - t0),
              stayedOpenDuring450msCross: stillShownDuringCross
            }
            B.later(150, doneCb)
          })
        })
      })
    }

    B.settle(function() {
      B.series([
        function(n) { runModeTest("anywhere", n) },
        function(n) { runModeTest("edges", n) },
        function(n) { runIdleTest(1500, n) },
        function(n) { runIdleTest(2500, n) },
        function(n) { runIdleTest(3500, n) }
      ], function() {
        B.result("hudExp", out)
        B.later(200, done)
      })
    })
  }]]
