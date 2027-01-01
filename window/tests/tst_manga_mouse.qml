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

  Theme { id: bigTheme; userShell: ({ "font.base-size": "16" }) }

  // The tracking panel, on trackers made here; it asks core nothing.
  TrackPanel {
    id: tracking
    anchors.top: parent.top
    anchors.right: parent.right
    width: 520
    theme: Theme {}
    keyScope: picking ? "manga-track-pick" : "manga-track"
    onKey: function(event) {
      const id = Commands.dispatch({ palette: false, view: tracking.keyScope, editing: tracking.editing ? "track" : "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
      if (id === null) return
      win.ran.push(id)
      tracking.run(id)
    }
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
      detail.focused = false
      detail.close()
      tracking.close()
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

    function test_another_manga_ends_what_was_open_data() {
      return ["notes", "setCover", "interval", "categories", "options", "downloads"].map(function(id) { return { tag: id } })
    }
    function test_another_manga_ends_what_was_open(data) {
      detail.run("manga." + data.tag)
      verify(detail.panel !== "")
      detail.openManga(2, false)
      compare(detail.panel, "")
      verify(!detail.editing)
    }

    function test_notes_never_land_on_another_manga() {
      detail.pane = true
      detail.focused = true
      win.width = 320
      wait(50)
      press("manga.notes")
      keyClick("x")
      detail.openManga(2, false)
      tryVerify(function() { return detail.detail.state === "ok" }, 5000)
      log()
      const save = find(detail, function(i) { return i.text === "Save" && i.tipText !== undefined })
      if (save) mouseClick(save)
      wait(200)
      compare(log(), [])
    }

    function test_the_pane_ends_its_edit_with_its_keys() {
      detail.pane = true
      detail.focused = true
      detail.run("manga.notes")
      detail.focused = false
      verify(!detail.editing)
    }

    function test_a_right_click_stays_out_from_under_a_panel() {
      detail.run("manga.downloads")
      detail.downloadsCursor = 5
      detail.run("manga.downloadsChoose")
      verify(detail.counting)
      mouseClick(row(2), 60, 10, Qt.RightButton)
      compare(win.menus, [])
      compare(detail.cursor, 0)
      verify(detail.counting)
    }

    function test_related_ends_the_selection() {
      win.height = 1400
      detail.related = { mangaId: 1, state: "ok", items: [{ id: 5, title: "R1", cover: "" }, { id: 6, title: "R2", cover: "" }] }
      wait(50)
      const cover = find(detail, function(i) { return i.modelData && i.modelData.id === 6 })
      detail.run("manga.select")
      mouseClick(cover)
      compare(detail.ownScope, "manga-related")
      detail.run("manga.relatedClose")
      settle()
      detail.run("manga.select")
      detail.run("manga.related")
      compare(detail.ownScope, "manga-related")
      detail.run("manga.relatedClose")
      settle()
      detail.run("manga.select")
      win.ran = []
      mouseDoubleClickSequence(cover)
      compare(win.ran, ["manga.relatedOpen"])
    }

    function test_the_selected_count() {
      const bar = find(detail, function(i) { return i.counts !== undefined && i.doomed !== undefined })
      detail.run("manga.select")
      detail.run("manga.down")
      compare(bar.selected, 2)
      detail.run("manga.invert")
      compare(bar.selected, 8)
      detail.run("manga.selectAll")
      detail.run("manga.down")
      compare(bar.selected, 10)
    }

    function inside(item, box) {
      const at = item.mapToItem(box, 0, 0)
      return at.x >= -0.5 && at.x + item.width <= box.width + 0.5
    }
    function test_the_bar_holds_its_labels_data() {
      return [{ tag: "880", width: 880 }, { tag: "896", width: 896 }, { tag: "1100", width: 1100 }]
    }
    function test_the_bar_holds_its_labels(data) {
      const strip = createTemporaryObject(Qt.createComponent(Qt.resolvedUrl("@WINDOW@/ChapterBar.qml")), win, { theme: detail.theme, width: data.width, height: 52, selecting: true, selected: 1234 })
      wait(30)
      const label = find(strip, function(i) { return /^1234/.test(i.text || "") })
      const first = control("manga.markRead", strip)
      verify(label.mapToItem(strip, label.width, 0).x <= first.mapToItem(strip, 0, 0).x, "the count ends before Read")
      verify(label.width >= label.implicitWidth, "the count shows whole")
      verify(first.text !== "")
    }

    function test_a_large_font_keeps_the_pane_confirm_inside() {
      const strip = createTemporaryObject(Qt.createComponent(Qt.resolvedUrl("@WINDOW@/ChapterBar.qml")), win, { theme: bigTheme, width: 296, height: 58, narrow: true, armed: "remove" })
      wait(30)
      const first = find(strip, function(i) { return i.command === "manga.library" })
      verify(inside(first, strip), "Remove starts at " + first.mapToItem(strip, 0, 0).x)
    }

    function test_a_long_chapter_name_stays_in_its_button() {
      const long = "Resume The Extraordinarily Long Interlude Between Two Volumes Which Has No Number At All"
      const button = createTemporaryObject(Qt.createComponent(Qt.resolvedUrl("@WINDOW@/Button.qml")), win, { theme: detail.theme, width: 160, height: 36, icon: "play", text: long })
      wait(30)
      verify(inside(find(button, function(i) { return i.text === long }), button))
    }

    function test_no_chapters_still_counts() {
      detail.detail = Object.assign({}, detail.detail, { chapters: [] })
      compare(detail.counts, "0 chapters")
    }

    function test_the_backdrop_goes_with_its_manga() {
      detail.detail = Object.assign({}, detail.detail, { manga: Object.assign({}, detail.manga, { cover: "@WINDOW@/../icons/miharchy.svg" }) })
      const backdrop = find(detail, function(i) { return i.sourceSize !== undefined && i.sourceSize.width === 32 })
      tryVerify(function() { return String(backdrop.source) !== "" })
      detail.openManga(2, false)
      compare(String(backdrop.source), "")
    }

    function track(count) {
      const tracker = { loggedIn: true, enhanced: false, dates: true, privacy: true, statuses: [{ name: "Reading", value: 1 }], scores: ["1"] }
      const rows = []
      for (let i = 0; i < count; i++) rows.push({ tracker: Object.assign({ id: i + 1, name: "T" + i }, tracker), record: { id: i + 1, title: "M1", status: 1, read: 3, total: 9, score: "0", start: 0, finish: 0, private: false } })
      tracking.active = true
      tracking.panel = { mangaId: 1, title: "M1", sourceId: "1", state: "ok", mode: "list", pick: null, busy: false, refreshing: false, error: "", cursor: 0, rows: rows }
      wait(50)
    }

    function test_a_tracking_fields_close_steps_back_once() {
      track(1)
      mouseClick(control("track.chapters", tracking))
      verify(tracking.editing)
      wait(30)
      // With nothing to say the status leaves no blank band.
      const scroll = find(tracking, function(i) { return i.contentY !== undefined && i.boundsBehavior !== undefined })
      compare(tracking.panel.error, "")
      fuzzyCompare(tracking.height - scroll.mapToItem(tracking, 0, scroll.height).y, detail.theme.px(16), 2)
      mouseClick(find(tracking, function(i) { return i.icon === "close" }))
      compare(win.ran, ["track.chapters", "track.cancel"])
      verify(tracking.open && !tracking.editing)
      settle()
      mouseClick(find(tracking, function(i) { return i.icon === "close" }))
      verify(!tracking.open)
    }

    function test_a_tracking_field_shows_from_the_last_card() {
      win.height = 420
      track(4)
      const scroll = find(tracking, function(i) { return i.contentY !== undefined && i.contentHeight > i.height })
      scroll.contentY = scroll.contentHeight - scroll.height
      wait(30)
      const last = find(tracking, function(i) { return i.modelData && i.modelData.tracker && i.modelData.tracker.name === "T3" })
      mouseClick(control("track.chapters", last))
      wait(50)
      compare(tracking.panel.cursor, 3)
      const field = find(tracking, function(i) { return i.cursorPosition !== undefined })
      const y = field.mapToItem(scroll, 0, 0).y
      verify(y >= 0 && y + field.height <= scroll.height, "the field is at " + y)
      // What is wrong with the text shows with the field.
      field.text = "x"
      mouseClick(find(tracking, function(i) { return i.text === "Save" && i.tipText !== undefined }))
      wait(50)
      const wrong = find(tracking, function(i) { return i.text === tracking.panel.error && i.width > 0 })
      verify(tracking.panel.error !== "")
      const at = wrong.mapToItem(win, 0, 0).y
      verify(at >= scroll.mapToItem(win, 0, scroll.height).y && at + wrong.height <= win.height, "the error is at " + at)
      mouseClick(find(tracking, function(i) { return i.text === "Cancel" && i.tipText !== undefined }))
      wait(50)
      const card = find(tracking, function(i) { return i.modelData && i.modelData.tracker && i.modelData.tracker.name === "T3" })
      verify(card.mapToItem(scroll, 0, card.height).y <= scroll.height + 0.5, "the card shows again")
    }
  }
}
