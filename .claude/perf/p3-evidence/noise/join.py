#!/usr/bin/env python3
"""Join the noise sidecar to reps: join.py <noise.tsv> <label> [<label> ...] > reps-noise.tsv

One row per rep (warm-up included, marked rep 0): what the rest of the machine did between the rep's t0 and t1.
foreign_ms is CPU time of every process that is not the bench's window, core or sway; per_s is its mean per second.
"""
import bisect, collections, csv, glob, os, sys

BENCH = os.path.expanduser("~/.cache/miharchy-bench")
rows = list(csv.DictReader(open(sys.argv[1]), delimiter="\t"))
ts = [int(r["ts_ms"]) for r in rows]
num = lambda r, k: float(r[k] or 0)
print("label\tscenario\trep\tt0\tsecs\tforeign_ms\tforeign_per_s\tforeign_max_s\ttop_foreign\tw_delay_ms\tw_gui_delay_ms\tc_delay_ms\tpsi_cpu_ms\tpsi_io_ms\tiowait_ms\tgpu_max\tload1\tfreq_min\ttemp_max")
for label in sys.argv[2:]:
    for d in sorted(glob.glob(f"{BENCH}/runs/{label}/*-[0-9]*")):
        try:
            t0, t1 = int(open(d + "/t0").read()), int(open(d + "/t1").read())
        except (OSError, ValueError):
            continue
        scen, rep = os.path.basename(d).rsplit("-", 1)
        seg = rows[bisect.bisect_left(ts, t0):bisect.bisect_right(ts, t1 + 999)]
        if not seg:
            continue
        top = collections.Counter()
        for r in seg:
            for item in r["top_foreign"].split(","):
                if ":" in item:
                    name, ms = item.rsplit(":", 1)
                    top[name.split("/")[0].split("-")[0] if name.startswith("kworker") else name] += int(ms)
        f = [num(r, "foreign_cpu_d") for r in seg]
        s = lambda k: sum(num(r, k) for r in seg)
        print("\t".join(map(str, [label, scen, rep, t0, len(seg), int(sum(f)), int(sum(f) / len(seg)), int(max(f)),
              ",".join(f"{n}:{v}" for n, v in top.most_common(3)), int(s("w_delay_ms_d")), int(s("w_gui_delay_ms_d")), int(s("c_delay_ms_d")),
              int(s("psi_cpu_d")), int(s("psi_io_some_d")), int(s("cpu_iowait_d")), int(max(num(r, "gpu_busy") for r in seg)),
              seg[0]["load1"], int(min(num(r, "freq_min_mhz") for r in seg)), int(max(num(r, "temp_c") for r in seg))])))
