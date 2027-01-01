import QtQuick
import QtTest
import ".."

// The download queue at the summary line above its rows, where the cursor is
// -1. tests/downloads.test.js runs this file.
Item {
  id: root
  width: 700
  height: 700

  DownloadsView {
    id: view
    anchors.fill: parent
    theme: Theme {}
    open: true
  }

  TestCase {
    name: "Downloads"
    when: windowShown

    function item(id, number) {
      return { state: "QUEUED", progress: 0, tries: 0, error: null, chapter: { id: id, name: "Ch. " + number, mangaId: 5, chapterNumber: number, uploadDate: number },
        manga: { id: 5, title: "Manga", source: { id: "7", name: "Source" } } }
    }

    function test_sortFromTheSummaryLine_data() {
      return [{ tag: "n", command: "downloads.sortNumber" }, { tag: "u", command: "downloads.sortDate" }]
    }

    function test_sortFromTheSummaryLine(data) {
      // Nothing listens here: a send only counts.
      view.config = { url: "http://127.0.0.1:9", secret: "" }
      view.lastRun = { state: "done", label: "Next", queued: [1, 2], failures: [] }
      view.update({ type: "live", data: { state: "STOPPED", queue: [item(1, 2), item(2, 1)] } })
      view.cursor = -1
      var sent = view.seq
      view.run(data.command)
      compare(view.seq, sent + 1, "the sort is sent")
      compare(view.cursor, -1, "the cursor stays on the summary line")
    }

    function test_theHintStaysInANarrowWindow() {
      var bar = null
      for (var i = 0; i < view.children.length; i++) if (view.children[i].maxWidth !== undefined) bar = view.children[i]
      verify(bar, "the hint bar")
      verify(bar.x >= 0, "its left end shows, x " + bar.x)
    }
  }
}
