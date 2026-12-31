import QtQuick
import QtTest
import ".."
import "../Commands.js" as Commands
import "../History.js" as History
import "../Updates.js" as Updates

// The mouse on the five list screens: one click never removes, a double click
// runs once, nothing armed outlives its screen or its row, and a click keeps
// the list's place. tests/lists-mouse.test.js runs this file. Nothing listens
// at the config's address: a send only counts.
Item {
  id: win
  width: 1200
  height: 700

  property var ran: []
  property string shown: "history"
  readonly property var view: ({ history: history, updates: updates, categories: categories, downloads: downloads })[shown]
  readonly property var config: ({ url: "http://127.0.0.1:9", secret: "" })

  function handleKey(event) {
    const scope = shown === "updates" ? updates.scope : shown
    const id = Commands.dispatch({ palette: false, view: scope, editing: "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
    if (id === null) return false
    ran.push(id)
    view.run(id)
    return true
  }

  Theme { id: look }

  HistoryView {
    id: history
    anchors.fill: parent
    theme: look
    visible: win.shown === "history"
    onKey: function(event) { event.accepted = win.handleKey(event) }
  }
  UpdatesView {
    id: updates
    anchors.fill: parent
    theme: look
    visible: win.shown === "updates"
    onKey: function(event) { event.accepted = win.handleKey(event) }
  }
  CategoriesView {
    id: categories
    anchors.fill: parent
    theme: look
    visible: win.shown === "categories"
    onKey: function(event) { event.accepted = win.handleKey(event) }
  }
  DownloadsView {
    id: downloads
    anchors.fill: parent
    theme: look
    open: win.shown === "downloads"
    onKey: function(event) { event.accepted = win.handleKey(event) }
  }

  // TestCase has no late second press of a double click.
  TestEvent { id: events }

  TestCase {
    name: "ListsMouse"
    when: windowShown

    function all(from, test, found) {
      for (let i = 0; i < from.children.length; i++) {
        const item = from.children[i]
        if (!item.visible) continue
        if (test(item)) found.push(item)
        all(item, test, found)
      }
      return found
    }
    function control(id, from) { return all(from || win.view, function(i) { return i.command === id && i.tipText !== undefined }, [])[0] || null }
    function named(text) { return all(win.view, function(i) { return i.text === text && i.tipText !== undefined }, [])[0] || null }
    function tip(text, from) { return all(from || win.view, function(i) { return i.tipText === text }, [])[0] || null }
    function row(n) { return all(win.view, function(i) { return i.modelData !== undefined && i.index === n && i.current !== undefined }, [])[0] || null }
    function box(n) { return all(row(n), function(i) { return i.mark === "check" }, [])[0] || null }
    function list() { return all(win.view, function(i) { return i.contentY !== undefined && i.count !== undefined }, [])[0] }
    function interval() { return Application.styleHints.mouseDoubleClickInterval + 50 }
    function count(id) { return win.ran.filter(function(r) { return r === id }).length }

    function hover(item, x, y) {
      verify(item, "the control shows")
      mouseMove(item, x === undefined ? item.width / 2 : x, y === undefined ? item.height / 2 : y)
      wait(20)
    }
    function click(item, x, y) {
      hover(item, x, y)
      mouseClick(item, x === undefined ? item.width / 2 : x, y === undefined ? item.height / 2 : y)
      wait(40)
    }
    // Two presses where the pointer is, as a hand does: whatever is there the
    // second time gets the second one.
    function twice(item) {
      hover(item)
      const at = item.mapToItem(win, item.width / 2, item.height / 2)
      mouseClick(win, at.x, at.y)
      wait(30)
      events.mouseClick(win, at.x, at.y, Qt.LeftButton, Qt.NoModifier, -1)
      wait(40)
    }
    // A row's own controls show under the pointer.
    function onRow(n) { hover(row(n), 40, 20) }

    function entry(n) { return { mangaId: n, title: "Manga " + n, cover: "", chapterId: 100 + n, chapter: "Ch. 1", page: 0, pages: 1, read: false, at: 1000000 - n } }
    function update(n) { return { id: n, mangaId: 200 + n, title: "Manga " + n, cover: "", chapter: "Ch. " + n, date: "", header: "", read: false, lastPage: 0, bookmarked: false, downloaded: true } }
    function category(n) { return { id: n, name: "Category " + n } }
    function download(n) { return { state: "QUEUED", progress: 0, tries: 0, error: null, chapter: { id: n, name: "Ch. " + n, mangaId: 5, chapterNumber: n, uploadDate: 1000 - n }, manga: { id: 5, title: "Manga", source: { id: "7", name: "Source" } } } }
    function range(n, make) { return Array.from({ length: n }, function(_, i) { return make(i + 1) }) }

    function fill(screen) {
      win.shown = screen
      if (screen === "history") {
        history.history = { state: "ok", message: "", entries: range(40, entry) }
        history.cursor = 0
      } else if (screen === "updates") {
        const u = Updates.initial()
        u.state = "ok"
        u.rows = range(40, update)
        updates.updates = u
        updates.cursorId = 1
      } else if (screen === "categories") {
        categories.categories = range(30, category)
        categories.cursorId = 1
      } else {
        downloads.update({ type: "live", data: { state: "STOPPED", queue: range(40, download) } })
        downloads.cursor = 0
      }
    }

    function initTestCase() {
      history.config = updates.config = categories.config = downloads.config = win.config
    }
    function start(screen) {
      history.armed = ""
      history.query = ""
      updates.armed = false
      updates.selected = []
      categories.armed = -1
      downloads.armed = false
      history.keyScope = "history"
      categories.keyScope = "categories"
      downloads.keyScope = "downloads"
      fill(screen)
      const l = list()
      l.forceLayout()
      l.positionViewAtBeginning()
      mouseMove(win, 1, win.height - 1)
      wait(interval())
      win.ran = []
    }

    // Each two-press remove: [screen, command, the button that arms it, is it armed]
    function removes() {
      return [
        { tag: "clear history", screen: "history", command: "history.clear", button: function() { return control("history.clear") }, armed: function() { return history.armed === "clear" } },
        { tag: "history row", screen: "history", command: "history.remove", button: function() { onRow(1); return control("history.remove", row(1)) }, armed: function() { return history.armed === "2" } },
        { tag: "category", screen: "categories", command: "categories.remove", button: function() { onRow(1); return control("categories.remove", row(1)) }, armed: function() { return categories.armed === 2 } },
        { tag: "cancel all", screen: "downloads", command: "downloads.clear", button: function() { return control("downloads.clear") }, armed: function() { return downloads.armed } }
      ]
    }

    function test_oneClickOnlyArms_data() { return removes() }
    function test_oneClickOnlyArms(data) {
      start(data.screen)
      click(data.button())
      verify(data.armed(), "asked")
      compare(count(data.command), 1)
    }

    function test_aDoubleClickOnlyArms_data() { return test_oneClickOnlyArms_data() }
    function test_aDoubleClickOnlyArms(data) {
      start(data.screen)
      twice(data.button())
      verify(data.armed(), "still asking")
      compare(count(data.command), 1)
    }

    function test_deleteDownloadsAsks() {
      start("updates")
      onRow(1)
      click(box(1))
      wait(interval())
      twice(control("updates.deleteDownload"))
      verify(updates.armed, "asked")
      compare(count("updates.deleteDownload"), 1)
      wait(interval())
      click(named("Keep"))
      verify(!updates.armed, "kept")
    }

    function test_whatWasAskedDoesNotStay() {
      start("history")
      click(control("history.clear"))
      history.query = "Manga 1"
      compare(history.armed, "", "another search")

      start("updates")
      onRow(1)
      click(box(1))
      wait(interval())
      click(control("updates.deleteDownload"))
      verify(updates.armed)
      updates.selected = [2, 3]
      verify(!updates.armed, "other rows are chosen")

      start("categories")
      onRow(1)
      click(control("categories.remove", row(1)))
      win.shown = "history"
      compare(categories.armed, -1, "the categories closed")

      start("downloads")
      click(control("downloads.clear"))
      win.shown = "history"
      verify(!downloads.armed, "the queue closed")
    }

    function test_aDoubleClickMovesOnce() {
      start("categories")
      onRow(2)
      twice(tip("Move up", row(2)))
      compare(count("categories.moveUp"), 1)

      start("downloads")
      onRow(2)
      twice(tip("Move up", row(2)))
      compare(count("downloads.moveUp"), 1)
    }

    function test_aDoubleClickChecksOnce() {
      start("updates")
      onRow(2)
      twice(box(2))
      compare(updates.selected.join(), "3")
    }

    // The tracker question, or the pane or a menu, has the keys.
    function test_aClickWithoutTheKeys_data() {
      return ["history", "updates", "categories", "downloads"].map(function(s) { return { tag: s, screen: s } })
    }
    function test_aClickWithoutTheKeys(data) {
      start(data.screen)
      const keys = win.view.keyScope
      win.view.keyScope = "track-ask"
      const buttons = all(win.view, function(i) { return i.command !== undefined && i.tipText !== undefined && i.width > 0 }, [])
      verify(buttons.length)
      for (let i = 0; i < buttons.length; i++) if (buttons[i].visible) click(buttons[i])
      click(row(3), 40, 20)
      // The queue's own key hints too.
      const hints = all(win.view, function(i) { return i.keys !== undefined && i.clickable === true }, [])
      if (data.screen === "downloads") verify(hints.length, "the hints show")
      hints.forEach(function(h) { click(h) })
      compare(win.ran.join(), "")
      win.view.keyScope = keys
    }

    function test_aClickKeepsTheListsPlace_data() { return test_aClickWithoutTheKeys_data() }
    function test_aClickKeepsTheListsPlace(data) {
      start(data.screen)
      const l = list()
      l.contentY = l.originY + 400
      wait(50)
      const at = l.contentY - l.originY
      let n = 0
      while (!row(n) || row(n).mapToItem(l, 0, 0).y < 10) n++
      click(row(n + 1), 40, 20)
      compare(l.contentY - l.originY, at)
      compare(win.ran.join(), "")
    }

    // A sort, and a row that left: the list stays where it was.
    function test_aNewQueueKeepsTheListsPlace() {
      start("downloads")
      const l = list()
      l.contentY = l.originY + 400
      wait(50)
      downloads.update({ type: "live", data: { state: "STOPPED", queue: range(40, download).reverse() } })
      wait(50)
      compare(l.contentY - l.originY, 400, "sorted")
      downloads.update({ type: "live", data: { state: "STOPPED", queue: range(39, download).reverse() } })
      wait(50)
      compare(l.contentY - l.originY, 400, "one less")
    }
  }
}
