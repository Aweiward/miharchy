import QtQml

// Test stand-in for Quickshell.Io's FileView: every file fails to load.
QtObject {
  property string path: ""
  property bool watchChanges: false
  property bool printErrors: true
  signal loaded()
  signal loadFailed()
  signal fileChanged()
  property bool preload: true
  property bool blockWrites: false
  signal saveFailed()
  function text() { return "" }
  function reload() {}
}
