import QtQuick
import QtTest
import "@WINDOW@"
import "@WINDOW@/Browse.js" as Browse

// tests/library-texts.test.js fills in the two marks and runs this file: the
// window's folder and its stand-in core. The wiring is Main.qml's.
Item {
  width: 900
  height: 700

  LibraryView {
    id: library
    anchors.fill: parent
    theme: Theme {}
    config: ({ url: "@URL@" })
    connection: ({ state: "ok", manga: [{ id: 1, title: "Aa", categories: [], genre: [], sourceId: "0", unreadCount: 0 }], categories: [], categoryMeta: {} })
  }

  MangaDetail {
    id: detail
    visible: false
    theme: Theme {}
    config: ({ url: "@URL@" })
    onTextsEdited: library.staleTexts()
  }

  TestCase {
    name: "LibraryTexts"
    when: windowShown

    function fetches() {
      var request = new XMLHttpRequest()
      request.open("POST", "@URL@/api/test.fetches", false)
      request.send("{}")
      return JSON.parse(request.responseText).fetches
    }

    function test_edits_reach_the_search() {
      detail.detail = Browse.detail(1, false)
      // No search: an edit fetches nothing.
      detail.saveNotes()
      wait(300)
      compare(fetches(), 0)

      library.query = "noted"
      library.warm()
      tryVerify(function() { return library.found.length === 1 }, 5000, "the next search reads the edit")

      library.query = "timed"
      compare(library.found.length, 0)
      detail.intervalEditing = true
      detail.setInterval()
      tryVerify(function() { return library.found.length === 1 }, 5000, "a saved interval fetches the texts again")

      library.query = "refreshed"
      compare(library.found.length, 0)
      var refresh = Browse.detail(1, false)
      refresh.step = "fetch"
      detail.detail = refresh
      detail.advance()
      tryVerify(function() { return library.found.length === 1 }, 5000, "a refresh fetches the texts again")
    }
  }
}
