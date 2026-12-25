#!/usr/bin/env python3
"""redecode-report.py <label...>: blank frames per change of the redecode scenario. Pixels: a frame is blank when more than
2% of the rows of the pages' places show only the background from side to side: black with the synthetic pages, which have
no such row, and magenta with real pages (the step paints the reader's background so). Also the surface's own per-frame
count, the frames where it drew a tall page's small picture under a missing slab (soft), and for a change of layout alone
how far any frame is from the settled one (the old picture has to sit as the new one will). Exits 1 on a blank frame, a
jump's too, a frame not saved, a frame off its settled layout, or a change that decodes nothing."""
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


def background(line, real):
    if not real:
        return max(line) < 10
    return min(line[0::3]) > 240 and max(line[1::3]) < 15 and min(line[2::3]) > 240


def blank_rows(png, places, real, width):
    im = Image.open(png).convert("RGB")
    # places are logical; the saved frame is an eighth of the reader times the output's scale.
    s = im.width / (width / 8)
    rows = black = 0
    for _, x, y, w, h in places:
        x, y, w, h = x * s, y * s, w * s, h * s
        x, y, w, h = int(x), int(y), int(w), int(h)
        l, r = x // 8 + 2, (x + w) // 8 - 2
        t, b = y // 8 + 1, (y + h) // 8 - 1
        if r - l < 4 or b <= t:
            continue
        for v in range(t, min(b, im.height)):
            line = im.crop((l, v, min(r, im.width), v + 1)).tobytes()
            rows += 1
            black += background(line, real)
    return black / rows if rows else 0


bad = False
for label in sys.argv[1:]:
    found = sorted(glob.glob(f"{bench}/results/{label}/redecode*"))
    if not found:
        print(f"NO RESULTS for {label} in {bench}"); bad = True
    for res in found:
        name = os.path.basename(res)
        px, worst, shown, count, frames, decodes, revs, reps = defaultdict(list), defaultdict(float), {}, defaultdict(list), defaultdict(list), defaultdict(list), set(), 0
        soft, views = defaultdict(list), defaultdict(list)
        unsaved, away, mode_real = 0, defaultdict(float), "-real-" in name
        for path in sorted(glob.glob(res + "/*.json")):
            out = json.load(open(path)); rep = out["rep"]; revs.add(out["rev"]); reps += 1
            for c in out["bench"]["redecode"]["changes"]:
                count[c["change"]].append(c["blankFrames"]); frames[c["change"]].append(c["frames"]); decodes[c["change"]].append(c["decodes"])
                soft[c["change"]].append(c.get("softFrames", 0)); views[c["change"]].append(c.get("viewDecodes"))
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
                share = blank_rows(png, f["places"], mode_real, f["w"])
                hits[f["change"]] += share > 0.02
                if share > worst[f["change"]]:
                    worst[f["change"]], shown[f["change"]] = share, png
            for c in count:
                px[c].append(hits[c])
                if pngs[c] and c in LAYOUT:
                    away[c] = max(away[c], off_layout(pngs[c]))
        print(f"== {label} {name} rev {revs}, {reps} runs (first one a warm-up)")
        print(f"{'change':24} {'frames':>7} {'pixel-blank frames, each run':32} {'worst':>6} {'surface count, each run':28} {'soft frames, each run':28} decodes of pages in view, each run")
        for c in count:
            print(f"{c:24} {sum(frames[c]):7} {str(px[c]):32} {worst[c]:6.0%} {str(count[c]):28} {str(soft[c]):28} {views[c]}")
        # A jump to slabs that were dropped shows the page's small picture until they are up: no frame may be blank.
        jumps = [c for c in px if c.startswith("strip-jump")]
        if jumps:
            print("jumps, pixel-blank frames in every run: " + "; ".join(f"{c} {px[c]}" for c in jumps))
        changes = [c for c in count if not c.startswith("strip-jump")]
        print(f"setting changes that decoded a page in view again, in every run: {sum(all(v) for c, v in views.items() if c in changes)} of {len(changes)}")
        print(f"TOTAL pixel-blank {sum(map(sum, px.values()))}, surface count {sum(map(sum, count.values()))}, frames {sum(map(sum, frames.values()))}")
        bad |= sum(map(sum, px.values())) > 0
        off = {c: round(v, 1) for c, v in away.items() if v > 2}
        print(f"frames not saved {unsaved}; frames off their settled layout: {off or 'none'}")
        bad |= bool(unsaved or off)
        # Native counts its decodes. A change that decodes nothing cannot blank a page, so it proves nothing: these have to.
        # Real pages: every change resizes the pages' box, so every one but the plain jump has to decode a page in view.
        # Synthetic pages: the listed changes have to decode any page (a zoom in decodes a neighbor, not the page shown).
        must = [c for c in count if c != "strip-jump"] if mode_real else ["strip-wider", "strip-narrower", "strip-split", "strip-rotate", "strip-levels", "strip-jump-levels", "strip-jump-wider", "paged-zoomin", "paged-crop"]
        did = views if mode_real else decodes
        idle = [c for c in must if c in did and 0 in did[c]]
        if idle:
            print("NO DECODE in", ", ".join(idle)); bad = True
sys.exit(bad)
