#!/usr/bin/env python3
"""Aggregate bench runs: agg.py <scenario-size> label [label ...].
Each label is one run of 5 reps (rep 0 is the warm-up and is left out). Prints, per metric, each run's median and the spread
across runs (the noise a change must beat). Reads ~/.cache/miharchy-bench/results/<label>/<scenario-size>/<rep>.json."""
import json, os, statistics as st, sys

R = os.path.expanduser("~/.cache/miharchy-bench/results")
METRICS = {
  "coldstart": [("firstFrame ms", lambda j: j["bench"]["coldstart"]["firstFrame"]),
                ("rows ms", lambda j: j["bench"]["coldstart"]["rows"]),
                ("covers ms", lambda j: j["bench"]["coldstart"]["covers"])],
  "library-scroll": [("interval p99 ms", lambda j: j["bench"]["libraryScroll"]["interval"]["p99"]),
                     ("dropped frames", lambda j: j["bench"]["libraryScroll"]["dropped"]),
                     ("blank samples", lambda j: j["bench"]["libraryScroll"]["blankSamples"])],
}
COMMON = [("window RSS max kB", lambda j: j["rss"]["all"]["rss"]["max"]),
          ("window VRAM max kB", lambda j: j["rss"]["all"]["vram"]["max"]),
          ("core RSS max kB", lambda j: j["rss"]["all"]["core"]["max"])]

def reps(label, d):
    p = os.path.join(R, label, d)
    out = []
    for f in sorted(os.listdir(p), key=lambda x: int(x.split(".")[0])):
        if f.endswith(".json") and int(f.split(".")[0]) > 0:
            out.append(json.load(open(os.path.join(p, f))))
    return out

def main():
    d, labels = sys.argv[1], sys.argv[2:]
    kind = d.rsplit("-", 1)[0]
    print("| metric | " + " | ".join(labels) + " | spread across runs (min-max of medians) |")
    print("|---|" + "---|" * (len(labels) + 1))
    for name, fn in METRICS[kind] + COMMON:
        meds = []
        for l in labels:
            try: v = [fn(j) for j in reps(l, d)]
            except Exception: v = []
            meds.append(st.median(v) if v else None)
        have = [m for m in meds if m is not None]
        sp = f"{min(have):.4g} - {max(have):.4g}" if have else "n/a"
        print(f"| {name} | " + " | ".join("n/a" if m is None else f"{m:.4g}" for m in meds) + f" | {sp} |")

main()
