.pragma library
.import "Model.js" as Model

// Upcoming (#446), Mihon's screen under Updates: the library manga core
// expects new chapters for, soonest first, grouped by day. Core's
// upcoming.list picks them with #440's next update and dates each in its
// own zone; tests/upcoming.test.js pins this side.

var PAYLOAD = { route: "upcoming.list" }

function initial() {
  return { state: "loading", message: "", entries: [], leftOut: 0 }
}

// event.type: "config-missing" | "request" | "reply" { reply, config }.
// Entries and the count stay through a reload or a failure.
function reduce(u, event) {
  switch (event.type) {
    case "config-missing":
      return { state: "no-config", message: "", entries: [], leftOut: 0 }
    case "request":
      return { state: "loading", message: "", entries: u.entries, leftOut: u.leftOut }
    case "reply":
      var r = event.reply
      if (r.state !== "ok") return { state: r.state, message: r.message, entries: u.entries, leftOut: u.leftOut }
      return {
        state: "ok",
        message: "",
        entries: (r.data.mangas || []).map(function(m) {
          return { mangaId: m.id, title: String(m.title || ""), cover: Model.coverUrl(event.config, m.thumbnailUrl), file: m.coverFile ? String(m.coverFile) : "", day: String(m.day) }
        }),
        leftOut: Number(r.data.leftOutCount) || 0
      }
  }
  return u
}

function ymd(d) {
  return d.getFullYear() + "-" + Model.pad(d.getMonth() + 1) + "-" + Model.pad(d.getDate())
}

// The heading for core's day ("YYYY-MM-DD"), against now in epoch ms, in
// the window's zone, which is core's on the same machine.
function dayLabel(day, now) {
  var d = new Date(now)
  if (day === ymd(d)) return "Today"
  d.setDate(d.getDate() + 1)
  return day === ymd(d) ? "Tomorrow" : day
}

// Core counts every other library manga: no estimate, past due, or
// finished.
function leftOutText(n) {
  return n > 0 ? n + " library manga " + (n === 1 ? "is" : "are") + " left out: no estimate, past due, or finished." : ""
}

// The line over the list: a failed reload's problem, since the list stays,
// else the left-out count.
function head(u, configPath) {
  var p = u.state === "loading" ? null : Model.problem(u, configPath)
  return p ? p.title : leftOutText(u.leftOut)
}

// { title, detail } in place of the list, or null when entries show.
function notice(u, configPath) {
  if (u.entries.length) return null
  if (u.state === "loading") return { title: "Loading upcoming updates", detail: "" }
  var p = Model.problem(u, configPath)
  if (p) return p
  return { title: "No upcoming updates", detail: leftOutText(u.leftOut) || "Library manga that are still publishing show here once a library update estimates their next chapter." }
}

if (typeof module !== "undefined") {
  module.exports = { PAYLOAD: PAYLOAD, initial: initial, reduce: reduce, dayLabel: dayLabel, leftOutText: leftOutText, head: head, notice: notice }
}
