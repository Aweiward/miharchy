"""filters-table.py <tag>: filters off vs all on from <tag>-{off,on}-{a,b}-{qml,ng} results, rep 0 (warm-up) left out."""
import json, glob, sys, os, statistics as st
R = os.path.expanduser('~/.cache/miharchy-bench')
tag = sys.argv[1]
def reps(side, surface, cfg):
    out = []
    for b in 'ab':
        for f in glob.glob(f'{R}/results/{tag}-{side}-{b}-{surface}/{cfg}-2000w/*.json'):
            if f.endswith('/0.json'): continue
            out.append(json.load(open(f)))
    return out
def fmt(x):
    x = [v for v in x if v is not None]
    return '-' if not x else '%.2f (%.2f-%.2f)' % (st.median(x), min(x), max(x))
def mw(a, b):
    """two-sided rank-sum p (normal approximation)"""
    from math import erf, sqrt
    n, m = len(a), len(b)
    u = sum((x > y) + 0.5 * (x == y) for x in a for y in b)
    s = sqrt(n * m * (n + m + 1) / 12)
    return 1 - erf(abs(u - n * m / 2) / s / sqrt(2))
for cfg in ('paged-ltr', 'paged-rtl', 'paged-vertical', 'strip'):
    for surface in ('qml', 'ng'):
        off, on = reps('off', surface, cfg), reps('on', surface, cfg)
        if not off: continue
        assert all(r['bench']['look']['shader'] for r in on) if 'look' in on[0]['bench'] else False, 'filters not on'
        rev = {r['rev'] for r in off + on}
        print(f'\n## {cfg} {"native" if surface == "ng" else "QML"}  n={len(off)}/{len(on)} rev={",".join(rev)} errors={sum(len(r["errors"]) for r in off + on)}')
        if cfg == 'strip':
            metrics = [('interval p99', lambda r: r['bench']['stripScroll']['interval']['p99']), ('interval max', lambda r: r['bench']['stripScroll']['interval']['max']),
                       ('dropped', lambda r: r['bench']['stripScroll']['dropped']), ('blankFrames', lambda r: r['bench']['stripScroll']['blankFrames'])]
        else:
            metrics = [('paced p50', lambda r: r['bench']['turns']['paced']['p50']), ('paced p99 (worst of 30)', lambda r: r['bench']['turns']['paced']['p99']),
                       ('burst p99', lambda r: r['bench']['turns']['burst']['p99']), ('sweep p99', lambda r: r['bench']['turns']['sweep']['p99']), ('sweep max', lambda r: r['bench']['turns']['sweep']['max'])]
            extra = [k for k in on[0]['bench']['turns'] if 'ank' in k or 'interval' in k.lower()]
        metrics += [('vram max MiB', lambda r: r['rss']['all']['vram']['max'] / 1024), ('rss max MiB', lambda r: r['rss']['all']['rss']['max'] / 1024)]
        for name, f in metrics:
            a, b = [f(r) for r in off], [f(r) for r in on]
            a, b = [v for v in a if v is not None], [v for v in b if v is not None]
            print('  %-24s off %-22s on %-22s p=%.2f' % (name, fmt(a), fmt(b), mw(a, b) if len(set(a + b)) > 1 else 1))
