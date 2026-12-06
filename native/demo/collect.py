#!/usr/bin/env python3
# collect.py rep <run dir>     one rep's result: the driver's lines + the sampler's maxima per phase, as JSON
# collect.py line <result.json>  one summary line
# collect.py sum <label> <mode>  median and worst of the reps (rep 0, the warm-up, left out)
import json, re, sys, os, glob, statistics

def rep(run):
    log = open(f"{run}/window.log").read()
    marks, res, first, env = {}, None, {}, None
    for m in re.finditer(r"SG (\w+) (.*)", log):
        k, v = m.group(1), m.group(2)
        if k == "PHASE": n, t = v.split(); marks[n] = int(t)
        elif k == "RESULT": res = json.loads(v)
        elif k == "FIRST_SHOWN": first.update(json.loads(v))
        elif k == "ENV": env = json.loads(v)
    rows = [list(map(float, l.split())) for l in open(f"{run}/rss.tsv") if len(l.split()) == 6]
    names = ["settle", "paced", "burst", "sweep", "end"] if "paced" in marks else ["settle", "scroll", "end"]
    mem = {}
    def mx(lo, hi):
        sel = [r for r in rows if lo <= r[0] <= hi]
        if not sel: return None
        return {"rssMB": max(r[1] for r in sel) / 1024, "pssMB": max(r[2] for r in sel) / 1024, "vramMB": max(r[3] for r in sel) / 1024, "vramSumMB": max(r[4] for r in sel) / 1024, "coreMB": max(r[5] for r in sel) / 1024}
    if rows:
        bounds = [rows[0][0]] + [marks[n] for n in names if n in marks]
        for a, b, n in zip(bounds, bounds[1:], ["open"] + names):
            mem[n] = mx(a, b)
        mem["all"] = mx(rows[0][0], rows[-1][0])
        # the floor: before the chapter opens, an empty window
        mem["floor"] = mx(rows[0][0], marks.get("settle", rows[0][0] + 3000)) if "settle" in marks else None
        # the settled floor: the empty window after its first configure, the last sample before the chapter opens
        if "open" in marks:
            pre = [r for r in rows if r[0] <= marks["open"]]
            if pre: mem["settled"] = {"rssMB": pre[-1][1] / 1024, "pssMB": pre[-1][2] / 1024, "vramMB": pre[-1][3] / 1024, "vramSumMB": pre[-1][4] / 1024, "coreMB": pre[-1][5] / 1024}
    return {"env": env, "first": first, "result": res, "mem": mem}

def line(p):
    r = json.load(open(p)); x = r["result"] or {}
    f = r["first"]; m = r["mem"].get("all") or {}
    if "paced" in x: t = x["paced"]; return f"first shown {f.get('shown')} | paced p50 {t['p50']} p99 {t['p99']} max {t['max']} n={t['n']} | burst max {x['burst']['max']} sweep max {x['sweep']['max']} skipped {x['skipped']} | rss {m.get('rssMB',0):.0f} pss {m.get('pssMB',0):.0f} vram {m.get('vramMB',0):.0f} core {m.get('coreMB',0):.0f}"
    return f"first shown {f.get('shown')} | blank {x.get('blankSamples')}/{x.get('samples')} pages {x.get('fromPage')}->{x.get('toPage')} | rss {m.get('rssMB',0):.0f} pss {m.get('pssMB',0):.0f} vram {m.get('vramMB',0):.0f} core {m.get('coreMB',0):.0f}"

def summ(label, mode):
    base = os.environ.get("SG_SCRATCH", "/tmp/claude-1000/s/796615035158/scratchpad/arena4/sg2")
    reps = [json.load(open(p)) for p in sorted(glob.glob(f"{base}/runs/{label}/{mode}-[1-9]*/result.json"))]
    def col(f): return [v for v in (f(r) for r in reps) if v is not None]
    def show(name, xs, fmt="%.2f"):
        if xs: print(f"  {name}: median {fmt % statistics.median(xs)}  worst {fmt % max(xs)}  all {[fmt % x for x in xs]}")
    print(f"{label} {mode}: {len(reps)} reps")
    show("first shown ms", col(lambda r: r['first'].get('shown')))
    if mode not in ("webtoon", "slices"):
        for ph in ("paced", "burst", "sweep"):
            show(f"{ph} p50 ms", col(lambda r: r['result'][ph]['p50']))
            show(f"{ph} p99 ms", col(lambda r: r['result'][ph]['p99']))
            show(f"{ph} max ms", col(lambda r: r['result'][ph]['max']))
            show(f"{ph} skipped", col(lambda r: r['result']['skipped'][ph]), "%d")
    else:
        show("blank samples", col(lambda r: r['result']['blankSamples']), "%d")
        show("pages crossed", col(lambda r: r['result']['pagesCrossed']), "%d")
    for ph in ("settled", "open", "paced", "burst", "sweep", "scroll", "all"):
        for k in ("rssMB", "pssMB", "vramMB", "vramSumMB", "coreMB"):
            show(f"{ph} {k}", col(lambda r: (r['mem'].get(ph) or {}).get(k)), "%.0f")

if __name__ == "__main__":
    if sys.argv[1] == "rep": print(json.dumps(rep(sys.argv[2])))
    elif sys.argv[1] == "line": print(line(sys.argv[2]))
    elif sys.argv[1] == "sum": summ(sys.argv[2], sys.argv[3])
