.pragma library
.import "Model.js" as Model
.import "Chapters.js" as Chapters
.import "Settings.js" as Settings
.import "Capped.js" as Capped

// The reader: one chapter's pages, the page shown, and the read state to
// save. Pure, so tests/reader.test.js pins it; ReaderView.qml fetches pages,
// sends saves and feeds replies back through reduce().

// The page shown, the next three and the previous two.
var SLOTS = 6

function copy(o, changes) {
  var c = {}
  for (var k in o) c[k] = o[k]
  for (var j in changes) c[j] = changes[j]
  return c
}

var MODE_KEY = "miharchy.readingMode"
// The order m cycles through: Mihon's reading modes.
var MODES = ["paged-rtl", "paged-ltr", "paged-vertical", "webtoon", "continuous-vertical"]
var MODE_LABELS = { "paged-rtl": "right to left", "paged-ltr": "left to right", "paged-vertical": "vertical", "webtoon": "webtoon", "continuous-vertical": "continuous vertical" }

// Webtoon and continuous vertical read as one strip; the rest page.
function strip(readingMode) {
  return readingMode === "webtoon" || readingMode === "continuous-vertical"
}

// The space under each page of the strip: 15dp in Mihon's continuous
// vertical, none in webtoon.
function stripGap(readingMode) {
  return readingMode === "continuous-vertical" ? 15 : 0
}

// Webtoon keys scroll by these parts of the view height; paged keys turn
// one page their way. Page Down and Page Up turn at once in the pager and
// scroll three quarters of the strip, as Mihon's viewers do.
var SCROLL = { "reader.down": 0.25, "reader.up": -0.25, "reader.halfDown": 0.5, "reader.halfUp": -0.5, "reader.next": 0.9, "reader.pageDown": 0.75, "reader.pageUp": -0.75 }
var PAGE_KEYS = { "reader.pageDown": 1, "reader.pageUp": -1 }

// manga: Browse's { readingMode, longStrip }; setting: the
// miharchy.defaultReadingMode value. The manga's own choice wins, then a
// long strip reads as webtoon, then the setting.
function mode(manga, setting) {
  if (MODES.indexOf(manga.readingMode) !== -1) return manga.readingMode
  if (manga.longStrip) return "webtoon"
  return MODES.indexOf(setting) !== -1 ? setting : "paged-rtl"
}

// The keys follow the screen: in right-to-left the next page lies to the
// left, as in a Japanese book; left to right and vertical read on to the
// right, as Mihon's. side: "left" | "right" -> +1 next, -1 back.
function delta(readingMode, side) {
  return (side === "right") === (readingMode !== "paged-rtl") ? 1 : -1
}

// reader.state: "loading" | "ok" | a failed connection state.
// chapters run oldest first; index is the chapter open. page counts from 0.
// read: the chapter is read on the server or reached its last page.
// wasRead: it was read on the server before it opened.
// saved: { page, read } last sent for this chapter, null until a save goes
// out. toEnd: entered backwards, so it opens on its last page.
// edge: "first" | "last" when a turn ran past the first or last chapter.
// transition: the transition page shown past either end, or null (see
// transition()). retried, failedAt: see Model.failure().
function at(r, index, toEnd) {
  return copy(r, { index: index, toEnd: toEnd, state: "loading", message: "", kind: "", pages: [], page: 0, half: 0, read: false, wasRead: false, saved: null, edge: "", transition: null, retried: "", failedAt: 0, shifted: false })
}

// Mihon's calculateChapterGap: how many whole chapter numbers lie between
// two chapters; 0 when either number is unknown (below 0).
function gap(higher, lower) {
  if (!higher || !lower || !(higher.number >= 0) || !(lower.number >= 0)) return 0
  return Math.max(0, Math.floor(higher.number) - Math.floor(lower.number) - 1)
}

// Mihon's chapter transition between the chapter open (from) and the one
// dir ("next" | "prev") leads to (to, null past either end). gap: the
// chapters missing between them; missing: to is not downloaded while
// offline, so its pages cannot load.
function transition(r, dir, offline) {
  var from = r.chapters[r.index]
  var to = r.chapters[r.index + (dir === "next" ? 1 : -1)] || null
  return { dir: dir, from: from, to: to, gap: dir === "next" ? gap(to, from) : gap(from, to), missing: to !== null && offline === true && !to.downloaded }
}

// always: the alwaysShowChapterTransition setting. Mihon also shows it at
// either end, and on a gap; here also when the chapter cannot load.
function showsTransition(t, always) {
  return always || t.to === null || t.gap > 0 || t.missing
}

// What the transition page says, top to bottom, as Mihon's: each chapter
// { label, chapter }, a warning { warning }, or { none } past either end.
// At a Catch-up stop it names the next manga in Up next instead: next is
// its title, null for none, undefined while the window looks it up.
function transitionLines(t, next) {
  if (t.caughtUp) {
    var after = next ? { label: "Next in Up next", manga: next } : { none: next === null ? "Nothing else is up next" : "Looking up Up next" }
    return [{ caughtUp: "Caught up on " + t.caughtUp + (t.caughtUp === 1 ? " chapter" : " chapters") }, { label: "Finished", chapter: t.from }, after]
  }
  var top = t.dir === "next" ? { label: "Finished", chapter: t.from } : { label: "Previous", chapter: t.to }
  var bottom = t.dir === "next" ? { label: "Next", chapter: t.to } : { label: "Current", chapter: t.from }
  var none = { none: t.dir === "next" ? "There's no next chapter" : "There's no previous chapter" }
  var lines = [top.chapter ? top : none]
  if (!bottom.chapter) return lines.concat([none])
  if (t.gap > 0) lines.push({ warning: t.gap === 1 ? "There is 1 missing chapter" : "There are " + t.gap + " missing chapters" })
  if (t.missing) lines.push({ warning: "You are offline and " + (t.dir === "next" ? "the next" : "the previous") + " chapter is not downloaded" })
  return lines.concat([bottom])
}

function move(r, delta) {
  if (delta > 0) return r.index + 1 < r.chapters.length ? at(r, r.index + 1, false) : copy(r, { edge: "last", transition: null })
  return r.index > 0 ? at(r, r.index - 1, true) : copy(r, { edge: "first", transition: null })
}

// Catch-up (GLOSSARY.md). A peek counts the chapters it reads on past, in
// finished; ] skips a chapter without finishing it. limit: the catchUp
// setting, "0" for off. The stop holds until c lifts it.
function stops(r, limit) {
  return r.peek && !r.lifted && Number(limit) > 0 && r.finished + 1 >= Number(limit)
}

// The chapters a Catch-up stop counted, 0 when the reader is not on one.
function caughtUp(r) {
  return (r.transition && r.transition.caughtUp) || 0
}

// Reading on past the chapter open finishes it, once its pages loaded.
function onward(r, delta) {
  var next = move(r, delta)
  return delta > 0 && r.state === "ok" && next.index !== r.index ? copy(next, { finished: r.finished + 1 }) : next
}

// chapters: newest first, as Chapters.readingOrder() hands them.
// incognito: Mihon's incognito mode, taken once as the reader opens. The
// reader then saves no read state, so no history either, pushes nothing
// to trackers and deletes nothing after reading.
// mangaTitle names the folder a saved page goes to.
// peek: a peek opened the chapter, so Catch-up applies (stops()).
// own: the manga's saved choice, "" for Default; fallback: what Default
// reads as.
function open(mangaId, chapters, chapterId, readingMode, incognito, mangaTitle, peek, own, fallback) {
  var l = relist(chapters, chapterId)
  return at({ mangaId: mangaId, chapters: l.chapters, mode: readingMode, own: own === undefined ? readingMode : own, fallback: fallback || readingMode, incognito: incognito === true, mangaTitle: mangaTitle || "", peek: peek === true, finished: 0, lifted: false }, l.index, false)
}

// Saving and copying the page shown (Mihon's page actions). The page's
// bytes are already in a file: ServerImage wrote them to show the page.

// Mihon's DiskUtil.buildValidFilename: the characters a file name cannot
// hold become _, and a name stays under 240 bytes or so.
function validName(text) {
  var name = String(text).replace(/[\u0000-\u001f"*/:<>?\\|]/g, "_").trim().replace(/^\.+/, "")
  return (name || "_").slice(0, 200)
}

var IMAGE_TYPES = { "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp", "image/gif": "gif", "image/avif": "avif", "image/jxl": "jxl", "image/heif": "heif" }

// contentType: the page reply's Content-Type -> { type, ext }; a type the
// server leaves out reads as JPEG, which most pages are.
function imageType(contentType) {
  var type = String(contentType || "").split(";")[0].trim().toLowerCase()
  return IMAGE_TYPES[type] ? { type: type, ext: IMAGE_TYPES[type] } : { type: "image/jpeg", ext: "jpg" }
}

// Where the page shown saves: <folder>/<manga>/<manga> - <chapter> - <page>.<ext>,
// Mihon's file name. folder: the pageFolder setting, empty for
// ~/Pictures/Miharchy.
function pageTarget(r, folder, home, contentType) {
  var dir = (folder || home + "/Pictures/Miharchy") + "/" + validName(r.mangaTitle || "Manga")
  var name = validName(r.mangaTitle + " - " + r.chapters[r.index].name) + " - " + (r.page + 1) + "." + imageType(contentType).ext
  return { dir: dir, name: name }
}

// Where a manga's cover saves (#437): beside its saved pages, as
// <folder>/<manga>/<manga> - cover.<ext>.
function coverTarget(title, folder, home, contentType) {
  var manga = validName(title || "Manga")
  return { dir: (folder || home + "/Pictures/Miharchy") + "/" + manga, name: manga + " - cover." + imageType(contentType).ext }
}

// The commands, as argv: the paths go in as arguments, never into the
// script, so no name can run as shell. Each prints "ok" when it worked,
// else the error (pageResult()).
var PAGE_CAP = 4096

function saveCommand(file, target) {
  return Capped.command(["sh", "-c", "{ mkdir -p -- \"$1\" && cp -- \"$2\" \"$1/$3\"; } 2>&1 && echo ok", "sh", target.dir, file, target.name], PAGE_CAP, 30)
}

function copyCommand(file, contentType) {
  return Capped.command(["sh", "-c", "{ wl-copy --type \"$1\" < \"$2\"; } 2>&1 && echo ok", "sh", imageType(contentType).type, file], PAGE_CAP, 30)
}

// A command's output -> the note: done when it ends in ok, else what went
// wrong.
function pageResult(output, done, failed) {
  if (Capped.over(output, PAGE_CAP)) return failed + ": too much output"
  var text = String(output).trim()
  return /(^|\n)ok$/.test(text) ? done : failed + ": " + (text || "no output")
}

// The default routes, which stand for online (ReaderView's route check).
function routeCommand() {
  return Capped.command(["sh", "-c", "command -v ip >/dev/null || echo unknown; ip route show default; ip -6 route show default"], 65536, 5)
}

function relist(chapters, chapterId) {
  var list = chapters.slice().reverse().map(function(c) { return { id: c.id, name: c.name, url: c.url, number: c.number, downloaded: c.downloaded === true, bookmarked: c.bookmarked === true, read: c.read === true, scanlator: c.scanlator || "" } })
  var index = 0
  for (var i = 0; i < list.length; i++) if (list[i].id === chapterId) index = i
  return { chapters: list, index: index }
}

function chapterId(r) {
  return r.chapters[r.index].id
}

function chapterName(r) {
  return r.chapters[r.index].name
}

// The chapter to load ahead, by id, or null: the next one, once the
// reader is in the last five pages, on the transition to it, or at once
// after a downloaded chapter loads, as Mihon's viewers and its
// preloadNextChapterAfter ask for it. on: the preloadNextChapter setting.
function preload(r, on) {
  var next = on !== false && r.state === "ok" ? r.chapters[r.index + 1] : null
  if (!next) return null
  var near = r.transition ? r.transition.dir === "next" : r.page >= r.pages.length - 5 || r.chapters[r.index].downloaded === true
  return near ? next.id : null
}

// The URL of the page the next chapter opens on, given its page list
// (a chapter.pages reply), as the turn into it opens it; "" for none.
function preloadedPage(r, reply, config) {
  var next = reduce(reduce(r, { type: "chapter", delta: 1 }), { type: "pages", reply: reply, config: config })
  return next.state === "ok" ? next.pages[next.page] : ""
}

// A chapter.pages request for chapter id. Incognito says so: core's source then keeps the list out of its disk cache.
// background marks next-chapter preloads so core never opens a verification window mid-read.
function listPayload(r, id, background) {
  var body = { id: id }
  if (r.incognito) body.private = true
  if (background) body.background = true
  return { route: "chapter.pages", body: body }
}

function pagesPayload(r) {
  return r.state === "loading" ? listPayload(r, chapterId(r)) : null
}

function last(r) {
  return r.pages.length - 1
}

// Two-page spreads and split pages. layout: { dual, split, splitTall,
// sizes }, as ReaderView builds it: dual, two pages side by side (dual());
// split, the dualPageSplit setting; splitTall, the splitTallImages one;
// sizes, each page's image size by URL, for the pages loaded so far.
// Left out, every page shows alone and whole.

// The dualPageView setting -> whether spreads show: only right to left
// and left to right, as Mihon offers them; "wide" when the view is wider
// than tall.
function dual(readingMode, setting, view) {
  if (readingMode !== "paged-rtl" && readingMode !== "paged-ltr") return false
  return setting === "always" || (setting === "wide" && view.width > view.height)
}

function wide(r, page, layout) {
  var s = layout && layout.sizes && layout.sizes[r.pages[page]]
  return !!s && s.width > s.height
}

// Whether a spread opens on page i: pages before the first pair (the
// cover, and one more while shifted) show alone, so do a wide page and the
// page before one, and the last page. A page not loaded yet counts as
// narrow until it loads. count: the pages in the chapter; isWide(i): whether
// page i is wide; shift: the pairs start one page later. Pure: the spread
// forward (spreadAt) and the spread back (spreadStart) both ask this.
function pairsAt(i, count, isWide, shift) {
  return i >= (shift ? 2 : 1) && i + 1 < count && !isWide(i) && !isWide(i + 1)
}

// The first page of the spread that holds page, walking the chapter from
// its first page as paging forward does, so back lands on the pairs
// forward showed.
function spreadStart(page, count, isWide, shift) {
  for (var i = 0; ; ) {
    var n = pairsAt(i, count, isWide, shift) ? 2 : 1
    if (page < i + n) return i
    i += n
  }
}

function wideOf(r, layout) {
  return function(i) { return wide(r, i, layout) }
}

// How many pages the spread from page holds. layout.shift: the pairs are
// shifted by one page (the reader's shifted, as ReaderView builds it).
function spreadAt(r, page, layout) {
  return layout && layout.dual && pairsAt(page, r.pages.length, wideOf(r, layout), layout.shift === true) ? 2 : 1
}

// The page a spread holding page opens on: page itself unless it is the
// second of a pair.
function startOf(r, page, layout) {
  return layout && layout.dual ? spreadStart(page, r.pages.length, wideOf(r, layout), layout.shift === true) : page
}

// Mihon's split tall images (#447): a page more than TALL times as tall as
// it is wide shows as parts of equal height, each at most PART times as
// tall as wide. layout.splitTall: the splitTallImages setting.
var TALL = 3
var PART = 2

// How many parts a page shows in, one at a time: 2 for a split wide page
// (Mihon's dualPageSplit), more for a split tall one, else 1. Spreads show
// every page whole, and a page not loaded yet counts as whole.
function partsAt(r, page, layout) {
  var s = layout && !layout.dual && layout.sizes && layout.sizes[r.pages[page]]
  if (!s || !(s.width > 0 && s.height > 0)) return 1
  if (layout.rotate && s.width > s.height) return 1
  if (layout.split && s.width > s.height) return 2
  return layout.splitTall && s.height > s.width * TALL ? Math.ceil(s.height / s.width / PART) : 1
}

// Whether the page shown splits. r.half is the part shown, 0 the one read
// first; a value past the page's parts shows its last (LAST).
function splits(r, layout) {
  return partsAt(r, r.page, layout) > 1
}

var LAST = 1e9

function partOf(r, layout) {
  return Math.min(r.half, partsAt(r, r.page, layout) - 1)
}

// Where a turn by delta lands inside the chapter: { page, half }, or null
// past either end. A split page turns part by part; a spread turns by its
// pages, and back to the spread that ends on the page before. Back onto a
// split page lands on its last part; LAST while its size is unknown.
// r.page stays the page itself, so lastPageRead and the page number count
// the chapter's own pages.
function turnTo(r, delta, layout) {
  var cur = partOf(r, layout)
  if (delta > 0 ? cur < partsAt(r, r.page, layout) - 1 : cur > 0) return { page: r.page, half: cur + (delta > 0 ? 1 : -1) }
  var p = delta > 0 ? r.page + spreadAt(r, r.page, layout) : startOf(r, r.page, layout) > 0 ? startOf(r, startOf(r, r.page, layout) - 1, layout) : -1
  if (p < 0 || p > last(r)) return null
  return { page: p, half: delta > 0 ? 0 : sizeOf(r, p, layout).width > 0 ? partsAt(r, p, layout) - 1 : LAST }
}

// A tall page's part k of n, kept within the page's left and right crop
// (Scan.analyze()'s strip box) while Crop borders is on.
function tallPart(r, page, layout, k, n) {
  var scan = layout.crops && layout.crops[r.pages[page]]
  var box = scan && scan.strip
  return { x: box ? box.x : 0, y: k / n, width: box ? box.width : 1, height: 1 / n }
}

// The part of a page the pager shows, in fractions of the page, null for
// all of it. half: 0 the left, 1 the right of a split page. layout.crops:
// each page's Scan.analyze() by URL while Crop borders is on: a split page
// splits first, then each half crops by its own box.
function region(r, page, layout, half) {
  var scan = layout && layout.crops && layout.crops[r.pages[page]]
  if (half === undefined) return (scan && scan.page) || null
  return (scan && scan.halves && scan.halves[half]) || { x: half / 2, y: 0, width: 0.5, height: 1 }
}

// Auto levels for the part region() shows: { black, white } or null.
// layout.levels: each page's Scan.analyze() by URL while Auto levels is on.
function levelsAt(r, page, layout, half) {
  var scan = layout && layout.levels && layout.levels[r.pages[page]]
  var l = scan && scan.levels
  return (l && (half === undefined ? l.page : l.halves && l.halves[half])) || null
}

// A page of size shown as fit() fits the region of it (null: all of it).
// -> { width, height, sourceWidth, sourceHeight: the whole page's decode
// size, as fit() gives it, capped to the page's own size (Qt's Image never
// upscales on decode, so an upscaled clip would run past the decoded
// pixels); clip: the region in the decoded page's pixels, as
// Image.sourceClipRect takes them, or null }. So only the region decodes,
// at the size it shows. turn: 90 or -90 shows it sideways; width and
// height are as shown, the source sizes and clip stay the page's own.
function place(size, part, fitMode, box, zoom, turn) {
  var known = size.width > 0 && size.height > 0
  var p = known && part || { x: 0, y: 0, width: 1, height: 1 }
  var w = size.width * p.width, h = size.height * p.height
  var f = fit(fitMode, turn ? { width: h, height: w } : { width: w, height: h }, box, zoom)
  var sw = Math.round((turn ? f.sourceHeight : f.sourceWidth) / p.width)
  var sh = Math.round((turn ? f.sourceWidth : f.sourceHeight) / p.height)
  if (!known || sw > size.width) sw = 0
  if (!known || sh > size.height) sh = 0
  var whole = sw ? { width: sw, height: sw * size.height / size.width } : sh ? { width: sh * size.width / size.height, height: sh } : size
  var clip = known && part ? { x: Math.round(p.x * whole.width), y: Math.round(p.y * whole.height), width: Math.round(p.width * whole.width), height: Math.round(p.height * whole.height) } : null
  return { width: f.width, height: f.height, sourceWidth: sw, sourceHeight: sh, clip: clip, turn: turn || 0 }
}

// Whether url's page needs Crop borders' analysis: none yet, or a failed
// one. A fast turn can empty a page's file before the Canvas reads it;
// the page fetches a new file when it shows again, and that one reads.
function scanDue(scans, url) {
  return !(url in scans) || scans[url].failed === true
}

// Smart background's edge probe (native surface), as pure steps. Queue the
// page whose file just arrived: url and file come as a pair from the one
// ServerImage load, so a color is stored under the page it was read from. A
// page already queued or already known, or one with no file yet, adds nothing.
function edgeQueued(queue, edges, url, file) {
  if (!url || !file || url in edges || queue.some(function(q) { return q.url === url })) return queue
  return queue.concat([{ url: url, file: file, at: Date.now(), edgeOnly: true }])
}

// The page URL the probe loads: none while the page has a color.
function edgeLoad(edges, url) {
  return url && !(url in edges) ? url : ""
}

// One page's pick for kind ("background" or "sideBackground"): a color, ""
// for the theme, or undefined while it is not read. A page that failed to
// load, or whose scan failed, has none: the theme shows. scan: the page's
// scan, edge: the probe's answer, failed: the page failed to load.
function pickOf(scan, edge, kind, failed) {
  if (failed || (scan && scan.failed)) return ""
  if (scan && scan[kind] !== undefined) return scan[kind]
  return edge ? edge[kind] : undefined
}

// The color the reader draws: the new pick, or the last one while a page's is
// pending (undefined), so a scroll or a chapter turn does not flash the
// theme. fresh: the reader just opened or closed: the last reader's color is
// dropped, and a pick already known for the page shown is kept.
function holdPick(held, raw, fresh) {
  if (fresh) return raw === undefined ? "" : raw
  return raw === undefined ? held : raw
}

function sizeOf(r, page, layout) {
  return (layout && layout.sizes && layout.sizes[r.pages[page]]) || { width: 0, height: 0 }
}

// How far the pager turns a wide page (Mihon's rotate wide pages to fit):
// layout.rotate, 90 clockwise or -90, and only for a page shown alone, as a
// spread shows its pages whole.
function turnAt(r, page, layout) {
  return layout && layout.rotate && !layout.dual && wide(r, page, layout) ? layout.rotate : 0
}

// The settings -> layout.rotate.
function turnOf(values) {
  return values.rotateWide !== true ? 0 : values.rotateWideInvert === true ? -90 : 90
}

// What a wide page does in the strip (Mihon's webtoon rotate and split), ""
// for nothing: the native surface and look.frag both take these names.
// Rotate wins, as in Mihon. splitRight: the halves stacked, the right one on
// top; invert puts the left one there.
var WIDE_OPS = ["", "rotate", "rotateBack", "splitRight", "splitLeft"]

function stripWide(values) {
  if (values.rotateWideWebtoon === true) return values.rotateWideInvertWebtoon === true ? "rotateBack" : "rotate"
  if (values.dualPageSplitWebtoon === true) return values.dualPageInvertWebtoon === true ? "splitLeft" : "splitRight"
  return ""
}

// The shape a page of this size takes in the strip under op.
function stripShape(size, op) {
  if (!op || !(size.width > size.height)) return size
  return op.indexOf("rotate") === 0 ? { width: size.height, height: size.width } : { width: Math.floor(size.width / 2), height: size.height * 2 }
}

// A page the pager holds but does not show, as it would show alone: it
// decodes ahead at that size and box.
function alone(r, page, layout, fitMode, view, zoom) {
  return place(sizeOf(r, page, layout), region(r, page, layout), fitMode, view, zoom, turnAt(r, page, layout))
}

// What the pager shows and where. sizes as in layout; fitMode, view and
// zoom as fit() takes them, each page of a spread fitted into half the
// view. -> { width, height: the content, at least the view; pagesWidth,
// pagesHeight: the pages' own; items: [{ page, x, y, levels: levelsAt(),
// part: region() when the page's size is known, else null, and place()'s
// fields] }. A split page shows one half (a clip). In right to left the
// first page sits on the right, and the right half reads first, as in
// Mihon.
function spread(r, layout, fitMode, view, zoom) {
  var n = spreadAt(r, r.page, layout)
  var parts = n === 1 ? partsAt(r, r.page, layout) : 1
  var tall = parts > 1 && !wide(r, r.page, layout)
  var box = n === 2 ? { width: view.width / 2, height: view.height } : view
  var rtl = r.mode === "paged-rtl"
  var items = []
  for (var i = 0; i < n; i++) {
    var half = parts > 1 && !tall ? (((partOf(r, layout) === 0) === rtl) !== (layout.splitInvert === true) ? 1 : 0) : undefined
    var size = sizeOf(r, r.page + i, layout)
    var part = tall ? tallPart(r, r.page, layout, partOf(r, layout), parts) : region(r, r.page + i, layout, half)
    var it = place(size, part, fitMode, box, zoom, turnAt(r, r.page + i, layout))
    it.part = size.width > 0 && size.height > 0 ? part : null
    it.page = r.page + i
    it.levels = levelsAt(r, r.page + i, layout, half)
    items.push(it)
  }
  var vertical = r.mode === "paged-vertical"
  var pagesWidth = vertical
    ? Math.max.apply(null, items.map(function(it) { return it.width }))
    : items.reduce(function(sum, it) { return sum + it.width }, 0)
  var pagesHeight = vertical
    ? items.reduce(function(sum, it) { return sum + it.height }, 0)
    : Math.max.apply(null, items.map(function(it) { return it.height }))
  var width = Math.max(view.width, pagesWidth)
  var height = Math.max(view.height, pagesHeight)
  if (vertical) {
    var y = (height - pagesHeight) / 2
    items.forEach(function(it) {
      it.x = (width - it.width) / 2
      it.y = y
      y += it.height
    })
  } else {
    var x = (width - pagesWidth) / 2
    ;(rtl ? items.slice().reverse() : items).forEach(function(it) {
      it.x = x
      it.y = (height - it.height) / 2
      x += it.width
    })
  }
  // A vertical drag shows the page it pulls in (layout.peek, 1 or -1), past
  // the content's edge on its side, as Mihon's pager stacks them.
  var p = r.page + (layout && vertical && layout.peek || 0)
  var near = p !== r.page && p >= 0 && p <= last(r) ? sizeOf(r, p, layout) : null
  if (near && near.width > 0) {
    var cut = region(r, p, layout)
    var next = place(near, cut, fitMode, box, zoom, turnAt(r, p, layout))
    next.part = cut
    next.page = p
    next.levels = levelsAt(r, p, layout)
    next.x = (width - next.width) / 2
    next.y = p > r.page ? height : -next.height
    items.push(next)
  }
  return { width: width, height: height, pagesWidth: pagesWidth, pagesHeight: pagesHeight, axis: vertical ? "vertical" : "horizontal", items: items }
}

// event.type:
//   "pages"        { reply, config, now } for the chapter open
//   "turn"         { delta, chapter?, always, offline, layout?, catchUp } by one
//                  page, spread or half page (see turnTo); past
//                  either end, or at once with chapter, to the transition
//                  page (see showsTransition) or else the next or previous
//                  chapter. On the transition page a turn its way leaves
//                  the chapter, a turn back returns to the page. On a
//                  Catch-up stop (stops()) a turn on stays.
//   "continue"     c on a Catch-up stop: on to the next chapter, and no
//                  more stops in this reader
//   "scroll"       { page, start, end } in webtoon: the page at the middle
//                  of the view, and whether the strip is at its top or end
//   "chapter"      { delta } to the next or previous chapter, where it
//                  was left (Mihon's chapter buttons)
//   "goto"         { page } in the chapter, clamped; NaN goes nowhere
//   "mode"         the next reading mode; { own } picks one, "" for Default
//   "saving"       savePayload() went out
//   "save-failed"  { chapterId, body } the payload's body
//   "bookmarked"   { chapterId, bookmarked } the server stored it
//   "retry"        fetch the pages again after a failure
//   "chapters"     { chapters } newest first: the list again, once the
//                  manga's chapter choices load; the chapter open stays
function reduce(r, event) {
  switch (event.type) {
    case "pages":
      var f = event.reply.state === "ok" ? event.reply.data : null
      // Incognito: every page request says so, and core keeps none of them on disk.
      var mark = r.incognito ? "/private" : ""
      var pages = f ? (f.pages || []).map(function(p) { return Model.coverUrl(event.config, p) + mark }) : []
      if (!pages.length) {
        var why = f ? { state: "error", message: "This chapter has no pages.", kind: "" } : { state: event.reply.state, message: event.reply.message, kind: event.reply.kind || "" }
        return copy(r, { state: why.state, message: why.message, kind: why.kind, retried: "", failedAt: Model.failedAt(r.retried, why, event.now) })
      }
      var c = f.chapter
      var page = r.toEnd ? pages.length - 1 : c.isRead ? 0 : Math.max(0, Math.min(pages.length - 1, c.lastPageRead || 0))
      return copy(r, { state: "ok", pages: pages, page: page, half: r.toEnd ? LAST : 0, read: c.isRead === true || page === pages.length - 1, wasRead: c.isRead === true, retried: "" })
    case "turn":
      if (r.state === "loading") return r
      var dir = event.delta > 0 ? "next" : "prev"
      if (r.transition) return r.transition.dir !== dir ? copy(r, { transition: null }) : caughtUp(r) ? r : onward(r, event.delta)
      var to = event.chapter || r.state !== "ok" ? null : turnTo(r, event.delta, event.layout)
      // A split last page reads the chapter on its last part.
      if (to) return copy(r, { page: to.page, half: to.half, read: r.read || (to.page + spreadAt(r, to.page, event.layout) - 1 === last(r) && to.half >= partsAt(r, to.page, event.layout) - 1), edge: "" })
      // Reading on past the end saw the last page, even one a spread that
      // opened on the page before showed: the chapter is read.
      if (r.state === "ok" && event.delta > 0 && !event.chapter) r = copy(r, { read: true })
      var t = transition(r, dir, event.offline)
      if (r.state === "ok" && event.delta > 0 && stops(r, event.catchUp)) return copy(r, { transition: copy(t, { caughtUp: r.finished + 1 }), edge: "" })
      if (r.state === "ok" && showsTransition(t, event.always)) return copy(r, { transition: t, edge: "" })
      return onward(r, event.delta)
    case "continue":
      return caughtUp(r) ? onward(copy(r, { lifted: true }), 1) : r
    case "scroll":
      if (r.state !== "ok") return r
      // A last page shorter than half the view never reaches the middle.
      var shown = event.end ? last(r) : event.start ? 0 : Math.max(0, Math.min(last(r), event.page))
      // The transition page stays while the strip stays at its end.
      var stays = r.transition !== null && (r.transition.dir === "next" ? event.end : event.start)
      if (shown === r.page && (stays || !r.transition)) return r
      return copy(r, { page: shown, read: r.read || shown === last(r), edge: "", transition: stays ? r.transition : null })
    case "chapter":
      var i = r.index + event.delta
      if (i < 0) return copy(r, { edge: "first" })
      return i < r.chapters.length ? at(r, i, false) : copy(r, { edge: "last" })
    // The shift-pairs key: the pairs move by one page for this chapter, in
    // two-page view only. The page shown snaps to the spread that holds it.
    case "shift":
      if (r.state !== "ok" || !event.layout || !event.layout.dual) return r
      var flipped = !r.shifted
      return copy(r, { shifted: flipped, page: startOf(r, r.page, copy(event.layout, { shift: flipped })), half: 0, transition: null })
    case "goto":
      if (r.state !== "ok" || isNaN(event.page)) return r
      var g = Math.max(0, Math.min(last(r), event.page))
      return copy(r, { page: g, half: 0, read: r.read || g === last(r), edge: "", transition: null })
    case "mode":
      var own = event.own === undefined ? MODES[(MODES.indexOf(r.mode) + 1) % MODES.length] : event.own
      return copy(r, { own: own, mode: own || r.fallback, half: 0 })
    case "saving":
      return copy(r, { saved: { page: r.page, read: r.read } })
    case "save-failed":
      // A save of only the reading time leaves the page saved.
      if (event.body && event.body.lastPageRead === undefined) return r
      return event.chapterId === chapterId(r) ? copy(r, { saved: null }) : r
    case "chapters":
      var l = relist(event.chapters, chapterId(r))
      return copy(r, { chapters: l.chapters, index: l.index, transition: null })
    case "bookmarked":
      return copy(r, { chapters: r.chapters.map(function(c) { return c.id === event.chapterId ? copy(c, { bookmarked: event.bookmarked }) : c }) })
    case "retry":
      return r.state === "loading" || r.state === "ok" ? r : copy(r, { state: "loading", message: "", kind: "", retried: Model.failure(r), failedAt: 0 })
  }
  return r
}

// Reverts only the turn/scroll state changed by a speculative single tap when
// a fast double click arrives, preserving concurrent async updates (bookmark,
// saved read state, chapter relist).
function restoreTap(r, snap) {
  if (!r || !snap || r.state !== "ok") return r
  return copy(r, {
    page: snap.page,
    half: snap.half,
    read: snap.read,
    edge: snap.edge,
    transition: snap.transition
  })
}

// The read state to save, or null before the pages load (the server clamps
// lastPageRead to a page count it only knows then) or when nothing changed.
// isRead only ever turns on. t, now: the reading timer; its time not sent
// yet goes out too, alone when nothing else changed.
function savePayload(r, t, now) {
  if (r.state !== "ok" || r.incognito) return null
  var patch = {}
  // Setting lastPageRead also stamps lastReadAt, which is what puts the
  // chapter in the history; isRead alone does not.
  if (!r.saved || r.saved.page !== r.page || r.saved.read !== r.read) {
    patch.lastPageRead = r.page
    if (r.read) patch.isRead = true
  }
  var ms = t ? readMs(t, chapterId(r), now) : 0
  if (ms > 0) patch.readDurationDelta = ms
  if (!Object.keys(patch).length) return null
  return { route: "chapter.update", body: copy(patch, { ids: [chapterId(r)] }) }
}

// How long the chapter open has been read (#457), Mihon's
// chapterReadStartTime (ReaderViewModel.restartReadTimer, updateHistory).
// since: when the time not sent yet began, null while stopped. owed: ms by
// chapter id that core refused, for that chapter's next save. now: ms from
// any one clock.
//   "run"      { now } counting starts here; save what ran before first
//   "stop"     what was not sent is dropped
//   "sent"     { chapterId, now } readMs() went out
//   "refused"  { chapterId, ms } core answered with an error: nothing was
//              stored. A save with no answer may have been, so its time is
//              dropped, never sent twice.
var TIMER = { since: null, owed: {} }

function timer(t, event) {
  var owed = {}
  switch (event.type) {
    case "run":
      return copy(t, { since: event.now })
    case "stop":
      return copy(t, { since: null })
    case "sent":
      owed = copy(t.owed, {})
      delete owed[event.chapterId]
      return { since: t.since === null ? null : event.now, owed: owed }
    case "refused":
      if (!event.ms) return t
      owed[event.chapterId] = (t.owed[event.chapterId] || 0) + event.ms
      return copy(t, { owed: copy(t.owed, owed) })
  }
  return t
}

function readMs(t, chapterId, now) {
  return (t.since === null ? 0 : Math.max(0, now - t.since)) + (t.owed[chapterId] || 0)
}

// The tracker push due after savePayload()'s reply: only for the save that
// first marks the chapter read. Take it before "saving" records the save.
function trackPayload(r) {
  if (r.state !== "ok" || r.incognito || !r.read || r.wasRead || (r.saved && r.saved.read)) return null
  return Chapters.trackPayload([r.mangaId])
}

// Mihon's delete after reading: once the chapter open is read here, the
// chapter slots back in reading order may go (0: this one; -1: off), the
// rules of Downloads.autoDeletePayload permitting. Asked as the reader
// leaves the chapter, so its pages stay on disk while it shows. -> a
// chapter id, or null.
// Mihon's download ahead while reading: the next count unread chapters
// after the one open, in reading order, as Mihon's getNextChapters takes
// them; the caller queues those not on disk (Downloads.enqueuePayload).
// count: the downloadAhead setting, "0" for off.
// Mihon also waits until the chapter open and the next are downloaded and
// a quarter of the pages are read; this queues as the chapter opens.
function ahead(r, count) {
  // A download writes the chapter to disk, which incognito does not.
  if (r.incognito) return []
  return r.chapters.slice(r.index + 1).filter(function(c) { return !c.read }).slice(0, Number(count) || 0)
}

function deleteTarget(r, slots) {
  if (slots < 0 || r.state !== "ok" || r.incognito || !r.read || r.wasRead) return null
  var c = r.chapters[r.index - slots]
  return c ? c.id : null
}

// Mihon's top bar bookmark: b turns the chapter open's bookmark on or off.
function bookmarkPayload(r) {
  return Chapters.bookmarkPayload([r.chapters[r.index]])
}

function modePayload(r) {
  return { route: "meta.set", body: { metas: [{ scope: "manga", owner: r.mangaId, key: MODE_KEY, value: r.own }] } }
}

// What a reader key does: { turn: delta } | { scroll: part of the view } |
// null. atEnd, atStart: whether the page (paged) or the strip (webtoon) is
// at its bottom or top. A scroll key scrolls until that edge, then turns:
// a page taller than the view reads down first. In webtoon the turn leaves
// the chapter, since the page at either end is the first or the last.
// room: { left, right }, whether a page wider than the view can still
// scroll that way. Then h and l pan half a view first, as Mihon's
// navigate to pan does: -> { pan: part of the view width }.
function action(r, id, atEnd, atStart, room) {
  var side = { "reader.left": "left", "reader.right": "right" }[id]
  // On the transition page every key that reads on or back turns at once.
  if (r.transition) {
    var d = side ? (strip(r.mode) ? 0 : delta(r.mode, side)) : SCROLL[id] ? (SCROLL[id] > 0 ? 1 : -1) : 0
    return d ? { turn: d } : null
  }
  if (side && room && room[side] && !strip(r.mode)) return { pan: side === "left" ? -0.5 : 0.5 }
  if (side) return strip(r.mode) ? null : { turn: delta(r.mode, side) }
  if (!SCROLL[id]) return null
  if (PAGE_KEYS[id] && !strip(r.mode)) return { turn: PAGE_KEYS[id] }
  var forward = SCROLL[id] > 0
  if (!(forward ? atEnd : atStart)) return { scroll: SCROLL[id] }
  return strip(r.mode) ? { turn: forward ? 1 : -1, chapter: true } : { turn: forward ? 1 : -1 }
}

// Mihon's navigation layouts (#442): [left, top, right, bottom, zone] as
// parts of the view; the first zone that holds the click wins. "next" and
// "prev" read on and back; "left" and "right" turn as h and l do. What no
// zone holds opens Mihon's menu; Miharchy has none, so it does nothing.
var TAP_LAYOUTS = {
  l: [[0, 0.33, 0.33, 0.66, "prev"], [0, 0, 1, 0.33, "prev"], [0.66, 0.33, 1, 0.66, "next"], [0, 0.66, 1, 1, "next"]],
  kindle: [[0.33, 0.33, 1, 1, "next"], [0, 0.33, 0.33, 1, "prev"]],
  edge: [[0, 0, 0.33, 1, "next"], [0.33, 0.66, 0.66, 1, "prev"], [0.66, 0, 1, 1, "next"]],
  rightLeft: [[0, 0, 0.33, 1, "left"], [0.66, 0, 1, 1, "right"]],
  disabled: []
}

// next and prev scroll half a view before they turn, so a tall or zoomed
// page reads down first. The strip has no left or right: they scroll, as
// in Mihon's webtoon viewer.
var TAP_PAGED = { next: "reader.halfDown", prev: "reader.halfUp", left: "reader.left", right: "reader.right" }
var TAP_STRIP = { next: "reader.halfDown", prev: "reader.halfUp", left: "reader.halfUp", right: "reader.halfDown" }

// Where a click on the reader lands, as the key command it stands for,
// or null. x, y: the click; w, h: the reader's size; values: the Settings
// values, whose tap zone and invert rows for the mode's group (paged or
// the strip) pick the layout. Default is Mihon's: right and left for
// right to left and left to right, so the reading direction decides the
// turn as it does for h and l, and L for vertical and the strip.
// Inverting mirrors each zone and keeps what it does, as Mihon's does.
function tapZone(readingMode, x, y, w, h, values) {
  var v = values || {}
  var inStrip = strip(readingMode)
  var name = (inStrip ? v.tapZonesWebtoon : v.tapZonesPaged) || "default"
  if (name === "default") name = readingMode === "paged-rtl" || readingMode === "paged-ltr" ? "rightLeft" : "l"
  var invert = (inStrip ? v.tapInvertWebtoon : v.tapInvertPaged) || "none"
  var flipX = invert === "horizontal" || invert === "both"
  var flipY = invert === "vertical" || invert === "both"
  var fx = x / w
  var fy = y / h
  var zone = (TAP_LAYOUTS[name] || []).filter(function(z) {
    var left = flipX ? 1 - z[2] : z[0]
    var right = flipX ? 1 - z[0] : z[2]
    var top = flipY ? 1 - z[3] : z[1]
    var bottom = flipY ? 1 - z[1] : z[3]
    return fx >= left && fx < right && fy >= top && fy < bottom
  })[0]
  return zone ? (inStrip ? TAP_STRIP : TAP_PAGED)[zone[4]] : null
}

// 3x3 summary of the active tap-zone layout and inversion for the reader
// settings legend, computed from tapZone() so it always matches real clicks.
// Each cell carries { code: "N" | "P" | "·", kind: "next" | "prev" | "none" }.
function tapZoneGrid(readingMode, values) {
  var v = values || {}
  var inStrip = strip(readingMode)
  var layout = (inStrip ? v.tapZonesWebtoon : v.tapZonesPaged) || "default"
  var effective = layout === "default" ? (readingMode === "paged-rtl" || readingMode === "paged-ltr" ? "rightLeft" : "l") : layout
  var invert = (inStrip ? v.tapInvertWebtoon : v.tapInvertPaged) || "none"
  var centers = [1 / 6, 3 / 6, 5 / 6]
  var cells = []
  for (var r = 0; r < 3; r++) {
    for (var c = 0; c < 3; c++) {
      var id = tapZone(readingMode, centers[c] * 300, centers[r] * 300, 300, 300, v)
      var kind = "none"
      if (id === "reader.halfDown") kind = "next"
      else if (id === "reader.halfUp") kind = "prev"
      else if (id === "reader.left") kind = delta(readingMode, "left") > 0 ? "next" : "prev"
      else if (id === "reader.right") kind = delta(readingMode, "right") > 0 ? "next" : "prev"
      cells.push({ code: kind === "next" ? "N" : kind === "prev" ? "P" : "·", kind: kind })
    }
  }
  return { layout: layout, effective: effective, invert: invert, inStrip: inStrip, cells: cells }
}

// A paged wheel moves one notch (120 in Qt's angleDelta) at a time; a
// touchpad sends small deltas that add up. acc: the delta not used yet.
// Returns { steps, acc }: steps > 0 reads on, < 0 back.
function wheel(acc, dy) {
  var total = acc + dy
  var notches = total < 0 ? Math.ceil(total / 120) : Math.floor(total / 120)
  return { steps: -notches || 0, acc: total - notches * 120 }
}

// The go-to field's text -> a page index, NaN for no number.
function pageNumber(text) {
  return parseInt(String(text).trim(), 10) - 1
}

// How a paged page fits the view: the pageFit setting's values, as Mihon's
// image scale types. Stretch and smart fit are left out.
var FIT_LABELS = { screen: "fit screen", width: "fit width", height: "fit height", original: "original size" }

// fit: a pageFit value; page: the image's size so far (0 while it loads),
// read for its aspect, and for its size in original; view: the reader's.
// zoom: the zoom on top of the fit (ZOOMS), 1 when left out.
// -> the size shown, and the decode size: one side only, 0 for free, so
// the image keeps its own aspect and a guess made while it loads never
// sticks. A zoomed page decodes at its zoomed size, so it stays sharp.
function fit(mode, page, view, zoom) {
  var z = zoom || 1
  var known = page.width > 0 && page.height > 0
  var w = known ? page.width : 1
  var h = known ? page.height : 1.4
  var byWidth = view.width / w
  var byHeight = view.height / h
  if (mode === "original") return known ? { width: w * z, height: h * z, sourceWidth: 0, sourceHeight: 0 } : { width: view.width * z, height: view.width * h * z, sourceWidth: 0, sourceHeight: 0 }
  var side = mode === "width" || (mode !== "height" && byWidth <= byHeight) ? "width" : "height"
  var scale = (side === "width" ? byWidth : byHeight) * z
  return { width: w * scale, height: h * scale, sourceWidth: side === "width" ? view.width * z : 0, sourceHeight: side === "height" ? view.height * z : 0 }
}

// The zoom levels + and - step through in the paged modes, on top of the
// page fit; 0 goes back to 1. Double click toggles between 1 and 2, as in Mihon.
var ZOOMS = [1, 1.25, 1.5, 2, 3, 4]
var DOUBLE_CLICK_ZOOM = 2

function zoomStep(zoom, dir) {
  var i = Math.max(0, ZOOMS.indexOf(zoom))
  return ZOOMS[Math.max(0, Math.min(ZOOMS.length - 1, i + dir))]
}

function doubleClickZoom(zoom) {
  return zoom > 1 ? 1 : DOUBLE_CLICK_ZOOM
}

// Auto-scroll (a): the speeds + and - step through while it runs, the
// autoScrollSpeed setting's options as numbers.
var AUTO_SPEEDS = settingRow("autoScrollSpeed").options.map(function(o) { return Number(o.value) })

// What one auto-scroll tick does at speed, every interval ms: in the strip
// it moves scroll pixels, at 1x a view height in about 20 s; paged, it
// turns as Space does, at 1x every 8 s.
function autoPlan(readingMode, speed, viewHeight) {
  return strip(readingMode) ? { interval: 16, scroll: viewHeight * speed / 1250 } : { interval: Math.round(8000 / speed) }
}

function autoSpeedStep(speed, dir) {
  var i = Math.max(0, AUTO_SPEEDS.indexOf(speed))
  return AUTO_SPEEDS[Math.max(0, Math.min(AUTO_SPEEDS.length - 1, i + dir))]
}

// A scroll position along one axis kept inside the content: origin, the
// content's start; content and view, their sizes.
function within(pos, origin, content, view) {
  return Math.max(origin, Math.min(origin + Math.max(0, content - view), pos))
}

// Where a zoom moves the scroll position along one axis, so the spot at focal
// (default: middle of the view) stays under focal. before, after: the page's
// size; a page smaller than the view sits in its middle. The caller keeps the
// result within().
function zoomedAt(pos, view, before, after, focal) {
  if (!(before > 0) || !(after > 0)) return 0
  var f = typeof focal === "number" ? focal : view / 2
  var spot = (pos + f - Math.max(0, (view - before) / 2)) / before
  return spot * after + Math.max(0, (view - after) / 2) - f
}

// The webtoonWidth setting: a percent of the window's width (Mihon's side
// padding, the other way round).
function stripWidth(percent, windowWidth) {
  return Math.round(windowWidth * Number(percent) / 100)
}

// The value dir steps to from value in a choice row's options, stopping at
// either end.
function step(options, value, dir) {
  var values = options.map(function(o) { return o.value })
  return values[Math.max(0, Math.min(values.length - 1, values.indexOf(value) + dir))]
}

// The settings panel (s), Mihon's reader settings sheet, in tabs: the manga's
// own reading mode heads the first, then the Settings rows the reader reads,
// which apply to every manga. A later reader setting is one more key here.
var PANEL_TABS = [
  { label: "Reading", keys: ["autoScrollSpeed", "tapZonesPaged", "tapInvertPaged", "tapZonesWebtoon", "tapInvertWebtoon", "keepScreenOn", "alwaysShowChapterTransition", "preloadNextChapter", "skipRead", "skipFiltered", "skipDupe"] },
  { label: "Display", keys: ["pageFit", "dualPageView", "dualPageSplit", "dualPageInvert", "rotateWide", "rotateWideInvert", "splitTallImages", "cropBordersPaged", "webtoonWidth", "dualPageSplitWebtoon", "dualPageInvertWebtoon", "rotateWideWebtoon", "rotateWideInvertWebtoon", "cropBordersWebtoon", "showPageNumber", "readerTheme", "smartBackground"] },
  { label: "Filters", keys: ["autoLevels", "readerDim", "tintColor", "tintMode", "tintAlpha", "tintRed", "tintGreen", "tintBlue", "grayscale", "invertColors", "vibrance", "sharpen"] }
]
var PANEL_KEYS = [].concat.apply([], PANEL_TABS.map(function(t) { return t.keys }))

// The tab dir steps to from tab, stopping at either end.
function panelTab(tab, dir) {
  return Math.max(0, Math.min(PANEL_TABS.length - 1, tab + dir))
}

// The readerTheme setting -> the reader's background; themeColor for
// "theme". Gray is Mihon's ReaderGrayBackgroundColor. picked: the page's
// Smart background (Scan.background), "" or undefined for none; it takes
// the place of the theme and of the theme's choice alike.
function background(readerTheme, themeColor, picked) {
  if (picked) return picked
  return { black: "#000000", gray: "#202125", white: "#ffffff" }[readerTheme] || themeColor
}

// Mihon's color filter blend modes, in its order (ReaderPreferences
// .ColorFilterMode). look.frag takes the index + 1. Its Dodge / Lighten is
// Lighten and its Burn / Darken is Darken.
var BLEND_MODES = ["default", "multiply", "screen", "overlay", "lighten", "darken"]

// The Settings values -> how the reader draws over its pages (#441).
// dim: black's opacity; tint: "#AARRGGBB" for Qt, or "" for none (both are
// what two Rectangles draw while shader is false). shader: a pixel pass is
// needed (look.frag), with sat (1: as is, 0: gray), invert, gain (1 +
// brightness), rgba (the filter, 0 to 1 each) and mode (0 none, else
// BLEND_MODES from 1). All off is the default, and draws nothing.
function look(values) {
  var part = function(v, max) { return Math.max(0, Math.min(max, Number(v) / 100 || 0)) }
  // readerDim: Mihon's custom brightness with the sign turned: above 0 dims
  // (to 75%), below 0 brightens (to 100%).
  var bright = -Math.max(-1, Math.min(0.75, Number(values.readerDim) / 100 || 0)) || 0
  var alpha = Math.round(part(values.tintAlpha, 1) * 255)
  var hex = function(v) { var n = Math.max(0, Math.min(255, Math.round(Number(v) || 0))); return (n < 16 ? "0" : "") + n.toString(16) }
  var picked = values.tintColor === "custom" ? "#" + hex(values.tintRed) + hex(values.tintGreen) + hex(values.tintBlue) : values.tintColor
  var color = /^#[0-9a-f]{6}$/i.test(picked) && alpha ? picked.slice(1).toLowerCase() : ""
  var channel = function(i) { return color ? parseInt(color.substr(i, 2), 16) / 255 : 0 }
  var out = {
    dim: Math.max(0, -bright),
    tint: color ? "#" + hex(alpha) + color : "",
    grayscale: values.grayscale === true,
    invert: values.invertColors === true,
    vibrance: part(values.vibrance, 1),
    sharpen: part(values.sharpen, 1),
    gain: 1 + bright,
    rgba: [channel(0), channel(2), channel(4), color ? alpha / 255 : 0],
    mode: color ? Math.max(0, BLEND_MODES.indexOf(values.tintMode)) + 1 : 0
  }
  out.sat = out.grayscale ? 0 : 1 + out.vibrance
  out.shader = out.sat !== 1 || out.invert || out.gain > 1 || out.mode > 1
  return out
}

// A solid color under the look (the reader's background), as look.frag does
// it to a pixel, without the saturation and invert: Mihon's two apply to its
// viewer, not to the reader's background. rgb: [r, g, b], 0 to 1.
function lookColor(rgb, look) {
  return rgb.map(function(v, i) {
    var d = Math.max(0, Math.min(1, v * look.gain))
    var c = look.rgba[i], a = look.rgba[3]
    if (look.mode === 0) return d
    if (look.mode === 2) return d * c * a
    var b = look.mode === 1 ? c
      : look.mode === 3 ? d + c - d * c
      : look.mode === 4 ? (d <= 0.5 + 1 / 1024 ? 2 * d * c : 1 - 2 * (1 - d) * (1 - c))
      : look.mode === 5 ? Math.max(d, c)
      : Math.min(d, c)
    return d + (b - d) * a
  })
}

function settingRow(key) {
  return Settings.ROWS.filter(function(row) { return row.key === key })[0]
}

// Rows the panel offers as one-click chips, not only Enter's cycle.
var CHIP_KEYS = { readerDim: true, tintColor: true, tintMode: true, tintAlpha: true, tintRed: true, tintGreen: true, tintBlue: true, tapZonesPaged: true, tapInvertPaged: true, tapZonesWebtoon: true, tapInvertWebtoon: true }

// values: the Settings values; tab: an index of PANEL_TABS, the first when
// left out. -> [{ key, label, text, manga, options?, value? }],
// manga true for the row stored in the manga's meta; options/value set on
// the rows the panel renders as 1-click choices.
function panelRows(r, values, tab) {
  var modes = [{ value: "", label: "Default" }].concat(MODES.map(function(m) { return { value: m, label: MODE_LABELS[m] } }))
  var reading = { key: "readingMode", label: "Reading mode", text: r.own ? MODE_LABELS[r.mode] : "Default (" + MODE_LABELS[r.mode] + ")", manga: true, options: modes, value: r.own }
  return (tab ? [] : [reading]).concat(PANEL_TABS[tab || 0].keys.map(function(key) {
    var row = settingRow(key)
    var entry = { key: key, label: row.label, text: Settings.display(row, values[key]), manga: false }
    if (CHIP_KEYS[key]) {
      entry.options = row.options
      entry.value = values[key]
    }
    return entry
  }))
}

function slotOf(page) {
  return (page % SLOTS + SLOTS) % SLOTS
}

// What each image slot holds: { page, url }, url "" outside the chapter.
// A page keeps its slot while it stays in the window, so a turn loads one
// image and the rest stay decoded.
function slots(r) {
  var out = []
  for (var p = r.page - 2; p <= r.page + 3; p++) out[slotOf(p)] = { page: p, url: r.pages[p] || "" }
  return out
}

// The chapter the native page surface (ReaderView.pageSurface) draws in
// place of the pager's or the strip's images, in every mode: { chapter, count }, or
// null where the images draw. It fetches /api/page/<chapter>/<n> from core
// itself, so every page must be that URL on config's core. The same object
// while the pages and the core stay: a turn compares no URLs.
var nativeSeen = { pages: null, config: null, chapter: null }
function nativeChapter(r, config) {
  if (!r || r.state !== "ok" || !config) return null
  if (r.pages === nativeSeen.pages && config === nativeSeen.config) return nativeSeen.chapter
  var m = /\/api\/page\/(\d+)\/0(\/private)?$/.exec(r.pages[0])
  var chapter = m ? { chapter: Number(m[1]), count: r.pages.length } : null
  if (chapter && m[2]) chapter.incognito = true
  var base = m ? config.url + "/api/page/" + m[1] + "/" : ""
  for (var i = 0; chapter && i < r.pages.length; i++) if (r.pages[i] !== base + i + (m[2] || "")) chapter = null
  nativeSeen = { pages: r.pages, config: config, chapter: chapter }
  return chapter
}

// The first page laid out (items: spread()'s) that the native surface could
// not load, as the reader says it, or "". failed: why, by page.
function nativeProblem(failed, items) {
  for (var i = 0; i < items.length; i++) if (items[i].page in failed) return "Page " + (items[i].page + 1) + " did not load: " + failed[items[i].page] + ". r tries again"
  return ""
}

// Quitting the window waits for the saves and deletes in flight: a process
// that exits first can drop the request. event: "write" | "wrote" | "quit".
var EXIT = { quitting: false, writes: 0 }

function exit(s, event) {
  if (event === "quit") return s.quitting ? s : copy(s, { quitting: true })
  return copy(s, { writes: s.writes + (event === "write" ? 1 : -1) })
}

function canQuit(s) {
  return s.quitting && s.writes === 0
}

// fit, width: the pageFit and webtoonWidth settings; zoom: the page's,
// named only when it is on. auto: the auto-scroll speed, 0 while it is off;
// paused: p is held.
function indicator(r, fit, width, zoom, auto, paused) {
  if (r.state !== "ok") return ""
  var shape = strip(r.mode) ? width + "%" : FIT_LABELS[fit] + (zoom > 1 ? "   zoom " + Math.round(zoom * 100) + "%" : "")
  return (r.page + 1) + " / " + r.pages.length + "   " + MODE_LABELS[r.mode] + (shape ? "   " + shape : "") + (auto ? "   auto " + auto + "x" + (paused ? " paused" : "") : "") + (r.shifted && !strip(r.mode) ? "   pairs shifted" : "")
}

if (typeof module !== "undefined") {
  module.exports = {
    SLOTS: SLOTS,
    MODES: MODES,
    strip: strip,
    preload: preload,
    PANEL_TABS: PANEL_TABS,
    panelTab: panelTab,
    preloadedPage: preloadedPage,
    stripGap: stripGap,
    mode: mode,
    delta: delta,
    open: open,
    validName: validName,
    imageType: imageType,
    pageTarget: pageTarget,
    coverTarget: coverTarget,
    saveCommand: saveCommand,
    copyCommand: copyCommand,
    pageResult: pageResult,
    routeCommand: routeCommand,
    chapterId: chapterId,
    chapterName: chapterName,
    listPayload: listPayload,
    pagesPayload: pagesPayload,
    reduce: reduce,
    restoreTap: restoreTap,
    savePayload: savePayload,
    TIMER: TIMER,
    timer: timer,
    readMs: readMs,
    trackPayload: trackPayload,
    ahead: ahead,
    deleteTarget: deleteTarget,
    modePayload: modePayload,
    bookmarkPayload: bookmarkPayload,
    action: action,
    tapZone: tapZone,
    tapZoneGrid: tapZoneGrid,
    wheel: wheel,
    pageNumber: pageNumber,
    fit: fit,
    ZOOMS: ZOOMS,
    DOUBLE_CLICK_ZOOM: DOUBLE_CLICK_ZOOM,
    zoomStep: zoomStep,
    doubleClickZoom: doubleClickZoom,
    AUTO_SPEEDS: AUTO_SPEEDS,
    autoPlan: autoPlan,
    autoSpeedStep: autoSpeedStep,
    within: within,
    zoomedAt: zoomedAt,
    stripWidth: stripWidth,
    step: step,
    gap: gap,
    dual: dual,
    spreadAt: spreadAt,
    pairsAt: pairsAt,
    spreadStart: spreadStart,
    splits: splits,
    partsAt: partsAt,
    LAST: LAST,
    turnTo: turnTo,
    spread: spread,
    transition: transition,
    showsTransition: showsTransition,
    transitionLines: transitionLines,
    caughtUp: caughtUp,
    PANEL_KEYS: PANEL_KEYS,
    look: look,
    lookColor: lookColor,
    BLEND_MODES: BLEND_MODES,
    turnOf: turnOf,
    turnAt: turnAt,
    WIDE_OPS: WIDE_OPS,
    stripWide: stripWide,
    stripShape: stripShape,
    place: place,
    alone: alone,
    scanDue: scanDue,
    edgeQueued: edgeQueued,
    edgeLoad: edgeLoad,
    pickOf: pickOf,
    holdPick: holdPick,
    background: background,
    settingRow: settingRow,
    panelRows: panelRows,
    slotOf: slotOf,
    slots: slots,
    nativeChapter: nativeChapter,
    nativeProblem: nativeProblem,
    EXIT: EXIT,
    exit: exit,
    canQuit: canQuit,
    indicator: indicator
  }
}
