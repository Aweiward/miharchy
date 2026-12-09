#!/usr/bin/env python3
# Mine results/<label>/paged-*-2000w/*.json for paced frames >16 ms (QML view only). Text parsing only.
import json, glob, os, sys, collections
R = os.path.expanduser('~/.cache/miharchy-bench/results')
THR = 16.0
rows = []  # label, rev, mode, size, reps, hit-reps, idx list, mtime
import re
# pre-0.native-field labels that ran the native surface (flag on): p2-int1-on-*, p2-mf2-onprof
NATIVE_LABEL = re.compile(r'(^|-)on(-|prof)')
for lab in sorted(os.listdir(R)):
    if NATIVE_LABEL.search(lab): continue
    for sc in sorted(glob.glob(f'{R}/{lab}/paged-*-2000w')):
        reps = 0; hits = []; rev = set(); mt = 0; nmiss = 0
        for f in glob.glob(sc + '/*.json'):
            if os.path.basename(f) == '0.json': continue
            try: d = json.load(open(f))
            except Exception: continue
            if d.get('native') is True: continue
            jp = d.get('bench', {}).get('turns', {}).get('raw', {}).get('jankPaced')
            if not isinstance(jp, list) or len(jp) < 30: nmiss += 1; continue
            reps += 1; rev.add(d.get('rev')); mt = max(mt, os.path.getmtime(f))
            idx = [i for i, x in enumerate(jp) if x > THR]
            if idx: hits.append((int(os.path.basename(f)[:-5]), idx))
        if reps:
            rows.append((lab, ','.join(sorted(map(str, rev))), os.path.basename(sc).split('-')[1], reps, hits, mt, nmiss))
out = sys.argv[1] if len(sys.argv) > 1 else 'mine.tsv'
with open(out, 'w') as o:
    o.write('label\trev\tmode\treps\thitreps\tidx9reps\tindices\tmtime\n')
    for lab, rev, mode, reps, hits, mt, nm in sorted(rows, key=lambda r: (r[5], r[0])):
        idxs = ' '.join(f'r{r}:{"/".join(map(str,i))}' for r, i in sorted(hits))
        o.write(f'{lab}\t{rev}\t{mode}\t{reps}\t{len(hits)}\t{sum(9 in i for _, i in hits)}\t{idxs}\t{int(mt)}\n')
# per rev rollup
agg = collections.defaultdict(lambda: [0, 0, 0, set()])
for lab, rev, mode, reps, hits, mt, nm in rows:
    a = agg[rev]; a[0] += reps; a[1] += len(hits); a[2] += sum(9 in i for _, i in hits); a[3].add(lab)
with open(out.replace('.tsv', '-byrev.tsv'), 'w') as o:
    o.write('rev\treps\thitreps\tidx9reps\tlabels\n')
    for rev, (n, h, h9, labs) in sorted(agg.items()):
        o.write(f'{rev}\t{n}\t{h}\t{h9}\t{len(labs)}\n')
