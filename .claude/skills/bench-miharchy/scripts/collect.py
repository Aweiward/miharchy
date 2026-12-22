#!/usr/bin/env python3
"""One bench run's result as JSON: the BENCH lines the window logged, and the RSS samples per phase.
  collect.py <run dir> <label> <tree> <scenario> <mode> <size> <rep>"""
import json, os, re, subprocess, sys

run, label, tree, scenario, mode, size, rep = sys.argv[1:8]
bench, phases, clicks = {}, [], []
for line in open(os.path.join(run, "window.log"), errors="replace"):
    m = re.search(r"DRIVER BENCH (\S+) (.*)$", line)
    if not m:
        continue
    value = json.loads(m.group(2))
    if m.group(1) == "phase":
        phases.append(value)
    elif m.group(1) == "click":
        clicks.append(value)
    else:
        bench[m.group(1)] = value
# The clickproof's raw record, one click a line.
if clicks:
    with open(os.path.join(run, "clicks.jsonl"), "w") as f:
        f.writelines(json.dumps(c) + "\n" for c in clicks)
errors = [l.strip() for l in open(os.path.join(run, "window.log"), errors="replace") if re.search(r"TypeError|ReferenceError|is not a type|Cannot read property", l)][:5]

cols = ["ms", "rss", "pss", "vram", "pagefiles", "core"]
samples = []
if os.path.exists(os.path.join(run, "rss.tsv")):
    for line in open(os.path.join(run, "rss.tsv")):
        f = line.split()
        if len(f) == 6:
            samples.append(dict(zip(cols, map(int, f))))
if not samples:
    errors.append("no memory samples: the sampler never saw the window")


def summary(rows):
    if not rows:
        return None
    out = {}
    for c in cols[1:]:
        xs = sorted(r[c] for r in rows)
        out[c] = {"max": xs[-1], "median": xs[len(xs) // 2]}
    return out


by_phase = {}
for i, p in enumerate(phases):
    end = phases[i + 1]["at"] if i + 1 < len(phases) else float("inf")
    by_phase[p["name"]] = summary([s for s in samples if p["at"] <= s["ms"] < end])
# Every fsync core made, from fsyncshim.so: a slow one inside a run means a flush the timings may have paid for.
fsyncs = []
if os.path.exists(os.path.join(run, "core", "fsync.tsv")):
    for line in open(os.path.join(run, "core", "fsync.tsv")):
        f = line.rstrip("\n").split("\t")
        if len(f) == 4:
            fsyncs.append((float(f[0]), float(f[1]), f[3]))
slowest = max(fsyncs, key=lambda x: x[1], default=None)
fsync = {"n": len(fsyncs), "max": slowest[1] if slowest else 0, "maxPath": os.path.basename(slowest[2]) if slowest else None,
         "slow": sum(1 for x in fsyncs if x[1] >= 50), "total": round(sum(x[1] for x in fsyncs), 3)}
# The window's life, from its launch (t0) to its exit (t1): only a flush that overlaps it can land in a measured window.
if os.path.exists(os.path.join(run, "t0")) and os.path.exists(os.path.join(run, "t1")):
    t0, t1 = (float(open(os.path.join(run, n)).read()) for n in ("t0", "t1"))
    fsync["window"] = max((x[1] for x in fsyncs if x[0] < t1 and x[0] + x[1] > t0), default=0)
extra = {}
for name in ("copy.json", "gridfiles"):
    path = os.path.join(run, name)
    if os.path.exists(path):
        extra.update(json.load(open(path)) if name.endswith(".json") else {"gridFiles": int(open(path).read().strip() or 0)})
rev = subprocess.run(["git", "-C", tree, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
core_tree = os.environ.get("BENCH_CORE_TREE") or tree
core_rev = subprocess.run(["git", "-C", core_tree, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
dirty = bool(subprocess.run(["git", "-C", tree, "status", "--porcelain", "--", "window", "core", "native", "shell"], capture_output=True, text=True).stdout.strip())
print(json.dumps({"label": label, "rev": rev + ("+dirty" if dirty else ""), "coreRev": core_rev, "scenario": scenario, "mode": mode, "native": os.environ.get("BENCH_NATIVE") == "true", "size": int(size) if size.isdigit() else size, "rep": int(rep),
                  "load": open("/proc/loadavg").read().split()[:3], "bench": bench, "errors": errors, "fsync": fsync, "run": extra,
                  "rss": {"all": summary(samples), "phases": by_phase}}))
