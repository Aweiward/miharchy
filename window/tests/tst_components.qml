import QtQuick
import QtTest
import ".."
import "../Commands.js" as Commands

// The shared components (.claude/ui/redesign/SPEC.md section 3): real mouse
// events on each, its fill in each state, and the command a click runs.
// tests/components.test.js runs this file.
Item {
  id: root
  width: 800
  height: 700

  Theme { id: brand }

  Button { id: primary; theme: brand; x: 20; y: 20; text: "Resume"; variant: "primary"; command: "manga.resume"; scope: "manga" }
  Button { id: secondary; theme: brand; x: 140; y: 20; text: "Filter"; command: "library.options"; scope: "library" }
  Button { id: danger; theme: brand; x: 260; y: 20; text: "Remove"; variant: "danger"; icon: "close"; command: "view.setup"; scope: "library" }
  IconButton { id: iconButton; theme: brand; x: 380; y: 20; icon: "random"; tip: "Open a random manga"; command: "library.random"; scope: "library" }
  Chip { id: category; theme: brand; x: 20; y: 100; kind: "category"; text: "All"; count: 24; command: "library.nextCategory"; scope: "library" }
  Chip { id: filter; theme: brand; x: 140; y: 100; text: "Unread" }
  Switch { id: modeSwitch; theme: brand; x: 260; y: 100; command: "mode.incognito"; scope: "library" }
  Field {
    id: field
    theme: brand
    x: 20
    y: 180
    input: textInput
    placeholder: "Search library"
    clearCommand: "library.clearSearch"
    scope: "library"
    TextInput { id: textInput; anchors.fill: parent }
  }
  ResumeBanner { id: banner; theme: brand; x: 20; y: 260; width: 188; scope: "library" }
  Panel {
    id: panel
    theme: brand
    x: 20
    y: 340
    height: 200
    title: "Sort and filter"
    closeCommand: "library.optionsClose"
    scope: "library-options"
  }
  NavRail { id: rail; theme: brand; x: 560; height: 700; windowWidth: 1440; view: "library"; scope: "library" }

  HintBar {
    id: hints
    theme: brand
    x: 20
    y: 580
    scope: ""
    text: "Removed from the library   j k move   x remove   esc clear"
  }

  SignalSpy { id: keys; signalName: "key" }
  SignalSpy { id: runs; signalName: "run" }
  SignalSpy { id: clicks; signalName: "clicked" }

  TestCase {
    name: "Components"
    when: windowShown

    function init() {
      keys.clear()
      runs.clear()
      clicks.clear()
      // Away from every control.
      mouseMove(root, 540, 690)
    }

    function watch(target) {
      keys.target = target
      runs.target = target
    }

    // The command the last key() or run() of the watched control ran in scope.
    function ran(scope) {
      if (runs.count) return "run " + runs.signalArguments[0][0]
      if (!keys.count) return ""
      var event = keys.signalArguments[0][0]
      return Commands.dispatch({ view: scope }, Commands.keyEvent(event.key, event.text, event.modifiers))
    }

    function states(control, fills) {
      compare(control.fill, fills[0], "rest")
      mouseMove(control, control.width / 2, control.height / 2)
      tryCompare(control, "hovered", true)
      compare(control.fill, fills[1], "hover")
      mousePress(control)
      compare(control.down, true)
      compare(control.fill, fills[2], "pressed")
      mouseRelease(control)
    }

    function test_buttons_data() {
      return [
        { tag: "primary", control: primary, fills: [brand.accentFill, brand.accentFillHover, brand.accentFillPressed], ran: "manga.resume" },
        { tag: "secondary", control: secondary, fills: [brand.surface, brand.elevated, brand.activeFill], ran: "library.options" },
        { tag: "danger, no key", control: danger, fills: [Qt.color("transparent"), brand.elevated, brand.activeFill], ran: "run view.setup" },
        { tag: "icon", control: iconButton, fills: [Qt.color("transparent"), brand.elevated, brand.activeFill], ran: "library.random" },
        { tag: "category chip", control: category, fills: [brand.surface, brand.elevated, brand.activeFill], ran: "library.nextCategory" },
        { tag: "switch", control: modeSwitch, fills: [brand.canvas, brand.elevated, brand.activeFill], ran: "run mode.incognito" },
        { tag: "banner", control: banner, fills: [brand.accentFill, brand.accentFillHover, brand.accentFillPressed], ran: "library.continue" }
      ]
    }

    function test_buttons(data) {
      watch(data.control)
      states(data.control, data.fills)
      compare(keys.count + runs.count, 1)
      compare(ran(data.control.scope), data.ran)
    }

    function test_chipSelected() {
      filter.selected = true
      compare(filter.fill, brand.accentWash)
      category.selected = true
      compare(category.fill, brand.textPrimary)
      modeSwitch.selected = true
      compare(modeSwitch.fill, brand.accentFill)
      mouseMove(modeSwitch)
      tryCompare(modeSwitch, "fill", brand.accentFillHover)
      filter.selected = category.selected = modeSwitch.selected = false
    }

    function test_chipWithoutACommandOnlyClicks() {
      watch(filter)
      clicks.target = filter
      mouseClick(filter)
      compare(clicks.count, 1)
      compare(keys.count + runs.count, 0)
    }

    function test_theCursorRingIsNotTheHover() {
      mouseMove(secondary)
      tryCompare(secondary, "hovered", true)
      compare(secondary.cursor, false)
      secondary.cursor = true
      compare(secondary.cursorColor, brand.accent)
      compare(secondary.fill, brand.elevated, "hover is a fill step")
      secondary.cursor = false
    }

    function test_disabled() {
      watch(iconButton)
      iconButton.disabled = true
      iconButton.reason = "No server"
      // A click with no move first leaves a MouseArea's containsMouse set.
      mouseMove(iconButton)
      mouseClick(iconButton)
      compare(iconButton.hovered, false)
      compare(iconButton.fill, Qt.color("transparent"))
      compare(iconButton.opacity, 0.4)
      compare(keys.count + runs.count, 0)
      tryCompare(iconButton, "tipShown", true, 1000)
      compare(iconButton.tipText, "No server")
      compare(iconButton.tipKey, "")
      iconButton.disabled = false
    }

    function test_theTooltipShowsLabelAndKey() {
      mouseMove(iconButton)
      compare(iconButton.tipShown, false)
      tryCompare(iconButton, "tipShown", true, 1000)
      compare(iconButton.tipText, "Open a random manga")
      compare(iconButton.tipKey, "z")
      mouseMove(root, 540, 690)
      tryCompare(iconButton, "tipShown", false)
    }

    function test_theTooltipKeyFollowsKeysJson() {
      compare(Commands.bind('{"library.random": "Z"}').length, 0)
      mouseMove(iconButton)
      tryCompare(iconButton, "tipShown", true, 1000)
      // Commands.js is one instance for the components and this file.
      compare(iconButton.tipKey, "Z")
      Commands.bind("")
      mouseMove(root, 540, 690)
    }

    function test_theBannerIgnoresAPressRightAfterACursorMove() {
      watch(banner)
      banner.cursorMoved()
      mouseClick(banner)
      compare(keys.count, 0)
      wait(Application.styleHints.mouseDoubleClickInterval + 50)
      mouseClick(banner)
      compare(ran("library"), "library.continue")
    }

    function test_theBannerLabelFitsItsWidth() {
      banner.chapter = 12
      banner.width = 220
      compare(banner.label, "Resume chapter 12")
      banner.width = 150
      compare(banner.label, "Resume ch. 12")
      banner.width = 70
      compare(banner.label, "")
      banner.chapter = -1
      banner.width = 188
      compare(banner.label, "Resume")
    }

    function test_field() {
      compare(field.focused, false)
      mouseMove(field, 8, 8)
      tryCompare(field, "hovered", true)
      mouseClick(field, 8, 8)
      compare(field.focused, true)
      textInput.text = "abc"
      watch(field)
      clicks.target = null
      // The clear button, at the right end.
      mouseClick(field, field.width - 16, field.height / 2)
      compare(ran("library"), "library.clearSearch")
      textInput.text = ""
      textInput.focus = false
    }

    function test_panel() {
      watch(panel)
      var close = panel.closeButton
      mouseMove(close)
      tryCompare(close, "hovered", true)
      compare(close.fill, brand.activeFill)
      mouseClick(close)
      compare(ran("library-options"), "library.optionsClose")
    }

    function part(label) {
      for (var i = 0; i < hints.children.length; i++) if (hints.children[i].label === label) return hints.children[i]
      return null
    }

    function test_hintBar() {
      watch(hints)
      var note = part("Removed from the library"), move = part("move"), remove = part("remove")
      compare(note.keys, "")
      compare(note.labelColor, brand.textPrimary)
      compare(move.keys, "j k")
      compare(move.labelColor, brand.textMuted)
      compare(move.clickable, false)
      compare(remove.keys, "x")
      compare(remove.fill, Qt.color("transparent"))
      mouseMove(remove)
      tryCompare(remove, "hovered", true)
      compare(remove.fill, brand.activeFill)
      mouseClick(remove)
      compare(keys.count, 1)
      compare(ran("library"), "library.remove")
    }

    function test_hintBarFolds() {
      compare(hints.height, hints.partHeight)
      hints.maxWidth = 150
      var last = part("clear"), more = part("More")
      tryCompare(last, "visible", false)
      compare(more.visible, true)
      compare(hints.placed.lines, 2)
      mouseMove(more)
      mouseClick(more)
      compare(last.visible, true)
      compare(more.label, "Less")
      verify(hints.placed.lines > 2)
      mouseMove(more)
      mouseClick(more)
      compare(last.visible, false)
      hints.maxWidth = Infinity
      tryCompare(last, "visible", true)
      compare(more.visible, false)
    }

    function entry(label) {
      var found = null
      function walk(item) {
        if (item.label === label && item.command !== undefined) found = item
        for (var i = 0; i < item.children.length; i++) walk(item.children[i])
      }
      walk(rail)
      return found
    }

    function test_aShortRailScrollsInsteadOfOverlapping() {
      rail.height = 420
      var commands = entry("Commands"), incognito = entry("Incognito")
      tryVerify(function() { return commands.mapToItem(rail, 0, 0).y >= incognito.mapToItem(rail, 0, incognito.height).y })
      rail.height = 700
    }

    function test_rail_data() {
      return [
        { tag: "Updates", ran: "view.updates" },
        { tag: "History", ran: "view.history" },
        { tag: "Downloads", ran: "downloads.open" },
        { tag: "Sync", ran: "sync.now" },
        { tag: "Downloaded only", ran: "run mode.downloadedOnly" },
        { tag: "Incognito", ran: "run mode.incognito" },
        { tag: "Commands", ran: "palette.open" },
        { tag: "Settings", ran: "view.settings" }
      ]
    }

    function test_rail(data) {
      watch(rail)
      var item = entry(data.tag)
      verify(item, data.tag)
      states(item, [Qt.color("transparent"), brand.elevated, brand.activeFill])
      compare(ran("library"), data.ran)
    }

    function test_railWidthAndActive() {
      compare(rail.width, 222)
      compare(entry("Library").fill, brand.accentWash)
      rail.windowWidth = 1280
      compare(rail.width, 222)
      rail.windowWidth = 1279
      compare(rail.width, 64)
      // In the icon rail a mode that is on has the wash, and every entry a tooltip.
      rail.incognito = true
      compare(entry("Incognito").fill, brand.accentWash)
      compare(entry("Updates").tip, "Updates")
      rail.incognito = false
      rail.windowWidth = 1440
    }
  }
}
