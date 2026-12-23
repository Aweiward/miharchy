#!/usr/bin/env python3
"""clickproof-report.py <clickproof dir> [<broken clickproof dir>]: the records by mode and state, the shards' own totals,
and the zoomed MENU records one by one. With a second dir, a run with a deliberate break: every zoomed MENU record has to
fail there, and no armed or hidden record may. Exits 1 when the proof does not hold."""
import collections, glob, json, os, sys


def read(d):
    recs = [json.loads(l) for l in open(d + "/clicks.jsonl")]
    shards = [json.load(open(f)) for f in sorted(glob.glob(d + "/shard-*.json"))]
    return recs, shards


good, shards = read(sys.argv[1])
key = lambda r: (r["tag"], r["state"])
bad = [r for r in good if not r["ok"]]
sums = [s["bench"]["clickproof"] for s in shards if "clickproof" in s["bench"]]
odd = [f for s in sums for f in s["failures"]]
missing = len(shards) - len(sums)
print(f"{sys.argv[1]}: rev {set(s['rev'] for s in shards)}, surface {set(s['surface'] for s in sums)}, {len(sums)} shards" + (f", {missing} UNFINISHED" if missing else ""))
print(f"  {len(good)} click records, {len(good) - len(bad)} ok, {len(bad)} failed, {len(good) - len(set(map(key, good)))} repeated; {sum(s['disagreements'] for s in sums)} disagreements in all (waits, double clicks and swipes too)")
table = collections.Counter((r["mode"], r["state"], r["ok"]) for r in good)
for mode in sorted({r["mode"] for r in good}):
    print("  %-15s" % mode + "   ".join(f"{st} {table[mode, st, True]}/{table[mode, st, True] + table[mode, st, False]}" for st in ("hidden", "shown_unarmed", "shown_armed")))
matrix = collections.Counter((r["mode"], r["state"]) for r in good if r["tag"].startswith("matrix:"))
print("  matrix:", ", ".join(f"{m} {s} {n}" for (m, s), n in sorted(matrix.items())))
armed = collections.Counter(r["target"] for r in good if r["mode"] == "webtoon" and r["state"] == "shown_armed" and r["ok"])
print("  webtoon armed presses that did their job:", dict(armed))
menu = [r for r in good if r.get("zoomMenu")]
print(f"  zoomed MENU records: {dict(collections.Counter(r['mode'] for r in menu))}, ok {sum(r['ok'] for r in menu)}, HUD hid {sum(not r['observed']['hudAfter'] for r in menu)}, a control fired {sum(bool(r['observed']['changed']) for r in menu)}")
for f in odd[:12]:
    print("  FAIL", json.dumps(f)[:420])
holes = [f"matrix {m} {s}" for m, want in (("paged-ltr", 360), ("paged-rtl", 360), ("paged-vertical", 360), ("webtoon", 336)) for s in ("shown_unarmed", "shown_armed") if matrix[m, s] != want]
holes += [f"{m} hidden" for m in {r["mode"] for r in good} if not table[m, "hidden", True]]
holes += [f"webtoon armed {c}" for c in {r["target"] for r in good if r["mode"] == "webtoon" and r["target"]} if armed[c] != 24]
holes += [f"zoomed MENU {m}" for m in ("paged-ltr", "paged-rtl", "paged-vertical") if sum(r["mode"] == m for r in menu) != 12]
if holes:
    print("  NOT COVERED:", ", ".join(holes))
fails = bool(holes or bad or odd or missing or sum(s["disagreements"] for s in sums))
if len(sys.argv) > 2:
    broken, _ = read(sys.argv[2])
    state = {key(r): r for r in broken}
    hit = [r for r in menu if key(r) in state and not state[key(r)]["ok"]]
    by = collections.Counter(r["state"] for r in broken if not r["ok"])
    print(f"  against {sys.argv[2]}: {len(broken)} records, failed by state {dict(by)}; zoomed MENU records that fail there: {len(hit)} of {len(menu)}")
    fails |= len(hit) != len(menu) or not menu or by["shown_armed"] or by["hidden"]
sys.exit(bool(fails))
