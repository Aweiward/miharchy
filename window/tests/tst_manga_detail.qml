import QtQuick
import QtTest
import "@WINDOW@"
import "@WINDOW@/Chapters.js" as Chapters

// tests/manga-detail.test.js fills in the two marks and runs this file: the
// window's folder and its stand-in core, which records what writes it gets.
Item {
  width: 800
  height: 600

  Item {
    id: host
    width: parent.width
    height: parent.height

    MangaDetail {
      id: detail
      anchors.fill: parent
      theme: Theme {}
      config: ({ url: "@URL@" })
    }
  }

  SignalSpy { id: menu; target: detail; signalName: "menuRequested" }

  TestCase {
    name: "MangaDetail"
    when: windowShown

    function ask(route, body) {
      var xhr = new XMLHttpRequest()
      xhr.open("POST", "@URL@/api/test." + route, false)
      xhr.send(JSON.stringify(body || {}))
      return JSON.parse(xhr.responseText)
    }
    function mode(m) { ask("mode", m) }
    // The writes since the last call.
    function writes() { return ask("log").log }
    function routes() { return writes().map(function(w) { return w.route }).join(" ") }

    function load(id) {
      detail.openManga(id, false)
      tryVerify(function() { return detail.detail && detail.detail.mangaId === id && detail.detail.state === "ok" && detail.shown.length > 0 }, 5000)
      wait(100)
    }

    function init() {
      host.height = 600
      host.visible = true
      detail.pane = false
      detail.focused = false
      mode({})
      detail.close()
      load(1)
      writes()
      menu.clear()
    }

    function find(item, wanted) {
      if (wanted(item)) return item
      for (var i = 0; i < item.children.length; i++) {
        var found = find(item.children[i], wanted)
        if (found) return found
      }
      return null
    }
    function list() { return find(detail, function(i) { return i.visible && i.headerItem !== undefined && i.model && i.model.length === detail.shown.length }) }
    function chapterRow(n) {
      var view = list()
      view.forceLayout()
      return view.itemAtIndex(n)
    }
    function bar(row) { return find(row, function(i) { return i !== row && i.visible && i.color !== undefined && i.text === undefined && i.width > 0 && i.width < 8 && i.height === row.height }) }
    function description() { return find(detail, function(i) { return i.maximumLineCount !== undefined && i.text === detail.manga.description && i.visible }) }

    function arm() {
      detail.run("manga.library")
      verify(detail.removing)
    }

    function test_download_while_armed_removes_nothing() {
      arm()
      detail.run("manga.download")
      wait(300)
      verify(!detail.removing)
      compare(routes(), "")
    }

    function test_armed_remove_ends_on_pane_focus_loss() {
      detail.pane = true
      detail.focused = true
      arm()
      detail.focused = false
      verify(!detail.removing)
    }

    function test_armed_remove_ends_on_hide() {
      arm()
      host.visible = false
      verify(!detail.removing)
    }

    function test_armed_remove_ends_on_a_click() {
      arm()
      mouseClick(detail, 400, 500)
      verify(!detail.removing)
      compare(routes(), "")
    }

    function test_armed_remove_ends_on_a_right_click_and_no_menu_opens() {
      var row = chapterRow(1)
      arm()
      mouseClick(row, 100, row.height / 2, Qt.RightButton)
      verify(!detail.removing)
      compare(menu.count, 0)
    }

    function test_armed_remove_confirms() {
      arm()
      detail.run("manga.library")
      tryVerify(function() { return !detail.manga.inLibrary }, 5000)
      compare(routes(), "manga.update")
    }

    function test_armed_remove_with_downloads() {
      arm()
      detail.run("manga.removeWithDownloads")
      tryVerify(function() { return !detail.manga.inLibrary }, 5000)
      compare(routes(), "download.delete manga.update")
    }

    // The first chapter of manga 1 is the downloaded one, shown last.
    function armDelete() {
      for (var i = 0; i < detail.shown.length; i++) if (detail.shown[i].id === 100) detail.cursor = i
      detail.run("manga.deleteDownload")
      wait(300)
      compare(routes(), "", "one x deletes nothing")
    }

    function test_x_deletes_a_download_on_the_second_press() {
      armDelete()
      verify(detail.hint.indexOf("x again to delete the download") === 0, detail.hint)
      detail.run("manga.deleteDownload")
      tryVerify(function() { return detail.deleting === null })
      wait(300)
      var sent = writes()
      compare(sent.length, 1)
      compare(sent[0].route, "download.delete")
      compare(sent[0].body.ids, [100])
    }

    // a and d confirm the library remove, which shares the scope.
    function test_any_other_command_keeps_the_download_data() {
      return ["manga.disarm", "manga.library", "manga.removeWithDownloads", "manga.down"].map(function(id) { return { tag: id } })
    }

    function test_any_other_command_keeps_the_download(data) {
      armDelete()
      detail.run(data.tag)
      wait(300)
      compare(routes(), "")
      verify(detail.manga.inLibrary)
      detail.run("manga.deleteDownload")
      wait(300)
      compare(routes(), "", "x arms again")
    }

    function test_x_keeps_the_manga_an_armed_remove_asks_about() {
      arm()
      detail.run("manga.deleteDownload")
      wait(300)
      verify(!detail.removing)
      compare(routes(), "")
    }

    function test_an_armed_delete_ends_on_a_click_the_focus_and_the_next_manga() {
      armDelete()
      mouseClick(detail, 400, 500)
      compare(detail.deleting, null)
      detail.focused = true
      armDelete()
      detail.focused = false
      compare(detail.deleting, null)
      armDelete()
      load(2)
      compare(detail.deleting, null)
      compare(routes(), "")
    }

    function test_x_arms_nothing_with_no_download() {
      detail.cursor = 0
      detail.run("manga.deleteDownload")
      compare(detail.deleting, null)
    }

    function test_remove_keeps_the_manga_when_delete_fails() {
      mode({ failDelete: true })
      detail.removeFromLibrary(true)
      tryVerify(function() { return detail.detail.libraryError === "disk full" }, 5000)
      wait(200)
      compare(routes(), "download.delete")
      verify(detail.manga.inLibrary)
    }

    function test_remove_never_touches_the_next_manga() {
      mode({ slowDelete: true })
      detail.removeFromLibrary(true)
      load(2)
      wait(800)
      compare(routes(), "download.delete")
    }

    function test_reset_clears_the_manga_choices() {
      detail.resetChapterPrefs()
      tryVerify(function() { return detail.optionsNote === "Reset to the defaults" }, 5000)
      wait(200)
      var made = writes()
      compare(made.map(function(w) { return w.route }).join(" "), "meta.delete")
      compare(made[0].body.owners[0], 1)
    }

    function test_reset_never_touches_the_next_manga() {
      mode({ slowMeta: true })
      detail.resetChapterPrefs()
      detail.openManga(2, false)
      wait(1500)
      compare(routes(), "")
    }

    function test_reset_changes_nothing_on_an_error() {
      mode({ failMeta: true })
      detail.resetChapterPrefs()
      tryVerify(function() { return detail.optionsNote === "no meta" }, 5000)
      wait(200)
      compare(routes(), "")
    }

    function test_selected_rows_have_a_bar_and_the_cursor_a_background() {
      detail.run("manga.selectAll")
      verify(bar(chapterRow(1)), "a selected row has the accent bar")
      verify(!Qt.colorEqual(chapterRow(0).color, chapterRow(1).color), "the cursor row differs from a selected one")
      verify(detail.hint.indexOf("j k move") === 0, detail.hint)
      detail.run("manga.selectEnd")
      verify(!bar(chapterRow(1)))
      detail.run("manga.select")
      verify(detail.hint.indexOf("j k extend") === 0, detail.hint)
    }

    function test_selection_anchor_stays_in_the_list() {
      for (var i = 0; i < 9; i++) detail.run("manga.down")
      detail.run("manga.select")
      compare(detail.anchor, detail.shown.length - 1)
      detail.detail = Object.assign({}, detail.detail, { chapters: detail.detail.chapters.slice(0, 2) })
      compare(detail.anchor, 1)
      detail.detail = Object.assign({}, detail.detail, { chapters: [] })
      verify(!detail.selecting)
    }

    function test_options_cursor_stays_on_a_row() {
      detail.optionsCursor = 99
      detail.optionsOpen = true
      detail.run("manga.optionsChoose")
      detail.optionsOpen = false
      detail.run("manga.options")
      verify(detail.optionsCursor < detail.optionRows.length)
      detail.optionsOpen = false
    }

    function test_a_long_description_leaves_the_chapters_in_view() {
      host.height = 420
      var text = description()
      verify(text, "the description shows")
      mouseClick(text, 5, 5)
      verify(detail.descOpen)
      wait(100)
      var box = text.parent.parent.contentHeight === undefined ? text : text.parent.parent
      verify(box.height <= detail.height * 0.35 + 1, "capped, " + box.height)
      var chapters = list()
      var top = chapters.mapToItem(detail, 0, 0).y
      verify(chapters.height > 50 && top + chapters.height <= detail.height + 1, "chapters " + top + " " + chapters.height)
    }

    function test_an_empty_or_short_description_takes_no_clicks() {
      load(2)
      verify(!find(detail, function(i) { return i.maximumLineCount === 6 && i.visible }))
      load(3)
      var text = description()
      var area = find(text, function(i) { return i.cursorShape !== undefined })
      verify(!area.enabled)
      compare(area.cursorShape, Qt.ArrowCursor)
      mouseClick(text, 5, 5)
      verify(!detail.descOpen)
      load(1)
      area = find(description(), function(i) { return i.cursorShape !== undefined })
      verify(area.enabled)
      compare(area.cursorShape, Qt.PointingHandCursor)
    }

    // The same list and order as chapters.test.js, in QML's engine.
    function test_alphabet_sort_of_mixed_names() {
      var names = ["Extra", "Vol.10 Ch.1", "Ch.71", "Ch.70.5 - B", "Vol.9 Ch.47", "Ch.70 - A", "extra: After", "Ch.7", "Omake"]
      var list = names.map(function(name, i) { return { id: i, sourceOrder: i, name: name, read: false } })
      var sorted = Chapters.apply(list, { chapterFilterUnread: "off", chapterFilterDownloaded: "off", chapterFilterBookmarked: "off", chapterSort: "alphabet", chapterSortDirection: "asc" })
      compare(sorted.map(function(c) { return c.name }).join("|"), "Ch.7|Ch.70 - A|Ch.70.5 - B|Ch.71|Extra|extra: After|Omake|Vol.9 Ch.47|Vol.10 Ch.1")
    }

    function test_alphabet_sort_counts_numbers() {
      load(2)
      tryVerify(function() { return detail.prefs.chapterSort === "alphabet" }, 5000)
      compare(detail.shown.map(function(c) { return c.name }).join(","), "chapter 1,Chapter 2,Chàpter 3,Chapter 4,Chapter 5,Chapter 6,Chapter 7,Chapter 8,Chapter 9,Chapter 10,Chapter 11,Chapter 12")
    }
  }
}
