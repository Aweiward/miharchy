#!/bin/bash
# The final table, in one session: base-v2, e327a78 and HEAD (native page view, its default, as the launcher starts it),
# plus HEAD's QML page view (MIHARCHY_NATIVE_PAGES=0) and HEAD before Setup builds the module (nomod: the surface's
# import is tried and fails). Extra arms on some rows: cold (each rep a first launch, BENCH_CACHE=empty) on cold start,
# and uhead (HEAD with the Updates head of rows put back, perf/p2-updates-head-on-tip) on the Updates rows. Per row the
# arms run adjacent, in an order rotated per row so drift favors no arm. HEAD's paged rows run 15 reps (worst-of-15).
# Usage: final2.sh <head tree> <tag> [reps]
set -u
W=/home/ethos/Projects/miharchy/.claude/worktrees
head=$1; tag=$2; reps=${3:-5}
B=$head/.claude/skills/bench-miharchy/scripts/bench.sh
tree_of() { case $1 in base*) echo $W/base;; e327*) echo $W/e327;; uhead) echo $W/p2-uhead;; *) echo $head;; esac; }
i=0
while read -r scen size mode; do
  [ -z "$scen" ] && continue
  case $scen in
    coldcache) arms=(base-cold e327-cold head-cold); scen=coldstart ;;
    updates) arms=(base e327 head qml uhead) ;;
    *) arms=(base e327 head qml nomod) ;;
  esac
  n=${#arms[@]}
  for j in $(seq 0 $((n - 1))); do
    arm=${arms[$(((i + j) % n))]}
    # nomod differs from qml only in the failed import: the rows that start a window or open the reader.
    case $arm in
      nomod) case $scen in coldstart|opentrace) [ "$mode" = webtoon ] && continue ;; *) continue ;; esac ;;
    esac
    nat=0; env=; cache=; r=$reps
    case $arm in
      head|uhead) nat=1; [ $scen = paged ] && [ $arm = head ] && r=15 ;;
      head-cold) nat=1; cache=empty ;;
      *-cold) cache=empty ;;
      nomod) env=MIHARCHY_NATIVE_PAGES=1 ;;
    esac
    echo "$(date +%T) $scen $size ${mode:-} $arm"
    BENCH_CACHE=$cache BENCH_NATIVE=$nat BENCH_ENV=$env $B run p2-fin-$tag-$arm $(tree_of $arm) $scen $size $r $mode || echo "FAILED $arm $scen $size ${mode:-}"
  done
  i=$((i + 1))
done <<'LIST'
coldstart 2000w
coldcache 2000w
coldstart 5000w
library-scroll 2000w
library-scroll 5000w
paged 2000w ltr
paged 2000w rtl
paged 2000w vertical
strip 2000w
strip 2000s slices-41500
opentrace 2000w ltr
opentrace 2000w webtoon
transition 2000n
updates 2000w
updates 226w
upnext 2000w
slowsave 2000w
coldstart 2000
library-scroll 2000
paged 2000 ltr
strip 2000
opentrace 2000 webtoon
updates 226
updates 2000
LIST
echo "final done"
