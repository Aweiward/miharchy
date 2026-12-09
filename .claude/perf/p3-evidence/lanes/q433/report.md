# #433 lane, condensed by the parent from the lane's hand-back

The lane could not write its file. Its full text is in the session transcript (agent a3eb0292cb5c6d2c2). Its scripts are here: `mine.py`, `mine.tsv`, `mine-byrev.tsv`, `order.py`, `table.md`, `check.py`. Marks: [M] measured, [I] inferred, [G] guess. Nothing below is parent-verified yet.

## What the frame is

- A V4 full GC on the GUI thread (10 to 11 ms of steps) that starts 12 to 14 ms after the key of paced turn 9. The bench's jank value for a turn covers "shown + 3 frames". A hit needs the GC before the 4th frame. [M, lanes e433 and gcp]
- Base-v2 runs 8 GCs per 30 paced turns, all +15 to +51 ms after a key, so none falls inside the bench's frame list. `e327a78` and HEAD run 2. [M, gcp]
- So the hit is a phase effect: any shift of the first GC flips it. Parent note: base-v2's 8 GCs may be dropped frames the jank key does not see. Check with a jank value over the whole gap between turns.

## Mined table (QML view, 2000w, reps with paced index 9 over 16 ms)

| rev | reps | idx 9 hits | note |
|---|---|---|---|
| 61a02ae (base-v2) | 35 | 0 | |
| e327a78 | 55 | 0 | |
| df89454, f1d0e09 (e327a78 + cover cap 80d853c) | 86 | 19 | the only single-commit A/B: 0 of 55 against 16 of 65 |
| a573ddc, 84c48dc | 40 | 0 | |
| e74bdb1 | 5 | 1 | |
| 3e4955e (= cd38e73 + 9068923) | 10 | 0 | no b216db0 |
| ed95009, d514d69, 00dba33 (head of rows + gc()) | 26 plain | 0 | masked |
| d29cf9c (after de8c530 reverts head of rows and gc()) | 42 plain | 23 | first hit tree |
| a0c16f8, d80b447, f284cb2, 8584ed8 | 76 | 43 | |
| 32c7d9f, 1168dcd, 13ac3cf, fc94ee2 | 75 | 46 | |

Suspects: `b216db0` (library.list request leaves first, `Main.qml`, 8 lines) is the one net window difference between clean `3e4955e` and hit `d29cf9c`. `de8c530` unmasks. `80d853c` (cover cap, `Session.js:70`) shifts the onset.

## Why index 9 [I, G]

Page bytes pass through a JS ArrayBuffer: `Session.image` then `ServerImage.write` (`ServerImage.qml:74-80`). GC cadence follows page bytes. The first GC after launch lands at turn 9 to 11; the next about 19 turns later.

## Bisect plan (fixed core, fixed bench, window and shell vary; QML arm, ltr)

```
W=/home/ethos/Projects/miharchy/.claude/worktrees/phase3
P=/home/ethos/Projects/miharchy/.claude/worktrees/p3-base
S=/tmp/p3-q433; Q=/tmp/claude-1000/s/138419797822/scratchpad/lanes/q433
BENCH=$W/.claude/skills/bench-miharchy/scripts/bench.sh
export BENCH_CORE_TREE=$P; unset BENCH_NATIVE
wt()  { git -C $W worktree add --detach --no-checkout $S/wt-$1 $1 && git -C $S/wt-$1 sparse-checkout set --no-cone /window /shell && git -C $S/wt-$1 checkout -q; }
run() { $BENCH run p3-q433-$1-$2 $S/wt-$1 paged 2000w $3 ltr; python3 $Q/check.py p3-q433-$1-$2; }
```

Rules fixed in advance: HIT is one counted rep with `jankPaced[9]` over 16 ms. CLEAN is 0 of 8 (label `-a` 4 reps, then `-b` 4 more). A label with errors is discarded and rerun under a new label.

Steps: 1 head (expect HIT; a miss means the fixed core hides it). 2 `e327a78` (expect CLEAN). 3 `cd38e73` (expect CLEAN). 4 `b216db0` (expect HIT: the answer). If 4 is clean: `d514d69`, `de8c530`, `a7f5b6a`, and `d514d69` with `ed95009` reverted. About 25 minutes on the likely path, 80 at worst.

## Trace plan

Separate labels `p3-q433-trace-<rev>`, 8 reps, never gated. `QT_LOGGING_RULES='qt.qml.gc.statistics=true;qt.qml.gc.stateTransitions=true;qt.qml.gc.forcedRuns=true;qt.qml.gc.allocatorStats=true' QT_MESSAGE_PATTERN='%{time boot} %{category} %{message}'` on the command line (not in `BENCH_ENV`, which word-splits). Turn marks for turns 8 to 11 in a scratch copy of the bench steps. Compare the traced hit rate with the untraced one; if it moved, the trace shifted the phase.

Rule: the trace names the cause if the first GC start moves with page bytes handled, or with the library reply time, between the parent and the culprit. The fix targets that allocation, not a bound.

Two facts a fix must respect: `QV4_GC_TIMELIMIT=1` slows the QML open from 70-73 to 93-110 ms. The turn-29 `FileView` write stall (13.1 to 14.2 ms in 36 of 36 launches) sets a floor on the QML p99.
