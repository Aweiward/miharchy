.pragma library
.import "Browse.js" as Browse
.import "GlobalSearch.js" as GlobalSearch
.import "Widgets.js" as Widgets

// The combined feed: a list of rows, each one source plus an optional saved
// search (none: the source's Latest). Rows live in global meta as
// miharchy.feed, a JSON list of { source, savedSearch }, savedSearch being
// the saved search's name or null. Never in the database or the backup
// (ADR 0004). The feed's state is GlobalSearch's { query, groups }, so its
// fan-out (LIMIT, TIMEOUT, due, expired, move, current) runs it as is;
// BrowseView.qml sends the payloads and feeds replies back by group index.

var PREF = { key: "feed", default: "[]" }

function valid(r) {
  return !!r && typeof r.source === "string" && (r.savedSearch === null || typeof r.savedSearch === "string")
}

// Every stored item, so a rewrite never drops one it cannot read; [] when
// the stored text is not a JSON list.
function raw(prefs) {
  try {
    var list = JSON.parse(prefs.feed || "[]")
    return Array.isArray(list) ? list : []
  } catch (err) {
    return []
  }
}

function rows(prefs) {
  return raw(prefs).filter(valid)
}

function same(a, b) {
  return valid(a) && a.source === b.source && a.savedSearch === b.savedSearch
}

function entry(source, savedSearch) {
  return { source: source, savedSearch: savedSearch === undefined ? null : savedSearch }
}

// { set: { key, value } } adds the row at the end; { note } says it is
// there already and changes nothing.
function add(prefs, row) {
  var one = entry(row.source, row.savedSearch)
  if (rows(prefs).some(function(r) { return same(r, one) })) return { note: "Already in the feed." }
  return { set: { key: PREF.key, value: JSON.stringify(raw(prefs).concat([one])) } }
}

function remove(prefs, row) {
  row = entry(row.source, row.savedSearch)
  return { key: PREF.key, value: JSON.stringify(raw(prefs).filter(function(r) { return !same(r, row) })) }
}

// A row nothing asks for: it shows why and stays out of due().
function unavailable(row, source, note) {
  var g = Browse.listing(source, "latest", "")
  return Object.assign(g, { entry: row, label: row.savedSearch !== null ? source.name + " · " + row.savedSearch : source.name, state: "unavailable", note: note, hasNext: false, restore: false })
}

// installed: every source core lists; enabled: the ones Browse.enabled
// leaves. A saved search that is gone from prefs, or a source that is not
// installed or not enabled, gives a row that says so and makes no request.
function group(row, installed, enabled, prefs) {
  var ids = function(list) { return list.filter(function(s) { return s.id === row.source })[0] }
  var source = ids(installed)
  if (!source) return unavailable(row, { id: row.source, name: row.source, supportsLatest: true }, "source not installed")
  if (!ids(enabled)) return unavailable(row, source, "source disabled")
  if (row.savedSearch === null) return Object.assign(Browse.listing(source, "latest", ""), { entry: row, label: source.name, restore: false })
  var saved = Browse.savedFor(prefs, source.id).filter(function(e) { return e.name === row.savedSearch })[0]
  if (!saved) return unavailable(row, source, "saved search missing")
  // The source's filters are read first, and the saved values put back by name.
  var g = Browse.listing(source, "search", saved.query, [], 0)
  return Object.assign(g, { entry: row, label: source.name + " · " + saved.name, saved: saved, restore: saved.filters.length > 0 })
}

function build(prefs, installed, enabled) {
  return { query: "", groups: rows(prefs).map(function(r) { return group(r, installed, enabled, prefs) }) }
}

// A group that still has its filters to read asks for them before it
// searches.
function payload(g) {
  if (g.state === "unavailable") return null
  if (g.restore) return Widgets.loadPayload(Widgets.panel("filters", g.source))
  return GlobalSearch.payload(g)
}

// GlobalSearch.reduce, but the reply to a filters read puts the saved
// values back and queues the search; a failed read fails the row alone.
function reduce(s, index, event) {
  var g = s.groups[index]
  if (!g || g.state === "unavailable") return s
  if (event.type !== "reply" || !g.restore || g.state !== "loading" || event.attempt !== g.attempt) return GlobalSearch.reduce(s, index, event)
  var next = null
  try {
    var p = event.reply.state === "ok" ? Widgets.reducePanel(Widgets.panel("filters", g.source), { type: "reply", reply: event.reply }) : null
    if (p && p.state === "ok") {
      var back = Widgets.restoreFilters(p.widgets, g.saved.filters)
      next = Object.assign({}, g, { restore: false, state: "idle", filters: Widgets.filterChanges(back.widgets), filterCount: Widgets.changedCount(back.widgets) })
    }
  } catch (err) {}
  // A failed or unreadable filters read fails this row alone.
  if (!next) return GlobalSearch.reduce(s, index, { type: "reply", attempt: event.attempt, config: event.config, reply: event.reply.state === "ok" ? { state: "error", message: "Could not read the source's filters.", data: null, kind: "" } : event.reply })
  return { query: s.query, groups: s.groups.map(function(o, i) { return i === index ? next : o }) }
}

if (typeof module !== "undefined") {
  module.exports = { PREF: PREF, entry: entry, rows: rows, add: add, remove: remove, build: build, payload: payload, reduce: reduce }
}
