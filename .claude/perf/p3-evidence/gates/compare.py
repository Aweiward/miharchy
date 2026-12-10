import csv, sys
"""compare.py BASE_RULES FINAL_RULES: per key, the median of run medians and the worst rep, base -> final, and how many final runs broke any rule of the key."""
def load(p):
    rows = {}
    for r in csv.DictReader(open(p), delimiter='\t'):
        k = rows.setdefault(r['key'], dict(r, fails=0, rules=[]))
        k['fails'] = max(k['fails'], int(r['fails']))
        k['rules'].append(r['rule'])
    return rows
b, f = load(sys.argv[1]), load(sys.argv[2])
g = lambda v: f'{v:.4g}'
print('| key | rules | base median of run medians | final | change | base worst rep | final worst rep | final runs breaking a rule |')
print('|---|---|---|---|---|---|---|---|')
for k in sorted(f):
    if k not in b: continue
    bm, fm = float(b[k]['stat_median']), float(f[k]['stat_median'])
    bw, fw = float(b[k]['pool_max']), float(f[k]['pool_max'])
    ch = f'{(fm - bm) / bm * 100:+.1f}%' if bm else '0'
    print(f"| {k} | {'; '.join(f[k]['rules'])} | {g(bm)} | {g(fm)} | {ch} | {g(bw)} | {g(fw)} | {f[k]['fails']} of {f[k]['runs']} |")
