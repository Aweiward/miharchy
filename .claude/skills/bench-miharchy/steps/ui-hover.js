  // ui-hover: the experiment behind the pane's follow rule. A scripted pointer crosses the grid; a sampler counts
  // how often the pane's target (root.paneTarget) and its loaded manga change, with miharchy.paneFollowsHover off and on.
  return [[0, function() {
    B.hook()
    B.settle(function() {
      var grid = B.libraryGrid()
      function cell(i) { return find(libraryView, function(c) { return c.modelData && c.index === i && c.current !== undefined }) }
      var sc = { target: 0, loads: 0 }, lastT = null, lastL = null, run = true
      function sample() {
        if (!run) return
        var t = root.paneTarget
        if (t !== lastT) { sc.target++; lastT = t }
        var d = root.paneDetail, l = d && d.detail ? d.detail.mangaId : null
        if (l !== lastL) { sc.loads++; lastL = l }
        B.later(15, sample)
      }
      sample()
      function hv(i) { var c = cell(i); if (c) hover(c) }
      function reset(cb) {
        grid.positionViewAtBeginning()
        hover(keyRoot, keyRoot.width - 4, 4)
        libraryView.reduce({ type: "point", index: 0 })
        B.later(900, function() { sc = { target: 0, loads: 0 }; lastT = root.paneTarget; var d = root.paneDetail; lastL = d && d.detail ? d.detail.mangaId : null; cb() })
      }
      function sweep(ids, gap, then) {
        var k = 0
        function step() { if (k >= ids.length) return then(); var c = cell(ids[k++]); if (c) hover(c); B.later(gap, step) }
        step()
      }
      var out = {}
      function scenarios(flag, done2) {
        var r = {}
        function snap(name, cb) { return function() { r[name] = { targetChanges: sc.target, loads: sc.loads, finalCursorManga: libraryView.manga[libraryView.cursor].id, paneManga: (root.paneDetail && root.paneDetail.detail) ? root.paneDetail.detail.mangaId : null }; cb() } }
        reset(function() {
          // 1. the pointer crosses 8 covers on its way to the pane, 70 ms per cover
          sweep([1, 2, 3, 4, 5, 6, 7, 8], 70, function() { hover(paneBox, 40, 300); B.later(700, snap("crossFast8", function() {
            reset(function() {
              // 2. the pointer lingers 450 ms on each of 4 covers (browsing)
              sweep([1, 2, 3, 4], 450, function() { B.later(500, snap("browse4", function() {
                reset(function() {
                  // 3. the pointer rests on a cover while the wheel scrolls the grid 5 notches
                  hv(2); B.later(700, function() {
                    sc = { target: 0, loads: 0 }; lastT = root.paneTarget
                    var k = 0
                    function notch() { if (k++ >= 5) return B.later(700, snap("wheelUnderStillPointer", function() {
                      reset(function() {
                        // 4. the pointer rests on cover 2, then the keyboard moves the cursor 2 covers right
                        hv(2); B.later(700, function() {
                          sc = { target: 0, loads: 0 }; lastT = root.paneTarget
                          key("l"); B.later(100, function() { key("l"); B.later(900, snap("keyAfterHover", function() { done2(r) })) })
                        })
                      })
                    }))
                    wheel(grid, -360, 100, 300); B.later(90, notch)
                    }
                    notch()
                  })
                })
              })) })
            })
          })) })
        })
      }
      function setFlag(v, cb) { paneStore.set([{ key: "paneFollowsHover", value: v }]); B.later(800, cb) }
      setFlag("off", function() { scenarios("off", function(a) { out.cursorOnly = a; setFlag("on", function() { scenarios("on", function(b) {
        out.followsHover = b; run = false; B.result("hover", out); B.later(300, done)
      }) }) }) })
    })
  }]]
