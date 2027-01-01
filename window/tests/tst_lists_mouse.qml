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
    const id = Commands.dispatch({ palette: false, view: scope, editing: shown === "history" && history.editing ? "history" : shown === "categories" ? categories.editing && "categories" : "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
    if (id === null) return false
    ran.push(id)
    view.run(id)
    return true
  }

  Theme { id: look }

  // As Main: a click that reaches the pane's scope gives the keys to the view.
  property int pokes: 0
  property int menus: 0
  function poke(v) {
    pokes++
    if (/^manga/.test(v.keyScope)) v.keyScope = v === updates ? updates.scope : "history"
  }

  HistoryView {
    id: history
    onPoked: win.poke(history)
    onMenuRequested: win.menus++
    anchors.fill: parent
    theme: look
    visible: win.shown === "history"
    onKey: function(event) { event.accepted = win.handleKey(event) }
  }
  UpdatesView {
    id: updates
    onPoked: win.poke(updates)
    onMenuRequested: win.menus++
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

  // As Main's bar, under History.
  property bool waiting: false
  HintBar {
    id: bar
    theme: look
    x: 0
    anchors.bottom: parent.bottom
    z: 1
    visible: win.shown === "history"
    text: history.hint
    scope: "history"
    confirming: win.waiting
    commandOf: function(event) { return Commands.dispatch({ palette: false, view: "history", editing: "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers)) }
    onKey: function(event) { win.handleKey(event) }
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
      updates.filterOpen = false
      updates.updates = Updates.initial()
      history.editing = false
      categories.editing = ""
      updates.keyScope = Qt.binding(function() { return updates.scope })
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

    // Arrows, chips, toggles and Pause take every click.
    function test_aDoubleClickMovesTwice() {
      start("categories")
      onRow(2)
      twice(tip("Move up", row(2)))
      compare(count("categories.moveUp"), 2)

      start("downloads")
      onRow(2)
      twice(tip("Move up", row(2)))
      compare(count("downloads.moveUp"), 2)
    }

    function test_aDoubleClickTogglesTwice() {
      start("updates")
      onRow(2)
      twice(box(2))
      compare(count("updates.select"), 2)
      compare(updates.selected.join(), "")

      start("downloads")
      twice(control("downloads.toggle"))
      compare(count("downloads.toggle"), 2)
    }

    // The reload between the clicks, as core answers: not yet, included, excluded.
    function test_aTriStateChipReachesItsThirdState() {
      start("categories")
      const chip = control("categories.update", row(1))
      hover(chip)
      twice(chip)
      compare(count("categories.update"), 2)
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

    function select(n) {
      onRow(n)
      click(box(n))
      wait(interval())
      win.ran = []
    }

    // Finding 1: the open Filter panel takes no other button's command.
    function test_theFilterPanelBlocksTheButtons() {
      start("updates")
      select(1)
      updates.filterOpen = true
      wait(interval())
      // A button with no key under the filters runs on the view itself, not through key.
      let marked = 0
      const take = function() { marked++ }
      updates.mark.connect(take)
      click(control("updates.deleteDownload"))
      verify(!updates.armed, "delete")
      wait(interval())
      click(control("updates.markRead"))
      updates.mark.disconnect(take)
      compare(marked, 0, "mark")
      compare(win.ran.join(), "")
      // With no selection the toolbar shows instead of the bar.
      updates.selected = []
      wait(interval())
      click(control("updates.check"))
      verify(!updates.busy, "check")
      click(control("updates.filterClose"))
      verify(!updates.filterOpen, "Filter still closes")
    }

    // Finding 2: while the pane asks to remove its manga, a click only cancels.
    function test_theRemovingPaneTakesTheRowClick_data() {
      return ["history", "updates"].map(function(s) { return { tag: s, screen: s } })
    }
    function test_theRemovingPaneTakesTheRowClick(data) {
      start(data.screen)
      win.menus = 0
      win.view.keyScope = "manga-remove"
      mouseClick(row(2), 40, 20)
      wait(interval())
      win.view.keyScope = "manga-remove"
      mouseClick(row(2), 40, 20, Qt.RightButton)
      wait(interval())
      compare(win.menus, 0)
      compare(win.ran.join(), "")
      compare(data.screen === "history" ? history.cursor : updates.cursor, 0)
    }

    // Finding 9: the closed queue is not laid out, and still opens where it was.
    function test_aQueueThatChangedWhileClosedOpensInPlace() {
      start("downloads")
      const l = list()
      downloads.cursor = 30
      wait(100)
      const at = l.contentY - l.originY
      verify(at > 0)
      win.shown = "history"
      downloads.update({ type: "live", data: { state: "STOPPED", queue: range(39, download) } })
      win.shown = "downloads"
      wait(100)
      compare(l.contentY - l.originY, at)
    }

    // Finding 2: nor does the second press of that double click open the manga.
    function test_theRemovingPaneTakesADoubleClick_data() { return test_theRemovingPaneTakesTheRowClick_data() }
    function test_theRemovingPaneTakesADoubleClick(data) {
      start(data.screen)
      win.view.keyScope = "manga-remove"
      mouseDoubleClickSequence(row(2), 40, 20)
      wait(40)
      compare(win.ran.join(), "")
    }

    // A row's double click still opens its manga.
    function test_aDoubleClickOpens_data() { return test_theRemovingPaneTakesTheRowClick_data() }
    function test_aDoubleClickOpens(data) {
      start(data.screen)
      mouseDoubleClickSequence(row(2), 40, 20)
      wait(40)
      compare(win.ran.join(), data.screen + ".open")
    }

    // Finding 2: the tracker question keeps the pane's keys where they were.
    function test_theTrackerQuestionDoesNotPoke_data() { return test_theRemovingPaneTakesTheRowClick_data() }
    function test_theTrackerQuestionDoesNotPoke(data) {
      start(data.screen)
      win.view.keyScope = "track-ask"
      win.pokes = 0
      click(row(2), 40, 20)
      wait(interval())
      mouseClick(row(2), 40, 20, Qt.RightButton)
      wait(40)
      compare(win.pokes, 0)
    }

    function arm(screen) {
      start(screen)
      if (screen === "history") click(control("history.clear"))
      else if (screen === "categories") { onRow(1); click(control("categories.remove", row(1))) }
      else if (screen === "downloads") click(control("downloads.clear"))
      else { select(1); click(control("updates.deleteDownload")) }
    }
    function isArmed(screen) {
      return screen === "history" ? history.armed !== "" : screen === "categories" ? categories.armed !== -1 : screen === "downloads" ? downloads.armed : updates.armed
    }
    function screens() { return ["history", "updates", "categories", "downloads"].map(function(s) { return { tag: s, screen: s } }) }

    // Finding 3: a confirm does not wait behind an overlay or the focused pane.
    function test_aConfirmEndsWhenTheKeysLeave_data() { return screens() }
    function test_aConfirmEndsWhenTheKeysLeave(data) {
      arm(data.screen)
      verify(isArmed(data.screen), "asked")
      const keys = win.view.keyScope
      win.view.keyScope = "manga"
      win.view.keyScope = keys
      verify(!isArmed(data.screen))
    }

    // Finding 4: the second press on Keep does not run what comes back under it.
    function test_aDoubleClickOnKeepRunsNothing_data() { return screens() }
    function test_aDoubleClickOnKeepRunsNothing(data) {
      arm(data.screen)
      wait(interval())
      win.ran = []
      twice(named("Keep"))
      verify(!isArmed(data.screen), "kept")
      compare(win.ran.join(), "")
      compare(win.menus, 0)
    }

    // Finding 7: a confirm armed by keyboard takes Keep at once.
    function test_keepWorksAtOnceAfterAKey_data() { return screens() }
    function test_keepWorksAtOnceAfterAKey(data) {
      start(data.screen)
      if (data.screen === "updates") select(1)
      win.view.run({ history: "history.clear", updates: "updates.deleteDownload", categories: "categories.remove", downloads: "downloads.clear" }[data.screen])
      verify(isArmed(data.screen), "asked")
      wait(40)
      click(named("Keep"))
      verify(!isArmed(data.screen))
    }

    // Finding 7: the panel's own buttons stay put while the queue moves.
    function test_theQueuesHeaderTakesAClickRightAfterARow_data() {
      return ["downloads.toggle", "downloads.close"].map(function(id) { return { tag: id, id: id } })
    }
    function test_theQueuesHeaderTakesAClickRightAfterARow(data) {
      start("downloads")
      const b = data.id === "downloads.close" ? tip("Close") : control(data.id)
      hover(b)
      downloads.update({ type: "live", data: { state: "STOPPED", queue: range(39, download) } })
      mouseClick(b)
      wait(40)
      compare(count(data.id), 1)
      downloads.open = Qt.binding(function() { return win.shown === "downloads" })
    }

    // Finding 6: the second press on Save or Cancel reaches nothing under it.
    function test_aDoubleClickOnSaveTogglesNoChip() {
      win.width = 936
      start("categories")
      onRow(0)
      click(control("categories.rename", row(0)))
      compare(categories.editing, "rename")
      wait(interval())
      win.ran = []
      twice(tip("Save"))
      compare(categories.editing, "")
      compare(win.ran.filter(function(r) { return r !== "categories.commit" }).join(), "")
      win.width = 1200
    }
    function test_aDoubleClickOnKeepTheSearchClosesIt_data() {
      return [{ tag: "save", tip: "Keep the search" }, { tag: "cancel", tip: "Cancel" }]
    }
    function test_aDoubleClickOnKeepTheSearchClosesIt(data) {
      start("history")
      click(all(win.view, function(i) { return i.placeholder === "Search history" }, [])[0], 40)
      verify(history.editing)
      wait(interval())
      twice(tip(data.tip))
      verify(!history.editing)
    }

    // Finding 8: a click with no hover first still lands on the row.
    function test_aClickWithoutAHoverMovesTheCursor_data() { return test_theRemovingPaneTakesTheRowClick_data() }
    function test_aClickWithoutAHoverMovesTheCursor(data) {
      start(data.screen)
      const r = row(3)
      mouseClick(r, r.width - 40, r.height / 2)
      wait(40)
      compare(data.screen === "history" ? history.cursor : updates.cursor, 3)
    }

    // Finding 9: nothing asks what could be deleted while no bar shows it.
    function test_noSelectionAsksNothingOfTheQueue() {
      start("updates")
      verify(!updates.deletable)
      select(1)
      verify(updates.deletable)
    }

    // Finding 10: one ring at a time.
    function test_theRingGoesQuiet() {
      start("updates")
      updates.filterOpen = true
      compare(String(updates.ring), String(look.cursorIdle), "filter panel")
      start("history")
      history.editing = true
      compare(String(history.ring), String(look.cursorIdle), "search field")
      history.editing = false
      start("downloads")
      downloads.keyScope = "menu"
      wait(40)
      const lit = all(win.view, function(i) { return i.border !== undefined && i.border.width > 0 && String(i.border.color) === String(look.accent) && i.height > 40 }, [])
      compare(lit.length, 0, "menu open")
    }

    // Finding 11: the confirm stays in the room kept for it.
    function test_theConfirmStaysInItsColumn() {
      start("categories")
      onRow(1)
      const chip = control("categories.hide", row(1)), was = chip.mapToItem(win, 0, 0).x
      arm("categories")
      compare(control("categories.hide", row(1)).mapToItem(win, 0, 0).x, was)
      const keep = named("Keep")
      const confirm = keep.parent
      verify(confirm.x >= 0, "x " + confirm.x)
    }

    // Finding 5: Main owns the menu, so the queue asks for it.
    function test_sortAsksMainForTheMenu() {
      start("downloads")
      let asked = []
      verify(downloads.toolMenuRequested, "the signal")
      const take = function(kind) { asked.push(kind) }
      downloads.toolMenuRequested.connect(take)
      click(named("Sort"))
      downloads.toolMenuRequested.disconnect(take)
      compare(asked.join(), "downloadSort")
    }

    function cap(from, keys) { return all(from, function(i) { return i.keys === keys && i.clickable === true }, [])[0] }

    function test_aDoubleClickOnTheQueuesCancelAllKeyCancelsNothing() {
      start("downloads")
      twice(cap(win.view, "X"))
      verify(downloads.armed, "the confirm shows")
      compare(count("downloads.clear"), 1)
    }

    function test_aDoubleClickOnTheQueuesTakeOutKeyTakesOneOut() {
      start("downloads")
      twice(cap(win.view, "x"))
      compare(count("downloads.dequeue"), 1)
    }

    function test_aDoubleClickOnTheMainBarsClearKeyClearsNothing() {
      start("history")
      twice(cap(bar, "X"))
      compare(history.armed, "clear", "the confirm shows")
      compare(count("history.clear"), 1)
      // The second press, after the confirm showed.
      wait(interval())
      click(cap(bar, "X"))
      compare(count("history.clear"), 2)
    }

    function test_aDoubleClickOnTheMainBarsRemoveKeyRemovesNothing() {
      start("history")
      twice(cap(bar, "x"))
      compare(history.armed, "1", "the confirm shows")
      compare(count("history.remove"), 1)
    }

    // Enter answers Settings' and Migrate's confirms; any other key takes every click.
    function test_onTheMainBarEnterIsAOneShotOnlyWhileAConfirmWaits_data() {
      return [{ tag: "waiting", waiting: true, runs: 1 }, { tag: "not waiting", waiting: false, runs: 2 }]
    }
    function test_onTheMainBarEnterIsAOneShotOnlyWhileAConfirmWaits(data) {
      start("history")
      win.waiting = data.waiting
      twice(cap(bar, "enter"))
      compare(count("history.open"), data.runs)
      win.waiting = false
    }
  }
}
