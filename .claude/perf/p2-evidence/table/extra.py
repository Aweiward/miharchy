#!/usr/bin/env python3
"""Per-rep numbers the summarize table does not show, for the final table f2. Reps 1.. only (rep 0 is warm-up).
Usage: extra.py > f2-extra.md"""
import json, os, statistics

R = os.path.expanduser("~/.cache/miharchy-bench/results")
ARMS = ["base", "e327", "head", "qml"]


def runs(arm, scen):
    d = os.path.join(R, f"p2-fin-f2-{arm}", scen)
    if not os.path.isdir(d):
        return []
    return [json.load(open(os.path.join(d, f))) for f in sorted(os.listdir(d), key=lambda f: int(f[:-5])) if f.endswith(".json") and f != "0.json"]


def get(r, path):
    for p in path.split("."):
        if not isinstance(r, dict) or p not in r:
            return None
        r = r[p]
    return r


def cell(xs, unit=""):
    xs = [x for x in xs if isinstance(x, (int, float))]
    if not xs:
        return "n/a"
    return f"{statistics.median(xs):.4g}{unit} ({min(xs):.4g}-{max(xs):.4g}), worst {max(xs):.4g}, n={len(xs)}"


def kb(xs):
    xs = [x for x in xs if isinstance(x, (int, float))]
    if not xs:
        return "n/a"
    m, w = statistics.median(xs), max(xs)
    return f"{m:.0f} KB = {m / 1024:.0f} MiB = {m * 1.024 / 1000:.0f} MB (worst {w:.0f} KB = {w / 1024:.0f} MiB = {w * 1.024 / 1000:.0f} MB), n={len(xs)}"


def summed(arm, scen, phase):
    """Max over the phase's samples of window RSS + core RSS, KB, per rep, from the raw rss.tsv (the JSON keeps each
    column's max alone, and the two maxima need not fall on one sample)."""
    import re
    out = []
    for r in runs(arm, scen):
        d = os.path.expanduser(f"~/.cache/miharchy-bench/runs/p2-fin-f2-{arm}/{scen}-{r['rep']}")
        try:
            ph = [json.loads(m.group(1)) for m in (re.search(r"DRIVER BENCH phase (.*)$", l) for l in open(os.path.join(d, "window.log"), errors="replace")) if m]
            rows = [list(map(int, l.split())) for l in open(os.path.join(d, "rss.tsv")) if len(l.split()) == 6]
        except OSError:
            continue
        names = [x["name"] for x in ph]
        if phase not in names:
            continue
        i = names.index(phase); a = ph[i]["at"]; b = ph[i + 1]["at"] if i + 1 < len(ph) else float("inf")
        xs = [w + c for t, w, _, _, _, c in rows if a <= t < b]
        if xs:
            out.append(max(xs))
    return out


print("# f2 extra: per-rep numbers (labels p2-fin-f2-<arm>, reps 1.., rep 0 is warm-up)\n")
print("KB is the bench's unit (rss.tsv, /proc KiB). MiB = KB / 1024 (03-after.md's unit). MB = KB x 1.024 / 1000 (decimal).\n")

print("## 1. #433: the paced-turn jank frame at index 9 (QML page view GC hitch)\n")
print("A hit is a rep whose raw jankPaced[9] is over 16 ms. 'max at' lists the index of each rep's largest jank frame.\n")
print("| scenario | arm | reps | hits (index 9 > 16 ms) | frames > 16 ms at any index | jankPaced[9] per rep, ms | max at |")
print("|---|---|---|---|---|---|---|")
for scen in ["paged-ltr-2000", "paged-ltr-2000w", "paged-rtl-2000w", "paged-vertical-2000w"]:
    for arm in ARMS:
        rs = runs(arm, scen)
        js = [get(r, "bench.turns.raw.jankPaced") or [] for r in rs]
        hits = sum(1 for j in js if len(j) > 9 and j[9] > 16)
        anyx = sum(sum(1 for x in j if x > 16) for j in js)
        i9 = " ".join(f"{j[9]:.1f}" for j in js if len(j) > 9)
        mx = " ".join(str(j.index(max(j))) for j in js if j)
        print(f"| {scen} | {arm} | {len(rs)} | {hits} | {anyx} | {i9} | {mx} |")

print("\n## 2. Native turns, head arm (15 reps per paged row): median (range), worst, n\n")
print("| scenario | open.ms | paced p99 | burst p99 | sweep p99 | jank paced p99 | window RSS sweep max | core RSS sweep max | window+core RSS sweep max (per-sample sum) | VRAM sweep max |")
print("|---|---|---|---|---|---|---|---|---|---|")
for scen in ["paged-ltr-2000", "paged-ltr-2000w", "paged-rtl-2000w", "paged-vertical-2000w"]:
    rs = runs("head", scen)
    f = lambda p: [get(r, p) for r in rs]
    print(f"| {scen} | {cell(f('bench.open.ms'))} | {cell(f('bench.turns.paced.p99'))} | {cell(f('bench.turns.burst.p99'))} | {cell(f('bench.turns.sweep.p99'))} | {cell(f('bench.turns.jank.paced.p99'))} | {kb(f('rss.phases.sweep.rss.max'))} | {kb(f('rss.phases.sweep.core.max'))} | {kb(summed('head', scen, 'sweep'))} | {kb(f('rss.phases.sweep.vram.max'))} |")
print("\nWorst paced p99 over all 45 native reps on 2000w (ltr, rtl, vertical): ", end="")
allp = [(get(r, "bench.turns.paced.p99"), s, r["rep"]) for s in ["paged-ltr-2000w", "paged-rtl-2000w", "paged-vertical-2000w"] for r in runs("head", s)]
w = max(allp)
print(f"{w[0]:.3g} ms ({w[1]} rep {w[2]}); reps over 1 ms: {sum(1 for p in allp if p[0] > 1)} of {len(allp)}; over 4 ms: {sum(1 for p in allp if p[0] > 4)} of {len(allp)}.")

print("\n## 3. Up next (upnext-2000w): ms per arm\n")
print("| arm | upnext.ms | state | entries | menu.ms | peek.ms |")
print("|---|---|---|---|---|---|")
for arm in ARMS:
    rs = runs(arm, "upnext-2000w")
    f = lambda p: [get(r, p) for r in rs]
    st = ",".join(sorted(set(str(x) for x in f("bench.upnext.state"))))
    en = ",".join(sorted(set(str(x) for x in f("bench.upnext.entries"))))
    print(f"| {arm} | {cell(f('bench.upnext.ms'))} | {st} | {en} | {cell(f('bench.menu.ms'))} | {cell(f('bench.peek.ms'))} |")

print("\n## 4. Updates: list shown (updates.ms) and full list (updates.full)\n")
print("| scenario | arm | updates.ms | updates.full | rows | state |")
print("|---|---|---|---|---|---|")
for scen in ["updates-226", "updates-226w", "updates-2000", "updates-2000w"]:
    for arm in ARMS + ["uhead"]:
        rs = runs(arm, scen)
        f = lambda p: [get(r, p) for r in rs]
        print(f"| {scen} | {arm} | {cell(f('bench.updates.ms'))} | {cell([x for x in f('bench.updates.full') if isinstance(x, (int, float)) and x >= 0])} | {','.join(sorted(set(str(x) for x in f('bench.updates.rows'))))} | {','.join(sorted(set(str(x) for x in f('bench.updates.state'))))} |")

print("\n## 5. First start (fixtures 2000 and 226: no grid files yet) against steady (2000w, 226w)\n")
print("| row | arm | value |")
print("|---|---|---|")
rows = [
    ("paged-ltr-2000", "bench.open.ms", "chapter open, paged, ms", cell),
    ("strip-2000", "bench.open.ms", "chapter open, strip, ms", cell),
    ("paged-ltr-2000", "rss.phases.sweep.core.max", "core RSS reading 200 pages (paged sweep)", kb),
    ("paged-ltr-2000", "rss.phases.sweep.rss.max", "window RSS reading 200 pages (paged sweep)", kb),
    ("library-scroll-2000", "rss.all.core.max", "core RSS while the library scrolls", kb),
    ("library-scroll-2000", "rss.all.rss.max", "window RSS while the library scrolls", kb),
    ("library-scroll-2000", "bench.libraryScroll.blankSamples", "blank cover samples while scrolling", cell),
    ("library-scroll-2000", "bench.libraryScroll.samples", "cover samples taken (base scrolls at about 234 frames, so it takes fewer)", cell),
    ("library-scroll-2000w", "bench.libraryScroll.blankSamples", "steady: blank cover samples (2000w)", cell),
    ("updates-226", "bench.updates.ms", "Updates at 226, first start, ms", cell),
    ("updates-226w", "bench.updates.ms", "Updates at 226, steady, ms", cell),
    ("paged-ltr-2000w", "rss.phases.sweep.core.max", "steady: core RSS reading 200 pages (2000w)", kb),
]
for scen, path, name, fmt in rows:
    for arm in ARMS:
        rs = runs(arm, scen)
        print(f"| {name} ({scen}) | {arm} | {fmt([get(r, path) for r in rs])} |")

print("\n## 6. Cold start, warm QML cache vs each rep a first launch (cold arms, BENCH_CACHE=empty)\n")
print("| row | arm | firstFrame ms | rows ms | covers ms |")
print("|---|---|---|---|---|")
for scen in ["coldstart-2000w", "coldstart-5000w", "coldstart-2000"]:
    for arm in ARMS + ["nomod"]:
        rs = runs(arm, scen)
        f = lambda p: [get(r, p) for r in rs]
        print(f"| {scen} | {arm} | {cell(f('bench.coldstart.firstFrame'))} | {cell(f('bench.coldstart.rows'))} | {cell(f('bench.coldstart.covers'))} |")
for arm in ["base-cold", "e327-cold", "head-cold"]:
    rs = runs(arm, "coldstart-2000w")
    f = lambda p: [get(r, p) for r in rs]
    print(f"| coldstart-2000w first launch | {arm} | {cell(f('bench.coldstart.firstFrame'))} | {cell(f('bench.coldstart.rows'))} | {cell(f('bench.coldstart.covers'))} |")

print("\n## 7. Run checks\n")
for arm in ARMS + ["nomod", "uhead", "base-cold", "e327-cold", "head-cold"]:
    d = os.path.join(R, f"p2-fin-f2-{arm}")
    revs, cores, nat, n = set(), set(), set(), 0
    for s in os.listdir(d):
        for r in runs(arm, s):
            n += 1; revs.add(r.get("rev")); cores.add(r.get("coreRev")); nat.add(r.get("native"))
    print(f"- {arm}: {n} counted runs; rev {sorted(map(str, revs))}; coreRev {sorted(map(str, cores))}; native {sorted(map(str, nat))}")
