#!/usr/bin/env bash
# gate-of.sh --code <tree>     hash of window/ and core/ minus their tests (they change no number), uncommitted changes included
# gate-of.sh --bench <tree>    hash of the bench skill and .claude/perf/gates.json
# gate-of.sh <rev> [repo]      the passing gate-runs.tsv row whose hashes match <rev>'s tree; exit 1 if none
set -euo pipefail
hash() { (cd "$1" && { git ls-files -s -- "${@:2}"; git diff HEAD -- "${@:2}"; git ls-files -o --exclude-standard -- "${@:2}" | xargs -r sha1sum; } | sha1sum | cut -c1-12); }
case $1 in
  --code) hash "$2" window core ':(exclude)window/tests' ':(exclude)core/*/src/test/*' ;;
  --bench) hash "$2" .claude/skills/bench-miharchy .claude/perf/gates.json ;;
  *) repo=${2:-$(git rev-parse --show-toplevel)}; tmp=$(mktemp -d); trap 'git -C "$repo" worktree remove --force "$tmp" >/dev/null 2>&1; rm -rf "$tmp"' EXIT
     git -C "$repo" worktree add --detach "$tmp" "$1" >/dev/null 2>&1
     code=$(hash "$tmp" window core ':(exclude)window/tests' ':(exclude)core/*/src/test/*'); bench=$(hash "$tmp" .claude/skills/bench-miharchy .claude/perf/gates.json)
     awk -F'\t' -v c="$code" -v b="$bench" '$4 == c && $5 == b && $6 == "pass"' "$repo/.claude/perf/gate-runs.tsv" | tail -1 | grep . || { echo "no passing gate for $1 (code $code, bench $bench)" >&2; exit 1; } ;;
esac
