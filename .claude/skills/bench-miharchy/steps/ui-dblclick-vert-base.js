  // ui-dblclick-vert-base: measures double-click behavior (pager & webtoon), single-click click-to-turn
  // latency, and vertical paged layout/turn/tap behavior on both QML and native PageSurface.
  return [[0, function() {
    B.hook()
    var out = {
      surface: 0,
      viewport: "",
      singleClickLatencyMs: [],
      singleClickMedianMs: 0,
      doubleClick: { pager: {}, webtoon: {} },
      verticalPaged: {}
    }

    function openPaged(mode, pageIdx, cb) {
      var target = B.ids.next
      root.openOn({ mangaId: target.manga, chapterId: target.chapters[1] }, false)
      B.until(function() {
        return reader.open && reader.reader && reader.reader.state === "ok" &&
          reader.reader.chapters[reader.reader.index].id === target.chapters[1] && B.pageShown(0)
      }, 15000, function() {
        var guard = 0
        while (reader.reader.mode !== mode && guard++ < 8) reader.run("reader.mode")
        if (reader.zoom !== 1) reader.run("reader.zoomReset")
        reader.jump(pageIdx)
        B.until(function() { return reader.reader && reader.reader.page === pageIdx && B.pageShown(pageIdx) }, 5000, function() {
          hover(reader, Math.round(reader.width / 2), Math.round(reader.height / 2))
          if (reader.hudShown) reader.hudEvent({ type: "hide", pinned: false })
          B.later(100, cb)
        })
      })
    }

    function dblClickAt(item, x, y) {
      vMouse.mouseDoubleClickSequence(item, x, y, Qt.LeftButton, Qt.NoModifier, -1)
    }

    B.settle(function() {
      B.series([
        // 1. Single-click click-to-turn latency (10 clicks on left third in paged-rtl)
        function(next) {
          openPaged("paged-rtl", 2, function() {
            out.surface = B.surface() ? 1 : 0
            out.viewport = reader.width + "x" + reader.height
            var st = root.settingsState
            root.settingsState = Object.assign({}, st, { values: Object.assign({}, st.values, { tapZonesPaged: "default", tapInvertPaged: "none" }) })
            var cx = Math.round(reader.width * 0.16), cy = Math.round(reader.height * 0.5)
            var idx = 0
            function one() {
              if (idx >= 10) {
                var sorted = out.singleClickLatencyMs.slice().sort(function(a, b) { return a - b })
                out.singleClickMedianMs = Math.round(sorted[Math.floor(sorted.length / 2)] * 100) / 100
                return next()
              }
              var p0 = reader.reader.page
              var t0 = B.now()
              click(reader, cx, cy)
              B.until(function() { return reader.reader && reader.reader.page !== p0 }, 2000, function(at) {
                out.singleClickLatencyMs.push(at === null ? -1 : Math.round((at - t0) * 100) / 100)
                idx++
                B.later(250, one)
              })
            }
            one()
          })
        },
        // 2. Double-click in pager (left third, where single click turns next)
        function(next) {
          openPaged("paged-rtl", 5, function() {
            var cx = Math.round(reader.width * 0.16), cy = Math.round(reader.height * 0.5)
            var p0 = reader.reader.page, z0 = reader.zoom
            dblClickAt(reader, cx, cy)
            B.later(450, function() {
              var p1 = reader.reader.page, z1 = reader.zoom
              // Second double click to test zoom-out
              dblClickAt(reader, cx, cy)
              B.later(450, function() {
                var p2 = reader.reader.page, z2 = reader.zoom
                out.doubleClick.pager = {
                  x: cx, y: cy,
                  startPage: p0, afterFirstDblPage: p1, afterSecondDblPage: p2,
                  pagesTurnedFirst: p1 - p0, pagesTurnedSecond: p2 - p1,
                  zoomStart: z0, zoomAfterFirst: z1, zoomAfterSecond: z2
                }
                next()
              })
            })
          })
        },
        // 3. Double-click in webtoon (bottom middle)
        function(next) {
          var target = B.ids.webtoon
          root.openOn({ mangaId: target.manga, chapterId: target.chapter }, false)
          B.until(function() { return reader.open && reader.reader && reader.reader.state === "ok" && reader.inStrip }, 15000, function() {
            var st = B.strip()
            var lastH = 0, stableAt = 0
            B.until(function() {
              if (!st || st.contentHeight <= st.height * 2) return false
              if (Math.abs(st.contentHeight - lastH) > 2) { lastH = st.contentHeight; stableAt = B.now(); return false }
              return B.now() - stableAt >= 250
            }, 10000, function() {
              st.contentY = 600
              B.later(100, function() {
                var y0 = st.contentY, w0 = reader.webtoonWidth
                var cx = Math.round(reader.width * 0.5), cy = Math.round(reader.height * 0.5)
                dblClickAt(reader, cx, cy)
                B.later(450, function() {
                  var y1 = st.contentY, w1 = reader.webtoonWidth
                  var by = Math.round(reader.height * 0.8)
                  dblClickAt(reader, cx, by)
                  B.later(450, function() {
                    out.doubleClick.webtoon = {
                      centerDy: Math.round(y1 - y0),
                      bottomDy: Math.round(st.contentY - y1),
                      webtoonWidthStart: w0,
                      webtoonWidthAfter: reader.webtoonWidth,
                      stripScaleAfter: st.scale
                    }
                    next()
                  })
                })
              })
            })
          })
        },
        // 4. Vertical paged: page layout, axis of movement, tap behavior
        function(next) {
          openPaged("paged-vertical", 3, function() {
            var s0 = reader.shown
            var p0 = reader.reader.page
            // Tap bottom-middle (L layout -> next)
            click(reader, Math.round(reader.width * 0.5), Math.round(reader.height * 0.85))
            B.later(300, function() {
              var pAfterBotTap = reader.reader.page
              // Tap top-middle (L layout -> prev)
              click(reader, Math.round(reader.width * 0.5), Math.round(reader.height * 0.15))
              B.later(300, function() {
                var pAfterTopTap = reader.reader.page
                // Check vertical paged layout properties & stacked pages if present
                var flick = B.all(reader, function(i) { return i.objectName === "verticalPager" || (i.contentHeight !== undefined && i.visible) })
                var vPager = find(reader, function(i) { return i.objectName === "verticalPager" && i.visible })
                out.verticalPaged = {
                  mode: reader.reader.mode,
                  inStrip: reader.inStrip,
                  shownWidth: s0 ? Math.round(s0.width) : 0,
                  shownHeight: s0 ? Math.round(s0.height) : 0,
                  itemCount: s0 && s0.items ? s0.items.length : 0,
                  hasVerticalStack: !!vPager,
                  startPage: p0,
                  afterBottomTapPage: pAfterBotTap,
                  afterTopTapPage: pAfterTopTap,
                  botTapDelta: pAfterBotTap - p0,
                  topTapDelta: pAfterTopTap - pAfterBotTap
                }
                next()
              })
            })
          })
        }
      ], function() {
        B.result("dblVert", out)
        B.later(200, done)
      })
    })
  }]]
