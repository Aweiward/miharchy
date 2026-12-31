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
  property bool asking: false
  readonly property string scope: asking ? "track-ask" : browse.scope === "extensions" && extensions.details ? "extension" : browse.scope
  readonly property string editing: browse.editing || (extensions.editing ? "extensions" : "")

  function handleKey(event) {
    const id = Commands.dispatch({ palette: false, view: scope, editing: editing, confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
    if (id === null) return false
    if (!browse.keys.asking && !extensions.keys.asking) ran.push(id)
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
      active: true
      theme: Theme {}
      onKey: function(event) { event.accepted = win.handleKey(event) }
      onEditEnded: keyRoot.forceActiveFocus()
      onOpenManga: win.opened++
    }
  }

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

    // A row: one click takes the cursor, a double click runs Enter.
    function test_rows() {
      to("sources")
      click(row("S3"), "S3")
      compare([browse.sourceRows[browse.sourceCursor].name, browse.screen], ["S3", "sources"])
      compare(win.ran, [])
      wait(interval())
      mouseDoubleClickSequence(row("S1"))
      compare(win.ran, ["sources.open"])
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
      click(row("S3"), "a source")
      compare(browse.scope, "sources")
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
      mouseDoubleClickSequence(row("S2"))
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
  }
}
