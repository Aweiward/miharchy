# Review pass 1: lead judgment (reviewers A = sonnet@high, B = opus@xhigh; both Claude, no other provider configured)

A: 16 findings (3 critical), 30+ rows checked. B: 16 findings (3 critical), 35 rows checked (31 ok, 3 wrong: 162, 189,
190; 1 unsupported: 188; lines 2-54 unchecked by B).

## Act on
1. Webtoon blank gate cannot fail [A1, B2; verified]. strip-2000w decodes 2-3 pages; blanks come from the surface's own
   blankInView; RenderSide::beforeRendering marks tiles up even when rhi/cb is null (no upload; latent on a real window).
   The slices/fling scenario promised in rows 101/106 never became a key. Draft says "Met". Fix: mark up only after an
   upload; add a fast strip scenario (lib-2000s slices at fling speed) that crosses many fetches, gated native 0 blanks;
   report "not shown" until then.
2. Worst-of-15 misreported [A2, B1]. By the trail's definition (worst per-run paced p99 over ltr/rtl/vertical x 5),
   HEAD's native gate labels meet 4 ms (20-rep worst 3.96; s2fx 2.2-2.5). Row 190 and the draft say otherwise. Gate worst
   bound 8 should be the target 4. Burst and sweep turns have no key.
3. First-start targets ungated and unmeasured at HEAD [A3, B4]. Chapter open, core RSS, blank covers: add keys after the
   final table gives HEAD numbers (met targets at the target; unmet at the best real number), judged on a FRESH run.
4. Page reads share readers[0] with Up next (155 ms) and Updates [B5; verified in Database.kt:48, Browse.kt:357/376/435,
   Library.kt:102, Updates.kt:109/122]. A page fetch during a ranking waits; slowsave cannot see it; Library.kt:96 comment
   wrong. Fix: a dedicated page reader; measure page fetch p99 during an Up next ranking (slowsave-style phase).
5. FFM turbojpeg decode has no size cap [A16]: allocate(w*h*3) from a remote JPEG header, outside -Xmx. Cap it.
   Also java.lang.foreign is preview in JDK 21 (README floor): check the fallback.
6. Per-commit gate rail not met [A4, B3]: 8 of 84 commits match a passing row; relaxation to merge-point gates never put
   to the owner; HEAD's QML fallback has no passing row; stack gate-runs.tsv lacks p2-gate-1c57b3c / d29cf9c (they are
   in phase2's file). Disclose prominently; offer suites at every commit.
7. GATE_SKIP_RUN stamps one tree's hashes on runs from other revisions (p2-gate-2f10b59 mixes a573ddc and 03de300) [B8,
   measured]; summarize.py checks no rep count and no errors [B9]; shell/ not in the code hash [A14]. Bench fixes.
8. Report and trail corrections: section 1 describes the old guard [A9, B10]; driver-tick numbers, lib-226w, Up next
   counts stale [B10]; draft "Met" for webtoon first page (58-62, not < 60), "Met for rtl only", "52 native keys";
   memory: native paged RSS = QML (371-375 vs 372-374), +25 MB VRAM; the win is strips [A10, B4]; VRAM floor wording
   (empty 90.9 < 100; the scene and one page texture push past) [A10]. Rows to correct: 117/124 overclaim [A8], 162 [B12],
   166 [A10], 188, 189 (cause = migration 0008 on stale fixtures, measured by B) [B7], 190 [A2, B1].

## Consider (owner's attention)
9. Updates head kept on the stack while the library head went to the owner [A5]: same trade shape (first 96 vs 119 ms,
   whole list 167 vs 104). Consistency says revert on top and branch it, as de8c530 did; then Updates 2000w misses 100 ms.
10. Cold start measured only with a warm QML cache; the cache is on tmpfs, so every login's first launch is cold [A6].
    Add a cold-cache arm (BENCH_CACHE=empty) for base / e327 / HEAD.
11. QV4_GC_TIMELIMIT=1 survives a Qt upgrade while the QML view draws [A11, B11]: native.sh could compare the module's
    Qt with pkg-config's (pkgconf is a build dependency).
12. Fixtures predate migration 0008: every HEAD run builds the index at core start [B7]. The guard's legacy control cannot
    fire at HEAD; ctl1 (delay inside the window) still proves the guard. Fixtures are the owner's; do not rebuild them.
13. Chapter open still waits on the writer during a save [B6]: deliberate (row 67, correct resume), disclosed in section
    2; make the headline say pages, not opens.
14. No native run on Hyprland [A12]. Needs the owner's desktop.

## Noted
- Bounds fitted to measured values detect drift, not target misses [A13, B4]: by design where targets are out of reach;
  every such key is labeled in the report. The s2fx gate row was a fresh run, not the runs that set the bounds.
- Up next tie order (row 92) [A15]: the old order was nondeterministic (unstable sort); UpNextTest + golden pin it.
- First-page end point differs by about one frame between paths [B14]; dropped native strip fetches keep running [B16].
- Mixed MB / MiB [B13, A14].
- Step 5 cold-start commits with gains inside noise (b216db0 5-8 ms) [A7]: report says so.

## Dismissed
- none outright; B4's "bounds from the runs they judge" is wrong for the gate row (fresh run) but right for the check I
  ran on int3/on2/on3 (circular, not a gate row): noted above.
