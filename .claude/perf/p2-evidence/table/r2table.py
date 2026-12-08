import sys, statistics
sys.path.insert(0, "/home/ethos/Projects/miharchy/.claude/worktrees/phase2/.claude/perf/exp")
from gatestats import values
labels = sys.argv[1:] or ["p2-r2-p1", "p2-r2-q", "p2-r2-t", "p2-r2-tq"]
rows = [("library-scroll-2000","libraryScroll.blankSamples"),("library-scroll-2000","libraryScroll.blankMax"),("library-scroll-2000","libraryScroll.readyAtEnd"),
 ("library-scroll-2000","libraryScroll.interval.p99"),("library-scroll-2000","rss.all.core.max"),("library-scroll-2000","rss.all.rss.max"),
 ("coldstart-2000","coldstart.rows"),("coldstart-2000","coldstart.covers"),
 ("paged-ltr-2000","open.ms"),("paged-ltr-2000","rss.all.core.max"),("paged-ltr-2000","turns.paced.p99"),
 ("updates-226","updates.ms"),("opentrace-webtoon-2000","opentrace.shown"),("strip-2000","open.ms"),("strip-2000","stripScroll.blankSamples")]
print("| scenario.metric | " + " | ".join(labels) + " |"); print("|---|" + "---|"*len(labels))
for s, m in rows:
    cells = []
    for l in labels:
        xs = values(l, s, m)
        cells.append(f"{statistics.median(xs):.0f} (w {max(xs):.0f}) n={len(xs)}" if xs else "n/a")
    print(f"| {s} {m} | " + " | ".join(cells) + " |")
