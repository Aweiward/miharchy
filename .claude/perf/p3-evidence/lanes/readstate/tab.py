import json,glob,os,sys,re
R=os.path.expanduser('~/.cache/miharchy-bench/results')
labels=sys.argv[2:]
scen=sys.argv[1]
rows=[]
for lab in labels:
    for f in sorted(glob.glob(f'{R}/{lab}/{scen}/*.json'), key=lambda p:int(os.path.basename(p)[:-5])):
        k=int(os.path.basename(f)[:-5])
        if k==0: continue
        j=json.load(open(f)); o=j.get('bench',{}).get('opentrace')
        if not o or 'shown' not in o: continue
        rows.append((lab,k,j.get('rev'),j.get('native'),o['readerOpen'],o['pagesListed'],o.get('scanned'),o['shown'],j.get('load')))
for r in rows:
    lab,k,rev,nat,ro,pl,sc,sh,ld=r
    print(f"{lab:22s} {k:2d} {rev} nat={nat} open={ro:6.1f} listed={pl:6.1f} d={pl-ro:6.1f} scanned={sc if sc is None else round(sc,1)} shown={sh:6.1f} {'SLOW' if pl>25 else ''}")
