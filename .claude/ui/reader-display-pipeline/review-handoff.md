# Adversarial review: reader display pipeline

Read-only. Do not edit code, commit, switch branches, or start servers, sway or benchmarks (they would disturb timing runs).
Worktree: /home/ethos/.cache/miharchy-bench/trees/ui-work  Branch: ui/reader-display-pipeline  Review: git diff 24a453e..b50806b -- window native .claude/skills

## What it claims
1. Mihon v0.21.3 color filters draw the same on QML (look.frag as a layer) and native (the same file as a page material).
2. 0 ms added turn p99. A77 Default reading mode, A43-A46 wide pages, A48 page counter.
3. The clickproof logs every click raw, covers 15 controls x 6 layouts x 4 inversions, armed and unarmed.
4. Fixed on the way: Images.js destroyed holder left a page blank for good; vertical drag now shows the next page.

## Raw evidence
- Clickproof, clean run (860 of 860), one JSON line per click:
  ~/.cache/miharchy-bench/runs/s2-clickproof-{qml,ng}/ui-clickproof-2000h-0/clicks.jsonl
- Clickproof with a deliberate break (controls take clicks while unarmed; 400 and 397 failures):
  ~/.cache/miharchy-bench/runs/brk-clickproof-{qml,ng}/ui-clickproof-2000h-0/clicks.jsonl
- Screenshots, synthetic page with known colors, 1440/1100/820/560 px:
  ~/.cache/miharchy-bench/look-bench/results/{v3,v5}-{qml,ng}-<width>/ui-look-shots-40/*.png
  Pixel check against an oracle: /tmp/claude-1000/s/092156383223/scratchpad/vis/check.py <qml dir> <native dir>
- Design and Mihon facts: .claude/ui/reader-display-pipeline/design.md

## Attack these
- Is any record in clicks.jsonl "ok" for a reason other than the behavior it claims to prove?
- Does check.py's oracle match Mihon's real draw order, or only our code?
- Native: texture or material lifetime in looknode.h, stale decodes (pagesurface.cpp stale()), races on wide or turn.
- Empty "miharchy.readingMode" (Default) read by anything that treats it as a mode.
- Anything on default settings that differs from 24a453e.

Write findings, most severe first, each with file:line and a way to reproduce, to
/tmp/claude-1000/s/092156383223/scratchpad/grok-review.md
Then: hc send t1 "review done: <count> findings"
