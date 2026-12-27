// keys.json rebinding (#449): Commands.bind, and what dispatch, the palette
// and the hint bar make of it. Each test loads a fresh Commands.js.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = () => require("./load")("Commands.js");

const text = (C, t) => C.keyEvent(t.charCodeAt(0), t, 0);
const at = (view) => ({ palette: false, view });
const keysOf = (C, id) => C.commands.find((c) => c.id === id).keys;

test("with no keys.json every default key stays", () => {
  const C = load();
  const before = C.commands.map((c) => c.keys.join(" "));
  assert.deepEqual(C.bind(""), []);
  assert.deepEqual(C.commands.map((c) => c.keys.join(" ")), before);
  assert.equal(C.dispatch(at("library"), text(C, "/")), "library.search");
  assert.equal(C.hintText("/ search   q quit", "library"), "/ search   q quit");
});

test("a rebound key runs the action and the old key no longer does", () => {
  const C = load();
  assert.deepEqual(C.bind('{ "library.search": "S" }'), []);
  assert.equal(C.dispatch(at("library"), text(C, "S")), "library.search");
  assert.equal(C.dispatch(at("library"), text(C, "/")), null);
  assert.equal(C.dispatch(at("history"), text(C, "/")), "history.search", "other views keep their own /");
  assert.equal(C.dispatch(at("library"), C.keyEvent(C.KEY.Escape, "", 0)), "library.clearSearch");
});

test("a named key and a list of keys bind", () => {
  const C = load();
  assert.deepEqual(C.bind('{ "reader.next": ["Space", "Backspace"] }'), []);
  assert.equal(C.dispatch(at("reader"), C.keyEvent(C.KEY.Backspace, "", 0)), "reader.next");
});

test("a palette-only action gets a key everywhere", () => {
  const C = load();
  assert.deepEqual(C.bind('{ "backup.create": "@" }'), []);
  assert.equal(C.dispatch(at("updates"), text(C, "@")), "backup.create");
  assert.ok(C.paletteRows("create a backup")[0].keys.includes("@"), "the palette shows the new key");
});

test("a keyed action's key goes on its keyed rows, not its palette row", () => {
  const C = load();
  assert.deepEqual(C.bind('{ "readingCard.open": "w" }'), []);
  assert.equal(C.dispatch(at("history"), text(C, "w")), "readingCard.open");
  assert.equal(C.dispatch(at("library"), text(C, "w")), null);
});

test("unknown actions, bad keys, empty lists and broken files are reported and ignored", () => {
  const C = load();
  const problems = C.bind('{ "nope.nothing": "z", "library.search": "ab", "palette.open": [], "library.reload": 5, "history.search": "S" }');
  assert.equal(problems.length, 4);
  assert.match(problems[0], /unknown action nope\.nothing/);
  assert.match(problems[1], /library\.search: not a key/);
  assert.match(problems[2], /palette\.open: no key/);
  assert.match(problems[3], /library\.reload: not a key/);
  assert.deepEqual(keysOf(C, "palette.open"), [":"], "the palette keeps its key");
  assert.deepEqual(keysOf(C, "library.search"), ["/"]);
  assert.equal(C.dispatch(at("history"), text(C, "S")), "history.search", "the good binding still applies");
  assert.match(C.bind("{ not json")[0], /not JSON/);
  assert.match(C.bind("[1]")[0], /not an object/);
  assert.deepEqual(keysOf(C, "history.search"), ["/"], "a broken file leaves the defaults");
});

test("a key another action holds in a shared view is a conflict, reported and ignored", () => {
  const C = load();
  const problems = C.bind('{ "library.search": "x", "view.library": "q", "manga.notes": "z" }');
  assert.equal(problems.length, 2);
  assert.equal(problems[0], "library.search: x is taken by library.remove");
  assert.match(problems[1], /^view\.library: q is taken by /, "a view key is global, so any view's q counts");
  assert.equal(C.dispatch(at("library"), text(C, "x")), "library.remove");
  assert.equal(C.dispatch(at("library"), text(C, "q")), "window.quit");
  assert.equal(C.dispatch(at("manga"), text(C, "z")), "manga.notes", "z is free on a manga");
});

test("a row's own default keys never conflict, and of two claims on one key one is refused", () => {
  const C = load();
  assert.deepEqual(C.bind('{ "window.quit": ["Esc", "Z"] }'), [], "Esc stays quit's, as in the table");
  assert.equal(C.dispatch(at("reader"), C.keyEvent(C.KEY.Escape, "", 0)), "reader.close", "the reader still takes Esc first");
  assert.equal(C.dispatch(at("library"), text(C, "Z")), "window.quit");
  assert.deepEqual(C.bind('{ "library.search": "%", "library.options": "%" }'), ["library.search: % is taken by library.options"]);
  assert.deepEqual(keysOf(C, "library.search"), ["/"], "the refused one keeps its default");
  assert.deepEqual(keysOf(C, "library.options"), ["%"]);
});

test("two actions can swap keys, in either file order", () => {
  for (const file of ['{ "library.up": "j", "library.down": "k" }', '{ "library.down": "k", "library.up": "j" }']) {
    const C = load();
    assert.deepEqual(C.bind(file), [], file);
    assert.equal(C.dispatch(at("library"), text(C, "j")), "library.up");
    assert.equal(C.dispatch(at("library"), text(C, "k")), "library.down");
  }
});

test("binding again starts from the defaults, so a removed entry resets", () => {
  const C = load();
  C.bind('{ "library.search": "%", "library.options": "&" }');
  C.bind('{ "library.options": "&" }');
  assert.deepEqual(keysOf(C, "library.search"), ["/"], "an entry taken out resets that action");
  assert.deepEqual(keysOf(C, "library.options"), ["&"]);
  C.bind("");
  assert.deepEqual(keysOf(C, "library.options"), ["F"], "no file resets every action");
});

test("typing in a field and the palette never run rebound keys", () => {
  const C = load();
  C.bind('{ "library.search": "%" }');
  assert.equal(C.dispatch({ palette: false, view: "library", editing: "library" }, text(C, "%")), null);
  assert.equal(C.dispatch({ palette: true, view: "library" }, text(C, "%")), null);
  assert.equal(C.dispatch({ palette: false, view: "library", editing: "library" }, C.keyEvent(C.KEY.Escape, "", 0)), "library.cancel");
});

test("the hint bar shows the rebound key, and a click on it runs the action", () => {
  const C = load();
  C.bind('{ "library.search": "%", "library.down": "n", "palette.open": ";", "library.open": "o", "window.quit": "Z" }');
  const hint = C.hintText("j k move   enter open   / search   : commands   q quit", "library");
  assert.equal(hint, "n k move   o open   % search   ; commands   Z quit");
  const part = C.hintParts(hint).find((p) => p.text === "% search");
  assert.equal(C.dispatch(at("library"), C.keyEvent(part.key.key, part.key.text, 0)), "library.search");
  assert.equal(C.hintText("enter save   esc cancel", ""), "enter save   esc cancel", "an edit hint keeps its keys");
  assert.equal(C.hintText("/ search", "history"), "/ search", "history's / was not rebound");
});
