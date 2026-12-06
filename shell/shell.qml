import Quickshell
import QtQuick

// The shell root Quickshell loads, a stub on purpose: Quickshell serves
// every file under its root as a qs:@ URL, and Qt writes no compiled-QML
// cache for those. The window sits beside this folder and loads from a
// file:// URL, so Qt caches it.
ShellRoot {
  // Quickshell would reload the window in place when its files change. An
  // update writes them one at a time, so a reload can catch half of it, and
  // it drops the reader without the quit path's save. Q restarts instead.
  settings.watchFiles: false

  Loader {
    source: "file://" + Quickshell.shellDir.split("/").slice(0, -1).concat("window", "Main.qml").map(encodeURIComponent).join("/")
  }
}
