import QtQuick
import QtTest
import "@WINDOW@"
import "@WINDOW@/Commands.js" as Commands

// tests/browse-mouse.test.js fills in the two marks and runs this file: the
// window's folder and its stand-in core, which records the requests it gets.
// keyRoot's handleKey stands in for Main.qml's: the same dispatch, and the
// tracker question (asking) in front of the view, as Overlays.js puts it.
Item {
  id: win
  width: 1200
  height: 860
  property var ran: []
  property int opened: 0
  // Every key the window gets, taken or not.
  property int heard: 0
  property bool asking: false
  readonly property string scope: asking ? "track-ask" : browse.scope === "extensions" && extensions.details ? "extension" : browse.scope
  readonly property string editing: browse.editing || (extensions.editing ? "extensions" : "")

  function handleKey(event) {
    heard++
    const id = Commands.dispatch({ palette: false, view: scope, editing: editing, confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
    if (id === null) return false
    ran.push(id)
    if (id.indexOf("trackAsk.") === 0) asking = false
    else if (/^extensions?\./.test(id)) extensions.run(id)
    else if (/^(browse|sources|source|global|panel|feed)\./.test(id)) browse.run(id)
    return true
  }

  // A FocusScope, as in Main.qml: a field in it that stays shown must let go of the focus itself.
  FocusScope {
    id: keyRoot
    anchors.fill: parent
    focus: true
    Keys.onPressed: function(event) {
      win.handleKey(event)
      event.accepted = true
    }

    ExtensionsView {
      id: extensions
      anchors.fill: parent
      visible: browse.screen === "extensions"
      keyScope: win.scope
      blocked: win.editing !== ""
      active: visible
      theme: Theme {}
      config: browse.config
      onKey: function(event) { event.accepted = win.handleKey(event) }
      onEditEnded: keyRoot.forceActiveFocus()
      onOpenSettings: function(source) { browse.openPanel("preferences", source) }
    }

    BrowseView {
      id: browse
      anchors.fill: parent
      visible: screen !== "extensions" || panel !== null
      keyScope: win.scope
      blocked: win.editing !== ""
      active: true
      theme: Theme {}
      onKey: function(event) { event.accepted = win.handleKey(event) }
      onEditEnded: keyRoot.forceActiveFocus()
      onOpenManga: win.opened++
      onCommand: function(id) { win.ran.push(id) }
    }
  }

  // TestCase has no late second press of a double click.
  TestEvent { id: events }

  TestCase {
    name: "BrowseMouse"
    when: windowShown

    function post(route, body) {
      const xhr = new XMLHttpRequest()
      xhr.open("POST", "@URL@/api/" + route, false)
      xhr.send(JSON.stringify(body || {}))
      return JSON.parse(xhr.responseText)
    }
    // What the views asked core to change.
    function writes() { return post("test.log").log.filter(function(r) { return /set|remove|install|update|add/i.test(r.route) }) }

    function all(from, test, found) {
      for (let i = 0; i < from.children.length; i++) {
        const item = from.children[i]
        if (!item.visible) continue
        if (test(item)) found.push(item)
        all(item, test, found)
      }
      return found
    }
    function one(test) { return all(win, test, [])[0] || null }
    function control(id) { return one(function(i) { return i.command === id && (i.tipText !== undefined || i.typing !== undefined) }) }
    function named(text) { return one(function(i) { return i.text === text && i.tipText !== undefined }) }
    // A row of the sources, the extensions or a source strip, by what it shows.
    function row(text) { return one(function(i) { return i.text === text && i.elide !== undefined && i.parent && i.tipText === undefined }) }
    function inside(i, test) {
      for (; i; i = i.parent) if (test(i)) return true
      return false
    }
    function interval() { return Application.styleHints.mouseDoubleClickInterval + 50 }

    function click(item, what) {
      verify(item, what + " shows")
      mouseMove(item, item.width / 2, item.height / 2)
      wait(20)
      mouseClick(item)
      wait(40)
    }

    function begin() {
      if (win.editing) win.handleKey(Commands.escape())
      win.asking = false
      browse.globalPinnedOnly = false
      // The stand-in Process never ends on its own.
      for (let i = 0; i < browse.resources.length; i++) if (browse.resources[i].command !== undefined && browse.resources[i].running) browse.resources[i].running = false
      wait(50)
      post("test.reset")
      extensions.query = ""
      extensions.allLanguages = false
      // A new config starts both views again.
      browse.config = { url: "@URL@", n: Math.random() }
      tryVerify(function() { return browse.sourceRows.length === 3 }, 5000, "the sources load")
      tryVerify(function() { return browse.prefs.feed !== "[]" }, 5000, "the choices load")
      keyRoot.forceActiveFocus()
      mouseMove(win, 1, win.height - 1)
      wait(30)
      win.opened = 0
    }
    function init() {
      win.width = 1200
      begin()
      win.ran = []
      post("test.log")
    }

    // Each screen, as its keys reach it.
    function to(screen) {
      const at = function(name) { browse.sourceCursor = browse.sourceRows.findIndex(function(s) { return s.name === name }) }
      const loaded = function() { return browse.listing !== null && browse.listing.state !== "loading" }
      switch (screen) {
        case "sources":
          at("S2")
          break
        case "source":
        case "failed":
        case "left":
          at(screen === "failed" ? "S3" : "S1")
          browse.run("sources.open")
          tryVerify(loaded)
          if (screen === "left") browse.run("browse.back")
          break
        case "searched":
          to("source")
          browse.openListing("search", "abc", [], 0)
          tryVerify(loaded)
          break
        case "saved":
          to("source")
          browse.run("source.saved")
          break
        case "saved-confirm":
          to("saved")
          browse.run("source.savedDelete")
          wait(interval())
          break
        case "filters":
        case "settings":
          to("source")
          browse.run("source." + screen)
          tryVerify(function() { return browse.panel.state === "ok" })
          break
        case "languages":
          browse.run("sources.languages")
          break
        case "global":
          browse.searchEverywhere("abc")
          tryVerify(function() { return browse.global.groups.every(function(g) { return g.state !== "loading" && g.state !== "idle" }) })
          break
        case "feed":
          browse.openFeed()
          tryVerify(function() { return browse.global.groups.every(function(g) { return g.state === "ok" }) })
          break
        case "feed-confirm":
          to("feed")
          browse.run("feed.remove")
          wait(interval())
          break
        case "extensions":
          browse.run("browse.tab")
          tryVerify(function() { return extensions.ext.state === "ok" })
          break
        case "on-x1":
        case "on-x2":
        case "on-x3":
          to("extensions")
          extensions.cursorKey = screen.slice(3)
          break
        case "armed":
          to("on-x2")
          extensions.run("extensions.remove")
          wait(interval())
          break
        case "details":
          to("on-x2")
          extensions.run("extensions.activate")
          wait(interval())
          break
        case "details-update":
          to("extensions")
          extensions.showDetails("x1")
          wait(interval())
          break
        case "details-armed":
          to("details")
          extensions.run("extension.uninstall")
          wait(interval())
          break
      }
      wait(50)
      win.ran = []
      post("test.log")
    }

    function state() {
      const l = browse.listing, p = browse.panel, d = extensions.details
      return JSON.stringify([win.asking, win.scope, win.editing, browse.screen, browse.sourceCursor, l && [l.source.id, l.mode, l.query, l.filterCount], browse.gridCursor, browse.globalCursor, browse.global && [browse.global.query, browse.global.groups.length],
        browse.globalPinnedOnly, browse.prefs, browse.savedOpen, browse.savedCursor, browse.savedConfirm, browse.feedConfirm, browse.languagesOpen, browse.languagesCursor, p && [p.kind, p.cursor, p.widgets, p.open], browse.webviewSource && browse.webviewSource.id,
        extensions.cursor, extensions.query, extensions.allLanguages, extensions.armed, d && [d.pkgName, d.cursor], win.opened])
    }

    // SPEC section 4: a click on the control, from the state the key starts in,
    // runs the key's command and leaves the same state and the same writes.
    readonly property var keyRows: ({
      sources: ["browse.tab:Extensions", "sources.pin", "sources.languages", "sources.refresh", "migrate.batch", "global.search"],
      left: ["sources.pin", "sources.languages", "sources.refresh"],
      source: ["source.popular", "source.latest", "source.search", "source.filters", "source.saved", "source.save", "source.settings", "source.webview", "feed.add"],
      searched: ["source.save", "source.popular"],
      failed: ["source.retry"],
      languages: ["sources.languagesClose"],
      saved: ["feed.addSaved", "source.savedDelete", "source.savedClose"],
      "saved-confirm": ["source.savedYes", "source.savedNo"],
      filters: ["panel.closeFilters", "panel.apply", "panel.reset"],
      settings: ["panel.closeSettings"],
      global: ["browse.back", "browse.back:Sources", "global.search", "global.pinnedOnly", "global.onlyResults", "global.retry"],
      feed: ["browse.back", "browse.back:Sources", "feed.reload", "feed.remove"],
      "feed-confirm": ["feed.removeYes", "feed.removeNo"],
      extensions: ["browse.tab:Sources", "extensions.addRepo", "extensions.filter", "extensions.languages", "extensions.refresh", "extensions.updateAll", "extensions.remove"],
      "on-x1": ["extensions.update"],
      "on-x2": ["extensions.activate", "extensions.remove"],
      "on-x3": ["extensions.activate"],
      armed: ["extensions.remove"],
      details: ["extension.back", "extension.uninstall", "extension.settings"],
      "details-update": ["extension.update"],
      "details-armed": ["extension.uninstall"]
    })
    function keyed(screens) {
      const data = []
      screens.forEach(function(screen) { keyRows[screen].forEach(function(r) { data.push({ tag: screen + " " + r, screen: screen, id: r.split(":")[0], text: r.split(":")[1] }) }) })
      return data
    }
    function test_the_panes_run_their_keys_data() { return keyed(["sources", "left", "source", "searched", "failed"]) }
    function test_the_panes_run_their_keys(data) { runs(data) }
    function test_the_panels_run_their_keys_data() { return keyed(["languages", "saved", "saved-confirm", "filters", "settings", "global", "feed", "feed-confirm"]) }
    function test_the_panels_run_their_keys(data) { runs(data) }
    function test_the_extensions_run_their_keys_data() { return keyed(["extensions", "on-x1", "on-x2", "on-x3", "armed", "details", "details-update", "details-armed"]) }
    function test_the_extensions_run_their_keys(data) { runs(data) }
    function runs(data) {
      to(data.screen)
      const event = Commands.press(data.id, win.scope)
      verify(event, "a key runs it")
      win.handleKey(event)
      wait(120)
      compare(win.ran, [data.id])
      const after = state(), sent = JSON.stringify(writes())
      init()
      to(data.screen)
      // On the row the cursor is on, where rows have the control.
      let item = data.text ? named(data.text) : control(data.id)
      const cursorKey = { "on-x1": "X1", "on-x2": "X2", "on-x3": "X3", armed: "X2" }[data.screen]
      if (cursorKey || data.id === "sources.pin") {
        const name = row(cursorKey || browse.sourceRows[browse.sourceCursor].name)
        mouseMove(name, 4, 4)
        wait(30)
        const y = name.mapToItem(win, 0, 0).y
        item = all(win, function(i) { return i.command === data.id && i.tipText !== undefined && Math.abs(i.mapToItem(win, 0, i.height / 2).y - y) < 30 }, [])[0]
      }
      click(item, data.id)
      wait(80)
      compare(win.ran, [data.id])
      compare(state(), after)
      compare(JSON.stringify(writes()), sent)
    }

    function test_a_field_has_its_buttons_data() {
      return [{ tag: "source", screen: "source", id: "source.search" }, { tag: "global", screen: "sources", id: "global.search" }, { tag: "extensions", screen: "extensions", id: "extensions.filter" }, { tag: "repo", screen: "extensions", id: "extensions.addRepo" }]
    }
    function test_a_field_has_its_buttons(data) {
      for (const tip of ["Cancel", "enter"]) {
        init()
        to(data.screen)
        click(control(data.id), data.id)
        verify(win.editing !== "")
        const field = one(function(i) { return i.cursorPosition !== undefined && i.activeFocus })
        verify(field, "the field has the focus")
        field.text = tip === "enter" ? "https://q.invalid/a" : ""
        wait(20)
        const text = field.text
        const entry = one(function(i) { return i.typing === true })
        click(all(entry, function(i) { return tip === "enter" ? i.icon === "check" : i.tip === tip }, [])[0], tip)
        compare(win.editing, "")
        verify(keyRoot.activeFocus, "the keys are back")
        verify(!field.activeFocus)
        if (tip === "enter" && data.id === "source.search") compare(browse.listing.query, text)
        if (tip === "enter" && data.id === "global.search") compare(browse.global.query, text)
        if (tip === "enter" && data.id === "extensions.filter") compare(extensions.query, text)
        if (tip === "enter" && data.id === "extensions.addRepo") verify(writes().some(function(w) { return w.route === "extensionRepo.add" && w.body.url === text }))
      }
    }

    // One click on a source opens it, as Enter does on its row.
    function test_one_click_opens_a_source_data() { return [{ tag: "two panes", from: "sources", width: 1200 }, { tag: "one pane", from: "sources", width: 690 }, { tag: "from the right pane", from: "source", width: 1200 }, { tag: "one pane, back from the source", from: "searched", name: "S1", width: 690 }] }
    function test_one_click_opens_a_source(data) {
      const name = data.name || "S3"
      win.width = data.width
      to(data.from)
      if (data.from !== "sources") browse.run("browse.back")
      browse.sourceCursor = browse.sourceRows.findIndex(function(s) { return s.name === name })
      win.handleKey(Commands.enter())
      wait(120)
      const after = state(), sent = JSON.stringify(writes())
      init()
      win.width = data.width
      to(data.from)
      if (data.width === 690 && data.from !== "sources") {
        browse.run("browse.back")
        wait(50)
        win.ran = []
      }
      click(one(function(i) { return i.text === name && i.elide !== undefined && i.parent && i.tipText === undefined && i.mapToItem(win, 0, 0).x < browse.sideWidth }), name)
      wait(120)
      compare(win.ran, ["sources.open"])
      compare([browse.sourceRows[browse.sourceCursor].name, browse.listing.source.name, browse.screen, browse.sideShown], [name, name, "source", data.width === 1200])
      compare(state(), after)
      compare(JSON.stringify(writes()), sent)
    }

    // The source on the right keeps its search, filters, cursor and scroll
    // under a click on either of its rows, and gets the keys.
    function test_a_click_on_the_open_source_keeps_it_data() {
      const data = [];
      ["source", "sources"].forEach(function(from) { [0, 1].forEach(function(nth) { [false, true].forEach(function(twice) { data.push({ tag: "from " + from + ", row " + nth + (twice ? ", twice" : ""), from: from, nth: nth, twice: twice }) }) }) })
      return data
    }
    function test_a_click_on_the_open_source_keeps_it(data) {
      to("source")
      browse.openListing("search", "abc", [{ index: 0, value: true }], 1)
      tryVerify(function() { return browse.listing.state === "ok" })
      const grid = one(function(i) { return i.cellHeight !== undefined && i.contentY !== undefined })
      browse.run("source.down")
      grid.contentY = 150
      wait(50)
      if (data.from === "sources") browse.run("browse.back")
      const list = browse.listing, cursor = browse.gridCursor
      verify(cursor > 0)
      wait(50)
      win.ran = []
      post("test.log")
      const rows = all(win, function(i) { return i.text === "S1" && i.elide !== undefined && i.tipText === undefined && i.mapToItem(win, 0, 0).x < browse.sideWidth && i.mapToItem(win, 0, 0).y > browse.headHeight }, []).sort(function(a, b) { return a.mapToItem(win, 0, 0).y - b.mapToItem(win, 0, 0).y })
      compare(rows.length, 2, "Last used and its own row")
      const at = rows[data.nth].mapToItem(win, 10, 8)
      if (data.twice) mouseDoubleClickSequence(win, at.x, at.y)
      else mouseClick(win, at.x, at.y)
      wait(150)
      verify(browse.listing === list, "the same listing")
      compare([browse.scope, browse.gridCursor, grid.contentY, win.ran, win.opened], ["source", cursor, 150, [], 0])
      compare(post("test.log").log, [])
    }

    // Opening a source makes the list's rows new: under a click, the row stays where it is.
    function test_a_click_keeps_the_lists_scroll_data() {
      const data = [];
      ["", "x7"].forEach(function(last) { [[45, 50], [0, 3], [12, 14], [59, 59], [30, 31]].forEach(function(r) { data.push({ tag: "row " + r[1] + (last && ", with Last used"), last: last, top: r[0], at: r[1] }) }) })
      return data.concat([{ tag: "Last used", last: "x7", top: 0, at: 0 }])
    }
    function test_a_click_keeps_the_lists_scroll(data) {
      const langs = ["en", "es", "fr", "de", "it"]
      post("meta.set", { metas: [{ key: "miharchy.enabledLanguages", value: JSON.stringify(langs) }, { key: "miharchy.lastUsedSource", value: data.last }] })
      browse.config = { url: "@URL@", n: Math.random() }
      tryVerify(function() { return browse.src.state === "ok" && browse.prefs.enabledLanguages === JSON.stringify(langs) })
      browse.src = Object.assign({}, browse.src, { sources: Array.from({ length: 60 }, function(_, i) { return Object.assign({}, browse.src.sources[0], { id: "x" + i, name: "X" + i, lang: langs[i % 5] }) }) })
      const list = one(function(i) { return i.contentY !== undefined && i.count === browse.sourceRows.length })
      const place = function(id, last) {
        const i = browse.sourceRows.findIndex(function(s) { return s.id === id && s.lastUsed === last })
        return list.itemAtIndex(i) ? list.itemAtIndex(i).mapToItem(list, 0, list.itemAtIndex(i).height).y : null
      }
      wait(50)
      list.positionViewAtIndex(data.top, ListView.Beginning)
      wait(50)
      const s = browse.sourceRows[data.at], before = place(s.id, s.lastUsed)
      mouseClick(list, 60, before - 22)
      wait(150)
      compare([browse.listing.source.id, browse.sourceRows[browse.sourceCursor].id, browse.prefs.lastUsedSource], [s.id, s.id, s.id])
      fuzzyCompare(place(s.id, s.lastUsed), before, 1)
      verify(list.contentY >= list.originY && list.contentY <= list.originY + list.contentHeight - list.height + 1)
    }

    // Last used moves the rows after the first press, and in one pane the grid
    // takes their place: the second press must do nothing there.
    function test_a_double_click_opens_a_source_once_data() {
      const data = [];
      [1200, 690].forEach(function(w) { ["S1", "S2", "S3"].forEach(function(s) { [0, 100].forEach(function(gap) { data.push({ tag: s + " at " + w + ", gap " + gap, name: s, width: w, gap: gap }) }) }) })
      return data
    }
    function test_a_double_click_opens_a_source_once(data) {
      win.width = data.width
      to("sources")
      const name = row(data.name), at = name.mapToItem(win, 20, name.height / 2)
      if (data.gap) {
        mouseClick(win, at.x, at.y)
        wait(data.gap)
        // The page is in, so what the second press meets is all there.
        if (data.name !== "S3") tryVerify(function() { return browse.gridItems.length > 0 }, 250)
        mousePress(win, at.x, at.y)
        events.mouseDoubleClick(win, at.x, at.y, Qt.LeftButton, Qt.NoModifier, -1)
        mouseRelease(win, at.x, at.y)
      } else mouseDoubleClickSequence(win, at.x, at.y)
      wait(150)
      compare([win.ran, browse.listing.source.name, browse.screen, win.opened, browse.gridCursor], [["sources.open"], data.name, "source", 0, 0])
      compare([browse.sourceRows[browse.sourceCursor].name, browse.prefs.lastUsedSource], [data.name, browse.listing.source.id])
      const sent = post("test.log")
      compare(sent.log.filter(function(r) { return r.route === "source.popular" }).length, 1)
    }
    function test_a_pin_click_opens_nothing() {
      to("left")
      browse.openListing("search", "abc", [], 0)
      tryVerify(function() { return browse.listing.state === "ok" })
      post("test.log")
      const name = one(function(i) { return i.text === "S2" && i.elide !== undefined && i.parent && i.tipText === undefined })
      mouseMove(name, 4, 4)
      wait(30)
      const y = name.mapToItem(win, 0, 0).y
      click(all(win, function(i) { return i.command === "sources.pin" && Math.abs(i.mapToItem(win, 0, 0).y - y) < 30 }, [])[0], "the pin")
      wait(100)
      compare([win.ran, browse.prefs.pinnedSources], [["sources.pin"], "[\"2\"]"])
      compare([browse.screen, browse.listing.source.name, browse.listing.query, browse.sourceRows[browse.sourceCursor].name], ["sources", "S1", "abc", "S2"])
      verify(!post("test.log").log.some(function(r) { return r.route.indexOf("source.") === 0 }))
    }

    // A cover or a row of the extensions: one click takes the cursor, a double click runs Enter.
    function test_rows() {
      to("source")
      tryVerify(function() { return browse.listing.state === "ok" })
      const cell = function(title) { return one(function(i) { return i.inLibrary !== undefined && i.title === title }) }
      click(cell("Manga 1003"), "a cover")
      compare([browse.gridCursor, win.opened], [3, 0])
      wait(interval())
      mouseDoubleClickSequence(cell("Manga 1002"))
      compare([browse.gridCursor, win.opened], [2, 1])

      to("global")
      wait(interval())
      mouseDoubleClickSequence(one(function(i) { return i.title === "Manga 2002" }))
      compare([browse.globalCursor.row, browse.globalCursor.col, win.opened], [1, 2, 2])
      compare(win.ran, ["global.open"])
      browse.run("browse.back")
      to("feed")
      wait(interval())
      mouseDoubleClickSequence(one(function(i) { return i.title === "Manga 2002" }))
      compare(win.ran, ["feed.manga"])
      browse.run("browse.back")

      to("extensions")
      click(row("X2"), "X2")
      compare([extensions.cursorKey, extensions.details], ["x2", null])
      wait(interval())
      mouseDoubleClickSequence(row("X2"))
      compare(win.ran, ["extensions.activate"])
      wait(interval())
      click(row("S2"), "a source of the extension")
      compare(extensions.details.cursor, 1)
      wait(interval())
      mouseDoubleClickSequence(row("S1"))
      compare(browse.panel.source.id, "1")
    }

    // The Feed has no key here: the segment opens it.
    function test_the_segment_opens_the_feed_data() { return ["sources", "source", "extensions", "details", "global"].map(function(s) { return { tag: s } }) }
    function test_the_segment_opens_the_feed(data) {
      to(data.tag)
      click(named("Feed"), "Feed")
      compare(browse.scope, "feed")
      compare(browse.global.groups.length, 2)
      click(named("Extensions"), "Extensions")
      compare(browse.scope, "extensions")
      click(named("Sources"), "Sources")
      compare(browse.scope, "sources")
    }

    // The global field shows on every screen; the Feed's rows never show as its results.
    function test_the_global_field_data() { return ["source", "left", "extensions", "details", "feed"].map(function(s) { return { tag: s } }) }
    function test_the_global_field(data) {
      to(data.tag)
      click(control("global.search"), "the field")
      compare([browse.screen, browse.editing, browse.global], ["global", "global", null])
      win.handleKey(Commands.escape())
      compare(browse.screen, "sources")
    }

    // One click changes a row of a panel; a double click on a language changes one language.
    function test_one_click_in_a_panel() {
      to("filters")
      click(row("Done"), "Done")
      compare([win.ran, browse.panel.widgets[0].value], [["panel.choose"], true])
      click(row("Drama"), "Drama")
      click(row("Drama"), "Drama")
      compare(browse.panel.widgets[1].value, "EXCLUDE")
      click(row("Author"), "Author")
      compare(browse.editing, "panel")
      browse.panelView.field.text = "Me"
      // Another row does nothing while the field types.
      click(row("Done"), "Done")
      compare([browse.panel.widgets[0].value, browse.editing], [true, "panel"])
      click(one(function(i) { return i.icon === "check" && i.tip === "Save" }), "Save")
      compare([browse.panel.widgets[2].value, browse.editing], ["Me", ""])
      click(row("Kind"), "Kind")
      click(row("Long"), "Long")
      compare(browse.panel.widgets[3].value, 1)
      click(control("panel.apply"), "Apply")
      compare([browse.panel, browse.listing.mode, browse.listing.filterCount], [null, "search", 4])

      begin()
      to("settings")
      click(row("HD"), "HD")
      compare(writes().map(function(w) { return w.route + " " + w.body.key + " " + w.body.value }), ["source.setSetting hd true"])
      browse.run("panel.closeSettings")

      begin()
      to("languages")
      const before = browse.languageRows.filter(function(r) { return r.mark === "[x]" }).length
      mouseDoubleClickSequence(all(win, function(i) { return i.text === "S1" && i.mark === "check" }, [])[0])
      compare(browse.languageRows.filter(function(r) { return r.mark === "[x]" }).length, before - 1)
    }

    // Under a question, a confirm, a panel or a text field that a click could
    // skip, no control of the screen does a thing.
    function test_a_click_never_skips_data() {
      const data = [];
      ["sources", "source", "searched", "failed", "global", "feed", "extensions", "details"].forEach(function(s) { data.push({ tag: "question over " + s, screen: s, ask: true }) });
      ["saved", "saved-confirm", "filters", "settings", "languages", "feed-confirm"].forEach(function(s) { data.push({ tag: s, screen: s }) })
      return data.concat([
        { tag: "the source's field", screen: "source", id: "source.search" }, { tag: "the global field", screen: "global", id: "global.search" },
        { tag: "the extensions' filter", screen: "extensions", id: "extensions.filter" }, { tag: "the repo field", screen: "extensions", id: "extensions.addRepo" }
      ])
    }
    function test_a_click_never_skips(data) {
      to(data.screen)
      if (data.id) win.handleKey(Commands.press(data.id, win.scope))
      win.asking = data.ask === true
      wait(50)
      const focus = win.Window.activeFocusItem
      const before = state(), pages = browse.listing ? browse.listing.page : 0
      const own = browse.scope !== browse.screen && !browse.feedConfirm
      const mine = function(i) { return i.typing === true || /(Yes|No)$/.test(i.command || "") || own && i.question !== undefined && i.answers !== undefined }
      const points = all(win, function(i) { return i.tipText !== undefined || i.elide !== undefined || i.inLibrary !== undefined || i.typing !== undefined }, [])
        .filter(function(i) { return !inside(i, mine) })
        .map(function(i) { const p = i.mapToItem(win, i.width / 2, i.height / 2); return [p.x, p.y, String(i.command || i.text || i.title)] })
        .filter(function(p) { return p[0] > 0 && p[1] > 0 && p[0] < win.width && p[1] < win.height })
      verify(points.length > 10, "found " + points.length)
      // A point the panel covers belongs to it.
      const panel = own ? one(function(i) { return i.question !== undefined && i.answers !== undefined }) : null
      points.forEach(function(p) {
        if (panel && panel.contains(panel.mapFromItem(win, p[0], p[1]))) return
        mouseClick(win, p[0], p[1])
        compare(state(), before, p[2] + " at " + p[0] + ", " + p[1])
        mouseDoubleClickSequence(win, p[0], p[1])
        compare(state(), before, p[2] + " twice")
      })
      compare(writes(), [])
      compare(win.ran, data.id ? [data.id] : [])
      verify(win.Window.activeFocusItem === focus, "the focus stays")
      if (panel) {
        mouseWheel(win, 700, 600, 0, -4000)
        wait(200)
        compare(browse.listing ? browse.listing.page : 0, pages, "the wheel stays too")
      }
      win.asking = false
    }

    // The second press of a double click never answers what the first one asked.
    function test_a_double_click_answers_nothing_data() { return [{ tag: "saved", id: "source.savedDelete" }, { tag: "feed", id: "feed.remove" }, { tag: "extensions", id: "extensions.remove" }, { tag: "details", id: "extension.uninstall" }] }
    function test_a_double_click_answers_nothing(data) {
      to(data.tag)
      mouseDoubleClickSequence(control(data.id))
      wait(100)
      compare(writes(), [])
      compare(win.ran, [data.id])
      verify(browse.savedConfirm || browse.feedConfirm || extensions.armed !== "", "it asks")
      // Right on an answer, too soon.
      const answer = one(function(i) { return i.variant === "danger" && /Remove|Delete|Uninstall/.test(i.text) })
      mouseClick(answer)
      compare(writes(), [])
      wait(interval())
      click(one(function(i) { return i.text === "Keep" && i.variant !== undefined }), "Keep")
      verify(!browse.savedConfirm && !browse.feedConfirm && extensions.armed === "")
      compare(writes(), [])
    }
    function test_a_double_click_pins_one_source() {
      to("sources")
      const name = row("S2")
      mouseMove(name, 4, 4)
      wait(30)
      const pin = all(win, function(i) { return i.command === "sources.pin" && Math.abs(i.mapToItem(win, 0, 0).y - name.mapToItem(win, 0, 0).y) < 30 }, [])[0]
      // At a point of the window, as the row moves.
      const at = pin.mapToItem(win, pin.width / 2, pin.height / 2)
      mouseDoubleClickSequence(win, at.x, at.y)
      compare(browse.prefs.pinnedSources, "[\"2\"]")
      compare([win.ran, browse.screen], [["sources.pin"], "sources"])
    }
    function test_a_double_click_on_a_rows_button_is_one_click_data() { return [{ tag: "on-x1", id: "extensions.update", name: "X1" }, { tag: "on-x3", id: "extensions.activate", name: "X3" }] }
    function test_a_double_click_on_a_rows_button_is_one_click(data) {
      to("on-x2")
      const y = row(data.name).mapToItem(win, 0, 0).y
      mouseDoubleClickSequence(all(win, function(i) { return i.command === data.id && Math.abs(i.mapToItem(win, 0, 0).y - y) < 30 }, [])[0])
      wait(100)
      compare([win.ran, extensions.cursorKey, extensions.details], [[data.id], data.name.toLowerCase(), null])
      compare(writes().map(function(w) { return w.body.pkgName }), [data.name.toLowerCase()])
    }
    function test_an_armed_remove_ends() {
      to("armed")
      click(row("X1"), "another row")
      compare([extensions.armed, extensions.cursorKey], ["", "x1"])
      to("armed")
      browse.run("browse.tab")
      compare(extensions.armed, "")
    }

    // p pins on the left and is Popular on the right; only the side with the keys has the red ring.
    function rings() {
      const red = Qt.color(browse.theme.accent)
      const side = all(win, function(i) { return i.border !== undefined && i.border.width === 2 && Qt.colorEqual(i.border.color, red) && i.width > 40 }, [])
      return side.map(function(i) { return i.mapToItem(win, 0, 0).x < browse.sideWidth ? "left" : "right" })
    }
    function test_the_side_with_the_keys() {
      to("left")
      compare(rings(), ["left"])
      win.handleKey(Commands.labelEvent("p"))
      compare([win.ran, browse.prefs.pinnedSources, browse.listing.mode], [["sources.pin"], "[\"1\"]", "popular"])
      click(one(function(i) { return i.title === "Manga 1002" && i.inLibrary !== undefined }), "a cover")
      compare(browse.scope, "source")
      compare(rings(), ["right"])
      win.handleKey(Commands.labelEvent("n"))
      tryVerify(function() { return browse.listing.state === "ok" })
      win.handleKey(Commands.labelEvent("p"))
      compare([browse.listing.mode, browse.prefs.pinnedSources], ["popular", "[\"1\"]"])
      browse.run("browse.back")
      compare(rings(), ["left"])
      win.handleKey(Commands.labelEvent("Enter"))
      compare(rings(), ["right"].slice(0, browse.gridItems.length ? 1 : 0))
      browse.run("source.search")
      compare(rings().length, 1, "the field alone")
      win.handleKey(Commands.escape())
    }

    // Another source starts clean, even with a saved search of the first one still on its way.
    function test_another_source_starts_clean() {
      to("filters")
      click(row("Done"), "Done")
      click(control("panel.apply"), "Apply")
      tryVerify(function() { return browse.listing.state === "ok" })
      browse.run("source.search")
      browse.grid.searchField.text = "abc"
      browse.run("source.commit")
      tryVerify(function() { return browse.listing.state === "ok" })
      browse.run("source.right")
      browse.run("source.right")
      compare([browse.listing.query, browse.listing.filterCount, browse.gridCursor, browse.grid.searchField.text], ["abc", 1, 2, "abc"])
      delete browse.filterPanels["1"]
      post("test.hold", { route: "source.filters" })
      browse.run("source.saved")
      browse.run("source.savedDown")
      browse.run("source.savedRun")
      wait(interval())
      compare(browse.listing.source.id, "1")
      click(row("S2"), "S2")
      tryVerify(function() { return browse.listing.source.id === "2" && browse.listing.state === "ok" })
      post("test.release")
      wait(200)
      const l = browse.listing
      compare([l.source.id, l.mode, l.query, l.filters.length, l.filterCount, browse.gridCursor], ["2", "popular", "", 0, 0, 0])
      compare([browse.panel, browse.savedOpen, browse.savedConfirm, browse.saving, browse.editing, browse.savedNote], [null, false, false, false, "", ""])
      compare([browse.grid.searchField.text, named("Filters") !== null, browse.savedList.length], ["", true, 0])
      browse.run("source.filters")
      tryVerify(function() { return browse.panel.state === "ok" })
      compare(browse.panel.widgets[0].value, false)
    }

    // Back to the sources with a page on its way: it still arrives, and the next one can be asked for.
    function test_back_keeps_the_page_on_its_way() {
      to("source")
      post("test.hold", { route: "source.popular" })
      browse.userMore()
      wait(150)
      browse.run("browse.back")
      post("test.release")
      tryVerify(function() { return browse.listing.state === "ok" && browse.listing.page === 2 })
      browse.userMore()
      tryVerify(function() { return browse.listing.page === 3 })
    }

    function test_one_pane_under_700() {
      win.width = 690
      to("source")
      verify(browse.stageShown && !browse.sideShown)
      click(control("browse.back"), "back")
      compare(win.ran, ["browse.back"])
      verify(browse.sideShown && !browse.stageShown)
      win.width = 700
      verify(browse.sideShown && browse.stageShown)
    }

    // A delete that waits goes with its screen or its config: later clicks act again.
    function test_a_waiting_delete_does_not_stay_data() { return [{ tag: "feed" }, { tag: "global" }, { tag: "config" }] }
    function test_a_waiting_delete_does_not_stay(data) {
      to("saved-confirm")
      if (data.tag === "feed") browse.openFeed()
      else if (data.tag === "global") browse.searchEverywhere("abc")
      else browse.config = { url: "@URL@", n: Math.random() }
      compare([browse.savedOpen, browse.savedConfirm, browse.feedConfirm, browse.savedNote], [false, false, false, ""])
      // The covers load first: a click that drops one with its load in Qt.callLater warns.
      wait(300)
      click(named("Extensions"), "Extensions")
      compare(browse.screen, "extensions")
    }
    function test_a_config_change_drops_the_note() {
      to("sources")
      browse.run("feed.add")
      verify(browse.savedNote !== "")
      browse.config = { url: "@URL@", n: Math.random() }
      compare(browse.savedNote, "")
    }

    // Page 1 with every manga in the library, and hidden.
    function allHidden(more) {
      to("source")
      click(named("Hide in library"), "Hide in library")
      tryVerify(function() { return browse.prefs.hideInLibrary === "on" })
      wait(100)
      browse.autoPages = 3
      browse.listing = Object.assign({}, browse.listing, { items: browse.listing.items.map(function(m) { return Object.assign({}, m, { inLibrary: true }) }) }, more)
      wait(50)
      compare(browse.gridItems.length, 0)
      win.ran = []
      post("test.log")
    }
    function pages() { return post("test.log").log.filter(function(r) { return r.route === "source.popular" }).length }
    function test_the_notice_keeps_the_guards() {
      allHidden({})
      const notice = row("Every manga here is in your library")
      verify(notice, "the notice shows")
      const at = notice.mapToItem(win, notice.width / 2, notice.height / 2)
      const poke = function() {
        mouseClick(win, at.x, at.y)
        mouseWheel(win, at.x, at.y, 0, -120)
        wait(100)
      }
      win.asking = true
      poke()
      compare(pages(), 0, "under the question")
      win.asking = false
      browse.run("source.search")
      poke()
      compare(pages(), 0, "under the field")
      win.handleKey(Commands.escape())
      mouseClick(win, at.x, at.y)
      wait(100)
      verify(pages() > 0, "then a click loads more")
    }
    function test_try_again_over_hidden_manga() {
      allHidden({ state: "error", message: "no answer" })
      click(control("source.retry"), "Try again")
      compare(win.ran, ["source.retry"])
      verify(pages() > 0)
    }

    // The frame around a field's clear button is the field's too.
    function test_the_frame_by_the_clear_button_data() { return [{ tag: "source", screen: "searched", id: "source.search" }, { tag: "global", screen: "global", id: "global.search" }, { tag: "extensions", screen: "extensions", id: "extensions.filter" }] }
    function test_the_frame_by_the_clear_button(data) {
      to(data.screen)
      if (data.tag === "extensions") extensions.query = "x"
      wait(50)
      const entry = control(data.id), text = entry.field.text
      verify(text !== "")
      const spots = [[entry.width - 2, entry.height / 2], [entry.width - 17, 2], [entry.width - 17, entry.height - 2], [entry.width - 31, entry.height / 2]]
      win.asking = true
      spots.forEach(function(s) {
        mouseClick(entry, s[0], s[1])
        compare([entry.field.activeFocus, keyRoot.activeFocus], [false, true], "under the question, at " + s)
      })
      win.asking = false
      spots.forEach(function(s) {
        mouseClick(entry, s[0], s[1])
        verify(win.editing !== "", "opens at " + s)
        verify(entry.field.activeFocus)
        browse.editing = extensions.editing = ""
        keyRoot.forceActiveFocus()
      })
      click(all(entry, function(i) { return i.icon === "close" && i.tip === "Clear" }, [])[0], "Clear")
      verify(entry.field.text === "" || !entry.visible, "the button still clears")
    }

    // A search in every source from another view closes what was open here.
    function test_a_search_everywhere_closes_the_panels_data() { return ["languages", "filters", "settings", "saved"].map(function(s) { return { tag: s } }) }
    function test_a_search_everywhere_closes_the_panels(data) {
      to(data.tag)
      browse.searchEverywhere("abc")
      compare([browse.scope, browse.panel, browse.languagesOpen, browse.savedOpen], ["global", null, false, false])
    }
    function test_a_saved_setting_still_loads_the_source_again() {
      to("settings")
      click(row("HD"), "HD")
      tryVerify(function() { return browse.panel.saved })
      post("test.log")
      browse.searchEverywhere("abc")
      wait(100)
      compare(pages(), 1)
    }

    function test_a_long_saved_name_ends_before_its_icons() {
      const long = "A search whose name goes on and on for as long as it can, and then on"
      to("searched")
      browse.run("source.save")
      browse.grid.searchField.text = long
      browse.run("source.commit")
      browse.run("source.saved")
      wait(50)
      const name = one(function(i) { return i.text === long && i.elide !== undefined })
      const y = name.mapToItem(win, 0, name.height / 2).y
      const add = all(win, function(i) { return i.command === "feed.addSaved" && Math.abs(i.mapToItem(win, 0, i.height / 2).y - y) < 20 }, [])[0]
      verify(name.truncated)
      verify(name.mapToItem(win, name.width, 0).x <= add.mapToItem(win, 0, 0).x)
    }

    // A click asks nothing of the window's keys, which clear other views' notes.
    function test_a_click_sends_no_key_of_its_own() {
      to("source")
      win.heard = 0
      click(one(function(i) { return i.inLibrary !== undefined && i.title === "Manga 1003" }), "a cover")
      compare([browse.gridCursor, win.heard], [3, 0])
      browse.run("browse.back")
      to("extensions")
      win.heard = 0
      click(row("X2"), "X2")
      compare([extensions.cursorKey, win.heard], ["x2", 0])
      win.asking = true
      click(row("X1"), "X1")
      click(named("Sources"), "Sources")
      compare([extensions.cursorKey, browse.screen, win.heard], ["x2", "extensions", 0])
    }
    function test_answers_work_with_other_keys_data() { return [{ tag: "saved-confirm", id: "source.savedNo" }, { tag: "saved-confirm yes", id: "source.savedYes" }, { tag: "feed-confirm", id: "feed.removeNo" }, { tag: "feed-confirm yes", id: "feed.removeYes" }] }
    function test_answers_work_with_other_keys(data) {
      compare(Commands.bind(JSON.stringify({ "source.savedNo": ["n", "Esc"], "feed.removeNo": ["n", "Esc"] })), [])
      to(data.tag.split(" ")[0])
      click(control(data.id), data.id)
      const ran = win.ran
      Commands.bind("")
      compare(ran, [data.id])
      verify(!browse.confirming)
    }

    // Leaving an extension's details by the header ends them, as Esc and Tab do.
    function test_the_header_ends_the_details_data() { return ["Sources", "Feed", "Extensions"].map(function(s) { return { tag: s } }) }
    function test_the_header_ends_the_details(data) {
      to("details")
      click(named(data.tag), data.tag)
      compare(extensions.details, null)
      click(named("Extensions"), "Extensions")
      compare([browse.scope, extensions.details], ["extensions", null])
    }

    // Two Feed rows of one source: a reply changes its own row and makes none again.
    function test_a_reply_keeps_the_feeds_rows() {
      to("saved")
      browse.run("feed.addSaved")
      browse.run("source.savedClose")
      post("test.hold", { route: "source.latest" })
      browse.openFeed()
      const row0 = function() { return one(function(i) { return i.modelData !== undefined && i.modelData.entry !== undefined && i.index === 0 }) }
      tryVerify(function() { return browse.global.groups.length === 3 && browse.global.groups.filter(function(g) { return g.state === "ok" }).length === 2 })
      const before = row0()
      before.objectName = "kept"
      post("test.release")
      tryVerify(function() { return browse.global.groups.every(function(g) { return g.state === "ok" }) })
      wait(50)
      compare(row0().objectName, "kept")
    }

    // The narrowest window: 560 px less the rail.
    function test_the_header_in_a_narrow_window() {
      to("extensions")
      browse.run("browse.tab")
      win.width = 496
      wait(50)
      const right = function(i) { return i.mapToItem(win, i.width, 0).x }
      const left = function(i) { return i.mapToItem(win, 0, 0).x }
      const row = [named("Feed")].concat(["global.search", "sources.languages", "migrate.batch", "sources.refresh"].map(control))
      for (let i = 1; i < row.length; i++) verify(row[i] && left(row[i]) > right(row[i - 1]), "control " + i)
      verify(right(row[4]) <= win.width)
      click(control("global.search"), "the search")
      compare(browse.editing, "global")
      verify(browse.headField.activeFocus && browse.headField.width > 40)
      verify(left(control("global.search")) > right(named("Feed")))
    }
    function test_migrate_a_source_needs_no_key() {
      to("sources")
      const rows = Commands.commands.filter(function(c) { return c.id === "migrate.batch" })
      const keys = rows.map(function(c) { return c.keys })
      rows.forEach(function(c) { c.keys = [] })
      win.ran = []
      click(control("migrate.batch"), "Migrate a source")
      rows.forEach(function(c, i) { c.keys = keys[i] })
      compare(win.ran, ["migrate.batch"])
    }
    // One pane on the source: what belongs to the sources does not show, or a click would leave the source.
    function test_the_header_over_one_source() {
      win.width = 690
      to("source")
      compare(["sources.languages", "migrate.batch", "sources.refresh"].map(control), [null, null, null])
      browse.run("browse.back")
      verify(["sources.languages", "migrate.batch", "sources.refresh"].map(control).every(function(c) { return c !== null }))
    }

    function test_a_list_rows_cover_has_the_rows_color() {
      to("source")
      click(one(function(i) { return i.text === "list" && i.tipText !== undefined }), "list")
      const cell = one(function(i) { return i.inLibrary !== undefined && i.title === "Manga 1003" })
      const cover = one(function(i) { return i.matte !== undefined && i.title === "Manga 1003" })
      mouseMove(cell, cell.width / 2, cell.height / 2)
      wait(50)
      verify(Qt.colorEqual(cover.matte, browse.theme.elevated), "under the pointer")
      mouseMove(win, 1, win.height - 1)
      wait(50)
      verify(Qt.colorEqual(cover.matte, browse.theme.canvas))
    }
  }
}
