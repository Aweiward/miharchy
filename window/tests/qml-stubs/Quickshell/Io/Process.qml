import QtQml

// Test stand-in for Quickshell.Io's Process: it runs nothing.
QtObject {
  property var command: []
  property bool running: false
  property QtObject stdout
}
