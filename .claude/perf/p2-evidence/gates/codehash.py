import sys, subprocess, hashlib, fnmatch
rev, mode = sys.argv[1], sys.argv[2]  # mode: old|new
out = subprocess.run(["git","-C","/home/ethos/Projects/miharchy","ls-tree","-r","--full-tree",rev,"--","window","core"],capture_output=True,text=True).stdout
lines=[]; tests=0
for l in out.splitlines():
    meta, path = l.split("\t",1)
    m, t, o = meta.split()
    if path.startswith("window/tests/") : continue
    if mode=="new" and fnmatch.fnmatchcase(path,"core/*/src/test/*"): continue
    if "/src/test/" in path and path.startswith("core/"): tests+=1
    lines.append((path, f"{m} {o} 0\t{path}\n"))
lines.sort(key=lambda x: x[0].encode())
h=hashlib.sha1("".join(x[1] for x in lines).encode()).hexdigest()[:12]
print(rev, mode, h, "core test files hashed:", tests)
