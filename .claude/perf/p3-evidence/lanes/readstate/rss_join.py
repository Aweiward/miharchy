import json,os,statistics as st,sys,glob
H=os.path.expanduser('~/.cache/miharchy-bench')
o=json.load(open('gen_opentrace-ltr-2000w.json'))
# add p3-base-on-r01 ltr
import subprocess
rows=[]
for r in o:
    d=f"{H}/runs/{r['lab']}/opentrace-ltr-2000w-{r['k']}"
    t0=int(open(d+'/t0').read())
    st_=[int(l.split()[0])-t0 for l in open(d+'/rss.tsv')]
    F1=r['post'][0][0]
    rows.append(dict(lab=r['lab'],k=r['k'],pl=r['pl'],ro=r['ro'],F1=F1,stamps=st_))
json.dump(rows,open('rss_rows.json','w'))
OPEN=1860.4  # median normal F1-pl : the open's time after t0 [I]
def x(r):
    # offset of the first sampler stamp at or after OPEN-40 ms, from OPEN
    c=[s-OPEN for s in r['stamps'] if s>=OPEN-40]
    return c[0] if c else None
S=[r for r in rows if r['pl']>25]; N=[r for r in rows if r['pl']<=25]
print('slow x (ms from est open to next sampler stamp):',sorted(round(x(r)) for r in S))
import collections
def hist(rs,bw=25,lo=-40,hi=230):
    c=collections.Counter()
    for r in rs:
        v=x(r); c[int((v-lo)//bw)]+=1
    return [(lo+i*bw,c[i]) for i in range(int((hi-lo)//bw)+1)]
print('normal hist',hist(N)); print('slow hist',hist(S))
# period
per=[b-a for r in rows for a,b in zip(r['stamps'],r['stamps'][1:])]
print('sampler period median %.1f'%st.median(per))
# phase of sampler relative to t0: stamp k at t0 + 26 + k*226 ?
print('first stamp offset median %.1f sd %.1f'%(st.median(r['stamps'][0] for r in rows),st.pstdev([r['stamps'][0] for r in rows])))
