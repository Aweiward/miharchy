  // ui-clickproof: real-window generated click proof against independent Mihon v0.21.3 oracle.
  // Covers:
  //   1. All 15 live HUD control rectangles in hidden, shown_unarmed (>250ms dwell), and shown_armed, and each in
  //      shown_unarmed and shown_armed across all 6 layouts x all 4 inversions, in paged-rtl, paged-ltr, paged-vertical
  //      and webtoon. Every click logs one BENCH click record (collect.py writes them to the run dir's clicks.jsonl).
  // BENCH_SHARD=<i>/<n> runs every n-th check only: clickproof.sh splits the proof over n windows at once.
  // zoomMenu marks an unarmed click on a zoomed page where the tap zone does nothing: no turn and no pan tell a tap
  // that reached the page from one a control swallowed. There the HUD has to hide and nothing may fire.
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
      controlRects: {},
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

    // A wait that runs out is a failure: B.until calls back on timeout too.
    function wait(what, test, ms, cb) {
      B.until(test, ms, function(at) {
        if (at === null) { res.disagreements++; res.failures.push({ tag: "timeout", wait: what, after: res.totalChecks, at: snapshot(), images: B.pageImages().map(function(i) { return [B.pageOf(i), i.status, i.opacity, String(i.url).slice(-12)] }) }) }
        cb()
      })
    }

    // What a click changed beyond the page: any of it means a control took the click.
    function snapshot() {
      var r = reader.open ? reader.reader : null
      var st = B.strip()
      return {
        open: !!reader.open, panel: !!reader.panelOpen, chapters: !!reader.chaptersOpen, editing: !!reader.editing,
        chapter: r ? r.index : -1, page: r ? r.page : -1, mode: r ? r.mode : "", fit: reader.pageFit, zoom: reader.zoom,
        stripZoom: reader.stripZoom, width: reader.webtoonWidth, bookmarked: !!(r && r.chapters[r.index] && r.chapters[r.index].bookmarked),
        stripY: st && st.visible ? Math.round(st.contentY) : 0,
        viewX: reader.open ? Math.round(reader.flick().contentX) : 0, viewY: reader.open ? Math.round(reader.flick().contentY) : 0
      }
    }
    function fired(a, b) {
      var out = []
      if (!b.open) return ["closed"]
      ;["panel", "chapters", "editing", "chapter", "mode", "fit", "zoom", "stripZoom", "width", "bookmarked"].forEach(function(k) { if (a[k] !== b[k]) out.push(k) })
      if (Math.abs(b.page - a.page) > 1) out.push("jump")
      return out
    }

    function record(stateKey, ok, info) {
      var at = controlAt(info.point[0], info.point[1], info.mode)
      info.n = res.totalChecks
      info.at = Date.now()
      info.state = stateKey
      info.controlHit = at ? at.id : null
      info.controlRect = at ? [at.left, at.top, at.w, at.h] : null
      info.ok = ok
      B.result("click", info)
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
          wait("reopen", function() {
            return reader.open && reader.reader && reader.reader.state === "ok" &&
              reader.reader.chapters[reader.reader.index].id === target.chapters[1] && B.pageShown(reader.reader.page)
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
        if (reader.inStrip ? reader.stripZoom !== 1 : reader.zoom !== 1) reader.run("reader.zoomReset")
        if (reader.pageFit !== "screen" || String(reader.webtoonWidth) !== "60") {
          var st = root.settingsState
          root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { pageFit: "screen", webtoonWidth: "60" }) })
        }
        reader.jump(pageIdx)
        wait("jump", function() { return reader.reader && reader.reader.page === pageIdx && B.pageShown(pageIdx) }, 5000, function() {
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
      { id: "hudPageCount", frac: 0.5 },
      { id: "hudNextChapterBtn", frac: 0.5 },
      { id: "hudModeBtn", frac: 0.5 },
      { id: "hudFitBtn", frac: 0.5 },
      { id: "hudZoomInBtn", frac: 0.5 },
      { id: "hudZoomResetBtn", frac: 0.5 },
      { id: "hudZoomOutBtn", frac: 0.5 }
    ]
    var MODES = ["paged-rtl", "paged-ltr", "paged-vertical", "webtoon"]

    function controlAt(x, y, mode) {
      var rects = res.controlRects[mode] || []
      for (var i = 0; i < rects.length; i++) {
        var c = rects[i]
        if (x >= c.left && x < c.left + c.w && y >= c.top && y < c.top + c.h) return c
      }
      return null
    }

    // The controls of the HUD in each mode, as rects in the reader's coordinates.
    function discoverControls(cb) {
      B.series(MODES.map(function(mode) { return function(next) {
        openPaged(mode, 5, function() {
          key("i")
          B.later(80, function() {
            res.controlRects[mode] = []
            controlDefs.forEach(function(def) {
              var item = find(reader, function(i) { return i.objectName === def.id && i.visible && i.width > 0 && i.height > 0 })
              if (!item) return
              var tl = item.mapToItem(reader, 0, 0)
              var p = item.mapToItem(reader, Math.round(item.width * def.frac), Math.round(item.height / 2))
              res.controlRects[mode].push({ name: def.name || def.id, id: def.id, left: Math.round(tl.x), top: Math.round(tl.y), x: Math.round(p.x), y: Math.round(p.y), w: Math.round(item.width), h: Math.round(item.height) })
            })
            key("i")
            B.later(50, next)
          })
        })
      } }), cb)
    }

    function checkPagedPoint(mode, layout, invert, x, y, stateKey, tag, expectCtrl, next) {
      var startPage = 5
      openPaged(mode, startPage, function() {
        var strip = mode === "webtoon"
        // At zoom 1 (the strip: at its default width) a press on these changes nothing, so it could not be told from a tap that passed through.
        var under = controlAt(x, y, mode)
        if (under && ((under.id === "hudZoomOutBtn" && !strip) || under.id === "hudZoomResetBtn")) {
          if (!strip) reader.run("reader.zoomIn")
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
        }
        setTap(layout, invert)
        var oracle = mihonAction(mode, layout, invert, x, y, reader.width, reader.height)
        // The strip settles at its place, and at its width: a save's late answer can put the width before this one back.
        if (strip) {
          var width = under && under.id === "hudZoomResetBtn" ? "70" : "60"
          var hold = function(left) {
            if (String(reader.webtoonWidth) !== width) { var st = root.settingsState; root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { webtoonWidth: width }) }) }
            if (left) B.later(30, function() { hold(left - 1) }); else go()
          }
          hold(3)
          return
        }
        go()

        function fire() {
          if (strip) startPage = reader.reader.page
          var hudBefore = !!reader.hudShown
          var armedBefore = !!reader.hudArmed
          var before = snapshot()
          // Where the scrubber under this point leads, as a fraction of the chapter's pages.
          var scrubAt = under && under.id === "hudScrubber" ? (x - under.left) / under.w * (reader.reader.pages.length - 1) : null
          var beforeChap = before.chapter, beforeBook = before.bookmarked
          click(reader, x, y)
          B.later(strip ? 220 : 120, function() {
            var after = snapshot()
            var changed = fired(before, after)
            var stillOpen = after.open
            var afterPage = after.page, afterChap = after.chapter, afterMode = after.mode, afterFit = after.fit, afterZoom = after.zoom
            var beforeMode = before.mode, beforeFit = before.fit, beforeZoom = before.zoom
            var afterBook = stillOpen ? after.bookmarked : beforeBook
            var actDelta = stillOpen && afterChap === beforeChap ? afterPage - startPage : 0
            var dx = after.viewX - before.viewX, dy = after.viewY - before.viewY
            var hudAfter = !!reader.hudShown

            var ok = false
            if (stateKey === "shown_armed" && expectCtrl) {
              var hit = false
              if (expectCtrl.id === "hudBackBtn") hit = !stillOpen
              else if (expectCtrl.id === "hudChaptersBtn") hit = reader.chaptersOpen
              else if (expectCtrl.id === "hudBookmarkBtn") hit = afterBook !== beforeBook
              else if (expectCtrl.id === "hudSettingsBtn") hit = reader.panelOpen
              else if (expectCtrl.id === "hudPrevChapterBtn") hit = afterChap === beforeChap - 1
              else if (expectCtrl.id === "hudNextChapterBtn") hit = afterChap === beforeChap + 1
              else if (expectCtrl.id === "hudPageCount") hit = after.editing
              else if (expectCtrl.id === "hudScrubber") hit = stillOpen && afterPage !== startPage && Math.abs(afterPage - scrubAt) <= 0.6
              else if (expectCtrl.id === "hudModeBtn") hit = afterMode !== beforeMode
              else if (expectCtrl.id === "hudFitBtn") hit = afterFit !== beforeFit
              else if (strip && expectCtrl.id === "hudZoomInBtn") hit = Number(after.width) > Number(before.width)
              else if (strip && expectCtrl.id === "hudZoomOutBtn") hit = Number(after.width) < Number(before.width)
              else if (strip && expectCtrl.id === "hudZoomResetBtn") hit = String(after.width) === "60" && String(before.width) !== "60"
              else if (expectCtrl.id === "hudZoomInBtn") hit = afterZoom > beforeZoom
              else if (expectCtrl.id === "hudZoomOutBtn") hit = afterZoom < beforeZoom
              else if (expectCtrl.id === "hudZoomResetBtn") hit = afterZoom === 1 && beforeZoom !== 1
              // A control's press never turns by a tap zone as well; only the scrubber moves the page.
              // In the strip a zone would scroll half a view, unless the press itself moves the strip. A new width does,
              // and there a tap that also reached the page shows in the HUD, which any tap hides.
              var quiet = !strip || /Scrubber|Mode/.test(expectCtrl.id) || (/Zoom/.test(expectCtrl.id) ? hudAfter : Math.abs(after.stripY - before.stripY) <= 20) || !stillOpen || afterChap !== beforeChap
              ok = hudBefore && armedBefore && hit && quiet && (expectCtrl.id === "hudScrubber" || strip || actDelta === 0)
            } else {
              var stateOk = stateKey === "hidden" ? !hudBefore : stateKey === "shown_unarmed" ? (hudBefore && !armedBefore) : (hudBefore && armedBefore)
              // On a zoomed page a tap pans or scrolls its way before it turns (Mihon's navigate to pan).
              var way = { LEFT: [-1, 0], RIGHT: [1, 0], NEXT: [0, 1], PREV: [0, -1] }[oracle.region]
              var turned = oracle.delta !== 0 && actDelta === oracle.delta
              var still = oracle.delta === 0 && actDelta === 0 && dx === 0 && dy === 0
              var panned = before.zoom > 1 && actDelta === 0 && !!way && Math.sign(dx) === way[0] && Math.sign(dy) === way[1]
              // A tap that reaches the page hides the HUD. A control that swallows it leaves the HUD up, which is
              // all that tells the two apart where the tap zone does nothing.
              var reached = stateKey !== "shown_unarmed" || !hudAfter
              var scrolled = strip && Math.abs(after.stripY - before.stripY - oracle.delta * Math.round(reader.height / 2)) <= 20
              ok = stateOk && reached && changed.length === 0 && (strip ? scrolled : turned || still || panned)
            }
            record(stateKey, ok, {
              tag: tag, mode: mode, layout: layout, inversion: invert, point: [x, y],
              target: expectCtrl ? expectCtrl.name : null, hudBefore: hudBefore, armedBefore: armedBefore,
              zoomMenu: stateKey === "shown_unarmed" && before.zoom > 1 && oracle.region === "MENU" && !strip,
              expected: stateKey === "shown_armed" && expectCtrl ? { press: expectCtrl.name, page: expectCtrl.id === "hudScrubber" ? Math.round(scrubAt) : undefined } : { delta: oracle.delta, region: oracle.region },
              observed: { delta: actDelta, changed: changed, page: stillOpen ? afterPage : null, zoom: before.zoom, width: [before.width, after.width], dx: dx, dy: strip ? after.stripY - before.stripY : dy, hudAfter: hudAfter }
            })
            if (stillOpen && afterBook !== beforeBook) {
              reader.run("reader.bookmark")
              wait("bookmark undo", function() { return reader.reader && reader.reader.chapters[afterChap].bookmarked === beforeBook }, 3000, function() {
                if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
                next()
              })
              return
            }
            if (changed.indexOf("chapter") !== -1) {
              wait("chapter change", function() { return reader.open && reader.reader && reader.reader.state === "ok" }, 5000, next)
              return
            }
            next()
          })
        }

        function go() {
          if (stateKey === "hidden") {
            fire()
          } else if (stateKey === "shown_unarmed") {
            hover(reader, x, y)
            B.later(290, fire)
          } else {
            key("i")
            B.later(60, fire)
          }
        }
      })
    }

    function ensureWebtoon(cb) {
      var target = B.ids.webtoon
      if (reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip && reader.reader.chapters[reader.reader.index].id === target.chapter) return cb()
      root.openOn({ mangaId: target.manga, chapterId: target.chapter }, false)
      wait("webtoon open", function() { return reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip && reader.reader.chapters[reader.reader.index].id === target.chapter }, 15000, function() {
        var st = B.strip()
        var lastH = 0, stableAt = 0
        wait("webtoon layout", function() {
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
            var before = snapshot()
            click(reader, x, y)
            B.later(220, function() {
              var dy = Math.round(st.contentY - y0)
              var changed = fired(before, snapshot())
              var actDir = dy > 20 ? 1 : dy < -20 ? -1 : 0
              var stateOk = stateKey === "hidden" ? !hudBefore : (hudBefore && !armedBefore)
              var wantDy = oracle.delta * Math.round(reader.height / 2)
              var hudAfter = !!reader.hudShown
              var reached = stateKey !== "shown_unarmed" || !hudAfter
              var ok = stateOk && reached && changed.length === 0 && Math.abs(dy - wantDy) <= 20
              record(stateKey, ok, {
                tag: tag, mode: "webtoon", layout: layout, inversion: invert, point: [x, y], target: null,
                hudBefore: hudBefore, armedBefore: armedBefore,
                expected: { delta: oracle.delta, region: oracle.region, dy: wantDy }, observed: { delta: actDir, dy: dy, changed: changed, hudAfter: hudAfter }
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

        // 1. All 15 live HUD control rectangles in hidden, shown_unarmed, and shown_armed (45 checks)
        res.controlRects["paged-rtl"].forEach(function(c) {
          steps.push(function(n) { checkPagedPoint("paged-rtl", "default", "none", c.x, c.y, "hidden", "ctrl:" + c.name, c, n) })
          steps.push(function(n) { checkPagedPoint("paged-rtl", "default", "none", c.x, c.y, "shown_unarmed", "ctrl:" + c.name, c, n) })
          steps.push(function(n) { checkPagedPoint("paged-rtl", "default", "none", c.x, c.y, "shown_armed", "ctrl:" + c.name, c, n) })
        })

        // 2. Every control across all 6 layouts x all 4 inversions x all 4 modes, unarmed and armed (15 x 24 x 2 checks
        // a paged mode; the strip's HUD has no Fit button to press, so 14)
        var layouts = ["default", "l", "kindle", "edge", "rightLeft", "disabled"]
        var invs = ["none", "horizontal", "vertical", "both"]
        var chBtn = res.controlRects["paged-rtl"].filter(function(c) { return c.id === "hudChaptersBtn" })[0]
        MODES.forEach(function(mode) {
          var rects = res.controlRects[mode]
          var wanted = controlDefs.filter(function(d) { return mode !== "webtoon" || d.id !== "hudFitBtn" })
          if (rects.length !== wanted.length) { res.disagreements++; res.failures.push({ tag: "controls", mode: mode, found: rects.map(function(c) { return c.name }) }) }
          layouts.forEach(function(lay) {
            invs.forEach(function(inv) {
              rects.forEach(function(c) {
                var tag = "matrix:" + mode + "/" + lay + "/" + inv + "/" + c.name
                steps.push(function(n) { checkPagedPoint(mode, lay, inv, c.x, c.y, "shown_unarmed", tag, c, n) })
                steps.push(function(n) { checkPagedPoint(mode, lay, inv, c.x, c.y, "shown_armed", tag, c, n) })
              })
            })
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
        boundaryPts.forEach(function(pt) {
          if (pt.tag.indexOf("emptyBar") === 0) while (pt.x < w - 4 && controlAt(pt.x, pt.y, "paged-rtl")) pt.x += 4
        })
        boundaryPts.forEach(function(pt, idx) {
          var mode = modes[idx % modes.length]
          var lay = layouts[idx % layouts.length]
          var inv = invs[idx % invs.length]
          var st = pt.tag.indexOf("emptyBar") === 0 ? "shown_armed" : "hidden"
          var hit = controlAt(pt.x, pt.y, mode)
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

        layouts.forEach(function(lay) {
          ;["none", "both"].forEach(function(inv) {
            thirds.forEach(function(th) {
              steps.push(function(n) { checkPagedPoint("webtoon", lay, inv, Math.round(w * th[1]), Math.round(h * (th[0] === "middle" ? 0.5 : 0.8)), "hidden", "wt-hidden:" + lay + "/" + inv + "/" + th[0], null, n) })
            })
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
            var mx = Math.round(w * 0.5)
            vMouse.mousePress(reader, mx, Math.round(h * 0.7), Qt.LeftButton, Qt.NoModifier, -1)
            vMouse.mouseMove(reader, mx, Math.round(h * 0.55), -1, Qt.LeftButton, Qt.NoModifier)
            vMouse.mouseMove(reader, mx, Math.round(h * 0.4), -1, Qt.LeftButton, Qt.NoModifier)
            var mid = reader.shown ? reader.shown.items.map(function(it) { return { page: it.page, y: Math.round(it.y), h: Math.round(it.height) } }) : []
            vMouse.mouseMove(reader, mx, Math.round(h * 0.7), -1, Qt.LeftButton, Qt.NoModifier)
            vMouse.mouseRelease(reader, mx, Math.round(h * 0.7), Qt.LeftButton, Qt.NoModifier, -1)
            drag(reader, Math.round(w * 0.5), Math.round(h * 0.7), Math.round(w * 0.5), Math.round(h * 0.3))
            B.later(250, function() {
              var afterSwipeUp = reader.reader.page
              drag(reader, Math.round(w * 0.5), Math.round(h * 0.3), Math.round(w * 0.5), Math.round(h * 0.7))
              B.later(250, function() {
                var afterSwipeDown = reader.reader.page
                var stacked = mid.length === 2 && mid[0].page === 4 && mid[1].page === 5 && mid[1].y >= mid[0].y + mid[0].h
                var ok = axis === "vertical" && afterSwipeUp === 5 && afterSwipeDown === 4 && stacked
                res.verticalPaged = { ok: ok, axis: axis, midDrag: mid, afterSwipeUp: afterSwipeUp, afterSwipeDown: afterSwipeDown }
                if (!ok) { res.disagreements++; res.failures.push({ tag: "verticalPaged", axis: axis, afterSwipeUp: afterSwipeUp, afterSwipeDown: afterSwipeDown }) }
                n()
              })
            })
          })
        })

        var shard = (Quickshell.env("BENCH_SHARD") || "0/1").split("/").map(Number)
        res.steps = steps.length
        B.series(steps.filter(function(s, i) { return i % shard[1] === shard[0] }), function() {
          B.result("clickproof", res)
          B.later(200, done)
        })
      })
    })
  }]]
