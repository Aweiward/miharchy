#!/usr/bin/env python3
"""Page fetches while one of core's saves is stuck in fsync: what does a slow save add to a page?
  bench.sh run <label> <tree> slowsave <size> <reps>   (bench.sh holds the lock and builds core, then runs this)
Rep 0 is a warm-up, as in every scenario. Each rep: a fresh reflinked copy of lib-<size>, and core under fsyncshim.so
with every fsync of core.db* made 2 s slower while a flag file exists. Page fetches run over one keep-alive connection,
cycling pages 0-39 of the paged chapter.
  idle        60 fetches with nothing else running
  save        a progress save (chapter.update, as the reader sends) with the flag on; fetches run until it returns
  checkpoint  a 5 MB meta write with the flag on: the WAL passes 1,000 pages, so SQLite checkpoints inside that commit
  idle2       60 fetches again, after the writes above: the control for the two phases below
  upnext      upNext.list in a loop (20 calls, back to back) while fetches run: do page lookups queue behind the ranking?
  updates     update.list in a loop (20 calls) while fetches run
Writes results/<label>/slowsave-<size>/<rep>.json as summarize.py reads it. Its fsyncs are slow on purpose, so the
harness's fsync check does not apply: the result carries no fsync block."""
import http.client, json, os, shutil, socket, subprocess, sys, threading, time

tree, label, size, reps = os.path.abspath(sys.argv[1]), sys.argv[2], sys.argv[3], int(sys.argv[4])
B = os.environ.get("MIHARCHY_BENCH_DIR", os.path.expanduser("~/.cache/miharchy-bench"))
fix = os.path.join(B, f"fixtures/lib-{size}")
ids = json.load(open(os.path.join(fix, "ids.json")))
chapter = ids["ltr"]["chapter"]
out = os.path.join(B, "results", label, f"slowsave-{size}")
os.makedirs(out, exist_ok=True)
rev = subprocess.run(["git", "-C", tree, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
shim = os.path.join(B, "lib/fsyncshim.so")
binary = os.path.join(tree, "core/server/build/install/miharchy-core/bin/miharchy-core")


def call(port, secret, route, body):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=120)
    c.request("POST", f"/api/{route}", json.dumps(body), {"Authorization": f"Bearer {secret}", "content-type": "application/json"})
    r = c.getresponse()
    data = r.read()
    c.close()
    return r.status, data


def fetches(port, secret, until, first=0, count=None):
    """Fetch pages until until() is true (or count fetches): [(start s, latency ms, bytes, status)]."""
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=120)
    got, i = [], first
    while (count is None and not until()) or (count is not None and len(got) < count):
        t = time.perf_counter()
        c.request("GET", f"/api/page/{chapter}/{i % 40}", headers={"Authorization": f"Bearer {secret}"})
        r = c.getresponse()
        n = len(r.read())
        got.append((t, (time.perf_counter() - t) * 1000, n, r.status))
        i += 1
    c.close()
    return got


def stats(xs):
    s = sorted(xs)
    q = lambda p: round(s[min(len(s) - 1, int(p * len(s)))], 3) if s else None
    return {"n": len(s), "p50": q(0.5), "p99": q(0.99), "max": round(s[-1], 3) if s else None}


def slow(port, secret, flag, route, body):
    """Run one save with the flag on, fetching pages meanwhile; the fetches that started while it ran, and its time."""
    done, took = threading.Event(), {}
    def save():
        open(flag, "w").close()
        t = time.perf_counter()
        took["status"], _ = call(port, secret, route, body)
        took["ms"] = (time.perf_counter() - t) * 1000
        took["t"] = t
        os.unlink(flag)
        done.set()
    th = threading.Thread(target=save)
    th.start()
    time.sleep(0.05)
    got = fetches(port, secret, done.is_set)
    th.join()
    during = [g for g in got if g[0] < took["t"] + took["ms"] / 1000]
    return {"saveMs": round(took["ms"], 1), "saveStatus": took["status"], "fetches": stats([g[1] for g in during]),
            "raw": [[round((g[0] - took["t"]) * 1000, 1), round(g[1], 3)] for g in during], "errors": sum(1 for g in got if g[3] != 200)}


def contended(port, secret, route, body, calls=20):
    """Page fetches while one client calls a read route back to back; the fetches' latency and the route's own time.
    {"absent": status} when the tree's core does not serve the route (base-v2 and e327a78 rank Up next in the window)."""
    status, _ = call(port, secret, route, body)
    if status != 200:
        return {"absent": status}
    done, took, bad = threading.Event(), [], []
    def loop():
        for _ in range(calls):
            t = time.perf_counter()
            status, _ = call(port, secret, route, body)
            took.append((time.perf_counter() - t) * 1000)
            if status != 200:
                bad.append(status)
        done.set()
    th = threading.Thread(target=loop)
    th.start()
    time.sleep(0.02)
    got = fetches(port, secret, done.is_set)
    th.join()
    return {"calls": stats(took), "fetches": stats([g[1] for g in got]), "raw": [[round(g[0], 3), round(g[1], 3)] for g in got],
            "errors": sum(1 for g in got if g[3] != 200), "routeErrors": len(bad)}


for rep in range(reps + 1):
    run = os.path.join(B, "runs", label, f"slowsave-{size}-{rep}")
    data = os.path.join(B, "data", label, f"slowsave-{size}-{rep}")
    os.makedirs(run, exist_ok=True)
    shutil.rmtree(data, ignore_errors=True)
    os.makedirs(os.path.dirname(data), exist_ok=True)
    subprocess.run(["cp", "-RP", "--preserve=mode,timestamps", "--reflink=always", os.path.join(fix, "data"), data], check=True)
    for d, _, files in os.walk(data):
        for f in files:
            with open(os.path.join(d, f), "rb") as h:
                while h.read(1 << 22):
                    pass
    subprocess.run(["sync", "-f", data], check=True)
    s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
    flag = os.path.join(run, "slow")
    env = dict(os.environ, LD_PRELOAD=shim, FSYNC_LOG=os.path.join(run, "fsync.tsv"), FSYNC_DELAY_MS="2000", FSYNC_DELAY_MATCH="core.db",
               FSYNC_DELAY_ON=flag, MIHARCHY_CORE_DATA=data, MIHARCHY_CORE_CONFIG=os.path.join(run, "core.json"), MIHARCHY_CORE_PORT=str(port))
    core = subprocess.Popen([binary], env=env, cwd="/tmp", stdout=open(os.path.join(run, "core.log"), "w"), stderr=subprocess.STDOUT, start_new_session=True)
    try:
        for _ in range(240):
            try:
                socket.create_connection(("127.0.0.1", port), 0.2).close()
                break
            except OSError:
                time.sleep(0.25)
        secret = json.load(open(os.path.join(run, "core.json")))["secret"]
        call(port, secret, "library.list", {})
        fetches(port, secret, None, count=40)
        idle = fetches(port, secret, None, count=60)
        result = {"idle": stats([g[1] for g in idle]),
                  "save": slow(port, secret, flag, "chapter.update", {"ids": [chapter], "lastPageRead": 7}),
                  "checkpoint": slow(port, secret, flag, "meta.set", {"metas": [{"scope": "global", "owner": 0, "key": "bench.pad", "value": "x" * 5_000_000}]})}
        result["idle2"] = stats([g[1] for g in fetches(port, secret, None, count=60)])
        result["upnext"] = contended(port, secret, "upNext.list", {})
        result["updates"] = contended(port, secret, "update.list", {"since": int((time.time() - 90 * 86400) * 1000)})
        errors = [f"{k}: {result[k]['errors']} fetches failed" for k in ("save", "checkpoint", "upnext", "updates") if result[k].get("errors")]
        errors += [f"{k}: {result[k]['routeErrors']} route calls failed" for k in ("upnext", "updates") if result[k].get("routeErrors")]
        errors += [f"{k}: the save got HTTP {result[k]['saveStatus']}" for k in ("save", "checkpoint") if result[k]["saveStatus"] != 200]
        json.dump({"label": label, "rev": rev, "rep": rep, "bench": {"slowsave": result}, "errors": errors}, open(os.path.join(out, f"{rep}.json"), "w"))
        print(f"{label} slowsave {size} rep {rep}: " + json.dumps({k: (v if k in ("idle", "idle2") else {kk: vv for kk, vv in v.items() if kk != "raw"}) for k, v in result.items()}))
    finally:
        core.kill()
        core.wait()
        shutil.rmtree(data, ignore_errors=True)
