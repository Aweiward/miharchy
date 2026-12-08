#!/usr/bin/env python3
"""Propose gate bounds from finished labels: per key, the larger median and the larger worst rep over the labels, plus a
margin. Usage: bounds.py <margin, e.g. 1.07> <key> [<key>...] -- <label> [<label>...]. Reps 1.. only (rep 0 is warm-up).
A key ending in ":native" reads only native runs; ":qml" only the others. Prints key, per-label median/worst, proposal."""
import json, os, statistics, sys

bench = os.environ.get("MIHARCHY_BENCH_DIR") or os.path.expanduser("~/.cache/miharchy-bench")
margin = float(sys.argv[1]); sep = sys.argv.index("--")
keys, labels = sys.argv[2:sep], sys.argv[sep + 1:]


def value(d, path):
    for part in path.split("."):
        if not isinstance(d, dict) or part not in d:
            return None
        d = d[part]
    return d if isinstance(d, (int, float)) else None


for spec in keys:
    key, _, which = spec.partition(":")
    scen, metric = key.split(".", 1)
    meds, worsts, cells = [], [], []
    for label in labels:
        folder = os.path.join(bench, "results", label, scen)
        runs = [json.load(open(os.path.join(folder, f))) for f in sorted(os.listdir(folder)) if f.endswith(".json") and f != "0.json"] if os.path.isdir(folder) else []
        if which == "native": runs = [r for r in runs if r.get("native") is True]
        if which == "qml": runs = [r for r in runs if r.get("native") is not True]
        xs = []
        for r in runs:
            v = value(r, "bench." + metric) if not metric.startswith("rss.") else None
            if v is None: v = value(r, metric)
            if v is None and metric.startswith("rss."):
                v = value(r, metric)
            if v is not None: xs.append(v)
        if xs:
            meds.append(statistics.median(xs)); worsts.append(max(xs))
            cells.append(f"{label}: n={len(xs)} med {statistics.median(xs):.4g} worst {max(xs):.4g}")
        else:
            cells.append(f"{label}: no data")
    prop = f"median <= {max(meds) * margin:.4g}, worst <= {max(worsts) * margin:.4g}" if meds else "no data"
    print(f"{spec}\n  " + "\n  ".join(cells) + f"\n  proposal: {prop}")
