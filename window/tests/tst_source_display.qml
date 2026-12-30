import QtQuick
import QtTest
import "@WINDOW@"

// tests/source-display.test.js fills in the two marks and runs this file: the
// window's folder and its stand-in core.
Item {
  id: top
  width: 1280
  height: 800

  Component {
    id: browse
    BrowseView {
      anchors.fill: parent
      theme: Theme {}
      active: true
      config: ({ url: "@URL@" })
    }
  }

  TestCase {
    name: "SourceDisplay"
    when: windowShown

    function init() {
      top.width = 1280
    }

    function post(route, body) {
      var request = new XMLHttpRequest()
      request.open("POST", "@URL@/api/" + route, false)
      request.send(JSON.stringify(body || {}))
      return JSON.parse(request.responseText)
    }

    // The stored choices, and the request counts from zero.
    function reset(hide, display) {
      post("test.reset", { meta: { "miharchy.hideInLibrary": hide, "miharchy.sourceDisplay": display } })
    }

    function pages() { return post("test.counts").pages }
    function saves() { return post("test.counts").saves }

    // The count once it has stopped growing.
    function settled() {
      var last = -1
      while (pages() !== last) {
        last = pages()
        wait(250)
        verify(last < 40, "pages never stop: " + last)
      }
      return last
    }

    function find(from, test) {
      for (var i = 0; i < from.children.length; i++) {
        var c = from.children[i]
        if (!c.visible) continue
        var found = test(c) ? c : find(c, test)
        if (found) return found
      }
      return null
    }

    function press(view, label) {
      var item = find(view, function(i) { return i.text === label })
      verify(item, label)
      mouseClick(item)
    }

    function gridOf(view) {
      return find(view, function(i) { return i.searchField !== undefined })
    }

    function open(name) {
      var view = createTemporaryObject(browse, top)
      tryVerify(function() { return view.sourceRows.length > 0 })
      tryVerify(function() { return view.prefs.sourceDisplay === post("test.counts").display })
      view.sourceCursor = view.sourceRows.findIndex(function(s) { return s.name === name })
      view.run("sources.open")
      tryVerify(function() { return view.listing.state === "ok" })
      return view
    }

    // The cursor's manga, and that its cell is on the screen.
    function current(view) {
      var id = view.gridItems[view.gridCursor].id
      var cell = null
      tryVerify(function() {
        cell = find(gridOf(view), function(i) { return i.current === true && i.inLibrary !== undefined })
        return cell && cell.title === "Manga " + id
      })
      tryVerify(function() {
        var y = cell.mapToItem(top, 0, 0).y
        return y >= 0 && y + cell.height <= top.height
      }, 2000, "the cursor's cell shows")
      return id
    }

    function ids(view) {
      return view.gridItems.map(function(m) { return m.id })
    }

    // Down until the cursor is on the manga at index, a page at a time.
    function moveTo(view, index) {
      while (view.gridCursor < index) {
        view.run(view.gridItems.length > view.gridCursor + 1 ? "source.right" : "source.down")
        tryVerify(function() { return view.listing.state === "ok" })
      }
    }

    function test_display_and_hide() {
      reset("off", "comfortable")
      var view = open("S9")
      var grid = gridOf(view)
      moveTo(view, 22)
      tryVerify(function() { return view.gridItems.length >= 40 && view.listing.state === "ok" })
      compare(current(view), 23)
      compare(grid.columns, 7)

      press(view, "list")
      compare(grid.columns, 1)
      compare(current(view), 23)
      view.run("source.down")
      compare(current(view), 24)
      view.run("source.up")
      press(view, "compact")
      compare(grid.columns, 7)
      compare(current(view), 23)
      press(view, "comfortable")
      compare(current(view), 23)

      press(view, "[ ] hide in library")
      verify(view.gridItems.every(function(m) { return m.id % 3 !== 0 }))
      compare(ids(view), ids(view).slice().sort(function(a, b) { return a - b }))
      compare(current(view), 23)
      view.markInLibrary(23, true)
      compare(current(view), 25, "24 was hidden already")
      view.markInLibrary(23, false)
      compare(current(view), 25)
      press(view, "[x] hide in library")
      verify(ids(view).indexOf(24) !== -1)
      compare(current(view), 25)

      press(view, "[ ] hide in library")
      press(view, "list")
      wait(300)
      compare([post("test.counts").display, post("test.counts").hide], ["list", "on"], "both choices are in core's global meta")
      view.destroy()

      // A new window: the choices come back from core.
      view = open("S9")
      tryCompare(gridOf(view), "display", "list")
      compare(gridOf(view).columns, 1)
      verify(view.prefs.hideInLibrary === "on")
    }

    function test_hide_off_asks_only_near_the_end() {
      reset("off", "comfortable")
      var view = open("S6")
      compare(settled(), 1, "20 manga in 7 columns: the cursor is not near the end")
    }

    function test_hide_off_on_a_wide_window() {
      reset("off", "comfortable")
      top.width = 2400
      var view = open("S6")
      compare(settled(), 2, "two rows of 14 hold one page: the cursor is near its end")
    }

    function test_a_repeated_page_asks_once_more() {
      reset("off", "comfortable")
      var view = open("S7")
      compare(settled(), 2, "hide off")
      reset("on", "comfortable")
      view = open("S7")
      compare(settled(), 2, "hide on")
    }

    function test_the_burst_stops_after_three_pages() {
      reset("on", "comfortable")
      var view = open("S8")
      compare(settled(), 4, "the first page and three on its own")
      compare(view.gridItems.length, 0)
      verify(find(view, function(i) { return i.text === "Every manga here is in your library" }))
      var more = find(view, function(i) { return /load more/.test(i.text || "") })
      verify(more, "the notice says how to load more")

      view.run("source.retry")
      compare(settled(), 8, "r: a page and three more")
      mouseClick(find(view, function(i) { return /load more/.test(i.text || "") }))
      compare(settled(), 12, "a click")
      var grid = gridOf(view)
      mouseWheel(grid, grid.width / 2, grid.height / 2, 0, -120)
      compare(settled(), 16, "a scroll")
      press(view, "[x] hide in library")
      compare(view.gridItems.length, view.listing.items.length)
      compare(settled(), 16, "shown again: nothing to fetch")
    }

    function test_no_fetch_from_another_view() {
      reset("on", "comfortable")
      var view = open("S9")
      var before = settled()
      view.active = false
      view.gridItems.slice(0, 20).forEach(function(m) { view.markInLibrary(m.id, true) })
      compare(settled(), before)
    }

    function test_resize_keeps_the_cursor_on_screen() {
      reset("off", "comfortable")
      var view = open("S9")
      moveTo(view, 34)
      current(view)
      top.width = 480
      tryCompare(gridOf(view), "columns", 2)
      wait(200)
      current(view)
    }

    function test_the_active_mode_saves_nothing() {
      reset("off", "compact")
      var view = open("S9")
      press(view, "compact")
      wait(300)
      compare(saves(), 0)
      press(view, "list")
      wait(300)
      compare(saves(), 1)
    }

    // The controls wrap under the modes rather than cover them.
    function test_narrow() {
      reset("off", "comfortable")
      top.width = 480
      var view = open("S9")
      var filter = find(view, function(i) { return i.text === "F filter" })
      var hide = find(view, function(i) { return /hide in library/.test(i.text || "") })
      verify(hide.mapToItem(top, 0, 0).y >= filter.mapToItem(top, 0, 0).y + filter.height)
    }
  }
}
