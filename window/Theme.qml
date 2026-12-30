import QtQuick
import Quickshell
import Quickshell.Io
import "Theme.js" as T

// The window's colors, font and font sizes. The colors are the brand's, or
// with followOmarchy the active Omarchy theme's, reloaded live (ADR 0011).
QtObject {
  id: theme

  readonly property string home: Quickshell.env("HOME")
  readonly property string themeDir: home + "/.local/state/omarchy/current/theme"

  // The setting "Follow the Omarchy theme" (Main.qml). Off, the theme's files are not read.
  property bool followOmarchy: false

  // The theme's two files as text, "" when there is none. null until read:
  // the colors change only once both are in, so no frame is half themed.
  property var colorsText: null
  property var shellText: null
  property var userShell: ({})
  readonly property bool themed: followOmarchy && !!colorsText && shellText !== null
  // The palette in use, the brand's or the theme's, and the shell values.
  readonly property var palette: themed ? T.parseColors(colorsText) : T.BRAND_PALETTE
  readonly property var shell: themed ? T.mergeShell(T.parseShell(shellText), userShell) : userShell

  onFollowOmarchyChanged: if (!followOmarchy) { colorsText = null; shellText = null }

  // The color roles (Theme.js).
  readonly property var roles: T.roles(themed ? { palette: palette, shell: shell, ansi: T.parseAnsi(colorsText) } : T.BRAND)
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
  // The cursor ring while the pane has the keys, and a keycap's outline on accentFill.
  readonly property color cursorIdle: T.idleRing(roles)
  readonly property color fillOutline: T.fillOutline(roles)
  readonly property color badgeInk: T.badgeInk(roles)

  // The old names, as aliases of the roles.
  readonly property color background: canvas
  readonly property color foreground: textPrimary
  readonly property color muted: textMuted
  readonly property color panel: elevated
  readonly property color panelBorder: borderStrong
  readonly property color selected: activeFill
  readonly property color selectedText: textPrimary

  // Inter, shipped with the window so every machine draws the same text.
  // Titles in scripts it lacks fall back to a system font.
  property FontLoader interRegular: FontLoader { source: "fonts/Inter-Regular.ttf" }
  property FontLoader interMedium: FontLoader { source: "fonts/Inter-Medium.ttf" }
  property FontLoader interSemiBold: FontLoader { source: "fonts/Inter-SemiBold.ttf" }
  property FontLoader interBold: FontLoader { source: "fonts/Inter-Bold.ttf" }
  readonly property string fontFamily: interRegular.name
  readonly property int fontSize: T.fontSize(shell, "base-size", 12)
  readonly property int fontSmall: T.fontSize(shell, "body-small", Math.round(fontSize * 0.917))
  readonly property int fontHeading: T.fontSize(shell, "heading", Math.round(fontSize * 1.333))
  readonly property int fontDisplay: T.fontSize(shell, "display", fontSize * 2)
  // A size written for a base font of 12, scaled to the user's.
  function px(n) { return Math.round(n * fontSize / 12) }

  property FileView colorsFile: FileView {
    path: theme.followOmarchy ? theme.themeDir + "/colors.toml" : ""
    printErrors: false
    onLoaded: theme.colorsText = text()
    onLoadFailed: theme.colorsText = ""
  }

  property FileView shellFile: FileView {
    path: theme.followOmarchy ? theme.themeDir + "/shell.toml" : ""
    printErrors: false
    onLoaded: theme.shellText = text()
    onLoadFailed: theme.shellText = ""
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
    path: theme.followOmarchy ? theme.home + "/.local/state/omarchy/current/theme.name" : ""
    watchChanges: true
    printErrors: false
    onFileChanged: {
      theme.colorsFile.reload()
      theme.shellFile.reload()
    }
  }
}
