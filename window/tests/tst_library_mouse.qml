import QtQuick
import QtTest
import "@WINDOW@"
import "@WINDOW@/Commands.js" as Commands

// tests/library-mouse.test.js fills in the two marks and runs this file: the
// window's folder and its stand-in core. scope and onKey stand in for
// Main.qml's key path: the tracker question, then the pane, then the Library.
Item {
  id: win
  width: 1200
  height: 700

  property bool asking: false
  property bool paneKeys: false
  property string paneScope: "manga"
  readonly property string scope: asking ? "track-ask" : paneKeys ? paneScope : library.scope
  property var ran: []
  property var menus: []

  function run(id) {
    ran.push(id)
    if (id === "library.menu") menus.push("cursor")
    else library.run(id)
  }

  function handle(event) {
    const id = Commands.dispatch({ palette: false, view: scope, editing: library.editing ? "library" : "", confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
    library.keyed(id)
    if (id !== null) run(id)
    return id
  }

  Theme { id: brand }
  Theme { id: large; userShell: ({ "font.base-size": "16", "base-size": 16 }) }

  LibraryView {
    id: library
    width: parent.width
    height: parent.height
    theme: brand
    config: ({ url: "@URL@" })
    connection: ({ state: "ok", manga: win.manga(300), categories: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12].map(function(n) { return { id: n, name: "Category number " + n } }), categoryMeta: {} })
    keyScope: win.scope
    paneFocused: win.paneKeys
    paneMode: "docked"
    onPoked: win.paneKeys = false
    onKey: function(event) { win.handle(event) }
    onCommand: function(id) { if (!library.editing) { library.keyed(id); win.run(id) } }
    onMenuRequested: function(x, y) { win.menus.push("button") }
    onToolMenuRequested: function(kind) { win.menus.push(kind) }
  }

  NextChaptersMenu {
    id: downloads
    anchors.fill: parent
    theme: brand
    onKey: function(event) { win.ran.push("key") }
  }

  Item {
    id: under
    anchors.fill: parent
    visible: false

    IconButton { id: below; x: 600; y: 20; theme: brand; icon: "more" }

    ContextMenu { id: menu; anchors.fill: parent; theme: brand }
  }

  SelectionBar {
    id: bar
    visible: false
    y: 300
    height: 40
    theme: brand
  }

  function manga(count) {
    const list = []
    for (let i = 1; i <= count; i++) list.push({ id: i, title: "Manga " + String(i).padStart(4, "0"), categories: [1 + i % 12], genre: [], sourceId: "0", source: "Local", cover: "", unread: 3, unreadCount: 3, total: 5, downloads: 0 })
    return list
  }

  TestCase {
    name: "LibraryMouse"
    when: windowShown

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

    function control(command, from) {
      return find(from || library, function(i) { return i.command === command && i.tipText !== undefined })
    }

    function iconed(name, from) {
      return find(from || library, function(i) { return i.icon === name && i.command === "" })
    }

    // Turns the options row under the cursor until the prefs are as they were.
    function restore(before) {
      for (let i = 0; i < 3 && JSON.stringify(library.prefs) !== before; i++) library.run("library.optionsChoose")
      compare(JSON.stringify(library.prefs), before)
    }

    function chip(text) {
      return find(library, function(i) { return i.kind === "category" && i.text === text })
    }

    function cell(index) {
      return find(library, function(i) { return i.modelData !== undefined && i.index === index && i.chosen !== undefined })
    }

    function press(item) {
      verify(item, "the control shows")
      mouseClick(item)
      wait(30)
    }

    function init() {
      win.asking = false
      win.paneKeys = false
      win.paneScope = "manga"
      win.width = 1200
      library.theme = brand
      library.paneMode = "docked"
      if (library.editing) library.closeSearch()
      library.reduce({ type: "query", query: "" })
      library.reduce({ type: "pickClose" })
      library.reduce({ type: "options", open: false })
      library.keyed(null)
      library.reduce({ type: "deselect" })
      library.showCategory({ type: "tab", id: -1 })
      library.reduce({ type: "point", index: 0 })
      library.upNextList = []
      library.show()
      downloads.close()
      under.visible = false
      bar.visible = false
      mouseMove(win, 1, 1)
      tryVerify(function() { return cell(0) !== null })
      wait(30)
      win.ran = []
      win.menus = []
    }

    // The pane has the keys; a click on the bar's Remove must bring them
    // back, or the confirming x deletes the pane's chapter instead.
    function test_bar_takes_the_keys_from_the_pane_data() {
      return [{ tag: "library.remove", next: "library-remove" }, { tag: "library.setCategories", next: "library-categories" }]
    }

    function test_bar_takes_the_keys_from_the_pane(data) {
      library.run("library.select")
      win.paneKeys = true
      press(control(data.tag))
      compare(win.paneKeys, false)
      compare(win.scope, data.next)
      verify(win.ran.indexOf(data.tag) !== -1)
    }

    function test_bar_menu_takes_the_keys_from_the_pane() {
      library.run("library.select")
      win.paneKeys = true
      press(iconed("more"))
      compare(win.menus, ["selection"])
      compare(win.paneKeys, false)
    }

    // The click cancels the pane's own remove, as runFromPointer has it.
    function test_bar_leaves_an_armed_pane_to_the_window() {
      library.run("library.select")
      win.paneScope = "manga-remove"
      win.paneKeys = true
      press(control("library.markRead"))
      compare(win.paneKeys, true)
      compare(win.ran, ["library.markRead"])
    }

    function test_the_pane_taking_the_keys_disarms() {
      win.handle({ key: Qt.Key_X, text: "x", modifiers: 0 })
      compare(library.armed, "remove")
      win.paneKeys = true
      compare(library.armed, "")
    }

    function test_question_leaves_the_options_rows_working() {
      library.run("library.options")
      win.asking = true
      wait(100)
      const before = JSON.stringify(library.prefs)
      press(find(library, function(i) { return i.mark === "check" && i.text === library.optionRows[1].label }))
      verify(JSON.stringify(library.prefs) !== before, "the row changed its filter")
      verify(win.ran.indexOf("library.optionsChoose") !== -1)
      restore(before)
    }

    function test_question_leaves_the_categories_rows_working() {
      library.run("library.setCategories")
      win.asking = true
      wait(100)
      press(find(library, function(i) { return i.mark === "check" && i.index === 2 }))
      compare(library.pickCursor, 2)
      verify(win.ran.indexOf("library.pickToggle") !== -1)
    }

    function test_question_leaves_the_clear_button_working() {
      library.run("library.search")
      library.searchField.text = "Manga"
      win.asking = true
      press(control("library.clearSearch"))
      compare(library.query, "")
      compare(library.editing, false)
    }

    function test_question_leaves_the_download_menu_working() {
      const commands = []
      const heard = function(id) { commands.push(id) }
      downloads.openFor({ label: "1 manga", manga: [{ id: 1, title: "Manga" }] })
      downloads.scope = "track-ask"
      downloads.command.connect(heard)
      press(find(downloads, function(i) { return i.mark !== undefined && i.index === 2 }))
      press(control("nextChapters.close", downloads))
      downloads.command.disconnect(heard)
      compare(commands, ["nextChapters.choose", "nextChapters.close"])
      compare(win.ran, [])
    }

    // A click on the toolbar opens the search over the open options.
    function test_an_options_row_ends_the_search() {
      library.run("library.options")
      library.run("library.search")
      wait(100)
      const before = JSON.stringify(library.prefs)
      press(find(library, function(i) { return i.mark === "check" && i.text === library.optionRows[1].label }))
      compare(library.editing, false)
      verify(win.ran.indexOf("library.optionsChoose") !== -1)
      restore(before)
    }

    function test_chips_take_the_keys_data() {
      return [{ tag: "a category", text: "Category number 1" }, { tag: "More", text: "More" }]
    }

    function test_chips_take_the_keys(data) {
      library.run("library.search")
      wait(30)
      press(chip(data.text))
      compare(library.editing, false)
      win.paneKeys = true
      press(chip(data.text))
      compare(win.paneKeys, false)
    }

    function test_question_keeps_the_cover_menu_on_its_cover() {
      library.run("library.select")
      win.asking = true
      mouseMove(cell(2), 40, 60)
      wait(50)
      press(control("library.menu"))
      compare(library.cursor, 2)
      compare(library.selected.length, 0)
      compare(win.menus, ["button"])
    }

    function test_menu_label_stays_in_its_row() {
      under.visible = true
      menu.show("tabs", { tabs: [{ id: 9, label: "A category with a very long name that goes on and on" }] }, 100, 100)
      const label = find(menu, function(i) { return i.text !== undefined && i.text.indexOf("A category") === 0 })
      verify(label.x + label.width <= label.parent.width)
      verify(label.truncated)
      menu.close()
    }

    function test_the_menu_backdrop_takes_the_hover() {
      under.visible = true
      menu.show("tabs", { tabs: [{ id: 9, label: "A" }] }, 100, 100)
      mouseMove(below)
      wait(30)
      compare(below.hovered, false)
      menu.close()
      mouseMove(below, 3, 3)
      tryCompare(below, "hovered", true)
    }

    function test_more_stays_left_of_the_controls_data() {
      return [{ tag: "12 px", theme: brand }, { tag: "16 px", theme: large }]
    }

    function test_more_stays_left_of_the_controls(data) {
      win.width = 496
      library.paneMode = "none"
      library.theme = data.theme
      library.reduce({ type: "query", query: "Manga" })
      wait(100)
      const more = chip("More"), controls = control("library.options").parent
      verify(controls.x >= 0, "the controls start in the toolbar: " + controls.x)
      verify(!more || more.mapToItem(library, more.width, 0).x <= controls.x, "More ends at " + (more && more.mapToItem(library, more.width, 0).x) + ", the controls start at " + controls.x)
    }

    function test_the_search_waits_for_another_editor() {
      library.blocked = true
      mouseClick(library.searchField)
      compare(library.searchField.activeFocus, false)
      library.blocked = false
      compare(win.ran, [])
      press(library.searchField)
      compare(library.editing, true)
    }

    function test_the_dwell_ends_off_the_covers() {
      library.hoverTracked = true
      mouseMove(cell(2), 40, 60)
      tryVerify(function() { return library.hoverId === 3 }, 2000)
      mouseMove(control("library.random"))
      wait(400)
      compare(library.hoverId, -1)
      library.hoverTracked = false
    }

    function test_the_cover_grid_comes_back_at_the_cursor_data() {
      return [{ tag: "898", width: 898, index: 40 }, { tag: "898 deep", width: 898, index: 180 }, { tag: "616", width: 616, index: 180 }]
    }

    function test_the_cover_grid_comes_back_at_the_cursor(data) {
      win.width = data.width
      win.height = 850
      wait(50)
      library.run("library.display")
      wait(100)
      library.reduce({ type: "point", index: data.index })
      wait(50)
      library.run("library.display")
      wait(200)
      const item = cell(data.index), at = item && item.mapToItem(library, 0, 0)
      win.height = 700
      verify(at && at.y >= 0 && at.y + item.height <= 851, "the cursor's cover is in view")
    }

    function test_an_armed_library_offers_no_resume() {
      const banner = function() { return find(library, function(i) { return i.labels !== undefined && i.command === "library.continue" }) }
      verify(banner())
      win.handle({ key: Qt.Key_X, text: "x", modifiers: 0 })
      compare(library.armed, "remove")
      compare(banner(), null)
      library.keyed(null)
      library.run("library.display")
      wait(50)
      const play = function() { return find(library, function(i) { return i.icon === "play" && i.command === "library.continue" }) }
      mouseMove(cell(1), 200, 20)
      wait(50)
      verify(play())
      win.handle({ key: Qt.Key_X, text: "x", modifiers: 0 })
      compare(play(), null)
      library.keyed(null)
      library.run("library.display")
    }

    function upNext() {
      library.upNextList = [7, 8, 9, 10].map(function(id) { return { mangaId: id, chapterId: id * 10, tier: 1, title: "", chapter: "Chapter " + id, unread: 3 } })
      tryVerify(function() { return card(2) !== null })
      wait(50)
    }

    function card(index) {
      return find(library, function(i) { return i.entry !== undefined && i.index === index })
    }

    function type(key, text) {
      const id = win.handle({ key: key, text: text, modifiers: 0 })
      wait(30)
      return id
    }

    function test_up_next_shows_over_the_covers_and_hides() {
      compare(card(0), null)
      upNext()
      compare(card(3), null)
      verify(card(0).mapToItem(library, 0, 0).y < cell(0).mapToItem(library, 0, 0).y)
      library.run("library.search")
      tryVerify(function() { return card(0) === null })
      library.searchField.text = "Manga"
      library.closeSearch()
      wait(50)
      compare(card(0), null)
      library.reduce({ type: "query", query: "" })
      tryVerify(function() { return card(0) !== null })
      library.run("library.display")
      wait(100)
      verify(card(0) && card(0).mapToItem(library, 0, 0).y >= 0, "in view over the list too")
      library.run("library.display")
      wait(100)
      verify(card(0).mapToItem(library, 0, 0).y >= 0)
      library.upNextList = []
      tryVerify(function() { return card(0) === null })
    }

    function test_an_up_next_card_opens_its_manga_and_its_button_the_chapter() {
      upNext()
      const opened = [], read = []
      const onOpen = function(id) { opened.push(id) }, onRead = function(manga, chapters, id) { read.push([manga.id, id]) }
      library.openManga.connect(onOpen)
      library.read.connect(onRead)
      win.paneKeys = true
      mouseClick(card(1), 100, 50)
      compare(opened, [8])
      compare(win.paneKeys, false)
      compare(library.upNextCursor, 1)
      const play = control("library.continue", card(2))
      mouseClick(play)
      tryVerify(function() { return read.length === 1 })
      compare(read, [[9, 90]])
      compare(opened, [8])

      type(Qt.Key_J, "j")
      compare(library.upNextCursor, -1)
      compare(library.cursor, 0)
      type(Qt.Key_K, "k")
      compare(library.upNextCursor, 0)
      type(Qt.Key_L, "l")
      type(Qt.Key_Return, "\r")
      compare(opened, [8, 8])
      type(Qt.Key_Space, " ")
      tryVerify(function() { return read.length === 2 })
      compare(read[1], [8, 80])
      library.openManga.disconnect(onOpen)
      library.read.disconnect(onRead)
    }

    // The manga are in categories 1 to 12, so 13 shows a notice for the covers.
    function test_a_notice_leaves_no_up_next_card_to_the_keys() {
      const connection = library.connection
      library.connection = Object.assign({}, connection, { categories: connection.categories.concat([{ id: 13, name: "Empty" }]) })
      // The new connection asks core for Up next, which has none here.
      wait(200)
      upNext()
      library.showCategory({ type: "tab", id: 13 })
      wait(50)
      verify(library.notice !== null)
      compare(card(0), null)
      type(Qt.Key_K, "k")
      compare(library.upNextCursor, -1)
      library.showCategory({ type: "tab", id: -1 })
      library.connection = connection
    }

    function test_the_cover_keys_do_nothing_on_an_up_next_card() {
      upNext()
      type(Qt.Key_K, "k")
      compare(library.upNextCursor, 0)
      for (const key of [[Qt.Key_X, "x"], [Qt.Key_V, "v"], [Qt.Key_C, "C"]]) {
        type(key[0], key[1])
        compare(library.scope, "library")
        compare(library.selected.length, 0)
        verify(library.hint.indexOf("j goes back") !== -1)
      }
      const banner = find(library, function(i) { return i.labels !== undefined && i.command === "library.continue" })
      compare(banner, null)
    }

    function test_the_bar_holds_its_buttons_data() {
      return [{ tag: "12 px", theme: brand, narrow: 490 }, { tag: "16 px", theme: large, narrow: 454 }]
    }

    // The narrowest window, and where words and then keys first fit.
    function test_the_bar_holds_its_buttons(data) {
      bar.visible = true
      bar.theme = data.theme
      bar.count = 12345
      const more = iconed("more", bar)
      const widths = [data.narrow]
      for (const tier of ["worded", "keyed"]) {
        for (bar.width = 480; !bar[tier] && bar.width < 2000;) bar.width++
        widths.push(bar.width)
      }
      for (const w of widths) {
        bar.width = w
        wait(50)
        const right = more.mapToItem(bar, more.width, 0).x
        verify(right <= w - 4, "at " + w + " the last button ends at " + right)
      }
    }
  }
}
