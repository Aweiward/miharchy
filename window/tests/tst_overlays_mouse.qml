import QtQuick
import QtTest
import ".."
import "../Commands.js" as Commands
import "../Menus.js" as Menus
import "../Settings.js" as Settings
import "../Storage.js" as Storage
import "../Migrate.js" as Migrate

// Stage 9 mouse parity, guards, double-click safety, and overlay click-blocking.
// tests/overlays-mouse.test.js runs this file.
Item {
  id: win
  width: 1200
  height: 760

  Theme { id: look }

  property var ran: []
  property var commands: []
  property int underClicks: 0
  property int underRightClicks: 0
  property string shown: "none"
  readonly property var config: ({ url: "http://127.0.0.1:9", secret: "" })

  // Sentinel target under every overlay to prove nothing leaks through.
  Rectangle {
    id: under
    anchors.fill: parent
    color: look.canvas
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onPressed: function(mouse) {
        if (mouse.button === Qt.RightButton) win.underRightClicks++
        else win.underClicks++
      }
    }
  }

  function dispatch(scope, editing, confirming, paletteOn, event) {
    const id = Commands.dispatch({ palette: paletteOn, view: scope, editing: editing, confirming: confirming }, Commands.keyEvent(event.key, event.text, event.modifiers))
    if (id === null) return false
    ran.push(id)
    return id
  }

  SettingsView {
    id: settings
    anchors.fill: parent
    visible: win.shown === "settings"
    theme: look
    config: win.config
    values: Settings.defaults()
    onPicked: function(i) { settings.cursor = i }
    onCommand: function(id) { win.commands.push(id) }
    onKey: function(event) {
      const ed = settings.editing ? "settings" : settings.loginEditing ? "login" : ""
      const id = win.dispatch("settings", ed, false, false, event)
      if (!id) return
      if (id === "settings.activate") {
        const t = Settings.target(settings.cursor, Storage.ACTIONS.length)
        if ("action" in t) settings.runAction(t.action)
        else if (t.row) {
          const act = Settings.activate(t.row, settings.values[t.row.key], [])
          if ("save" in act) {
            const next = Object.assign({}, settings.values)
            next[t.row.key] = act.save
            settings.values = next
          } else if ("edit" in act) {
            settings.editStart = act.edit
            settings.editing = true
          }
        }
      } else if (id === "settings.commit" || id === "settings.cancel") {
        settings.editing = false
      } else if (id === "login.commit" || id === "login.cancel") {
        settings.run(id)
      }
      event.accepted = true
    }
  }

  SetupView {
    id: setup
    anchors.fill: parent
    visible: win.shown === "setup"
    theme: look
    config: win.config
    offers: false
    onKey: function(event) {
      const id = win.dispatch("setup", setup.editing ? "setup" : "", setup.confirming, false, event)
      if (id) {
        if (id === "setup.confirm") {
          // Do not spawn a real shell process in unit tests; just record and clear confirm.
          setup.setup = Object.assign({}, setup.setup, { confirm: null })
        } else {
          setup.run(id)
        }
        event.accepted = true
      }
    }
  }

  LibraryCheckView {
    id: check
    anchors.fill: parent
    visible: win.shown === "check"
    active: visible
    theme: look
    config: win.config
    onKey: function(event) {
      const scope = check.merging ? "check-merge" : "check"
      const id = win.dispatch(scope, "", false, false, event)
      if (id) {
        if (id === "check.activate" && check.current && check.current.kind === "duplicate") {
          check.merge = { copies: [
            { id: 1, title: "Copy A", source: "Src A", missing: false, chapters: 10, read: 5, categories: [], tracks: [] },
            { id: 2, title: "Copy B", source: "Src B", missing: false, chapters: 12, read: 2, categories: [], tracks: [] }
          ], cursor: 0 }
        } else if (id === "check.dismiss") {
          check.selected = {}
        } else if (id !== "check.migrate") {
          check.run(id)
        }
        event.accepted = true
      }
    }
  }

  MigrateView {
    id: migrate
    anchors.fill: parent
    theme: look
    config: win.config
    onKey: function(event) {
      const scope = "migrate-" + migrate.step
      const id = win.dispatch(scope, migrate.editing ? "migrate" : "", false, false, event)
      if (id) {
        if ((id === "migrate.open" || id === "migrate.copy") && migrate.step === "confirm") {
          // Record confirmation without hitting network.
        } else {
          migrate.run(id)
        }
        event.accepted = true
      }
    }
  }

  RestoreView {
    id: restore
    anchors.fill: parent
    theme: look
    config: win.config
    onKey: function(event) {
      const scope = "restore-" + restore.restore.step
      const id = win.dispatch(scope, restore.editing ? "restore" : "", false, false, event)
      if (id) {
        if (id === "restore.commit") {
          restore.restore = { step: "confirm", path: "/tmp/a.tachibk", missingSources: [], missingTrackers: [] }
        } else if (id === "restore.confirm") {
          restore.restore = { step: "running", path: "/tmp/a.tachibk" }
        } else {
          restore.run(id)
        }
        event.accepted = true
      }
    }
  }

  SyncView {
    id: sync
    anchors.fill: parent
    theme: look
    config: win.config
    onKey: function(event) {
      const scope = sync.sync.state === "held" && !sync.healthMode ? "sync-held" : "sync"
      const id = win.dispatch(scope, "", false, false, event)
      if (id) {
        if (id === "sync.apply") sync.sync = { state: "running" }
        else sync.run(id)
        event.accepted = true
      }
    }
  }

  StatsView {
    id: stats
    anchors.fill: parent
    theme: look
    config: win.config
    onKey: function(event) {
      const id = win.dispatch("stats", "", false, false, event)
      if (id) {
        if (id === "stats.close") stats.open = false
        event.accepted = true
      }
    }
  }

  ReadingCard {
    id: card
    anchors.fill: parent
    theme: look
    config: win.config
    onKey: function(event) {
      const id = win.dispatch("reading-card", "", false, false, event)
      if (id) {
        if (id === "readingCard.close") card.open = false
        event.accepted = true
      }
    }
  }

  ContextMenu {
    id: menu
    anchors.fill: parent
    theme: look
    onChosen: function(ids) { ids.forEach(function(id) { win.ran.push(id) }) }
  }

  CommandPalette {
    id: pal
    anchors.fill: parent
    visible: win.shown === "palette"
    theme: look
    onKey: function(event) {
      const id = win.dispatch("library", "", false, true, event)
      if (id === "palette.close") win.shown = "none"
      else if (id === "palette.run") {
        const r = pal.currentRow()
        if (r) win.commands.push(r.id)
        win.shown = "none"
      }
      if (id) event.accepted = true
    }
  }

  TestEvent { id: events }

  TestCase {
    name: "OverlaysMouse"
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

    function button(from, text) {
      return all(from, function(i) { return i.text === text && i.tipText !== undefined }, [])[0] || null
    }
    function control(from, cmd) {
      return all(from, function(i) { return i.command === cmd && i.tipText !== undefined }, [])[0] || null
    }
    function tip(from, text) {
      return all(from, function(i) { return i.tipText === text }, [])[0] || null
    }
    function interval() { return Application.styleHints.mouseDoubleClickInterval + 60 }
    function count(id) { return win.ran.filter(function(r) { return r === id }).length }

    function click(item, x, y) {
      verify(item, "item is visible")
      const px = x === undefined ? item.width / 2 : x
      const py = y === undefined ? item.height / 2 : y
      mouseMove(item, px, py)
      wait(15)
      mouseClick(item, px, py)
      wait(35)
    }

    function twice(item) {
      verify(item, "item is visible")
      const at = item.mapToItem(win, item.width / 2, item.height / 2)
      mouseMove(win, at.x, at.y)
      wait(15)
      mouseClick(win, at.x, at.y)
      wait(30)
      events.mouseClick(win, at.x, at.y, Qt.LeftButton, Qt.NoModifier, -1)
      wait(40)
    }

    function resetAll() {
      win.shown = "none"
      win.ran = []
      win.commands = []
      win.underClicks = 0
      win.underRightClicks = 0
      settings.editing = false
      settings.armedAction = -1
      settings.cursor = 0
      settings.keyScope = "settings"
      settings.blocked = false
      setup.editing = false
      setup.keyScope = "setup"
      setup.blocked = false
      check.merge = null
      check.selected = {}
      check.showDismissed = false
      check.keyScope = Qt.binding(function() { return check.merging ? "check-merge" : "check" })
      check.blocked = false
      migrate.step = ""
      migrate.editing = false
      migrate.keyScope = Qt.binding(function() { return "migrate-" + migrate.step })
      migrate.blocked = false
      restore.open = false
      restore.keyScope = Qt.binding(function() { return "restore-" + restore.restore.step })
      restore.blocked = false
      sync.open = false
      sync.mode = "sync"
      sync.sync = { state: "idle" }
      sync.keyScope = Qt.binding(function() { return sync.sync.state === "held" && !sync.healthMode ? "sync-held" : "sync" })
      sync.blocked = false
      stats.open = false
      stats.keyScope = "stats"
      stats.blocked = false
      card.open = false
      card.keyScope = "reading-card"
      card.blocked = false
      menu.close()
      menu.blocked = false
      wait(interval())
    }

    function test_settings_switches_buttons_confirms_and_guards() {
      resetAll()
      win.shown = "settings"
      settings.values = Settings.defaults()
      wait(60)

      // One click on Switch toggles immediately.
      const sw = all(settings, function(i) { return i.selected !== undefined && i.width > 20 && i.height > 15 && i.height < 28 && i.radius === i.height / 2 }, [])[0]
      verify(sw, "first switch shows")
      const before = settings.values.downloadedOnly
      click(sw)
      compare(settings.values.downloadedOnly, !before)

      // Shortcut button runs view.setup via command signal.
      click(button(settings, "Setup"))
      compare(win.commands, ["view.setup"])

      // Guard: when tracker question or downloads holds keyScope, clicks do nothing.
      win.ran = []
      win.commands = []
      settings.keyScope = "track-ask"
      click(sw)
      click(button(settings, "Setup"))
      compare(win.ran, [])
      compare(win.commands, [])
      settings.keyScope = "downloads"
      click(button(settings, "Setup"))
      compare(win.commands, [])
      settings.keyScope = "settings"
      settings.blocked = true
      click(button(settings, "Setup"))
      compare(win.commands, [])
      settings.blocked = false

      // Scroll down to Data actions: double click on Clear the database must ONLY arm, never confirm!
      settings.cursor = Settings.MAIN.length + 1
      wait(80)
      win.ran = []
      const runBtn = all(settings, function(i) { return i.text === "Run" && i.variant === "danger" }, [])[0]
      verify(runBtn, "Data action Run button shows")
      twice(runBtn)
      compare(settings.armedAction, 0, "armed only")
      compare(count("settings.activate"), 1, "double click ran once")

      // Armed confirm drops when overlay takes keys.
      settings.keyScope = "downloads"
      compare(settings.armedAction, -1, "disarmed when overlay opened")
      settings.keyScope = "settings"
      wait(interval())

      // Arm again, wait, then Keep cancels.
      click(runBtn)
      compare(settings.armedAction, 0)
      wait(interval())
      click(button(settings, "Keep"))
      compare(settings.armedAction, -1)
    }

    function test_setup_double_click_never_confirms_and_guards() {
      resetAll()
      win.shown = "setup"
      setup.setup = {
        probe: { coreSource: "1", coreInstalled: "", coreUnitEnabled: false, coreUnitActive: false, coreUnitCurrent: false, coreConfig: false, launcher: false },
        server: null, flare: null, move: null, phones: null, syncthing: null,
        job: "", confirm: null, results: {}
      }
      setup.cursor = 0
      wait(60)

      const runBtn = all(setup, function(i) { return i.text === "Run" && i.tipText !== undefined }, [])[0]
      verify(runBtn, "step Run button shows")
      twice(runBtn)
      verify(setup.confirming, "confirm opened")
      compare(count("setup.activate"), 1)
      compare(count("setup.confirm"), 0, "double click never confirmed")

      // While confirming, clicking step Run does nothing.
      wait(interval())
      click(button(setup, "Cancel"))
      verify(!setup.confirming)
      compare(count("setup.cancel"), 1)

      // Guard: blocked or wrong scope ignores clicks.
      setup.keyScope = "track-ask"
      win.ran = []
      click(runBtn)
      compare(win.ran, [])
    }

    function test_library_check_merge_double_click_and_scrim_block() {
      resetAll()
      win.shown = "check"
      check.check = {
        state: "ok", message: "",
        problems: [
          { key: "duplicate:1", kind: "duplicate", mangaId: 1, title: "Alpha", sourceId: "1", source: "Src A", reason: "Also in the library", pkgName: "", others: [2], dismissals: {}, dismissed: false },
          { key: "empty:3", kind: "empty", mangaId: 3, title: "Beta", sourceId: "1", source: "Src A", reason: "No chapters", pkgName: "", others: [], dismissals: {}, dismissed: false }
        ]
      }
      wait(60)

      // Double click on Merge button opens merge panel and never confirms Keep this one!
      const mergeBtn = button(check, "Merge")
      verify(mergeBtn, "Merge button shows")
      twice(mergeBtn)
      verify(check.merging, "merge panel opened")
      compare(count("check.activate"), 1)
      compare(count("check.mergeKeep"), 0, "double click never confirmed merge")

      // Click and right-click outside merge panel do NOT reach underlying rows or under item.
      win.underClicks = 0
      win.underRightClicks = 0
      mouseClick(win, 10, 10)
      mouseClick(win, 10, 10, Qt.RightButton)
      wait(30)
      compare(win.underClicks, 0)
      compare(win.underRightClicks, 0)
      verify(check.merging, "still open")

      wait(interval())
      click(button(check, "Keep this one"))
      verify(!check.merging)
      compare(count("check.mergeKeep"), 1)

      // Double click on Dismiss runs once.
      wait(interval())
      win.ran = []
      const dismissBtn = tip(check, "Dismiss")
      verify(dismissBtn)
      twice(dismissBtn)
      compare(count("check.dismiss"), 1)

      // Guard: wrong scope blocks all clicks.
      check.keyScope = "track-ask"
      win.ran = []
      click(button(check, "Dismissed"))
      compare(win.ran, [])
    }

    function test_migrate_match_arrows_confirm_double_click_and_scrim() {
      resetAll()
      const each = [
        { id: 1, title: "One", sourceId: "1", sourceName: "Src1", targets: [{ id: "2", name: "Src2" }] }
      ]
      let b = Migrate.batch(each)
      b = Migrate.reduceBatch(b, 0, { type: "request", now: 1 })
      b = Migrate.reduceBatch(b, 0, { type: "reply", attempt: 1, reply: { state: "ok", data: { mangas: [
        { id: 10, title: "One", thumbnailUrl: "", inLibrary: false },
        { id: 11, title: "One Two", thumbnailUrl: "", inLibrary: false }
      ] } }, config: win.config })
      migrate.batchMode = true
      migrate.batch = b
      migrate.cursor = 0
      migrate.step = "match"
      wait(60)

      const initialPick = migrate.batch.picks[0]
      const nextArrow = tip(migrate, "Next match")
      const prevArrow = tip(migrate, "Previous match")
      verify(nextArrow && prevArrow, "match arrows show")

      // Rapid clicks on arrows step cleanly.
      click(nextArrow)
      compare(migrate.batch.picks[0], initialPick + 1)
      click(prevArrow)
      compare(migrate.batch.picks[0], initialPick)

      // Double click on Continue moves to confirm and does NOT also trigger Migrate!
      wait(interval())
      win.ran = []
      twice(button(migrate, "Continue"))
      compare(migrate.step, "confirm")
      compare(count("migrate.open"), 1, "only entered confirm, did not migrate")

      // Double click on Migrate runs once.
      wait(interval())
      win.ran = []
      twice(button(migrate, "Migrate"))
      compare(count("migrate.open"), 1, "Migrate ran once")

      // Checkboxes toggle on one click.
      wait(interval())
      const beforeDl = migrate.deleteDownloads
      click(control(migrate, "migrate.downloads"))
      compare(migrate.deleteDownloads, !beforeDl)

      // Clicks on Migrate overlay never reach under.
      win.underClicks = 0
      win.underRightClicks = 0
      mouseClick(win, 10, 10)
      mouseClick(win, 10, 10, Qt.RightButton)
      compare(win.underClicks, 0)
      compare(win.underRightClicks, 0)

      // Guard: blocked under tracker question.
      migrate.keyScope = "track-ask"
      win.ran = []
      click(button(migrate, "Copy"))
      compare(win.ran, [])
    }

    function test_restore_sync_stats_card_double_click_and_scrim() {
      resetAll()
      // Restore: Check -> confirm; double click on Restore runs once; scrim blocks.
      restore.openFile("/tmp/a.tachibk")
      wait(60)
      twice(button(restore, "Check"))
      compare(restore.restore.step, "confirm")
      compare(count("restore.confirm"), 0, "double click on Check did not confirm Restore")
      wait(interval())
      win.ran = []
      twice(button(restore, "Restore"))
      compare(count("restore.confirm"), 1, "double click on Restore ran once")
      win.underClicks = 0
      mouseClick(win, 10, 10)
      mouseClick(win, 10, 10, Qt.RightButton)
      compare(win.underClicks + win.underRightClicks, 0)

      // Sync held: double click on Apply runs once; scrim blocks; health hides Apply.
      resetAll()
      sync.mode = "sync"
      sync.sync = { state: "held", backup: "p.tachibk", changes: ["removed 50 manga"] }
      sync.open = true
      wait(interval())
      twice(button(sync, "Apply"))
      compare(count("sync.apply"), 1, "Apply ran once")
      win.underClicks = 0
      mouseClick(win, 10, 10)
      mouseClick(win, 10, 10, Qt.RightButton)
      compare(win.underClicks + win.underRightClicks, 0)

      // Stats: reload and close buttons work; scrim blocks; guard blocks.
      resetAll()
      stats.phase = "ok"
      stats.rows = [{ value: "10", label: "In library" }]
      stats.open = true
      wait(60)
      click(tip(stats, "Count again"))
      compare(count("stats.reload"), 1)
      stats.keyScope = "track-ask"
      win.ran = []
      click(tip(stats, "Count again"))
      compare(win.ran, [])
      stats.keyScope = "stats"
      win.underClicks = 0
      mouseClick(win, 10, 10)
      mouseClick(win, 10, 10, Qt.RightButton)
      compare(win.underClicks + win.underRightClicks, 0)

      // ReadingCard: header buttons work; scrim blocks.
      resetAll()
      card.phase = "ok"
      card.card = { range: "Dec 24 - 30", chapters: 5, inProgress: 2, streak: 3, covers: [], line: "" }
      card.open = true
      wait(60)
      click(button(card, "Hide covers"))
      compare(count("readingCard.covers"), 1)
      click(button(card, "Copy"))
      compare(count("readingCard.copy"), 1)
      win.underClicks = 0
      mouseClick(win, 10, 10)
      mouseClick(win, 10, 10, Qt.RightButton)
      compare(win.underClicks + win.underRightClicks, 0)
    }

    function test_palette_one_click_and_clicks_under_palette_and_menu() {
      resetAll()
      win.shown = "palette"
      pal.open()
      wait(60)

      // Right-click on scrim does NOT leak under palette.
      win.underClicks = 0
      win.underRightClicks = 0
      mouseClick(win, 10, 10, Qt.RightButton)
      wait(30)
      compare(win.underRightClicks, 0)
      compare(win.shown, "palette")

      // Left-click on scrim closes palette and does NOT leak under palette.
      mouseClick(win, 10, 10, Qt.LeftButton)
      wait(30)
      compare(win.underClicks, 0)
      compare(win.shown, "none")

      // One click on a palette row runs it immediately!
      win.shown = "palette"
      pal.open()
      wait(60)
      const firstRow = all(pal, function(i) { return i.modelData !== undefined && i.index === 0 && i.current !== undefined }, [])[0]
      verify(firstRow, "palette row shows")
      click(firstRow)
      compare(win.shown, "none")
      compare(win.commands.length, 1, "one click ran palette command")

      // Context menu: clicks and right-clicks outside close menu and NEVER reach under.
      resetAll()
      menu.show("cover", { config: true, unread: 2, chosen: false, count: 0 }, 200, 150)
      wait(60)
      win.underClicks = 0
      win.underRightClicks = 0
      mouseClick(win, 10, 10, Qt.RightButton)
      wait(30)
      verify(!menu.open)
      compare(win.underClicks + win.underRightClicks, 0, "right-click did not leak under menu")

      // Context menu blocked when palette is open.
      menu.show("cover", { config: true, unread: 2, chosen: false, count: 0 }, 200, 150)
      menu.blocked = true
      wait(40)
      mouseClick(win, 10, 10, Qt.LeftButton)
      verify(menu.open, "blocked menu did not react")
      menu.blocked = false
      menu.close()
    }
  }
}
