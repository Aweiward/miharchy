.pragma library

// Up next (GLOSSARY.md): the library manga a peek offers, each with its
// next chapter, in tiers. Core works it out from read state each time
// (route upNext.list, ADR 0010); nothing is stored. shell.qml peek() runs
// load() and opens the head of the list, or for the next key after().

// Up next on core. send(payload, done) is Session.send on core's config;
// downloadedOnly: the Downloaded only setting. done gets { state,
// message?, data }, data being [{ mangaId, chapterId, tier, title,
// chapter, page, pages, unread, update }], the head first. tier: 1 partly
// read, 2 close to caught up, 3 a fresh update. page: the next chapter's
// lastPageRead, pages its page count (0 when the server has none yet);
// unread: what the filters leave; update: the newest shown update's
// fetchedAt in seconds, 0 for none. The popup's reasons read these.
function load(send, downloadedOnly, done) {
  send({ route: "upNext.list", body: { downloadedOnly: downloadedOnly } }, function(reply) {
    done(reply.state === "ok" ? { state: "ok", data: reply.data.entries } : reply)
  })
}

// The next key's pick from load()'s list: the manga after mangaId (the reader's,
// null with the reader closed, which counts as the head) in order, the
// manga ids of Up next when the run of next presses began, wrapping from
// the last to the head. Opening a chapter moves its manga to the head of
// Up next, so a fresh list would only ever offer the previous one. A manga
// that left Up next since is skipped. A manga not in order gives the head
// of list; an empty list gives undefined.
function after(list, order, mangaId) {
  var i = mangaId === null ? 0 : order.indexOf(mangaId)
  if (i === -1) return list[0]
  for (var k = 1; k <= order.length; k++) {
    var id = order[(i + k) % order.length]
    var e = list.filter(function(x) { return x.mangaId === id })[0]
    if (e) return e
  }
  return list[0]
}

if (typeof module !== "undefined") {
  module.exports = {
    load: load,
    after: after
  }
}
