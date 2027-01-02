import QtQuick
import QtTest
import "@WINDOW@"

// The real ReaderView against reader-webview.test.js's stand-in for core.
Item {
  width: 800
  height: 600

  ReaderView {
    id: view
    anchors.fill: parent
    theme: Theme {}
    config: ({ url: "@URL@", secret: "s" })
  }

  TestCase {
    name: "ReaderWebview"
    when: windowShown

    function open() {
      view.start({ id: 1, title: "x", readingMode: "", longStrip: false }, [{ id: 2, name: "a", number: 1, read: false, scanlator: "", sourceOrder: 0 }], 2, "paged-ltr", false)
    }

    function mark(name) {
      var xhr = new XMLHttpRequest()
      xhr.open("POST", "@URL@/api/test.mark", false)
      xhr.send(JSON.stringify({ name: name }))
    }

    function shows(item, prefix) {
      if (String(item.text).indexOf(prefix) === 0) return true
      for (var i = 0; i < item.children.length; i++)
        if (shows(item.children[i], prefix)) return true
      return false
    }

    function test_webviewSocket() {
      var live = findChild(view, "webviewSocket")

      mark("fast")
      open()
      tryVerify(function() { return view.reader.state === "ok" }, 5000)
      wait(700)
      compare(live.socket, null, "a fast open made the socket")
      view.close()

      mark("slow")
      open()
      tryVerify(function() { return view.webviewPresenting }, 5000)
      verify(shows(view, "Check the verification window"))
      mark("release")
      tryVerify(function() { return view.reader.state === "ok" }, 5000)
      verify(!view.webviewPresenting)
      view.close()
    }
  }
}
