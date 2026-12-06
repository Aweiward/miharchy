#!/usr/bin/env python3
"""Each gate's rule next to the median, range and worst rep of passing runs, for setting worst-rep bounds.
  gatestats.py <gates.json> <label> [<label> ...]"""
import json, os, statistics, sys

BENCH = os.path.expanduser("~/.cache/miharchy-bench/results")


def values(label, scen, metric):
    d = os.path.join(BENCH, label, scen)
    out = []
    for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
        if f.endswith(".json") and f != "0.json":
            o = json.load(open(os.path.join(d, f)))
            r = {"bench": o["bench"], "rss": o.get("rss") or {}}
            node = r["rss"] if metric.startswith("rss.") else r["bench"]
            for k in (metric[4:] if metric.startswith("rss.") else metric).split("."):
                node = node.get(k) if isinstance(node, dict) else None
            if isinstance(node, (int, float)):
                out.append(node)
    return out



def main():
  gates = json.load(open(sys.argv[1]))
  print("| gate | rule | " + " | ".join(f"{l}: median (min-max)" for l in sys.argv[2:]) + " | spread of worst label |")
  print("|---|---|" + "---|" * (len(sys.argv) - 1))
  for key, rules in gates.items():
      scen, metric = key.split(".", 1)
      rule = "; ".join(("worst " if r.get("of") == "worst" else "median ") + ("<= " + str(r["max"]) if "max" in r else ">= " + str(r["min"])) for r in (rules if isinstance(rules, list) else [rules]))
      cells, spread = [], 0
      for l in sys.argv[2:]:
          xs = values(l, scen, metric)
          if not xs:
              cells.append("n/a")
              continue
          m = statistics.median(xs)
          cells.append(f"{m:g} ({min(xs):g}-{max(xs):g}) n={len(xs)}")
          if m:
              spread = max(spread, (max(xs) - min(xs)) / abs(m))
      print(f"| {key} | {rule} | " + " | ".join(cells) + f" | {spread:.0%} |")


if __name__ == "__main__":
    main()
