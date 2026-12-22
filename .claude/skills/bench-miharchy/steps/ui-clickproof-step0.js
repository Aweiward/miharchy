  // ui-clickproof-step0: closes Grok's proof holes on clean 8600ef0 (and re-runs after fixes).
  // Tests every HUD control's own rectangle in hidden, shown_unarmed (>250ms dwell), and shown_armed;
  // all 6 layouts x all 4 inversions in shown_unarmed; webtoon L/M/R thirds x top/bottom in shown_unarmed;
  // and 1, 2, 3, 4, 5 px pointer drift after dwell. Uses an independent Mihon v0.21.3 oracle.
  return [[0, function() {
    B.hook()
    var res = {
      surface: 0,
      viewport: "",
      byState: {
        hidden: { total: 0, correct: 0, stolen: 0, wrongDirection: 0, controlPressed: 0 },
        shown_unarmed: { total: 0, correct: 0, stolen: 0, wrongDirection: 0, controlPressed: 0 },
        shown_armed: { total: 0, correct: 0, stolen: 0, wrongDirection: 0, controlPressed: 0 }
      },
      controlRects: [],
      drift: [],
      failures: [],
      allCounts: { pagedUnarmed: 0, pagedArmed: 0, pagedHidden: 0, webtoonUnarmed: 0, webtoonArmed: 0 }
    }

    // Independent Mihon v0.21.3 navigation oracle (does NOT call Reader.js).
    function mihonOracle(readingMode, layout, invert, x, y, w, h) {
      var isStrip = readingMode === "webtoon" || readingMode === "continuous-vertical"
      var nav = layout === "default"
        ? ((readingMode === "paged-rtl" || readingMode === "paged-ltr") ? "rightLeft" : "l")
        : layout
      var rects = {
        l: [[0, 0.33, 0.33, 0.66, "prev"], [0, 0, 1, 0.33, "prev"], [0.66, 0.33, 1, 0.66, "next"], [0, 0.66, 1, 1, "next"]],
        kindle: [[0.33, 0.33, 1, 1, "next"], [0, 0.33, 0.33, 1, "prev"]],
        edge: [[0, 0, 0.33, 1, "next"], [0.33, 0.66, 0.66, 1, "prev"], [0.66, 0, 1, 1, "next"]],
        rightLeft: [[0, 0, 0.33, 1, "left"], [0.66, 0, 1, 1, "right"]],
        disabled: []
      }[nav] || []
      var fx = x / w, fy = y / h
      var flipX = invert === "horizontal" || invert === "both"
      var flipY = invert === "vertical" || invert === "both"
      var region = "menu"
      for (var i = 0; i < rects.length; i++) {
        var r = rects[i]
        var left = flipX ? 1 - r[2] : r[0], right = flipX ? 1 - r[0] : r[2]
        var top = flipY ? 1 - r[3] : r[1], bottom = flipY ? 1 - r[1] : r[3]
        if (fx >= left && fx < right && fy >= top && fy < bottom) { region = r[4]; break }
      }
      if (region === "menu") return 0
      if (isStrip) return (region === "next" || region === "right") ? 1 : -1
      if (region === "next") return 1
      if (region === "prev") return -1
      if (region === "left") return readingMode === "paged-rtl" ? 1 : -1
      if (region === "right") return readingMode === "paged-rtl" ? -1 : 1
      return 0
    }

    function setTap(pLay, pInv, wLay, wInv) {
      var st = root.settingsState
      root.settingsState = Object.assign({}, st, {
        values: Object.assign({}, st.values, {
          tapZonesPaged: pLay,
          tapInvertPaged: pInv || "none",
          tapZonesWebtoon: wLay || pLay,
          tapInvertWebtoon: wInv || pInv || "none"
        })
      })
    }

    function record(stateKey, ok, verdict, detail) {
      var b = res.byState[stateKey]
      b.total++
      if (ok) b.correct++
      else {
        if (verdict === "stolen") b.stolen++
        else if (verdict === "wrong_direction") b.wrongDirection++
        else if (verdict === "control_pressed") { b.stolen++; b.controlPressed++ }
        else if (verdict === "control_missed") b.stolen++
        res.failures.push(detail)
      }
      if (stateKey === "shown_armed" && ok) b.controlPressed++
    }

    function openPagedAt(pageIdx, mode, cb) {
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
        if (contextMenu.open) key("Esc")
        var wantMode = mode || "paged-rtl"
        var guard = 0
        while (reader.reader.mode !== wantMode && guard++ < 8) reader.run("reader.mode")
        if (reader.zoom !== 1) reader.run("reader.zoomReset")
        if (reader.pageFit !== "screen") {
          var st = root.settingsState
          root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { pageFit: "screen" }) })
        }
        reader.jump(pageIdx)
        B.until(function() { return reader.reader && reader.reader.page === pageIdx && B.pageShown(pageIdx) }, 5000, function() {
          hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
          B.later(40, cb)
        })
      }
      ready()
    }

    var controlDefs = [
      { id: "hudBackBtn", frac: 0.5 },
      { id: "hudChaptersBtn", frac: 0.5 },
      { id: "hudBookmarkBtn", frac: 0.5 },
      { id: "hudSettingsBtn", frac: 0.5 },
      { id: "hudPrevChapterBtn", frac: 0.5 },
      { id: "hudScrubber", name: "hudScrubber_left", frac: 0.15 },
      { id: "hudScrubber", name: "hudScrubber_mid", frac: 0.50 },
      { id: "hudScrubber", name: "hudScrubber_right", frac: 0.85 },
      { id: "hudNextChapterBtn", frac: 0.5 },
      { id: "hudModeBtn", frac: 0.5 },
      { id: "hudFitBtn", frac: 0.5 },
      { id: "hudZoomInBtn", frac: 0.5 },
      { id: "hudZoomResetBtn", frac: 0.5 },
      { id: "hudZoomOutBtn", frac: 0.5 }
    ]
    var ctrlMap = {}

    function discoverControls(cb) {
      openPagedAt(5, "paged-rtl", function() {
        key("i")
        B.later(80, function() {
          controlDefs.forEach(function(def) {
            var item = find(reader, function(i) { return i.objectName === def.id && i.visible && i.width > 0 && i.height > 0 })
            if (item) {
              var p = item.mapToItem(reader, Math.round(item.width * def.frac), Math.round(item.height / 2))
              var keyName = def.name || def.id
              var entry = { name: keyName, id: def.id, x: Math.round(p.x), y: Math.round(p.y), w: Math.round(item.width), h: Math.round(item.height) }
              ctrlMap[keyName] = entry
              res.controlRects.push(entry)
            }
          })
          key("i")
          B.later(60, cb)
        })
      })
    }

    function runPagedClick(ctrl, layout, invert, stateKey, next) {
      var startPage = 5
      openPagedAt(startPage, "paged-rtl", function() {
        // For hudZoomOutBtn / hudZoomResetBtn armed test, start zoomed at 1.5x so clicking produces an observable zoom change
        if (stateKey === "shown_armed" && (ctrl.id === "hudZoomOutBtn" || ctrl.id === "hudZoomResetBtn")) {
          reader.run("reader.zoomIn")
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
        }
        setTap(layout, invert)
        var beforeChap = reader.reader.index
        var beforeMode = reader.reader.mode
        var beforeFit = reader.pageFit
        var beforeZoom = reader.zoom
        var beforeBook = reader.reader.chapters[beforeChap].bookmarked
        var expDelta = mihonOracle("paged-rtl", layout, invert, ctrl.x, ctrl.y, reader.width, reader.height)

        function fire() {
          var hudBefore = !!reader.hudShown
          var armedBefore = !!reader.hudArmed
          click(reader, ctrl.x, ctrl.y)
          B.later(150, function() {
            var stillOpen = reader.open
            var afterPage = stillOpen && reader.reader ? reader.reader.page : -1
            var afterChap = stillOpen && reader.reader ? reader.reader.index : -1
            var afterMode = stillOpen && reader.reader ? reader.reader.mode : ""
            var afterFit = reader.pageFit
            var afterZoom = reader.zoom
            var afterBook = stillOpen && reader.reader && reader.reader.chapters[afterChap] ? reader.reader.chapters[afterChap].bookmarked : beforeBook
            var ctrlFired = !stillOpen || reader.panelOpen || reader.chaptersOpen || reader.editing || afterChap !== beforeChap || afterMode !== beforeMode || afterFit !== beforeFit || afterZoom !== beforeZoom || afterBook !== beforeBook || (stillOpen && Math.abs(afterPage - startPage) > 1)
            var actDelta = stillOpen && afterChap === beforeChap ? afterPage - startPage : 0

            if (stateKey === "shown_armed") {
              res.allCounts.pagedArmed++
              var expectedHit = false
              if (ctrl.id === "hudBackBtn") expectedHit = !stillOpen
              else if (ctrl.id === "hudChaptersBtn") expectedHit = reader.chaptersOpen
              else if (ctrl.id === "hudBookmarkBtn") expectedHit = afterBook !== beforeBook
              else if (ctrl.id === "hudSettingsBtn") expectedHit = reader.panelOpen
              else if (ctrl.id === "hudPrevChapterBtn") expectedHit = afterChap === beforeChap - 1
              else if (ctrl.id === "hudNextChapterBtn") expectedHit = afterChap === beforeChap + 1
              else if (ctrl.id === "hudScrubber") expectedHit = stillOpen && afterPage !== startPage
              else if (ctrl.id === "hudModeBtn") expectedHit = afterMode !== beforeMode
              else if (ctrl.id === "hudFitBtn") expectedHit = afterFit !== beforeFit
              else if (ctrl.id === "hudZoomInBtn") expectedHit = afterZoom > beforeZoom
              else if (ctrl.id === "hudZoomOutBtn") expectedHit = afterZoom < beforeZoom
              else if (ctrl.id === "hudZoomResetBtn") expectedHit = afterZoom === 1 && beforeZoom !== 1
              var ok = hudBefore && armedBefore && expectedHit
              record("shown_armed", ok, ok ? "ok" : "control_missed", {
                phase: "paged_armed", ctrl: ctrl.name, layout: layout, invert: invert,
                hudBefore: hudBefore, armedBefore: armedBefore, expectedHit: expectedHit,
                afterPage: afterPage, afterChap: afterChap, afterZoom: afterZoom, afterFit: afterFit, afterMode: afterMode
              })
            } else {
              if (stateKey === "shown_unarmed") res.allCounts.pagedUnarmed++
              else res.allCounts.pagedHidden++
              var stateOk = stateKey === "shown_unarmed" ? (hudBefore === true && armedBefore === false) : (hudBefore === false)
              if (ctrlFired) {
                record(stateKey, false, "control_pressed", { phase: "paged_" + stateKey, ctrl: ctrl.name, layout: layout, invert: invert, hudBefore: hudBefore, armedBefore: armedBefore, actDelta: actDelta, expDelta: expDelta })
              } else if (!stateOk) {
                record(stateKey, false, "stolen", { phase: "paged_" + stateKey, why: "bad_hud_state", ctrl: ctrl.name, hudBefore: hudBefore, armedBefore: armedBefore })
              } else if (actDelta === expDelta) {
                record(stateKey, true, "ok", null)
              } else if (actDelta === 0 && expDelta !== 0) {
                record(stateKey, false, "stolen", { phase: "paged_" + stateKey, ctrl: ctrl.name, layout: layout, invert: invert, expDelta: expDelta, actDelta: actDelta })
              } else {
                record(stateKey, false, "wrong_direction", { phase: "paged_" + stateKey, ctrl: ctrl.name, layout: layout, invert: invert, expDelta: expDelta, actDelta: actDelta })
              }
            }
            if (stillOpen && afterBook !== beforeBook) {
              reader.run("reader.bookmark")
              B.until(function() { return reader.reader && reader.reader.chapters[afterChap].bookmarked === beforeBook }, 3000, function() {
                if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
                next()
              })
              return
            }
            if (ctrl.id === "hudPrevChapterBtn" || ctrl.id === "hudNextChapterBtn") {
              B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" }, 5000, next)
              return
            }
            next()
          })
        }

        if (stateKey === "hidden") {
          fire()
        } else if (stateKey === "shown_unarmed") {
          hover(reader, ctrl.x, ctrl.y)
          B.later(310, fire)
        } else {
          // shown_armed via edge reveal + move onto control
          var edgeX = ctrl.x > reader.width / 2 ? Math.round(reader.width * 0.4) : Math.round(reader.width * 0.6)
          hover(reader, edgeX, ctrl.y)
          B.later(310, function() {
            hover(reader, ctrl.x, ctrl.y)
            B.later(50, fire)
          })
        }
      })
    }

    function runDriftCase(ctrl, px, next) {
      openPagedAt(5, "paged-rtl", function() {
        setTap("l", "none")
        var beforeChap = reader.reader.index
        var expDelta = mihonOracle("paged-rtl", "l", "none", ctrl.x + px, ctrl.y, reader.width, reader.height)
        hover(reader, ctrl.x, ctrl.y)
        B.later(310, function() {
          var hudAtDwell = !!reader.hudShown
          var armedAtDwell = !!reader.hudArmed
          hover(reader, ctrl.x + px, ctrl.y)
          B.later(50, function() {
            var armedAfterDrift = !!reader.hudArmed
            var hudBefore = !!reader.hudShown
            click(reader, ctrl.x + px, ctrl.y)
            B.later(150, function() {
              var afterPage = reader.open && reader.reader ? reader.reader.page : -1
              var ctrlPressed = !reader.open || reader.chaptersOpen || reader.panelOpen || Math.abs(afterPage - 5) > 1
              var actDelta = reader.open && reader.reader && reader.reader.index === beforeChap ? afterPage - 5 : 0
              // The raw record (collect.py: clicks.jsonl). An unarmed control leaves the click to the tap zone.
              B.result("click", {
                tag: "drift:" + px + "px/" + ctrl.name, state: armedAtDwell ? "shown_armed" : "shown_unarmed", mode: "paged-rtl", layout: "l", inversion: "none",
                point: [ctrl.x + px, ctrl.y], target: ctrl.name, controlHit: ctrl.id, controlSize: [ctrl.w, ctrl.h], hudBefore: hudBefore, armedBefore: armedAfterDrift,
                expected: { delta: expDelta }, observed: { delta: actDelta, controlPressed: ctrlPressed }, ok: hudBefore && !armedAfterDrift && !ctrlPressed && actDelta === expDelta
              })
              res.drift.push({
                ctrl: ctrl.name,
                driftPx: px,
                hudAtDwell: hudAtDwell,
                armedAtDwell: armedAtDwell,
                armedAfterDrift: armedAfterDrift,
                ctrlPressed: ctrlPressed,
                actDelta: actDelta,
                expDelta: expDelta
              })
              next()
            })
          })
        })
      })
    }

    function runWebtoonUnarmed(layout, invert, band, third, yPos, xFrac, next) {
      var target = B.ids.webtoon
      setTap("default", "none", layout, invert)
      function ensureWebtoon(cb) {
        if (!reader.open || !reader.reader || reader.reader.state !== "ok" || !reader.inStrip) {
          root.openOn({ mangaId: target.manga, chapterId: target.chapter }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip }, 15000, function() {
            var st = B.strip()
            var lastH = 0, stableAt = 0
            B.until(function() {
              if (!st || st.contentHeight <= st.height * 2) return false
              if (Math.abs(st.contentHeight - lastH) > 2) { lastH = st.contentHeight; stableAt = B.now(); return false }
              return B.now() - stableAt >= 250
            }, 10000, cb)
          })
        } else cb()
      }
      ensureWebtoon(function() {
        var st = B.strip()
        st.contentY = Math.min(1400, Math.max(600, Math.round((st.contentHeight - st.height) / 2)))
        hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
        if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
        B.later(60, function() {
          var y0 = st.contentY
          var page0 = reader.reader.page
          var x = Math.round(reader.width * xFrac), y = yPos
          var expDir = mihonOracle("webtoon", layout, invert, x, y, reader.width, reader.height)
          hover(reader, x, y)
          B.later(310, function() {
            var hudBefore = !!reader.hudShown
            var armedBefore = !!reader.hudArmed
            click(reader, x, y)
            B.later(250, function() {
              res.allCounts.webtoonUnarmed++
              var dy = Math.round(st.contentY - y0)
              var page1 = reader.reader ? reader.reader.page : page0
              var ctrlFired = !reader.open || reader.panelOpen || reader.chaptersOpen || reader.editing || Math.abs(page1 - page0) > 1
              var actDir = dy > 20 ? 1 : dy < -20 ? -1 : 0
              if (ctrlFired) {
                record("shown_unarmed", false, "control_pressed", { phase: "webtoon_unarmed", layout: layout, invert: invert, band: band, third: third, dy: dy, page0: page0, page1: page1 })
              } else if (!hudBefore || armedBefore) {
                record("shown_unarmed", false, "stolen", { phase: "webtoon_unarmed", why: "bad_hud_state", hudBefore: hudBefore, armedBefore: armedBefore })
              } else if (actDir === expDir) {
                record("shown_unarmed", true, "ok", null)
              } else if (actDir === 0 && expDir !== 0) {
                record("shown_unarmed", false, "stolen", { phase: "webtoon_unarmed", layout: layout, invert: invert, band: band, third: third, expDir: expDir, dy: dy })
              } else {
                record("shown_unarmed", false, "wrong_direction", { phase: "webtoon_unarmed", layout: layout, invert: invert, band: band, third: third, expDir: expDir, dy: dy })
              }
              next()
            })
          })
        })
      })
    }

    B.settle(function() {
      discoverControls(function() {
        res.surface = B.surface() ? 1 : 0
        res.viewport = reader.width + "x" + reader.height
        var steps = []

        // Part 1: Every HUD control's own rect in hidden, shown_unarmed, shown_armed (paged RTL default)
        res.controlRects.forEach(function(ctrl) {
          steps.push(function(n) { runPagedClick(ctrl, "default", "none", "hidden", n) })
          steps.push(function(n) { runPagedClick(ctrl, "default", "none", "shown_unarmed", n) })
          steps.push(function(n) { runPagedClick(ctrl, "default", "none", "shown_armed", n) })
        })

        // Part 2: All 6 layouts x all 4 inversions in shown_unarmed on hudChaptersBtn (top-right) and hudScrubber_mid (bottom-mid)
        var layouts = ["default", "l", "kindle", "edge", "rightLeft", "disabled"]
        var invs = ["none", "horizontal", "vertical", "both"]
        var topRightCtrl = ctrlMap["hudChaptersBtn"]
        var botMidCtrl = ctrlMap["hudScrubber_mid"]
        layouts.forEach(function(lay) {
          invs.forEach(function(inv) {
            if (topRightCtrl) steps.push(function(n) { runPagedClick(topRightCtrl, lay, inv, "shown_unarmed", n) })
            if (botMidCtrl) steps.push(function(n) { runPagedClick(botMidCtrl, lay, inv, "shown_unarmed", n) })
          })
        })

        // Part 3: Pointer drift after dwell (1, 2, 3, 4, 5 px) on hudChaptersBtn and hudScrubber_mid
        ;[1, 2, 3, 4, 5].forEach(function(px) {
          if (topRightCtrl) steps.push(function(n) { runDriftCase(topRightCtrl, px, n) })
          if (botMidCtrl) steps.push(function(n) { runDriftCase(botMidCtrl, px, n) })
        })

        // Part 4: Webtoon L/M/R thirds x top & bottom bands, all 6 layouts (none) + all 4 inversions on default & rightLeft
        var topY = 18, botY = reader.height - 18
        var thirds = [["left", 0.16], ["middle", 0.50], ["right", 0.84]]
        layouts.forEach(function(lay) {
          ;[["top", topY], ["bottom", botY]].forEach(function(b) {
            thirds.forEach(function(th) {
              steps.push(function(n) { runWebtoonUnarmed(lay, "none", b[0], th[0], b[1], th[1], n) })
            })
          })
        })
        ;["horizontal", "vertical", "both"].forEach(function(inv) {
          ;["l", "kindle", "edge", "rightLeft"].forEach(function(lay) {
            steps.push(function(n) { runWebtoonUnarmed(lay, inv, "top", "left", topY, 0.16, n) })
            steps.push(function(n) { runWebtoonUnarmed(lay, inv, "bottom", "right", botY, 0.84, n) })
          })
        })

        B.series(steps, function() {
          B.result("step0", res)
          B.later(200, done)
        })
      })
    })
  }]]
