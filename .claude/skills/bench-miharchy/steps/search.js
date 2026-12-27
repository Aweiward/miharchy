  // The library search in the window's own engine. The fixture's descriptions are 16 characters, too short to cost
  // anything, so every manga gets a generated one of real length and some notes. Two sets of text: "few" draws from
  // forty words, so almost every manga holds every run of letters and the index cannot narrow; "many" draws from 6,000
  // words with natural frequencies (Zipf), as real descriptions do.
  var WORDS = ["the", "of", "and", "a", "to", "in", "his", "her", "who", "world", "one", "boy", "girl", "school", "magic", "sword", "after", "life", "with", "from", "kingdom", "demon", "story", "find", "power", "must", "together", "revenge", "city", "friend", "mysterious", "ordinary", "suddenly", "reincarnated", "adventure", "battle", "secret", "love", "years", "family"]
  var QUERIES = {
    simple: "magic",
    complex: "(genre:action || genre:drama) -source:comick unread>3 title:a",
    nohit: "zzzzqqq",
    nested: "desc:\"the sword\" || notes:revenge -genre:horror total>=1 added>=2020-01-01",
    worst: "-description:ingthe -notes:xyzzy"
  }
  // A tree from before Mihon's grammar has no matches() and no texts: there the old predicate and the keystrokes are
  // timed, so both sides of a comparison come from this one step.
  var old = typeof libraryView.matches !== "function"
  var tool = Qt.createQmlObject(old
    ? 'import QtQml; import "Library.js" as L; QtObject { function find(manga, q) { return manga.filter(L.searchTest(L.parseSearch(q))) } }'
    : 'import QtQml; import "Search.js" as S; QtObject { function find(index, q) { return S.find(index, q) } }', root)
  var find = function(q) { return old ? tool.find(root.connection.manga, q) : libraryView.matches(q) }
  var seed = 11
  var rnd = function(n) { seed = (Math.imul(seed, 48271) >>> 0) % 2147483647; return seed % n }
  // "many": the function words first, then made-up words with the content words among them at their own ranks.
  var vocabulary = (function() {
    var letters = "eeeeeeeeeeeetttttttttaaaaaaaaooooooooiiiiiiinnnnnnnsssssshhhhhhrrrrrrddddllllcccuuummmwwfffggyyppbbvkjxqz"
    var out = WORDS.slice(0, 9)
    while (out.length < 6000) {
      var w = ""
      for (var k = 3 + rnd(8); k > 0; k--) w += letters[rnd(letters.length)]
      out.push(w)
    }
    for (var i = 9; i < WORDS.length; i++) out[40 + (i - 9) * 8] = WORDS[i]
    return out
  })()
  var word = {
    few: function() { return WORDS[rnd(WORDS.length)] },
    // Rank n about as often as 1/n.
    many: function() { return vocabulary[Math.floor(Math.pow(vocabulary.length, rnd(100000) / 100000)) - 1] }
  }
  var sentence = function(kind, n) { var out = []; for (var i = 0; i < n; i++) out.push(word[kind]()); return out.join(" ") }
  var time = function(fn) { var a = B.now(); fn(); return B.now() - a }
  // The longest the GUI thread went without running a 1 ms timer: the stall a key would have waited.
  var last = 0, stall = 0
  var beat = Qt.createQmlObject("import QtQuick; Timer { interval: 1; repeat: true }", root)
  beat.triggered.connect(function() { var t = B.now(); if (last) stall = Math.max(stall, t - last); last = t })
  var watch = function() { last = B.now(); stall = 0; beat.start() }
  var poll = function(test, cb) { if (test()) cb(); else B.later(5, function() { poll(test, cb) }) }
  // eval: one query to the manga it finds, 300 times; find: the engine's part of it alone. All of those first, then
  // keystroke: the query box changing to the rows changing.
  var measure = function(out) {
    out.eval = {}
    out.find = {}
    out.keystroke = {}
    Object.keys(QUERIES).forEach(function(name) {
      var q = QUERIES[name], t = [], n = 0
      for (var k = 0; k < 10; k++) find(q)
      for (k = 0; k < 300; k++) t.push(time(function() { n = find(q).length }))
      out.eval[name] = B.stats(t)
      out.eval[name].hits = n
      if (old) return
      t = []
      for (k = 0; k < 300; k++) t.push(time(function() { tool.find(libraryView.indexed.index, q) }))
      out.find[name] = B.stats(t)
    })
    Object.keys(QUERIES).forEach(function(name) {
      var q = QUERIES[name], rows = []
      for (var k = 0; k < 20; k++) {
        libraryView.reduce({ type: "query", query: "" })
        rows.push(time(function() { libraryView.reduce({ type: "query", query: q }) }))
      }
      out.keystroke[name] = B.stats(rows)
      out.keystroke[name].shown = libraryView.manga.length
      libraryView.reduce({ type: "query", query: "" })
    })
  }
  // The manga whose text holds every three letters of term, against those that hold term: what the index cannot spare.
  var narrowing = function(texts, term) {
    var runs = [], holds = 0, all = 0
    for (var i = 0; i + 3 <= term.length; i++) runs.push(term.slice(i, i + 3))
    Object.keys(texts).forEach(function(id) {
      var d = texts[id].description
      if (runs.every(function(r) { return d.indexOf(r) !== -1 })) all++
      if (d.indexOf(term) !== -1) holds++
    })
    return { term: term, everyRun: all, holdsIt: holds }
  }
  // Give the view this set of texts, build its index between frames, then measure over it.
  var over = function(kind, out, cb) {
    var manga = root.connection.manga, texts = {}, chars = 0
    for (var i = 0; i < manga.length; i++) {
      var d = sentence(kind, 20 + rnd(220))
      chars += d.length
      texts[manga[i].id] = { id: manga[i].id, description: d, notes: rnd(10) ? "" : sentence(kind, 3), nextUpdate: null, fetchInterval: 0 }
    }
    out.descriptionChars = Math.round(chars / manga.length)
    out.narrowing = [narrowing(texts, "magic"), narrowing(texts, "the sword")]
    libraryView.texts = texts
    out.buildIndexMs = time(function() { libraryView.searchIndex() })
    var filling = B.now()
    watch()
    poll(function() { return libraryView.indexed.index.grammed === manga.length }, function() {
      out.gramsMs = B.now() - filling
      out.gramsStallMs = stall
      beat.stop()
      var index = libraryView.indexed.index
      out.indexRows = index.used
      out.indexBytes = index.rows.byteLength + index.rowOf.byteLength + Object.keys(index.wide).length * index.size * 4
      measure(out)
      cb()
    })
  }
  return [[0, function() {
    B.hook()
    B.until(function() { return root.view === "library" && libraryView.manga && libraryView.manga.length > 0 && root.connection.state === "ok" }, 30000, function() {
      B.later(1500, function() {
        var out = { manga: root.connection.manga.length }
        if (old) {
          measure(out)
          B.result("search", out)
          return done()
        }
        var asked = B.now()
        watch()
        libraryView.fetchTexts()
        poll(function() { return libraryView.textsReady }, function() {
          out.fetchTextsMs = B.now() - asked
          out.fetchStallMs = stall
          beat.stop()
          out.few = {}
          out.many = {}
          over("few", out.few, function() {
            over("many", out.many, function() {
              B.result("search", out)
              done()
            })
          })
        })
      })
    })
  }]]
