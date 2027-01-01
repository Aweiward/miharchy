const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const load = require("./load");

const shared = new Map();
const Commands = load("Commands.js", shared);
const Library = load("Library.js", shared);
const Overlays = load("Overlays.js", shared);

// Main.qml needs Quickshell, so its one key path runs here from its source.
const main = fs.readFileSync(path.join(__dirname, "../Main.qml"), "utf8");
const source = main.match(/^  function handleKey\(event\) \{\n[\s\S]*?^  \}$/m)[0];
const build = new Function("Commands", "Overlays", "s", "with (s) { return " + source + " }");

const X = { key: 0x58, text: "x", modifiers: 0 };
const BIG_X = { key: 0x58, text: "X", modifiers: 0 };
const D = { key: 0x44, text: "d", modifiers: 0 };
const J = { key: 0x4a, text: "j", modifiers: 0 };
const ENTER = { key: 0x01000004, text: "\r", modifiers: 0 };
const ESC = { key: 0x01000000, text: "\u001b", modifiers: 0 };

// The window with the views' armed flags, recording what runs. state.scope
// names a scope; without it the Library's own state decides.
function window(state) {
  const s = Object.assign({
    library: Library.initial(), scope: "", ran: [], paletteOpen: false,
    setupView: { confirming: false },
    updatesView: { armed: false }, historyView: { armed: "" }, downloadsView: { armed: false },
    categoriesView: { armed: -1 }, extensionsView: { armed: "" }, settingsView: { armedAction: -1 }
  }, state);
  s.libraryView = {
    get armed() { return s.library.armed },
    keyed: (id) => { s.library = Library.reduce(s.library, { type: "key", id: id }) }
  };
  Object.defineProperty(s, "overlay", { get: () => ({ scope: s.scope || Library.scope(s.library), editing: "" }) });
  s.run = (id) => {
    s.ran.push(id);
    if (id === "library.remove") {
      if (Library.acts(s.library, "remove")) s.ran.push("removed");
      s.library = Library.reduce(s.library, { type: "arm", kind: "remove", ready: true });
    }
    if (id === "library.removeWithDownloads") s.ran.push("removed");
    if (id === "library.disarm") s.library = Library.reduce(s.library, { type: "key", id: id });
  };
  const handleKey = build(Commands, Overlays, s);
  s.press = (k) => handleKey(Object.assign({ isAutoRepeat: false }, k));
  s.hold = (k) => { s.press(k); for (let i = 0; i < 20; i++) handleKey(Object.assign({ isAutoRepeat: true }, k)) };
  return s;
}

test("a held x arms the library remove and never confirms it; a second press does", () => {
  const w = window();
  w.hold(X);
  assert.deepStrictEqual(w.ran, ["library.remove"]);
  assert.equal(w.library.armed, "remove");
  w.press(X);
  assert.deepStrictEqual(w.ran, ["library.remove", "library.remove", "removed"]);
});

test("a held d does not confirm an armed remove, and Esc still cancels", () => {
  const w = window();
  w.press(X);
  for (let i = 0; i < 3; i++) w.press(Object.assign({}, D, { isAutoRepeat: true }));
  assert.ok(!w.ran.includes("removed"));
  w.press(ESC);
  assert.equal(w.library.armed, "");
});

// [what, the state once armed, the key that confirms]
const ARMED = [
  ["the library's delete downloads", { scope: "library", library: Object.assign(Library.initial(), { armed: "delete" }) }, BIG_X],
  ["updates", { scope: "updates", updatesView: { armed: true } }, X],
  ["a history entry", { scope: "history", historyView: { armed: "7" } }, X],
  ["clear history", { scope: "history", historyView: { armed: "clear" } }, BIG_X],
  ["clear downloads", { scope: "downloads", downloadsView: { armed: true } }, BIG_X],
  ["a category", { scope: "categories", categoriesView: { armed: 3 } }, X],
  ["an extension row", { scope: "extensions", extensionsView: { armed: "row" } }, X],
  ["extension details", { scope: "extension", extensionsView: { armed: "pkg" } }, X],
  ["a settings data action", { scope: "settings", settingsView: { armedAction: 0 } }, ENTER],
  ["the manga remove, a", { scope: "manga-remove" }, { key: 0x41, text: "a", modifiers: 0 }],
  ["the manga remove, d", { scope: "manga-remove" }, D],
  ["the restore confirm", { scope: "restore-confirm" }, ENTER],
  ["the migrate confirm", { scope: "migrate-confirm" }, ENTER],
  ["the library check merge", { scope: "check-merge" }, ENTER]
];

for (const [what, state, key] of ARMED) {
  test("an auto-repeat does not confirm " + what, () => {
    const w = window(state);
    assert.equal(w.press(Object.assign({}, key, { isAutoRepeat: true })), true);
    assert.deepStrictEqual(w.ran, []);
  });
}

test("a held key still repeats where nothing is armed", () => {
  const w = window({ scope: "history" });
  w.hold(J);
  assert.equal(w.ran.length, 21);
});
