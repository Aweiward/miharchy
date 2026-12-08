import json, os, statistics, sys
R = os.path.expanduser("~/.cache/miharchy-bench/results")
def get(r, p):
    for k in p.split("."):
        if not isinstance(r, dict) or k not in r: return None
        r = r[k]
    return r
def pool(arm, scen, path):
    out = []
    for rd in range(1, 5):
        d = os.path.join(R, f"p2-ab3-{arm}-r{rd}", scen)
        if not os.path.isdir(d): continue
        for f in sorted(os.listdir(d)):
            if f.endswith(".json") and f != "0.json":
                j = json.load(open(os.path.join(d, f)))
                v = get(j, path)
                if isinstance(v, (int, float)): out.append((rd, int(f[:-5]), v, j.get("rev"), j.get("coreRev"), j.get("native")))
    return out
for scen, path in [("opentrace-ltr-2000w", "bench.opentrace.shown"), ("opentrace-ltr-2000w", "bench.opentrace.pagesListed"), ("strip-2000", "bench.open.ms")]:
    print(f"## {scen} {path}")
    for arm in "ab":
        xs = pool(arm, scen, path)
        v = [x[2] for x in xs]
        if not v: print(arm, "no data"); continue
        print(f"{arm}: n={len(v)} median {statistics.median(v):.2f} range {min(v):.2f}-{max(v):.2f} over60 {sum(1 for x in v if x>60)} revs {sorted(set(str(x[3]) for x in xs))} core {sorted(set(str(x[4]) for x in xs))} native {sorted(set(str(x[5]) for x in xs))}")
        for rd in range(1,5):
            print(f"   r{rd}: " + " ".join(f"{x[2]:.1f}" for x in xs if x[0]==rd))
