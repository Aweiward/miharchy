import os,sys,json,glob,collections,statistics as st
H=os.path.expanduser('~/.cache/miharchy-bench')
scen=sys.argv[1]; pat=sys.argv[2:]
import fnmatch
labs=[l for l in sorted(os.listdir(H+'/results')) if any(fnmatch.fnmatch(l,p) for p in pat) and os.path.isdir(f'{H}/results/{l}/{scen}')]
out=[]
for lab in labs:
    for f in glob.glob(f'{H}/results/{lab}/{scen}/*.json'):
        k=int(os.path.basename(f)[:-5])
        if k==0: continue
        j=json.load(open(f)); o=j['bench'].get('opentrace')
        if not o or 'shown' not in o: continue
        d=f'{H}/runs/{lab}/{scen}-{k}'
        try:
            t0=int(open(d+'/t0').read())
            rows=[(float(l.split('\t')[0])-t0,float(l.split('\t')[1])) for l in open(d+'/core/fsync.tsv')]
            wf=[(float(l.split('\t')[0])-t0,float(l.split('\t')[1])) for l in open(d+'/window-fsync.tsv')]
            cl=len(open(d+'/core/core.log').readlines()); wl=len(open(d+'/window.log').readlines())
        except Exception as e:
            rows=wf=[];cl=wl=-1
        post=[r for r in rows if r[0]>0]
        out.append(dict(lab=lab,k=k,rev=j['rev'],nat=j.get('native'),ro=o['readerOpen'],pl=o['pagesListed'],sc=o.get('scanned'),sh=o['shown'],post=post,wf=wf,cl=cl,wl=wl))
print(scen,len(out),'reps',len(labs),'labels')
by=collections.defaultdict(list)
for r in out: by[(r['rev'],r['nat'])].append(r)
for key,rs in sorted(by.items(),key=str):
    slow=[r for r in rs if r['pl']>25]
    print(key,'n',len(rs),'listed>25:',len(slow),'median ro %.1f pl %.1f sh %.1f'%(st.median(r['ro'] for r in rs),st.median(r['pl'] for r in rs),st.median(r['sh'] for r in rs)),
          'npost fsync dist',dict(collections.Counter(len(r['post']) for r in rs)))
json.dump(out,open(f'gen_{scen}.json','w'))
