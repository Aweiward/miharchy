# Design: reader display pipeline

## What already exists at 24a453e (parity audit at 61a02ae is stale)

| id | state at 24a453e | work |
|---|---|---|
| A43 webtoon split | missing | build |
| A44/A45 invert split order | missing | build |
| A46 rotate wide pages | missing | build |
| A48 page counter toggle | counter is HUD only, no setting | add setting that hides the HUD count |
| A50 brightness | dim only, 0-80% (`readerDim`) | add brighten, cap dim at 75 |
| A51 color filter | 5 preset tints, default blend only | RGBA + 6 blend modes |
| A52/A53 gray, invert | built with `MultiEffect` on the whole page layer (one view-sized FBO) | Mihon weights; no FBO on native |
| A77 reading mode Default | missing | build |

## Mihon v0.21.3 facts (read from source, not from memory)

- Blend modes: Default=SrcOver, Multiply=**Modulate** (premultiplied src x dst, so alpha 0 gives black), Screen, Overlay,
  "Dodge / Lighten"=**Lighten**, "Burn / Darken"=**Darken**. There is no color-dodge or color-burn.
- Order: page layer color matrix (saturation 0, then invert) -> black brightness overlay -> color filter.
- Gray and invert apply to the viewer (pages, transition), not the reader background. Dim and tint apply to all.
- Positive brightness is the Android backlight, not an overlay. Desktop has no per-window backlight.
- Split/rotate: wide = width > height. Rotate wins over split. Rotate is +90 (clockwise), invert -90.
  Webtoon split stacks the halves, right half on top; invert puts the left on top.

## Pipeline

One per-pixel function, `window/look.frag`, used by both surfaces:
saturation (gray/vibrance) -> invert -> brightness gain -> blend. Background color runs the same math in JS
(`Reader.lookColor`, without saturation and invert).

- Dim and default-blend tint only: two `Rectangle`s as today. No shader, no FBO.
- Otherwise native: `PageSurface` swaps each tile node's material for one that runs `look.frag`. No FBO, no VRAM.
  Off = the stock materials, so the off path is unchanged.
- Otherwise QML page view (fallback): `look.frag` as `pagesLayer.layer.effect`, one view-sized FBO (what gray costs today).
- Brighten = gain `rgb * (1 + b)`. Ink stays black; a white wash overlay would gray it. Taste call for Kevin.

## Wide pages

- Paged: `Reader.spread` owns it. Item gets `turn` (0, 90, -90). Native rotates texture coordinates; QML rotates the image.
- Strip: heights come from `Reader` (delegate size). Native transforms pixels on the decode worker; QML remaps in a shader.
