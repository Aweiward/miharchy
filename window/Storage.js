.pragma library

// Settings' storage rows: the disk space downloads and the image cache use,
// and the cache clear, all miharchy-core's routes. Pure, so
// tests/storage.test.js pins it.

// The server's data folder: MIHARCHY_SERVER_ROOT, or under HOME.
// env: { HOME, MIHARCHY_SERVER_ROOT }.
function root(env) {
  return env.MIHARCHY_SERVER_ROOT || env.HOME + "/.local/share/miharchy/suwayomi"
}

// Core measures its own folders, which the window cannot know:
// { downloads, cache } in bytes, cache being the covers of manga outside
// the library and the page cache, which cache.clear deletes, answering
// { freed }.
var SIZES_PAYLOAD = { route: "storage.get", body: {} }
var CORE_CLEAR_PAYLOAD = { route: "cache.clear", body: {} }

// Mihon's "Data and storage" actions (#450), the rows after the cache clear.
// One with an armed text deletes, so it runs on a second Enter; the first
// shows that text. done turns core's answer into the row's outcome.
var ACTIONS = [
  {
    label: "Clear the database",
    armed: "enter again to delete the manga outside the library with no read history",
    payload: { route: "database.clear", body: {} },
    done: function(d) { return "Deleted " + d.deleted + " manga" }
  },
  {
    label: "Reset per-manga reader settings",
    armed: "enter again to reset every manga's reading mode",
    payload: { route: "readingModes.reset", body: {} },
    done: function(d) { return "Reset " + d.reset + " manga" }
  },
  {
    label: "Refresh library covers",
    armed: "",
    payload: { route: "covers.refresh", body: {} },
    done: function(d) { return "Refreshed " + d.refreshed + " covers" + (d.failed ? ", " + d.failed + " failed" : "") }
  }
]

// Enter on action i, with armed the action the last Enter armed (-1 for
// none): { armed, run }, run being true when the action runs now.
function press(i, armed) {
  if (ACTIONS[i].armed && armed !== i) return { armed: i, run: false }
  return { armed: -1, run: true }
}

// The row's outcome for core's reply, or "" when the reply is no answer
// (the caller then shows its problem).
function outcome(i, reply) {
  return reply && reply.state === "ok" && reply.data ? ACTIONS[i].done(reply.data) : ""
}

// The folder core's local source reads, from a settings.get or settings.set
// reply; "" until core has answered.
function localFolderOf(reply) {
  return reply && reply.state === "ok" && reply.data && typeof reply.data.localFolder === "string" ? reply.data.localFolder : ""
}

// Decimal units, as Android's file sizes in Mihon.
function format(bytes) {
  var units = ["B", "kB", "MB", "GB", "TB"]
  var n = Number(bytes) || 0
  var i = 0
  while (n >= 1000 && i < units.length - 1) {
    n /= 1000
    i++
  }
  return (i ? n.toFixed(1) : String(n)) + " " + units[i]
}

if (typeof module !== "undefined") {
  module.exports = {
    root: root,
    localFolderOf: localFolderOf,
    SIZES_PAYLOAD: SIZES_PAYLOAD,
    CORE_CLEAR_PAYLOAD: CORE_CLEAR_PAYLOAD,
    ACTIONS: ACTIONS,
    press: press,
    outcome: outcome,
    format: format
  }
}
