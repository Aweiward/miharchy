import QtQuick
import Quickshell
import Quickshell.Io
import "Theme.js" as T

// The active Omarchy theme's colors and font sizes, reloaded live.
QtObject {
  id: theme

  readonly property string home: Quickshell.env("HOME")
  readonly property string themeDir: home + "/.local/state/omarchy/current/theme"

  // Reassigned whole on each load so bindings re-evaluate.
  property var palette: T.parseColors("")
  property var themeShell: ({})
  property var userShell: ({})
  readonly property var shell: T.mergeShell(themeShell, userShell)

  // The color roles (Theme.js).
  readonly property var roles: T.roles({ palette: palette, shell: shell })
  readonly property color canvas: roles.canvas
  readonly property color rail: roles.rail
  readonly property color surface: roles.surface
  readonly property color elevated: roles.elevated
  readonly property color activeFill: roles.activeFill
  readonly property color scrim: roles.scrim
  readonly property color borderSubtle: roles.borderSubtle
  readonly property color borderStrong: roles.borderStrong
  readonly property color textPrimary: roles.textPrimary
  readonly property color textSecondary: roles.textSecondary
  readonly property color textMuted: roles.textMuted
  readonly property color accent: roles.accent
  readonly property color accentFill: roles.accentFill
  readonly property color accentFillHover: roles.accentFillHover
  readonly property color accentFillPressed: roles.accentFillPressed
  readonly property color accentWash: roles.accentWash
  readonly property color accentText: roles.accentText
  readonly property color accentOn: roles.accentOn
  readonly property color download: roles.download
  readonly property color bookmark: roles.bookmark
  readonly property color urgent: roles.urgent

  // The old names, as aliases of the roles.
  readonly property color background: canvas
  readonly property color foreground: textPrimary
  readonly property color muted: textMuted
  readonly property color panel: elevated
  readonly property color panelBorder: borderStrong
  readonly property color selected: activeFill
  // Today's selected text is the accent, which no text role holds.
  readonly property color selectedText: T.surface(shell, palette, "menu.selected-text", null, "accent", 1)

  // "monospace" is the fontconfig alias `omarchy font set` rewrites, as in
  // the shell's Style.qml.
  readonly property string fontFamily: "monospace"
  readonly property int fontSize: T.fontSize(shell, "base-size", 12)
  readonly property int fontSmall: T.fontSize(shell, "body-small", Math.round(fontSize * 0.917))
  readonly property int fontHeading: T.fontSize(shell, "heading", Math.round(fontSize * 1.333))
  readonly property int fontDisplay: T.fontSize(shell, "display", fontSize * 2)

  property FileView colorsFile: FileView {
    path: theme.themeDir + "/colors.toml"
    printErrors: false
    onLoaded: theme.palette = T.parseColors(text())
    onLoadFailed: theme.palette = T.parseColors("")
  }

  property FileView shellFile: FileView {
    path: theme.themeDir + "/shell.toml"
    printErrors: false
    onLoaded: theme.themeShell = T.parseShell(text())
    onLoadFailed: theme.themeShell = ({})
  }

  // `omarchy display text size` writes [font] base-size here.
  property FileView userShellFile: FileView {
    path: theme.home + "/.config/omarchy/shell.toml"
    watchChanges: true
    printErrors: false
    onLoaded: theme.userShell = T.parseShell(text())
    onLoadFailed: theme.userShell = ({})
    onFileChanged: reload()
  }

  // omarchy-theme-set replaces the whole theme directory (rm + mv), which
  // drops any watch on the files inside it, and then rewrites theme.name in
  // place. So theme.name is the one stable file to watch for a switch.
  property FileView themeName: FileView {
    path: theme.home + "/.local/state/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: {
      theme.colorsFile.reload()
      theme.shellFile.reload()
    }
  }
}
