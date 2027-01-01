const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = require("./load");

const shared = new Map();
const Hud = load("ReaderHud.js", shared);
const C = load("Commands.js", shared);
const Menus = load("Menus.js", shared);
const Overlays = load("Overlays.js", shared);

const text = (t) => C.keyEvent(t.charCodeAt(0), t, 0);

test("edgeHit detects top and bottom edge bands and ignores center", () => {
  assert.equal(Hud.edgeHit(0, 900), "top");
  assert.equal(Hud.edgeHit(48, 900), "top");
  assert.equal(Hud.edgeHit(49, 900), null);
  assert.equal(Hud.edgeHit(450, 900), null);
  assert.equal(Hud.edgeHit(851, 900), null);
  assert.equal(Hud.edgeHit(852, 900), "bottom");
  assert.equal(Hud.edgeHit(900, 900), "bottom");
  assert.equal(Hud.edgeHit(10, 0), null);
  assert.equal(Hud.edgeHit(-1, 900), null);
  assert.equal(Hud.edgeHit(901, 900), null);
  // On a very short viewport, band caps at height / 4 so middle stays clear
  assert.equal(Hud.edgeHit(50, 120, 48), null);
  assert.equal(Hud.edgeHit(20, 120, 48), "top");
});

test("edges mode waits for edge dwell before showing HUD, never shows on center movement, and tap cancels dwell", () => {
  let s = Hud.initial({ mode: "edges" });
  assert.equal(s.shown, false);
  s = Hud.reduce(s, { type: "pointer", x: 720, y: 450, height: 900, movedPx: 40 });
  assert.equal(s.shown, false, "center pointer movement does not reveal HUD in edges mode");
  assert.equal(s.dwellPending, false);
  // Entering top edge starts dwell without showing immediately so quick edge taps never meet a bar
  s = Hud.reduce(s, { type: "pointer", x: 230, y: 12, height: 900, movedPx: 4 });
  assert.equal(s.shown, false, "entering top edge does not show immediately");
  assert.equal(s.dwellPending, true, "dwell is pending while pointer pauses in top band");
  // A page tap cancels pending dwell
  s = Hud.reduce(s, { type: "tap" });
  assert.equal(s.dwellPending, false, "tap cancels pending edge dwell");
  assert.equal(s.shown, false);
  // Pausing in top band until dwell fires reveals HUD unarmed at showPos
  s = Hud.reduce(s, { type: "pointer", x: 230, y: 12, height: 900, movedPx: 4 });
  s = Hud.reduce(s, { type: "dwell" });
  assert.equal(s.shown, true, "top edge dwell reveals HUD");
  assert.equal(s.armed, false, "dwell-revealed HUD starts unarmed so a parked cursor click turns the page");
  assert.equal(Hud.controlReady(s, 230, 12), false, "clicking at the parked dwell spot passes through to tap zone");
  // Moving pointer >= ARM_PX arms controls for first-try clicks
  assert.equal(Hud.controlReady(s, 1210, 12), true, "clicking a control away from parked dwell spot works on first try");
  s = Hud.reduce(s, { type: "pointer", x: 240, y: 12, height: 900, movedPx: 10 });
  assert.equal(s.armed, true, "moving pointer after dwell arms controls");
  assert.equal(Hud.controlReady(s, 240, 12), true);
  // Idle hides HUD when unpinned
  s = Hud.reduce(s, { type: "idle", pinned: false });
  assert.equal(s.shown, false, "idle hides HUD when unpinned");
  // Bottom edge dwell reveals HUD; moving out of edge before dwell cancels it
  s = Hud.reduce(s, { type: "pointer", x: 720, y: 890, height: 900, movedPx: 2 });
  assert.equal(s.dwellPending, true);
  s = Hud.reduce(s, { type: "pointer", x: 720, y: 450, height: 900, movedPx: 440 });
  assert.equal(s.dwellPending, false, "leaving edge band cancels pending dwell");
  s = Hud.reduce(s, { type: "dwell" });
  assert.equal(s.shown, false);
  s = Hud.reduce(s, { type: "pointer", x: 720, y: 890, height: 900, movedPx: 2 });
  s = Hud.reduce(s, { type: "dwell" });
  assert.equal(s.shown, true, "bottom edge dwell reveals HUD");
  // Explicit tap dismisses shown HUD even if pointer rested in the band
  s = Hud.reduce(s, { type: "tap" });
  assert.equal(s.shown, false, "page tap dismisses shown HUD");
});

test("cancelDwell clears pending edge dwell without hiding an already-shown HUD, and edge glides re-anchor only past ARM_PX", () => {
  let s = Hud.initial({ mode: "edges" });
  s = Hud.reduce(s, { type: "pointer", x: 100, y: 12, height: 900, movedPx: 2 });
  const anchor = s.pendingPos;
  assert.equal(s.dwellPending, true);
  // Small high-Hz steps (< ARM_PX from anchor) keep the same state reference (no QML churn)
  const s1 = Hud.reduce(s, { type: "pointer", x: 102, y: 12, height: 900, movedPx: 2 });
  assert.equal(s1, s);
  // Cumulative glide >= ARM_PX updates pendingPos so the dwell timer restarts
  const s2 = Hud.reduce(s1, { type: "pointer", x: 105, y: 12, height: 900, movedPx: 3 });
  assert.notEqual(s2.pendingPos, anchor);
  assert.deepEqual(s2.pendingPos, { x: 105, y: 12 });
  // cancelDwell (pointer exit / drag press / go-to) clears pending dwell
  const s3 = Hud.reduce(s2, { type: "cancelDwell" });
  assert.equal(s3.dwellPending, false);
  // cancelDwell does NOT hide an already-shown HUD
  const shown = Hud.reduce(Hud.initial(), { type: "show" });
  assert.equal(Hud.reduce(shown, { type: "cancelDwell" }).shown, true);
  // Changing mode clears pending dwell
  const m = Hud.reduce(s2, { type: "mode", mode: "anywhere" });
  assert.equal(m.dwellPending, false);
  // Switching rule to passthrough/dwell while HUD is already shown & unarmed arms controls
  const shownUnarmed = Hud.reduce(s2, { type: "dwell" });
  assert.equal(shownUnarmed.armed, false);
  assert.equal(Hud.reduce(shownUnarmed, { type: "rule", rule: "passthrough" }).armed, true);
  assert.equal(Hud.reduce(shownUnarmed, { type: "rule", rule: "dwell" }).armed, true);
});

test("explicit reveal (show or toggle) arms HUD controls immediately", () => {
  let s = Hud.reduce(Hud.initial(), { type: "show" });
  assert.equal(s.shown, true);
  assert.equal(s.armed, true);
  assert.equal(Hud.controlReady(s, 10, 10), true);
  s = Hud.reduce(Hud.initial(), { type: "toggle" });
  assert.equal(s.shown, true);
  assert.equal(s.armed, true);
  assert.equal(Hud.controlReady(s, 10, 10), true);
});

test("anywhere mode shows HUD on pointer movement past threshold", () => {
  let s = Hud.initial({ mode: "anywhere" });
  s = Hud.reduce(s, { type: "pointer", y: 450, height: 900, movedPx: 3 });
  assert.equal(s.shown, false, "tiny jitter under threshold stays hidden");
  s = Hud.reduce(s, { type: "pointer", y: 450, height: 900, movedPx: 12 });
  assert.equal(s.shown, true, "pointer move in center reveals HUD in anywhere mode");
});

test("idle never hides HUD while pinned, and open/close reset to hidden", () => {
  let s = Hud.reduce(Hud.initial(), { type: "show" });
  assert.equal(s.shown, true);
  assert.equal(Hud.isPinned({ barHovered: true }), true);
  assert.equal(Hud.isPinned({ scrubbing: true }), true);
  assert.equal(Hud.isPinned({ panelOpen: true }), true);
  assert.equal(Hud.isPinned({ chaptersOpen: true }), true);
  assert.equal(Hud.isPinned({ editing: true }), true);
  assert.equal(Hud.isPinned({ menuOpen: true }), true);
  assert.equal(Hud.isPinned({}), false);

  s = Hud.reduce(s, { type: "idle", pinned: true });
  assert.equal(s.shown, true, "pinned HUD stays open on idle");
  s = Hud.reduce(s, { type: "idle", pinned: false });
  assert.equal(s.shown, false);

  s = Hud.reduce(s, { type: "toggle" });
  assert.equal(s.shown, true);
  s = Hud.reduce(s, { type: "toggle" });
  assert.equal(s.shown, false);

  s = Hud.reduce(Hud.reduce(s, { type: "show" }), { type: "open" });
  assert.equal(s.shown, false, "opening a chapter starts with HUD hidden");
});

test("scrubberPage and scrubberRatio map accurately and clamp bounds", () => {
  assert.equal(Hud.scrubberPage(-20, 400, 20), 0);
  assert.equal(Hud.scrubberPage(0, 400, 20), 0);
  assert.equal(Hud.scrubberPage(200, 400, 20), 10);
  assert.equal(Hud.scrubberPage(400, 400, 20), 19);
  assert.equal(Hud.scrubberPage(500, 400, 20), 19);
  assert.equal(Hud.scrubberPage(200, 400, 1), 0);
  assert.equal(Hud.scrubberPage(200, 0, 20), 0);

  assert.equal(Hud.scrubberRatio(0, 20), 0);
  assert.equal(Hud.scrubberRatio(19, 20), 1);
  assert.equal(Hud.scrubberRatio(0, 1), 0);
  assert.ok(Math.abs(Hud.scrubberRatio(10, 21) - 0.5) < 1e-9);
});

test("showsOnCommand covers feedback actions and stays silent for page turns", () => {
  for (const id of ["reader.bookmark", "reader.mode", "reader.fit", "reader.zoomIn", "reader.zoomOut", "reader.zoomReset", "reader.savePage", "reader.copyPage", "reader.setAsCover", "reader.original"]) {
    assert.equal(Hud.showsOnCommand(id), true, id);
  }
  for (const id of ["reader.left", "reader.right", "reader.next", "reader.down", "reader.up", "reader.pageDown", "reader.pageUp", "reader.halfDown", "reader.halfUp"]) {
    assert.equal(Hud.showsOnCommand(id), false, id + " must not show HUD while reading");
  }
});

test("chapterEntries lists chapters newest first with readerIndex and current flag", () => {
  const chapters = [
    { id: 10, name: "Ch. 1", number: 1, read: true, bookmarked: false, downloaded: true },
    { id: 20, name: "Ch. 2", number: 2, read: false, bookmarked: true, downloaded: false },
    { id: 30, name: "Ch. 3", number: 3, read: false, bookmarked: false, downloaded: false },
  ];
  const entries = Hud.chapterEntries(chapters, 1);
  assert.deepEqual(entries.map((e) => e.id), [30, 20, 10]);
  assert.deepEqual(entries.map((e) => e.readerIndex), [2, 1, 0]);
  assert.equal(Hud.currentEntryIndex(entries), 1);
  assert.equal(entries[1].current, true);
  assert.equal(entries[1].bookmarked, true);
});

test("new reader HUD and chapter-list key bindings dispatch cleanly without disturbing existing bindings", () => {
  assert.equal(C.dispatch({ view: "reader" }, text("t")), "reader.chapters");
  assert.equal(C.dispatch({ view: "reader" }, text("i")), "reader.hud");
  assert.equal(C.dispatch({ view: "reader" }, text("e")), "reader.setAsCover");
  // Existing reader bindings untouched
  assert.equal(C.dispatch({ view: "reader" }, text("s")), "reader.settings");
  assert.equal(C.dispatch({ view: "reader" }, text("b")), "reader.bookmark");
  assert.equal(C.dispatch({ view: "reader" }, text("m")), "reader.mode");
  assert.equal(C.dispatch({ view: "reader" }, text("]")), "reader.nextChapter");
  assert.equal(C.dispatch({ view: "reader" }, text("[")), "reader.previousChapter");
  assert.equal(C.dispatch({ view: "reader" }, text("a")), "reader.autoScroll");
  assert.equal(C.dispatch({ view: "reader" }, text("x")), "reader.shiftPairs");
  // Chapter list overlay bindings
  assert.equal(C.dispatch({ view: "reader-chapters" }, text("j")), "reader.chaptersDown");
  assert.equal(C.dispatch({ view: "reader-chapters" }, text("k")), "reader.chaptersUp");
  assert.equal(C.dispatch({ view: "reader-chapters" }, C.keyEvent(C.KEY.Return, "\r", 0)), "reader.chaptersChoose");
  assert.equal(C.dispatch({ view: "reader-chapters" }, C.keyEvent(C.KEY.Escape, "", 0)), "reader.chaptersClose");
  assert.equal(C.dispatch({ view: "reader-chapters" }, text("t")), "reader.chaptersClose");
  assert.equal(C.dispatch({ view: "reader-chapters" }, text("q")), "reader.chaptersClose");
});

test("page right-click menu exposes Save, Copy, Set as cover from command table", () => {
  const rows = Menus.items("page", { ready: true });
  assert.deepEqual(rows.map((r) => r.label + " " + r.key), [
    "Save page S", "Copy page Y", "Set as cover e",
  ]);
  rows.forEach((r) => assert.equal(r.enabled, true));
  const notReady = Menus.items("page", { ready: false });
  notReady.forEach((r) => assert.equal(r.enabled, false));
});

test("Overlays resolves reader-chapters scope when reader.chaptersOpen is true", () => {
  const blank = {
    trackAsk: null,
    contextMenu: { open: false },
    readingCard: { open: false },
    stats: { open: false },
    restoreView: { open: false, editing: false, restore: { step: "" } },
    syncView: { open: false, sync: { state: "" }, healthMode: false },
    nextChapters: { open: false, editing: false, hint: "" },
    downloadsView: { open: false },
    reader: { open: true, panelOpen: false, chaptersOpen: true, editing: false },
    migrateView: { open: false, editing: false, step: "", hint: "" },
    trackPanel: { open: false, editing: false, picking: false, hint: "" },
    mangaDetail: { open: false, editing: false, writing: false, hint: "" },
    pane: null,
    view: "library",
    browseView: { editing: "", screen: "", scope: "", panel: null, hint: "" },
    extensionsView: { editing: false, details: false, hint: "" },
    checkView: { merging: false, hint: "" },
    upcomingView: { hint: "" },
    updatesView: { filterOpen: false, hint: "" },
    settingsEditing: false,
    libraryView: { editing: false, scope: "library", hint: "" },
    historyView: { editing: false, hint: "" },
    settingsView: { loginEditing: false },
    setupView: { editing: false, confirming: false },
    categoriesView: { editing: false },
  };
  assert.equal(Overlays.top(blank).scope, "reader-chapters");
  blank.reader.chaptersOpen = false;
  blank.reader.panelOpen = true;
  assert.equal(Overlays.top(blank).scope, "reader-settings");
  blank.reader.panelOpen = false;
  assert.equal(Overlays.top(blank).scope, "reader");
});
