#!/usr/bin/env bash
# Window and core suites at every commit from e327a78 (exclusive) to <tip>, in one scratch worktree. One TSV row per commit.
S=/tmp/claude-1000/s/796615035158/scratchpad/suites
R=/home/ethos/Projects/miharchy
L=/home/ethos/.cache/miharchy-bench/.lock
tip=$1; T=$S/tree
git -C $R worktree add --detach $T e327a78 > /dev/null 2>&1 || exit 1
printf 'rev\twindow\tcore\n' > $S/suites.tsv
for rev in $(git -C $R rev-list --reverse e327a78..$tip); do
  git -C $T checkout -q --detach $rev || { printf '%s\tcheckout failed\t\n' $rev >> $S/suites.tsv; continue; }
  flock $L env XDG_CACHE_HOME=$S/xdg/cache XDG_STATE_HOME=$S/xdg/state sh -c "cd $T/window && npm test" > $S/w-$rev.log 2>&1; we=$?
  w="$(grep -m1 '^ℹ pass' $S/w-$rev.log | awk '{print $3}')/$(grep -m1 '^ℹ tests' $S/w-$rev.log | awk '{print $3}') exit $we"
  flock $L sh -c "cd $T/core && ./gradlew --no-daemon --console=plain test" > $S/c-$rev.log 2>&1; ce=$?
  counts=$(cat $T/core/*/build/test-results/test/*.xml 2>/dev/null | grep -o 'tests="[0-9]*"\|failures="[0-9]*"\|errors="[0-9]*"' | awk -F'"' '{s[$1]+=$2} END{printf "%d tests, %d failures, %d errors", s["tests="], s["failures="], s["errors="]}')
  printf '%s\t%s\t%s, exit %s\n' $rev "$w" "$counts" $ce >> $S/suites.tsv
done
git -C $R worktree remove --force $T
echo done >> $S/suites.tsv
