// The mark on miharchy-core (#386): miharchy-core's routes, ids and sync.
const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");
const load = require("../../window/tests/load");
const Mark = load("../plugin/Mark.js");
const M = load("Model.js");
const Sync = load("Sync.js");

const config = { url: "http://127.0.0.1:4591", secret: "s" };
const now = new Date(2026, 9, 4, 15).getTime();
const sec = (h) => Math.floor(new Date(2026, 9, 4, h).getTime() / 1000);
const ok = (data) => M.coreReply(200, JSON.stringify(data));
const LIB = { mangas: [{ id: 7, title: "Maid to Skate", thumbnailUrl: null, inLibraryAt: sec(1), categories: [], source: { id: "1", displayName: "Fixture" }, chapterCount: 1, unreadCount: 1 }], categories: [] };
const chapter = (id, h) => ({ id, mangaId: 7, name: "Ch." + id, uploadDate: now, fetchedAt: sec(h), sourceOrder: id, isRead: false });

// A fake core: each route answers from routes, and every request is kept.
function fakeCore(routes) {
  const sent = [];
  const send = (payload, done) => {
    sent.push(payload);
    const r = routes[payload.route];
    done(typeof r === "function" ? r(payload.body) : r);
  };
  return { sent, send };
}

const poll = (routes, mark) => {
  const core = fakeCore(routes);
  let reply;
  Mark.load(core.send, now, (r) => { reply = r; });
  return { sent: core.sent, reply, mark: Mark.reduce(mark || Mark.initial(), { type: "reply", reply, config, now }) };
};

const IDLE = { isRunning: false, stopped: false, finishedJobs: 0, totalJobs: 0, skippedMangasCount: 0, lastUpdateTimestamp: 0, failed: [] };
const ROUTES = (chapters, metas, status) => ({
  "library.list": ok(LIB),
  "chapter.list": ok({ chapters }),
  "meta.get": ok({ metas: metas || [] }),
  "update.status": ok(status || IDLE)
});

test("on core a poll reads the library's recent unread chapters, the Settings rows and core's records, never Suwayomi", () => {
  const { sent, mark } = poll(ROUTES([chapter(1, 3), chapter(2, 4)], [
    { scope: "global", owner: 0, key: "miharchy.notifyNewChapters", value: "false" },
    { scope: "global", owner: 0, key: "miharchy.autoSync", value: "true" },
    { scope: "global", owner: 0, key: "miharchy.syncFolder", value: "/phone" }
  ]));
  assert.ok(sent.every((p) => p.route && !p.query), "core routes only");
  assert.deepEqual(sent.map((p) => p.route), ["library.list", "chapter.list", "meta.get", "update.status"]);
  const list = sent[1].body;
  assert.deepEqual(list.mangaIds, [7]);
  assert.equal(list.unread, true);
  assert.equal(list.since, new Date(2026, 6, 4, 15).getTime(), "three months back, as Updates");
  assert.deepEqual(sent[2].body.keys, ["miharchy.notifyNewChapters", "miharchy.autoSync", "miharchy.syncFolder",
    "miharchy.notifyExtensionUpdates", "miharchy.notifyBackupFailed", "miharchy.notifyUpdateFailures", "miharchy.hideNotificationContent",
    "miharchy.extensionUpdates", "miharchy.autoBackupFailed"]);
  assert.equal(mark.state, "ok");
  assert.equal(Mark.label(mark), "2");
  assert.equal(mark.rows[0].id, 2);
  assert.equal(mark.notify, false);
  assert.equal(mark.autoSync, true);
  assert.equal(mark.syncFolder, "/phone");
});

test("on core an empty library asks for no chapters, and unset rows keep their defaults", () => {
  const { sent, mark } = poll({ "library.list": ok({ mangas: [], categories: [] }), "meta.get": ok({ metas: [] }), "update.status": ok(IDLE) });
  assert.deepEqual(sent.map((p) => p.route), ["library.list", "meta.get", "update.status"]);
  assert.equal(Mark.label(mark), "");
  assert.equal(mark.notify, true);
  assert.equal(mark.autoSync, false);
  assert.equal(mark.syncFolder, "");
});

test("on core a new chapter after the first poll notifies, and a failure shows the dot in core's words", () => {
  const first = poll(ROUTES([chapter(1, 3)])).mark;
  assert.equal(Mark.notification(first), null, "the first answer only sets the top");
  const second = poll(ROUTES([chapter(1, 3), chapter(5, 5)]), first).mark;
  assert.deepEqual(Mark.notification(second), { key: "5", title: "1 new chapter", body: "Maid to Skate" });
  for (const [route, reply] of [["library.list", M.coreReply(0, "")], ["chapter.list", M.coreReply(0, "")], ["meta.get", M.coreReply(401, JSON.stringify({ error: { kind: "unauthorized", message: "no" } }))], ["update.status", M.coreReply(0, "")]]) {
    const down = poll({ ...ROUTES([chapter(1, 3)]), [route]: reply }, second).mark;
    assert.equal(Mark.down(down), true, route);
    assert.equal(Mark.label(down), "", "no stale count");
  }
  const down = poll({ ...ROUTES([]), "library.list": M.coreReply(0, "") }).mark;
  assert.equal(Mark.tooltip(down), "Miharchy: miharchy-core is not running");
  assert.equal(Mark.notice(down, "/c/core.json").title, "miharchy-core is not running");
});

test("on core Up next is core's list under the Downloaded only setting, and every row opens on core", () => {
  const entry = { mangaId: 7, chapterId: 1, tier: 3, title: "Maid to Skate", chapter: "Ch.1", page: 0, pages: 0, unread: 1, update: sec(3) };
  let downloadedOnly = "true";
  const routes = {
    "upNext.list": (body) => ok({ entries: body.downloadedOnly ? [] : [entry] }),
    "meta.get": (body) => ok({ metas: body.keys.includes("miharchy.downloadedOnly") ? [{ scope: "global", owner: 0, key: "miharchy.downloadedOnly", value: downloadedOnly }] : [] })
  };
  const core = fakeCore(routes);
  let reply;
  Mark.loadUpNext(core.send, (r) => { reply = r; });
  assert.deepEqual(core.sent.map((p) => p.route), ["meta.get", "upNext.list"], "core routes only, one request for the list");
  assert.deepEqual(core.sent[0].body.keys, ["miharchy.downloadedOnly"]);
  assert.deepEqual(core.sent[1].body, { downloadedOnly: true });
  assert.deepEqual(Mark.upNext(reply, now), [], "Downloaded only: core has none on disk");
  downloadedOnly = "false";
  Mark.loadUpNext(core.send, (r) => { reply = r; });
  assert.deepEqual(core.sent[3].body, { downloadedOnly: false });
  const up = Mark.upNext(reply, now);
  assert.deepEqual(up.map((e) => e.open), [["peek-open", "7", "1", "core"]]);
  const mark = poll(ROUTES([chapter(1, 3)])).mark;
  const rows = Mark.entries(up, mark.rows);
  assert.deepEqual(rows.map((e) => e.open), [["peek-open", "7", "1", "core"], ["open-chapter", "7", "1", "core"]]);
});

// #452: the other notifications, from core's records.
const meta = (key, value) => ({ scope: "global", owner: 0, key: "miharchy." + key, value });
const ext = (list) => meta("extensionUpdates", JSON.stringify(list));
const MANGADEX = { pkgName: "eu.kanade.tachiyomi.extension.all.mangadex", name: "MangaDex", version: 200 };
const COMICK = { pkgName: "eu.kanade.tachiyomi.extension.all.comick", name: "Comick", version: 51 };
const failedRun = (ts, failed) => ({ ...IDLE, lastUpdateTimestamp: ts, failed });
const alertsOf = (metas, status, before) => poll(ROUTES([], metas, status), before).mark;

test("on core pending extension updates notify on the first answer, then only when a new one comes", () => {
  const first = alertsOf([ext([MANGADEX])]);
  assert.deepEqual(first.alerts, [{ key: first.alerts[0].key, title: "1 extension update available", body: "MangaDex", open: "" }]);
  assert.match(first.alerts[0].key, /^ext-[0-9]+$/, "the marker name holds digits only");
  assert.deepEqual(alertsOf([ext([MANGADEX])], IDLE, first).alerts, [], "the same update notifies once");
  const two = alertsOf([ext([MANGADEX, COMICK])], IDLE, first);
  assert.equal(two.alerts[0].title, "2 extension updates available");
  assert.equal(two.alerts[0].body, "MangaDex\nComick");
  assert.deepEqual(alertsOf([ext([COMICK])], IDLE, two).alerts, [], "an installed update notifies nothing");
  assert.equal(alertsOf([ext([{ ...MANGADEX, version: 201 }])], IDLE, two).alerts.length, 1, "a newer version of the same extension notifies");
  assert.deepEqual(alertsOf([ext([])]).alerts, []);
  assert.deepEqual(alertsOf([meta("extensionUpdates", "not json")]).alerts, [], "a broken record is no update");
});

test("on core a failed automatic backup notifies once per failure, never one stored before the start", () => {
  const failure = (at, message) => meta("autoBackupFailed", JSON.stringify({ at, message }));
  const start = alertsOf([failure(1000, "old")]);
  assert.deepEqual(start.alerts, [], "a failure stored before the mark started");
  const fresh = alertsOf([failure(2000, "/b is not a folder.")], IDLE, start);
  assert.deepEqual(fresh.alerts, [{ key: "backup-2000", title: "Automatic backup failed", body: "/b is not a folder.", open: "" }]);
  assert.deepEqual(alertsOf([failure(2000, "/b is not a folder.")], IDLE, fresh).alerts, [], "the retries of one failure");
  const cleared = alertsOf([], IDLE, fresh);
  assert.deepEqual(cleared.alerts, [], "a backup that worked");
  assert.equal(alertsOf([failure(3000, "<disk> full")], IDLE, cleared).alerts[0].body, "&lt;disk&gt; full");
});

test("on core a library update that ended with failures notifies once, and opens Updates", () => {
  const f = [{ mangaId: 7, title: "Maid to Skate", source: "Fixture", kind: "network", message: "timeout" }, { mangaId: 8, title: "", source: "Fixture", kind: "internal", message: "x" }];
  const start = alertsOf([], failedRun(100, f));
  assert.deepEqual(start.alerts, [], "the failures of a run before the mark started");
  const running = alertsOf([], { ...IDLE, isRunning: true, lastUpdateTimestamp: 200, failed: f.slice(0, 1) }, start);
  assert.deepEqual(running.alerts, [], "a run still going");
  const ended = alertsOf([], failedRun(200, f), running);
  assert.deepEqual(ended.alerts, [{ key: "failed-200", title: "Failed to update 2 manga", body: "Maid to Skate\nmanga 8", open: "open-updates" }]);
  assert.deepEqual(alertsOf([], failedRun(200, f), ended).alerts, [], "the next poll");
  assert.deepEqual(alertsOf([], failedRun(300, []), ended).alerts, [], "a run with no failures");
  // A run that started and ended between two polls.
  assert.equal(alertsOf([], failedRun(400, f), ended).alerts.length, 1);
});

test("on core each Settings row turns its notification off, and seen still moves on", () => {
  const off = (key) => meta(key, "false");
  const failure = meta("autoBackupFailed", JSON.stringify({ at: 2000, message: "m" }));
  const start = alertsOf([]);
  assert.deepEqual(alertsOf([ext([MANGADEX]), off("notifyExtensionUpdates")], IDLE, start).alerts, []);
  assert.deepEqual(alertsOf([failure, off("notifyBackupFailed")], IDLE, start).alerts, []);
  assert.deepEqual(alertsOf([off("notifyUpdateFailures")], failedRun(5, [{ mangaId: 7, title: "M" }]), start).alerts, []);
  const quiet = alertsOf([ext([MANGADEX]), failure, off("notifyExtensionUpdates"), off("notifyBackupFailed")], IDLE, start);
  assert.deepEqual(alertsOf([ext([MANGADEX]), failure], IDLE, quiet).alerts, [], "turning a row on never sends what it held back");
});

test("on core Hide notification content takes every title out, and leaves the counts", () => {
  const hide = meta("hideNotificationContent", "true");
  const start = poll(ROUTES([chapter(1, 3)], [hide])).mark;
  assert.deepEqual(start.alerts.map((a) => a.body), []);
  const next = poll(ROUTES([chapter(1, 3), chapter(5, 5)], [hide, ext([MANGADEX])], failedRun(9, [{ mangaId: 7, title: "Maid to Skate" }])), start).mark;
  assert.deepEqual(Mark.notification(next), { key: "5", title: "1 new chapter", body: "" });
  assert.deepEqual(next.alerts.map((a) => [a.title, a.body]), [["1 extension update available", ""], ["Failed to update 1 manga", ""]]);
  const backup = poll(ROUTES([], [hide, meta("autoBackupFailed", JSON.stringify({ at: 7, message: "/home/me/b is not a folder." }))]), start).mark;
  assert.deepEqual(backup.alerts.map((a) => [a.title, a.body]), [["Automatic backup failed", ""]]);
});

test("on core a notification with no click action sends no action, and a missing notify-send fails nothing", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "mark-alert-"));
  const log = path.join(dir, "log");
  fs.writeFileSync(path.join(dir, "notify-send"), "#!/bin/sh\necho \"notify-send $*\" >> " + log + "\n", { mode: 0o755 });
  const n = { key: "backup-2000", title: "Automatic backup failed", body: "m", open: "" };
  const [cmd, ...args] = Mark.notifyCommand(n, path.join(dir, "launcher"), "/i.svg");
  execFileSync(cmd, args, { env: { PATH: dir + ":/usr/bin:/bin", XDG_RUNTIME_DIR: dir } });
  execFileSync(cmd, args, { env: { PATH: dir + ":/usr/bin:/bin", XDG_RUNTIME_DIR: dir } });
  assert.equal(fs.readFileSync(log, "utf8"), "notify-send -a Miharchy -i /i.svg -- Automatic backup failed m\n", "once, with no -A");
  // No notify-send on PATH: the script still exits 0, so the poll goes on.
  const bin = fs.mkdtempSync(path.join(os.tmpdir(), "mark-bin-"));
  for (const tool of ["sh", "mkdir", "find"]) fs.symlinkSync(execFileSync("/bin/sh", ["-c", "command -v " + tool], { encoding: "utf8" }).trim(), path.join(bin, tool));
  const [cmd2, ...args2] = Mark.notifyCommand({ ...n, key: "backup-3000" }, path.join(dir, "launcher"), "/i.svg");
  execFileSync(path.join(bin, "sh"), args2, { env: { PATH: bin, XDG_RUNTIME_DIR: dir } });
  assert.equal(cmd2, "sh");
});

test("on core the phone check reads core's baseline, not the helper's", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "miharchy-mark-core-"));
  const home = path.join(dir, "home");
  const folder = path.join(dir, "phone");
  fs.mkdirSync(folder, { recursive: true });
  assert.equal(Mark.phoneBaseline({ HOME: home }), home + "/.local/share/miharchy/core/sync/phone-baseline.tachibk");
  assert.equal(Mark.phoneBaseline({ HOME: home, MIHARCHY_CORE_DATA: "/d" }), "/d/sync/phone-baseline.tachibk");
  const t = Math.floor(Date.now() / 1000);
  const file = (d, name, age) => {
    fs.mkdirSync(d, { recursive: true });
    const p = path.join(d, name);
    fs.writeFileSync(p, "x");
    fs.utimesSync(p, t - age, t - age);
    return p;
  };
  const backup = file(folder, "com.mihon.tachibk", 600);
  const baseline = Mark.phoneBaseline({ HOME: home });
  const [cmd, ...args] = Mark.phoneCheckCommand(folder, baseline);
  const check = () => execFileSync(cmd, args, { env: { ...process.env, HOME: home }, encoding: "utf8" }).trim();
  // The helper's baseline is newer, but core syncs: its own (none yet) decides.
  file(path.join(home, ".local/share/miharchy/sync"), "phone-baseline.tachibk", 60);
  assert.equal(check(), (t - 600) + ".0000000000 " + backup);
  file(path.dirname(baseline), "phone-baseline.tachibk", 300);
  assert.equal(check(), "", "core's baseline is newer");
});

test("on core a sync that lost the race stays silent, and other results notify", () => {
  const lost = Sync.reduce(Sync.reduce(Sync.initial(), { type: "start" }), { type: "reply", reply: M.coreReply(400, JSON.stringify({ error: { kind: "invalid", message: "A sync is already running." } })) });
  assert.equal(lost.state, "failed");
  assert.equal(Mark.syncNotification(lost, "sync-1"), null);
  const down = Sync.reduce(Sync.initial(), { type: "reply", reply: M.coreReply(0, "") });
  assert.equal(Mark.syncNotification(down, "sync-1").title, "Sync failed");
  assert.match(Mark.syncNotification(down, "sync-1").body, /miharchy-core is not running/);
});
