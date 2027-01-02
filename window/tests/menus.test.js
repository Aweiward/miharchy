const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = require("./load");
const shared = new Map();
const Menus = load("Menus.js", shared);
const C = load("Commands.js", shared);

const cover = (changes) => Object.assign({ config: true, unread: 3, chosen: false, count: 0 }, changes);
const chapter = (changes) => Object.assign({ chapter: true, previous: true, offered: true, inLibrary: true }, changes);
const byId = (list) => Object.fromEntries(list.filter((i) => !i.separator).map((i) => [i.id, i]));

test("every row of both menus is a command of the table, shown with that command's key", () => {
  for (const [kind, table, ctx] of [["cover", Menus.COVER, cover()], ["chapter", Menus.CHAPTER, chapter()]]) {
    const rows = Menus.items(kind, ctx);
    assert.equal(rows.length, table.length);
    rows.filter((r) => !r.separator).forEach((r) => {
      const command = C.commands.find((c) => c.id === r.id);
      assert.ok(command, r.id + " is no command");
      assert.ok(command.keys.length > 0, r.id + " has no key to show");
      assert.equal(r.key, command.keys[0], r.id);
      assert.ok(r.label, r.id + " has no label");
    });
  }
});

test("the shown keys follow keys.json", () => {
  try {
    assert.deepEqual(C.bind(JSON.stringify({ "library.markRead": "T", "manga.bookmark": "B" })), []);
    assert.equal(byId(Menus.items("cover", cover()))["library.markRead"].key, "T");
    assert.equal(byId(Menus.items("chapter", chapter()))["manga.bookmark"].key, "B");
  } finally {
    C.bind("");
  }
  assert.equal(byId(Menus.items("cover", cover()))["library.markRead"].key, "R");
});

test("the cover menu: the keys of the Library, in order, with separators between groups", () => {
  const rows = Menus.items("cover", cover());
  assert.deepEqual(rows.map((r) => (r.separator ? "-" : r.label + " " + r.key)), [
    "Resume Space", "Open full page Enter", "Select v", "-",
    "Mark read R", "Mark unread U", "Download d", "Change categories C", "Migrate M", "-", "Remove from library x",
  ]);
});

test("the chapter menu: the chapter's keys, then the manga's", () => {
  const rows = Menus.items("chapter", chapter());
  assert.deepEqual(rows.map((r) => (r.separator ? "-" : r.label + " " + r.key)), [
    "Read Enter", "-", "Mark read R", "Mark unread u", "Mark previous read P", "Bookmark b", "Download d", "-",
    "Categories c", "Migrate M", "Remove from library a",
  ]);
});

test("a cover row runs as its key would: Resume needs an unread chapter and a server, the rest a server", () => {
  const on = byId(Menus.items("cover", cover()));
  Object.values(on).forEach((r) => assert.equal(r.enabled, true, r.id));
  const read = byId(Menus.items("cover", cover({ unread: 0 })));
  assert.equal(read["library.continue"].enabled, false);
  assert.equal(read["library.markRead"].enabled, true);
  const offline = byId(Menus.items("cover", cover({ config: false })));
  for (const id of ["library.continue", "library.markRead", "library.markUnread", "library.download", "library.setCategories", "library.migrate", "library.remove"]) assert.equal(offline[id].enabled, false, id);
  assert.equal(offline["library.open"].enabled, true);
  assert.equal(offline["library.select"].enabled, true);
});

test("Select reads Deselect on a selected manga", () => {
  assert.equal(byId(Menus.items("cover", cover()))["library.select"].label, "Select");
  assert.equal(byId(Menus.items("cover", cover({ chosen: true, count: 2 })))["library.select"].label, "Deselect");
});

test("a chapter row runs as its key would: no chapter, nothing before it, a local manga or one outside the library", () => {
  const none = byId(Menus.items("chapter", chapter({ chapter: false, previous: false })));
  for (const id of ["manga.read", "manga.markRead", "manga.markUnread", "manga.markPrevious", "manga.bookmark", "manga.download"]) assert.equal(none[id].enabled, false, id);
  assert.equal(none["manga.categories"].enabled, true);
  assert.equal(none["manga.library"].enabled, true);
  assert.equal(byId(Menus.items("chapter", chapter({ previous: false })))["manga.markPrevious"].enabled, false);
  assert.equal(byId(Menus.items("chapter", chapter({ offered: false })))["manga.download"].enabled, false, "a local manga has nothing to download");
  const out = byId(Menus.items("chapter", chapter({ inLibrary: false })));
  assert.equal(out["manga.migrate"].enabled, false);
  assert.equal(out["manga.library"].label, "Add to library");
  assert.equal(byId(Menus.items("chapter", chapter()))["manga.library"].label, "Remove from library");
});

test("a row runs its command; Migrate with nothing selected selects the manga first", () => {
  const row = (id) => ({ id });
  assert.deepEqual(Menus.plan(row("library.markRead"), cover()), ["library.markRead"]);
  assert.deepEqual(Menus.plan(row("library.migrate"), cover({ count: 0 })), ["library.select", "library.migrate"]);
  assert.deepEqual(Menus.plan(row("library.migrate"), cover({ count: 2, chosen: true })), ["library.migrate"]);
  assert.deepEqual(Menus.plan(row("manga.migrate"), chapter()), ["manga.migrate"]);
});

test("a right click outside the selection ends it; inside, or with none, it stays", () => {
  assert.equal(Menus.clears([1, 2], 3), true);
  assert.equal(Menus.clears([1, 2], 2), false);
  assert.equal(Menus.clears([], 3), false);
});

test("the cursor skips separators and disabled rows, and wraps", () => {
  const rows = Menus.items("cover", cover({ unread: 0 }));
  assert.equal(Menus.first(rows), 1, "Resume is disabled, so Open full page comes first");
  assert.equal(Menus.move(rows, 2, 1), 4, "Select, then past the separator to Mark read");
  assert.equal(Menus.move(rows, 4, -1), 2);
  assert.equal(Menus.move(rows, 10, 1), 1, "the last row wraps to the first that runs");
  assert.equal(Menus.move(rows, 1, -1), 10);
  const dead = Menus.items("cover", cover({ config: false, unread: 0 })).map((r) => Object.assign(r, { enabled: false }));
  assert.equal(Menus.first(dead), -1);
  assert.equal(Menus.move(dead, 3, 1), 3);
});

test("the menu opens at the pointer and flips to stay inside the window", () => {
  assert.deepEqual(Menus.place(100, 80, 200, 300, 1000, 800), { x: 100, y: 80 });
  assert.deepEqual(Menus.place(900, 80, 200, 300, 1000, 800), { x: 700, y: 80 });
  assert.deepEqual(Menus.place(100, 700, 200, 300, 1000, 800), { x: 100, y: 400 });
  assert.deepEqual(Menus.place(900, 700, 200, 300, 1000, 800), { x: 700, y: 400 });
  assert.deepEqual(Menus.place(50, 50, 200, 300, 150, 200), { x: 0, y: 0 }, "a window too small for it keeps it at the corner");
});

test("the menu's keys: j k and the arrows move, Enter or Space runs, Esc closes; nothing else leaves it", () => {
  const menu = { view: "menu" };
  const text = (t) => C.keyEvent(t.charCodeAt(0), t, 0);
  assert.equal(C.dispatch(menu, text("j")), "menu.down");
  assert.equal(C.dispatch(menu, C.keyEvent(C.KEY.Up, "", 0)), "menu.up");
  assert.equal(C.dispatch(menu, C.keyEvent(C.KEY.Space, " ", 0)), "menu.run");
  assert.equal(C.dispatch(menu, C.keyEvent(C.KEY.Return, "\r", 0)), "menu.run");
  assert.equal(C.dispatch(menu, C.keyEvent(C.KEY.Escape, "", 0)), "menu.close");
  assert.equal(C.dispatch(menu, text("x")), null, "x does not remove under a menu");
});

test("Shift+F10 and the Menu key open the menu of the Library's manga and of a chapter, and only there", () => {
  const shiftF10 = C.keyEvent(C.KEY.F10, "", 0x02000000);
  const menuKey = C.keyEvent(C.KEY.Menu, "", 0);
  assert.equal(C.dispatch({ view: "library" }, shiftF10), "library.menu");
  assert.equal(C.dispatch({ view: "library" }, menuKey), "library.menu");
  assert.equal(C.dispatch({ view: "manga" }, shiftF10), "manga.menu");
  assert.equal(C.dispatch({ view: "manga" }, menuKey), "manga.menu");
  assert.equal(C.dispatch({ view: "library" }, C.keyEvent(C.KEY.F10, "", 0)), null, "F10 alone is not it");
  assert.equal(C.dispatch({ view: "reader" }, shiftF10), null);
  assert.equal(C.dispatch({ view: "manga-select" }, shiftF10), null, "a selection of chapters has its own keys");
  assert.equal(C.dispatch({ view: "library-options" }, menuKey), null);
});

test("Shift+F10 rebinds from keys.json; a Shift+ key that names no key is refused", () => {
  try {
    assert.deepEqual(C.bind(JSON.stringify({ "library.menu": "Shift+Down", "manga.menu": ["Menu", "Shift+F10"] })), []);
    assert.equal(C.dispatch({ view: "library" }, C.keyEvent(C.KEY.Down, "", 0x02000000)), "library.menu");
    assert.equal(C.dispatch({ view: "library" }, C.keyEvent(C.KEY.Down, "", 0)), "library.down");
    assert.equal(C.dispatch({ view: "library" }, C.keyEvent(C.KEY.Menu, "", 0)), null);
    assert.deepEqual(C.bind(JSON.stringify({ "library.menu": "Shift+x" })), ['library.menu: not a key: "Shift+x"']);
    assert.equal(C.dispatch({ view: "library" }, C.keyEvent(C.KEY.F10, "", 0x02000000)), "library.menu", "a refused binding keeps the default");
  } finally {
    C.bind("");
  }
});

test("update, history, and page menus map every row to Commands.js with valid keys and predicates", () => {
  const updCtx = { config: true, failed: false, chosen: false, downloaded: true };
  const histCtx = { config: true };
  const pageCtx = { ready: true };
  for (const [kind, table, ctx] of [["update", Menus.UPDATE, updCtx], ["history", Menus.HISTORY, histCtx], ["page", Menus.PAGE, pageCtx]]) {
    const rows = Menus.items(kind, ctx);
    assert.equal(rows.length, table.length);
    rows.filter((r) => !r.separator).forEach((r) => {
      const command = C.commands.find((c) => c.id === r.id);
      assert.ok(command, r.id + " is no command");
      assert.ok(command.keys.length > 0, r.id + " has no key to show");
      assert.equal(r.key, command.keys[0], r.id);
      assert.equal(r.enabled, true, r.id);
    });
  }
  const failedUpd = byId(Menus.items("update", { config: true, failed: true, chosen: false, downloaded: false }));
  assert.equal(failedUpd["updates.open"].enabled, true);
  assert.equal(failedUpd["updates.read"].enabled, false);
  assert.equal(failedUpd["updates.deleteDownload"].enabled, false);
  assert.equal(byId(Menus.items("update", { config: true, failed: false, chosen: true, downloaded: false }))["updates.select"].label, "Deselect");
  const shiftF10 = C.keyEvent(C.KEY.F10, "", 0x02000000);
  const ctrlRight = C.keyEvent(C.KEY.Right, "", 0x04000000);
  assert.equal(C.dispatch({ view: "updates" }, shiftF10), "updates.menu");
  assert.equal(C.dispatch({ view: "history" }, shiftF10), "history.menu");
  assert.equal(C.dispatch({ view: "updates" }, ctrlRight), "updates.paneFocus");
  assert.equal(C.dispatch({ view: "history" }, ctrlRight), "history.paneFocus");
  assert.equal(C.dispatch({ view: "updates" }, C.keyEvent(105, "i", 0)), "updates.paneToggle");
  assert.equal(C.dispatch({ view: "updates" }, C.keyEvent(112, "p", 0)), "updates.paneDrawer");
  assert.equal(C.dispatch({ view: "history" }, C.keyEvent(105, "i", 0)), "history.paneToggle");
  assert.equal(C.dispatch({ view: "history" }, C.keyEvent(112, "p", 0)), "history.paneDrawer");
  assert.equal(C.dispatch({ view: "history" }, C.keyEvent(C.KEY.Space, " ", 0)), "history.resume");
  assert.equal(C.dispatch({ view: "updates" }, C.keyEvent(111, "o", 0)), "updates.read");
});

test("a row of Migrate's review with no match offers no copy", () => {
  const ids = (kind) => Menus.items(kind, {}).map((r) => r.id);
  assert.deepEqual(ids("migrateRow"), ["migrate.copy", "migrate.skip", "migrate.inspect"]);
  assert.deepEqual(ids("migrateUnmatched"), ["migrate.skip", "migrate.inspect"]);
});
