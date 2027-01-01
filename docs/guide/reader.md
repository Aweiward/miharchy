# Reader

## HUD, side panels & pointer controls

- **Auto-hiding Reader HUD:** Hover the top or bottom edge of the reader, or press `i`, to show the translucent top bar (back button, title, chapter, Chapter list, Bookmark, Settings, and `"…"` menu) and bottom page scrubber (`Prev`, slider, page count, `Next`, reading mode, fit mode, and zoom buttons).
- **Chapter list & Reader settings panels:** Press `t` (or click the chapter-list icon in the HUD) to open the **Chapter list** side panel and jump between chapters without leaving the reader. Press `s` (or click the settings icon) to open the tabbed **Reader settings** side panel (**Reading**, **Display**, **Filters**) with 1-click choice chips, switches, and a live 3×3 tap-zone legend.
- **Zoom & page menu:** Double-click a page or hold `Ctrl`+wheel to zoom smoothly; right-click any page for a context menu with Save page (`S`), Copy page (`Y`), Original pages (`O`), bookmark, and panel toggles.

## Scan cleanup & color filters

**Crop borders.** The reader hides the plain white or black margin around a page. The page file stays as it is: `S` saves it and `Y` copies it whole. Paged reading crops all four sides. The webtoon strip crops only the left and right, so the gap between panels stays. A page never loses more than a quarter from one side, and a page that would keep less than 60% of its area shows whole, so a mostly white text page stays as it is. A wide page that you split shows each half with its own crop. Turn it on or off with the Settings rows "Crop borders (paged)" (on by default) and "Crop borders (webtoon)" (off by default), or in the reader settings panel (`s`).

**Auto levels.** The reader stretches a washed-out page so its darkest part shows black and its lightest part white. It uses one black point and one white point for all three colors, so colors do not shift. A page that already runs from black to white stays as it is, and so does a blank or nearly flat page. Each page and each half of a split page gets its own stretch, from the part that shows. The page file stays as it is: `S` saves it and `Y` copies it unchanged. Turn it on or off with the Settings row "Auto levels" (on by default), or with `s` in the reader.

**Original pages.** `O` in the reader shows the pages as their files have them, without the crop or the levels, and the **reader HUD top bar** shows `"original page"`. Press `O` again to see the cleaned pages. Nothing saves: the next reader you open shows cleaned pages again.

**Mihon color filters.** Under **Reader display** (or the **Filters** tab in `s`), adjust brightness (−75% to +100%), lay a custom color tint over pages in any of 6 blend modes (Default, Multiply, Screen, Overlay, Lighten, Darken), or toggle **Grayscale** and **Invert colors**. None of them change the page file.

**Vibrance and Sharpen.** The Settings rows "Vibrance" and "Sharpen" (in Reader display) go from Off to 100% in steps. Vibrance raises the saturation of the page. Sharpen adds an unsharp mask of one pixel. Both leave the page file as it is: `S` saves it and `Y` copies it unchanged.

## Reading aids & wide pages

**Two-page pairs.** In a two-page view, `x` shifts the pairs by one page for this chapter. Press `x` again to undo it.

**Wide pages & tall images.** In Reader settings (`s` → **Display** or Settings → Reader), configure wide-page split, split invert, and auto-rotate separately for paged and webtoon modes, enable **Split tall images** for oversized long strips, and toggle **Preload next chapter** for instant chapter transitions.

**Hold to pause.** `a` starts or stops auto-scroll. Hold `p` to pause it, and let go to go on.

**Smart background.** The Settings row "Smart background" (in Reader display, off by default) fills the reader behind a page with the color of the page's edge. The reader reads eight points around the page. When they agree on one color, it shows that color. When they do not, or when an edge is transparent, it falls back to `readerTheme` (which defaults to Miharchy's brand canvas unless "Follow the Omarchy theme" is on).
