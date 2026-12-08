#!/usr/bin/env python3
"""Medians and ranges of each label's bench runs, side by side.
  summarize.py <label> [<label> ...] [--gate gates.json]
Rep 0 of every scenario is the warm-up and stays out. A gate file maps "<scenario dir>.<metric>" to a rule
{"max": n} or {"min": n}, on the reps' median, or on their worst with "of": "worst", or to a list of rules. A rule with
"native": true judges only runs the native page surface drew (BENCH_NATIVE=1) and skips the QML page view's. A gate the
after label (or the only label) breaks exits 1. So does a run whose core waited 50 ms or more on one fsync while the
window ran (fsync.window; fsync.max in a run from before it): that flush can land in a measured window, so the run
measures the disk, not the change. A slow fsync before the window started is printed as a note."""
import json, os, statistics, sys

BENCH = os.environ.get("MIHARCHY_BENCH_DIR", os.path.expanduser("~/.cache/miharchy-bench"))
SHOWN = {
    "coldstart": ["coldstart.firstFrame", "coldstart.rows", "coldstart.whole", "coldstart.rowsAtDriver", "coldstart.covers"],
    "library-scroll": ["libraryScroll.interval.p50", "libraryScroll.interval.p99", "libraryScroll.dropped", "libraryScroll.frames", "libraryScroll.blankSamples", "libraryScroll.readyAtEnd", "rss.all.rss.max"],
    "paged": ["open.ms", "open.surface", "turns.surface", "turns.native.decodes", "turns.native.fetches", "turns.paced.p50", "turns.paced.p99", "turns.paced.max", "turns.pacedSlow", "turns.burst.p99", "turns.burstSlow", "turns.sweep.p99", "turns.sweepSlow", "turns.failed", "turns.jank.paced.p99", "turns.jank.pacedJanky", "turns.jank.burstJanky", "turns.jank.sweepJanky",
              "rss.phases.sweep.rss.max", "rss.phases.sweep.rss.median", "rss.phases.sweep.vram.max", "rss.phases.sweep.pagefiles.max", "rss.phases.sweep.core.max"],
    "strip": ["open.ms", "open.surface", "stripScroll.surface", "stripScroll.native.decodes", "stripScroll.interval.p99", "stripScroll.dropped", "stripScroll.frames", "stripScroll.blankSamples", "stripScroll.blankFrames", "stripScroll.blankPages", "stripScroll.scrollFetches", "stripScroll.speed", "rss.phases.scroll.rss.max", "rss.phases.scroll.vram.max", "rss.phases.scroll.pagefiles.max"],
    "opentrace": ["opentrace.readerOpen", "opentrace.pagesListed", "opentrace.fileWritten", "opentrace.scanned", "opentrace.decoded", "opentrace.shown", "opentrace.surface"],
    "source": ["source.open", "source.reopen", "source.slow"],
    "updates": ["updates.ms", "updates.state", "updates.rows"],
    "slowsave": ["slowsave.idle.p99", "slowsave.idle.max", "slowsave.save.saveMs", "slowsave.save.fetches.n", "slowsave.save.fetches.p99", "slowsave.save.fetches.max",
                 "slowsave.checkpoint.saveMs", "slowsave.checkpoint.fetches.n", "slowsave.checkpoint.fetches.p99", "slowsave.checkpoint.fetches.max",
                 "slowsave.idle2.p99", "slowsave.upnext.fetches.n", "slowsave.upnext.fetches.p50", "slowsave.upnext.fetches.p99", "slowsave.upnext.fetches.max",
                 "slowsave.updates.fetches.n", "slowsave.updates.fetches.p99", "slowsave.updates.fetches.max"],
    "diag": ["diag.surface", "diag.handled.p50", "diag.handled.p90", "diag.handled.max", "diag.frame.p50", "diag.shown.p50", "diag.shown.max"],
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
                d.update(flat(r.get("fsync") or {}, "fsync."))
                d["_errors"] = len(r.get("errors") or [])
                d["_rev"] = r.get("rev")
                d["_native"] = r.get("native") is True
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
    n = lambda x: f"{x:.0f}" if abs(x) >= 10 or x == int(x) else f"{x:.2f}"
    return n(m) if a["min"] == a["max"] else f"{n(m)} ({n(a['min'])}–{n(a['max'])})"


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
        print(f"| {s} | fsync max ms (worst rep) | " + " | ".join(fmt(agg(d.get(s, []), "fsync.max")) for d in data) + " |")
        print(f"| {s} | fsync in window max ms (worst rep) | " + " | ".join(fmt(agg(d.get(s, []), "fsync.window")) for d in data) + " |")
    if gate:
        failed = []
        last = data[-1]
        for key, rules in json.load(open(gate)).items():
            scen, metric = key.split(".", 1)
            reps = last.get(scen, [])
            a = agg(reps, metric)
            for rule in rules if isinstance(rules, list) else [rules]:
                if rule.get("native") and not all(r["_native"] for r in reps):
                    continue
                worst = rule.get("of") == "worst"
                if a["n"] == 0:
                    failed.append(f"{key}: no data")
                elif a["n"] < len(reps):
                    failed.append(f"{key}: {len(reps) - a['n']} of {len(reps)} reps lack it")
                elif "max" in rule and a["max" if worst else "median"] > rule["max"]:
                    failed.append(f"{key}: {'worst' if worst else 'median'} {a['max' if worst else 'median']} > {rule['max']}")
                elif "min" in rule and a["min" if worst else "median"] < rule["min"]:
                    failed.append(f"{key}: {'worst' if worst else 'median'} {a['min' if worst else 'median']} < {rule['min']}")
        # GATE_REPS (gate.sh): every scenario a key names holds at least that many reps after the warm-up, none with errors.
        want = int(os.environ.get("GATE_REPS") or 0)
        for scen in sorted({k.split(".", 1)[0] for k in json.load(open(gate))}):
            reps = last.get(scen, [])
            if 0 < len(reps) < want:
                failed.append(f"{scen}: {len(reps)} reps, the gate asks {want}")
            errs = sum(r["_errors"] for r in reps)
            if errs:
                failed.append(f"{scen}: {errs} window error(s) in {sum(1 for r in reps if r['_errors'])} rep(s)")
        for scen, reps in last.items():
            # BENCH_NATIVE: a paged, strip or open run the surface did not draw timed the page Images instead.
            drew = {"paged-": ("open.surface", "turns.surface"), "strip-": ("open.surface", "stripScroll.surface"), "opentrace-": ("opentrace.surface",)}
            keys = next((v for k, v in drew.items() if scen.startswith(k)), ())
            missed = [r for r in reps if r["_native"] and keys and not all(r.get(k) == 1 for k in keys)]
            if missed:
                failed.append(f"{scen}: native pages on, but the surface did not draw in {len(missed)} rep(s)")
            # BENCH_NATIVE=0 (MIHARCHY_NATIVE_PAGES=0): a run the surface drew did not time the QML page view.
            drew_off = [r for r in reps if not r["_native"] and any(r.get(k) == 1 for k in keys)]
            if drew_off:
                failed.append(f"{scen}: native pages off, but the surface drew in {len(drew_off)} rep(s)")
            waited = [r.get("fsync.window", r.get("fsync.max", 0)) for r in reps]
            slow = [w for w in waited if w >= 50]
            if slow:
                failed.append(f"{scen}: harness: core waited {max(slow):.0f} ms on one fsync in {len(slow)} rep(s)")
            early = [r["fsync.max"] for r in reps if "fsync.window" in r and r.get("fsync.max", 0) >= 50 > r["fsync.window"]]
            if early:
                print(f"note {scen}: core waited {max(early):.0f} ms on one fsync before the window started in {len(early)} rep(s)", file=sys.stderr)
        for f in failed:
            print("GATE FAILED", f, file=sys.stderr)
        sys.exit(1 if failed else 0)


main()
