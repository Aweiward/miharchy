import QtQml

// Test stand-in for Quickshell's ElapsedTimer, on the wall clock.
QtObject {
  property var started: Date.now()
  function elapsedMs() { return Date.now() - started }
}
