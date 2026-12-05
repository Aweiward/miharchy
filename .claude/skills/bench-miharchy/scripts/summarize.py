#!/usr/bin/env python3
"""Medians and ranges of each label's bench runs, side by side.
  summarize.py <label> [<label> ...] [--gate gates.json]
Rep 0 of every scenario is the warm-up and stays out. A gate file maps "<scenario dir>.<metric>" to
{"max": n} or {"min": n}, on the reps' median, or on their worst with "of": "worst"; a gate the after label
(or the only label) breaks exits 1."""
import json, os, statistics, sys

BENCH = os.environ.get("MIHARCHY_BENCH_DIR", os.path.expanduser("~/.cache/miharchy-bench"))
SHOWN = {
    "coldstart": ["coldstart.rows", "coldstart.covers"],
    "library-scroll": ["libraryScroll.interval.p50", "libraryScroll.interval.p99", "libraryScroll.dropped", "libraryScroll.frames", "libraryScroll.blankSamples", "libraryScroll.readyAtEnd", "rss.all.rss.max"],
    "paged": ["open.ms", "turns.paced.p50", "turns.paced.p99", "turns.paced.max", "turns.pacedSlow", "turns.burst.p99", "turns.burstSlow", "turns.sweep.p99", "turns.sweepSlow", "turns.failed", "turns.jank.paced.p99", "turns.jank.pacedJanky", "turns.jank.burstJanky", "turns.jank.sweepJanky",
              "rss.phases.sweep.rss.max", "rss.phases.sweep.rss.median", "rss.phases.sweep.vram.max", "rss.phases.sweep.pagefiles.max", "rss.phases.sweep.core.max"],
    "strip": ["open.ms", "stripScroll.interval.p99", "stripScroll.dropped", "stripScroll.frames", "stripScroll.blankSamples", "rss.phases.scroll.rss.max", "rss.phases.scroll.vram.max", "rss.phases.scroll.pagefiles.max"],
    "opentrace": ["opentrace.readerOpen", "opentrace.pagesListed", "opentrace.fileWritten", "opentrace.scanned", "opentrace.decoded", "opentrace.shown"],
    "source": ["source.open", "source.reopen", "source.slow"],
    "updates": ["updates.ms", "updates.state", "updates.rows"],
    "transition": ["transition.ms", "transition.longestFrame", "transition.keys", "transition.ready", "transition.ahead"],
}


def flat(o, prefix=""):
    out = {}
    if isinstance(o, dict):
        for k, v in o.items():
            if k != "raw":
                out.update(flat(v, f"{prefix}{k}."))
    elif isinstance(o, (int, float)) and not isinstance(o, bool):
        out[prefix[:-1]] = o
    elif isinstance(o, str):
        out[prefix[:-1]] = o
    return out


def load(label):
    root = os.path.join(BENCH, "results", label)
    runs = {}
    for scen in sorted(os.listdir(root)) if os.path.isdir(root) else []:
        reps = []
        for f in sorted(os.listdir(os.path.join(root, scen))):
            if f.endswith(".json") and f != "0.json":
                try:
                    r = json.load(open(os.path.join(root, scen, f)))
                except json.JSONDecodeError:
                    continue
                d = flat(r["bench"])
                d.update(flat(r.get("rss") or {}, "rss."))
                d["_errors"] = len(r.get("errors") or [])
                d["_rev"] = r.get("rev")
                reps.append(d)
        runs[scen] = reps
    return runs


def agg(reps, key):
    xs = [r[key] for r in reps if isinstance(r.get(key), (int, float))]
    if not xs:
        strs = sorted({str(r.get(key)) for r in reps if key in r})
        return {"n": 0, "text": "/".join(strs) if strs else "n/a"}
    return {"n": len(xs), "median": statistics.median(xs), "min": min(xs), "max": max(xs)}


def fmt(a):
    if a["n"] == 0:
        return a["text"]
    m = a["median"]
    s = f"{m:.0f}" if abs(m) >= 10 or m == int(m) else f"{m:.1f}"
    return s if a["min"] == a["max"] else f"{s} ({a['min']:.0f}–{a['max']:.0f})"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    gate = sys.argv[sys.argv.index("--gate") + 1] if "--gate" in sys.argv else None
    if gate:
        args = [a for a in args if a != gate]
    labels = args
    data = [load(l) for l in labels]
    scens = sorted(set().union(*[set(d) for d in data]))
    head = "| scenario | metric | " + " | ".join(labels) + " |"
    print(head)
    print("|" + "---|" * (2 + len(labels)))
    for s in scens:
        keys = SHOWN.get(s.split("-")[0] if not s.startswith("library-scroll") else "library-scroll", [])
        for k in keys:
            cells = [fmt(agg(d.get(s, []), k)) for d in data]
            print(f"| {s} | {k} | " + " | ".join(cells) + " |")
        n = [len(d.get(s, [])) for d in data]
        errs = [sum(r["_errors"] for r in d.get(s, [])) for d in data]
        print(f"| {s} | runs (errors) | " + " | ".join(f"{a} ({b})" for a, b in zip(n, errs)) + " |")
    if gate:
        failed = []
        last = data[-1]
        for key, rule in json.load(open(gate)).items():
            scen, metric = key.split(".", 1)
            a = agg(last.get(scen, []), metric)
            worst = rule.get("of") == "worst"
            if a["n"] == 0:
                failed.append(f"{key}: no data")
            elif "max" in rule and a["max" if worst else "median"] > rule["max"]:
                failed.append(f"{key}: {a['max' if worst else 'median']} > {rule['max']}")
            elif "min" in rule and a["min" if worst else "median"] < rule["min"]:
                failed.append(f"{key}: {a['min' if worst else 'median']} < {rule['min']}")
        for f in failed:
            print("GATE FAILED", f, file=sys.stderr)
        sys.exit(1 if failed else 0)


main()
