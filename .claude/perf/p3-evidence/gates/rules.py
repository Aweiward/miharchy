#!/usr/bin/env python3
"""Score candidate gate procedures on saved reps, with gates.json bounds unchanged.

rules.py <reps.tsv> <gates.json> <design labels,...> <held-out labels,...>

For each procedure it prints:
  boot  P(one gate run fails) on unchanged code, from 20,000 bootstrap gate runs drawn from the design reps
  replay  verdicts of the held-out runs (a rerun uses the same scenario of the next held-out run)
  stall  P(a gate run on a stalled tree fails), from the stalled-tree reps of strip-2000 (the only first-start webtoon
         scenario in the gate) and of a proposed first-start webtoon probe of N reps
"""
import collections, glob, json, os, random, sys

N_BOOT = 20000
CEIL = float(os.environ.get("CEIL", "1.5"))
R = os.path.expanduser("~/.cache/miharchy-bench/results")
STALLED = ("13ac3cf", "1168dcd", "32c7d9f", "f302847")


def rules_of(gates):
    out = collections.defaultdict(list)
    for full, rs in json.load(open(gates)).items():
        scen, key = full.split(".", 1)
        for r in rs if isinstance(rs, list) else [rs]:
            out[scen].append((key, r))
    return out


def load_reps(path):
    runs = collections.defaultdict(lambda: collections.defaultdict(dict))
    for line in open(path).read().splitlines()[1:]:
        label, scen, rep, key, value = line.split("\t")
        runs[label][scen].setdefault(rep, {})[key] = float(value)
    return {l: {s: list(reps.values()) for s, reps in ss.items()} for l, ss in runs.items()}


def over(v, r):
    return v > r["max"] if "max" in r else v < r["min"]


def far(v, r):
    return v > r["max"] * CEIL if "max" in r else v < r["min"] / CEIL


def median(xs):
    s = sorted(xs)
    n = len(s)
    return s[n // 2] if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2


def judge(reps, rules, count_rule):
    """'fail', 'ambiguous' or 'pass' for one scenario's reps."""
    verdict = "pass"
    for key, r in rules:
        vs = [x[key] for x in reps if key in x]
        if not vs:
            continue
        if r.get("of") != "worst":
            if over(median(vs), r):
                verdict = "ambiguous" if count_rule else "fail"
            continue
        n_over = sum(over(v, r) for v in vs)
        if not count_rule:
            if n_over:
                return "fail"
        elif any(far(v, r) for v in vs):
            return "fail"
        elif n_over >= 2:
            verdict = "ambiguous"
    return verdict


PROCS = {
    "P0 today: median of 5, worst of 5": dict(count=False, rerun=False),
    "P1 rerun any failing scenario once, fail if the rerun fails too": dict(count=False, rerun=True),
    "P2 worst rules: fail at once on a rep over 1.5x the bound, else fail on 2+ reps over": dict(count=True, rerun=False),
    "P3 P2, and a scenario under 1.5x but failing gets one rerun": dict(count=True, rerun=True),
}


def scen_fails(reps, rules, proc, redraw):
    v = judge(reps, rules, proc["count"])
    if v == "pass":
        return False
    if v == "fail" and not proc["rerun"]:
        return True
    if v == "ambiguous" and not proc["rerun"]:
        return True
    if proc["count"] and v == "fail":
        return True
    return judge(redraw(), rules, proc["count"]) != "pass"


def stalled_reps(scen, key):
    a, b = key.split(".", 1)
    out = []
    for f in glob.glob(f"{R}/*/{scen}/*.json"):
        if os.path.basename(f) == "0.json":
            continue
        try:
            r = json.load(open(f))
        except Exception:
            continue
        if str(r.get("rev"))[:7] in STALLED and r.get("native") is True:
            v = (r.get("bench") or {}).get(a, {}).get(b)
            if isinstance(v, (int, float)):
                out.append({key: float(v)})
    return out


def main():
    reps_tsv, gates, design, held = sys.argv[1], sys.argv[2], sys.argv[3].split(","), sys.argv[4].split(",")
    rules = rules_of(gates)
    runs = load_reps(reps_tsv)
    pool = collections.defaultdict(list)
    for l in design:
        for s, reps in runs[l].items():
            pool[s] += reps
    rnd = random.Random(1)
    strip = stalled_reps("strip-2000", "open.ms")
    probe = stalled_reps("opentrace-webtoon-2000", "opentrace.shown")
    probe_rule = [("opentrace.shown", {"max": 150, "of": "worst"})]
    print(f"design reps per scenario: {min(len(v) for v in pool.values())} to {max(len(v) for v in pool.values())}; "
          f"stalled strip-2000 reps {len(strip)} ({sum(x['open.ms'] > 150 for x in strip)} over 150 ms); "
          f"stalled first-start webtoon reps {len(probe)} ({sum(x['opentrace.shown'] > 150 for x in probe)} over 150 ms)")
    for name, proc in PROCS.items():
        draw = lambda s, n=5: [rnd.choice(pool[s]) for _ in range(n)]
        fails = 0
        per = collections.Counter()
        for _ in range(N_BOOT):
            bad = [s for s in rules if s in pool and scen_fails(draw(s), rules[s], proc, lambda s=s: draw(s))]
            fails += bool(bad)
            per.update(bad)
        replay = []
        for i, l in enumerate(held):
            nxt = held[(i + 1) % len(held)]
            bad = [s for s in rules if s in runs[l] and scen_fails(runs[l][s], rules[s], proc, lambda s=s: runs[nxt][s])]
            replay.append(f"{l[-3:]}:{'FAIL ' + '+'.join(bad) if bad else 'pass'}")
        sdraw = lambda xs, n: [rnd.choice(xs) for _ in range(n)]
        caught = sum(scen_fails(sdraw(strip, 5), rules["strip-2000"], proc, lambda: sdraw(strip, 5)) for _ in range(N_BOOT))
        print(f"\n{name}\n  boot: P(run fails) {fails / N_BOOT:.4f}; P(20 of 20 pass) {(1 - fails / N_BOOT) ** 20:.3f}; "
              f"top: {', '.join(f'{s} {c / N_BOOT:.3f}' for s, c in per.most_common(4))}")
        print(f"  replay held-out: {'; '.join(replay)}")
        print(f"  stall via strip-2000 (5 reps): caught {caught / N_BOOT:.3f}")
        for n in (5, 20, 40, 55, 70):
            c = sum(scen_fails(sdraw(probe, n), probe_rule, dict(count=False, rerun=False), None) for _ in range(4000))
            print(f"  stall via first-start webtoon probe, {n} reps, any rep > 150 ms fails: caught {c / 4000:.3f}"
                  if name.startswith("P0") else "", end="\n" if name.startswith("P0") else "")


if __name__ == "__main__":
    main()
