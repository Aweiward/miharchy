# Rebindable keys

`~/.config/miharchy/keys.json` (#449) rebinds the window's keys: one JSON object, action id (a command id from `window/Commands.js`) to one key string or a list of them.

## Sub-features
- The window reads it once, at start (`keysFile` in Main.qml); edits apply at the next start. A missing or blank file changes nothing.
- An unknown action or a bad key logs `miharchy: keys.json: <problem>` and is ignored; the other bindings apply. Bad JSON or a non-object keeps every default. `root.keyProblems` lists the problems, and on the Library the hint bar's first part says "keys.json: <problems> (ignored)".
- The hint bar and the palette show the new keys (`Commands.hintText` swaps the keys; `hintParts` only splits its result).

## How to get to it (user POV)
Write the file, start Miharchy.

## Driving it with drive.sh
A verify run's `HOME` is `$RUN/home`, so the file is `<RUN>/home/.config/miharchy/keys.json`; never touch the real one. Write `{"library.search":"%","nope.nothing":"z"}` there, then:
```js
[
 [5000, function() { log("problems", root.keyProblems); log("hint", hintBar.parts.map(function(p) { return p.text })); key("1"); key("%") }],
 [800, function() { log("searching", libraryView.editing); grab("rebound") }],
 [500, function() { done() }]
]
```
Run on 2026-12-12: `problems ["unknown action nope.nothing"]`, the hint's first part "keys.json: unknown action nope.nothing (ignored)", `searching true`, and `<RUN>/window.log` held the warning. Delete the file after, or later drives keep the binding. `node --test window/tests/keys.test.js` pins the parsing.
