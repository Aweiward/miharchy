#!/usr/bin/env python3
"""seed.py <install|A|read-4d|B|read-2d|C|D|finish|phone>: build the copyright-safe showcase library
on the verify run's scratch miharchy-core, using ShowcaseSources.java and the built-in Local source.

Never connects to MangaDex or any external network.
Every Updates fetch date and History read date comes from real miharchy-core API calls on shifted clocks
(start-at -5d, -4d, -3d, -2d, -1d, 0). No database dates are ever edited by hand.
"""
import json, os, shutil, subprocess, sys, tempfile, time, urllib.error, urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
RUN = Path(os.environ.get("MIHARCHY_VERIFY_DIR") or sys.exit("set MIHARCHY_VERIFY_DIR (see site/tools/README.md)"))
ASSETS = RUN / "assets"
CORE_DATA = RUN / "core" / "data"

SOURCES = [
    ("miharchy.showcase.en.opencomics", "Open Comics Archive", "en", "ShowcaseSources", "open-comics-archive.png"),
    ("miharchy.showcase.en.freeculture", "Free Culture Press", "en", "ShowcaseSources$FreeCulture", "free-culture-press.png"),
    ("miharchy.showcase.en.pdvault", "Public Domain Vault", "en", "ShowcaseSources$PublicDomain", "public-domain-vault.png"),
    ("miharchy.showcase.pt-BR.quadrinhos", "Quadrinhos Livres", "pt-BR", "ShowcaseSources$QuadrinhosLivres", "quadrinhos-livres.png"),
]

SOURCE_IDS = {
    "open-comics-archive": "8001",
    "free-culture-press": "8002",
    "public-domain-vault": "8003",
    "quadrinhos-livres": "8004",
    "local": "0",
}


def api(route, body=None):
    cfg = json.loads((RUN / "core" / "core.json").read_text(encoding="utf-8"))
    req = urllib.request.Request(
        cfg["url"] + "/api/" + route,
        json.dumps(body or {}).encode("utf-8"),
        {"content-type": "application/json", "authorization": "Bearer " + cfg["secret"]},
    )
    try:
        with urllib.request.urlopen(req, timeout=180) as r:
            return json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{route}: {e.read().decode('utf-8', errors='replace')}")


def mark(ids, patch):
    if ids:
        api("chapter.update", {"ids": ids, **patch})


def manifest():
    p = ASSETS / "manifest.json"
    if not p.exists():
        sys.exit(f"missing {p}: run fetch-assets.py first")
    return json.loads(p.read_text(encoding="utf-8"))


def set_stage(stage_char):
    (ASSETS / "stage").write_text(stage_char, encoding="utf-8")


def install_ext():
    """Compile & sign ShowcaseSources.java jars into $RUN/core/data/extensions/ and copy Local manga."""
    manifest()
    lib = REPO / "core" / "server" / "build" / "install" / "miharchy-core" / "lib"
    if not lib.is_dir():
        sys.exit(f"missing core build at {lib}; build core first or run core.sh start")

    ext_dir = CORE_DATA / "extensions"
    ext_dir.mkdir(parents=True, exist_ok=True)
    # Remove any old extension jars
    for old in ext_dir.glob("miharchy.showcase.*"):
        old.unlink()

    with tempfile.TemporaryDirectory() as td:
        work = Path(td)
        classes = work / "classes"
        classes.mkdir()
        subprocess.run(
            ["javac", "-proc:none", "-cp", f"{lib}/*", "-d", str(classes), str(HERE / "ShowcaseSources.java")],
            check=True,
        )
        ks = work / "k.p12"
        subprocess.run(
            ["keytool", "-genkeypair", "-keystore", str(ks), "-storetype", "PKCS12",
             "-storepass", "secret", "-alias", "k", "-keyalg", "RSA", "-dname", "CN=showcase", "-validity", "3650"],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        cert_der = subprocess.check_output(
            ["keytool", "-exportcert", "-keystore", str(ks), "-storepass", "secret", "-alias", "k"],
            stderr=subprocess.DEVNULL,
        )
        import hashlib
        key_sha = hashlib.sha256(cert_der).hexdigest()
        index_url = "https://127.0.0.1:45919/index.json"

        for pkg, name, lang, cls, icon_file in SOURCES:
            jar_name = f"{pkg}-1.jar"
            mdir = work / f"m_{pkg}"
            mdir.mkdir()
            (mdir / "AndroidManifest.xml").write_text(
                f'<manifest package="{pkg}"><meta-data android:name="tachiyomi.extension.class" android:value="miharchy.showcase.{cls}"/></manifest>',
                encoding="utf-8",
            )
            jar_path = work / jar_name
            subprocess.run(
                ["jar", "cfM", str(jar_path), "-C", str(mdir), "AndroidManifest.xml", "-C", str(classes), "."],
                check=True,
            )
            subprocess.run(
                ["jarsigner", "-keystore", str(ks), "-storepass", "secret", str(jar_path), "k"],
                check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )
            shutil.copyfile(jar_path, ext_dir / jar_name)
            icon_path = (ASSETS / "icons" / icon_file).resolve()
            meta = {
                "pkgName": pkg,
                "name": name,
                "lang": lang,
                "versionName": "1.0.0",
                "versionCode": 1,
                "contentWarning": "SAFE",
                "iconUrl": f"file://{icon_path}",
                "indexUrl": index_url,
                "signingKey": key_sha,
                "jar": jar_name,
            }
            (ext_dir / f"{pkg}.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")

    # Copy built-in Local source manga into $RUN/core/data/local/
    local_src = ASSETS / "local"
    local_dst = CORE_DATA / "local"
    if local_dst.exists():
        shutil.rmtree(local_dst)
    if local_src.is_dir():
        shutil.copytree(local_src, local_dst)

    # Pin upload-date anchor to real current time (ms) and start at stage A
    (ASSETS / "anchor_ms").write_text(str(int(time.time() * 1000)), encoding="utf-8")
    set_stage("A")
    print(f"installed {len(SOURCES)} showcase extensions and {len(list(local_dst.iterdir()))} local manga into {CORE_DATA}", flush=True)


def library_by_title():
    return {m["title"]: m for m in api("library.list")["mangas"]}


def chapters_of(manga_id):
    chs = api("chapter.list", {"mangaIds": [manga_id]})["chapters"]
    chs.sort(key=lambda c: float(c.get("chapterNumber", 0)))
    return chs


def stage_a():
    """Stage A (-5d): add all 20 library titles, refresh stage-A chapters, set categories/modes/notes,
    and record initial day -5d reads so Reading Card builds a multi-day streak."""
    set_stage("A")
    mf = manifest()
    # Disable skip filters so pressing 'u' in Updates checks every library manga cleanly.
    api("settings.set", {"settings": {
        "excludeUnreadChapters": False,
        "excludeNotStarted": False,
        "excludeCompleted": False,
        "excludeOutsideReleasePeriod": False,
    }})
    # Enable Portuguese alongside English, pin Open Comics Archive, sort Library by Last read
    # (keeps Pepper&Carrot, Wuffle, First Woman in row 1 so Up next stays visible), and set webtoon width.
    api("meta.set", {"metas": [
        {"scope": "global", "owner": 0, "key": "miharchy.enabledLanguages", "value": json.dumps(["en", "pt-BR", "all"])},
        {"scope": "global", "owner": 0, "key": "miharchy.pinnedSources", "value": json.dumps(["8001"])},
        {"scope": "global", "owner": 0, "key": "miharchy.librarySort", "value": "lastRead"},
        {"scope": "global", "owner": 0, "key": "miharchy.librarySortDirection", "value": "desc"},
        {"scope": "global", "owner": 0, "key": "miharchy.webtoonWidth", "value": "40"},
    ]})

    cats = {c["name"]: c["id"] for c in api("category.list")["categories"]}
    for c in ("Reading", "Webtoon", "Plan to read"):
        if c not in cats:
            cats[c] = api("category.create", {"name": c})["category"]["id"]

    # Fetch each source's popular listing once to create manga rows, then add inLibrary titles.
    by_source = {}
    for src_slug, sid in SOURCE_IDS.items():
        res = api("source.popular", {"source": sid, "page": 1})
        by_source[src_slug] = {m["title"]: m for m in res["mangas"]}

    picked = []
    for t in mf["titles"]:
        if not t["inLibrary"]:
            continue
        m = by_source[t["source"]].get(t["title"])
        if not m:
            raise RuntimeError(f"title not found in source {t['source']}: {t['title']}")
        api("manga.update", {"ids": [m["id"]], "inLibrary": True})
        picked.append((t, m))
        print("in library", m["id"], t["title"], flush=True)

    # Wait 2 s so fetchedAt > inLibraryAt (genuine Updates rows for day -5d).
    time.sleep(2)

    for t, m in picked:
        chs = api("manga.refresh", {"id": m["id"]})["chapters"]
        api("manga.update", {"ids": [m["id"]], "addToCategories": [cats[t["category"]]]})
        metas = []
        if t.get("readingMode"):
            metas.append({"scope": "manga", "owner": m["id"], "key": "miharchy.readingMode", "value": t["readingMode"]})
        if t.get("notes"):
            metas.append({"scope": "manga", "owner": m["id"], "key": "miharchy.notes", "value": t["notes"]})
        if metas:
            api("meta.set", {"metas": metas})
        print("refreshed A:", m["id"], t["title"], len(chs), "chapters", flush=True)

    # Mark older chapters read so library unread counts look realistic and day -5d gets History reads.
    lib = library_by_title()
    # Pepper&Carrot: mark ep01..ep33 read (no lastPageRead so no clutter), then read ep34 with lastPageRead for -5d History!
    pc_chs = chapters_of(lib["Pepper&Carrot"]["id"])
    mark([c["id"] for c in pc_chs if c["chapterNumber"] <= 33], {"isRead": True})
    ep34 = next(c for c in pc_chs if int(c["chapterNumber"]) == 34)
    mark([ep34["id"]], {"isRead": True, "lastPageRead": 6})

    # Wuffle: mark ch 1..2 read on -5d
    wuf_chs = chapters_of(lib["Wuffle"]["id"])
    mark([c["id"] for c in wuf_chs if c["chapterNumber"] <= 1], {"isRead": True})
    wuf2 = next(c for c in wuf_chs if int(c["chapterNumber"]) == 2)
    mark([wuf2["id"]], {"isRead": True, "lastPageRead": 8})

    # MiniFantasyTheater: mark vol 1..3 read
    mft_chs = chapters_of(lib["MiniFantasyTheater"]["id"])
    mark([c["id"] for c in mft_chs], {"isRead": True})

    # Astrobiology: mark issues 1..6 read (issue 7 lands in stage B, 8..9 in stage C)
    ast_chs = chapters_of(lib["Astrobiology: Search for Life"]["id"])
    mark([c["id"] for c in ast_chs if c["chapterNumber"] <= 6], {"isRead": True})

    # Mimi & Eunice: mark Strips 1-10 read (Strips 11-20 lands in stage B)
    me_chs = chapters_of(lib["Mimi & Eunice"]["id"])
    mark([c["id"] for c in me_chs], {"isRead": True})

    # Adventures Into the Unknown: mark #1 read, keep #2 unread (5d update!)
    ait_chs = chapters_of(lib["Adventures Into the Unknown"]["id"])
    mark([c["id"] for c in ait_chs if c["chapterNumber"] <= 1], {"isRead": True})

    # Jumbo Comics: mark #82 read, keep #105 unread (5d update!)
    jmb_chs = chapters_of(lib["Jumbo Comics"]["id"])
    mark([c["id"] for c in jmb_chs if c["chapterNumber"] < 100], {"isRead": True})

    # First Woman: read Issue 1 on -5d (puts First Woman in History & Reading Card!)
    fw_chs = chapters_of(lib["First Woman"]["id"])
    mark([fw_chs[0]["id"]], {"isRead": True, "lastPageRead": 43})

    print("stage A complete", flush=True)


def read_day(which):
    """Record a genuine chapter read on an intermediate shifted day (-4d or -2d) for streak continuity."""
    lib = library_by_title()
    if which == "read-4d":
        pc_chs = chapters_of(lib["Pepper&Carrot"]["id"])
        ep35 = next(c for c in pc_chs if int(c["chapterNumber"]) == 35)
        mark([ep35["id"]], {"isRead": True, "lastPageRead": 12})
        print("read -4d: Pepper&Carrot Ep. 35", flush=True)
    elif which == "read-2d":
        pc_chs = chapters_of(lib["Pepper&Carrot"]["id"])
        ep36 = next(c for c in pc_chs if int(c["chapterNumber"]) == 36)
        mark([ep36["id"]], {"isRead": True, "lastPageRead": 15})
        print("read -2d: Pepper&Carrot Ep. 36", flush=True)


def stage_b():
    """Stage B (-3d): refresh titles with stage-B releases -> genuine -3d Updates group."""
    set_stage("B")
    lib = library_by_title()
    for title in ("MiniFantasyTheater", "Mimi & Eunice", "Astrobiology: Search for Life"):
        chs = api("manga.refresh", {"id": lib[title]["id"]})["chapters"]
        print("refreshed B:", title, len(chs), "chapters", flush=True)
    # Read Wuffle ch 3 on -3d
    wuf_chs = chapters_of(lib["Wuffle"]["id"])
    wuf3 = next(c for c in wuf_chs if int(c["chapterNumber"]) == 3)
    mark([wuf3["id"]], {"isRead": True, "lastPageRead": 10})
    print("stage B complete", flush=True)


def stage_c():
    """Stage C (-1d / Yesterday): refresh titles with stage-C releases -> genuine Yesterday Updates group."""
    set_stage("C")
    lib = library_by_title()
    for title in ("First Woman", "Astrobiology: Search for Life", "Adventures Into the Unknown"):
        chs = api("manga.refresh", {"id": lib[title]["id"]})["chapters"]
        print("refreshed C:", title, len(chs), "chapters", flush=True)
    # Read Wuffle ch 4 on -1d
    wuf_chs = chapters_of(lib["Wuffle"]["id"])
    wuf4 = next(c for c in wuf_chs if int(c["chapterNumber"]) == 4)
    mark([wuf4["id"]], {"isRead": True, "lastPageRead": 14})
    print("stage C complete", flush=True)


def stage_d():
    """Stage D (0 / Today): refresh Pepper&Carrot (ep38-39) and Wuffle (ch 5 vertical strip) -> Today Updates group."""
    set_stage("D")
    lib = library_by_title()
    for title in ("Pepper&Carrot", "Wuffle"):
        chs = api("manga.refresh", {"id": lib[title]["id"]})["chapters"]
        print("refreshed D:", title, len(chs), "chapters", flush=True)
    # Read Pepper&Carrot ep37 today, and start ep38 at page 2 (0-indexed 1) so Pepper&Carrot leads Up next
    # and resumes directly onto ep38's cinematic healing page with clear headroom under the HUD bar!
    pc_chs = chapters_of(lib["Pepper&Carrot"]["id"])
    ep37 = next(c for c in pc_chs if int(c["chapterNumber"]) == 37)
    ep38 = next(c for c in pc_chs if int(c["chapterNumber"]) == 38)
    mark([ep37["id"]], {"isRead": True, "lastPageRead": 8})
    mark([ep38["id"]], {"isRead": False, "lastPageRead": 1})
    print("stage D complete", flush=True)


def finish():
    """Set bookmarks and enqueue real offline downloads via core's downloader."""
    lib = library_by_title()
    pc_chs = chapters_of(lib["Pepper&Carrot"]["id"])
    wuf_chs = chapters_of(lib["Wuffle"]["id"])
    fw_chs = chapters_of(lib["First Woman"]["id"])

    ep38 = next(c for c in pc_chs if int(c["chapterNumber"]) == 38)
    ep39 = next(c for c in pc_chs if int(c["chapterNumber"]) == 39)
    wuf5 = next(c for c in wuf_chs if int(c["chapterNumber"]) == 5)
    fw2 = next(c for c in fw_chs if int(c["chapterNumber"]) == 2)

    # Bookmarks on Pepper&Carrot ep39 and Wuffle ch 5 (visible in Manga Detail & Updates)
    mark([ep39["id"], wuf5["id"]], {"isBookmarked": True})

    # Real downloads via core's downloader (shows download badges in Library, Manga Detail, Updates)
    dl_ids = [ep38["id"], ep39["id"], fw2["id"]]
    api("download.enqueue", {"ids": dl_ids})
    for _ in range(60):
        chs = api("chapter.list", {"ids": dl_ids})["chapters"]
        if all(c["isDownloaded"] for c in chs):
            break
        time.sleep(1)
    chs = api("chapter.list", {"ids": dl_ids})["chapters"]
    print("downloads:", [(c["name"], c["isDownloaded"]) for c in chs], flush=True)

    # Summary of unread updates
    since = int((time.time() - 90 * 86400) * 1000)
    ups = api("chapter.list", {"mangaIds": [m["id"] for m in lib.values()], "since": since})["chapters"]
    unread_ups = [c for c in ups if not c["isRead"] and int(c["fetchedAt"]) > int(next(m["inLibraryAt"] for m in lib.values() if m["id"] == c["mangaId"]))]
    print(f"finish complete: {len(lib)} library manga, {len(unread_ups)} unread updates", flush=True)


def phone():
    """Read on from a copy of the finished library, as Mihon on a phone would, and export that as the phone's backup."""
    lib = library_by_title()

    def ch(title, *numbers):
        return [c["id"] for c in chapters_of(lib[title]["id"]) if c["chapterNumber"] in numbers]

    mark(ch("Astrobiology: Search for Life", 7, 8), {"isRead": True})
    mark(ch("Pepper&Carrot", 38), {"isRead": True})
    mark(ch("MiniFantasyTheater", 4), {"isRead": True})
    mark(ch("First Woman", 2), {"isBookmarked": True})
    mark(ch("Adventures Into the Unknown", 2), {"isRead": False, "lastPageRead": 12})
    (RUN / "stage").mkdir(exist_ok=True)
    api("backup.export", {"folder": str(RUN / "stage")})


CMDS = {
    "install": install_ext,
    "A": stage_a,
    "read-4d": lambda: read_day("read-4d"),
    "B": stage_b,
    "read-2d": lambda: read_day("read-2d"),
    "C": stage_c,
    "D": stage_d,
    "finish": finish,
    "phone": phone,
}

if len(sys.argv) != 2 or sys.argv[1] not in CMDS:
    sys.exit("usage: seed.py <" + "|".join(CMDS) + ">")
CMDS[sys.argv[1]]()
