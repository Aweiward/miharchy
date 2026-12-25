#!/usr/bin/env python3
"""The 10 close lines of the dd37913 gate, per gate label: each rep's value, median, spread. closetable.py <label>..."""
import json, os, statistics as st, sys

ROOT = os.path.expanduser("~/.cache/miharchy-bench/results")
ROWS = [  # scenario, value, gate limit on the median, gate limit on a worst rep
    ("coldstart-2000w", lambda r: r["bench"]["coldstart"]["rows"], "rows ms", 560, 585),
    ("coldstart-5000w", lambda r: r["bench"]["coldstart"]["covers"], "covers ms", 1150, 1200),
    ("coldstart-5000w", lambda r: r["bench"]["coldstart"]["rows"], "rows ms", 800, 845),
    ("paged-ltr-2000w", lambda r: r["bench"]["turns"]["paced"]["p99"], "paced p99 ms", 1.5, None),
    ("paged-rtl-2000w", lambda r: r["bench"]["turns"]["paced"]["p99"], "paced p99 ms", 1.5, None),
    ("paged-vertical-2000w", lambda r: r["bench"]["turns"]["paced"]["p99"], "paced p99 ms", 1.5, None),
    ("paged-ltr-2000", lambda r: r["rss"]["all"]["core"]["max"], "core RSS kB", 465000, None),
]

def reps(label, scen):
    d = os.path.join(ROOT, label, scen)
    return [json.load(open(os.path.join(d, f))) for f in sorted(os.listdir(d)) if f.endswith(".json") and f != "0.json"]

print("| line | run | rev | reps 1-5 | median | spread | limit | over the worst-rep limit |")
print("|---|---|---|---|---|---|---|---|")
for scen, get, name, lim, worst in ROWS:
    for label in sys.argv[1:]:
        runs = reps(label, scen)
        v = [get(r) for r in runs]
        fmt = (lambda x: f"{x:.2f}") if lim < 10 else (lambda x: f"{x:.0f}")
        rev = "/".join(sorted({r["rev"][:7] + ("+dirty" if "dirty" in r["rev"] else "") for r in runs}))
        over = f"{sum(x > worst for x in v)}/{len(v)} > {worst}" if worst else "n/a"
        print(f"| {scen} {name} | {label} | {rev} | {' '.join(map(fmt, v))} | {fmt(st.median(v))} | {fmt(min(v))}-{fmt(max(v))} | {lim} | {over} |")
