const test = require("node:test");
const assert = require("node:assert");
const load = require("./load");

const Commands = load("Commands.js");
const ids = [...new Set(Commands.commands.map((c) => c.id))];
const scopes = [...new Set(Commands.commands.flatMap((c) => [].concat(c.view || []))), "library", "updates", "history", "reader", "no-such-scope"];
const dispatched = (ev, scope) => Commands.dispatch({ view: scope }, Commands.keyEvent(ev.key, ev.text, ev.modifiers));

function everyPairReturnsItsOwnIdOrNothing() {
  let keyed = 0;
  for (const scope of scopes) {
    for (const id of ids) {
      const ev = Commands.press(id, scope);
      if (!ev) continue;
      keyed++;
      assert.equal(dispatched(ev, scope), id, id + " in " + scope);
    }
  }
  return keyed;
}

test("press: for every command and scope, nothing or a key that dispatch turns back into the id", () => {
  assert.ok(everyPairReturnsItsOwnIdOrNothing() > 300);
});

test("press: a command another row shadows in a scope has no key there", () => {
  assert.equal(Commands.press("library.reload", "history"), null);
  assert.equal(dispatched(Commands.press("history.reload", "history"), "history"), "history.reload");
  assert.equal(Commands.press("view.setup", "library"), null);
});

test("press: a rebound key in keys.json is the key pressed", () => {
  try {
    assert.deepStrictEqual(Commands.bind('{"library.search": "s", "sync.now": "S"}'), []);
    assert.equal(Commands.press("library.search", "library").text, "s");
    everyPairReturnsItsOwnIdOrNothing();
    Commands.bind('{"library.search": "Ctrl+Right", "library.paneFocus": "Shift+F10", "library.menu": "PageDown"}');
    everyPairReturnsItsOwnIdOrNothing();
  } finally {
    Commands.bind("");
  }
});
