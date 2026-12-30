# The window ships its own look, on any OS

Status: accepted (2026-12-30). Stage 2 of the window redesign.

The window took its colors and its `monospace` font from the machine. So it looked different on each machine, and a machine without an Omarchy theme got a fallback nobody designed. The window now ships its look: the brand colors and the Inter font. It does not depend on what the OS provides (the "any OS" rule).

- The brand look is the default. "Follow the Omarchy theme" in Settings, off by default, takes the colors from the active Omarchy theme instead. It changes colors only, and applies without a restart. With no theme file, the brand colors stay.
- Inter lives in `window/fonts/` with its license, and `Theme.qml` loads it with `FontLoader`. Japanese, Korean and Chinese text falls back to a system font, because Inter has no glyphs for it.
- The setting is in core's meta (`miharchy.followOmarchyTheme`), so it arrives after the first frame. With the setting on, the window opens in brand colors and then switches.
- The user's Omarchy text size still scales the window in both looks.

## Considered Options

- Follow the Omarchy theme by default. Rejected: the redesign's colors are part of the design, and only an Omarchy theme user sees a theme at all.
- A system font. Rejected: `monospace` and `sans-serif` name a different font on each machine, so layouts cannot be checked once.
- A local copy of the setting, so the first frame has the right colors. Rejected: Miharchy's preferences live in core's meta, and a short flash is cheaper than a second store.

## Consequences

- The repo carries about 1.7 MB of font files, and each user's clone does too.
- A new color needs two values: a brand value and an Omarchy formula in `Theme.js`.
