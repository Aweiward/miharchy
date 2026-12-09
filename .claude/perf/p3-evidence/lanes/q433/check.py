#!/usr/bin/env python3
# check.py <label>...  : per label, reps (rep 0 skipped) with a paced frame >16 ms, by index. HIT = any rep with index 9 over 16.
import json, glob, os, sys
R = os.path.expanduser('~/.cache/miharchy-bench/results')
for lab in sys.argv[1:]:
    reps = hit9 = 0; other = []
    for f in sorted(glob.glob(f'{R}/{lab}/paged-*-2000w/*.json')):
        if f.endswith('/0.json'): continue
        d = json.load(open(f)); jp = d['bench']['turns']['raw']['jankPaced']; reps += 1
        over = [i for i, x in enumerate(jp) if x > 16]
        hit9 += 9 in over; other += [(os.path.basename(f), i) for i in over if i != 9]
    print(f'{lab}: reps={reps} idx9_hits={hit9} other={other} -> {"HIT" if hit9 else "CLEAN" if reps >= 4 else "?"}')
