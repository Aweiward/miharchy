#!/usr/bin/env bash
# Resume the suites: every commit after <done> up to <tip>, in the existing scratch tree. Appends to suites.tsv.
S=/tmp/claude-1000/s/796615035158/scratchpad/suites
R=/home/ethos/Projects/miharchy
L=/home/ethos/.cache/miharchy-bench/.lock
done=$1; tip=$2; T=$S/tree
sed -i '/^done$/d' $S/suites.tsv
for rev in $(git -C $R rev-list --reverse $done..$tip); do
  # A commit off the first-parent line can sort before <done> in pass 1 and still be in this range: test it once.
  grep -q "^$rev" $S/suites.tsv && continue
  git -C $T checkout -q --detach $rev || { printf '%s\tcheckout failed\t\n' $rev >> $S/suites.tsv; continue; }
  flock $L env XDG_CACHE_HOME=$S/xdg/cache XDG_STATE_HOME=$S/xdg/state sh -c "cd $T/window && npm test" > $S/w-$rev.log 2>&1; we=$?
  w="$(grep -m1 '^ℹ pass' $S/w-$rev.log | awk '{print $3}')/$(grep -m1 '^ℹ tests' $S/w-$rev.log | awk '{print $3}') exit $we"
  flock $L sh -c "cd $T/core && ./gradlew --no-daemon --console=plain test" > $S/c-$rev.log 2>&1; ce=$?
  counts=$(cat $T/core/*/build/test-results/test/*.xml 2>/dev/null | grep -o 'tests="[0-9]*"\|failures="[0-9]*"\|errors="[0-9]*"' | awk -F'"' '{s[$1]+=$2} END{printf "%d tests, %d failures, %d errors", s["tests="], s["failures="], s["errors="]}')
  printf '%s\t%s\t%s, exit %s\n' $rev "$w" "$counts" $ce >> $S/suites.tsv
done
echo done >> $S/suites.tsv
