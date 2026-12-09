#!/usr/bin/env python3
# Order mine-byrev.tsv revisions along the stack line (perf/p2-stack2 first-parent chain, a573ddc..32c7d9f) and the main
# first-parent line. Off-line revisions are placed after their merge-base with the stack tip. Needs: git on the phase3 tree.
import subprocess, csv, collections
G = '/home/ethos/Projects/miharchy/.claude/worktrees/phase3'
def git(*a): return subprocess.run(['git', '-C', G, *a], capture_output=True, text=True).stdout.split()
stack = git('rev-list', '--first-parent', '--reverse', 'a573ddc..32c7d9f')
stack = ['a573ddc'] + [s[:7] for s in stack]
idx = {s: i for i, s in enumerate(stack)}
agg = collections.defaultdict(lambda: [0, 0, 0, 0])  # reps, hit-any, hit-idx9, labels
for r in csv.DictReader(open('mine.tsv'), delimiter='\t'):
    rev = r['rev'].replace('+dirty', '')
    if not rev or ',' in rev: continue
    a = agg[rev]; a[0] += int(r['reps']); a[1] += int(r['hitreps']); a[2] += int(r['idx9reps']); a[3] += 1
rows = []
for rev, (n, h, h9, nl) in agg.items():
    full = git('rev-parse', rev)
    if not full: continue
    full = full[0]
    anc = subprocess.run(['git', '-C', G, 'merge-base', '--is-ancestor', rev, 'e327a78']).returncode == 0
    if anc: key, pos = -1, 'ancestor of e327a78'
    elif rev in idx: key, pos = idx[rev], f'stack step {idx[rev]}'
    else:
        mb = git('merge-base', full, '32c7d9f')[0][:7]
        k = idx.get(mb)
        if k is None:  # find nearest stack commit that is an ancestor
            k = max((i for s, i in idx.items() if subprocess.run(['git','-C',G,'merge-base','--is-ancestor',s,full]).returncode == 0), default=-1)
        key, pos = k + 0.5, f'off-line, after step {k}'
    rows.append((key, rev, n, h, h9, nl, pos))
print('| order | rev | reps | any >16ms | idx9 >16ms | labels | position |\n|---|---|---|---|---|---|---|')
for key, rev, n, h, h9, nl, pos in sorted(rows):
    print(f'| {key} | {rev} | {n} | {h} | {h9} | {nl} | {pos} |')
