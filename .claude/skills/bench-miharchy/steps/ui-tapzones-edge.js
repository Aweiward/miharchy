  // ui-tapzones-edge: tests edge-band taps (top & bottom 48 px) in left/middle/right thirds
  // across tap-zone layouts, pointer states (move-then-click, resting-in-band, click-before-HUD),
  // and webtoon strip, on both QML view and native PageSurface.
  // BENCH_MODE optional: comma-separated layouts (default: "default,l") or "all".
  return [[0, function() {
    B.hook()
    var modeEnv = Quickshell.env("BENCH_MODE") || "default,l"
    var layouts = modeEnv === "all" ? ["default", "l", "kindle", "edge", "rightLeft", "disabled"] : modeEnv.split(",")
    var res = {
      surface: 0,
      viewport: "",
      cases: [],
      summary: { total: 0, correct: 0, stolen: 0, wrongDirection: 0, hudControlHit: 0 }
    }

    function setTapSettings(pagedLayout, pagedInvert, webtoonLayout, webtoonInvert) {
      var st = root.settingsState
      root.settingsState = Object.assign({}, st, {
        values: Object.assign({}, st.values, {
          tapZonesPaged: pagedLayout,
          tapInvertPaged: pagedInvert || "none",
          tapZonesWebtoon: webtoonLayout || pagedLayout,
          tapInvertWebtoon: webtoonInvert || pagedInvert || "none"
        })
      })
    }

    function expectedPagedDelta(readingMode, layout, invert, x, y, w, h) {
      var vals = { tapZonesPaged: layout, tapInvertPaged: invert || "none" }
      // Use Reader.js's exact zone contract? Compute from Mihon's contract directly here so test is independent!
      var name = layout === "default" ? (readingMode === "paged-rtl" || readingMode === "paged-ltr" ? "rightLeft" : "l") : layout
      var layoutsMap = {
        l: [[0, 0.33, 0.33, 0.66, "prev"], [0, 0, 1, 0.33, "prev"], [0.66, 0.33, 1, 0.66, "next"], [0, 0.66, 1, 1, "next"]],
        kindle: [[0.33, 0.33, 1, 1, "next"], [0, 0.33, 0.33, 1, "prev"]],
        edge: [[0, 0, 0.33, 1, "next"], [0.33, 0.66, 0.66, 1, "prev"], [0.66, 0, 1, 1, "next"]],
        rightLeft: [[0, 0, 0.33, 1, "left"], [0.66, 0, 1, 1, "right"]],
        disabled: []
      }
      var fx = x / w, fy = y / h
      var flipX = invert === "horizontal" || invert === "both"
      var flipY = invert === "vertical" || invert === "both"
      var zones = layoutsMap[name] || []
      var hit = null
      for (var i = 0; i < zones.length; i++) {
        var z = zones[i]
        var left = flipX ? 1 - z[2] : z[0], right = flipX ? 1 - z[0] : z[2]
        var top = flipY ? 1 - z[3] : z[1], bottom = flipY ? 1 - z[1] : z[3]
        if (fx >= left && fx < right && fy >= top && fy < bottom) { hit = z[4]; break }
      }
      if (!hit) return 0
      if (hit === "next") return 1
      if (hit === "prev") return -1
      if (hit === "left") return readingMode === "paged-rtl" ? 1 : -1
      if (hit === "right") return readingMode === "paged-rtl" ? -1 : 1
      return 0
    }

    function openPagedAt(pageIdx, cb) {
      var target = B.ids.next
      function ready() {
        if (!reader.open || !reader.reader || reader.reader.state !== "ok" || reader.reader.chapters[reader.reader.index].id !== target.chapters[1]) {
          root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
            resetPage()
          })
        } else {
          resetPage()
        }
      }
      function resetPage() {
        reader.panelOpen = false
        reader.chaptersOpen = false
        if (reader.editing) key("Esc")
        if (contextMenu.open) key("Esc")
        if (reader.reader.mode !== "paged-rtl") {
          while (reader.reader.mode !== "paged-rtl") reader.run("reader.mode")
        }
        reader.jump(pageIdx)
        B.until(function() { return reader.reader && reader.reader.page === pageIdx && B.pageShown(pageIdx) }, 5000, function() {
          // Hide HUD and park pointer in center before each case
          hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
          B.later(80, cb)
        })
      }
      ready()
    }

    function record(entry) {
      res.cases.push(entry)
      res.summary.total++
      if (entry.verdict === "correct") res.summary.correct++
      else if (entry.verdict === "stolen") res.summary.stolen++
      else if (entry.verdict === "wrong_direction") res.summary.wrongDirection++
      else if (entry.verdict === "hud_control") { res.summary.stolen++; res.summary.hudControlHit++ }
    }

    function runPagedCase(layout, invert, bandName, thirdName, kind, yPos, xFrac, next) {
      var startPage = 5
      openPagedAt(startPage, function() {
        setTapSettings(layout, invert)
        var w = reader.width, h = reader.height
        var x = Math.round(w * xFrac), y = yPos
        var exp = expectedPagedDelta(reader.reader.mode, layout, invert, x, y, w, h)
        var beforeChap = reader.reader.index
        var beforeMode = reader.reader.mode
        var beforeBook = reader.reader.chapters[beforeChap].bookmarked

        function doClick() {
          var hudBefore = !!reader.hudShown
          click(reader, x, y)
          B.later(180, function() {
            var stillOpen = reader.open
            var afterPage = stillOpen && reader.reader ? reader.reader.page : -1
            var afterChap = stillOpen && reader.reader ? reader.reader.index : -1
            var afterMode = stillOpen && reader.reader ? reader.reader.mode : ""
            var afterBook = stillOpen && reader.reader && reader.reader.chapters[afterChap] ? reader.reader.chapters[afterChap].bookmarked : beforeBook
            var hudCtrl = !stillOpen || reader.panelOpen || reader.chaptersOpen || reader.editing || afterChap !== beforeChap || afterMode !== beforeMode || afterBook !== beforeBook || (stillOpen && Math.abs(afterPage - startPage) > 1)
            var actualDelta = stillOpen && afterChap === beforeChap ? afterPage - startPage : 0
            var outcome, verdict
            if (hudCtrl) {
              outcome = !stillOpen ? "hud:back(closed)" : reader.panelOpen ? "hud:settings" : reader.chaptersOpen ? "hud:chapters" : reader.editing ? "hud:goto" : afterChap !== beforeChap ? "hud:chapter(" + beforeChap + "->" + afterChap + ")" : afterMode !== beforeMode ? "hud:mode" : afterBook !== beforeBook ? "hud:bookmark" : "hud:scrubber(page " + (startPage + 1) + "->" + (afterPage + 1) + ")"
              verdict = "hud_control"
            } else if (actualDelta === exp) {
              outcome = exp === 0 ? "no_turn(middle/disabled)" : (exp > 0 ? "turned_next" : "turned_prev")
              verdict = "correct"
            } else if (actualDelta === 0 && exp !== 0) {
              outcome = "nothing(stolen)"
              verdict = "stolen"
            } else {
              outcome = "turned_wrong(" + actualDelta + " vs exp " + exp + ")"
              verdict = "wrong_direction"
            }
            record({
              surface: "paged",
              layout: layout,
              invert: invert,
              kind: kind,
              band: bandName,
              third: thirdName,
              x: x,
              y: y,
              hudBefore: hudBefore,
              expectedDelta: exp,
              actualDelta: actualDelta,
              outcome: outcome,
              verdict: verdict
            })
            // Restore if bookmark toggled or panel opened
            if (stillOpen && afterBook !== beforeBook) reader.run("reader.bookmark")
            next()
          })
        }

        if (kind === "move_then_click") {
          hover(reader, x, y)
          B.later(120, doClick)
        } else if (kind === "resting_in_band") {
          hover(reader, x, y)
          B.later(500, doClick)
        } else if (kind === "hud_shown_empty_bar") {
          // Explicit HUD open (i), then click in empty bar tap zone
          key("i")
          B.later(100, doClick)
        } else if (kind === "click_before_hud") {
          // Ensure HUD is hidden, click immediately without prior hover at (x, y)
          doClick()
        }
      })
    }

    function runWebtoonCase(layout, invert, bandName, yPos, kind, next) {
      var target = B.ids.webtoon
      setTapSettings("default", "none", layout, invert || "none")
      root.openOn({ mangaId: target.manga, chapterId: target.chapter }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip }, 15000, function() {
        var st = B.strip()
        // Wait for strip to have contentHeight > height * 2 and settle (no image decode shifting contentHeight)
        var lastH = 0, stableAt = 0
        B.until(function() {
          if (!st || st.contentHeight <= st.height * 2) return false
          if (Math.abs(st.contentHeight - lastH) > 2) { lastH = st.contentHeight; stableAt = B.now(); return false }
          return B.now() - stableAt >= 250
        }, 10000, function() {
          st.contentY = Math.min(1200, Math.max(400, Math.round((st.contentHeight - st.height) / 2)))
          hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
          B.later(200, function() {
            var y0 = st.contentY
            var ch0 = st.contentHeight
            var x = Math.round(reader.width * 0.5)
            var y = yPos
            var flipY = invert === "vertical" || invert === "both"
            var expDir = layout === "disabled" ? 0 : (bandName === "top" ? (flipY ? 1 : -1) : (flipY ? -1 : 1))
            function doClick() {
              var hudBefore = !!reader.hudShown
              var pageBefore = reader.reader ? reader.reader.page : 0
              click(reader, x, y)
              B.later(350, function() {
                var stillOpen = reader.open
                var y1 = stillOpen && st ? st.contentY : y0
                var ch1 = stillOpen && st ? st.contentHeight : ch0
                var dy = Math.round(y1 - y0)
                var pageAfter = stillOpen && reader.reader ? reader.reader.page : pageBefore
                var hudCtrl = !stillOpen || reader.panelOpen || reader.chaptersOpen || reader.editing
                // Only flag scrubber hit if HUD was visible before click and page jumped beyond 1 page
                // (a webtoon tap while HUD is hidden scrolls half-view; newly decoded pages can shift contentHeight).
                var scrubbed = !hudCtrl && hudBefore && Math.abs(pageAfter - pageBefore) > 1
                var actualDir = dy > 20 ? 1 : dy < -20 ? -1 : 0
                var outcome, verdict
                if (hudCtrl) {
                  outcome = !stillOpen ? "hud:back" : "hud:overlay"
                  verdict = "hud_control"
                } else if (scrubbed) {
                  outcome = "hud:scrubber(dy=" + dy + ",page=" + (pageBefore + 1) + "->" + (pageAfter + 1) + ")"
                  verdict = "hud_control"
                } else if (actualDir === expDir) {
                  outcome = expDir === 0 ? "no_scroll(disabled)" : (expDir > 0 ? "scrolled_down(" + dy + ")" : "scrolled_up(" + dy + ")")
                  verdict = "correct"
                } else if (actualDir === 0 && expDir !== 0) {
                  outcome = "nothing(stolen,dy=" + dy + ")"
                  verdict = "stolen"
                } else {
                  outcome = "scrolled_wrong(dy=" + dy + ")"
                  verdict = "wrong_direction"
                }
                record({
                  surface: "webtoon",
                  layout: layout,
                  invert: invert || "none",
                  kind: kind,
                  band: bandName,
                  third: "middle",
                  x: x,
                  y: y,
                  hudBefore: hudBefore,
                  expectedDelta: expDir,
                  actualDelta: actualDir,
                  outcome: outcome,
                  verdict: verdict
                })
                next()
              })
            }
            if (kind === "move_then_click") {
              hover(reader, x, y)
              B.later(120, doClick)
            } else if (kind === "resting_in_band") {
              hover(reader, x, y)
              B.later(500, doClick)
            } else {
              doClick()
            }
          })
        })
      })
    }

    function testSettingsOneClick(next) {
      openPagedAt(5, function() {
        setTapSettings("default", "none")
        key("s")
        B.later(150, function() {
          var picks = ["l", "kindle", "edge", "rightLeft", "disabled", "default"]
          var picked = {}
          var sub = picks.map(function(val) {
            return function(nx) {
              var chip = find(reader, function(i) { return i.objectName === "tapOpt_tapZonesPaged_" + val && i.visible })
              if (!chip) { picked[val] = { ok: false, inputs: null }; return nx() }
              click(chip)
              B.until(function() { return root.settingsState.values.tapZonesPaged === val }, 3000, function(at) {
                picked[val] = { ok: at !== null, inputs: at !== null ? 1 : null }
                nx()
              })
            }
          })
          B.series(sub, function() {
            res.settingsOneInput = picked
            key("Esc")
            B.later(100, next)
          })
        })
      })
    }

    B.settle(function() {
      var target = B.ids.next
      root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
        res.surface = B.surface() ? 1 : 0
        res.viewport = reader.width + "x" + reader.height
        var h = reader.height
        var topY = 14
        var botY = h - 14
        var thirds = [["left", 0.16], ["middle", 0.50], ["right", 0.84]]
        var steps = []

        // 1. Move into top/bottom band, then click (left, middle, right) for each requested layout
        layouts.forEach(function(lay) {
          [["top", topY], ["bottom", botY]].forEach(function(b) {
            thirds.forEach(function(th) {
              steps.push(function(n) { runPagedCase(lay, "none", b[0], th[0], "move_then_click", b[1], th[1], n) })
            })
          })
        })

        // 2. Resting in band, then click (default left/right + L top/bottom)
        steps.push(function(n) { runPagedCase("default", "none", "top", "left", "resting_in_band", topY, 0.16, n) })
        steps.push(function(n) { runPagedCase("default", "none", "bottom", "right", "resting_in_band", botY, 0.84, n) })
        steps.push(function(n) { runPagedCase("l", "none", "bottom", "middle", "resting_in_band", botY, 0.50, n) })

        // 3. Click in band before HUD has shown
        steps.push(function(n) { runPagedCase("default", "none", "top", "left", "click_before_hud", topY, 0.16, n) })
        steps.push(function(n) { runPagedCase("l", "none", "bottom", "middle", "click_before_hud", botY, 0.50, n) })

        // 3b. Click in empty bar space while HUD is explicitly shown (i)
        steps.push(function(n) { runPagedCase("default", "none", "top", "left", "hud_shown_empty_bar", topY, 0.16, n) })
        steps.push(function(n) { runPagedCase("l", "none", "top", "middle", "hud_shown_empty_bar", topY, 0.50, n) })

        // 3c. Inversions (horizontal, vertical, both) in all mode
        if (modeEnv === "all") {
          steps.push(function(n) { runPagedCase("default", "horizontal", "top", "left", "move_then_click", topY, 0.16, n) })
          steps.push(function(n) { runPagedCase("l", "vertical", "top", "middle", "move_then_click", topY, 0.50, n) })
          steps.push(function(n) { runPagedCase("l", "both", "bottom", "middle", "move_then_click", botY, 0.50, n) })
          steps.push(function(n) { runPagedCase("kindle", "both", "top", "left", "move_then_click", topY, 0.16, n) })
          steps.push(function(n) { runPagedCase("edge", "vertical", "top", "middle", "move_then_click", topY, 0.50, n) })
        }

        // 4. Webtoon taps in top and bottom bands (move_then_click, resting_in_band, click_before_hud, disabled, vertical invert)
        steps.push(function(n) { runWebtoonCase("default", "none", "top", topY, "move_then_click", n) })
        steps.push(function(n) { runWebtoonCase("default", "none", "bottom", botY, "move_then_click", n) })
        steps.push(function(n) { runWebtoonCase("default", "none", "bottom", botY, "click_before_hud", n) })
        if (modeEnv === "all") {
          steps.push(function(n) { runWebtoonCase("default", "none", "bottom", botY, "resting_in_band", n) })
          steps.push(function(n) { runWebtoonCase("default", "vertical", "top", topY, "move_then_click", n) })
          steps.push(function(n) { runWebtoonCase("disabled", "none", "bottom", botY, "move_then_click", n) })
          steps.push(testSettingsOneClick)
        }

        B.series(steps, function() {
          B.result("tapEdge", res)
          B.later(200, done)
        })
      })
    })
  }]]
