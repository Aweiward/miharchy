  // ui-tap-rule-exp: compares HUD tap-passthrough candidates:
  //   a: "passthrough" (immediate edge show, empty bar passthrough, controls always active)
  //   b: "dwell" (show on key/right-click/250ms edge pause, empty bar passthrough, controls active when shown)
  //   b-aim: "dwell-aim" (same as dwell, plus controls stay unarmed until pointer moves >= 4px after dwell reveal)
  //   c: "stop-on-control" (immediate edge show, empty bar passthrough, controls arm after 250ms stop on control)
  // Measures: stolen taps, wrong-direction turns, accidental HUD shows (during paged turns + quick edge taps),
  // inputs to reach each HUD control, first-try edge-then-aim click, and first-try blind-park click.
  return [[0, function() {
    B.hook()
    var rules = ["passthrough", "dwell", "dwell-aim", "stop-on-control"]
    var out = { surface: 0, viewport: "", rules: {} }

    function setTap(layout) {
      var st = root.settingsState
      root.settingsState = Object.assign({}, st, {
        values: Object.assign({}, st.values, {
          tapZonesPaged: layout,
          tapInvertPaged: "none",
          tapZonesWebtoon: layout,
          tapInvertWebtoon: "none"
        })
      })
    }

    function openPagedAt(pageIdx, cb) {
      var target = B.ids.next
      function ready() {
        if (!reader.open || !reader.reader || reader.reader.state !== "ok" || reader.reader.chapters[reader.reader.index].id !== target.chapters[1]) {
          root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, reset)
        } else reset()
      }
      function reset() {
        reader.panelOpen = false
        reader.chaptersOpen = false
        if (reader.editing) key("Esc")
        while (reader.reader.mode !== "paged-rtl") reader.run("reader.mode")
        reader.jump(pageIdx)
        B.until(function() { return reader.reader && reader.reader.page === pageIdx && B.pageShown(pageIdx) }, 5000, function() {
          hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
          B.later(80, cb)
        })
      }
      ready()
    }

    function runRule(rule, doneRule) {
      var r = {
        rule: rule,
        totalEdgeTaps: 0,
        correctTaps: 0,
        stolenTaps: 0,
        hudControlHits: 0,
        wrongDirection: 0,
        accidentalShowsReading: 0,
        accidentalShowsEdgeTap: 0,
        controls: {},
        firstTryEdgeThenAim: false,
        firstTryBlindPark: false,
        firstTryAfterKey: false,
        failedCases: []
      }
      var phase = "init"
      var wasShown = reader.hudShown
      var onShown = function() {
        var now = reader.hudShown
        if (now && !wasShown) {
          if (phase === "reading") r.accidentalShowsReading++
          else if (phase === "edgeTap") r.accidentalShowsEdgeTap++
        }
        wasShown = now
      }
      reader.hudShownChanged.connect(onShown)

      function expectedDelta(layout, x, y, w, h) {
        var name = layout === "default" ? "rightLeft" : layout
        var maps = {
          l: [[0, 0.33, 0.33, 0.66, "prev"], [0, 0, 1, 0.33, "prev"], [0.66, 0.33, 1, 0.66, "next"], [0, 0.66, 1, 1, "next"]],
          rightLeft: [[0, 0, 0.33, 1, "left"], [0.66, 0, 1, 1, "right"]]
        }
        var fx = x / w, fy = y / h, zones = maps[name] || []
        for (var i = 0; i < zones.length; i++) {
          var z = zones[i]
          if (fx >= z[0] && fx < z[2] && fy >= z[1] && fy < z[3]) {
            return z[4] === "next" || z[4] === "left" ? 1 : -1
          }
        }
        return 0
      }

      function edgeTapCase(layout, kind, band, third, yPos, xFrac, next) {
        openPagedAt(5, function() {
          reader.setHudRule(rule)
          reader.setHudDwellMs(250)
          reader.setHudArmMs(250)
          setTap(layout)
          wasShown = reader.hudShown
          phase = kind === "move_then_click" || kind === "click_before_hud" ? "edgeTap" : "edgeRest"
          var x = Math.round(reader.width * xFrac), y = yPos
          var exp = expectedDelta(layout, x, y, reader.width, reader.height)
          var beforeChap = reader.reader.index
          var beforeBook = reader.reader.chapters[beforeChap].bookmarked

          function doClick() {
            click(reader, x, y)
            B.later(160, function() {
              r.totalEdgeTaps++
              var stillOpen = reader.open
              var afterPage = stillOpen && reader.reader ? reader.reader.page : -1
              var afterChap = stillOpen && reader.reader ? reader.reader.index : -1
              var afterBook = stillOpen && reader.reader && reader.reader.chapters[afterChap] ? reader.reader.chapters[afterChap].bookmarked : beforeBook
              var hudCtrl = !stillOpen || reader.panelOpen || reader.chaptersOpen || reader.editing || afterChap !== beforeChap || afterBook !== beforeBook || (stillOpen && Math.abs(afterPage - 5) > 1)
              var act = stillOpen && afterChap === beforeChap ? afterPage - 5 : 0
              if (hudCtrl) {
                r.stolenTaps++
                r.hudControlHits++
                r.failedCases.push(layout + "/" + kind + "/" + band + "/" + third + ":hudCtrl(p=" + (afterPage + 1) + ",ch=" + reader.chaptersOpen + ",set=" + reader.panelOpen + ")")
              } else if (act === exp) {
                r.correctTaps++
              } else if (act === 0 && exp !== 0) {
                r.stolenTaps++
                r.failedCases.push(layout + "/" + kind + "/" + band + "/" + third + ":stolen")
              } else {
                r.wrongDirection++
                r.failedCases.push(layout + "/" + kind + "/" + band + "/" + third + ":wrong(" + act + "vs" + exp + ")")
              }
              if (stillOpen && afterBook !== beforeBook) reader.run("reader.bookmark")
              phase = "init"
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
      }

      var h = reader.height, topY = 14, botY = h - 14
      var thirds = [["left", 0.16], ["middle", 0.50], ["right", 0.84]]
      var steps = []

      // 1. All 17 paged edge tap cases (12 move_then_click + 3 resting_in_band + 2 click_before_hud)
      ;["default", "l"].forEach(function(lay) {
        ;[["top", topY], ["bottom", botY]].forEach(function(b) {
          thirds.forEach(function(th) {
            steps.push(function(n) { edgeTapCase(lay, "move_then_click", b[0], th[0], b[1], th[1], n) })
          })
        })
      })
      steps.push(function(n) { edgeTapCase("default", "resting_in_band", "top", "left", topY, 0.16, n) })
      steps.push(function(n) { edgeTapCase("default", "resting_in_band", "bottom", "right", botY, 0.84, n) })
      steps.push(function(n) { edgeTapCase("l", "resting_in_band", "bottom", "middle", botY, 0.50, n) })
      steps.push(function(n) { edgeTapCase("default", "click_before_hud", "top", "left", topY, 0.16, n) })
      steps.push(function(n) { edgeTapCase("l", "click_before_hud", "bottom", "middle", botY, 0.50, n) })

      // 2. Center reading accidental shows (6 clicks in left third center)
      steps.push(function(n) {
        openPagedAt(2, function() {
          reader.setHudRule(rule)
          setTap("default")
          wasShown = reader.hudShown
          phase = "reading"
          var sub = []
          for (var i = 0; i < 6; i++) {
            (function(k) {
              sub.push(function(nx) {
                var cx = Math.round(reader.width * 0.15) + (k % 2) * 12
                var cy = Math.round(reader.height * 0.5) + (k % 3 - 1) * 10
                hover(reader, cx, cy)
                B.later(40, function() { click(reader, cx, cy); B.later(80, nx) })
              })
            })(i)
          }
          B.series(sub, function() { phase = "init"; n() })
        })
      })

      // 3. First-try HUD button clicks:
      // 3a. Edge-then-aim (move to top edge center -> wait for bar -> move directly to Settings -> click after 80ms)
      steps.push(function(n) {
        openPagedAt(5, function() {
          reader.setHudRule(rule)
          reader.setHudDwellMs(250)
          reader.setHudArmMs(250)
          hover(reader, Math.round(reader.width / 2), 10)
          B.later(300, function() {
            var btn = find(reader, function(i) { return i.objectName === "hudSettingsBtn" && i.visible })
            if (!btn) { r.controls.settings = { ok: false, inputs: null }; return n() }
            var p = btn.mapToItem(reader, Math.round(btn.width / 2), Math.round(btn.height / 2))
            hover(reader, p.x, p.y)
            B.later(80, function() {
              click(btn)
              B.later(120, function() {
                r.firstTryEdgeThenAim = reader.panelOpen === true
                r.controls.settings = { ok: reader.panelOpen === true, inputs: reader.panelOpen ? 1 : null }
                if (reader.panelOpen) key("Esc")
                B.later(80, n)
              })
            })
          })
        })
      })

      // 3b. First-try Chapters, Bookmark, Next Chapter, Scrubber (via edge reveal -> move to control -> click)
      steps.push(function(n) {
        openPagedAt(5, function() {
          reader.setHudRule(rule)
          hover(reader, Math.round(reader.width / 2), 10)
          B.later(300, function() {
            var btn = find(reader, function(i) { return i.objectName === "hudChaptersBtn" && i.visible })
            if (!btn) { r.controls.chapters = { ok: false, inputs: null }; return n() }
            var p = btn.mapToItem(reader, Math.round(btn.width / 2), Math.round(btn.height / 2))
            hover(reader, p.x, p.y)
            B.later(80, function() {
              click(btn)
              B.later(120, function() {
                r.controls.chapters = { ok: reader.chaptersOpen === true, inputs: reader.chaptersOpen ? 1 : null }
                if (reader.chaptersOpen) key("Esc")
                B.later(80, n)
              })
            })
          })
        })
      })

      steps.push(function(n) {
        openPagedAt(5, function() {
          reader.setHudRule(rule)
          hover(reader, Math.round(reader.width / 2), reader.height - 10)
          B.later(300, function() {
            var sc = find(reader, function(i) { return i.objectName === "hudScrubber" && i.visible })
            if (!sc) { r.controls.scrubber = { ok: false, inputs: null }; return n() }
            var p = sc.mapToItem(reader, Math.round(sc.width * 0.7), Math.round(sc.height / 2))
            hover(reader, p.x, p.y)
            B.later(80, function() {
              click(sc, Math.round(sc.width * 0.7), Math.round(sc.height / 2))
              B.later(150, function() {
                var ok = reader.reader && reader.reader.page >= 12 && reader.reader.page <= 15
                r.controls.scrubber = { ok: ok, inputs: ok ? 1 : null, landed: reader.reader ? reader.reader.page + 1 : -1 }
                n()
              })
            })
          })
        })
      })

      // 3c. Blind-park click (park directly over Settings coordinates while HUD hidden, wait 300ms for HUD, click without moving)
      steps.push(function(n) {
        openPagedAt(5, function() {
          reader.setHudRule(rule)
          // First locate Settings button center via explicit i reveal, then hide and test blind park
          key("i")
          B.later(80, function() {
            var btn = find(reader, function(i) { return i.objectName === "hudSettingsBtn" && i.visible })
            var pt = btn ? btn.mapToItem(reader, Math.round(btn.width / 2), Math.round(btn.height / 2)) : { x: reader.width - 40, y: 20 }
            key("i")
            B.later(80, function() {
              hover(reader, pt.x, pt.y)
              B.later(300, function() {
                click(reader, pt.x, pt.y)
                B.later(120, function() {
                  r.firstTryBlindPark = reader.panelOpen === true
                  if (reader.panelOpen) key("Esc")
                  B.later(80, n)
                })
              })
            })
          })
        })
      })

      // 3d. Key reveal (i) -> immediate click on Settings without moving
      steps.push(function(n) {
        openPagedAt(5, function() {
          reader.setHudRule(rule)
          key("i")
          B.later(80, function() {
            var btn = find(reader, function(i) { return i.objectName === "hudSettingsBtn" && i.visible })
            if (!btn) { r.firstTryAfterKey = false; return n() }
            click(btn)
            B.later(120, function() {
              r.firstTryAfterKey = reader.panelOpen === true
              if (reader.panelOpen) key("Esc")
              B.later(80, n)
            })
          })
        })
      })

      B.series(steps, function() {
        reader.hudShownChanged.disconnect(onShown)
        out.rules[rule] = r
        doneRule()
      })
    }

    B.settle(function() {
      var target = B.ids.next
      root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
      B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && B.pageShown(0) }, 15000, function() {
        out.surface = B.surface() ? 1 : 0
        out.viewport = reader.width + "x" + reader.height
        var seq = rules.map(function(rule) { return function(n) { runRule(rule, n) } })
        B.series(seq, function() {
          B.result("tapRuleExp", out)
          B.later(200, done)
        })
      })
    })
  }]]
