import QtQuick
import QtTest
import ".."

// Kevin's bug: in Settings > Trackers, a click on the note under the
// address field took keyboard focus, so Ctrl+V pasted nothing and Enter
// committed an empty address. tests/settings-login.test.js runs this file.
Item {
  id: root
  width: 900
  height: 700

  // Puts the callback address on the clipboard, as the browser's Copy does.
  TextEdit { id: clipboard; visible: false; textFormat: TextEdit.PlainText }

  // Main.qml's key path in short: Enter commits the login, the rest go on
  // to the field, and keyRoot takes any key that reaches it.
  FocusScope {
    anchors.fill: parent
    focus: true
    Keys.onPressed: function(event) { event.accepted = true }

    SettingsView {
      id: view
      anchors.fill: parent
      theme: Theme {}
      // Nothing listens here: the login's request fails and the field reopens.
      config: ({ url: "http://127.0.0.1:9" })
      onKey: function(event) {
        if (event.key === Qt.Key_Return) {
          view.run("login.commit")
          event.accepted = true
        }
      }
    }
  }

  TestCase {
    name: "SettingsLogin"
    when: windowShown

    function field() { return findChild(view, "loginField") }
    function note() { return findChild(view, "loginNote") }

    // The login at its paste step, as the link reply leaves it.
    function init() {
      view.trackers = { state: "ok", message: "", error: "", list: [{ id: 1, name: "MyAnimeList", loggedIn: false, authUrl: "https://myanimelist.net/v1/oauth2/authorize?response_type=code" }],
        login: { trackerId: 1, name: "MyAnimeList", oauth: true, logout: false, step: "paste", url: "https://myanimelist.net/v1/oauth2/authorize?response_type=code", callback: "", username: "", password: "", error: "" } }
      tryVerify(function() { return field().activeFocus }, 1000, "the paste step focuses the field")
    }

    function cleanup() {
      view.trackers = { state: "ok", message: "", error: "", list: [], login: null }
    }

    // QuickTest's keyClick hands focus back to the field, so the focus is
    // checked before it.
    function test_paste_after_a_click_on_the_note_sends_the_address() {
      var url = "https://aweiward.github.io/miharchy/oauth-callback.html?code=def502&state=x"
      clipboard.text = url
      clipboard.selectAll()
      clipboard.copy()
      mouseClick(note(), 20, note().height / 2)
      verify(field().activeFocus, "the note took focus from the field")
      keyClick(Qt.Key_V, Qt.ControlModifier)
      compare(field().text, url)
      // The request fails on its own time, on a loaded machine even before
      // keyClick returns: record the steps as they come.
      var sent = []
      var record = function() { var login = view.trackers.login; if (login && login.step === "sending") sent.push(login.callback) }
      view.trackersChanged.connect(record)
      keyClick(Qt.Key_Return)
      view.trackersChanged.disconnect(record)
      compare(sent, [url])
      tryVerify(function() { return view.trackers.login.step === "paste" }, 5000, "the failed request reopens the field")
    }

    function test_click_anywhere_on_the_field_row_refocuses_it() {
      note().forceActiveFocus()
      mouseClick(field().parent, field().x + 10, 2)
      verify(field().activeFocus)
    }

    function test_ctrl_c_copies_the_note_selection() {
      note().select(0, 5)
      keyClick(Qt.Key_C, Qt.ControlModifier)
      clipboard.text = ""
      clipboard.paste()
      compare(clipboard.text, "Allow")
      compare(field().text, "")
    }

    function test_empty_enter_keeps_the_field_and_its_instructions() {
      keyClick(Qt.Key_Return)
      compare(view.trackers.login.step, "paste")
      verify(field().activeFocus)
      verify(note().text.indexOf("Allow access in the browser") === 0, note().text)
    }
  }
}
