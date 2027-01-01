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
  property var lastToolMenu: null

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
      if (id === "reader.openWeb" || id === "reader.copyLink" || id === "reader.savePage" || id === "reader.copyPage" || id === "reader.setAsCover" || id === "reader.bookmark" || id === "reader.retry") {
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
    onNextManga: win.nextMangaCalls++
  }

  ContextMenu {
    id: menu
    anchors.fill: parent
    theme: look
    blocked: win.paletteOn
    onChosen: function(ids) {
      ids.forEach(function(id) {
        win.ran.push(id)
        if (id === "reader.openWeb" || id === "reader.copyLink" || id === "reader.savePage" || id === "reader.copyPage" || id === "reader.setAsCover") return
        reader.run(id)
      })
    }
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
  }
}
