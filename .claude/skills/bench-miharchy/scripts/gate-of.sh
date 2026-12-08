#!/usr/bin/env bash
# gate-of.sh --code <tree>     hash of window/, core/, native/ and shell/ minus tests and demo (they change no number),
#                              uncommitted changes included; with BENCH_NATIVE=1, a hash of its own (native pages on, as
#                              window/native.sh starts them); without, the QML page view (MIHARCHY_NATIVE_PAGES=0)
# gate-of.sh --bench <tree>    hash of the bench skill and .claude/perf/gates.json
# gate-of.sh <rev> [repo]      the passing gate-runs.tsv row whose hashes match <rev>'s tree; exit 1 if none
set -euo pipefail
listing() { (cd "$1" && { git ls-files -s -- "${@:2}"; git diff HEAD -- "${@:2}"; git ls-files -o --exclude-standard -- "${@:2}" | xargs -r sha1sum; }); }
hash() { listing "$@" | sha1sum | cut -c1-12; }
code() {
  { listing "$1" window core native shell ':(exclude)window/tests' ':(exclude)core/*/src/test/*' ':(exclude)native/demo'
    if [ "${BENCH_NATIVE:-}" = 1 ]; then echo "native pages: window/native.sh"; fi; } | sha1sum | cut -c1-12
}
case $1 in
  --code) code "$2" ;;
  --bench) hash "$2" .claude/skills/bench-miharchy .claude/perf/gates.json ;;
  *) repo=${2:-$(git rev-parse --show-toplevel)}; tmp=$(mktemp -d); trap 'git -C "$repo" worktree remove --force "$tmp" >/dev/null 2>&1; rm -rf "$tmp"' EXIT
     git -C "$repo" worktree add --detach "$tmp" "$1" >/dev/null 2>&1
     code=$(code "$tmp"); bench=$(hash "$tmp" .claude/skills/bench-miharchy .claude/perf/gates.json)
     awk -F'\t' -v c="$code" -v b="$bench" '$4 == c && $5 == b && $6 == "pass"' "$repo/.claude/perf/gate-runs.tsv" | tail -1 | grep . || { echo "no passing gate for $1 (code $code, bench $bench)" >&2; exit 1; } ;;
esac
