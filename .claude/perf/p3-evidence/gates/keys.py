#!/usr/bin/env python3
"""Every gate rule over many gate runs of one tree: keys.py <out dir> <label> [<label> ...]

Writes <out>/reps.tsv (label, scenario, rep, key, value: every gated key of every rep), <out>/rules.tsv (one row per
rule: per-run failures, pooled reps over the bound, the flake rate that pooled rate predicts) and <out>/runs.tsv (one
row per run: the judge's own verdict and failures, from summarize.py --gate). Prints rules.tsv's failing rows as a table.
The judge is the tree's own summarize.py; nothing here changes a bound or a rule.
"""
import json, math, os, random, re, statistics, subprocess, sys

here = os.path.dirname(os.path.abspath(__file__))
repo = os.path.abspath(os.path.join(here, "../../../.."))
judge = os.path.join(repo, ".claude/skills/bench-miharchy/scripts/summarize.py")
gates = json.load(open(os.path.join(repo, ".claude/perf/gates.json")))
ns = {}
exec(open(judge).read().rsplit("\nmain()", 1)[0], ns)  # load() and agg() as the judge has them, without running it
out, labels = sys.argv[1], sys.argv[2:]
os.makedirs(out, exist_ok=True)
runs = {l: ns["load"](l) for l in labels}
REPS = 5
random.seed(1)


def rules_of(key):
    r = gates[key]
    return r if isinstance(r, list) else [r]


with open(os.path.join(out, "reps.tsv"), "w") as f:
    f.write("label\tscenario\trep\tkey\tvalue\n")
    for l in labels:
        for key in gates:
            scen, metric = key.split(".", 1)
            for i, rep in enumerate(runs[l].get(scen, []), 1):
                f.write(f"{l}\t{scen}\t{i}\t{metric}\t{rep.get(metric, '')}\n")

rows = []
for key in gates:
    scen, metric = key.split(".", 1)
    for rule in rules_of(key):
        native = all(r["_native"] for l in labels for r in runs[l].get(scen, []))
        if rule.get("native") and not native:
            continue
        worst, hi = rule.get("of") == "worst", "max" in rule
        bound = rule["max" if hi else "min"]
        over = lambda x: x > bound if hi else x < bound
        stats, pool = [], []
        for l in labels:
            xs = [r[metric] for r in runs[l].get(scen, []) if isinstance(r.get(metric), (int, float))]
            if not xs:
                continue
            pool += xs
            stats.append((max(xs) if hi else min(xs)) if worst else statistics.median(xs))
        if not pool:
            continue
        fails = sum(over(s) for s in stats)
        p = sum(over(x) for x in pool) / len(pool)
        # What independent reps at the pooled rate would give a 5-rep run: a gap to the observed rate means reps cluster in runs.
        predicted = 1 - (1 - p) ** REPS if worst else sum(over(statistics.median(random.choices(pool, k=REPS))) for _ in range(20000)) / 20000
        margin = min(((bound - s) if hi else (s - bound)) / abs(bound) * 100 if bound else float("inf") for s in stats)
        rows.append({"key": key, "rule": f"{'worst' if worst else 'median'} {'<=' if hi else '>='} {bound}{' native' if rule.get('native') else ''}",
                     "runs": len(stats), "fails": fails, "stat_median": statistics.median(stats), "stat_best": min(stats) if hi else max(stats),
                     "stat_worst": max(stats) if hi else min(stats), "reps": len(pool), "reps_over": sum(over(x) for x in pool),
                     "pool_median": statistics.median(pool), "pool_min": min(pool), "pool_max": max(pool),
                     "predicted_fail": round(predicted, 4), "observed_fail": round(fails / len(stats), 4), "closest_margin_pct": round(margin, 2)})
cols = list(rows[0])
with open(os.path.join(out, "rules.tsv"), "w") as f:
    f.write("\t".join(cols) + "\n")
    for r in rows:
        f.write("\t".join(str(r[c]) for c in cols) + "\n")

verdicts = []
with open(os.path.join(out, "runs.tsv"), "w") as f:
    f.write("label\tverdict\tkey_failures\tharness_failures\tfailures\n")
    for l in labels:
        p = subprocess.run([sys.executable, judge, l, "--gate", os.path.join(repo, ".claude/perf/gates.json")],
                           capture_output=True, text=True, env={**os.environ, "GATE_REPS": str(REPS)})
        failed = [m.strip() for m in re.findall(r"GATE FAILED (.*)", p.stderr)]
        keyf = [x for x in failed if x.split(":")[0] in gates]
        verdicts.append((l, p.returncode, keyf, [x for x in failed if x not in keyf]))
        f.write(f"{l}\t{'pass' if p.returncode == 0 else 'fail'}\t{len(keyf)}\t{len(failed) - len(keyf)}\t{' | '.join(failed)}\n")

g = lambda x: f"{x:.4g}"
print(f"{len(labels)} runs, {sum(1 for v in verdicts if v[1])} fail; distinct failing sets: {len({tuple(sorted(v[2] + v[3])) for v in verdicts})}")
print(f"all rules independent at their pooled rates: P(run fails on a key) = {1 - math.prod(1 - r['predicted_fail'] for r in rows):.3f}")
print("| key | rule | runs failed | reps over bound | predicted | stat median (best to worst) | pooled median (min to max) |")
print("|---|---|---|---|---|---|---|")
for r in sorted(rows, key=lambda r: (-r["fails"], -r["reps_over"], r["closest_margin_pct"])):
    if r["fails"] or r["reps_over"] or r["closest_margin_pct"] < 5:
        print(f"| {r['key']} | {r['rule']} | {r['fails']} of {r['runs']} | {r['reps_over']} of {r['reps']} | {r['predicted_fail']:.3f} | "
              f"{g(r['stat_median'])} ({g(r['stat_best'])} to {g(r['stat_worst'])}) | {g(r['pool_median'])} ({g(r['pool_min'])} to {g(r['pool_max'])}) |")
for l, code, keyf, harness in verdicts:
    print(f"{l}: {'pass' if code == 0 else 'FAIL'} {' | '.join(keyf + harness)}")
