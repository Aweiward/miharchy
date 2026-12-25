#!/usr/bin/env python3
"""disk-report.py <label...>: what core and its host wrote to disk while the refetch scenario read a chapter, from
writeshim.c's log (bench.sh run with BENCH_WRITES=1 BENCH_KEEP=1), by folder, and the page images left in the data folder
afterwards. Writes count from the first open to the end of the run. Exits 1 when an incognito run wrote a byte anywhere but INCOGNITO_MAY, or left a page image behind; or when a normal run
shows no page cache bytes, which would mean the count sees nothing."""
import glob, json, os, sys

bench = os.environ.get("MIHARCHY_BENCH_DIR", os.path.expanduser("~/.cache/miharchy-bench"))
FOLDERS = ["pages/", "host/cache/downloads/", "host/cache/network/", "core.db", "host/files/"]
# What an incognito read may still write: the database, the host's cookies and user agents, and the library's cover
# thumbnails, which core makes in the background. A write anywhere else fails the run.
INCOGNITO_MAY = ("core.db", "host/files/", "other: covers")
IMAGE = (b"\xff\xd8\xff", b"\x89PNG", b"RIFF", b"GIF8")


def folder(path, data):
    rel = path[len(data):]
    return next((f for f in FOLDERS if rel.startswith(f)), "other: " + rel.split("/")[0])


def images(data):
    """Files that hold an image, outside the library's covers: the page cache, temporary files, the HTTP cache."""
    out = []
    for root, _, files in os.walk(data):
        if os.path.relpath(root, data).split("/")[0] in ("covers", "downloads"):
            continue
        for f in files:
            with open(os.path.join(root, f), "rb") as fh:
                if fh.read(4).startswith(IMAGE):
                    out.append(os.path.relpath(os.path.join(root, f), data))
    return out


bad = []
for label in sys.argv[1:]:
    runs = sorted(glob.glob(f"{bench}/runs/{label}/refetch-*"))
    if not runs:
        bad.append(f"{label}: no runs in {bench}")
    for run in runs:
        name = os.path.basename(run)
        incognito = "-incognito-" in name
        data = f"{bench}/data/{label}/{name}/"
        marks = [json.loads(l.split("BENCH phase ", 1)[1]) for l in open(run + "/window.log") if "BENCH phase " in l]
        start = next((m["at"] for m in marks if m["name"] == "open"), None)
        if start is None or not os.path.isdir(data) or not os.path.exists(run + "/core/writes.tsv"):
            bad.append(f"{label} {name}: no open phase, data folder (BENCH_KEEP=1) or write log (BENCH_WRITES=1)"); continue
        bytes_ = {}
        for line in open(run + "/core/writes.tsv"):
            at, n, path = line.rstrip("\n").split("\t", 2)
            if int(at) >= start:
                key = folder(path, data)
                bytes_[key] = bytes_.get(key, 0) + int(n)
        left = images(data)
        print(f"{label} {name}: " + (", ".join(f"{k} {v} B" for k, v in sorted(bytes_.items())) or "nothing written") + f"; page images left: {len(left)}")
        wrote = sorted(k for k, v in bytes_.items() if v and k not in INCOGNITO_MAY)
        if incognito and (wrote or left):
            bad.append(f"{label} {name}: an incognito read wrote {wrote}, or left page images {left[:5]}")
        if not incognito and not bytes_.get("pages/", 0):
            bad.append(f"{label} {name}: a normal read logged no page cache bytes")
print("\n".join("FAIL " + b for b in bad) or "ok")
sys.exit(bool(bad))
