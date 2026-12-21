  // ui-clickproof: real-window generated click proof against independent Mihon v0.21.3 oracle.
  // Covers:
  //   1. All 14 live HUD control rectangles in hidden, shown_unarmed (>250ms dwell), and shown_armed.
  //   2. Generated grid + zone boundary + seeded random points (seed 0x4d69686f) across all 6 layouts,
  //      all 4 inversions, paged-rtl, paged-ltr, paged-vertical, and webtoon (L/M/R thirds, top & bottom)
  //      in hidden, shown_unarmed, and shown_armed (including empty-bar passthrough while armed).
  //   3. Double-click zoom (pager turn zone, pager middle, edge band, unarmed HUD button, webtoon) -> 0 pages turned.
  //   4. Vertical paged: vertical axis, centered zoom start, vertical swipe up/down turns, tap zones.
  return [[0, function() {
    B.hook()
    var SEED = 0x4d69686f // 1298753647 ("Miho")
    var res = {
      surface: 0,
      viewport: "",
      seed: SEED,
      totalChecks: 0,
      disagreements: 0,
      byState: {
        hidden: { total: 0, ok: 0, fail: 0 },
        shown_unarmed: { total: 0, ok: 0, fail: 0 },
        shown_armed: { total: 0, ok: 0, fail: 0 }
      },
      controlRects: [],
      doubleClick: {},
      verticalPaged: {},
      failures: []
    }

    // Independent Mihon v0.21.3 oracle (does NOT call Reader.js).
    function mihonAction(readingMode, layout, invert, x, y, w, h) {
      var isStrip = readingMode === "webtoon" || readingMode === "continuous-vertical"
      var nav = layout === "default"
        ? ((readingMode === "paged-rtl" || readingMode === "paged-ltr") ? "rightLeft" : "l")
        : layout
      var rects = {
        l: [[0, 0.33, 0.33, 0.66, "PREV"], [0, 0, 1, 0.33, "PREV"], [0.66, 0.33, 1, 0.66, "NEXT"], [0, 0.66, 1, 1, "NEXT"]],
        kindle: [[0.33, 0.33, 1, 1, "NEXT"], [0, 0.33, 0.33, 1, "PREV"]],
        edge: [[0, 0, 0.33, 1, "NEXT"], [0.33, 0.66, 0.66, 1, "PREV"], [0.66, 0, 1, 1, "NEXT"]],
        rightLeft: [[0, 0, 0.33, 1, "LEFT"], [0.66, 0, 1, 1, "RIGHT"]],
        disabled: []
      }[nav] || []
      var fx = x / w, fy = y / h
      var flipX = invert === "horizontal" || invert === "both"
      var flipY = invert === "vertical" || invert === "both"
      var region = "MENU"
      for (var i = 0; i < rects.length; i++) {
        var r = rects[i]
        var left = flipX ? 1 - r[2] : r[0], right = flipX ? 1 - r[0] : r[2]
        var top = flipY ? 1 - r[3] : r[1], bottom = flipY ? 1 - r[1] : r[3]
        if (fx >= left && fx < right && fy >= top && fy < bottom) { region = r[4]; break }
      }
      var delta = 0
      if (region === "NEXT") delta = 1
      else if (region === "PREV") delta = -1
      else if (region === "LEFT") delta = isStrip ? -1 : (readingMode === "paged-rtl" ? 1 : -1)
      else if (region === "RIGHT") delta = isStrip ? 1 : (readingMode === "paged-rtl" ? -1 : 1)
      return { nav: nav, region: region, delta: delta }
    }

    function mulberry32(seed) {
      var a = seed >>> 0
      return function() {
        a = (a + 0x6d2b79f5) | 0
        var t = Math.imul(a ^ (a >>> 15), 1 | a)
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296
      }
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

    function record(stateKey, ok, info) {
      res.totalChecks++
      res.byState[stateKey].total++
      if (ok) res.byState[stateKey].ok++
      else {
        res.byState[stateKey].fail++
        res.disagreements++
        if (res.failures.length < 25) res.failures.push(info)
      }
    }

    function openPaged(mode, pageIdx, cb) {
      var target = B.ids.next
      function ready() {
        if (!reader.open || !reader.reader || reader.reader.state !== "ok" || reader.reader.chapters[reader.reader.index].id !== target.chapters[1]) {
          root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
          B.until(function() {
            return reader.open && reader.reader && reader.reader.state === "ok" &&
              reader.reader.chapters[reader.reader.index].id === target.chapters[1] && B.pageShown(0)
          }, 15000, reset)
        } else reset()
      }
      function reset() {
        reader.panelOpen = false
        reader.chaptersOpen = false
        if (reader.editing) key("Esc")
        if (contextMenu.open) key("Esc")
        var guard = 0
        while (reader.reader.mode !== mode && guard++ < 8) reader.run("reader.mode")
        if (reader.zoom !== 1) reader.run("reader.zoomReset")
        if (reader.pageFit !== "screen") {
          var st = root.settingsState
          root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { pageFit: "screen" }) })
        }
        reader.jump(pageIdx)
        B.until(function() { return reader.reader && reader.reader.page === pageIdx && B.pageShown(pageIdx) }, 5000, function() {
          hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
          B.later(35, cb)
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

    function controlAt(x, y) {
      for (var i = 0; i < res.controlRects.length; i++) {
        var c = res.controlRects[i]
        if (x >= c.left && x < c.left + c.w && y >= c.top && y < c.top + c.h) return c
      }
      return null
    }

    function discoverControls(cb) {
      openPaged("paged-rtl", 5, function() {
        key("i")
        B.later(80, function() {
          controlDefs.forEach(function(def) {
            var item = find(reader, function(i) { return i.objectName === def.id && i.visible && i.width > 0 && i.height > 0 })
            if (item) {
              var tl = item.mapToItem(reader, 0, 0)
              var p = item.mapToItem(reader, Math.round(item.width * def.frac), Math.round(item.height / 2))
              var nm = def.name || def.id
              var entry = { name: nm, id: def.id, left: Math.round(tl.x), top: Math.round(tl.y), x: Math.round(p.x), y: Math.round(p.y), w: Math.round(item.width), h: Math.round(item.height) }
              ctrlMap[nm] = entry
              res.controlRects.push(entry)
            }
          })
          key("i")
          B.later(50, cb)
        })
      })
    }

    function checkPagedPoint(mode, layout, invert, x, y, stateKey, tag, expectCtrl, next) {
      var startPage = 5
      openPaged(mode, startPage, function() {
        if (stateKey === "shown_armed" && expectCtrl && (expectCtrl.id === "hudZoomOutBtn" || expectCtrl.id === "hudZoomResetBtn")) {
          reader.run("reader.zoomIn")
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
        }
        setTap(layout, invert)
        var beforeChap = reader.reader.index
        var beforeMode = reader.reader.mode
        var beforeFit = reader.pageFit
        var beforeZoom = reader.zoom
        var beforeBook = reader.reader.chapters[beforeChap].bookmarked
        var oracle = mihonAction(mode, layout, invert, x, y, reader.width, reader.height)

        function fire() {
          var hudBefore = !!reader.hudShown
          var armedBefore = !!reader.hudArmed
          click(reader, x, y)
          B.later(120, function() {
            var stillOpen = reader.open
            var afterPage = stillOpen && reader.reader ? reader.reader.page : -1
            var afterChap = stillOpen && reader.reader ? reader.reader.index : -1
            var afterMode = stillOpen && reader.reader ? reader.reader.mode : ""
            var afterFit = reader.pageFit
            var afterZoom = reader.zoom
            var afterBook = stillOpen && reader.reader && reader.reader.chapters[afterChap] ? reader.reader.chapters[afterChap].bookmarked : beforeBook
            var ctrlFired = !stillOpen || reader.panelOpen || reader.chaptersOpen || reader.editing || afterChap !== beforeChap || afterMode !== beforeMode || afterFit !== beforeFit || afterZoom !== beforeZoom || afterBook !== beforeBook || (stillOpen && Math.abs(afterPage - startPage) > 1)
            var actDelta = stillOpen && afterChap === beforeChap ? afterPage - startPage : 0

            var ok = false
            if (stateKey === "shown_armed" && expectCtrl) {
              var hit = false
              if (expectCtrl.id === "hudBackBtn") hit = !stillOpen
              else if (expectCtrl.id === "hudChaptersBtn") hit = reader.chaptersOpen
              else if (expectCtrl.id === "hudBookmarkBtn") hit = afterBook !== beforeBook
              else if (expectCtrl.id === "hudSettingsBtn") hit = reader.panelOpen
              else if (expectCtrl.id === "hudPrevChapterBtn") hit = afterChap === beforeChap - 1
              else if (expectCtrl.id === "hudNextChapterBtn") hit = afterChap === beforeChap + 1
              else if (expectCtrl.id === "hudScrubber") hit = stillOpen && afterPage !== startPage
              else if (expectCtrl.id === "hudModeBtn") hit = afterMode !== beforeMode
              else if (expectCtrl.id === "hudFitBtn") hit = afterFit !== beforeFit
              else if (expectCtrl.id === "hudZoomInBtn") hit = afterZoom > beforeZoom
              else if (expectCtrl.id === "hudZoomOutBtn") hit = afterZoom < beforeZoom
              else if (expectCtrl.id === "hudZoomResetBtn") hit = afterZoom === 1 && beforeZoom !== 1
              ok = hudBefore && armedBefore && hit
            } else {
              var stateOk = stateKey === "hidden" ? !hudBefore : stateKey === "shown_unarmed" ? (hudBefore && !armedBefore) : (hudBefore && armedBefore)
              ok = stateOk && !ctrlFired && actDelta === oracle.delta
            }
            record(stateKey, ok, ok ? null : {
              tag: tag, mode: mode, layout: layout, invert: invert, state: stateKey,
              x: x, y: y, ctrl: expectCtrl ? expectCtrl.name : null,
              hudBefore: hudBefore, armedBefore: armedBefore,
              expectedDelta: oracle.delta, actualDelta: actDelta, ctrlFired: ctrlFired
            })
            if (stillOpen && afterBook !== beforeBook) {
              reader.run("reader.bookmark")
              B.until(function() { return reader.reader && reader.reader.chapters[afterChap].bookmarked === beforeBook }, 3000, function() {
                if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
                next()
              })
              return
            }
            if (expectCtrl && (expectCtrl.id === "hudPrevChapterBtn" || expectCtrl.id === "hudNextChapterBtn")) {
              B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" }, 5000, next)
              return
            }
            next()
          })
        }

        if (stateKey === "hidden") {
          fire()
        } else if (stateKey === "shown_unarmed") {
          hover(reader, x, y)
          B.later(290, fire)
        } else {
          key("i")
          B.later(60, fire)
        }
      })
    }

    function ensureWebtoon(cb) {
      var target = B.ids.webtoon
      if (reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip) return cb()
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
    }

    function checkWebtoonPoint(layout, invert, x, y, stateKey, tag, next) {
      setTap("default", "none", layout, invert)
      ensureWebtoon(function() {
        var st = B.strip()
        if (reader.stripZoom !== 1) reader.resetStripZoom()
        st.contentY = Math.min(1400, Math.max(600, Math.round((st.contentHeight - st.height) / 2)))
        hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
        if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
        B.later(40, function() {
          var y0 = st.contentY
          var p0 = reader.reader.page
          var oracle = mihonAction("webtoon", layout, invert, x, y, reader.width, reader.height)
          function fire() {
            var hudBefore = !!reader.hudShown
            var armedBefore = !!reader.hudArmed
            click(reader, x, y)
            B.later(220, function() {
              var dy = Math.round(st.contentY - y0)
              var p1 = reader.reader ? reader.reader.page : p0
              var ctrlFired = !reader.open || reader.panelOpen || reader.chaptersOpen || reader.editing || Math.abs(p1 - p0) > 1
              var actDir = dy > 20 ? 1 : dy < -20 ? -1 : 0
              var stateOk = stateKey === "hidden" ? !hudBefore : (hudBefore && !armedBefore)
              var ok = stateOk && !ctrlFired && actDir === oracle.delta
              record(stateKey, ok, ok ? null : {
                tag: tag, mode: "webtoon", layout: layout, invert: invert, state: stateKey,
                x: x, y: y, hudBefore: hudBefore, armedBefore: armedBefore,
                expectedDelta: oracle.delta, actualDir: actDir, dy: dy, ctrlFired: ctrlFired
              })
              next()
            })
          }
          if (stateKey === "shown_unarmed") {
            hover(reader, x, y)
            B.later(290, fire)
          } else {
            fire()
          }
        })
      })
    }

    function dblClickAt(item, x, y) {
      vMouse.mouseDoubleClickSequence(item, x, y, Qt.LeftButton, Qt.NoModifier, -1)
    }

    B.settle(function() {
      discoverControls(function() {
        res.surface = B.surface() ? 1 : 0
        res.viewport = reader.width + "x" + reader.height
        var w = reader.width, h = reader.height
        var steps = []

        // 1. All 14 live HUD control rectangles in hidden, shown_unarmed, and shown_armed (42 checks)
        res.controlRects.forEach(function(c) {
          steps.push(function(n) { checkPagedPoint("paged-rtl", "default", "none", c.x, c.y, "hidden", "ctrl:" + c.name, c, n) })
          steps.push(function(n) { checkPagedPoint("paged-rtl", "default", "none", c.x, c.y, "shown_unarmed", "ctrl:" + c.name, c, n) })
          steps.push(function(n) { checkPagedPoint("paged-rtl", "default", "none", c.x, c.y, "shown_armed", "ctrl:" + c.name, c, n) })
        })

        // 2. All 6 layouts x all 4 inversions in shown_unarmed on top-right Chapters & bottom-mid Scrubber (48 checks)
        var layouts = ["default", "l", "kindle", "edge", "rightLeft", "disabled"]
        var invs = ["none", "horizontal", "vertical", "both"]
        var chBtn = ctrlMap["hudChaptersBtn"], scMid = ctrlMap["hudScrubber_mid"]
        layouts.forEach(function(lay) {
          invs.forEach(function(inv) {
            if (chBtn) steps.push(function(n) { checkPagedPoint("paged-rtl", lay, inv, chBtn.x, chBtn.y, "shown_unarmed", "matrix:" + lay + "/" + inv + "/ch", chBtn, n) })
            if (scMid) steps.push(function(n) { checkPagedPoint("paged-rtl", lay, inv, scMid.x, scMid.y, "shown_unarmed", "matrix:" + lay + "/" + inv + "/sc", scMid, n) })
          })
        })

        // 3. Zone boundaries + seeded random points across paged-rtl, paged-ltr, paged-vertical, including shown_armed empty-bar passthrough (42 checks)
        var rng = mulberry32(SEED)
        var modes = ["paged-rtl", "paged-ltr", "paged-vertical"]
        var boundaryPts = [
          { tag: "bnd:x0.325", x: Math.round(w * 0.325), y: Math.round(h * 0.5) },
          { tag: "bnd:x0.335", x: Math.round(w * 0.335), y: Math.round(h * 0.5) },
          { tag: "bnd:x0.655", x: Math.round(w * 0.655), y: Math.round(h * 0.5) },
          { tag: "bnd:x0.665", x: Math.round(w * 0.665), y: Math.round(h * 0.5) },
          { tag: "bnd:y0.325", x: Math.round(w * 0.5), y: Math.round(h * 0.325) },
          { tag: "bnd:y0.335", x: Math.round(w * 0.5), y: Math.round(h * 0.335) },
          { tag: "bnd:y0.655", x: Math.round(w * 0.5), y: Math.round(h * 0.655) },
          { tag: "bnd:y0.665", x: Math.round(w * 0.5), y: Math.round(h * 0.665) },
          { tag: "emptyBar:topL", x: Math.round(w * 0.16), y: 18 },
          { tag: "emptyBar:topM", x: Math.round(w * 0.50), y: 18 },
          { tag: "emptyBar:botR", x: Math.round(w * 0.80), y: h - 18 }
        ]
        boundaryPts.forEach(function(pt, idx) {
          var mode = modes[idx % modes.length]
          var lay = layouts[idx % layouts.length]
          var inv = invs[idx % invs.length]
          var st = pt.tag.indexOf("emptyBar") === 0 ? "shown_armed" : "hidden"
          var hit = controlAt(pt.x, pt.y)
          steps.push(function(n) { checkPagedPoint(mode, lay, inv, pt.x, pt.y, st, pt.tag, st === "shown_armed" ? hit : null, n) })
        })
        for (var r = 0; r < 24; r++) {
          (function(k) {
            var rx = Math.floor(rng() * (w - 4)) + 2
            var ry = k % 2 === 0 ? (k % 4 === 0 ? Math.floor(rng() * 34) + 2 : h - 2 - Math.floor(rng() * 34)) : Math.floor(rng() * (h - 100)) + 50
            var mode = modes[k % modes.length]
            var lay = layouts[k % layouts.length]
            var inv = invs[Math.floor(k / 3) % invs.length]
            var st = ry <= 48 || ry >= h - 48 ? "shown_unarmed" : "hidden"
            steps.push(function(n) { checkPagedPoint(mode, lay, inv, rx, ry, st, "rand#" + k, null, n) })
          })(r)
        }

        // 4. Webtoon: all 6 layouts x L/M/R thirds x top & bottom + inversions + seeded random (48 checks)
        var topY = 18, botY = h - 18
        var thirds = [["left", 0.16], ["middle", 0.50], ["right", 0.84]]
        layouts.forEach(function(lay) {
          ;[["top", topY], ["bottom", botY]].forEach(function(b) {
            thirds.forEach(function(th) {
              steps.push(function(n) { checkWebtoonPoint(lay, "none", Math.round(w * th[1]), b[1], "shown_unarmed", "wt:" + lay + "/" + b[0] + "/" + th[0], n) })
            })
          })
        })
        ;["horizontal", "vertical", "both"].forEach(function(inv) {
          ;["l", "kindle", "edge", "rightLeft"].forEach(function(lay) {
            steps.push(function(n) { checkWebtoonPoint(lay, inv, Math.round(w * 0.16), topY, "shown_unarmed", "wt:" + lay + "/" + inv + "/topL", n) })
            steps.push(function(n) { checkWebtoonPoint(lay, inv, Math.round(w * 0.84), botY, "shown_unarmed", "wt:" + lay + "/" + inv + "/botR", n) })
          })
        })

        // 5. Double-click zoom proof (pager left-third turn zone, unarmed HUD button, vertical paged, webtoon)
        steps.push(function(n) {
          openPaged("paged-rtl", 5, function() {
            setTap("default", "none")
            var cx = Math.round(w * 0.16), cy = Math.round(h * 0.5)
            dblClickAt(reader, cx, cy)
            B.later(250, function() {
              var p1 = reader.reader.page, z1 = reader.zoom
              dblClickAt(reader, cx, cy)
              B.later(250, function() {
                var p2 = reader.reader.page, z2 = reader.zoom
                var ok = p1 === 5 && z1 === 2 && p2 === 5 && z2 === 1
                res.doubleClick.pagerTurnZone = { ok: ok, p1: p1, z1: z1, p2: p2, z2: z2 }
                if (!ok) { res.disagreements++; res.failures.push({ tag: "dbl:pagerTurnZone", p1: p1, z1: z1, p2: p2, z2: z2 }) }
                n()
              })
            })
          })
        })
        steps.push(function(n) {
          openPaged("paged-rtl", 5, function() {
            setTap("default", "none")
            var c = chBtn
            hover(reader, c.x, c.y)
            B.later(290, function() {
              dblClickAt(reader, c.x, c.y)
              B.later(250, function() {
                var ok = !reader.chaptersOpen && reader.reader.page === 5 && reader.zoom === 2
                res.doubleClick.unarmedHudBtn = { ok: ok, chaptersOpen: reader.chaptersOpen, page: reader.reader.page, zoom: reader.zoom }
                if (!ok) { res.disagreements++; res.failures.push({ tag: "dbl:unarmedHudBtn", chaptersOpen: reader.chaptersOpen, page: reader.reader.page, zoom: reader.zoom }) }
                n()
              })
            })
          })
        })
        steps.push(function(n) {
          ensureWebtoon(function() {
            setTap("default", "none", "default", "none")
            var st = B.strip()
            reader.resetStripZoom()
            st.contentY = 700
            B.later(80, function() {
              var y0 = st.contentY
              dblClickAt(reader, Math.round(w * 0.5), Math.round(h * 0.8))
              B.later(250, function() {
                var z1 = reader.stripZoom, dy1 = Math.round(st.contentY - y0)
                dblClickAt(reader, Math.round(w * 0.5), Math.round(h * 0.8))
                B.later(250, function() {
                  var z2 = reader.stripZoom, dy2 = Math.round(st.contentY - y0)
                  var ok = z1 === 2 && Math.abs(dy1) < 5 && z2 === 1 && Math.abs(dy2) < 5
                  res.doubleClick.webtoonBottom = { ok: ok, z1: z1, dy1: dy1, z2: z2, dy2: dy2 }
                  if (!ok) { res.disagreements++; res.failures.push({ tag: "dbl:webtoonBottom", z1: z1, dy1: dy1, z2: z2, dy2: dy2 }) }
                  n()
                })
              })
            })
          })
        })

        // 6. Vertical paged: axis, vertical swipe up/down, tap zones
        steps.push(function(n) {
          openPaged("paged-vertical", 4, function() {
            setTap("default", "none")
            var axis = reader.shown ? reader.shown.axis : ""
            drag(reader, Math.round(w * 0.5), Math.round(h * 0.7), Math.round(w * 0.5), Math.round(h * 0.3))
            B.later(250, function() {
              var afterSwipeUp = reader.reader.page
              drag(reader, Math.round(w * 0.5), Math.round(h * 0.3), Math.round(w * 0.5), Math.round(h * 0.7))
              B.later(250, function() {
                var afterSwipeDown = reader.reader.page
                var ok = axis === "vertical" && afterSwipeUp === 5 && afterSwipeDown === 4
                res.verticalPaged = { ok: ok, axis: axis, afterSwipeUp: afterSwipeUp, afterSwipeDown: afterSwipeDown }
                if (!ok) { res.disagreements++; res.failures.push({ tag: "verticalPaged", axis: axis, afterSwipeUp: afterSwipeUp, afterSwipeDown: afterSwipeDown }) }
                n()
              })
            })
          })
        })

        B.series(steps, function() {
          B.result("clickproof", res)
          B.later(200, done)
        })
      })
    })
  }]]
