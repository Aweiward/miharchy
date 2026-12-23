#!/usr/bin/env python3
"""redecode-report.py <label...>: blank frames per change of the redecode scenario. Pixels: a frame is blank when more than
2% of the rows of the pages' places are black from side to side (the synthetic pages have no such row, and the reader's
background is black). Also the surface's own per-frame count, and for a change of layout alone how far any frame is from
the settled one (the old picture has to sit as the new one will). Exits 1 on a blank frame, a frame not saved, a frame off
its settled layout, or a change that decodes nothing."""
import glob, json, os, sys
from collections import defaultdict
from PIL import Image, ImageChops, ImageStat

bench = os.environ.get("MIHARCHY_BENCH_DIR", os.path.expanduser("~/.cache/miharchy-bench"))


LAYOUT = ["strip-" + c for c in ("wider", "narrower", "back", "split", "splitinv", "split-width", "unsplit", "rotate", "rotateinv", "rotate-to-split", "whole")]


def off_layout(frames):
    """The largest mean difference (0 to 255) of a page's place from the same place in the last frame. A page that first
    enters the view because the ones above it shrank has no place yet, and is not compared: that is a load, not a re-decode."""
    last = Image.open(frames[-1][0]).convert("RGB")
    worst = 0
    for png, places in frames:
        im = Image.open(png).convert("RGB")
        for _, x, y, w, h in places:
            box = (x // 8 + 1, y // 8 + 1, (x + w) // 8 - 1, (y + h) // 8 - 1)
            if box[2] > box[0] and box[3] > box[1]:
                worst = max(worst, sum(ImageStat.Stat(ImageChops.difference(im.crop(box), last.crop(box))).mean) / 3)
    return worst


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
    found = sorted(glob.glob(f"{bench}/results/{label}/redecode*"))
    if not found:
        print(f"NO RESULTS for {label} in {bench}"); bad = True
    for res in found:
        name = os.path.basename(res)
        px, worst, shown, count, frames, decodes, revs, reps = defaultdict(list), defaultdict(float), {}, defaultdict(list), defaultdict(list), defaultdict(list), set(), 0
        unsaved, away, mode_real = 0, defaultdict(float), "-real-" in name
        for path in sorted(glob.glob(res + "/*.json")):
            out = json.load(open(path)); rep = out["rep"]; revs.add(out["rev"]); reps += 1
            for c in out["bench"]["redecode"]["changes"]:
                count[c["change"]].append(c["blankFrames"]); frames[c["change"]].append(c["frames"]); decodes[c["change"]].append(c["decodes"])
            hits, pngs = defaultdict(int), defaultdict(list)
            for line in open(f"{bench}/runs/{label}/{name}-{rep}/window.log", errors="replace"):
                if "BENCH frame " not in line:
                    continue
                f = json.loads(line.split("BENCH frame ", 1)[1])
                png = f"{res}/frames/{rep}-{f['change']}-{f['k']}.png"
                if not os.path.exists(png):
                    unsaved += 1
                    continue
                pngs[f["change"]].append((png, f["places"]))
                share = blank_rows(png, f["places"])
                hits[f["change"]] += share > 0.02
                if share > worst[f["change"]]:
                    worst[f["change"]], shown[f["change"]] = share, png
            for c in count:
                px[c].append(hits[c])
                if pngs[c] and c in LAYOUT:
                    away[c] = max(away[c], off_layout(pngs[c]))
            if out["bench"]["redecode"]["surface"] and mode_real:
                bad |= sum(count[c][-1] for c in count) > 0
        print(f"== {label} {name} rev {revs}, {reps} runs (first one a warm-up)")
        print(f"{'change':24} {'frames':>7} {'pixel-blank frames, each run':32} {'worst':>6} {'surface count, each run':28} decodes")
        for c in count:
            print(f"{c:24} {sum(frames[c]):7} {str(px[c]):32} {worst[c]:6.0%} {str(count[c]):28} {decodes[c][-1]}")
        # A jump to slabs that were dropped waits for a cut and an upload whatever else runs. A re-decode may add nothing.
        jump = {c: px.pop(c) for c in list(px) if c.startswith("strip-jump")}
        if jump:
            alone = max(jump["strip-jump"])
            slow = [c for c, v in jump.items() if max(v) > alone + 1]
            print(f"a jump alone blanks {alone} frames; longer during a re-decode: {', '.join(slow) or 'none'}")
            bad |= bool(slow)
        print(f"TOTAL pixel-blank {sum(map(sum, px.values()))}, surface count {sum(map(sum, count.values()))}, frames {sum(map(sum, frames.values()))}")
        bad |= sum(map(sum, px.values())) > 0
        off = {c: round(v, 1) for c, v in away.items() if v > 2}
        print(f"frames not saved {unsaved}; frames off their settled layout: {off or 'none'}")
        bad |= bool(unsaved or off)
        # Native counts its decodes. A change that decodes nothing cannot blank a page, so it proves nothing: these have to.
        idle = [c for c in ("strip-wider", "strip-narrower", "strip-split", "strip-rotate", "strip-levels", "strip-jump-levels", "strip-jump-wider", "paged-zoomin", "paged-crop") if c in decodes and 0 in decodes[c]]
        if idle:
            print("NO DECODE in", ", ".join(idle)); bad = True
sys.exit(bad)
