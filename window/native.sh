# Sourced by window/miharchy and by the perf bench (bench-miharchy), so both start the window with the same environment.
# native_pages <qml dir>: when <qml dir> holds the native page surface's module (MiharchyNative, which Setup builds), it
# goes on QML_IMPORT_PATH and the reader draws its pages with it (ReaderView.loadSurface). QV4_GC_TIMELIMIT=1 comes with
# it: the JS collector then works in 1 ms slices, which the surface's page turns need (#433) and which slows the QML
# page view's open. MIHARCHY_NATIVE_PAGES=0 keeps the QML page view: neither is set.
native_pages() {
  [ "${MIHARCHY_NATIVE_PAGES:-}" != 0 ] && [ -f "$1/MiharchyNative/qmldir" ] || return 0
  export QML_IMPORT_PATH="$1${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" QV4_GC_TIMELIMIT=1
}
