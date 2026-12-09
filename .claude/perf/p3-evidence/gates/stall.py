#!/usr/bin/env python3
"""First-start webtoon opens per revision over every existing label: stall.py. Reads results/ only."""
import collections, glob, json, os
R = os.path.expanduser("~/.cache/miharchy-bench/results")
KEYS = {"strip-2000": ("open", "ms"), "opentrace-webtoon-2000": ("opentrace", "shown"), "strip-2000w": ("open", "ms"),
        "opentrace-webtoon-2000w": ("opentrace", "shown"), "paged-ltr-2000": ("open", "ms")}
agg = collections.defaultdict(lambda: collections.defaultdict(list))  # (rev, native) -> scen -> [(label, rep, value)]
for scen, (a, b) in KEYS.items():
    for f in glob.glob(f"{R}/*/{scen}/*.json"):
        rep = os.path.basename(f)[:-5]
        if rep == "0":
            continue
        try:
            r = json.load(open(f))
        except Exception:
            continue
        v = (r.get("bench") or {}).get(a, {}).get(b)
        if isinstance(v, (int, float)):
            agg[(str(r.get("rev"))[:7], r.get("native") is True)][scen].append((f.split("/")[-3], rep, v))
print("rev\tnative\tscenario\treps\tover150\tlabels\tlabels_with_stall\tmax")
for (rev, native), scens in sorted(agg.items()):
    for scen, xs in sorted(scens.items()):
        labels = {l for l, _, _ in xs}
        hit = {l for l, _, v in xs if v > 150}
        if len(xs) >= 10:
            print(f"{rev}\t{native}\t{scen}\t{len(xs)}\t{sum(v > 150 for _, _, v in xs)}\t{len(labels)}\t{len(hit)}\t{max(v for _, _, v in xs):.0f}")
