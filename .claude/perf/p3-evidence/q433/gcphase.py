#!/usr/bin/env python3
"""Where the QML engine's GC runs during the paced turns: gcphase.py <label>...

Needs runs made with QT_LOGGING_RULES=qt.qml.gc.stateTransitions=true and a paged step that logs
"GCTURN start <page>" at the key and "GCTURN end <page>" 3 frames after the page shows. Quickshell drops
timestamps, but the GC and the marks share the GUI thread, so line order is exact. Pages 1 to 30 are the
paced turns. Rep 0 is the warm-up and stays out.

Per label: GC cycles started in the paced phase, per rep; paced turns with GC work between their marks
(a GC slice the bench's frames can see); paced turns over 16 ms in jankPaced, and how many of those had GC work.
"""
import glob, json, os, re, sys

BENCH = os.path.expanduser("~/.cache/miharchy-bench")
MARK = re.compile(r"GCTURN (start|end) (\d+) ")


def rep_stats(log):
    cycles, inside, open_turn, in_paced, seen = 0, set(), None, False, set()
    for line in open(log, errors="replace"):
        m = MARK.search(line)
        if m:
            kind, page = m.group(1), int(m.group(2))
            if page > 30:
                break
            if kind == "start":
                open_turn, in_paced = page, True
            else:
                open_turn = None
                seen.add(page)
            continue
        if "qt.qml.gc" not in line or not in_paced:
            continue
        if "Preparing to execute the MarkStart state" in line:
            cycles += 1
        if open_turn is not None:
            inside.add(open_turn)
    return cycles, inside, len(seen)


def main():
    for label in sys.argv[1:]:
        tot = {"reps": 0, "cycles": 0, "turns": 0, "inside": 0, "janky": 0, "janky_gc": 0, "idx9": 0}
        for log in sorted(glob.glob(f"{BENCH}/runs/{label}/paged-*-2000w-*/window.log")):
            rep = log.split("-")[-1].split("/")[0]
            if rep == "0":
                continue
            res = glob.glob(f"{BENCH}/results/{label}/paged-*-2000w/{rep}.json")
            if not res:
                continue
            jank = json.load(open(res[0]))["bench"]["turns"]["raw"]["jankPaced"]
            cycles, inside, turns = rep_stats(log)
            janky = [i + 1 for i, x in enumerate(jank) if x > 16]
            tot["reps"] += 1
            tot["cycles"] += cycles
            tot["turns"] += turns
            tot["inside"] += len(inside)
            tot["janky"] += len(janky)
            tot["janky_gc"] += sum(p in inside for p in janky)
            tot["idx9"] += 10 in janky
            print(f"{label} rep {rep}: GC cycles {cycles}, turns with GC work {sorted(inside)}, turns over 16 ms {janky}")
        if tot["reps"]:
            n = tot["reps"]
            print(f"== {label}: {n} reps; GC cycles per 30 paced turns {tot['cycles'] / n:.1f}; turns with GC work per rep "
                  f"{tot['inside'] / n:.2f}; turns over 16 ms per rep {tot['janky'] / n:.2f}, {tot['janky_gc']} of {tot['janky']} with GC work; "
                  f"reps with the turn-9 frame {tot['idx9']} of {n}\n")


if __name__ == "__main__":
    main()
