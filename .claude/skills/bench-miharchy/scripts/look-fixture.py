"""Synthetic reading pages with known colors for the look and wide-page screenshots.
  look-fixture.py <bench dir> <real covers dir>
Then, with MIHARCHY_BENCH_DIR=<bench dir>: bench.sh fixture 40, and bench.sh run <label> <tree> ui-look-shots 40 0 on
each surface (BENCH_NATIVE=1 for the native one), with the headless sway at scale 1 and the width to shoot."""
import json, os, sys
from PIL import Image, ImageDraw

bench, covers = sys.argv[1:3]
raw = os.path.join(bench, "fixtures", "raw")
# Known levels and colors: the pixel check reads these back.
BARS = [(0, 0, 0), (64, 64, 64), (128, 128, 128), (192, 192, 192), (255, 255, 255), (200, 40, 40), (40, 160, 60), (40, 60, 200)]

def bars(w, h, label):
    im = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(im)
    for i, c in enumerate(BARS):
        d.rectangle([i * w // len(BARS), 0, (i + 1) * w // len(BARS) - 1, h - 1], fill=c)
    d.rectangle([w // 2 - 140, h // 6, w // 2 + 140, h // 6 + 170], fill=(255, 255, 255), outline=(0, 0, 0), width=8)
    d.text((w // 2, h // 6 + 85), label, fill=(0, 0, 0), anchor="mm", font_size=110)
    return im

def wide(w, h):
    im = Image.new("RGB", (w, h), (200, 40, 40))
    d = ImageDraw.Draw(im)
    d.rectangle([w // 2, 0, w - 1, h - 1], fill=(40, 60, 200))
    for x, label in ((w // 4, "L"), (3 * w // 4, "R")):
        d.text((x, h // 2), label, fill=(255, 255, 255), anchor="mm", font_size=h // 2)
        d.polygon([(x - 80, h // 8 + 100), (x, h // 8), (x + 80, h // 8 + 100)], fill=(255, 255, 255))   # points at the page's top
    return im

manga = os.path.join(raw, "synthetic")
os.makedirs(manga, exist_ok=True)
for n in range(40):
    (wide(2048, 1440) if n == 2 else bars(1440, 2048, str(n + 1))).save(os.path.join(manga, "%03d.png" % n))
strip = os.path.join(raw, "Zero_Scans_synthetic")
os.makedirs(strip, exist_ok=True)
for n in range(10):
    (wide(1380, 690) if n == 1 else bars(690, 700, "s%d" % (n + 1))).save(os.path.join(strip, "%03d.png" % n))
# Taller than eight views: its far slabs are dropped while the reader is at its other end.
bars(1380, 16000, "tall").save(os.path.join(strip, "010.png"))
os.makedirs(os.path.join(bench, "fixtures"), exist_ok=True)
json.dump([{"chapters": 3, "read": 1, "cats": 1}], open(os.path.join(bench, "fixtures", "shape.json"), "w"))
if not os.path.exists(os.path.join(bench, "fixtures", "covers")):
    os.symlink(covers, os.path.join(bench, "fixtures", "covers"))
print("synthetic raw pages in", raw)
