const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = require("./load");
const O = load("Overlays.js");
const C = load("Commands.js");

// keyrepeat.test.js drops a held key in any scope Overlays.armed() names.
test("an armed downloads delete has the keys of a confirm: a held key never answers it, x does and the rest keep them", () => {
  const closed = new Proxy({}, { get: () => false });
  const s = new Proxy({ mangaDetail: { open: true, deleting: [100] } }, { get: (o, k) => (k in o ? o[k] : k === "pane" || k === "trackAsk" ? null : closed), has: () => true });
  const scope = O.ROWS.find((r) => r.open(s)).scope(s);
  assert.ok(O.armed(scope, {}));
  const press = (t) => C.dispatch({ view: scope }, C.keyEvent(t.toUpperCase().charCodeAt(0), t, 0));
  assert.equal(press("x"), "manga.deleteDownload");
  for (const t of ["q", "r", ":", "j", "v"]) assert.equal(press(t), "manga.disarm", t);
  assert.equal(C.dispatch({ view: scope }, C.keyEvent(C.KEY.Escape, "", 0)), "manga.disarm");
});
