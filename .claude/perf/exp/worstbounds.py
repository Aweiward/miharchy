#!/usr/bin/env python3
"""Adds a worst-rep rule to every gate that has only a median rule: 1.25 x the worst rep the passing labels saw, or the
median bound if that is looser, rounded up to 2 significant figures. Prints the new gates.json.
  worstbounds.py <gates.json> <label> [<label> ...]"""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from gatestats import values  # noqa: E402


def up(x):
    p = 10 ** (math.floor(math.log10(x)) - 1)
    return math.ceil(x / p) * p


gates = json.load(open(sys.argv[1]))
for key, rules in gates.items():
    rules = rules if isinstance(rules, list) else [rules]
    if any(r.get("of") == "worst" for r in rules):
        continue
    scen, metric = key.split(".", 1)
    seen = [x for l in sys.argv[2:] for x in values(l, scen, metric)]
    (r,) = rules
    if "max" in r:
        bound = up(max(r["max"], 1.25 * max(seen)))
        rules = [r, {"max": int(bound) if bound == int(bound) else bound, "of": "worst"}]
    else:
        raise SystemExit(f"{key}: a min rule with no worst rule; set it by hand")
    gates[key] = rules
print(json.dumps(gates, indent=2))
