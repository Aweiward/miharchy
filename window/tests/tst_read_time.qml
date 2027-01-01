import QtQuick
import QtTest
import "@WINDOW@"

// The real ReaderView and StatsView against read-time.test.js's stand-in for
// core, which records what they send.
Item {
  width: 800
  height: 600

  ReaderView {
    id: view
    anchors.fill: parent
    theme: Theme {}
    covered: stats.open
  }

  StatsView {
    id: stats
    theme: Theme {}
    settle: view.settled
  }

  TestCase {
    name: "ReadTime"
    when: windowShown

    function open() {
      view.start({ id: 1, title: "x", readingMode: "", longStrip: false }, [{ id: 2, name: "a", number: 1, read: false, scanlator: "", sourceOrder: 0 }], 2, "paged-ltr", false)
    }

    function mark(name) {
      var xhr = new XMLHttpRequest()
      xhr.open("POST", "@URL@/api/test.mark", false)
      xhr.send(JSON.stringify({ name: name }))
    }

    function test_readTime() {
      view.config = { url: "@URL@", secret: "" }
      stats.config = view.config

      mark("error")
      open()
      tryVerify(function() { return view.reader.state === "error" }, 5000)
      wait(1500)
      view.run("reader.retry")
      tryVerify(function() { return view.reader.state === "ok" }, 5000)
      wait(400)
      view.close()
      wait(500)

      mark("covered")
      open()
      tryVerify(function() { return view.reader.state === "ok" }, 5000)
      wait(300)
      stats.run("stats.open")
      wait(1500)
      stats.run("stats.close")
      wait(300)
      view.close()
      wait(500)
    }
  }
}
