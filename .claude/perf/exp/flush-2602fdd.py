#!/usr/bin/env python3
"""One row per flush-2602fdd.sh run: where core's first save lands, what its fsyncs cost, which paced turns stalled,
and how many btrfs commits ran between the copy and that save.
  flush-2602fdd.py [bench dir]"""
import glob, json, os, re, sys

B = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.cache/miharchy-bench")
commits = [tuple(map(int, l.split())) for l in open(os.path.join(B, "results/p2-flush/commits.tsv")) if len(l.split()) == 3]


def commits_between(a, b):
    """btrfs commits that finished between a and b (ms), with their durations."""
    out, prev = [], None
    for t, n, last in commits:
        if prev is not None and n > prev[1] and a <= t <= b:
            out.append(last)
        prev = (t, n)
    return out


rows = []
for run in sorted(glob.glob(os.path.join(B, "runs/p2-flush-*/paged-rtl-*"))):
    label = run.split("/")[-2]
    cond = re.sub(r"-r\d+$", "", label).replace("p2-flush-", "")
    phases = {m.group(1): int(m.group(2)) for m in re.finditer(r'BENCH phase \{"name":"(\w+)","at":(\d+)\}', open(os.path.join(run, "window.log"), errors="replace").read())}
    fs = [l.rstrip("\n").split("\t") for l in open(os.path.join(run, "core", "fsync.tsv"))] if os.path.exists(os.path.join(run, "core", "fsync.tsv")) else []
    fs = [(float(a), float(b), os.path.basename(d) or d) for a, b, _, d in fs]
    res = os.path.join(B, "results", label, "paged-rtl-" + run.rsplit("paged-rtl-", 1)[1].rsplit("-", 1)[0], run.rsplit("-", 1)[1] + ".json")
    bench = json.load(open(res))["bench"] if os.path.exists(res) else {}
    paced = bench.get("turns", {}).get("raw", {}).get("paced", [])
    started = os.stat(os.path.join(run, "core", "core.json")).st_mtime * 1000 if os.path.exists(os.path.join(run, "core", "core.json")) else None
    first = fs[0][0] if fs else None
    dirsync = max((x for x in fs if not x[2].startswith("core.db")), key=lambda x: x[1], default=None)
    stalls = [(i + 1, round(x)) for i, x in enumerate(paced) if x > 16]
    rows.append({
        "cond": cond, "run": run.rsplit("-", 1)[1], "fsyncs": len(fs), "openMs": round(bench.get("open", {}).get("ms", -1)),
        "firstSaveVsSettle": round(first - phases["settle"]) if first and "settle" in phases else None,
        "firstSaveVsPaced": round(first - phases["paced"]) if first and "paced" in phases else None,
        "dirFsyncMs": round(dirsync[1]) if dirsync else None,
        "maxFsyncMs": round(max((x[1] for x in fs), default=0)),
        "commitsCoreStartToFirstSave": len(commits_between(started, first)) if started and first else None,
        "stalls": stalls,
    })

for r in rows:
    print(json.dumps(r))
by = {}
for r in rows:
    by.setdefault(r["cond"], []).append(r)
print()
print("| condition | runs | runs with a stalled paced turn | chapter open ms (each run) | folder fsync ms (each run) | first save, ms after page 0 shown | commits between core start and first save |")
print("|---|---|---|---|---|---|---|")
for c, rs in by.items():
    print(f"| {c} | {len(rs)} | {sum(1 for r in rs if r['stalls'])} | {' '.join(str(r['openMs']) for r in rs)} | {' '.join(str(r['dirFsyncMs']) for r in rs)} | {' '.join(str(r['firstSaveVsSettle']) for r in rs)} | {' '.join(str(r['commitsCoreStartToFirstSave']) for r in rs)} |")
