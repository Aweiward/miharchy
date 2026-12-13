.pragma library

// Reading statistics (#451): core's stats.get as the rows StatsView.qml
// draws. Pure, so tests/stats.test.js pins it.

var PAYLOAD = { route: "stats.get" }

// ms -> "2d 3h 15m", as Mihon's toDurationString; under a minute is "0m".
function duration(ms) {
  var m = Math.floor((Number(ms) || 0) / 60000)
  if (m <= 0) return "0m"
  var parts = []
  var d = Math.floor(m / 1440), h = Math.floor(m % 1440 / 60)
  if (d) parts.push(d + "d")
  if (h) parts.push(h + "h")
  if (m % 60) parts.push(m % 60 + "m")
  return parts.join(" ")
}

// The 10-point mean, or "–" when no tracked manga has a score.
function score(mean) {
  return typeof mean === "number" && isFinite(mean) ? mean.toFixed(2) : "–"
}

function count(n) {
  return String(Number(n) || 0)
}

// Reply data -> [{ value, label }], in Mihon's overview order.
function rows(data) {
  return [
    { value: count(data.libraryCount), label: "In library" },
    { value: count(data.completedCount), label: "Completed" },
    { value: count(data.readCount), label: "Chapters read" },
    { value: count(data.downloadCount), label: "Chapters downloaded" },
    { value: count(data.trackedCount), label: "Tracked" },
    { value: score(data.meanScore), label: "Mean score" },
    { value: duration(data.readDuration), label: "Read time" }
  ]
}

// The line under the numbers: why the screen is empty, or "".
function line(data) {
  return Number(data.libraryCount) > 0 ? "" : "The library is empty. Add a manga from Browse."
}

// The text under the numbers: the failure (Model.problem), "Counting" while
// loading, else line(). Empty for nothing to say.
function note(phase, problem, text) {
  if (problem) return problem.title + ". " + problem.detail
  return phase === "loading" ? "Counting" : text
}

if (typeof module !== "undefined") {
  module.exports = {
    PAYLOAD: PAYLOAD,
    duration: duration,
    score: score,
    rows: rows,
    line: line,
    note: note
  }
}
