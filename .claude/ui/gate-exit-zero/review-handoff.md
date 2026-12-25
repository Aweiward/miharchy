# Adversarial review, round 1: the diff

Tree: /home/ethos/.cache/miharchy-bench/trees/ui-work, branch perf/gate-exit-zero.
Diff: `git diff dd37913..HEAD` (9 commits, HEAD af6138e).

Limits, please keep to them:
- Read only. Do not build, run tests, run benchmarks or start the app: timings are being measured on this machine now.
- Do not edit, commit, switch branches, or touch anything outside /home/ethos/.cache/miharchy-bench/trees/ui-work/.claude/ui/gate-exit-zero/review-grok.md. No subagents.

Goal of the branch: native regression gate to exit 0 with no limit loosened; 0 blank frames on a tall-page jump;
an incognito read writes 0 bytes to any disk cache.

Attack these claims:
1. Incognito. No page, page list or image URL byte of an incognito read reaches core's pages/, the host's caches or a temp
   file. Flag path: Reader.js -> chapter.pages/page route -> Browse.kt -> host "memory" -> NetworkHelper.unkept.
   What request path misses it? Is the global counter safe? What else writes to disk during a read?
2. Native soft picture (native/src/pagesurface.cpp): texture lifetime, slot drop, epoch, thread safety, memory bound.
3. LibraryView.qml tab bar modelled on a count; Library.js caches a lowercased title on the manga object. Stale data?
4. Core JVM flags (core/server/build.gradle.kts): G1 in place of Serial.
5. The bench harness changes: can any of them make a failing run pass (.claude/skills/bench-miharchy)?

Write findings to /home/ethos/.cache/miharchy-bench/trees/ui-work/.claude/ui/gate-exit-zero/review-grok.md, each with file:line, the failing scenario, and how sure you are.
When done or stuck: hc send t1 "<one line: count of findings and the file path>"
