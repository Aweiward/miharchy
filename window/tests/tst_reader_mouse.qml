import QtQuick
import QtTest
import ".."
import "../Chapters.js" as Chapters
import "../Commands.js" as Commands
import "../Menus.js" as Menus
import "../Prefs.js" as Prefs
import "../Reader.js" as Reader
import "../ReaderHud.js" as ReaderHud
import "../Settings.js" as Settings

// Stage 10 mouse parity, nine previously unclickable actions, side panels,
// double-click safety, guards, and tap-zone passthrough at 1440x900 and 1000x700.
// tests/reader-mouse.test.js runs this file.
Item {
  id: win
  width: 1440
  height: 900

  Theme { id: look }

  property var ran: []
  property var commands: []
  property var savedSettings: []
  property int chapterChanges: 0
  property int nextMangaCalls: 0
  property int pageMenus: 0
  property bool trackAskOn: false
  property bool paletteOn: false
  property bool allowRetryRun: false
  property var onNextMangaHook: null
  property real menuGuardX: 0
  property real menuGuardY: 0
  property var lastToolMenu: null

  Timer {
    id: menuGuard
    interval: Application.styleHints.mouseDoubleClickInterval
  }

  function armMenuGuard(x, y) {
    menuGuardX = x
    menuGuardY = y
    menuGuard.restart()
  }

  readonly property string currentScope: {
    if (menu.open) return "menu"
    if (trackAskOn) return "track-ask"
    if (reader.chaptersOpen) return "reader-chapters"
    if (reader.panelOpen) return "reader-settings"
    return "reader"
  }

  function dispatchKey(event) {
    const ed = reader.editing ? "reader" : ""
    const id = Commands.dispatch({ palette: paletteOn, view: currentScope, editing: ed, confirming: false }, Commands.keyEvent(event.key, event.text, event.modifiers))
    if (id === null) return false
    ran.push(id)
    if (id.indexOf("menu.") === 0) menu.run(id)
    else if (id.indexOf("reader.") === 0) {
      // Avoid spawning external xdg-open / wl-copy / network requests in QML unit tests.
      if (id === "reader.openWeb" || id === "reader.copyLink" || id === "reader.savePage" || id === "reader.copyPage" || id === "reader.setAsCover" || id === "reader.bookmark" || (id === "reader.retry" && !win.allowRetryRun)) {
        if (id === "reader.bookmark" && reader.reader) {
          const ch = reader.reader.chapters[reader.reader.index]
          reader.reader = Reader.reduce(reader.reader, { type: "bookmarked", chapterId: ch.id, bookmarked: !ch.bookmarked })
        }
      } else {
        reader.run(id)
      }
    }
    return true
  }

  ReaderView {
    id: reader
    anchors.fill: parent
    theme: look
    config: ({ url: "http://127.0.0.1:9", secret: "" })
    keyScope: win.currentScope
    blocked: win.paletteOn
    tipLayer: win
    menuOpen: menu.open && (menu.kind === "page" || menu.kind === "reader")
    readerMenuOpen: menu.open && menu.kind === "reader"
    values: Settings.defaults()
    onKey: function(event) { event.accepted = win.dispatchKey(event) }
    onCommand: function(id) {
      win.commands.push(id)
      reader.run(id)
    }
    onSetting: function(row, value) {
      win.savedSettings.push({ key: row.key, value: value })
      const next = Object.assign({}, reader.values)
      next[row.key] = value
      reader.values = next
    }
    onMenuRequested: function(x, y) {
      win.pageMenus++
      menu.show("page", reader.menuContext(), x, y)
    }
    onToolMenuRequested: function(kind, context, x, y) {
      win.lastToolMenu = { kind: kind, context: context }
      menu.show(kind, context, x, y)
    }
    onChapterChanged: {
      win.chapterChanges++
      if (menu.open && (menu.kind === "page" || menu.kind === "reader")) menu.close()
    }
    onNextManga: {
      win.nextMangaCalls++
      if (win.onNextMangaHook) win.onNextMangaHook()
    }
  }

  ContextMenu {
    id: menu
    anchors.fill: parent
    theme: look
    blocked: win.paletteOn
    onPointerClosed: function(x, y) {
      if (menu.kind === "reader" || menu.kind === "page") win.armMenuGuard(x, y)
    }
    onChosen: function(ids) {
      ids.forEach(function(id) {
        win.ran.push(id)
        if (id === "reader.openWeb" || id === "reader.copyLink" || id === "reader.savePage" || id === "reader.copyPage" || id === "reader.setAsCover") return
        reader.run(id)
      })
    }
  }

  MouseArea {
    readonly property real radius: 10
    x: win.menuGuardX - radius
    y: win.menuGuardY - radius
    width: radius * 2 + 1
    height: radius * 2 + 1
    visible: menuGuard.running && !menu.open
    acceptedButtons: Qt.AllButtons
    onWheel: function(wheel) { wheel.accepted = false }
  }

  function find(from, test) {
    if (!from) return null
    const kids = from.children || []
    for (let i = 0; i < kids.length; i++) {
      const k = kids[i]
      if (!k.visible) continue
      if (test(k)) return k
      const hit = find(k, test)
      if (hit) return hit
    }
    return null
  }

  function byName(from, name) {
    return find(from, function(i) { return i.objectName === name && i.width > 0 && i.height > 0 })
  }

  function byText(from, text) {
    return find(from, function(i) { return typeof i.text === "string" && i.text === text && i.width > 0 && i.height > 0 })
  }

  // Newest first, matching Chapters.readingOrder() as Reader.open expects.
  function sampleChapters() {
    return [
      { id: 103, name: "Chapter 3", number: 3, read: false, bookmarked: true, downloaded: false, url: "https://example.test/ch3" },
      { id: 102, name: "Chapter 2", number: 2, read: false, bookmarked: false, downloaded: true, url: "https://example.test/ch2" },
      { id: 101, name: "Chapter 1", number: 1, read: true, bookmarked: false, downloaded: true, url: "https://example.test/ch1" }
    ]
  }

  function openChapter(mode, pageIdx, opts) {
    const o = opts || {}
    menu.close()
    win.trackAskOn = false
    win.paletteOn = false
    win.allowRetryRun = false
    win.onNextMangaHook = null
    menuGuard.stop()
    win.ran = []
    win.commands = []
    win.savedSettings = []
    win.chapterChanges = 0
    win.nextMangaCalls = 0
    win.pageMenus = 0
    win.lastToolMenu = null
    reader.values = Object.assign({}, Settings.defaults(), { cropBordersPaged: false, cropBordersWebtoon: false, autoLevels: false, preloadNextChapter: false }, o.values || {})
    const chs = sampleChapters()
    const chId = o.chapterId || 102
    const table = Chapters.PREFS.concat(Chapters.SCANLATOR_PREFS)
    reader.source = { chapters: chs, prefs: Prefs.defaults(table) }
    reader.pagesSeq++
    const pages = []
    for (let i = 0; i < (o.pageCount || 10); i++) pages.push("http://127.0.0.1:9/page/" + chId + "/" + i)
    let st = Reader.open(1, chs, chId, mode || "paged-rtl", false, "Test Manga", o.peek === true, mode || "paged-rtl", "paged-rtl")
    const cur = st.chapters[st.index]
    if (o.failed) {
      st = Reader.reduce(st, { type: "pages", reply: { state: "error", message: "Could not load chapter", kind: "source" }, config: { url: "http://127.0.0.1:9", secret: "" }, now: Date.now() })
    } else {
      st = Reader.reduce(st, { type: "pages", reply: { state: "ok", data: { chapter: cur, pages: pages } }, config: { url: "http://127.0.0.1:9", secret: "" }, now: Date.now() })
      if (pageIdx !== undefined && pageIdx > 0) st = Reader.reduce(st, { type: "goto", page: pageIdx })
      if (o.caughtUp) {
        st = Object.assign({}, st, { transition: { dir: "next", from: cur, to: st.chapters[st.index + 1], caughtUp: 3 } })
      }
    }
    reader.endEdit()
    reader.panelOpen = false
    reader.panelTab = 0
    reader.panelCursor = 0
    reader.chaptersOpen = false
    reader.chaptersCursor = 0
    reader.autoSpeed = 0
    reader.original = false
    reader.zoom = 1
    reader.note = ""
    reader.reader = st
    reader.upNext = o.upNext !== undefined ? o.upNext : { target: { mangaId: 2, chapterId: 201 }, title: "Next Series" }
    reader.hudEvent({ type: "open" })
  }

  TestCase {
    name: "ReaderMouse"
    when: windowShown

    function settle() {
      wait(Application.styleHints.mouseDoubleClickInterval + 40)
    }

    function clickItem(item, x, y) {
      verify(item !== null, "target item must exist")
      const cx = x !== undefined ? x : item.width / 2
      const cy = y !== undefined ? y : item.height / 2
      mouseMove(item, cx, cy)
      mouseClick(item, cx, cy, Qt.LeftButton)
    }

    function dblClickItem(item, x, y) {
      verify(item !== null, "target item must exist")
      const cx = x !== undefined ? x : item.width / 2
      const cy = y !== undefined ? y : item.height / 2
      mouseMove(item, cx, cy)
      mouseDoubleClickSequence(item, cx, cy, Qt.LeftButton)
    }

    function dblClick120(item, x, y) {
      verify(item !== null, "target item must exist")
      const cx = x !== undefined ? x : item.width / 2
      const cy = y !== undefined ? y : item.height / 2
      const pt = item.mapToItem(win, cx, cy)
      mouseMove(win, pt.x, pt.y)
      mouseDoubleClickSequence(win, pt.x, pt.y, Qt.LeftButton, Qt.NoModifier, 120)
    }

    function preloadChapter(chId, pageCount) {
      const ch = win.sampleChapters().filter(function(c) { return c.id === chId })[0]
      const pages = []
      for (let i = 0; i < (pageCount || 10); i++) pages.push("http://127.0.0.1:9/page/" + chId + "/" + i)
      reader.preloaded = {
        id: chId,
        reply: { state: "ok", data: { chapter: ch, pages: pages } },
        config: reader.config,
        page: ""
      }
    }

    function test_01_hud_controls_parity_both_sizes() {
      const sizes = [[1440, 900], [1000, 700]]
      for (let s = 0; s < sizes.length; s++) {
        win.width = sizes[s][0]
        win.height = sizes[s][1]
        wait(20)
        win.openChapter("paged-rtl", 4)
        reader.showHud()
        wait(30)

        // Verify bar colors (elevated at 92%) and heights within EDGE_PX (48).
        const topBar = win.byName(reader, "readerTopBar")
        const bottomBar = win.byName(reader, "readerBottomBar")
        verify(topBar !== null && bottomBar !== null, "HUD bars visible at " + sizes[s])
        compare(topBar.height, look.px(48))
        compare(bottomBar.height, look.px(48))
        verify(Math.abs(topBar.color.a - 0.92) < 0.02, "topBar uses 92% alpha")
        verify(Math.abs(bottomBar.color.a - 0.92) < 0.02, "bottomBar uses 92% alpha")

        // Bookmark
        clickItem(win.byName(reader, "hudBookmarkBtn"))
        compare(win.ran[win.ran.length - 1], "reader.bookmark")
        compare(reader.reader.chapters[reader.reader.index].bookmarked, true)

        // Mode
        const modeBefore = reader.reader.mode
        clickItem(win.byName(reader, "hudModeBtn"))
        compare(win.ran[win.ran.length - 1], "reader.mode")
        verify(reader.reader.mode !== modeBefore)
        // Return to paged-rtl
        while (reader.reader.mode !== "paged-rtl") reader.run("reader.mode")

        // Fit
        const fitBefore = reader.pageFit
        clickItem(win.byName(reader, "hudFitBtn"))
        compare(win.ran[win.ran.length - 1], "reader.fit")
        verify(reader.pageFit !== fitBefore)

        // Zoom in, zoom out, zoom reset
        clickItem(win.byName(reader, "hudZoomInBtn"))
        compare(win.ran[win.ran.length - 1], "reader.zoomIn")
        verify(reader.zoom > 1)
        clickItem(win.byName(reader, "hudZoomInBtn"))
        const zoomed = reader.zoom
        clickItem(win.byName(reader, "hudZoomOutBtn"))
        compare(win.ran[win.ran.length - 1], "reader.zoomOut")
        verify(reader.zoom < zoomed)
        clickItem(win.byName(reader, "hudZoomResetBtn"))
        compare(win.ran[win.ran.length - 1], "reader.zoomReset")
        compare(reader.zoom, 1)

        // Scrubber click near right end -> jumps page
        const scrub = win.byName(reader, "hudScrubber")
        clickItem(scrub, scrub.width * 0.9, scrub.height / 2)
        verify(reader.reader.page >= 8, "scrubber jumps near end at " + sizes[s])
        // Scrubber click near left end -> jumps to page 0
        clickItem(scrub, scrub.width * 0.02, scrub.height / 2)
        compare(reader.reader.page, 0)

        // Go-to-page via hudPageCount + Go (reader.commit) + Cancel (reader.cancel)
        clickItem(win.byName(reader, "hudPageCount"))
        compare(win.ran[win.ran.length - 1], "reader.goto")
        compare(reader.editing, true)
        reader.pageField.text = "7"
        clickItem(win.byName(reader, "readerGotoCommitBtn"))
        compare(win.ran[win.ran.length - 1], "reader.commit")
        compare(reader.editing, false)
        compare(reader.reader.page, 6)
        settle()

        clickItem(win.byName(reader, "hudPageCount"))
        compare(reader.editing, true)
        reader.pageField.text = "2"
        clickItem(win.byName(reader, "readerGotoCancelBtn"))
        compare(win.ran[win.ran.length - 1], "reader.cancel")
        compare(reader.editing, false)
        compare(reader.reader.page, 6, "cancel keeps page")
        settle()

        // Next chapter & previous chapter
        clickItem(win.byName(reader, "hudNextChapterBtn"))
        compare(win.ran[win.ran.length - 1], "reader.nextChapter")
        compare(reader.reader.index, 2)
        // Re-seed pages ok for chapter 3 (and advance pagesSeq so dead-port XHR is ignored)
        reader.pagesSeq++
        reader.reader = Reader.reduce(reader.reader, { type: "pages", reply: { state: "ok", data: { chapter: reader.reader.chapters[2], pages: ["http://127.0.0.1:9/p/0", "http://127.0.0.1:9/p/1"] } }, config: { url: "http://127.0.0.1:9", secret: "" }, now: Date.now() })
        reader.showHud()
        wait(20)
        clickItem(win.byName(reader, "hudPrevChapterBtn"))
        compare(win.ran[win.ran.length - 1], "reader.previousChapter")
        compare(reader.reader.index, 1)
        reader.pagesSeq++

        // Back button closes reader
        reader.showHud()
        wait(20)
        clickItem(win.byName(reader, "hudBackBtn"))
        compare(win.ran[win.ran.length - 1], "reader.close")
        compare(reader.open, false)
      }
      win.width = 1440
      win.height = 900
    }

    function test_02_nine_none_actions_by_click() {
      win.openChapter("paged-rtl", 2, { values: { dualPageView: "always" } })
      reader.showHud()
      wait(30)

      // 1. reader.autoScroll via "…" menu
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      verify(menu.open && menu.kind === "reader", "reader menu opened")
      clickItem(win.byText(menu, "Auto-scroll"))
      compare(win.ran[win.ran.length - 1], "reader.autoScroll")
      verify(reader.autoSpeed > 0, "auto-scroll started")
      wait(20)

      // 2. reader.pause via press-and-hold on auto-scroll chip
      const chip = win.byName(reader, "hudAutoScrollChip")
      verify(chip !== null, "auto-scroll chip visible while running")
      mouseMove(chip, chip.width / 2, chip.height / 2)
      mousePress(chip, chip.width / 2, chip.height / 2, Qt.LeftButton)
      compare(win.ran[win.ran.length - 1], "reader.pause")
      compare(reader.paused, true, "holding chip pauses auto-scroll")
      mouseRelease(chip, chip.width / 2, chip.height / 2, Qt.LeftButton)
      compare(reader.paused, false, "releasing chip resumes auto-scroll")

      // Stop auto-scroll via "…" menu
      settle()
      reader.showHud()
      wait(20)
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      verify(menu.open, "menu reopened")
      clickItem(win.byText(menu, "Stop auto-scroll"))
      compare(reader.autoSpeed, 0)

      // 3. reader.shiftPairs via "…" menu (dualPageView: always)
      settle()
      reader.showHud()
      wait(20)
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      clickItem(win.byText(menu, "Shift two-page pairs"))
      compare(win.ran[win.ran.length - 1], "reader.shiftPairs")
      compare(reader.reader.shifted, true)

      // 4. reader.original via "…" menu
      settle()
      reader.showHud()
      wait(20)
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      clickItem(win.byText(menu, "Original pages"))
      compare(win.ran[win.ran.length - 1], "reader.original")
      compare(reader.original, true)

      // 5. reader.openWeb via "…" menu
      settle()
      reader.showHud()
      wait(20)
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      clickItem(win.byText(menu, "Open in browser"))
      compare(win.ran[win.ran.length - 1], "reader.openWeb")

      // 6. reader.copyLink via "…" menu
      settle()
      reader.showHud()
      wait(20)
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      clickItem(win.byText(menu, "Copy chapter link"))
      compare(win.ran[win.ran.length - 1], "reader.copyLink")

      // 7 & 8. reader.commit & reader.cancel via Go / Cancel buttons
      settle()
      reader.showHud()
      wait(20)
      clickItem(win.byName(reader, "hudPageCount"))
      reader.pageField.text = "5"
      clickItem(win.byName(reader, "readerGotoCommitBtn"))
      compare(win.ran[win.ran.length - 1], "reader.commit")
      compare(reader.reader.page, 4)
      settle()
      clickItem(win.byName(reader, "hudPageCount"))
      reader.pageField.text = "1"
      clickItem(win.byName(reader, "readerGotoCancelBtn"))
      compare(win.ran[win.ran.length - 1], "reader.cancel")
      compare(reader.reader.page, 4)

      // 9. reader.retry via Try again button
      win.openChapter("paged-rtl", 0, { failed: true })
      wait(30)
      const retryBtn = win.byName(reader, "readerRetryBtn")
      verify(retryBtn !== null, "Try again button visible on error")
      clickItem(retryBtn)
      compare(win.ran[win.ran.length - 1], "reader.retry")
    }

    function test_03_settings_and_chapters_panels_and_click_blocking() {
      const sizes = [[1440, 900], [1000, 700]]
      for (let s = 0; s < sizes.length; s++) {
        win.width = sizes[s][0]
        win.height = sizes[s][1]
        wait(20)
        win.openChapter("paged-rtl", 5)
        reader.showHud()
        wait(30)

        // Open Reader settings
        clickItem(win.byName(reader, "hudSettingsBtn"))
        compare(reader.panelOpen, true)
        wait(30)

        // Click on page area under settings backdrop -> closes settings, MUST NOT turn page!
        const pageBefore = reader.reader.page
        // Right-click under settings panel MUST NOT open page menu!
        mouseClick(reader, 120, 450, Qt.RightButton)
        compare(win.pageMenus, 0, "right-click under settings panel blocked")
        compare(reader.panelOpen, true, "right-click leaves settings panel open")
        compare(reader.reader.page, pageBefore, "page unchanged on right-click")

        // Switch tabs via segment chips
        clickItem(win.byName(reader, "panelTab_Display"))
        compare(reader.panelTab, 1)
        compare(win.ran[win.ran.length - 1], "reader.settingsNextTab")
        clickItem(win.byName(reader, "panelTab_Filters"))
        compare(reader.panelTab, 2)
        clickItem(win.byName(reader, "panelTab_Reading"))
        compare(reader.panelTab, 0)
        compare(win.ran[win.ran.length - 1], "reader.settingsPrevTab")
        wait(20)

        // 1-click option chip
        clickItem(win.byName(reader, "tapOpt_tapZonesPaged_l"))
        compare(reader.values.tapZonesPaged, "l")

        // 1-click choice pill
        const speedBefore = reader.values.autoScrollSpeed
        clickItem(win.byName(reader, "settingChoice_autoScrollSpeed"))
        verify(reader.values.autoScrollSpeed !== speedBefore, "choice pill changes in 1 click")

        // 1-click bool switch (on Display tab, visible without scrolling at both 1440x900 and 1000x700)
        clickItem(win.byName(reader, "panelTab_Display"))
        wait(20)
        const splitBefore = reader.values.dualPageSplit
        clickItem(win.byName(reader, "settingSwitch_dualPageSplit"))
        compare(reader.values.dualPageSplit, !splitBefore, "bool switch toggles in 1 click")
        clickItem(win.byName(reader, "panelTab_Reading"))
        wait(20)

        // Left-click outside settings panel closes it without turning page
        settle()
        mouseClick(reader, 120, 450, Qt.LeftButton)
        compare(reader.panelOpen, false, "outside click closes settings")
        compare(reader.reader.page, pageBefore, "outside click does not leak to page tap zone")
        settle()

        // Open Chapter list
        reader.showHud()
        wait(20)
        clickItem(win.byName(reader, "hudChaptersBtn"))
        compare(reader.chaptersOpen, true)
        wait(30)

        // Right-click under chapter list MUST NOT open page menu!
        mouseClick(reader, 120, 450, Qt.RightButton)
        compare(win.pageMenus, 0, "right-click under chapter list blocked")
        compare(reader.chaptersOpen, true)
        compare(reader.reader.page, pageBefore)

        // Click a chapter row -> chooses chapter via reader.chaptersChoose
        const ch1Text = win.byText(reader, "Chapter 1")
        verify(ch1Text !== null, "Chapter 1 row visible at " + sizes[s])
        clickItem(ch1Text)
        compare(win.ran[win.ran.length - 1], "reader.chaptersChoose")
        compare(reader.chaptersOpen, false)
        compare(reader.reader.index, 0)
        settle()

        // Reopen chapter list and verify outside left-click closes it without turning page
        reader.pagesSeq++
        reader.reader = Reader.reduce(reader.reader, { type: "pages", reply: { state: "ok", data: { chapter: reader.reader.chapters[0], pages: ["http://127.0.0.1:9/p/0", "http://127.0.0.1:9/p/1", "http://127.0.0.1:9/p/2", "http://127.0.0.1:9/p/3"] } }, config: { url: "http://127.0.0.1:9", secret: "" }, now: Date.now() })
        reader.reader = Reader.reduce(reader.reader, { type: "goto", page: 2 })
        reader.showHud()
        wait(20)
        clickItem(win.byName(reader, "hudChaptersBtn"))
        compare(reader.chaptersOpen, true)
        wait(20)
        mouseClick(reader, 120, 450, Qt.LeftButton)
        compare(reader.chaptersOpen, false)
        compare(reader.reader.page, 2, "outside click closes chapters without leaking to page")
      }
      win.width = 1440
      win.height = 900
    }

    function test_04_guards_track_ask_palette_and_chapter_change() {
      win.openChapter("paged-rtl", 3)
      reader.showHud()
      wait(30)

      // 1. Guard: tracker question (scope = "track-ask") blocks HUD clicks
      win.trackAskOn = true
      const ranBefore = win.ran.length
      clickItem(win.byName(reader, "hudBookmarkBtn"))
      clickItem(win.byName(reader, "hudSettingsBtn"))
      clickItem(win.byName(reader, "hudMoreBtn"))
      compare(win.ran.length, ranBefore, "HUD buttons blocked during trackAsk")
      compare(menu.open, false)
      compare(reader.panelOpen, false)
      win.trackAskOn = false

      // 2. Guard: palette open (blocked = true) blocks HUD, settings panel, chapter list, go-to
      win.paletteOn = true
      clickItem(win.byName(reader, "hudBookmarkBtn"))
      clickItem(win.byName(reader, "hudModeBtn"))
      compare(win.ran.length, ranBefore, "HUD buttons blocked during palette")

      win.paletteOn = false
      clickItem(win.byName(reader, "hudSettingsBtn"))
      compare(reader.panelOpen, true)
      wait(20)
      win.paletteOn = true
      const keepBefore = reader.values.keepScreenOn
      clickItem(win.byName(reader, "settingSwitch_keepScreenOn"))
      compare(reader.values.keepScreenOn, keepBefore, "settings switch blocked during palette")
      mouseClick(reader, 120, 450, Qt.LeftButton)
      compare(reader.panelOpen, true, "settings backdrop blocked during palette")
      win.paletteOn = false

      // 3. Guard: chapter change while panel is open closes panel, clears note/autoSpeed, emits chapterChanged
      reader.note = "Link copied"
      reader.autoSpeed = 1
      win.chapterChanges = 0
      reader.go({ type: "chapter", delta: 1 })
      compare(reader.panelOpen, false, "chapter change closes settings panel")
      compare(reader.chaptersOpen, false, "chapter change closes chapter list")
      compare(reader.note, "", "chapter change clears note")
      compare(reader.autoSpeed, 0, "chapter change stops auto-scroll")
      compare(win.chapterChanges, 1, "chapterChanged emitted")

      // Chapter change while chapter list and go-to are open
      reader.openChapters()
      compare(reader.chaptersOpen, true)
      reader.go({ type: "chapter", delta: -1 })
      compare(reader.chaptersOpen, false, "chapter change closes chapter list")
      compare(win.chapterChanges, 2)
    }

    function test_05_double_click_one_shot_actions() {
      // Double-click reader.retry runs once
      settle()
      win.openChapter("paged-rtl", 0, { failed: true })
      wait(30)
      dblClickItem(win.byName(reader, "readerRetryBtn"))
      compare(win.ran.filter(function(x) { return x === "reader.retry" }).length, 1, "retry double-click fires once")

      // Double-click catchUpContinue runs once
      settle()
      win.openChapter("paged-rtl", 9, { peek: true, caughtUp: true })
      wait(30)
      dblClickItem(win.byName(reader, "catchUpContinueBtn"))
      compare(win.ran.filter(function(x) { return x === "reader.catchUpContinue" }).length, 1, "catchUpContinue double-click fires once")

      // Double-click catchUpNext runs once
      settle()
      win.openChapter("paged-rtl", 9, { peek: true, caughtUp: true })
      wait(30)
      dblClickItem(win.byName(reader, "catchUpNextBtn"))
      compare(win.ran.filter(function(x) { return x === "reader.catchUpNext" }).length, 1, "catchUpNext double-click fires once")
      compare(win.nextMangaCalls, 1)

      // Double-click reader.close runs once
      settle()
      win.openChapter("paged-rtl", 3)
      reader.showHud()
      wait(30)
      dblClickItem(win.byName(reader, "hudBackBtn"))
      compare(win.ran.filter(function(x) { return x === "reader.close" }).length, 1, "close double-click fires once")

      // Double-click Go (reader.commit) runs once and second press does not turn page
      settle()
      win.openChapter("paged-rtl", 3)
      reader.openEdit()
      wait(30)
      reader.pageField.text = "6"
      dblClickItem(win.byName(reader, "readerGotoCommitBtn"))
      compare(win.ran.filter(function(x) { return x === "reader.commit" }).length, 1, "commit double-click fires once")
      compare(reader.reader.page, 5, "second press of Go double-click did not turn page")

      // Double-click Cancel (reader.cancel) runs once and second press does not turn page
      settle()
      win.openChapter("paged-rtl", 3)
      reader.openEdit()
      wait(30)
      dblClickItem(win.byName(reader, "readerGotoCancelBtn"))
      compare(win.ran.filter(function(x) { return x === "reader.cancel" }).length, 1, "cancel double-click fires once")
      compare(reader.reader.page, 3, "second press of Cancel double-click did not turn page")

      // Double-click outside settings panel closes once and second press does not turn page!
      settle()
      win.openChapter("paged-rtl", 4)
      reader.panelOpen = true
      wait(30)
      mouseMove(reader, 120, 450)
      mouseDoubleClickSequence(reader, 120, 450, Qt.LeftButton)
      compare(reader.panelOpen, false)
      compare(reader.reader.page, 4, "double-click closing settings panel never turns page beneath")

      // Double-click chapter row opens once and second press does not turn page!
      settle()
      win.openChapter("paged-rtl", 4)
      reader.openChapters()
      wait(30)
      dblClickItem(win.byText(reader, "Chapter 1"))
      compare(win.ran.filter(function(x) { return x === "reader.chaptersChoose" }).length, 1, "chapter row double-click fires once")
      compare(reader.reader.index, 0)
    }

    function test_06_tap_zones_with_hud_hidden_and_shown_and_double_tap_zoom() {
      settle()
      win.openChapter("paged-rtl", 4)
      wait(30)
      compare(reader.hudShown, false)

      // Tap left third in RTL -> next page (page 5) with HUD hidden
      mouseClick(reader, reader.width * 0.15, reader.height * 0.5, Qt.LeftButton)
      compare(reader.reader.page, 5, "tap zone turns forward with HUD hidden")

      // Show HUD (armed), tap left third on page -> turns forward (page 6) and dismisses HUD
      settle()
      reader.showHud()
      wait(30)
      compare(reader.hudShown, true)
      mouseClick(reader, reader.width * 0.15, reader.height * 0.5, Qt.LeftButton)
      compare(reader.reader.page, 6, "tap zone turns forward with HUD shown")
      compare(reader.hudShown, false, "page tap dismisses HUD")

      // Show HUD (armed), tap empty space in topBar (middle-left of title text) -> passes through to page tap zone!
      settle()
      reader.showHud()
      wait(30)
      compare(reader.hudShown, true)
      mouseClick(reader, reader.width * 0.15, 24, Qt.LeftButton)
      compare(reader.reader.page, 7, "click on empty topBar space passes through to tap zone")
      compare(reader.hudShown, false)

      // Double-click on page still toggles 2x zoom despite z:100 press recorder!
      settle()
      compare(reader.zoom, 1)
      mouseMove(reader, reader.width * 0.5, reader.height * 0.5)
      mouseDoubleClickSequence(reader, reader.width * 0.5, reader.height * 0.5, Qt.LeftButton)
      compare(reader.zoom, 2, "double-click zoom works on page")
      settle()
      mouseDoubleClickSequence(reader, reader.width * 0.5, reader.height * 0.5, Qt.LeftButton)
      compare(reader.zoom, 1, "second double-click resets zoom")
    }

    // Finding 1: double-click on the next zone on the last page with transition
    // off and next chapter preloaded opens the next chapter at 1x.
    function test_07_f1_double_click_across_chapter_end_no_zoom() {
      settle()
      win.openChapter("paged-rtl", 9, { values: { alwaysShowChapterTransition: false } })
      preloadChapter(103, 10)
      wait(30)
      compare(reader.reader.index, 1)
      compare(reader.reader.page, 9)
      compare(reader.zoom, 1)

      dblClick120(reader, reader.width * 0.15, reader.height * 0.5)
      compare(reader.reader.index, 2, "next chapter opened")
      compare(reader.reader.state, "ok", "preloaded chapter is ready")
      compare(reader.zoom, 1, "double click across chapter end must stay at 1x")
    }

    // Finding 2: double-click on "Continue this manga" or "Try again" must not
    // zoom the page beneath once the button disappears.
    function test_08_f2_double_click_catchup_and_retry_no_zoom() {
      // Continue this manga
      settle()
      win.openChapter("paged-rtl", 9, { peek: true, caughtUp: true })
      preloadChapter(103, 10)
      wait(30)
      const contBtn = win.byName(reader, "catchUpContinueBtn")
      verify(contBtn !== null, "Continue button visible")
      dblClick120(contBtn)
      compare(win.ran.filter(function(x) { return x === "reader.catchUpContinue" }).length, 1, "catchUpContinue runs once")
      compare(reader.caughtUp, 0, "transition dismissed")
      compare(reader.reader.state, "ok", "next chapter ready")
      compare(reader.zoom, 1, "double click on Continue must not zoom the page")

      // Try again
      settle()
      win.openChapter("paged-rtl", 0, { failed: true })
      win.allowRetryRun = true
      preloadChapter(102, 10)
      wait(30)
      const retryBtn = win.byName(reader, "readerRetryBtn")
      verify(retryBtn !== null, "Try again button visible")
      dblClick120(retryBtn)
      compare(win.ran.filter(function(x) { return x === "reader.retry" }).length, 1, "retry runs once")
      compare(reader.reader.state, "ok", "retried chapter ready")
      compare(reader.zoom, 1, "double click on Try again must not zoom the page")
    }

    // Finding 4: double-click on side panel key hints ("esc close", "enter open")
    // must guard against the second press zooming the page beneath.
    function test_09_f4_double_click_panel_hints_no_zoom() {
      // Settings panel "esc close"
      settle()
      win.openChapter("paged-rtl", 4)
      reader.panelOpen = true
      wait(30)
      const settingsCloseHint = win.byText(reader, "close")
      verify(settingsCloseHint !== null, "settings esc close hint visible")
      dblClick120(settingsCloseHint)
      compare(reader.panelOpen, false, "settings closed")
      compare(reader.zoom, 1, "double click on settings esc close hint must not zoom")
      compare(reader.reader.page, 4, "page unchanged after settings hint close")

      // Chapters panel "esc close"
      settle()
      win.openChapter("paged-rtl", 4)
      reader.openChapters()
      wait(30)
      const chCloseHint = win.byText(reader, "close")
      verify(chCloseHint !== null, "chapters esc close hint visible")
      dblClick120(chCloseHint)
      compare(reader.chaptersOpen, false, "chapters closed")
      compare(reader.zoom, 1, "double click on chapters esc close hint must not zoom")
      compare(reader.reader.page, 4, "page unchanged after chapters hint close")

      // Chapters panel "enter open"
      settle()
      win.openChapter("paged-rtl", 4)
      reader.openChapters()
      preloadChapter(101, 10)
      // Move cursor to Chapter 1 (readerIndex 0)
      for (let i = 0; i < reader.chapterRows.length; i++) {
        if (reader.chapterRows[i].readerIndex === 0) {
          reader.chaptersCursor = i
          break
        }
      }
      wait(30)
      const chOpenHint = win.byText(reader, "open")
      verify(chOpenHint !== null, "chapters enter open hint visible")
      dblClick120(chOpenHint)
      compare(reader.chaptersOpen, false, "chapters closed on enter open")
      compare(reader.reader.index, 0, "opened Chapter 1")
      compare(reader.reader.state, "ok", "Chapter 1 ready")
      compare(reader.zoom, 1, "double click on chapters enter open hint must not zoom")
    }

    // Finding 5: panelGuard blocks only a second press within ~10 px and one
    // double-click interval; clicks elsewhere and wheel events go through.
    function test_10_f5_narrow_panel_guard_allows_wheel_and_elsewhere_click() {
      settle()
      win.openChapter("paged-rtl", 4)
      reader.panelOpen = true
      wait(30)

      // Click outside Settings at (400, 450), then click next zone elsewhere (120, 450) 150 ms later.
      mouseClick(reader, 400, 450, Qt.LeftButton)
      compare(reader.panelOpen, false)
      compare(reader.reader.page, 4)
      wait(150)
      mouseClick(reader, 120, 450, Qt.LeftButton)
      compare(reader.reader.page, 5, "page click elsewhere after closing panel turns page")

      // Close Settings by clicking at (400, 450), then wheel right at (400, 450) 150 ms later.
      settle()
      reader.panelOpen = true
      wait(30)
      mouseClick(reader, 400, 450, Qt.LeftButton)
      compare(reader.panelOpen, false)
      wait(150)
      mouseWheel(reader, 400, 450, 0, -120)
      compare(reader.reader.page, 6, "wheel right after closing panel passes through")

      // Double click at same point (120, 450) still blocks the second press.
      settle()
      reader.panelOpen = true
      wait(30)
      dblClick120(reader, 120, 450)
      compare(reader.panelOpen, false)
      compare(reader.reader.page, 6, "second press at closing spot is still blocked")
      compare(reader.zoom, 1, "second press at closing spot must not zoom")
    }

    // Finding 6: auto-scroll chip takes only left presses on itself; right-clicks
    // open the page menu and hover triggers HUD edge dwell.
    function test_11_f6_autoscroll_chip_passes_right_click_and_hover() {
      settle()
      win.openChapter("paged-rtl", 4)
      reader.autoSpeed = 1
      reader.hudEvent({ type: "hide" })
      wait(30)

      const chip = win.byName(reader, "hudAutoScrollChip")
      verify(chip !== null, "auto-scroll chip visible")

      // Right-click on the chip opens the page context menu.
      const pt = chip.mapToItem(reader, chip.width / 2, chip.height / 2)
      mouseMove(reader, pt.x, pt.y)
      mouseClick(reader, pt.x, pt.y, Qt.RightButton)
      compare(win.pageMenus, 1, "right-click on chip passes through to page menu")
      compare(menu.open && menu.kind === "page", true, "page context menu opened")

      // Hover above the chip (inside 48 px top edge) triggers HUD edge dwell while the chip stays put.
      menu.close()
      menuGuard.stop()
      reader.autoSpeed = 1
      reader.hudEvent({ type: "hide" })
      wait(30)
      mouseMove(reader, reader.width / 2, reader.height / 2)
      wait(20)
      compare(reader.hudState.dwellPending, false)
      const chip2 = win.byName(reader, "hudAutoScrollChip")
      verify(chip2 !== null, "auto-scroll chip recreated")
      compare(chip2.y, look.px(58), "chip sits below the 48 px edge band")
      mouseMove(reader, reader.width / 2, 20)
      wait(20)
      compare(reader.hudState.dwellPending, true, "hover in top edge triggers HUD dwell")

      // Press-and-hold left button still pauses and release resumes.
      const pt2 = chip2.mapToItem(reader, chip2.width / 2, chip2.height / 2)
      mouseMove(reader, pt2.x, pt2.y)
      mousePress(reader, pt2.x, pt2.y, Qt.LeftButton)
      compare(reader.paused, true, "left press on chip pauses auto-scroll")
      mouseRelease(reader, pt2.x, pt2.y, Qt.LeftButton)
      compare(reader.paused, false, "left release on chip resumes auto-scroll")
    }

    // Finding 7: scrubMove runs only while scrubbing is true, so clearing
    // scrubbing mid-drag (or changing chapters mid-drag) cannot jump on release.
    function test_12_f7_scrubber_chapter_change_mid_drag() {
      settle()
      win.openChapter("paged-rtl", 1)
      reader.showHud()
      wait(30)

      const scrub = win.byName(reader, "hudScrubber")
      verify(scrub !== null, "scrubber visible")
      mouseMove(scrub, scrub.width * 0.2, scrub.height / 2)
      mousePress(scrub, scrub.width * 0.2, scrub.height / 2, Qt.LeftButton)
      compare(reader.scrubbing, true)

      // Mid-drag scrubbing cleared (as go() does on chapter change): moving
      // and releasing the still-held pointer must not call scrubMove or jump.
      reader.scrubbing = false
      reader.scrubPreview = -1
      mouseMove(scrub, scrub.width * 0.85, scrub.height / 2, -1, Qt.LeftButton)
      compare(reader.scrubPreview, -1, "scrubMove ignored while scrubbing is false")
      mouseRelease(scrub, scrub.width * 0.85, scrub.height / 2, Qt.LeftButton)
      compare(reader.reader.page, 1, "release without scrubbing does not jump")

      // Also verify real chapter change mid-drag keeps the new chapter on page 0.
      settle()
      win.openChapter("paged-rtl", 1)
      preloadChapter(103, 10)
      reader.showHud()
      wait(30)
      const scrub2 = win.byName(reader, "hudScrubber")
      mouseMove(scrub2, scrub2.width * 0.2, scrub2.height / 2)
      mousePress(scrub2, scrub2.width * 0.2, scrub2.height / 2, Qt.LeftButton)
      compare(reader.scrubbing, true)
      reader.run("reader.nextChapter")
      compare(reader.reader.index, 2, "moved to chapter 3")
      compare(reader.scrubbing, false, "scrubbing cleared on chapter change")
      mouseMove(scrub2, scrub2.width * 0.85, scrub2.height / 2, -1, Qt.LeftButton)
      mouseRelease(scrub2, scrub2.width * 0.85, scrub2.height / 2, Qt.LeftButton)
      compare(reader.reader.page, 0, "chapter 3 stays on page 0 after mid-drag release")
    }

    // Finding 9: disabled HUD buttons show a tooltip with the reason.
    function test_13_f9_disabled_hud_button_reason_tooltip() {
      settle()
      win.openChapter("paged-rtl", 2, { chapterId: 101 })
      reader.showHud()
      wait(30)

      const prevBtn = win.byName(reader, "hudPrevChapterBtn")
      verify(prevBtn !== null && prevBtn.disabled, "prev chapter button disabled on first chapter")
      mouseMove(prevBtn, prevBtn.width / 2, prevBtn.height / 2)
      wait(500)
      compare(prevBtn.tipShown, true, "disabled prev button shows tooltip")
      verify(win.byText(win, "No previous chapter") !== null, "tooltip states No previous chapter")

      settle()
      win.openChapter("paged-rtl", 2, { chapterId: 103 })
      reader.showHud()
      wait(30)

      const nextBtn = win.byName(reader, "hudNextChapterBtn")
      verify(nextBtn !== null && nextBtn.disabled, "next chapter button disabled on last chapter")
      mouseMove(nextBtn, nextBtn.width / 2, nextBtn.height / 2)
      wait(500)
      compare(nextBtn.tipShown, true, "disabled next button shows tooltip")
      verify(win.byText(win, "No next chapter") !== null, "tooltip states No next chapter")
    }

    // Review 10b #1: pause chip stays fixed below the 48 px edge band (y = 58)
    // whether the HUD is hidden or shown; resting 600 ms on it then pressing
    // pauses without moving, stopping auto-scroll, or turning a page.
    function test_14_r1_pause_chip_stays_put_after_dwell_and_pauses() {
      settle()
      win.openChapter("paged-rtl", 4, { values: { tapZonesPaged: "l" } })
      reader.autoSpeed = 1
      reader.hudEvent({ type: "hide" })
      wait(30)

      const chip = win.byName(reader, "hudAutoScrollChip")
      verify(chip !== null, "auto-scroll chip visible")
      const yBefore = chip.y
      compare(yBefore, look.px(58), "chip starts at fixed topMargin 58")
      const pt = chip.mapToItem(win, chip.width / 2, chip.height / 2)
      mouseMove(win, pt.x, pt.y)
      wait(600)
      compare(reader.hudShown, false, "resting on chip does not trigger top-edge HUD")
      compare(chip.y, yBefore, "chip does not jump during dwell")

      mousePress(win, pt.x, pt.y, Qt.LeftButton)
      compare(reader.paused, true, "press after 600 ms dwell pauses")
      compare(reader.autoSpeed, 1, "auto-scroll stays running while paused")
      compare(reader.reader.page, 4, "press on chip never turns a page")
      mouseRelease(win, pt.x, pt.y, Qt.LeftButton)
      compare(reader.paused, false, "release resumes auto-scroll")
      compare(reader.autoSpeed, 1, "auto-scroll still running after release")
      compare(reader.reader.page, 4, "page still unchanged after release")

      reader.showHud()
      wait(30)
      compare(chip.y, yBefore, "chip stays at same y when HUD shows")
    }

    // Review 10b #2: narrow menuGuard drops only a second press near the chosen
    // menu row; clicking the next zone 150 ms later or wheeling passes through.
    function test_15_r2_narrow_menu_guard_allows_elsewhere_click_and_wheel() {
      settle()
      win.openChapter("paged-rtl", 4)
      wait(30)

      // Choose "Copy page", then click next zone 150 ms later -> page turns.
      mouseClick(reader, reader.width * 0.5, reader.height * 0.5, Qt.RightButton)
      wait(20)
      verify(menu.open && menu.kind === "page", "page menu opened")
      clickItem(win.byText(menu, "Copy page"))
      compare(menu.open, false)
      wait(150)
      mouseClick(reader, reader.width * 0.15, reader.height * 0.5, Qt.LeftButton)
      compare(reader.reader.page, 5, "next-zone click 150 ms after Copy page turns page")

      // Choose "Copy page", then wheel right at the chosen point 150 ms later -> page turns.
      settle()
      mouseClick(reader, reader.width * 0.5, reader.height * 0.5, Qt.RightButton)
      wait(20)
      const copyRow = win.byText(menu, "Copy page")
      const copyPt = copyRow.mapToItem(win, copyRow.width / 2, copyRow.height / 2)
      clickItem(copyRow)
      wait(150)
      mouseWheel(win, copyPt.x, copyPt.y, 0, -120)
      compare(reader.reader.page, 6, "wheel 150 ms after Copy page turns page")

      // Double-click "Copy page" (120 ms gap) stays at 1x.
      settle()
      mouseClick(reader, reader.width * 0.5, reader.height * 0.5, Qt.RightButton)
      wait(20)
      dblClick120(win.byText(menu, "Copy page"))
      compare(menu.open, false)
      compare(reader.zoom, 1, "double click on Copy page stays at 1x")

      // Double-click "Auto-scroll" in "…" menu (120 ms gap) stays at 1x and keeps running.
      settle()
      reader.showHud()
      wait(20)
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      dblClick120(win.byText(menu, "Auto-scroll"))
      compare(menu.open, false)
      compare(reader.zoom, 1, "double click on Auto-scroll stays at 1x")
      compare(reader.autoSpeed, 1, "double click on Auto-scroll keeps it running")
    }

    // Review 10b #3: double-clicking outside the "…" menu or page menu closes
    // it and guards the second press so the page does not zoom; clicking elsewhere
    // 150 ms later still turns the page.
    function test_16_r3_outside_menu_double_click_no_zoom() {
      settle()
      win.openChapter("paged-rtl", 4)
      reader.showHud()
      wait(20)

      // Double-click outside "…" menu (120 ms gap) -> stays at 1x.
      clickItem(win.byName(reader, "hudMoreBtn"))
      wait(20)
      verify(menu.open && menu.kind === "reader")
      dblClick120(reader, reader.width * 0.5, reader.height * 0.5)
      compare(menu.open, false)
      compare(reader.zoom, 1, "double click outside reader menu must not zoom")
      compare(reader.reader.page, 4)

      // Double-click outside page menu (120 ms gap) -> stays at 1x.
      settle()
      mouseClick(reader, reader.width * 0.5, reader.height * 0.5, Qt.RightButton)
      wait(20)
      verify(menu.open && menu.kind === "page")
      dblClick120(reader, reader.width * 0.25, reader.height * 0.5)
      compare(menu.open, false)
      compare(reader.zoom, 1, "double click outside page menu must not zoom")
      compare(reader.reader.page, 4)

      // Click outside page menu at (25%, 50%), then click next zone elsewhere (15%, 50%) 150 ms later -> turns page.
      settle()
      mouseClick(reader, reader.width * 0.5, reader.height * 0.5, Qt.RightButton)
      wait(20)
      mouseClick(reader, reader.width * 0.25, reader.height * 0.5, Qt.LeftButton)
      compare(menu.open, false)
      wait(150)
      mouseClick(reader, reader.width * 0.15, reader.height * 0.5, Qt.LeftButton)
      compare(reader.reader.page, 5, "click elsewhere 150 ms after outside menu close turns page")
    }

    // Review 10b #4: double-clicking "Next manga" arms panelGuard with carry so
    // it survives start() (sync or async) and drops the second press while staying narrow.
    function test_17_r4_double_click_next_manga_survives_start_no_zoom() {
      function startNextManga() {
        const chs = [{ id: 201, name: "Chapter 1", number: 1, read: false, bookmarked: false, downloaded: true, url: "https://example.test/m2/ch1" }]
        const pages = []
        for (let i = 0; i < 6; i++) pages.push("http://127.0.0.1:9/page/201/" + i)
        if (reader.open) reader.close()
        reader.start({ id: 2, title: "Next Series", readingMode: "paged-rtl", longStrip: false }, chs, 201, "paged-rtl", true)
        reader.pagesSeq++
        reader.pagesIn({ state: "ok", data: { chapter: chs[0], pages: pages } }, reader.config)
      }

      // Synchronous start() during onNextManga: double-click at 120 ms stays at 1x.
      settle()
      win.openChapter("paged-rtl", 9, { peek: true, caughtUp: true })
      win.onNextMangaHook = startNextManga
      wait(30)
      const nextBtn = win.byName(reader, "catchUpNextBtn")
      verify(nextBtn !== null, "Next manga button visible")
      dblClick120(nextBtn)
      compare(win.nextMangaCalls, 1, "Next manga fires once")
      compare(reader.reader.mangaId, 2, "next manga opened")
      compare(reader.reader.state, "ok", "next manga page ready")
      compare(reader.zoom, 1, "double click on Next manga (sync start) must stay at 1x")

      // Asynchronous start() (30 ms after click, before 120 ms press 2): still stays at 1x.
      settle()
      win.openChapter("paged-rtl", 9, { peek: true, caughtUp: true })
      const asyncTimer = Qt.createQmlObject("import QtQuick; Timer { interval: 30; repeat: false }", win)
      asyncTimer.triggered.connect(startNextManga)
      win.onNextMangaHook = function() { asyncTimer.start() }
      wait(30)
      const nextBtn2 = win.byName(reader, "catchUpNextBtn")
      const nextPt2 = nextBtn2.mapToItem(win, nextBtn2.width / 2, nextBtn2.height / 2)
      mouseMove(win, nextPt2.x, nextPt2.y)
      mousePress(win, nextPt2.x, nextPt2.y, Qt.LeftButton)
      mouseRelease(win, nextPt2.x, nextPt2.y, Qt.LeftButton)
      wait(60)
      compare(reader.reader.mangaId, 2, "next manga opened asynchronously")
      compare(reader.reader.state, "ok")
      wait(60)
      mouseDoubleClickSequence(win, nextPt2.x, nextPt2.y, Qt.LeftButton)
      asyncTimer.destroy()
      compare(win.nextMangaCalls, 1, "Next manga fires once (async)")
      compare(reader.reader.page, 0, "second press after async start must not turn page")
      compare(reader.zoom, 1, "double click on Next manga (async start) must stay at 1x")

      // Guard stays narrow: clicking elsewhere 150 ms after clicking Next manga turns the page.
      settle()
      win.openChapter("paged-rtl", 9, { peek: true, caughtUp: true })
      win.onNextMangaHook = startNextManga
      wait(30)
      clickItem(win.byName(reader, "catchUpNextBtn"))
      compare(reader.reader.mangaId, 2)
      compare(reader.reader.page, 0)
      wait(150)
      mouseClick(reader, reader.width * 0.15, reader.height * 0.5, Qt.LeftButton)
      compare(reader.reader.page, 1, "page click elsewhere 150 ms after Next manga turns page")
    }
  }
}
