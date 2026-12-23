# Review request: ui/reader-zero-tax

Tree: /home/ethos/.cache/miharchy-bench/trees/ui-work, HEAD 304b612, base 20e2c71. Read only: do not edit, commit, build, or run the bench (timing runs are in progress).
Diff: git diff 20e2c71..HEAD -- window core native .claude/skills/bench-miharchy

Attack these, most severe first. Give file:line and a concrete failing sequence for each.
1. native/src/pagesurface.cpp: Slot::old, retireOld, quadsOf, blankInView. Leaks, a stale picture that never goes, a wrong half, textures dropped while drawn, texturesLost.
2. window/PageLook.qml, look.frag, ServerImage.shaded, ReaderView.qml: a page drawn twice or not at all, delegate reuse, wrong order of levels and look, difference from native.
3. core PageCache.kt and Browse.kt: races, a bad page kept, a fill that hammers a source or never stops, eviction while reading, cancellation, the cache key.
4. The proofs: can steps/redecode.js + redecode-report.py, refetch-report.py, or ui-clickproof.js + clickproof-report.py pass while the thing is broken? Look at the zoomMenu records and the webtoon armed presses.

Write findings to /home/ethos/.cache/miharchy-bench/trees/ui-work/.claude/ui/reader-zero-tax/review-grok.md, then: hc send t1 "review done"
