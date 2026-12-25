#!/usr/bin/env python3
"""Bench runs that shared the headless screen. Each bench folder has its own lock, so a run under tall-bench or
look-bench can overlap one under the main folder. overlaps.py <label-regex>: lists labels matching it that overlapped."""
import glob, os, re, sys

ROOT = os.path.expanduser("~/.cache/miharchy-bench")
runs = []
for base in (ROOT, f"{ROOT}/tall-bench", f"{ROOT}/look-bench"):
    for t0 in glob.glob(f"{base}/runs/*/*/t0"):
        run = os.path.dirname(t0)
        try:
            a, b = int(open(t0).read()), int(open(run + "/t1").read())
        except OSError:
            continue
        runs.append((a, b, base, run.split("runs/")[1]))
want = re.compile(sys.argv[1])
bad = {}
for a, b, base, name in runs:
    if not want.search(name.split("/")[0]):
        continue
    with_ = {o.split("/")[0] for x, y, ob, o in runs if ob != base and x < b and a < y}
    hit, total = bad.get(name.split("/")[0], (set(), 0))
    bad[name.split("/")[0]] = (hit | with_, total + 1)
for label, (hit, n) in sorted(bad.items()):
    print(f"{label}: {'clean' if not hit else 'OVERLAPPED with ' + ', '.join(sorted(hit))} ({n} runs)")
