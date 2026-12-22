"""Pixel proof for ui-look-shots.  look-check.py <qml results dir> <native results dir>
Exit status 1 on any failure.
1. Each look on the known bars page against an oracle written from Mihon's ColorFilterPage / ReaderViewModel order:
   gray (saturation 0), invert, then dim as a black overlay (brighten as a gain), then the color filter.
2. QML against native, whole frame: more than 2% of pixels apart fails."""
import sys, os, glob
from PIL import Image, ImageChops, ImageStat

BARS = [(0, 0, 0), (64, 64, 64), (128, 128, 128), (192, 192, 192), (255, 255, 255), (200, 40, 40), (40, 160, 60), (40, 60, 200)]
# (gray, invert, brightness %, tint rgb or None, alpha %, mode)
LOOKS = {
    "plain": (0, 0, 0, None, 0, ""), "gray": (1, 0, 0, None, 0, ""), "invert": (0, 1, 0, None, 0, ""),
    "tint": (0, 0, 0, (255, 152, 0), 50, "default"), "multiply": (0, 0, 0, (255, 152, 0), 80, "multiply"),
    "screen": (0, 0, 0, (41, 98, 255), 50, "screen"), "overlay": (0, 0, 0, (255, 152, 0), 80, "overlay"),
    "lighten": (0, 0, 0, (112, 66, 20), 100, "lighten"), "darken": (0, 0, 0, (112, 66, 20), 100, "darken"),
    "dim": (0, 0, -50, None, 0, ""), "bright": (0, 0, 30, None, 0, ""), "allon": (1, 1, 20, (255, 152, 0), 30, "overlay"),
}

def oracle(color, look):
    gray, invert, bright, tint, alpha, mode = look
    d = [c / 255 for c in color]
    if gray:
        y = 0.213 * d[0] + 0.715 * d[1] + 0.072 * d[2]
        d = [y, y, y]
    if invert:
        d = [1 - v for v in d]
    d = [min(1.0, v * (1 + bright / 100)) if bright > 0 else v * (1 + bright / 100) for v in d]
    if tint:
        a = alpha / 100
        t = [c / 255 for c in tint]
        if mode == "multiply":   # Mihon's Modulate: premultiplied source times destination
            d = [d[i] * t[i] * a for i in range(3)]
        else:
            blend = {"default": lambda s, b: s, "screen": lambda s, b: s + b - s * b,
                     "overlay": lambda s, b: 2 * s * b if b <= 0.5 else 1 - 2 * (1 - s) * (1 - b),
                     "lighten": lambda s, b: max(s, b), "darken": lambda s, b: min(s, b)}[mode]
            d = [d[i] * (1 - a) + blend(t[i], d[i]) * a for i in range(3)]
    return tuple(round(v * 255) for v in d)

def samples(path):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    pw = h * 1440 / 2048   # the bars page fits the view's height, centered
    left = (w - pw) / 2
    return [im.getpixel((int(left + (i + 0.5) * pw / len(BARS)), int(h * 0.75))) for i in range(len(BARS))]

qml, native = sys.argv[1:3]
bad = 0
print("look        worst |shot - oracle| (8-bit)   qml  native   | frame qml vs native: max  mean  px>3")
for name, look in LOOKS.items():
    worst = []
    for d in (qml, native):
        got = samples(os.path.join(d, "look-%s.png" % name))
        worst.append(max(abs(g[i] - oracle(BARS[k], look)[i]) for k, g in enumerate(got) for i in range(3)))
    a, b = (Image.open(os.path.join(d, "look-%s.png" % name)).convert("RGB") for d in (qml, native))
    diff = ImageChops.difference(a, b)
    over = sum(1 for p in diff.getdata() if max(p) > 3) / (a.width * a.height)
    bad += max(worst) > 3
    print("%-10s %40d %6d   | %22d %5.2f %6.3f%%" % (name, worst[0], worst[1], max(x[1] for x in diff.getextrema()), sum(ImageStat.Stat(diff).mean) / 3, over * 100))
for f in sorted(glob.glob(os.path.join(qml, "*.png"))):
    name = os.path.basename(f)
    other = os.path.join(native, name)
    if name.startswith("look-"):
        continue
    if not os.path.exists(other):
        print("%-24s MISSING on native" % name); bad += 1
        continue
    a, b = (Image.open(p).convert("RGB") for p in (f, other))
    diff = ImageChops.difference(a, b)
    over = sum(1 for p in diff.getdata() if max(p) > 3) / (a.width * a.height)
    print("%-24s frame qml vs native: max %3d mean %.2f px>3 %.3f%%%s" % (name, max(x[1] for x in diff.getextrema()), sum(ImageStat.Stat(diff).mean) / 3, over * 100, "  FAIL" if over > 0.02 else ""))
    bad += over > 0.02   # resampled glyph edges stay under 1%
print("failures:", bad)
sys.exit(bad > 0)
