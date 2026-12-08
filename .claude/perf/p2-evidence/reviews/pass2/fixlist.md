# Fixes from pass 2a, one branch from 32c7d9f (worktree .claude/worktrees/p2-fx2, branch perf/p2-review2)
1. core Main.kt:45: Local's folder lookup on db.readPage (R2 opus + R3 sonnet). Check: core suite; trace every read
   on /api/page (R4).
2. summarize.py: in the GATE_REPS block, fail a gated key when its n < the scenario's rep count (R3, tested on a fake
   bench dir).
3. collect.py: +dirty covers shell/ too. gate.sh: refuse a label whose coreRev differs from rev (when present).
4. gates.json: native paged sweep RSS key; tighter core RSS, transition, cold start, library p99, Updates 2000w keys
   from the worst rep over fin2-gate-on + f2 head + s2fx plus about 5%; strip open median at the 60 target; a
   first-start blank covers key (library-scroll-2000) at the target 0 or the best real number. Judge on a FRESH gate.
5. Thumbnail ImageIO fallback: catch OutOfMemoryError? (decide after reading the code; R3 nit).
After f2 ends: merge into perf/p2-stack2, fresh gate both ways on the new tip, suites on the new commits.
