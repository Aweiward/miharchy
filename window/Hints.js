.pragma library

// How HintBar.qml draws a hint part and where it puts it. What a click on a
// part sends stays in Commands.hintParts.

// Words that name keys: the named ones, and the four movement letters as one.
var NAMED = { enter: true, esc: true, space: true, tab: true, hjkl: true, "1-5": true }

// "j k move" -> { keys: "j k", label: "move" }. A note ("3 selected") has
// no keys, and neither does the search syntax "a || b".
function split(part) {
  var words = String(part).split(" ")
  var n = 0
  // The last word of a longer part is its label: "h l tab" switches tabs.
  var most = words.length > 1 ? words.length - 1 : 1
  while (n < most && words[1] !== "||"
    && (NAMED[words[n]] === true || /^(ctrl|shift)\+./.test(words[n]) || (words[n].length === 1 && !/[0-9]/.test(words[n])))) n++
  return { keys: words.slice(0, n).join(" "), label: words.slice(n).join(" ") }
}

// Items of these widths in lines no wider than room: { x, line } each.
function wrap(widths, room, gap) {
  var x = 0, line = 0
  return widths.map(function(w) {
    if (x > 0 && x + w > room) { x = 0; line++ }
    var place = { x: x, line: line }
    x += w + gap
    return place
  })
}

// Where the parts go: at most two lines, the rest behind the "More" chip
// until expanded. { places (null for a folded part), more (the chip's place,
// or null), lines }.
function fold(widths, room, gap, moreWidth, expanded) {
  var places = wrap(widths, room, gap)
  var lines = places.length ? places[places.length - 1].line + 1 : 0
  if (lines <= 2) return { places: places, more: null, lines: lines }
  var shown = widths.length
  if (!expanded) shown--
  var all, more
  do {
    all = wrap(widths.slice(0, shown).concat([moreWidth]), room, gap)
    more = all.pop()
  } while (!expanded && more.line > 1 && shown-- > 0)
  while (all.length < widths.length) all.push(null)
  return { places: all, more: more, lines: more.line + 1 }
}

if (typeof module !== "undefined") {
  module.exports = { split: split, fold: fold }
}
