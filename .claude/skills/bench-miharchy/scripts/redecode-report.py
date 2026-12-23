#!/usr/bin/env python3
"""redecode-report.py <label...>: blank frames per change of the redecode scenario. Pixels: a frame is blank when more than
2% of the rows of the pages' places are black from side to side (the synthetic pages have no such row, and the reader's
background is black). Also the surface's own per-frame count. Prints one line per change, then the totals."""
import glob, json, os, sys
from collections import defaultdict
from PIL import Image

bench = os.environ.get("MIHARCHY_BENCH_DIR", os.path.expanduser("~/.cache/miharchy-bench"))


def blank_rows(png, places):
    im = Image.open(png).convert("RGB")
    rows = black = 0
    for _, x, y, w, h in places:
        l, r = x // 8 + 2, (x + w) // 8 - 2
        t, b = y // 8 + 1, (y + h) // 8 - 1
        if r - l < 4 or b <= t:
            continue
        for v in range(t, min(b, im.height)):
            line = im.crop((l, v, min(r, im.width), v + 1)).tobytes()
            rows += 1
            black += max(line) < 10
    return black / rows if rows else 0


bad = False
for label in sys.argv[1:]:
    for res in sorted(glob.glob(f"{bench}/results/{label}/redecode*")):
        name = os.path.basename(res)
        px, worst, shown, count, frames, decodes, revs, reps = defaultdict(list), defaultdict(float), {}, defaultdict(list), defaultdict(list), defaultdict(list), set(), 0
        for path in sorted(glob.glob(res + "/*.json")):
            out = json.load(open(path)); rep = out["rep"]; revs.add(out["rev"]); reps += 1
            for c in out["bench"]["redecode"]["changes"]:
                count[c["change"]].append(c["blankFrames"]); frames[c["change"]].append(c["frames"]); decodes[c["change"]].append(c["decodes"])
            hits = defaultdict(int)
            for line in open(f"{bench}/runs/{label}/{name}-{rep}/window.log", errors="replace"):
                if "BENCH frame " not in line:
                    continue
                f = json.loads(line.split("BENCH frame ", 1)[1])
                png = f"{res}/frames/{rep}-{f['change']}-{f['k']}.png"
                if not os.path.exists(png):
                    continue
                share = blank_rows(png, f["places"])
                hits[f["change"]] += share > 0.02
                if share > worst[f["change"]]:
                    worst[f["change"]], shown[f["change"]] = share, png
            for c in count:
                px[c].append(hits[c])
        print(f"== {label} {name} rev {revs}, {reps} runs (first one a warm-up)")
        print(f"{'change':24} {'frames':>7} {'pixel-blank frames, each run':32} {'worst':>6} {'surface count, each run':28} decodes")
        for c in count:
            print(f"{c:24} {sum(frames[c]):7} {str(px[c]):32} {worst[c]:6.0%} {str(count[c]):28} {decodes[c][-1]}")
        print(f"TOTAL pixel-blank {sum(map(sum, px.values()))}, surface count {sum(map(sum, count.values()))}, frames {sum(map(sum, frames.values()))}")
        bad |= sum(map(sum, px.values())) > 0
        # Native counts its decodes. A change that decodes nothing cannot blank a page, so it proves nothing: these have to.
        idle = [c for c in ("strip-wider", "strip-narrower", "strip-split", "strip-rotate", "strip-levels", "paged-zoomin", "paged-crop") if c in decodes and 0 in decodes[c]]
        if idle:
            print("NO DECODE in", ", ".join(idle)); bad = True
sys.exit(bad)
