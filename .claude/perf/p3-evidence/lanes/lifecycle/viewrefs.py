#!/usr/bin/env python3
"""viewrefs.py: every reference to a view of window/Main.qml from outside that view's own block.

  viewrefs.py <window dir> [--ids a,b] [--lazy a,b] [--extra path ...] [--summary] [--self-test]

Views (default): each object in Main.qml whose type is a .qml file of the window dir and that has an id,
except the helpers in HELPERS. A reference is printed as

  file:line: id.member  [shape ctx]  guarded|unguarded

shape: call (id.m(...)), write (id.m = ...), deep (id.m.n), read (id.m), bare (id alone, e.g. passed on).
ctx:   binding (a QML property binding: a null view logs a TypeError and the binding gives undefined),
       handler / function (JS run on an event: a null view throws and the rest of the function never runs),
       module (a .js module reading the view through an argument, e.g. Overlays.js s.libraryView.scope),
       context (an unqualified name in another .qml file, found through the creation context),
       harness (bench and verify drivers spliced into Main.qml), doc (markdown; never fails the run).
Exit 1 when an unguarded reference (not doc) names an id in --lazy.

Text parsing only (no QML engine): see the report for what it cannot see.
"""
import os, re, sys

HELPERS = {"Theme", "HintBar"}
OPEN = re.compile(r"^\s*([A-Z]\w*)\s*\{\s*$")
ID = re.compile(r"^\s*id\s*:\s*(\w+)")
JS_OPEN = re.compile(r"\bfunction\b|^\s*on[A-Z]\w*\s*:|=>|^\s*(if|else|for|while|switch|case|try|catch)\b")


def strip(line, state):
    """line without comments and string contents; state carries an open /* comment across lines."""
    out, i, n, q = [], 0, len(line), None
    while i < n:
        c = line[i]
        if state["block"]:
            if line.startswith("*/", i):
                state["block"] = False
                i += 2
            else:
                i += 1
            continue
        if q:
            if c == "\\":
                i += 2
                continue
            if c == q:
                q = None
                out.append(c)
            i += 1
            continue
        if line.startswith("//", i):
            break
        if line.startswith("/*", i):
            state["block"] = True
            i += 2
            continue
        if c in "\"'`":
            q = c
        out.append(c)
        i += 1
    return "".join(out)


def read_lines(path):
    with open(path, encoding="utf-8") as f:
        raw = f.read().split("\n")
    st = {"block": False}
    return [strip(l, st) for l in raw]


def views(lines, window_dir):
    """{id: (type, first line, last line)} for the objects of Main.qml whose type is a window-dir .qml file."""
    found = {}
    for i, l in enumerate(lines):
        one = re.match(r"^\s*([A-Z]\w*)\s*\{\s*id\s*:\s*(\w+)[^{}]*\}\s*$", l)
        if one and one.group(1) not in HELPERS and os.path.exists(os.path.join(window_dir, one.group(1) + ".qml")):
            found[one.group(2)] = (one.group(1), i, i)
            continue
        m = OPEN.match(l)
        if not m or m.group(1) in HELPERS or not os.path.exists(os.path.join(window_dir, m.group(1) + ".qml")):
            continue
        depth, j, ident = 0, i, None
        while j < len(lines):
            depth += lines[j].count("{") - lines[j].count("}")
            if depth == 1 and ident is None and ID.match(lines[j]):
                ident = ID.match(lines[j]).group(1)
            if depth == 0:
                break
            j += 1
        if ident:
            found[ident] = (m.group(1), i, j)
    return found


def contexts(lines):
    """Per line, where it starts: "qml" (an object block), "function" (a named function's body) or "handler"."""
    stack, out = [], []
    for l in lines:
        top = stack[-1] if stack else "qml"
        out.append(top)
        if top != "qml":
            kind = top
        elif re.match(r"^\s*function\s+\w+", l):
            kind = "function"
        elif JS_OPEN.search(l):
            kind = "handler"
        else:
            kind = "qml"
        for ch in l:
            if ch == "{":
                stack.append(kind)
            elif ch == "}" and stack:
                stack.pop()
    return out


def line_ctx(start, l):
    if start != "qml":
        return start
    if re.match(r"^\s*on[A-Z]\w*\s*:", l):
        return "handler"
    if re.match(r"^\s*function\s+\w+", l):
        return "function"
    return "binding"


def shape(rest):
    m = re.match(r"\??\.(\w+)", rest)
    if not m:
        return "", "bare"
    member, after = m.group(1), rest[m.end():]
    if re.match(r"\s*\(", after):
        return member, "call"
    if re.match(r"\s*=(?!=)", after):
        return member, "write"
    if re.match(r"\??\.\w", after):
        return member, "deep"
    return member, "read"


def guarded(ident, line, pos, prior):
    before, after = line[:pos], line[pos + len(ident):]
    if after.startswith("?."):
        return True
    g = re.compile(r"((?<![\w.])%s\s*(&&|\?(?!\.)|[!=]==?\s*(null|undefined))|!!\s*%s\b(?!\.)|if\s*\(\s*%s\s*\)|typeof\s+%s\b(?!\.))" % ((re.escape(ident),) * 4))
    if g.search(before):
        return True
    early = re.compile(r"if\s*\(\s*(!\s*%s|(?<![\w.])%s\s*===?\s*null)\s*\)\s*return" % (re.escape(ident), re.escape(ident)))
    return any(early.search(p) for p in prior)


def declares(lines, ident):
    d = re.compile(r"(\bproperty\s+[\w<>]+\s+%s\b|^\s*id\s*:\s*%s\b|\b(var|let|const)\s+%s\b|function\s*\w*\s*\([^)]*\b%s\b)" % ((re.escape(ident),) * 4))
    return any(d.search(l) for l in lines)


def scan(window_dir, ids=None, extras=()):
    """-> views, ids, refs; a ref is (path, line, id, member, shape, where, ctx, guarded)."""
    main = os.path.join(window_dir, "Main.qml")
    mlines = read_lines(main)
    vs = views(mlines, window_dir)
    ids = ids or sorted(vs)
    refs = []

    def walk(path, lines, where, skip=None, only=None):
        ctxs = contexts(lines)
        fn_start, aliases = 0, {}
        for n, l in enumerate(lines):
            if re.search(r"\bfunction\b", l) or re.match(r"^\s*on[A-Z]\w*\s*:", l) or ctxs[n] == "qml":
                fn_start, aliases = n, {}
            if re.match(r"^\s*id\s*:", l):
                continue
            for ident in (only or (passed if where == "module" else ids)):
                if skip and ident in skip and skip[ident][1] <= n <= skip[ident][2]:
                    continue
                if ident not in l and not any(a in l for a, t in aliases.items() if t == ident):  # fast path
                    continue
                pats = [r"(?<![\w.])%s\b" % re.escape(ident)]
                if where == "module":
                    # s.libraryView.scope, and a local alias: var m = s.mangaDetail; m.dupesOpen
                    pats = [r"(?<=\w\.)\b%s\b" % re.escape(ident)] + [r"(?<![\w.])%s\b" % re.escape(a) for a, t in aliases.items() if t == ident]
                for pat in pats:
                    for m in re.finditer(pat, l):
                        if where != "module" and re.match(r"\s*:", l[m.end():]) and not re.search(r"\?\s*$", l[:m.start()]):
                            continue  # a key or a property name: { reader: reader } counts its value once
                        member, sh = shape(l[m.end():])
                        if where == "doc" and sh == "bare":
                            continue  # prose: "the reader" is no reference
                        if sh == "bare" and (re.search(r"(!|\bif\s*\(|typeof)\s*$", l[:m.start()]) or re.match(r"\s*(&&|\|\||\?(?!\.)|[!=]==?\s*(null|undefined))", l[m.end():])):
                            continue  # the null check itself: if (foo), !foo, foo && ..., foo ? a : b
                        ctx = line_ctx(ctxs[n], l) if where in ("main", "harness") else where
                        g = guarded(m.group(0), l, m.start(), lines[fn_start:n] if ctx != "binding" else [])
                        if where == "harness" and ctx == "binding":
                            ctx = "function"  # a driver file is JS from its first line
                        refs.append((path, n + 1, passed.get(ident, ident) if where == "module" else ident, member, sh, where, ctx, g))
            if where == "module":
                for a, target in re.findall(r"\b(?:var|let|const)\s+(\w+)\s*=\s*\w+\.(\w+)\s*(?:;|$)", l):
                    if target in passed:
                        aliases[a] = target

    # The views Main.qml hands to a module inside an object: Overlays.top({ reader: reader, ... }) -> key: id.
    passed = {}
    for l in mlines:
        for key, val in re.findall(r"[{,]\s*(\w+)\s*:\s*(\w+)\s*(?=[,}])", l):
            if val in ids:
                passed[key] = val

    walk(main, mlines, "main", vs)
    for f in sorted(os.listdir(window_dir)):
        p = os.path.join(window_dir, f)
        if f == "Main.qml" or not os.path.isfile(p):
            continue
        if f.endswith(".js"):
            walk(p, read_lines(p), "module")
        elif f.endswith(".qml"):
            # A name the file declares itself (ReaderView's property reader, Theme's palette) is its own.
            lines = read_lines(p)
            rest = [i for i in ids if not declares(lines, i)]
            if rest:
                walk(p, lines, "context", only=rest)
    for e in extras:
        files = [os.path.join(e, f) for f in sorted(os.listdir(e))] if os.path.isdir(e) else [e]
        for p in files:
            if p.endswith(".md"):
                # Prose and drive snippets alike: names in backticks count, so a doc names what a drive reads.
                walk(p, [re.sub(r"[`*]", " ", x) for x in open(p, encoding="utf-8").read().split("\n")], "doc")
            elif p.endswith((".js", ".part", ".qml")):
                walk(p, read_lines(p), "harness")
    return vs, ids, refs


def main(argv):
    args, ids, lazy, extras, summary = [], None, [], [], False
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--ids", "--lazy", "--extra"):
            v = argv[i + 1]
            i += 1
            if a == "--ids":
                ids = v.split(",")
            elif a == "--lazy":
                lazy = v.split(",")
            else:
                extras.append(v)
        elif a == "--summary":
            summary = True
        elif a == "--self-test":
            return self_test()
        else:
            args.append(a)
        i += 1
    if len(args) != 1:
        print(__doc__, file=sys.stderr)
        return 2
    wd = os.path.abspath(args[0])
    vs, ids, refs = scan(wd, ids, extras)
    base = os.path.dirname(wd)
    if not summary:
        for p, n, ident, member, sh, where, ctx, g in refs:
            print("%s:%d: %s%s  [%s %s]  %s" % (os.path.relpath(p, base), n, ident, "." + member if member else "", sh, ctx, "guarded" if g else "unguarded"))
    print("# views: %d (%s)" % (len(vs), ", ".join("%s=%s" % (k, vs[k][0]) for k in sorted(vs))))
    cols = ["binding", "handler", "function", "module", "context", "harness", "doc"]
    print("# %-15s %4s %4s %4s %4s | %s | %s" % ("id", "all", "code", "ung", "main", " ".join("%4s" % c[:4] for c in cols), "call write deep read bare"))
    for ident in ids:
        rs = [r for r in refs if r[2] == ident]
        code = [r for r in rs if r[5] != "doc"]
        print("# %-15s %4d %4d %4d %4d | %s | %4d %5d %4d %4d %4d" % (ident, len(rs), len(code), sum(1 for r in code if not r[7]), sum(1 for r in rs if r[5] == "main"),
              " ".join("%4d" % sum(1 for r in rs if (r[6] if r[5] == "main" else r[5]) == c) for c in cols),
              *[sum(1 for r in code if r[4] == k) for k in ("call", "write", "deep", "read", "bare")]))
    code = [r for r in refs if r[5] != "doc"]
    by = lambda w: sum(1 for r in refs if r[5] == w)
    print("# total %d: Main.qml %d, modules %d, other qml %d, harness %d, doc %d; code refs unguarded %d of %d" % (
        len(refs), by("main"), by("module"), by("context"), by("harness"), by("doc"), sum(1 for r in code if not r[7]), len(code)))
    bad = [r for r in code if r[2] in lazy and not r[7]]
    if lazy:
        print("# lazy %s: %d unguarded" % (",".join(lazy), len(bad)))
    return 1 if bad else 0


def self_test():
    import tempfile
    d = tempfile.mkdtemp()
    open(os.path.join(d, "FooView.qml"), "w").write("Item {\n  property var foo: null\n  function f() { return foo.x }\n}\n")
    open(os.path.join(d, "BarView.qml"), "w").write("Item {\n  function g() { return foo.y }\n}\n")
    open(os.path.join(d, "Over.js"), "w").write("function top(s) {\n  var m = s.foo\n  return s.foo.open && m.hint\n}\n")
    open(os.path.join(d, "Main.qml"), "w").write("\n".join([
        "Scope {",
        "  id: root",
        "  readonly property var o: Over.top({ foo: foo })",
        "  function a() {",
        "    foo.run(\"foo.x\")",
        "    if (foo) foo.y = 1",
        "    // foo.z()",
        "  }",
        "  function b() {",
        "    if (!foo) return",
        "    return foo.a.b",
        "  }",
        "  FooView {",
        "    id: foo",
        "    onKey: foo.q()",
        "  }",
        "  Item {",
        "    visible: foo.open",
        "    onX: foo.close()",
        "  }",
        "  BarView { id: bar }",
        "}"]) + "\n")
    vs, ids, refs = scan(d)
    assert ids == ["bar", "foo"], ids
    got = [(os.path.basename(p), n, member, sh, ctx, g) for p, n, i, member, sh, where, ctx, g in refs]
    want = [("Main.qml", 3, "", "bare", "binding", False),     # passed on to a module
            ("Main.qml", 5, "run", "call", "function", False),  # the string "foo.x" and the comment are not refs
            ("Main.qml", 6, "y", "write", "function", True),    # if (foo) guards it
            ("Main.qml", 11, "a", "deep", "function", True),    # an early return guards it
            ("Main.qml", 18, "open", "read", "binding", False),
            ("Main.qml", 19, "close", "call", "handler", False),  # foo's own block (line 15) is left out
            ("BarView.qml", 2, "y", "read", "context", False),  # FooView declares foo itself: not a ref
            ("Over.js", 2, "", "bare", "module", False),
            ("Over.js", 3, "open", "read", "module", False),
            ("Over.js", 3, "hint", "read", "module", False)]
    assert got == want, "\n".join(map(str, got))
    assert set(vs) == {"foo", "bar"}
    print("self-test ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
