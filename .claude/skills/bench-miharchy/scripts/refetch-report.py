#!/usr/bin/env python3
"""refetch-report.py <label...>: the refetch scenario's requests per phase, from the mock site's log. A refetch is a
request for a path the site had answered before. Median and range over the reps; rep 0 is the warm-up. Exits 1 when a rep
asks for a page twice, a turn fails, a reopen asks for anything, or the chapter was not filled to its last page."""
import glob, json, os, statistics as st, sys

bench = os.environ.get("MIHARCHY_BENCH_DIR", os.path.expanduser("~/.cache/miharchy-bench"))
span = lambda xs: f"{st.median(xs):g} ({min(xs):g} to {max(xs):g})"
bad = []
for label in sys.argv[1:]:
    rows = {}
    for run in sorted(glob.glob(f"{bench}/runs/{label}/refetch-*")):
        rep = int(run.rsplit("-", 1)[1])
        if rep == 0:
            continue
        res = json.load(open(glob.glob(f"{bench}/results/{label}/refetch-*/{rep}.json")[0]))
        marks = [json.loads(l.split("BENCH phase ", 1)[1]) for l in open(run + "/window.log") if "BENCH phase " in l]
        asks = sorted((int(a), p) for a, _, p in (l.split() for l in open(run + "/net.tsv")))
        seen = set()
        for i, m in enumerate(marks[:-1]):
            now = [p for t, p in asks if m["at"] <= t < marks[i + 1]["at"]]
            rows.setdefault(m["name"] + " requests", []).append(len(now))
            rows.setdefault(m["name"] + " refetches", []).append(sum(1 for k, p in enumerate(now) if p in seen or p in now[:k]))
            seen.update(now)
        got = {p for p in seen if p.startswith("/page/")}
        if len(got) != 40:
            bad.append(f"{label} rep {rep}: {len(got)} of 40 pages asked for")
        r = res["bench"]["refetch"]
        for k, v in (("open ms", r["open"]), ("reopen ms", r["reopen"]), ("forward p50 ms", r["forward"]["p50"]), ("forward max ms", r["forward"]["max"]),
                     ("back p50 ms", r["back"]["p50"]), ("back max ms", r["back"]["max"]), ("failed turns", r["failed"]),
                     ("window RSS max MiB", res["rss"]["all"]["rss"]["max"] / 1024), ("VRAM max MiB", res["rss"]["all"]["vram"]["max"] / 1024), ("core RSS max MiB", res["rss"]["all"]["core"]["max"] / 1024)):
            rows.setdefault(k, []).append(round(v, 1))
        rows.setdefault("rev", []).append(res["rev"])
    if not rows:
        bad.append(f"{label}: no results in {bench}"); continue
    print(f"== {label} rev {set(rows.pop('rev'))}, {len(rows['open ms'])} reps")
    for k, v in rows.items():
        print(f"  {k:22} {span(v)}")
    bad += [f"{label}: {k}" for k, v in rows.items() if (k.endswith("refetches") or k in ("reopen requests", "failed turns")) and max(v) > 0]
print("\n".join("FAIL " + b for b in bad) or "ok: every page asked for once")
sys.exit(bool(bad))
