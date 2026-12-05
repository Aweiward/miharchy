#!/usr/bin/env python3
"""One bench run's result as JSON: the BENCH lines the window logged, and the RSS samples per phase.
  collect.py <run dir> <label> <tree> <scenario> <mode> <size> <rep>"""
import json, os, re, subprocess, sys

run, label, tree, scenario, mode, size, rep = sys.argv[1:8]
bench, phases = {}, []
for line in open(os.path.join(run, "window.log"), errors="replace"):
    m = re.search(r"DRIVER BENCH (\S+) (.*)$", line)
    if not m:
        continue
    value = json.loads(m.group(2))
    if m.group(1) == "phase":
        phases.append(value)
    else:
        bench[m.group(1)] = value
errors = [l.strip() for l in open(os.path.join(run, "window.log"), errors="replace") if re.search(r"TypeError|ReferenceError|is not a type|Cannot read property", l)][:5]

cols = ["ms", "rss", "pss", "vram", "pagefiles", "core"]
samples = []
if os.path.exists(os.path.join(run, "rss.tsv")):
    for line in open(os.path.join(run, "rss.tsv")):
        f = line.split()
        if len(f) == 6:
            samples.append(dict(zip(cols, map(int, f))))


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
rev = subprocess.run(["git", "-C", tree, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
dirty = bool(subprocess.run(["git", "-C", tree, "status", "--porcelain", "--", "window", "core"], capture_output=True, text=True).stdout.strip())
print(json.dumps({"label": label, "rev": rev + ("+dirty" if dirty else ""), "scenario": scenario, "mode": mode, "size": int(size) if size.isdigit() else size, "rep": int(rep),
                  "load": open("/proc/loadavg").read().split()[:3], "bench": bench, "errors": errors,
                  "rss": {"all": summary(samples), "phases": by_phase}}))
