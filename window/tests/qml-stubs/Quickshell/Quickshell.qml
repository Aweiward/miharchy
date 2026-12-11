pragma Singleton
import QtQml

// Test stand-in for Quickshell's singleton: only what window/ reads in tests.
QtObject {
  function env(name) { return "" }
}
