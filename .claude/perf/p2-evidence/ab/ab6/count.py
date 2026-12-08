# Applies decisions row 245: a traced open is the stall only if scanned->shown > 150 ms; other opens over 150 ms apart.
import json, glob, os, statistics
R = os.path.expanduser("~/.cache/miharchy-bench/results")
for arm in ["base", "tip"]:
    rows = []
    for rd in range(1, 11):
        for f in glob.glob(f"{R}/p2-ab6-{arm}-r{rd}/opentrace-webtoon-2000/*.json"):
            if f.endswith("/0.json"): continue
            j = json.load(open(f)); o = j["bench"]["opentrace"]
            rows.append((rd, int(os.path.basename(f)[:-5]), o, j.get("rev"), j.get("native"), j.get("errors")))
    if not rows: print(arm, "no data"); continue
    sh = [r[2]["shown"] for r in rows]
    stall = [r for r in rows if isinstance(r[2].get("scanned"), (int, float)) and r[2]["shown"] - r[2]["scanned"] > 150]
    other = [r for r in rows if r[2]["shown"] > 150 and r not in stall]
    noscan = sum(1 for r in rows if not isinstance(r[2].get("scanned"), (int, float)))
    print(f"{arm}: n={len(rows)} revs {sorted(set(r[3] for r in rows))} native {sorted(set(str(r[4]) for r in rows))} errors {sorted(set(str(r[5]) for r in rows))}")
    print(f"   shown median {statistics.median(sh):.1f} range {min(sh):.1f}-{max(sh):.1f}; no scanned stage: {noscan}")
    print(f"   STALL (scanned->shown > 150): {len(stall)} " + "; ".join(f"r{r[0]} rep{r[1]} scanned {r[2]['scanned']:.0f} shown {r[2]['shown']:.0f}" for r in stall))
    print(f"   other opens over 150: {len(other)} " + "; ".join(f"r{r[0]} rep{r[1]} " + " ".join(f"{k} {r[2][k]:.0f}" for k in ['pagesListed','fileWritten','scanned','shown'] if isinstance(r[2].get(k), (int, float))) for r in other))
    g = [r[2]["shown"] - r[2]["scanned"] for r in rows if isinstance(r[2].get("scanned"), (int, float))]
    print(f"   scanned->shown median {statistics.median(g):.1f} max {max(g):.1f}")
