import QtQml

// Test stand-in for Quickshell.Io's StdioCollector: it collects nothing.
QtObject {
  property string text: ""
  signal streamFinished()
}
