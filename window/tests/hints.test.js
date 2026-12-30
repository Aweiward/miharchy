const test = require("node:test");
const assert = require("node:assert");
const load = require("./load");

const Hints = load("Hints.js");

test("split: the leading keys go on the keycap, a note has none", () => {
  assert.deepStrictEqual(Hints.split("j k move"), { keys: "j k", label: "move" });
  assert.deepStrictEqual(Hints.split("enter open"), { keys: "enter", label: "open" });
  assert.deepStrictEqual(Hints.split("h l tab"), { keys: "h l", label: "tab" });
  assert.deepStrictEqual(Hints.split("hjkl move"), { keys: "hjkl", label: "move" });
  assert.deepStrictEqual(Hints.split(": commands"), { keys: ":", label: "commands" });
  assert.deepStrictEqual(Hints.split("x again to remove 2 manga"), { keys: "x", label: "again to remove 2 manga" });
  assert.deepStrictEqual(Hints.split("3 selected"), { keys: "", label: "3 selected" });
  assert.deepStrictEqual(Hints.split("Removed from the library"), { keys: "", label: "Removed from the library" });
  assert.deepStrictEqual(Hints.split("a || b"), { keys: "", label: "a || b" });
});

test("fold: two lines at most, then More; expanded shows every part and Less", () => {
  const widths = [40, 40, 40, 40, 40, 40, 40];
  const two = Hints.fold(widths.slice(0, 4), 100, 10, 30, false);
  assert.equal(two.lines, 2);
  assert.equal(two.more, null);
  const folded = Hints.fold(widths, 100, 10, 30, false);
  assert.equal(folded.lines, 2);
  assert.deepStrictEqual(folded.places.map((p) => p && p.line), [0, 0, 1, null, null, null, null]);
  assert.deepStrictEqual(folded.more, { x: 50, line: 1 });
  const open = Hints.fold(widths, 100, 10, 30, true);
  assert.ok(open.places.every((p) => p));
  assert.equal(open.lines, 4);
  assert.deepStrictEqual(open.more, { x: 50, line: 3 });
  assert.equal(Hints.fold([], 100, 10, 30, false).lines, 0);
  // Narrower than any part: the chip alone.
  assert.deepStrictEqual(Hints.fold([40, 40, 40], 20, 10, 30, false).places.filter((p) => p).length <= 1, true);
});
