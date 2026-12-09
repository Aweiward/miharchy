#!/usr/bin/env python3
"""Machine-noise sidecar for gate runs: noise.py <out.tsv> [period_s].

One row per period (default 1 s) of what else the machine did, to join with each rep's t0..t1 (runs/<label>/<rep>/t0, t1).
It reads /proc and /sys only and never touches the bench. Counters are cumulative unless the name ends in _d (delta per row).
"""
import glob, os, sys, time

OUT, PERIOD = sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
HZ = os.sysconf("SC_CLK_TCK")
COLS = ("ts_ms load1 running blocked cpu_busy_d cpu_iowait_d cpu_max_d ctxt_d psi_cpu_d psi_io_some_d psi_io_full_d psi_mem_d "
        "gpu_busy freq_min_mhz temp_c dirty_kb writeback_kb io_ticks_d bench w_cpu_d w_delay_ms_d w_gui_delay_ms_d c_cpu_d c_delay_ms_d "
        "sway_cpu_d foreign_cpu_d top_foreign self_cpu_d").split()


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ""


def psi(kind, line):
    for row in read(f"/proc/pressure/{kind}").splitlines():
        if row.startswith(line):
            return int(row.rsplit("total=", 1)[1])
    return 0


def cpu_stat():
    busy, iowait, per, ctxt, running, blocked = 0, 0, [], 0, 0, 0
    for row in read("/proc/stat").splitlines():
        p = row.split()
        if p[0].startswith("cpu"):
            v = list(map(int, p[1:9]))
            b = sum(v) - v[3] - v[4]
            if p[0] == "cpu":
                busy, iowait = b, v[4]
            else:
                per.append(b)
        elif p[0] == "ctxt":
            ctxt = int(p[1])
        elif p[0] == "procs_running":
            running = int(p[1])
        elif p[0] == "procs_blocked":
            blocked = int(p[1])
    return busy, iowait, per, ctxt, running, blocked


TEMP = next((p for h in glob.glob("/sys/class/hwmon/hwmon*") if read(h + "/name").strip() == "k10temp" for p in [h + "/temp1_input"]), "")
GPU = next(iter(glob.glob("/sys/class/drm/card?/device/gpu_busy_percent")), "")
FREQS = sorted(glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq"))
kinds = {}  # (pid, starttime, comm: a fork is seen before its exec) -> "W" window, "C" core, "S" bench sway, "B:<args>" bench script, "" foreign


def kind(pid, start, comm):
    k = kinds.get((pid, start, comm))
    if k is None:
        k = ""
        if comm in ("quickshell", "java", "sway", "bash", ".quickshell-wrap"):
            cmd = read(f"/proc/{pid}/cmdline").replace("\0", " ")
            if comm == "bash":
                # An env shebang leaves the script's comm as bash.
                argv = read(f"/proc/{pid}/cmdline").split("\0")
                if len(argv) > 3 and argv[1].endswith("scripts/bench.sh") and argv[2] == "run":
                    k = "B:" + " ".join(a.rsplit("/", 1)[-1] for a in argv[3:] if a)
            elif "miharchy-bench/app/" in cmd:
                k = "W"
            elif comm == "java" and "/.claude/worktrees/" in cmd and "miharchy" in cmd:
                k = "C"
            elif comm == "sway" and "miharchy-bench/sway" in cmd:
                k = "S"
        kinds[(pid, start, comm)] = k
    return k


def delay(pid):
    total = gui = 0
    for t in glob.glob(f"/proc/{pid}/task/*/schedstat"):
        p = read(t).split()
        if len(p) == 3:
            total += int(p[1])
            if t.split("/")[4] == str(pid):
                gui = int(p[1])
    return total, gui


def procs():
    out = {}
    for e in os.scandir("/proc"):
        if not e.name.isdigit():
            continue
        s = read(f"/proc/{e.name}/stat")
        r = s.rfind(")")
        if r < 0:
            continue
        f = s[r + 2:].split()
        out[(int(e.name), f[19])] = (s[s.find("(") + 1:r], int(f[11]) + int(f[12]))
    return out


def main():
    new = not os.path.exists(OUT)
    out = open(OUT, "a", buffering=1)
    if new:
        out.write("\t".join(COLS) + "\n")
    me = os.getpid()
    prev = None
    nxt = time.time()
    while True:
        nxt += PERIOD
        time.sleep(max(0, nxt - time.time()))
        busy, iowait, per, ctxt, running, blocked = cpu_stat()
        ps = procs()
        cur = {"busy": busy, "iowait": iowait, "per": per, "ctxt": ctxt, "ps": ps,
               "psi": (psi("cpu", "some"), psi("io", "some"), psi("io", "full"), psi("memory", "some")),
               "io": sum(int(r.split()[12]) for r in read("/proc/diskstats").splitlines() if r.split()[2].startswith("nvme") and r.split()[2][-2] != "p"),
               "delay": {}}
        bench, cpu = [], {"W": 0, "C": 0, "S": 0, "": 0, "self": 0}
        foreign = []
        for key, (comm, j) in ps.items():
            k = kind(key[0], key[1], comm)
            d = j - prev["ps"][key][1] if prev and key in prev["ps"] else 0
            if k.startswith("B:"):
                bench.append(k[2:])
                continue
            if key[0] == me:
                cpu["self"] += d
                continue
            cpu[k] += d
            if k in ("W", "C"):
                cur["delay"][key] = (k, delay(key[0]))
            elif not k and d:
                foreign.append((d, comm))
        if prev:
            dl = {"W": [0, 0], "C": [0, 0]}
            for key, (k, (tot, gui)) in cur["delay"].items():
                if key in prev["delay"]:
                    dl[k][0] += tot - prev["delay"][key][1][0]
                    dl[k][1] += gui - prev["delay"][key][1][1]
            mem = dict((r.split(":")[0], r.split()[1]) for r in read("/proc/meminfo").splitlines() if r.startswith(("Dirty", "Writeback:")))
            freqs = [int(read(f) or 0) for f in FREQS]
            ms = 1000 // HZ
            top = ",".join(f"{c}:{d * ms}" for d, c in sorted(foreign, reverse=True)[:3])
            row = [int(time.time() * 1000), read("/proc/loadavg").split()[0], running, blocked,
                   (busy - prev["busy"]) * ms, (iowait - prev["iowait"]) * ms, max(a - b for a, b in zip(per, prev["per"])) * ms, ctxt - prev["ctxt"],
                   *[(a - b) // 1000 for a, b in zip(cur["psi"], prev["psi"])],
                   read(GPU).strip() or 0, min(freqs) // 1000 if freqs else 0, int(read(TEMP) or 0) // 1000,
                   mem.get("Dirty", 0), mem.get("Writeback", 0), cur["io"] - prev["io"], "|".join(sorted(set(bench))) or "-",
                   cpu["W"] * ms, max(0, dl["W"][0]) // 1_000_000, max(0, dl["W"][1]) // 1_000_000, cpu["C"] * ms, max(0, dl["C"][0]) // 1_000_000,
                   cpu["S"] * ms, cpu[""] * ms, top or "-", cpu["self"] * ms]
            out.write("\t".join(map(str, row)) + "\n")
        prev = cur
        if len(kinds) > 20000:
            kinds.clear()


main()
