const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = require("./load");
const shared = new Map();
const M = load("Menus.js", shared);
const C = load("Commands.js", shared);
const Chapters = load("Chapters.js");

test("the manga page's menu runs commands of the page, by their keys", () => {
  const rows = M.items("manga", { inLibrary: true, related: true, interval: true }).filter((r) => r.id);
  for (const r of rows) {
    assert.ok(r.enabled && r.label && r.key, r.id);
    assert.ok(C.press(r.id, "manga"), r.id);
  }
  const off = M.items("manga", { inLibrary: false, related: false, interval: true }).filter((r) => r.id && !r.enabled).map((r) => r.id);
  assert.deepEqual(off, ["manga.migrate", "manga.related", "manga.interval"]);
});

test("a check box puts one chapter in or out, and a v range keeps its other rows", () => {
  const shown = [1, 2, 3, 4, 5].map((id) => ({ id }));
  assert.deepEqual(Chapters.toggleShown(shown, 2, 0, null, 5), [1, 2, 3, 5]);
  assert.deepEqual(Chapters.toggleShown(shown, 2, 0, null, 2), [1, 3]);
  assert.deepEqual(Chapters.toggleShown(shown, 4, 0, [1], 1), []);
});
