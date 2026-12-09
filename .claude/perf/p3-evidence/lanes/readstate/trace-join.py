import json,re,glob,os
R=os.path.expanduser('~/.cache/miharchy-bench')
rows=[]
for rep in range(1,31):
    res=json.load(open(f'{R}/results/p3-rs-trace/opentrace-ltr-2000w/{rep}.json'))['bench']['opentrace']
    log=open(f'{R}/runs/p3-rs-trace/opentrace-ltr-2000w-{rep}/core/core.log').read().splitlines()
    pi=[i for i,l in enumerate(log) if l.startswith('PAGES')]
    if not pi: print(rep,'no PAGES'); continue
    i=pi[-1]; m=dict(re.findall(r'(\w+)=([\d.]+)',log[i])); t=float(m['t']); tot=float(m['total'])
    # writer jobs overlapping [t-30, t+tot]
    db=[]
    for l in log:
        if l.startswith('DBRUN'):
            d=dict(re.findall(r'(\w+)=([\w.:]+)',l)); q=float(d['t'])
            if t-30<=q<=t+tot+5: db.append(f"{d['at']}@{q-t:+.1f}w{d['wait']}r{d['run']}")
    gc=[l for l in log[max(0,i-12):i+3] if 'Pause' in l]
    rows.append((res['pagesListed'],rep,tot,m['archive'],m['list'],m['readState'],db,[re.sub(r'.*Pause ','',g)[:50] for g in gc]))
for r in sorted(rows):
    print(f"listed={r[0]:.1f} rep={r[1]} core total={r[2]:.1f} archive={r[3]} list={r[4]} readState={r[5]} | {' '.join(r[6])} | GC {r[7]}")
