import QtQuick
import QtTest
import "@WINDOW@"
import "@WINDOW@/Commands.js" as Commands

// tests/manga-mouse.test.js fills in the two marks and runs this file: the
// window's folder and its stand-in core, which records what writes it gets.
// onKey stands in for Main.qml's key path, onCommand for runFromPointer.
Item {
  id: win
  width: 1200
  height: 800
  property var ran: []
  property var menus: []

  function run(id) {
    ran.push(id)
    detail.run(id)
  }

  MangaDetail {
    id: detail
    width: parent.width
    height: parent.height
    theme: Theme {}
    config: ({ url: "@URL@" })
    categories: [{ id: 1, name: "Reading" }, { id: 2, name: "Later" }]
    onKey: function(event) {
      const id = Commands.dispatch({ palette: false, view: detail.ownScope, editing: detail.editing ? "manga" : "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
      if (id !== null) win.run(id)
    }
    onCommand: function(id) { win.run(id) }
    onToolMenuRequested: function(kind) { win.menus.push(kind) }
    onMenuRequested: win.menus.push("chapter")
  }

  TestCase {
    name: "MangaMouse"
    when: windowShown

    function log() {
      const xhr = new XMLHttpRequest()
      xhr.open("POST", "@URL@/api/test.log", false)
      xhr.send("{}")
      return JSON.parse(xhr.responseText).log
    }

    function find(from, test) {
      for (let i = 0; i < from.children.length; i++) {
        const item = from.children[i]
        if (!item.visible) continue
        if (test(item)) return item
        const inside = find(item, test)
        if (inside) return inside
      }
      return null
    }
    function control(command, from) { return find(from || detail, function(i) { return i.command === command && i.tipText !== undefined }) }
    function row(n) { return detail.chapterList.itemAtIndex(n) }
    // The pointer comes first, as a row's controls show under it.
    function press(command, n) {
      if (n !== undefined) mouseMove(row(n), 200, 20)
      wait(30)
      const item = control(command, n === undefined ? detail : row(n))
      verify(item, command + " shows")
      mouseClick(item)
      wait(30)
    }
    function settle() { wait(Application.styleHints.mouseDoubleClickInterval + 50) }

    function init() {
      win.width = 1200
      win.height = 800
      detail.pane = false
      detail.close()
      detail.openManga(1, false)
      tryVerify(function() { return detail.detail && detail.detail.state === "ok" && detail.shown.length === 10 }, 5000)
      mouseMove(win, 1, 1)
      wait(100)
      log()
      win.ran = []
      win.menus = []
    }

    function test_a_button_runs_its_key_data() {
      const page = ["resume", "library", "categories", "downloads", "notes", "select", "options", "track", "refresh", "openWeb", "copyLink"]
      return page.map(function(id) { return { tag: "page " + id, id: "manga." + id, pane: false } })
        .concat(page.map(function(id) { return { tag: "pane " + id, id: "manga." + id, pane: true } }), [{ tag: "back", id: "manga.back", pane: false }, { tag: "full page", id: "library.open", pane: true }])
    }
    function test_a_button_runs_its_key(data) {
      detail.pane = data.pane
      win.width = data.pane ? 320 : 1200
      wait(50)
      press(data.id)
      compare(win.ran, [data.id])
    }

    function test_a_row_acts_on_itself() {
      press("manga.bookmark", 2)
      compare(detail.cursor, 2)
      press("manga.download", 3)
      compare(detail.cursor, 3)
      compare(win.ran, ["manga.bookmark", "manga.download"])
      const sent = log()
      compare(sent[0].route, "download.enqueue")
      compare(sent[0].body.ids, [detail.shown[3].id])
    }

    // Chapter 100, shown last, is the one on disk.
    function test_a_delete_waits_for_its_confirm() {
      win.height = 1100
      wait(50)
      mouseMove(row(9), 200, 20)
      wait(30)
      mouseDoubleClickSequence(control("manga.deleteDownload", row(9)))
      settle()
      compare(log(), [])
      detail.disarm()
      press("manga.deleteDownload", 9)
      compare(detail.deleting, [100])
      // The strip shows; too soon after the first press it answers nothing.
      mouseClick(control("manga.deleteDownload"))
      wait(30)
      compare(detail.deleting, [100])
      settle()
      press("manga.disarm")
      compare(detail.deleting, null)
      compare(log(), [])
      press("manga.deleteDownload", 9)
      settle()
      mouseClick(control("manga.deleteDownload"))
      tryVerify(function() { return detail.deleting === null })
      wait(200)
      compare(log().map(function(w) { return w.route + " " + w.body.ids }), ["download.delete 100"])
    }

    function test_a_remove_waits_for_its_confirm() {
      press("manga.library")
      verify(detail.removing)
      mouseClick(find(detail, function(i) { return i.command === "manga.library" && i.variant === "danger" }))
      verify(detail.removing, "a press too soon answers nothing")
      settle()
      mouseClick(control("manga.disarm"))
      verify(!detail.removing)
      compare(log(), [])
      press("manga.library")
      settle()
      mouseClick(control("manga.removeWithDownloads"))
      tryVerify(function() { return !detail.manga.inLibrary }, 5000)
      compare(log().map(function(w) { return w.route }), ["download.delete", "manga.update"])
    }

    function check(n) {
      mouseMove(row(n), 200, 20)
      wait(30)
      mouseClick(find(row(n), function(i) { return i.tip === "Select" || i.tip === "Deselect" }))
      wait(30)
    }
    function test_check_boxes_select() {
      check(1)
      compare(win.ran, ["manga.select"])
      check(4)
      check(3)
      compare(detail.markedChapters().map(function(c) { return detail.shown.indexOf(c) }), [1, 3, 4])
      check(3)
      press("manga.markRead")
      compare(win.ran, ["manga.select", "manga.markRead"])
      verify(!detail.selecting)
      check(2)
      check(2)
      verify(!detail.selecting)
    }

    function test_one_click_in_a_panel() {
      const option = function(n) { return find(detail, function(i) { return i.mark !== undefined && i.index === n || i.mark !== undefined && i.parent && i.parent.index === n }) }
      press("manga.options")
      mouseClick(option(1))
      compare(detail.optionsCursor, 1)
      press("manga.optionsClose")
      press("manga.categories")
      mouseClick(option(1))
      compare(detail.pickCursor, 1)
      press("manga.categoriesClose")
      press("manga.downloads")
      mouseClick(option(5))
      verify(detail.counting)
      wait(30)
      const cancel = find(detail, function(i) { return i.text === "Cancel" && i.tipText !== undefined })
      mouseClick(cancel)
      verify(!detail.counting)
      press("manga.downloadsClose")
      compare(win.ran, ["manga.options", "manga.optionsChoose", "manga.optionsClose", "manga.categories", "manga.categoryToggle", "manga.categoriesClose", "manga.downloads", "manga.downloadsChoose", "manga.cancel", "manga.downloadsClose"])
      compare(detail.panel, "")
    }

    function test_the_menus() {
      mouseClick(find(detail, function(i) { return i.icon === "more" }))
      mouseMove(row(2), 200, 20)
      wait(30)
      mouseClick(find(row(2), function(i) { return i.icon === "more" }))
      compare(win.menus, ["manga", "chapter"])
      compare(detail.cursor, 2)
    }

    function test_the_chapters_keep_five_rows_data() {
      return [[1200, 800, false], [936, 640, false], [936, 430, false], [320, 430, true], [320, 390, true]].map(function(s) { return { tag: s.join(" "), width: s[0], height: s[1], pane: s[2] } })
    }
    function test_the_chapters_keep_five_rows(data) {
      detail.pane = data.pane
      win.width = data.width
      win.height = data.height
      wait(100)
      const list = detail.chapterList
      verify(list.height >= 5 * row(0).height, list.height + " for rows of " + row(0).height)
      verify(list.mapToItem(detail, 0, list.height).y <= detail.height + 0.5)
      const resume = control("manga.resume")
      verify(resume.mapToItem(detail, 0, resume.height).y < detail.height)
      for (let i = 0; i < 4; i++) detail.run("manga.down")
      wait(200)
      verify(row(4).y + row(4).height - list.contentY <= list.height + 0.5)
    }
  }
}
