import os,sys,re,json,glob,collections
H=os.path.expanduser('~/.cache/miharchy-bench')
labs=sys.argv[1:]
out=[]
for lab in labs:
    for f in sorted(glob.glob(f'{H}/results/{lab}/opentrace-ltr-2000w/*.json')):
        k=int(os.path.basename(f)[:-5])
        if k==0: continue
        j=json.load(open(f)); o=j['bench'].get('opentrace')
        if not o or 'shown' not in o: continue
        d=f'{H}/runs/{lab}/opentrace-ltr-2000w-{k}'
        t0=int(open(d+'/t0').read()); t1=int(open(d+'/t1').read())
        rows=[]
        for l in open(d+'/core/fsync.tsv'):
            p=l.rstrip('\n').split('\t'); rows.append((float(p[0])-t0,float(p[1]),p[3].rsplit('/',1)[-1] if len(p)>3 else ''))
        post=[r for r in rows if r[0]>0]
        wf=[]
        for l in open(d+'/window-fsync.tsv'):
            p=l.rstrip('\n').split('\t'); wf.append((float(p[0])-t0,float(p[1])))
        corelog=[l for l in open(d+'/core/core.log')]
        winlog=[l for l in open(d+'/window.log')]
        out.append(dict(lab=lab,k=k,rev=j['rev'],ro=o['readerOpen'],pl=o['pagesListed'],sh=o['shown'],post=post,pre=[r for r in rows if r[0]<=0],wf=wf,ncore=len(corelog),nwin=len(winlog),t1=t1-t0,load=j.get('load'),fs=j.get('fsync')))
json.dump(out,open('raw_%s.json'%os.environ.get('TAG','x'),'w'))
for r in out:
    slow=r['pl']>25
    p=r['post']
    F1=p[0][0] if p else None
    print(f"{r['lab']:14s}{r['k']} {r['rev']} ro={r['ro']:5.1f} pl={r['pl']:5.1f} {'SLOW' if slow else '    '} npost={len(p)} F1={F1 and round(F1,0)} post={[ (round(a-F1),b) for a,b,c in p]} corelog={r['ncore']} winlog={r['nwin']} nwf={len(r['wf'])}")
