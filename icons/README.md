# Miharchy mark: the M and its slash

The mark is an M cut by a red slash. The slash's sharp tip overhangs the M's right edge. The approved brand sheet is the reference: every number below is measured on it.

The palette is night `#111216`, light `#F4F4F6` and red `#E53935`.

## Which file

| File | Use |
| --- | --- |
| `miharchy.svg` | The app icon: launcher entry, notifications, the site's favicon. A night tile with a light outline, a light M and a red slash. |
| `miharchy-symbolic.svg` | The mark alone in `currentColor`. Paths: `m`, `slash`. |
| `miharchy-wordmark-on-dark.svg` | The lockup for dark backgrounds: a light M and `MIHARCHY`, a red slash. |
| `miharchy-wordmark-on-light.svg` | The lockup for light backgrounds, all in night. |

`plugin/MiharchyIcon.qml` draws the symbolic mark in the bar: `color` for the M, `slashColor` for the slash. Leave `slashColor` on `color` and the whole mark tints with the theme. The slash turns green while a sync runs.

## Geometry

The units are the sheet's pixels, with the M's top-left corner at the origin.

| Part | Measure |
| --- | --- |
| M | 270 wide, 277 high. The top is two diagonals that meet the sides in sharp points. |
| Diagonals | 1.3 across per 1 down, 90 across. |
| Legs | 59 wide. Their bottoms are cut on the same slant as the right diagonal. |
| Slash | A triangle. Its top edge runs parallel to the right diagonal. Its tip overhangs the M by 16. |
| Gaps | Every gap between the slash and the M is 18. |

The app icon puts the M at the center of a 448 tile, with a round of 90 and a 7-wide outline. The symbolic mark fills the 48 × 48 grid less 1 on each side. The lockup draws the M at 0.645 of its icon size and `MIHARCHY` at a cap height of 84, a stroke of 17.5 and outer corners of 22.

## Change the mark

1. Edit the numbers in `mark.py`, from a dev checkout. Never run it inside an installed clone.
2. Run `python3 -B icons/mark.py` (`-B` writes no `__pycache__`). It checks that the slash never touches the M and keeps its gap. It writes the four SVGs and prints the symbolic mark's `m` and `slash` paths.
3. Paste the printed paths into the files that embed them: `plugin/MiharchyIcon.qml`, `window/ReadingCard.qml` and the hero in `site/index.html`. `npm test` in `window/` fails until all three match `miharchy-symbolic.svg`.
4. Copy `miharchy.svg` to `site/miharchy.svg` (`site/tools/images.sh` does it too), and render `site/banner.png` again with `site/tools/render/render.js`.
