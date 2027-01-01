import QtQuick
import QtTest
import ".."

// The section headers in a real window: the first row keeps General's
// header in view, and a jump to the last row and back returns to the top.
// tests/settings-sections.test.js runs this file.
Item {
  id: root
  width: 900
  height: 500

  SettingsView {
    id: view
    anchors.fill: parent
    theme: Theme {}
    config: ({ url: "http://127.0.0.1:9" })
  }

  Component {
    id: hidden
    SettingsView {
      anchors.fill: parent
      visible: false
      theme: Theme {}
      config: ({ url: "http://127.0.0.1:9" })
    }
  }

  TestCase {
    name: "SettingsSections"
    when: windowShown

    function flick() { return findChild(view, "settingsFlick") }

    // Every Text under item whose text is exactly title.
    function texts(item, title, out) {
      for (let i = 0; i < item.children.length; i++) {
        const c = item.children[i]
        if (c.text === title && c.visible) out.push(c)
        texts(c, title, out)
      }
      return out
    }

    function init() {
      view.trackers = { state: "ok", message: "", error: "", login: null, list: [{ id: 1, name: "MyAnimeList", loggedIn: false }] }
      view.cursor = 0
    }

    function test_first_row_shows_the_general_header_at_the_top() {
      view.cursor = 0
      tryCompare(flick(), "contentY", 0)
      var h = texts(flick().contentItem, "General", [])
      compare(h.length, 1)
      verify(h[0].visible)
      verify(h[0].mapToItem(flick(), 0, 0).y >= 0)
    }

    function test_jump_to_the_last_row_scrolls_and_back_returns_to_the_top() {
      view.cursor = view.trackerStart
      tryVerify(function() { return flick().contentY > 0 })
      view.cursor = 0
      tryCompare(flick(), "contentY", 0)
    }

    // Create a backup is the first thing to open Settings: its row is far down.
    function test_a_first_show_scrolls_to_the_cursor() {
      var late = createTemporaryObject(hidden, root)
      late.visible = true
      late.cursor = late.trackerStart - 1
      tryVerify(function() { return findChild(late, "settingsFlick").contentY > 0 })
    }

    function test_every_section_has_one_header() {
      var titles = ["General", "Sources", "Reader", "Reader display", "Library & updates", "Notifications", "Downloads & folders", "Sync & backups", "Storage   downloads measuring", "Data", "Trackers"]
      for (let i = 0; i < titles.length; i++) compare(texts(flick().contentItem, titles[i], []).length, 1, titles[i])
    }

    function test_tracker_rows_sit_under_the_trackers_header() {
      var h = texts(flick().contentItem, "Trackers", [])[0]
      var r = texts(flick().contentItem, "Update trackers after reading", [])[0]
      var login = texts(flick().contentItem, "MyAnimeList", [])[0]
      var y = function(t) { return t.mapToItem(flick().contentItem, 0, 0).y }
      verify(y(h) < y(r) && y(r) < y(login))
    }
  }
}
